local addonName, ns = ...
local L, Core, Scan = ns.L, ns.Core, ns.Scan
local ui = ns.ui
local format = string.format
local money = Core.money

-- Vendor tab: the auctions listed under what a merchant pays for them, bought one click each (the game asks a click per
-- auction, and two per commodity: its price quoted, then confirmed), then sold to a merchant. Purchases go through
-- C_AuctionHouse as NaowhForever_Market's Purchase.lua does on this client. My consumables buys through the same flow, one
-- purchase at a time between the two lists: its lines carry own (cons).
local vendor = {}
ns.vendor = vendor

local ROW_H, BUY_TIMEOUT, INFO_WAIT, NOTES_SHOWN = 24, 10, 3, 3
local HOLD = 10   -- seconds without a click before a reading held for Buy goes on
local GREEN, GREY = "|cff3fe03f", "|cffa8a8a8"
local db   -- StockpileDB.vendor: { min = profit each in copper, bought = { ["Name-Realm"] = bought ledger } }
-- found: the last vendor scan's items (Core.vendorLines), nil before one; list: its lines shown; totals: its purchases;
-- lost: the last quote let go unanswered, { id, n, at }; notes: the lines gone; phase: "browse" or "info" during a scan, "depth" while its items' listings are read, with done
-- and of its searches; asked: the item a Buy click asked for, its line then kept in place (item.rank);
-- buy: the purchase going on, { line, src, stage = "quoting" | "quoted" | "buying", total, paid }.
local state = { list = {}, totals = { spent = 0, profit = 0 }, notes = {}, merchant = false }
-- My consumables: items[id], its listings as Scan.depth reads them (Core.consumable); reading: the item being read.
local cons = { items = {}, notes = {} }

local function ledger()
  local who = UnitName("player") .. "-" .. GetRealmName()
  db.bought[who] = db.bought[who] or {}
  return db.bought[who]
end

local function sellOf(id) return select(11, C_Item.GetItemInfo(id)) end

local function waiting() return state.buy and state.buy.stage ~= "quoted" end
-- A scan, the reading or a purchase going on, an open quote included: the flip's price depth read waits for its end.
function vendor.busy() return state.phase ~= nil or state.buy ~= nil end

-- During the reading too, but for the moment its last search, or the one asked by Buy, takes to answer.
local function canBuy()
  if not ns.house() or waiting() then return false end
  if state.phase ~= "depth" then return not state.phase and not Scan.running() end
  local held, settled = Scan.held()
  return not held or settled
end

local function unask()
  if state.asked then state.asked.rank = nil end
  state.asked = nil
end

-- The open quote let go, never a purchase confirmed.
local function letGo()
  local b = state.buy
  if b.stage == "quoting" then state.lost = { id = b.line.id, n = b.line.n, at = GetTime() } end
  C_AuctionHouse.CancelCommoditiesPurchase()
  state.buy = nil
  unask()
end

-- of: the line or the item it is about
local function note(text, of)
  local list = of.own and of.own.notes or state.notes
  table.insert(list, 1, format(text, ui.itemLabel(of.id)))
  list[NOTES_SHOWN + 1] = nil
end

-- What a Buy click holds goes on HOLD seconds after the last one: the reading, a quote left open during it let go; never
-- while a purchase or the item asked waits for its answer, or for the game's limit.
local function hold()
  local token = {}
  state.hold = token
  C_Timer.After(HOLD, function()
    if state.hold ~= token then return end
    local held, settled = Scan.held()
    local unread = state.phase == "depth" and state.asked and state.asked.unread
    if waiting() or unread or (held and not settled) then return hold() end
    if state.buy then
      if not held then return end
      letGo()
    end
    unask()
    Scan.resume()
    ns.render()
  end)
end

-- Panel: Scan, the minimum, Buy all and Sell over the lines -------------------------------------------------

local panel = CreateFrame("Frame", nil, SeloStockpileFrame)
panel:SetPoint("TOPLEFT", 16, -46)
panel:SetPoint("TOPRIGHT", -16, -46)
panel:SetHeight(66)
panel:Hide()

local function button(width)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetSize(width, 24)
  return b
end
local scanButton = button(220)
scanButton:SetPoint("TOPLEFT")
local minLabel = ui.text(panel, "GameFontHighlightSmall")
minLabel:SetPoint("LEFT", scanButton, "RIGHT", 20, 0)
minLabel:SetText(L.vendorMin)
local minBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
minBox:SetSize(90, 20)
minBox:SetPoint("LEFT", minLabel, "RIGHT", 12, 0)
minBox:SetAutoFocus(false)
local sellButton = button(220)
sellButton:SetPoint("TOPRIGHT")
local buyAllButton = button(160)
buyAllButton:SetPoint("RIGHT", sellButton, "LEFT", -8, 0)
local totals = ui.text(panel, "GameFontHighlight")
totals:SetPoint("TOPLEFT", 0, -34)
local notes = ui.text(panel, "GameFontHighlightSmall")
notes:SetPoint("TOPLEFT", 0, -54)
notes:SetPoint("RIGHT")

-- The minimum, typed as a sell panel's price, saved as soon as it reads; left with what does not read, the saved one.
minBox:SetScript("OnTextChanged", function(self, typed)
  local v = typed and Core.parsePrice(self:GetText())
  if v then
    db.min = v
    ns.render()
  end
end)
minBox:SetScript("OnEditFocusLost", function(self) self:SetText(Core.moneyText(db.min)) end)
minBox:SetScript("OnEnterPressed", minBox.ClearFocus)
minBox:SetScript("OnEscapePressed", minBox.ClearFocus)

-- Lines ------------------------------------------------------------------------------------------------------

local COLS = { { "item", 240, "LEFT" }, { "n", 70 }, { "each", 120 }, { "vendor", 120 }, { "profit", 120 },
  { "total", 130 }, { "act", 236, "CENTER" } }
local HEAD = { item = L.colItem, n = L.colQty, each = L.colBuyoutEach, vendor = L.colVendorEach, profit = L.colProfitEach,
  total = L.colTotalProfit, act = "" }

local lines = ui.newTableFrame()
vendor.lines = lines
lines:Hide()
local header = CreateFrame("Frame", nil, lines)
header:SetHeight(20)
header:SetPoint("TOPLEFT")
header:SetPoint("TOPRIGHT")
local headerCells = {}
for key, label in pairs(HEAD) do
  headerCells[key] = ui.text(header, "GameFontDisableSmall")
  headerCells[key]:SetText(label:upper())
end
ui.layout(header, headerCells, COLS)

-- As a Flip line's click; never during the reading or a purchase waiting for its answer, an open quote let go as by
-- another line's Buy.
function vendor.search(l)
  if Scan.running() or state.phase or waiting() then return end
  if state.buy then letGo() end
  ns.flipClick(l)
  ns.render()
end

-- The Buy button of a line, Vendor's or a consumable's next purchase: its text, and whether it is enabled.
function vendor.buyText(l)
  local b, text = state.buy, L.vendorBuy
  local asked = state.asked == l.item
  if b and b.src == l.src and b.stage == "quoted" then
    text = format(L.vendorConfirm, b.line.n, money(b.total / b.line.n))
  elseif l.own then
    if cons.reading == l.item then text = L.vendorWait end
  elseif l.unread then
    text = asked and state.phase == "depth" and L.vendorWait or L.vendorUnread
  end
  if text == L.vendorBuy and asked and l.auctionID then text = format(L.vendorConfirm, l.n, money(l.each)) end
  return text, canBuy() and not (l.own and state.phase)
end

local rows = {}
local function newRow(i)
  local row = CreateFrame("Button", nil, lines)
  ui.spanBelow(row, header, -(i - 1) * ROW_H, ROW_H)
  ui.fill(row, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 8, 0)
  row.cells = {}
  for key in pairs(HEAD) do row.cells[key] = ui.text(row, "GameFontHighlight") end
  ui.layout(row, row.cells, COLS)
  row.buy = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  row.buy:SetSize(224, 20)
  row.buy:SetPoint("CENTER", row.cells.act)
  row.buy:SetScript("OnClick", function() vendor.buy(row.line, GetTime() - row.since) end)
  row:SetScript("OnClick", function(self) vendor.search(self.line) end)
  row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.line.id)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function fillRow(row, l)
  local c, color = row.cells, l.unread and GREY or GREEN
  if not row.line or row.line.src ~= l.src then row.since = GetTime() end   -- when this line took the row (Core.vendorReady)
  row.line = l
  row.icon:SetTexture(C_Item.GetItemIconByID(l.id))
  c.item:SetText(ui.itemLabel(l.id))
  c.n:SetText(format("%d", l.n))
  c.each:SetText(money(l.each))
  c.vendor:SetText(money(l.vendor))
  c.profit:SetText(color .. money(l.profit, true) .. "|r")
  c.total:SetText(color .. money(l.total, true) .. "|r")
  local text, enabled = vendor.buyText(l)
  row.buy:SetText(text)
  row.buy:SetEnabled(enabled)
end

-- Purchases --------------------------------------------------------------------------------------------------

local function consumable(e)
  local it = cons.items[e.id] or { id = e.id, own = cons, unread = true }
  cons.items[e.id] = it
  return Core.consumable(e, ns.itemNow(e.id), StockpileDB.consumables.pct, it)
end

-- Whether the line is still worth its price, total for its quantity: the list it comes from says.
local function pays(l, total)
  if not l.own then return Core.vendorQuoteOk(l, total, db.min) end
  local e = Core.listFind(StockpileDB.consumables.items, l.id)
  return Core.consumableOk(l, total, e and consumable(e))
end

-- Shopping.lua's purchase hooks see the line: a Vendor purchase counts as held, never for a flip.
local function call(l, fn, ...)
  ns.vendorBuying = l
  local ok = pcall(fn, ...)
  ns.vendorBuying = nil
  return ok
end

-- The purchase's end: bought (paid what b.paid says), or gone, with its note above the lines. A consumable's commodity is
-- then read again before its next purchase.
local function finish(b, ok)
  local l = b.line
  state.buy = nil
  unask()
  hold()
  if l.own then
    l.src[l.auctionID and "gone" or "unread"] = true
    if ok then
      ui.chat(format(L.consBought, l.n, ui.itemLabel(l.id), money(b.paid / l.n)))
    else
      note(L.consFailed, l)
    end
  elseif ok then
    local profit = Core.vendorBought(state.totals, l, b.paid)
    Core.ledgerAdd(ledger(), l.id, l.n)
    ui.chat(format(L.vendorBought, l.n, ui.itemLabel(l.id), money(profit, true)))
  else
    l.src.gone = true
    note(L.vendorGone, l)
  end
  ns.render()
  C_Timer.After(0, ns.shop.readUnread)
end

-- Without an answer after BUY_TIMEOUT, an auction counts as gone, and a commodity's quote is let go, its line kept. A
-- commodity confirmed has no timeout: its answer tells no item, so a late one would land on the next purchase (closing
-- the house lets it go).
-- shortcut: an auction the game confirms after the timeout is not recorded for selling; raise BUY_TIMEOUT if it happens.
local function wait(b)
  C_Timer.After(BUY_TIMEOUT, function()
    if state.buy ~= b then return end
    if b.stage == "quoting" then
      letGo()
      note(L.vendorNoAnswer, b.line)
      hold()
      ns.render()
    elseif b.line.auctionID then
      finish(b, false)
    end
  end)
end

-- A quote let go unanswered may still be answered, and a quote names no item: for BUY_TIMEOUT more, no other commodity's
-- quote is asked, whose price the late answer would pass for.
-- shortcut: an answer later than that, twice BUY_TIMEOUT after its click, would; raise BUY_TIMEOUT if it happens.
local function lateQuote(l)
  local q = state.lost
  return q and GetTime() < q.at + BUY_TIMEOUT and not l.auctionID and not (q.id == l.id and q.n == l.n)
end

-- The listings of found items read in the background, in their order, each line following its own as they come; the
-- listings are others', each auction with its id. A click may ask for any other found item meanwhile (Scan.hold).
local function read(list)
  local items, keys = {}, {}
  for _, it in ipairs(state.found) do items[it.key] = it end
  for i, it in ipairs(list) do keys[i] = it.key end
  -- the item asked that got no answer: its line says so and can be asked again
  local function missed()
    local it = state.asked
    if not it or not it.unread then return end
    unask()
    note(L.vendorNoAnswer, it)
  end
  state.phase, state.done, state.of = "depth", 0, #keys
  ns.notScanning()
  Scan.depth(items, keys, {
    onRead = function(key, levels, auctions)
      local it = items[key]
      it.unread, it.levels, it.auctions = nil, levels, auctions
      if it ~= state.asked then return end
      hold()
      if #Core.vendorLines({ it }, db.min) == 0 then note(L.vendorGone, it) end
    end,
    onProgress = function(_, n, of)
      state.done, state.of = n, of
      if select(2, Scan.held()) and not Scan.limited() then missed() end
      ns.render()
    end,
    onDone = function()
      state.phase = nil
      missed()
      ns.render()
    end,
    onStop = function(reason)
      state.phase = nil
      unask()
      ui.chat(format(L.vendorStopped, reason))
      ns.render()
    end,
  }, true)
end

-- A consumable's listings, others' alone, read at the open house; its prices then go back into the house's scan.
local function readConsumable(it)
  local function over()
    cons.reading = nil
    if it.unread then note(L.vendorNoAnswer, it) end
    ns.refresh()
  end
  cons.reading = it
  ns.notScanning()
  Scan.depth({ [it.id] = it }, { it.id }, {
    onRead = function(_, levels, auctions)
      it.unread, it.levels, it.auctions = nil, levels, auctions
      if #levels > 0 then ns.liveListings(ns.house(), it.id, levels) end
      local e = Core.listFind(StockpileDB.consumables.items, it.id)
      local s = e and consumable(e).state
      if s == "dear" or s == "unlisted" then note(L.consNone, it) end
    end,
    onProgress = function() ns.render() end,
    onDone = over,
    onStop = over,
  }, true)
end

-- A click that cannot buy yet holds the reading, so that the lines stay still, and reads the line's item when it is not
-- read; the next click on that line buys.
local function ask(l)
  unask()
  state.asked, l.item.rank = l.item, l.rank
  hold()
  if state.phase == "depth" then
    Scan.hold(l.unread and l.item.key or nil)
  elseif l.unread then
    if l.own then readConsumable(l.item) else read({ l.item }) end
  end
  ns.render()
end

-- One click on a line ready for it (Core.vendorReady): an auction bought at its buyout; a commodity's price
-- asked for its quantity, then, on the click on the same line, bought. A click on another line lets the open quote go.
-- shown: the seconds since the row clicked shows the line, nil for Buy all. Nothing is sent while the auction house takes
-- no message: it would drop it. A consumable's (the next of vendor.consumables' rows) never during the Vendor tab's reading,
-- and what it pays checked again at each click.
function vendor.buy(l, shown)
  if not l or l.src.gone or not canBuy() or (l.own and state.phase) then return end
  local b = state.buy
  local quoted = b and b.src == l.src
  if b and not quoted then letGo() end
  local asked = l.own and l.item or state.asked   -- a consumable's row is its item's alone: another one asked blocks nothing
  if not Core.vendorReady(l, asked, state.phase == "depth" and not Scan.held(), shown) then return ask(l) end
  if not C_AuctionHouse.IsThrottledMessageSystemReady() or (not quoted and lateQuote(l)) then
    return ui.chat(L.vendorBusy)
  end
  if l.own and not (quoted and pays(b.line, b.total) or not quoted and pays(l, l.cost)) then
    if not quoted then return ns.render() end
    C_AuctionHouse.CancelCommoditiesPurchase()
    return finish(b, false)
  end
  if GetMoney() < (quoted and b.total or l.cost) then return ui.chat(L.vendorNoMoney) end
  if quoted then
    l = b.line   -- what was quoted, whatever the minimum typed since
    b.stage = "buying"
    if not call(l, C_AuctionHouse.ConfirmCommoditiesPurchase, l.id, l.n) then finish(b, false) end
    return ns.render()
  end
  b = { line = l, src = l.src }
  state.buy = b
  hold()
  wait(b)
  if l.auctionID then
    b.stage, b.paid = "buying", l.cost
    if not call(l, C_AuctionHouse.PlaceBid, l.auctionID, l.cost) then return finish(b, false) end
  else
    b.stage = "quoting"
    if not call(l, C_AuctionHouse.StartCommoditiesPurchase, l.id, l.n) then return finish(b, false) end
  end
  ns.render()
end

buyAllButton:SetScript("OnClick", function()
  local b = state.buy
  vendor.buy(b and b.stage == "quoted" and not b.line.own and b.line or state.list[1])
end)

-- My consumables (the sub-tab's rows) --------------------------------------------------------------------------

-- The lines in their order (Core.consumable, Core.sortConsumables); a Buy click: vendor.buy(row.next, shown). A quote left
-- open that the limit, the target or the stock no longer wants is let go, what was read kept.
function vendor.consumables()
  local b = state.buy
  if b and b.line.own and b.stage == "quoted" and not pays(b.line, b.total) then letGo() end
  local list = {}
  for i, e in ipairs(StockpileDB.consumables.items) do list[i] = consumable(e) end
  return Core.sortConsumables(list)
end

function vendor.consumableNotes() return table.concat(cons.notes, "   ·   ") end

local function unread(it) it.unread, it.levels, it.auctions = true, nil, nil end

-- What was read is forgotten, price now shows again: of one item (no longer tracked), else of all, the notes too (the
-- house scanned again, Check prices). Its open quote is let go.
function vendor.forget(id)
  local b = state.buy
  if b and b.line.own and b.stage == "quoted" and (id or b.line.id) == b.line.id then letGo() end
  for k, it in pairs(cons.items) do
    if (id or k) == k then unread(it) end
  end
  if not id then cons.notes = {} end
end

-- Selling ----------------------------------------------------------------------------------------------------

local function bagSlots(id)
  local slots = {}
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id and not info.isLocked then slots[#slots + 1] = { bag, slot, info.stackCount } end
    end
  end
  return slots
end

-- What the Vendor tab bought, from the bags to the open merchant, never more than bought.
-- shortcut: a sale counts when it is asked, not when the merchant confirms it.
sellButton:SetScript("OnClick", function()
  if not state.merchant or InCombatLockdown() then return end
  local led = ledger()
  for id, n in pairs(led) do
    local pick, count = Core.ledgerPick(n, bagSlots(id))
    for _, s in ipairs(pick) do C_Container.UseContainerItem(s[1], s[2]) end
    Core.ledgerForget(led, id, count)
  end
  ns.render()
end)

-- Scan -------------------------------------------------------------------------------------------------------

-- The house's scan read (nil: stopped, the scan said why); the sell prices not cached yet are asked and waited for.
-- shortcut: an item still not cached after INFO_WAIT seconds is skipped; scan again picks it up.
local function afterBrowse(rows)
  if not rows then
    state.phase = nil
    return ns.render()
  end
  local missing = false
  for _, row in ipairs(rows) do
    local id = row.itemKey and row.itemKey.itemID
    if id and not sellOf(id) then
      C_Item.RequestLoadItemDataByID(id)
      missing = true
    end
  end
  -- the lines show at once, at their lowest buyout and whole quantity, then the listings are read
  local function go()
    unask()
    state.found = Core.vendorCandidates(rows, function(id) return sellOf(id) or 0 end, db.min)
    state.phase, state.totals, state.notes = nil, { spent = 0, profit = 0 }, {}
    if #state.found > 0 then
      if ns.house() and not Scan.running() then
        read(state.found)
      else
        ui.chat(format(L.vendorStopped, ns.house() and L.stopReplaced or L.stopClosed))
      end
    end
    ns.render()
    C_Timer.After(0, ns.shop.readUnread)   -- nothing to read: no reading's end will call it
  end
  if not missing then return go() end
  state.phase = "info"
  ns.render()
  C_Timer.After(INFO_WAIT, go)
end

scanButton:SetScript("OnClick", function()
  if state.phase == "depth" then return Scan.stop(L.stopByYou) end
  if not ns.house() or Scan.running() or state.phase or waiting() then return end
  if state.buy then letGo() end
  state.phase = "browse"
  ns.scan(afterBrowse)
  ns.render()
end)

-- Render (from UI.lua's ns.render) ---------------------------------------------------------------------------

-- The tab shown (on) or hidden; shown, its empty text: before a scan, or after one with no line.
function vendor.fill(on)
  panel:SetShown(on)
  lines:Hide()
  if not on then return end
  local list = state.found and Core.vendorLines(state.found, db.min) or {}
  state.list = list
  local p = state.phase
  scanButton:SetText((p == "browse" and (ns.scanPct() and format(L.scanningButton, ns.scanPct()) or L.scanningBusy))
    or (p == "info" and L.scanningBusy) or (p == "depth" and format(L.vendorReading, state.done, state.of))
    or (ns.house() and L.vendorScan) or L.openAnyAH)
  scanButton:SetEnabled(p == "depth" or (ns.house() ~= nil and not Scan.running() and not p and not waiting()))
  if not minBox:HasFocus() then minBox:SetText(Core.moneyText(db.min)) end
  buyAllButton:SetText(format(L.vendorBuyAll, #list))
  buyAllButton:SetEnabled(#list > 0 and canBuy())
  local sellable = Core.ledgerSellable(ledger(), bagSlots)
  sellButton:SetText(state.merchant and format(L.vendorSell, sellable) or L.vendorSellClosed)
  sellButton:SetEnabled(state.merchant and sellable > 0 and not InCombatLockdown())
  totals:SetShown(state.found ~= nil)
  totals:SetText(format(L.vendorTotals, money(state.totals.spent), GREEN .. money(state.totals.profit, true) .. "|r"))
  local why = p == "depth" and ((Scan.limited() and L.vendorLimited) or (Scan.held() and L.vendorHeld))
  notes:SetText((why and why .. "   ·   " or "") .. table.concat(state.notes, "   ·   "))
  lines:SetShown(#list > 0)
  ui.fillTable(list, rows, newRow, fillRow)
  if not state.found then return L.vendorEmptyTitle, L.vendorEmptyText end
  if #list == 0 then return L.vendorNoneTitle, L.vendorNoneText end
end

-- Events -----------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE",
  "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
  "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_CLOSED", "MERCHANT_SHOW", "MERCHANT_CLOSED" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, a1, a2)
  local b = state.buy
  if event == "ADDON_LOADED" then
    if a1 ~= addonName then return end
    StockpileDB = StockpileDB or {}
    StockpileDB.vendor = StockpileDB.vendor or { min = 1, bought = {} }
    db = StockpileDB.vendor
  elseif not db then
    return
  elseif event == "COMMODITY_PRICE_UPDATED" then   -- (unit price, total price), quoted again while the quote is open
    local quote = b and not b.line.auctionID and b.stage ~= "buying"
    if not quote then return end
    if not pays(b.line, a2) then
      C_AuctionHouse.CancelCommoditiesPurchase()
      return finish(b, false)
    end
    if b.stage == "quoting" then hold() end
    b.stage, b.total, b.paid = "quoted", a2, a2
    ns.render()
  elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
    if b and not b.line.auctionID and b.stage ~= "buying" then finish(b, false) end
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "COMMODITY_PURCHASE_FAILED" then
    if b and b.stage == "buying" and not b.line.auctionID then finish(b, event == "COMMODITY_PURCHASE_SUCCEEDED") end
  elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then   -- (auctionID)
    if b and b.stage == "buying" and b.line.auctionID == a1 then finish(b, true) end
  elseif event == "AUCTION_HOUSE_SHOW_ERROR" then   -- a commodity's failure is COMMODITY_PURCHASE_FAILED
    if b and b.stage == "buying" and b.line.auctionID then finish(b, false) end
  elseif event == "AUCTION_HOUSE_CLOSED" then
    if b and b.stage == "buying" then
      finish(b, false)   -- its answer will not come: the line counts as gone, its note says so
    elseif b then
      letGo()
    end
    for _, it in pairs(cons.items) do unread(it) end
    C_Timer.After(0, ns.render)
  elseif event == "MERCHANT_SHOW" then
    state.merchant = true
    local n = Core.ledgerSellable(ledger(), bagSlots)
    if n > 0 then ui.chat(format(L.vendorMerchant, n)) end
    ns.render()
  elseif event == "MERCHANT_CLOSED" then
    state.merchant = false
    ns.render()
  end
end)
