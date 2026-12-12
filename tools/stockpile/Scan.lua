local _, ns = ...

-- Scans the open auction house as Auctionator's summary scan does on this client: an empty browse query, read page by
-- page, gives every item's lowest buyout and quantity listed. Apart, one item search each, for the ids the shopping list
-- names, gives their price depth. C_AuctionHouse.ReplicateItems exists too, but allows one scan per 15 minutes and can disconnect.
local Scan = {}
ns.Scan = Scan

local QUERY = { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} }
local PAGE_TIMEOUT = 20   -- seconds without an answer before the scan stops
local DEPTH_TIMEOUT = 5   -- seconds without an answer before a depth search skips its item
local PRICE_SORTS = Enum and Enum.AuctionHouseSortOrder
  and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}
-- Stranglethorn, Tanaris, Winterspring: the Classic map ids, then the retail ones (Cape of Stranglethorn included).
local BLACKWATER_MAPS = { [1434] = true, [1446] = true, [1452] = true, [224] = true, [210] = true, [71] = true, [83] = true }
local events = CreateFrame("Frame")
local run, sending   -- the scan going on; true while this file sends its own query

-- The house of the auction house just opened: Blackwater in the goblin towns' zones, or when the auctioneer is not of the
-- player's faction outside a friendly zone (NaowhForever's test on this client); else the player's faction.
function Scan.houseHere()
  local mine = UnitFactionGroup("player")
  if BLACKWATER_MAPS[C_Map.GetBestMapForUnit("player") or 0] then return "Blackwater" end
  if UnitExists("npc") and UnitFactionGroup("npc") ~= mine and C_PvP.GetZonePVPInfo() ~= "friendly" then
    return "Blackwater"
  end
  return mine
end

function Scan.running() return run end
function Scan.rescanning() return run and run.ids ~= nil end

local function stop(reason)
  local r = run
  run = nil
  events:UnregisterAllEvents()
  if r and reason then r.onStop(reason) end
  if r and reason and r.after then Scan.price(r.after[1], r.after[2]) end
  -- the flip's lines added meanwhile; never over the search that took this one's place
  if r and reason ~= ns.L.stopReplaced then C_Timer.After(0, ns.shop.readUnread) end
end

-- The timeout is armed first: a throttle that never frees up, or a request that fails, still ends the scan, or calls
-- onFail when given, after timeout seconds (PAGE_TIMEOUT by default).
local function send(fn, onFail, timeout)
  local token, r = {}, run
  local fail = onFail or function() stop(ns.L.stopNoAnswer) end
  run.token = token
  C_Timer.After(timeout or PAGE_TIMEOUT, function()
    if run == r and r.token == token then fail() end
  end)
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then run.pending, run.pendingFail, run.pendingTimeout = fn, onFail, timeout; return end
  run.pending = nil
  sending = true
  local ok = pcall(fn)
  sending = nil
  if not ok then fail() end
end

local function more() C_AuctionHouse.RequestMoreBrowseResults() end

-- Depth: one item search per wanted id, in turn; an item that gets no answer keeps no depth, the scan goes on.
-- shortcut: only the first page of each search is read; the cheapest listings come first, which is what a flip buys.
local nextDepth
local function skipDepth()
  run.token, run.done = nil, run.done + 1
  nextDepth()
end

function nextDepth()
  local id = run.wanted[run.done + 1]
  if not id then
    local r = run
    stop()
    r.onDone(r.items, r.count, r.answered)
    if r.after then Scan.price(r.after[1], r.after[2]) end   -- a post search asked while this one ran
    return
  end
  pcall(run.onProgress, run.count, run.done, #run.wanted)   -- a window that fails to draw must not wedge the scan
  -- a post's search (run.mine) that gets no answer stops, so it is told from an item no one else lists; an id may be a
  -- browse row's item key (the Vendor tab's gear, searched as listed)
  local key = type(id) == "table" and id or C_AuctionHouse.MakeItemKey(id)
  send(function() C_AuctionHouse.SendSearchQuery(key, PRICE_SORTS, true) end,
    not run.mine and skipDepth or nil, DEPTH_TIMEOUT)
end


-- Rescan: the ids of the house's last scan searched BATCH at a time, one item key each, until every id is searched.
-- shortcut: the search is on the base item key, so a gear item listed only as variants drops out; search each variant's
-- key if it ever matters.
local BATCH = 100
local function nextBatch()
  local first = run.done + 1
  if not run.ids[first] then local r = run; stop(); return r.onDone(r.items, r.count) end
  local keys = {}
  run.batch = {}
  for i = first, math.min(first + BATCH - 1, #run.ids) do
    run.batch[#run.batch + 1] = run.ids[i]
    keys[#keys + 1] = C_AuctionHouse.MakeItemKey(run.ids[i])
  end
  run.seen = 0
  send(function() C_AuctionHouse.SearchForItemKeys(keys, {}) end)
end

-- The results of the item searched: commodities by item id, other items by item key; their listings become its depth,
-- and with run.auctions an item's auctions too, { { price each, quantity, auctionID, buyout } }, in items[id].auctions.
local function onDepth(event, arg)
  local id = run.wanted[run.done + 1]
  if not run.token or not id then return end
  local levels, Core, others = {}, ns.Core, run.mine or run.others
  local itemID = type(id) == "table" and id.itemID or id
  if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    if arg ~= itemID then return end
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
      local l = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
      if l then Core.depthAdd(levels, l.unitPrice, l.quantity - (others and l.numOwnerItems or 0)) end
    end
  else
    if type(arg) ~= "table" or arg.itemID ~= itemID then return end
    local auctions = run.auctions and {}
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(arg) do
      local l = C_AuctionHouse.GetItemSearchResultInfo(arg, i)
      if l and l.buyoutAmount and l.quantity and l.quantity > 0 and not (others and l.containsOwnerItem) then
        local each = math.floor(l.buyoutAmount / l.quantity)
        Core.depthAdd(levels, each, l.quantity)
        if auctions then auctions[#auctions + 1] = { each, l.quantity, l.auctionID, l.buyoutAmount } end
      end
    end
    if auctions then run.items[id].auctions = auctions end
  end
  run.answered[id] = true
  if #levels > 0 then run.items[id][3] = levels end   -- nothing read (a gear item's base key): the lowest stands
  skipDepth()
end

-- Browse results are cumulative: the whole list is folded again on each page.
local function onResults()
  local all = C_AuctionHouse.GetBrowseResults() or {}
  if run.wanted or not run.token or (#all <= run.seen and not C_AuctionHouse.HasFullBrowseResults()) then return end
  run.token, run.seen = nil, #all
  if run.ids then
    if not C_AuctionHouse.HasFullBrowseResults() then return send(more) end
    run.done = run.done + #run.batch
    run.count = run.count + ns.Core.rescanMerge(run.items, run.batch, all)
    run.onProgress(run.done)
    return nextBatch()
  end
  run.items, run.count = ns.Core.fold(all)
  if C_AuctionHouse.HasFullBrowseResults() then local r = run; stop(); return r.onDone(r.items, r.count, all) end
  run.onProgress(run.count)
  send(more)
end

events:SetScript("OnEvent", function(_, event, ...)
  if not run then return end
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
    if run.pending then send(run.pending, run.pendingFail, run.pendingTimeout) end
  elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
    stop(ns.L.stopNoAnswer)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    stop(ns.L.stopClosed)
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
    if run.wanted then onDepth(event, ...) end
  else
    onResults()
  end
end)

-- Another search replaces this scan's results: the scan stops rather than save them.
local function onOtherQuery()
  if run and not sending then stop(ns.L.stopReplaced) end
end
hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", onOtherQuery)
hooksecurefunc(C_AuctionHouse, "SearchForFavorites", onOtherQuery)
hooksecurefunc(C_AuctionHouse, "SearchForItemKeys", onOtherQuery)
hooksecurefunc(C_AuctionHouse, "SendSearchQuery", onOtherQuery)

local function begin(handlers)
  run = { seen = 0, count = 0, onProgress = handlers.onProgress, onDone = handlers.onDone, onStop = handlers.onStop }
  for _, event in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
    events:RegisterEvent(event)
  end
end

-- handlers: onProgress(count), onDone(items, count, browse rows) once the whole house is read, onStop(reason) when it is not.
function Scan.start(handlers)
  if run then return end
  begin(handlers)
  send(function() C_AuctionHouse.SendBrowseQuery(QUERY) end)
end

-- The same handlers, onProgress(items searched) during the batches; onDone gets the items still listed in a fresh table,
-- so a rescan that does not finish leaves the last scan untouched.
function Scan.rescan(ids, handlers)
  if run then return end
  begin(handlers)
  run.ids, run.done, run.items = ids, 0, {}
  nextBatch()
end

-- The price depth of ids, written into items (a scan's, in place: a search stopped midway keeps the depths read);
-- others: the character's own listings left out (the flip's Sell must not undercut them);
-- handlers: onProgress(0, searched, wanted), onDone(items, count, answered: { [id] = true } for the ids that got an
-- answer), onStop(reason); auctions: an item's auctions kept too (onDepth).
function Scan.depth(items, ids, handlers, others, auctions)
  if run then return end
  begin(handlers)
  run.items, run.others, run.answered, run.auctions = items, others, {}, auctions
  run.token, run.wanted, run.done = nil, ids, 0
  nextDepth()
end

-- One item searched now, for a post, its depth only, the character's own listings left out, so a batch never undercuts
-- the last one; onDone(items) gets { [id] = { [3] = depth } }, the depth absent when no one else lists it; onStop(reason)
-- when the search gets no answer or another search takes its place. Asked while a post search runs, it starts once that
-- one ends (the last asked only); nil when a scan holds the auction house.
function Scan.price(id, handlers)
  if run and run.mine then
    run.after = { id, handlers }
    return true
  end
  if run then return end
  begin(handlers)
  run.mine, run.items, run.answered, run.wanted, run.done = true, { [id] = {} }, {}, { id }, 0
  nextDepth()
  return true
end

Scan.stop = stop
