local addonName, ns = ...
local L, Core, Scan = ns.L, ns.Core, ns.Scan
local ui = ns.ui
local format = string.format
local money = Core.money

-- Vendor tab: the auctions listed under what a merchant pays for them, bought one click each (the game asks a click per
-- auction, and two per commodity: its price quoted, then confirmed), then sold to a merchant. Purchases go through
-- C_AuctionHouse as NaowhForever_Market's Purchase.lua does on this client.
local vendor = {}
ns.vendor = vendor

local ROW_H, BUY_TIMEOUT, INFO_WAIT, NOTES_SHOWN = 24, 10, 3, 3
local GREEN = "|cff3fe03f"
local db   -- StockpileDB.vendor: { min = profit each in copper, bought = { ["Name-Realm"] = bought ledger } }
-- found: the last vendor scan's items (Core.vendorLines), nil before one; list: its lines shown; totals: its purchases;
-- notes: the lines gone; phase: "browse", "info" or "depth" during a scan, with done and of its searches;
-- buy: the purchase going on, { line, src, stage = "quoting" | "quoted" | "buying", total, paid, token }.
local state = { list = {}, totals = { spent = 0, profit = 0 }, notes = {}, merchant = false }

local function ledger()
  local who = UnitName("player") .. "-" .. GetRealmName()
  db.bought[who] = db.bought[who] or {}
  return db.bought[who]
end

local function sellOf(id) return select(11, C_Item.GetItemInfo(id)) end

local function waiting() return state.buy and state.buy.stage ~= "quoted" end
-- The quote not confirmed yet, let go.
local function dropQuote()
  if not state.buy then return end
  C_AuctionHouse.CancelCommoditiesPurchase()
  state.buy = nil
end
-- A scan or a purchase going on, an open quote included: the flip's price depth read waits for its end.
function vendor.busy() return state.phase ~= nil or state.buy ~= nil end
local function canBuy() return ns.house() ~= nil and not Scan.running() and not state.phase and not waiting() end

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
  row.buy:SetScript("OnClick", function() vendor.buy(row.line) end)
  -- As a Flip line's click; never during a purchase waiting for its answer, an open quote let go as by another line's Buy
  row:SetScript("OnClick", function(self)
    if Scan.running() or state.phase or waiting() then return end
    dropQuote()
    ns.flipClick(self.line)
    ns.render()
  end)
  row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.line.id)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function fillRow(row, l)
  local c, b = row.cells, state.buy
  row.line = l
  row.icon:SetTexture(C_Item.GetItemIconByID(l.id))
  c.item:SetText(ui.itemLabel(l.id))
  c.n:SetText(format("%d", l.n))
  c.each:SetText(money(l.each))
  c.vendor:SetText(money(l.vendor))
  c.profit:SetText(GREEN .. money(l.profit, true) .. "|r")
  c.total:SetText(GREEN .. money(l.total, true) .. "|r")
  local quoted = b and b.src == l.src and b.stage == "quoted"
  row.buy:SetText(quoted and format(L.vendorConfirm, l.n, money(b.total / l.n)) or L.vendorBuy)
  row.buy:SetEnabled(canBuy())
end

-- Purchases --------------------------------------------------------------------------------------------------

-- Shopping.lua's purchase hooks see the flag: a Vendor purchase never counts for a flip.
local function call(fn, ...)
  ns.vendorBuying = true
  local ok = pcall(fn, ...)
  ns.vendorBuying = nil
  return ok
end

-- The purchase's end: bought (paid what b.paid says), or gone, with its note above the lines.
local function finish(b, ok)
  local l = b.line
  state.buy = nil
  if ok then
    local profit = Core.vendorBought(state.totals, l, b.paid)
    Core.ledgerAdd(ledger(), l.id, l.n)
    ui.chat(format(L.vendorBought, l.n, ui.itemLabel(l.id), money(profit, true)))
  else
    l.src.gone = true
    table.insert(state.notes, 1, format(L.vendorGone, ui.itemLabel(l.id)))
    state.notes[NOTES_SHOWN + 1] = nil
  end
  ns.render()
  C_Timer.After(0, ns.shop.readUnread)
end

-- An auction's answer (its id told), else it counts as gone after BUY_TIMEOUT. A commodity has no timeout: its answers
-- tell no item, so a late one would land on the next purchase; its line waits for its own (closing the house lets it go).
-- shortcut: an auction the game confirms after the timeout is not recorded for selling; raise BUY_TIMEOUT if it happens.
local function wait(b)
  local token = {}
  b.token = token
  C_Timer.After(BUY_TIMEOUT, function()
    if state.buy == b and b.token == token and waiting() then finish(b, false) end
  end)
end

-- One click: an auction bought at its buyout; a commodity's price asked for its quantity, then, on the click on the same
-- line, bought. A click on another line lets the open quote go.
function vendor.buy(l)
  if not l or not canBuy() then return end
  local b = state.buy
  if b and b.src == l.src then
    if GetMoney() < b.total then return ui.chat(L.vendorNoMoney) end
    b.stage = "buying"
    if not call(C_AuctionHouse.ConfirmCommoditiesPurchase, l.id, l.n) then finish(b, false) end
    return ns.render()
  end
  dropQuote()
  if GetMoney() < l.cost then return ui.chat(L.vendorNoMoney) end
  b = { line = l, src = l.src }
  state.buy = b
  if l.auctionID then
    b.stage, b.paid = "buying", l.cost
    wait(b)
    if not call(C_AuctionHouse.PlaceBid, l.auctionID, l.cost) then return finish(b, false) end
  else
    b.stage = "quoting"
    if not call(C_AuctionHouse.StartCommoditiesPurchase, l.id, l.n) then return finish(b, false) end
  end
  ns.render()
end

buyAllButton:SetScript("OnClick", function()
  local b = state.buy
  vendor.buy(b and b.stage == "quoted" and b.line or state.list[1])
end)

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

local function stopped(reason)
  state.phase = nil
  ui.chat(format(L.vendorStopped, reason))
  ns.render()
  if reason ~= L.stopReplaced then C_Timer.After(0, ns.shop.readUnread) end
end

-- The candidates' listings by others, each auction of an item with its id, then the lines.
local function readListings(keys)
  if not ns.house() then return stopped(L.stopClosed) end
  if Scan.running() then return stopped(L.stopReplaced) end
  local items = {}
  for _, k in ipairs(keys) do items[k] = {} end
  state.phase, state.done, state.of = "depth", 0, #keys
  local function done()
    local found = {}
    for _, k in ipairs(keys) do
      found[#found + 1] = { id = k.itemID, vendor = sellOf(k.itemID), levels = items[k][3] or {}, auctions = items[k].auctions }
    end
    state.found, state.phase, state.totals, state.notes = found, nil, { spent = 0, profit = 0 }, {}
    ns.render()
    C_Timer.After(0, ns.shop.readUnread)
  end
  if #keys == 0 then return done() end
  Scan.depth(items, keys, {
    onProgress = function(_, n, of)
      state.done, state.of = n, of
      ns.render()
    end,
    onDone = done,
    onStop = stopped,
  }, true, true)
end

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
  local function go() readListings(Core.vendorCandidates(rows, function(id) return sellOf(id) or 0 end, db.min)) end
  if not missing then return go() end
  state.phase = "info"
  ns.render()
  C_Timer.After(INFO_WAIT, go)
end

scanButton:SetScript("OnClick", function()
  if not ns.house() or Scan.running() or state.phase or waiting() then return end
  dropQuote()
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
  scanButton:SetEnabled(ns.house() ~= nil and not Scan.running() and not p and not waiting())
  if not minBox:HasFocus() then minBox:SetText(Core.moneyText(db.min)) end
  buyAllButton:SetText(format(L.vendorBuyAll, #list))
  buyAllButton:SetEnabled(#list > 0 and canBuy())
  local sellable = Core.ledgerSellable(ledger(), bagSlots)
  sellButton:SetText(state.merchant and format(L.vendorSell, sellable) or L.vendorSellClosed)
  sellButton:SetEnabled(state.merchant and sellable > 0 and not InCombatLockdown())
  totals:SetShown(state.found ~= nil)
  totals:SetText(format(L.vendorTotals, money(state.totals.spent), GREEN .. money(state.totals.profit, true) .. "|r"))
  notes:SetText(table.concat(state.notes, "   ·   "))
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
    if not Core.vendorQuoteOk(b.line, a2, db.min) then
      C_AuctionHouse.CancelCommoditiesPurchase()
      return finish(b, false)
    end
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
      C_AuctionHouse.CancelCommoditiesPurchase()   -- never a confirmed one
      state.buy = nil
    end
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
