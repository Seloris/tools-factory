local _, ns = ...

-- Scans the open auction house as Auctionator's summary scan does on this client: an empty browse query, read page by
-- page, gives every item's lowest buyout and quantity listed. C_AuctionHouse.ReplicateItems exists too, but allows one
-- scan per 15 minutes and can disconnect.
local Scan = {}
ns.Scan = Scan

local QUERY = { searchString = "", sorts = {}, filters = {}, itemClassFilters = {} }
local PAGE_TIMEOUT = 20   -- seconds without an answer before the scan stops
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
end

-- The timeout is armed first: a throttle that never frees up, or a request that fails, still ends the scan.
local function send(fn)
  local token, r = {}, run
  run.token = token
  C_Timer.After(PAGE_TIMEOUT, function()
    if run == r and r.token == token then stop(ns.L.stopNoAnswer) end
  end)
  if not C_AuctionHouse.IsThrottledMessageSystemReady() then run.pending = fn; return end
  run.pending = nil
  sending = true
  local ok = pcall(fn)
  sending = nil
  if not ok then stop(ns.L.stopNoAnswer) end
end

local function more() C_AuctionHouse.RequestMoreBrowseResults() end

-- Rescan: the ids of the house's last scan searched BATCH at a time, one item key each; done once every id is searched.
-- shortcut: the search is on the base item key, so a gear item listed only as variants drops out; search each variant's
-- key if it ever matters.
local BATCH = 100
local function nextBatch()
  local first = run.done + 1
  if not run.ids[first] then
    local r = run
    stop()
    return r.onDone(r.items, r.count)
  end
  local keys = {}
  run.batch = {}
  for i = first, math.min(first + BATCH - 1, #run.ids) do
    run.batch[#run.batch + 1] = run.ids[i]
    keys[#keys + 1] = C_AuctionHouse.MakeItemKey(run.ids[i])
  end
  run.seen = 0
  send(function() C_AuctionHouse.SearchForItemKeys(keys, {}) end)
end

-- Browse results are cumulative: the whole list is folded again on each page.
local function onResults()
  local all = C_AuctionHouse.GetBrowseResults() or {}
  if not run.token or (#all <= run.seen and not C_AuctionHouse.HasFullBrowseResults()) then return end
  run.token, run.seen = nil, #all
  if run.ids then
    if not C_AuctionHouse.HasFullBrowseResults() then return send(more) end
    run.done = run.done + #run.batch
    run.count = run.count + ns.Core.rescanMerge(run.items, run.batch, all)
    run.onProgress(run.done)
    return nextBatch()
  end
  run.items, run.count = ns.Core.fold(all)
  if C_AuctionHouse.HasFullBrowseResults() then
    local r = run
    stop()
    return r.onDone(r.items, r.count)
  end
  run.onProgress(run.count)
  send(more)
end

events:SetScript("OnEvent", function(_, event)
  if not run then return end
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
    if run.pending then send(run.pending) end
  elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
    stop(ns.L.stopNoAnswer)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    stop(ns.L.stopClosed)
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

local function begin(handlers)
  run = { seen = 0, count = 0, onProgress = handlers.onProgress, onDone = handlers.onDone, onStop = handlers.onStop }
  for _, event in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED" }) do
    events:RegisterEvent(event)
  end
end

-- handlers: onProgress(count), onDone(items, count) once the whole house is read, onStop(reason) when it is not.
function Scan.start(handlers)
  if run then return end
  begin(handlers)
  send(function() C_AuctionHouse.SendBrowseQuery(QUERY) end)
end

-- The same handlers, onProgress(items searched) aside; onDone gets the items still listed, in a fresh table, so a
-- rescan that does not finish leaves the last scan untouched.
function Scan.rescan(ids, handlers)
  if run then return end
  begin(handlers)
  run.ids, run.done, run.items = ids, 0, {}
  nextBatch()
end

Scan.stop = stop
