local addonName, ns = ...
local L, Core, Tsm = ns.L, ns.Core, ns.Tsm
local format, floor, max, min = string.format, math.floor, math.max, math.min
local money, pct = Core.money, Core.pct

local W, H, ROW_H, ROWS = 1036, 600, 24, 13
local DIM, ORANGE, GREEN, RED, GREY = "|cffa8a8a8", "|cffffb400", "|cff3fe03f", "|cffff4a4a", "|cff808080"
local DASH = GREY .. "—|r"
local targetEdit

local db
local state = { tab = "sell", offset = 0, list = {}, tsm = false }

local COLUMNS = {
  sell = { { "item", 250, "LEFT" }, { "held", 50 }, { "paid", 80 }, { "price", 80 }, { "today", 55 },
    { "breakEven", 80 }, { "worth", 85 }, { "profit", 85 }, { "pct", 45 }, { "action", 170, "LEFT" } },
  buy = { { "item", 205, "LEFT" }, { "held", 50 }, { "target", 55 }, { "paid", 75 }, { "price", 75 }, { "today", 50 },
    { "breakEven", 75 }, { "worth", 85 }, { "profit", 85 }, { "pct", 45 }, { "action", 170, "LEFT" } },
}
local HEADERS = { item = L.colItem, held = L.colHeld, target = L.colTarget, paid = L.colPaid, price = L.colPrice,
  today = L.colToday, breakEven = L.colBreakEven, worth = L.colWorth, profit = L.colProfit, pct = L.colPct,
  action = L.colAction }

local function signed(value, text) return (value >= 0 and GREEN or RED) .. text .. "|r" end
local function chat(msg) DEFAULT_CHAT_FRAME:AddMessage(msg) end
local function dayKey(days) return date("%Y-%m-%d", time() + days * 86400) end

-- Window -------------------------------------------------------------------

local f = CreateFrame("Frame", "SeloStockpileFrame", UIParent, "BackdropTemplate")
f:SetSize(W, H)
f:SetPoint("CENTER")
f:SetFrameStrata("HIGH")
f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
f:SetBackdropColor(0.024, 0.024, 0.03, 0.88)
f:SetBackdropBorderColor(0.235, 0.235, 0.235, 1)
f:SetMovable(true)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:EnableMouseWheel(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide()
tinsert(UISpecialFrames, "SeloStockpileFrame")

local function text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

local title = text(f, "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -11)
title:SetText(L.title)
local sub = text(f, "GameFontHighlightLarge")
sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
local subButton = CreateFrame("Button", nil, f)
subButton:SetAllPoints(sub)
local titleEdit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
titleEdit:SetSize(520, 22)
titleEdit:SetPoint("LEFT", title, "RIGHT", 12, 0)
titleEdit:SetAutoFocus(false)
titleEdit:Hide()

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)

local tabs = {}
local function newTab(key, label, anchor)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(92, 26)
  if anchor then b:SetPoint("RIGHT", anchor, "LEFT", -8, 0) else b:SetPoint("TOPRIGHT", -44, -6) end
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.line = b:CreateTexture(nil, "ARTWORK")
  b.line:SetPoint("BOTTOMLEFT")
  b.line:SetPoint("BOTTOMRIGHT")
  b.line:SetHeight(2)
  b.line:SetColorTexture(1, 0.82, 0)
  b.label = text(b, "GameFontHighlight", "CENTER")
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetScript("OnClick", function() state.tab, state.offset = key, 0; targetEdit:Hide(); ns.render() end)
  tabs[key] = b
  return b
end
newTab("buy", L.tabBuy, newTab("sell", L.tabSell))

local cards = {}
local CARD_W = (W - 32 - 30) / 4
for i, label in ipairs({ L.invested, L.sellsFor, L.profitNow, L.nextStep }) do
  local c = CreateFrame("Frame", nil, f)
  c:SetSize(CARD_W, 66)
  c:SetPoint("TOPLEFT", 16 + (i - 1) * (CARD_W + 10), -42)
  local bg = c:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 0.06)
  local edge = c:CreateTexture(nil, "ARTWORK")
  edge:SetPoint("TOPLEFT")
  edge:SetPoint("BOTTOMLEFT")
  edge:SetWidth(2)
  edge:SetColorTexture(0.29, 0.29, 0.29)
  c.label = text(c, "GameFontDisableSmall")
  c.label:SetPoint("TOPLEFT", 12, -8)
  c.label:SetText(label:upper())
  c.value = text(c, "GameFontHighlightLarge")
  c.value:SetPoint("TOPLEFT", c.label, "BOTTOMLEFT", 0, -5)
  c.note = text(c, "GameFontDisableSmall")
  c.note:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -5)
  c.note:SetWidth(CARD_W - 20)
  cards[i] = c
end

local plan = text(f, "GameFontHighlightSmall")
plan:SetPoint("TOPLEFT", 16, -118)

local warn = CreateFrame("Frame", nil, f)
warn:SetPoint("TOPLEFT", plan, "BOTTOMLEFT", 0, -8)
warn:SetSize(W - 32, 32)
local warnBg = warn:CreateTexture(nil, "BACKGROUND")
warnBg:SetAllPoints()
warnBg:SetColorTexture(0.63, 0.08, 0.04, 0.25)
local warnBar = warn:CreateTexture(nil, "ARTWORK")
warnBar:SetPoint("TOPLEFT")
warnBar:SetPoint("BOTTOMLEFT")
warnBar:SetWidth(3)
warnBar:SetColorTexture(1, 0.29, 0.29)
local warnText = text(warn, "GameFontHighlight")
warnText:SetPoint("LEFT", 12, 0)
warnText:SetText(L.tsmMissing)

-- Table ----------------------------------------------------------------------

local header = CreateFrame("Frame", nil, f)
header:SetSize(W - 32, 20)
header.cells = {}
for key, label in pairs(HEADERS) do
  header.cells[key] = text(header, "GameFontDisableSmall", "RIGHT")
  header.cells[key]:SetText(label:upper())
end

local function onDrop()
  local kind, id = GetCursorInfo()
  if kind == "item" then
    ClearCursor()
    ns.track(id)
  end
end
f:SetScript("OnReceiveDrag", onDrop)
f:SetScript("OnMouseUp", onDrop)

targetEdit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
targetEdit:SetSize(48, 20)
targetEdit:SetNumeric(true)
targetEdit:SetAutoFocus(false)
targetEdit:Hide()

local rows = {}
for i = 1, ROWS do
  local row = CreateFrame("Button", nil, f)
  row:SetSize(W - 32, ROW_H)
  row:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * ROW_H)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.05)
  row.bar = row:CreateTexture(nil, "ARTWORK")
  row.bar:SetSize(4, 18)
  row.bar:SetPoint("LEFT")
  row.bar:SetColorTexture(1, 0.71, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 8, 0)
  row.cells = {}
  for key in pairs(HEADERS) do row.cells[key] = text(row, "GameFontHighlight", "RIGHT") end
  row.targetButton = CreateFrame("Button", nil, row)
  row.targetButton:SetAllPoints(row.cells.target)
  row.targetButton:SetScript("OnClick", function()
    targetEdit:ClearAllPoints()
    targetEdit:SetPoint("RIGHT", row.cells.target, "RIGHT", 2, 0)
    targetEdit.entry = row.r.entry
    targetEdit:SetText(row.r.target and format("%d", row.r.target) or "")
    targetEdit:Show()
    targetEdit:SetFocus()
  end)
  row:SetScript("OnReceiveDrag", onDrop)
  row:SetScript("OnClick", function(self, button)
    if GetCursorInfo() then return onDrop() end
    ns.clickRow(self.r, button)
  end)
  row:SetScript("OnEnter", function(self) ns.showTip(self, self.r) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  rows[i] = row
end

local empty = text(f, "GameFontNormalLarge", "CENTER")
empty:SetPoint("TOP", header, "BOTTOM", 0, -40)
empty:SetText(L.emptyTitle)
local emptyText = text(f, "GameFontHighlight", "CENTER")
emptyText:SetPoint("TOP", empty, "BOTTOM", 0, -8)
emptyText:SetWidth(540)
emptyText:SetWordWrap(true)
emptyText:SetText(L.emptyText)

local total = CreateFrame("Frame", nil, f)
total:SetSize(W - 32, 34)
total:SetPoint("BOTTOMLEFT", 16, 42)
local totalLine = total:CreateTexture(nil, "ARTWORK")
totalLine:SetPoint("TOPLEFT")
totalLine:SetPoint("TOPRIGHT")
totalLine:SetHeight(1)
totalLine:SetColorTexture(0.2, 0.2, 0.2)
total.cells = {}
for _, key in ipairs({ "item", "worth", "profit", "pct" }) do total.cells[key] = text(total, "GameFontHighlight", "RIGHT") end
local totalSub = text(total, "GameFontDisableSmall")

local hint = text(f, "GameFontHighlightSmall")
hint:SetPoint("BOTTOMLEFT", 16, 12)
hint:SetWidth(480)
hint:SetWordWrap(true)
local actionButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
actionButton:SetSize(326, 24)
actionButton:SetPoint("BOTTOMRIGHT", -16, 10)
local checkButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
checkButton:SetSize(156, 24)
checkButton:SetPoint("RIGHT", actionButton, "LEFT", -14, 0)
checkButton:SetText(L.checkPrices)

-- Lays a column set on a row-like frame: each cell inset 6 px, the item name after the bar and the icon.
local function layout(frame, cols)
  for _, cell in pairs(frame.cells) do cell:Hide() end
  local x = 0
  for _, col in ipairs(cols) do
    local key, width, justify = col[1], col[2], col[3]
    local cell = frame.cells[key]
    if cell then
      local inset = (key == "item" and frame ~= header) and 30 or 6
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", frame, "LEFT", x + inset, frame == total and 6 or 0)
      cell:SetWidth(width - inset - 6)
      cell:SetJustifyH(justify or "RIGHT")
      cell:Show()
    end
    x = x + width
  end
end

-- Data -----------------------------------------------------------------------

local function compute()
  local today = date("%Y-%m-%d")
  local tsm = Tsm.available()
  local list = {}
  for _, e in ipairs(db.items) do
    local d = tsm and Tsm.read(e.id) or { held = 0, posted = 0, bags = 0, bank = 0 }
    if tsm then Core.takeSnapshot(e, d.price, today) end
    local r = Core.row({ held = d.held, posted = d.posted, bags = d.bags, paid = d.paid, price = d.price, prev = e.snap and e.snap.prev,
      base = e.base, target = e.target }, db.dates, today)
    if tsm then e.base = r.base end
    r.entry, r.bags, r.bank = e, d.bags, d.bank
    list[#list + 1] = r
  end
  state.list, state.today, state.tsm = list, today, tsm
end

local function visible()
  if state.tab == "sell" then return state.list end
  local out = {}
  for _, r in ipairs(state.list) do
    if not r.target or r.toBuy > 0 then out[#out + 1] = r end
  end
  return out
end

local function dueToBuy(list)
  local out = {}
  for _, r in ipairs(list) do
    if r.toBuy > 0 then out[#out + 1] = r end
  end
  return out
end

local function firstDue()
  for _, r in ipairs(state.list) do
    if state.tab == "sell" and r.action == "sell" then return r end
    if state.tab == "buy" and r.toBuy > 0 then return r end
  end
end

local function fillRow(row, r)
  local e = r.entry
  row.r = r
  local name, _, quality = C_Item.GetItemInfo(e.id)
  if not name then C_Item.RequestLoadItemDataByID(e.id) end
  local q = quality and ITEM_QUALITY_COLORS[quality]
  row.icon:SetTexture(C_Item.GetItemIconByID(e.id))
  row.cells.item:SetText((q and q.hex or "|cffffffff") .. (name or ("item:" .. e.id)) .. "|r")
  local c = row.cells
  if not state.tsm then
    row.bar:Hide()
    for key, cell in pairs(c) do if key ~= "item" then cell:SetText(DASH) end end
    return
  end
  local buy = state.tab == "buy"
  row.bar:SetShown((buy and (r.toBuy > 0 or not r.target)) or (not buy and r.due > 0))
  c.held:SetText(format("%d", r.held))
  c.target:SetText(r.target and format("%d", r.target) or DASH)
  c.paid:SetText(r.paid and money(r.paid) or DASH)
  c.price:SetText(r.price and money(r.price) or DASH)
  c.today:SetText(r.change and signed(r.change, pct(r.change)) or DASH)
  c.breakEven:SetText(r.breakEven and money(r.breakEven) or DASH)
  c.worth:SetText(r.worth and money(r.worth) or DASH)
  c.profit:SetText(r.profit and signed(r.profit, money(r.profit, true)) or DASH)
  c.pct:SetText(r.pct and signed(r.pct, pct(r.pct)) or DASH)
  if buy then
    c.action:SetText(ORANGE .. (r.target and format(L.actBuy, r.toBuy) or L.actSetTarget) .. "|r")
  elseif r.action == "sell" then
    c.action:SetText(ORANGE .. format(L.actSell, r.n) .. "|r")
  elseif r.action == "fetch" then
    c.action:SetText(ORANGE .. format(L.actFetch, r.n) .. "|r")
  else
    c.action:SetText(DIM .. L.actHold .. "|r")
  end
end

function ns.render()
  if not db or not f:IsShown() then return end
  local tsm, list, buy = state.tsm, state.list, state.tab == "buy"
  sub:SetText(db.name .. ", " .. Core.range(db.dates[1], db.dates[4]))
  for key, b in pairs(tabs) do
    local on = key == state.tab
    b.bg:SetColorTexture(1, 1, 1, on and 0.14 or 0.07)
    b.line:SetShown(on)
    b.label:SetTextColor(on and 1 or 0.66, on and 1 or 0.66, on and 1 or 0.66)
  end

  local t = Core.totals(list)
  cards[1].value:SetText(tsm and money(t.invested) or DASH)
  cards[1].note:SetText(format(L.kinds, #list))
  cards[2].value:SetText(tsm and money(t.gross) or DASH)
  cards[2].note:SetText((not tsm and L.noPrices) or (#list == 0 and L.nothingToSellYet) or format(L.afterCut, money(t.worth)))
  cards[3].value:SetText((tsm and t.pct) and (signed(t.profit, money(t.profit, true)) .. "   " .. signed(t.pct, pct(t.pct))) or DASH)
  cards[3].note:SetText(tsm and L.againstPaid or L.noPrices)
  local step, note = Core.nextStep(db.dates, state.today, list)
  local stepColor = (step == L.stepHold and DIM) or (step == L.stepAdd and "|cffffffff") or ORANGE
  cards[4].value:SetText((tsm or #list == 0) and (stepColor .. step .. "|r") or DASH)
  cards[4].note:SetText(note)
  plan:SetText(format(L.plan, Core.shortDate(db.dates[1]), Core.shortDate(db.dates[2]), Core.shortDate(db.dates[3]),
    Core.shortDate(db.dates[4])))

  warn:SetShown(not tsm)
  header:ClearAllPoints()
  header:SetPoint("TOPLEFT", tsm and plan or warn, "BOTTOMLEFT", 0, -10)
  local cols = COLUMNS[state.tab]
  layout(header, cols)
  layout(total, cols)
  -- The Total label spans the item and the next columns, so it is never cut.
  total.cells.item:SetWidth(380)

  local shown = visible()
  state.offset = max(0, min(state.offset, #shown - ROWS))
  for i, row in ipairs(rows) do
    local r = shown[i + state.offset]
    if r then
      layout(row, cols)
      fillRow(row, r)
      row.targetButton:SetShown(buy and tsm)
      row:Show()
    else
      row:Hide()
    end
  end
  empty:SetShown(#list == 0)
  emptyText:SetShown(#list == 0)

  total:SetShown(#list > 0)
  local v = Core.totals(buy and dueToBuy(shown) or shown)
  local c = total.cells
  if buy then
    c.item:SetText(DIM .. L.total .. "|r    " .. format(L.totalBuy, v.buyLines, v.toBuy))
    totalSub:SetText(tsm and format(L.costs, money(v.buyCost)) or DASH)
  else
    c.item:SetText(DIM .. L.total .. "|r    " .. (tsm and format(L.totalSell, v.lines, money(v.invested))
      or format(L.totalSellNoPrice, v.lines)))
    totalSub:SetText(tsm and format(L.sellsForTotal, money(v.gross)) or DASH)
  end
  totalSub:ClearAllPoints()
  totalSub:SetPoint("TOPRIGHT", c.worth, "BOTTOMRIGHT", 0, -2)
  c.worth:SetText((tsm and v.priced) and money(v.worth) or DASH)
  c.profit:SetText((tsm and v.pct) and signed(v.profit, money(v.profit, true)) or DASH)
  c.pct:SetText((tsm and v.pct) and signed(v.pct, pct(v.pct)) or DASH)

  hint:SetText(buy and L.hintBuy or L.hintSell)
  checkButton:SetEnabled(tsm)
  local due = tsm and firstDue()
  actionButton:SetEnabled(due and true or false)
  actionButton:SetText((not tsm and L.tsmNeeded) or (due and (buy and L.buyAction or L.postAction))
    or (buy and L.nothingToBuy or L.nothingToSell))
end

local function refresh()
  if not db or not f:IsShown() then return end
  compute()
  ns.render()
end

-- Actions --------------------------------------------------------------------

local function auctionHouseOpen()
  if AuctionHouseFrame and AuctionHouseFrame:IsShown() then return true end
  chat(L.openAH)
end

local function findInBags(itemID)
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      if C_Container.GetContainerItemID(bag, slot) == itemID then return ItemLocation:CreateFromBagAndSlot(bag, slot) end
    end
  end
end

-- Posts at price now, rounded down to whole silver, for 24 hours: duration 3 on WoW Forever, whose durations are 2, 8 and 24 hours.
local function post(r, quantity)
  if not auctionHouseOpen() then return end
  if not r.price then return chat(L.noPrice) end
  local location = findInBags(r.entry.id)
  if not location then return chat(L.notInBags) end
  local unit = max(100, floor(r.price / 100) * 100)
  local status = C_AuctionHouse.GetItemCommodityStatus(location)
  if status == Enum.ItemCommodityStatus.Commodity then
    C_AuctionHouse.PostCommodity(location, 3, quantity, unit)
  elseif status == Enum.ItemCommodityStatus.Item then
    quantity = 1 -- shortcut: a non-commodity posts one per click; post stacks of unique items if it ever matters
    C_AuctionHouse.PostItem(location, 3, 1, nil, unit)
  else
    C_Item.RequestLoadItemDataByID(r.entry.id)
    return chat(L.tryAgain)
  end
  chat(format(L.posted, quantity, C_Item.GetItemInfo(r.entry.id) or r.entry.id, money(unit)))
end

local function search(itemID)
  if not auctionHouseOpen() then return end
  local name = C_Item.GetItemInfo(itemID)
  local bar = AuctionHouseFrame.SearchBar
  -- TSM's own auction window keeps Blizzard's shown but shrunk: the search runs there, out of sight.
  if TSM_API and select(2, pcall(TSM_API.IsUIVisible, "AUCTION")) == true then return chat(L.useDefaultAH) end
  if name and bar and bar.SetSearchText then
    bar:SetSearchText(name)
    bar:StartSearch()
  end
end

function ns.clickRow(r, button)
  if not r then return end
  if button == "RightButton" then
    for i, e in ipairs(db.items) do
      if e == r.entry then table.remove(db.items, i) end
    end
    chat(format(L.removed, C_Item.GetItemInfo(r.entry.id) or r.entry.id))
    return refresh()
  end
  if not state.tsm then return end
  if state.tab == "buy" then return search(r.entry.id) end
  if r.action == "sell" then
    post(r, IsAltKeyDown() and r.bags or r.n)
  elseif r.action == "fetch" then
    chat(L.notInBags)
  end
end

function ns.track(itemID)
  if not db or not itemID then return end
  for _, e in ipairs(db.items) do
    if e.id == itemID then return end
  end
  db.items[#db.items + 1] = { id = itemID }
  chat(format(L.added, C_Item.GetItemInfo(itemID) or itemID))
  refresh()
end

function ns.showTip(row, r)
  if not r then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(r.entry.id)
  if state.tsm then
    GameTooltip:AddDoubleLine(L.tipBags, format("%d", r.bags), 0.66, 0.66, 0.66, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.tipBank, format("%d", r.bank), 0.66, 0.66, 0.66, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.tipHeld, format("%d", r.held), 0.66, 0.66, 0.66, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.tipBase, format("%d", r.base), 0.66, 0.66, 0.66, 1, 1, 1)
    if r.early then GameTooltip:AddLine(L.tipEarly, 1, 0.71, 0) end
    if r.stop then GameTooltip:AddLine(L.tipStop, 1, 0.29, 0.29) end
  end
  GameTooltip:Show()
end

actionButton:SetScript("OnClick", function()
  local r = firstDue()
  if not r then return end
  if state.tab == "buy" then search(r.entry.id) else post(r, r.n) end
end)
checkButton:SetScript("OnClick", refresh)
f:SetScript("OnShow", refresh)
f:SetScript("OnMouseWheel", function(_, delta)
  state.offset = state.offset - delta
  ns.render()
end)

subButton:SetScript("OnClick", function()
  sub:Hide()
  titleEdit:SetText(Core.titleEditText(db.name, db.dates))
  titleEdit:Show()
  titleEdit:SetFocus()
end)
local function closeTitleEdit()
  titleEdit:ClearFocus()
  titleEdit:Hide()
  sub:Show()
end
titleEdit:SetScript("OnEscapePressed", closeTitleEdit)
titleEdit:SetScript("OnEnterPressed", function(self)
  local name, dates = Core.parseTitle(self:GetText())
  if not name then return chat(L.badTitle) end
  db.name, db.dates = name, dates
  closeTitleEdit()
  refresh()
end)

targetEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:Hide() end)
targetEdit:SetScript("OnEnterPressed", function(self)
  local n = tonumber(self:GetText())
  if n and self.entry then self.entry.target = n end
  self:ClearFocus()
  self:Hide()
  refresh()
end)

-- Shift-click on an item link while the window is open tracks the item.
local function onLink(link)
  if f:IsShown() and type(link) == "string" and not titleEdit:HasFocus() and not targetEdit:HasFocus() then
    local id = link:match("|Hitem:(%d+)")
    if id then ns.track(tonumber(id)) end
  end
end
if ChatFrameUtil and ChatFrameUtil.InsertLink then
  hooksecurefunc(ChatFrameUtil, "InsertLink", onLink)
elseif ChatEdit_InsertLink then
  hooksecurefunc("ChatEdit_InsertLink", onLink)
end

-- Events and slash command ---------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" then
    if arg ~= addonName then return end
    StockpileDB = StockpileDB or {}
    db = StockpileDB
    db.name = db.name or L.newStockpile
    db.dates = db.dates or { dayKey(7), dayKey(10), dayKey(14), dayKey(16) }
    db.items = db.items or {}
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    ns.render()
  else
    refresh()
  end
end)

SLASH_SELOSTOCKPILE1 = "/stockpile"
SlashCmdList.SELOSTOCKPILE = function() f:SetShown(not f:IsShown()) end
