local addonName, ns = ...
local L, Core, Tsm = ns.L, ns.Core, ns.Tsm
local format, floor, max, min = string.format, math.floor, math.max, math.min
local money, pct = Core.money, Core.pct

local W, H, ROW_H, ROWS, DEAL_H, DEALS = 1036, 600, 24, 15, 58, 5
local DIM, ORANGE, GREEN, RED, GREY, GOLD = "|cffa8a8a8", "|cffffb400", "|cff3fe03f", "|cffff4a4a", "|cff808080", "|cffffd100"
local DASH = GREY .. "—|r"
local C_BUY, C_SELL, C_SET = { 0.25, 0.88, 0.25 }, { 1, 0.82, 0 }, { 1, 0.71, 0 }

local db
local state = { tab = "deals", offset = 0, list = {}, sum = Core.summary({}), tsm = false }

local function signed(value, text) return (value >= 0 and GREEN or RED) .. text .. "|r" end
local function chat(msg) DEFAULT_CHAT_FRAME:AddMessage(msg) end

local function itemLabel(id)
  local name, _, quality = C_Item.GetItemInfo(id)
  if not name then C_Item.RequestLoadItemDataByID(id) end
  local q = quality and ITEM_QUALITY_COLORS[quality]
  return (q and q.hex or "|cffffffff") .. (name or ("item:" .. id)) .. "|r"
end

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

local function fill(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer)
  t:SetColorTexture(r, g, b, a or 1)
  return t
end

-- Band gauge: buy zone (green), sell zone (gold), price now (white tick), market value (thin blue line).
local function newGauge(parent, w, h)
  local g = CreateFrame("Frame", nil, parent)
  g:SetSize(w, h)
  fill(g, "BACKGROUND", 0.165, 0.165, 0.165):SetAllPoints()
  local bz = fill(g, "BORDER", C_BUY[1], C_BUY[2], C_BUY[3], 0.45)
  bz:SetPoint("TOPLEFT")
  bz:SetPoint("BOTTOMLEFT")
  bz:SetWidth(w * 0.30)
  local sz = fill(g, "BORDER", C_SELL[1], C_SELL[2], C_SELL[3], 0.45)
  sz:SetPoint("TOPRIGHT")
  sz:SetPoint("BOTTOMRIGHT")
  sz:SetWidth(w * 0.28)
  local ref = fill(g, "ARTWORK", 0.6, 0.67, 0.87)
  ref:SetSize(1, h + 4)
  local tick = fill(g, "OVERLAY", 1, 1, 1)
  tick:SetSize(3, h + 6)
  g.place = function(pos, refPos)
    tick:SetShown(pos ~= nil)
    if pos then tick:SetPoint("CENTER", g, "LEFT", pos * w, 0) end
    ref:SetShown(refPos ~= nil)
    if refPos then ref:SetPoint("CENTER", g, "LEFT", refPos * w, 0) end
  end
  return g
end

-- Stock meter: held against target.
local function newMeter(parent)
  local m = CreateFrame("Frame", nil, parent)
  m:SetSize(56, 6)
  fill(m, "BACKGROUND", 0.165, 0.165, 0.165):SetAllPoints()
  local bar = fill(m, "ARTWORK", 0.54, 0.71, 1)
  bar:SetPoint("TOPLEFT")
  bar:SetPoint("BOTTOMLEFT")
  m.place = function(ratio)
    bar:SetShown(ratio > 0)
    bar:SetWidth(max(1, min(1, ratio) * 56))
  end
  return m
end

local title = text(f, "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -11)
title:SetText(L.title)
local sub = text(f, "GameFontHighlightLarge")
sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
sub:SetText(L.subtitle)

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)

local tabs = {}
local function newTab(key, label, anchor)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(104, 26)
  if anchor then b:SetPoint("RIGHT", anchor, "LEFT", -8, 0) else b:SetPoint("TOPRIGHT", -44, -6) end
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.line = fill(b, "ARTWORK", 1, 0.82, 0)
  b.line:SetPoint("BOTTOMLEFT")
  b.line:SetPoint("BOTTOMRIGHT")
  b.line:SetHeight(2)
  b.label = text(b, "GameFontHighlight", "CENTER")
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetScript("OnClick", function() state.tab, state.offset = key, 0; ns.render() end)
  tabs[key] = b
  return b
end
newTab("deals", L.tabDeals, newTab("goods", L.tabGoods))
local badge = CreateFrame("Frame", nil, tabs.deals)
badge:SetSize(20, 14)
badge:SetPoint("LEFT", tabs.deals.label, "RIGHT", 6, 0)
fill(badge, "BACKGROUND", 1, 0.71, 0):SetAllPoints()
badge.text = text(badge, "GameFontNormalSmall", "CENTER")
badge.text:SetPoint("CENTER")
badge.text:SetTextColor(0, 0, 0)
badge.text:SetShadowOffset(0, 0)

local cards = {}
local CARD_W = (W - 32 - 30) / 4
for i, label in ipairs({ L.cardBuy, L.cardSell, L.cardProfit, L.cardStock }) do
  local c = CreateFrame("Frame", nil, f)
  c:SetSize(CARD_W, 66)
  c:SetPoint("TOPLEFT", 16 + (i - 1) * (CARD_W + 10), -42)
  c.bg = c:CreateTexture(nil, "BACKGROUND")
  c.bg:SetAllPoints()
  c.edge = c:CreateTexture(nil, "ARTWORK")
  c.edge:SetPoint("TOPLEFT")
  c.edge:SetPoint("BOTTOMLEFT")
  c.edge:SetWidth(2)
  c.label = text(c, "GameFontDisableSmall")
  c.label:SetPoint("TOPLEFT", 12, -8)
  c.label:SetText(label:upper())
  c.value = text(c, "GameFontHighlightLarge")
  c.value:SetPoint("TOPLEFT", c.label, "BOTTOMLEFT", 0, -5)
  c.note = text(c, "GameFontDisableSmall")
  c.note:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -5)
  c.note:SetWidth(CARD_W - 20)
  -- A card lit green (buy) or gold (sell) when it holds deals, grey otherwise.
  c.paint = function(color)
    if color then
      c.bg:SetColorTexture(color[1], color[2], color[3], 0.10)
      c.edge:SetColorTexture(color[1], color[2], color[3])
    else
      c.bg:SetColorTexture(1, 1, 1, 0.06)
      c.edge:SetColorTexture(0.29, 0.29, 0.29)
    end
  end
  cards[i] = c
end

local warn = CreateFrame("Frame", nil, f)
warn:SetPoint("TOPLEFT", 16, -116)
warn:SetSize(W - 32, 32)
fill(warn, "BACKGROUND", 0.63, 0.08, 0.04, 0.25):SetAllPoints()
local warnBar = fill(warn, "ARTWORK", 1, 0.29, 0.29)
warnBar:SetPoint("TOPLEFT")
warnBar:SetPoint("BOTTOMLEFT")
warnBar:SetWidth(3)
local warnText = text(warn, "GameFontHighlight")
warnText:SetPoint("LEFT", 12, 0)
warnText:SetText(L.tsmMissing)

-- The top of the tab's content: under the cards, or under the TSM banner.
local content = CreateFrame("Frame", nil, f)
content:SetSize(W - 32, 1)

local function onDrop()
  local kind, id = GetCursorInfo()
  if kind == "item" then
    ClearCursor()
    ns.track(id)
  end
end
f:SetScript("OnReceiveDrag", onDrop)
f:SetScript("OnMouseUp", onDrop)

local empty = CreateFrame("Frame", nil, f)
empty:SetSize(600, 110)
empty:SetPoint("TOP", content, "TOP", 0, -26)
fill(empty, "BACKGROUND", 1, 1, 1, 0.03):SetAllPoints()
local emptyTitle = text(empty, "GameFontNormalLarge", "CENTER")
emptyTitle:SetPoint("TOP", 0, -16)
emptyTitle:SetText(L.emptyTitle)
local emptyText = text(empty, "GameFontHighlight", "CENTER")
emptyText:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -8)
emptyText:SetWidth(570)
emptyText:SetWordWrap(true)
emptyText:SetText(L.emptyText)

-- Deals tab: Buy now | Sell now ---------------------------------------------------

local COL_W = (W - 32 - 14) / 2
local columns = {}
for i, kind in ipairs({ "buy", "sell" }) do
  local col = CreateFrame("Frame", nil, f)
  col:SetSize(COL_W, 24 + DEALS * (DEAL_H + 6))
  col:SetPoint("TOPLEFT", content, "TOPLEFT", (i - 1) * (COL_W + 14), 0)
  local color = kind == "buy" and C_BUY or C_SELL
  local t = text(col, "GameFontNormal")
  t:SetPoint("TOPLEFT", 0, 0)
  t:SetText(kind == "buy" and L.colBuy or L.colSell)
  t:SetTextColor(color[1], color[2], color[3])
  local note = text(col, "GameFontDisableSmall", "RIGHT")
  note:SetPoint("TOPRIGHT", 0, -2)
  note:SetText(kind == "buy" and L.colBuyNote or L.colSellNote)
  local line = fill(col, "ARTWORK", 0.2, 0.2, 0.2)
  line:SetPoint("TOPLEFT", 0, -18)
  line:SetPoint("TOPRIGHT", 0, -18)
  line:SetHeight(1)
  col.empty = text(col, "GameFontDisable", "CENTER")
  col.empty:SetPoint("TOP", 0, -44)
  col.empty:SetWidth(COL_W - 20)
  col.empty:SetWordWrap(true)
  col.cards = {}
  for j = 1, DEALS do
    local d = CreateFrame("Button", nil, col)
    d:SetSize(COL_W, DEAL_H)
    d:SetPoint("TOPLEFT", 0, -24 - (j - 1) * (DEAL_H + 6))
    fill(d, "BACKGROUND", 1, 1, 1, 0.04):SetAllPoints()
    local edge = fill(d, "ARTWORK", color[1], color[2], color[3])
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(16, 16)
    d.icon:SetPoint("TOPLEFT", 10, -5)
    d.name = text(d, "GameFontHighlight")
    d.name:SetPoint("LEFT", d.icon, "RIGHT", 6, 0)
    d.qty = text(d, "GameFontNormal", "RIGHT")
    d.qty:SetPoint("TOPRIGHT", -122, -7)
    d.qty:SetTextColor(color[1], color[2], color[3])
    d.gauge = newGauge(d, 110, 8)
    d.gauge:SetPoint("TOPLEFT", 10, -27)
    d.price = text(d, "GameFontHighlightSmall")
    d.price:SetPoint("LEFT", d.gauge, "RIGHT", 8, 0)
    d.info = text(d, "GameFontHighlightSmall")
    d.info:SetPoint("TOPLEFT", 10, -41)
    d.meter = newMeter(d)
    d.meter:SetPoint("LEFT", d.info, "RIGHT", 6, 0)
    d.go = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    d.go:SetSize(104, 22)
    d.go:SetPoint("TOPRIGHT", -8, -8)
    d.gain = text(d, "GameFontHighlightSmall", "CENTER")
    d.gain:SetPoint("TOP", d.go, "BOTTOM", 0, -4)
    d.go:SetScript("OnClick", function() ns.act(d.r) end)
    d:SetScript("OnEnter", function(self) ns.showTip(self, self.r) end)
    d:SetScript("OnLeave", GameTooltip_Hide)
    d:SetScript("OnReceiveDrag", onDrop)
    col.cards[j] = d
  end
  columns[kind] = col
end

local strip = CreateFrame("Frame", nil, f)
strip:SetSize(W - 32, 22)
strip:SetPoint("BOTTOMLEFT", 16, 48)
fill(strip, "BACKGROUND", 1, 1, 1, 0.03):SetAllPoints()
local stripText = text(strip, "GameFontHighlightSmall")
stripText:SetPoint("LEFT", 10, 0)
stripText:SetWidth(W - 52)

-- Goods tab: every tracked item -----------------------------------------------------

local COLS = { { "item", 210, "LEFT" }, { "stock", 140 }, { "buy", 75 }, { "price", 80 }, { "sell", 75 },
  { "gauge", 160, "CENTER" }, { "signal", 100, "CENTER" }, { "paid", 80 }, { "profit", 84 } }
local HEADERS = { item = L.colItem, stock = L.colStock, buy = GREEN .. L.colBuyUnder .. "|r", price = L.colPrice,
  sell = GOLD .. L.colSellOver .. "|r", gauge = L.colGauge, signal = L.colSignal, paid = L.colPaid, profit = L.colProfit }
local COLX = {}
do
  local x = 0
  for _, col in ipairs(COLS) do COLX[col[1]] = x; x = x + col[2] end
end

local goods = CreateFrame("Frame", nil, f)
goods:SetSize(W - 32, 20 + ROWS * ROW_H)
goods:SetPoint("TOPLEFT", content, "TOPLEFT")

-- Lays the columns on a row-like frame: each cell inset 6 px, the item name after the bar and the icon.
local function layout(frame, cells)
  for _, col in ipairs(COLS) do
    local key, width, justify = col[1], col[2], col[3]
    local inset = key == "item" and 30 or 6
    cells[key]:SetPoint("LEFT", frame, "LEFT", COLX[key] + inset, 0)
    cells[key]:SetWidth(width - inset - 6)
    cells[key]:SetJustifyH(justify or "RIGHT")
  end
end

local header = CreateFrame("Frame", nil, goods)
header:SetSize(W - 32, 20)
header:SetPoint("TOPLEFT")
local headerCells = {}
for key, label in pairs(HEADERS) do
  headerCells[key] = text(header, "GameFontDisableSmall")
  headerCells[key]:SetText(label:upper())
end
layout(header, headerCells)

local rows = {}
for i = 1, ROWS do
  local row = CreateFrame("Button", nil, goods)
  row:SetSize(W - 32, ROW_H)
  row:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * ROW_H)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  fill(row, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
  row.bar = row:CreateTexture(nil, "ARTWORK")
  row.bar:SetSize(4, 18)
  row.bar:SetPoint("LEFT")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 8, 0)
  row.cells = {}
  for key in pairs(HEADERS) do row.cells[key] = text(row, "GameFontHighlight") end
  layout(row, row.cells)
  -- Stock: the count, then the meter at the right of the cell.
  row.cells.stock:SetFontObject(GameFontHighlightSmall)
  row.cells.stock:SetWidth(140 - 12 - 62)
  row.meter = newMeter(row)
  row.meter:SetPoint("LEFT", row, "LEFT", COLX.stock + 140 - 62, 0)
  row.gauge = newGauge(row, 150, 10)
  row.gauge:SetPoint("LEFT", row, "LEFT", COLX.gauge + 5, 0)
  row.pill = fill(row, "BORDER", 1, 1, 1)
  row.pill:SetSize(80, 18)
  row.pill:SetPoint("LEFT", row, "LEFT", COLX.signal + 10, 0)
  row:SetScript("OnReceiveDrag", onDrop)
  row:SetScript("OnClick", function(self, button)
    if GetCursorInfo() then return onDrop() end
    ns.clickRow(self.r, button)
  end)
  row:SetScript("OnEnter", function(self) ns.showTip(self, self.r) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  rows[i] = row
end

-- Footer ------------------------------------------------------------------------

local footLine = fill(f, "ARTWORK", 0.2, 0.2, 0.2)
footLine:SetPoint("BOTTOMLEFT", 16, 40)
footLine:SetPoint("BOTTOMRIGHT", -16, 40)
footLine:SetHeight(1)
local hint = text(f, "GameFontHighlightSmall")
hint:SetPoint("BOTTOMLEFT", 16, 10)
hint:SetWidth(W - 32 - 180)
hint:SetWordWrap(true)
local checkButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
checkButton:SetSize(156, 24)
checkButton:SetPoint("BOTTOMRIGHT", -16, 10)

-- Data -----------------------------------------------------------------------

local function compute()
  local tsm = Tsm.available()
  local list = {}
  for _, e in ipairs(db.items) do
    local d = tsm and Tsm.read(e.id) or { held = 0, bags = 0, bank = 0 }
    local r = Core.row({ held = d.held, posted = d.posted, bags = d.bags, bank = d.bank, price = d.price, paid = d.paid,
      buyUnder = e.buyUnder, sellOver = e.sellOver, target = e.target })
    r.entry, r.market, r.region, r.lowest = e, d.market, d.region, d.lowest
    list[#list + 1] = r
  end
  state.list, state.sum, state.tsm = Core.sortGoods(list), Core.summary(list), tsm
end

local function deals(kind)
  local out = {}
  for _, r in ipairs(state.list) do
    if r.signal == kind then out[#out + 1] = r end
  end
  return out
end

local function fillDeal(d, r)
  d.r = r
  d.icon:SetTexture(C_Item.GetItemIconByID(r.entry.id))
  d.name:SetText(itemLabel(r.entry.id))
  d.gauge.place(r.gauge)
  local band = GREEN .. pct(r.band) .. "|r"
  if r.signal == "buy" then
    d.qty:SetText(format(L.sigBuy, r.n))
    d.price:SetText(format(L.priceBuy, money(r.price), money(r.buyUnder), band))
    d.info:SetText(format(L.stockCost, r.held, r.target, money(r.cost)))
    d.meter.place(r.held / r.target)
    d.meter:Show()
    d.go:SetText(format(L.sigBuy, r.n))
    d.gain:SetText(GREEN .. format(L.gainAt, money(r.gain, true), money(r.sellOver)) .. "|r")
  else
    d.qty:SetText(format(L.sigSell, r.n))
    d.price:SetText(format(L.priceSell, money(r.price), money(r.sellOver), band))
    d.info:SetText(DIM .. format(L.inBags, r.bags) .. (r.bank > 0 and format(L.inBank, r.bank) or "")
      .. (r.paid and format(L.paidEach, money(r.paid)) or "") .. "|r")
    d.meter:Hide()
    d.go:SetText((r.post > 0 and format(L.post, r.post)) or (r.bank > 0 and L.inTheBank) or L.elsewhere)
    local gain = r.gain and money(r.gain, true)
    d.gain:SetText(gain and signed(r.gain, r.post < r.n and format(L.gainOn, gain, r.n) or gain) or "")
  end
end

local PILL = { buy = C_BUY, sell = C_SELL }

local function fillRow(row, r)
  local tsm, c = state.tsm, row.cells
  row.r = r
  row.icon:SetTexture(C_Item.GetItemIconByID(r.entry.id))
  c.item:SetText(itemLabel(r.entry.id))
  local target = r.target and format("%d", r.target) or DIM .. "—|r"
  c.stock:SetText((tsm and format("%d", r.held) or DASH) .. " / " .. target)
  local metered = tsm and r.target and r.target > 0
  row.meter:SetShown(metered)
  if metered then row.meter.place(r.held / r.target) end
  c.buy:SetText(r.buyUnder and money(r.buyUnder) or DASH)
  c.sell:SetText(r.sellOver and money(r.sellOver) or DASH)
  c.price:SetText(r.price and money(r.price) or DASH)
  row.gauge:SetShown(r.gauge ~= nil)
  if r.gauge then row.gauge.place(r.gauge) end
  c.gauge:SetText((r.gauge and "") or (r.signal == "set" and GREY .. L.noBands .. "|r") or DASH)
  local color = PILL[r.signal]
  row.pill:SetShown(color ~= nil)
  if color then row.pill:SetColorTexture(color[1], color[2], color[3]) end
  if r.signal == "buy" then
    c.signal:SetText("|cff000000" .. format(L.sigBuy, r.n) .. "|r")
  elseif r.signal == "sell" then
    c.signal:SetText("|cff000000" .. format(L.sigSell, r.n) .. "|r")
  elseif r.signal == "wait" then
    c.signal:SetText(DIM .. L.sigWait .. "|r")
  elseif r.signal == "set" then
    c.signal:SetText(ORANGE .. L.sigSet .. "|r")
  else
    c.signal:SetText(DASH)
  end
  local bar = (r.signal == "set" and C_SET) or color
  row.bar:SetShown(bar ~= nil)
  if bar then row.bar:SetColorTexture(bar[1], bar[2], bar[3]) end
  c.paid:SetText(r.paid and money(r.paid) or DASH)
  c.profit:SetText(r.profit and signed(r.profit, money(r.profit, true)) or DASH)
end

local function fillCards(t, tsm, n)
  local buy, sell, profit, stock = cards[1], cards[2], cards[3], cards[4]
  local idle = (not tsm and L.noPrices) or (n == 0 and L.trackForDeals)
  buy.paint(tsm and t.buys > 0 and C_BUY)
  sell.paint(tsm and t.sells > 0 and C_SELL)
  if not tsm then
    buy.value:SetText(DASH)
    sell.value:SetText(DASH)
  else
    buy.value:SetText(t.buys > 0 and GREEN .. format(L.dealsCost, t.buys, money(t.buyCost)) .. "|r" or format(L.deals, 0))
    sell.value:SetText(t.sells > 0 and GOLD .. format(L.dealsCost, t.sells, money(t.sellWorth)) .. "|r" or format(L.deals, 0))
  end
  buy.note:SetText(idle or (t.buys > 0 and format(L.carry, money(GetMoney()))) or L.noBuyDeal)
  sell.note:SetText(idle or (t.sells > 0 and L.reachesYou) or L.noSellDeal)
  local waiting = t.sellGain + t.buyGain
  local active = tsm and t.buys + t.sells > 0
  profit.paint(nil)
  profit.value:SetText(active and signed(waiting, money(waiting, true)) or DASH)
  profit.note:SetText((not tsm and L.noPrices) or (n == 0 and L.nothingTracked) or (not active and L.nothingToDo)
    or format(L.profitNote, money(t.sellGain, true), money(t.buyGain, true)))
  stock.paint(nil)
  if not tsm then
    stock.value:SetText(DASH)
    stock.note:SetText(format(L.goods, n))
  elseif n == 0 then
    stock.value:SetText(money(0))
    stock.note:SetText(format(L.goods, 0))
  else
    stock.value:SetText(money(t.worth) .. (t.pct and "   " .. signed(t.pct, pct(t.pct)) or ""))
    stock.note:SetText(format(L.stockNote, money(t.paid), n))
  end
end

local function nearText(near)
  local parts = {}
  for _, r in ipairs(near) do
    parts[#parts + 1] = format(r.nearKind == "buy" and L.nearBuy or L.nearSell, itemLabel(r.entry.id), floor(r.near * 100 + 0.5))
  end
  return L.almost .. table.concat(parts, DIM .. " · |r")
end

function ns.render()
  if not db or not f:IsShown() then return end
  local tsm, list, t, onDeals = state.tsm, state.list, state.sum, state.tab == "deals"
  local n = #list
  for key, b in pairs(tabs) do
    local on = key == state.tab
    b.bg:SetColorTexture(1, 1, 1, on and 0.14 or 0.07)
    b.line:SetShown(on)
    b.label:SetTextColor(on and 1 or 0.66, on and 1 or 0.66, on and 1 or 0.66)
  end
  local count = t.buys + t.sells
  badge:SetShown(tsm and count > 0)
  badge.text:SetText(format("%d", count))
  fillCards(t, tsm, n)

  warn:SetShown(not tsm)
  content:ClearAllPoints()
  content:SetPoint("TOPLEFT", 16, tsm and -118 or -158)
  empty:SetShown(n == 0)

  local buys, sells = deals("buy"), deals("sell")
  local showDeals = onDeals and n > 0
  if onDeals then state.offset = max(0, min(state.offset, max(#buys, #sells) - DEALS)) end
  for kind, col in pairs(columns) do
    col:SetShown(showDeals)
    local shown = kind == "buy" and buys or sells
    col.empty:SetShown(#shown == 0)
    col.empty:SetText((not tsm and L.noPrices) or (kind == "buy" and L.noBuyText) or L.noSellText)
    for j, d in ipairs(col.cards) do
      local r = shown[j + state.offset]
      d:SetShown(r ~= nil)
      if r then fillDeal(d, r) end
    end
  end
  strip:SetShown(showDeals and tsm and #t.near > 0)
  stripText:SetText(nearText(t.near))

  goods:SetShown(not onDeals and n > 0)
  if not onDeals then
    state.offset = max(0, min(state.offset, n - ROWS))
    for i, row in ipairs(rows) do
      local r = list[i + state.offset]
      row:SetShown(r ~= nil)
      if r then fillRow(row, r) end
    end
  end

  hint:SetText((n == 0 and L.hintFirst) or (not tsm and L.hintNoTsm) or (onDeals and L.hintDeals) or L.hintGoods)
  checkButton:SetEnabled(tsm and n > 0)
  checkButton:SetText(tsm and L.checkPrices or L.tsmNeeded)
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

-- A deal's button: Buy searches the item, Post sells what is in the bags, at most the deal's N.
function ns.act(r)
  if not r then return end
  if r.signal == "buy" then return search(r.entry.id) end
  post(r, r.post)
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

function ns.showTip(owner, r)
  if not r then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(r.entry.id)
  if state.tsm then
    GameTooltip:AddDoubleLine(L.tipBags, format("%d", r.bags), 0.66, 0.66, 0.66, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.tipBank, format("%d", r.bank), 0.66, 0.66, 0.66, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.tipHeld, format("%d", r.held), 0.66, 0.66, 0.66, 1, 1, 1)
  end
  GameTooltip:Show()
end

-- Band editor ------------------------------------------------------------------

local veil = CreateFrame("Frame", nil, f)
veil:SetAllPoints()
veil:SetFrameLevel(f:GetFrameLevel() + 50)
veil:EnableMouse(true)
veil:EnableMouseWheel(true)   -- the list under the editor does not scroll
veil:SetScript("OnMouseWheel", function() end)
fill(veil, "BACKGROUND", 0, 0, 0, 0.6):SetAllPoints()
veil:Hide()

local dlg = CreateFrame("Frame", nil, veil, "BackdropTemplate")
dlg:SetSize(500, 318)
dlg:SetPoint("TOP", 0, -56)
dlg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
dlg:SetBackdropColor(0.04, 0.04, 0.047, 0.97)
dlg:SetBackdropBorderColor(0.35, 0.29, 0.125, 1)
local dlgIcon = dlg:CreateTexture(nil, "ARTWORK")
dlgIcon:SetSize(18, 18)
dlgIcon:SetPoint("TOPLEFT", 16, -14)
local dlgName = text(dlg, "GameFontHighlightLarge")
dlgName:SetPoint("LEFT", dlgIcon, "RIGHT", 6, 0)
local dlgClose = CreateFrame("Button", nil, dlg, "UIPanelCloseButton")
dlgClose:SetPoint("TOPRIGHT", -4, -4)

local refs = {}
for i, label in ipairs({ L.marketValue, L.regionAvg, L.lowest }) do
  local box = CreateFrame("Frame", nil, dlg)
  box:SetSize(152, 34)
  box:SetPoint("TOPLEFT", 16 + (i - 1) * 158, -42)
  fill(box, "BACKGROUND", 1, 1, 1, 0.05):SetAllPoints()
  local k = text(box, "GameFontDisableSmall")
  k:SetPoint("TOPLEFT", 8, -5)
  k:SetText(label:upper())
  box.value = text(box, "GameFontHighlight")
  box.value:SetPoint("TOPLEFT", k, "BOTTOMLEFT", 0, -3)
  refs[i] = box
end

local dlgGauge = newGauge(dlg, 468, 14)
dlgGauge:SetPoint("TOPLEFT", 16, -88)
for _, item in ipairs({ { L.buyZone, "LEFT", C_BUY }, { L.gaugeLegend, "" }, { L.sellZone, "RIGHT", C_SELL } }) do
  local fs = text(dlg, "GameFontDisableSmall", item[2] == "" and "CENTER" or item[2])
  fs:SetPoint("TOP" .. item[2], dlgGauge, "BOTTOM" .. item[2], 0, -3)
  fs:SetText(item[1])
  if item[3] then fs:SetTextColor(item[3][1], item[3][2], item[3][3]) end
end

local fields = {}
for i, item in ipairs({ { "buy", L.fldBuy, C_BUY }, { "sell", L.fldSell, C_SELL }, { "target", L.fldTarget } }) do
  local y = -126 - (i - 1) * 28
  local k = text(dlg, "GameFontHighlight")
  k:SetPoint("TOPLEFT", 16, y - 4)
  k:SetText(item[2])
  local color = item[3] or { 0.66, 0.66, 0.66 }
  k:SetTextColor(color[1], color[2], color[3])
  local box = CreateFrame("EditBox", nil, dlg, "InputBoxTemplate")
  box:SetSize(110, 20)
  box:SetPoint("TOPLEFT", 126, y)
  box:SetAutoFocus(false)
  box:SetJustifyH("RIGHT")
  if item[1] == "target" then box:SetNumeric(true) end
  box.hint = text(dlg, "GameFontDisableSmall")
  box.hint:SetPoint("LEFT", box, "RIGHT", 12, 0)
  fields[item[1]] = box
  fields[i] = box
end

local marginBox = CreateFrame("Frame", nil, dlg)
marginBox:SetSize(468, 40)
marginBox:SetPoint("TOPLEFT", 16, -214)
local marginBg = marginBox:CreateTexture(nil, "BACKGROUND")
marginBg:SetAllPoints()
local marginEdge = marginBox:CreateTexture(nil, "ARTWORK")
marginEdge:SetPoint("TOPLEFT")
marginEdge:SetPoint("BOTTOMLEFT")
marginEdge:SetWidth(2)
local marginText = text(marginBox, "GameFontHighlightSmall")
marginText:SetPoint("LEFT", 10, 0)
marginText:SetWidth(450)
marginText:SetWordWrap(true)

local function dlgButton(label, width)
  local b = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate")
  b:SetSize(width, 24)
  b:SetText(label)
  return b
end
local suggestButton = dlgButton(L.suggest, 150)
suggestButton:SetPoint("BOTTOMLEFT", 16, 14)
local saveButton = dlgButton(L.save, 110)
saveButton:SetPoint("BOTTOMRIGHT", -16, 14)
local cancelButton = dlgButton(L.cancel, 110)
cancelButton:SetPoint("RIGHT", saveButton, "LEFT", -8, 0)

local editing   -- the row whose bands are open

local function readFields()
  return Core.parseMoney(fields.buy:GetText()), Core.parseMoney(fields.sell:GetText()), tonumber(fields.target:GetText())
end

local function ofMarket(value)
  local m = editing and editing.market
  return (m and m > 0 and value) and format(L.ofMarket, floor(value / m * 100 + 0.5)) or ""
end

-- Hints, margin and gauge follow what is typed; Save waits for valid bands.
local function updateEditor()
  if not editing then return end
  local buy, sell, target = readFields()
  local err = Core.bandError(buy, sell, target)
  fields.buy.hint:SetText(ofMarket(buy))
  fields.sell.hint:SetText(ofMarket(sell))
  fields.target.hint:SetText(state.tsm and format(L.youHold, editing.held) or "")
  local good = buy and sell and buy < sell
  local price, market = editing.price, editing.market
  dlgGauge.place(good and price and Core.gaugePos(price, buy, sell) or nil,
    good and market and Core.gaugePos(market, buy, sell) or nil)
  local color = err and { 1, 0.29, 0.29 } or C_BUY
  marginBg:SetColorTexture(color[1], color[2], color[3], 0.08)
  marginEdge:SetColorTexture(color[1], color[2], color[3])
  if err then
    marginText:SetText(RED .. L[err] .. "|r")
  else
    local each, ratio = Core.margin(buy, sell)
    local line = format(L.marginEach, money(buy), money(sell), GREEN .. money(each, true) .. "|r", GREEN .. pct(ratio) .. "|r")
    if target > 0 then line = line .. "\n" .. format(L.marginTarget, target, GREEN .. money(each * target, true) .. "|r") end
    marginText:SetText(line)
  end
  saveButton:SetEnabled(err == nil)
end

local function closeEditor()
  for _, box in ipairs(fields) do box:ClearFocus() end
  editing = nil
  veil:Hide()
end

local function saveEditor()
  local buy, sell, target = readFields()
  if not editing or Core.bandError(buy, sell, target) then return end
  editing.entry.buyUnder, editing.entry.sellOver, editing.entry.target = buy, sell, target
  closeEditor()
  refresh()
end

local function suggestBands()
  local buy, sell = Core.suggest(editing.market, editing.region)
  if not buy then return end
  fields.buy:SetText(Core.moneyText(buy))
  fields.sell:SetText(Core.moneyText(sell))
end

-- Opens on a row: its bands, else the suggestion from TSM; its target, else what is held.
local function openEditor(r)
  editing = r
  local e = r.entry
  dlgIcon:SetTexture(C_Item.GetItemIconByID(e.id))
  dlgName:SetText(itemLabel(e.id))
  for i, value in ipairs({ r.market or false, r.region or false, r.lowest or false }) do
    refs[i].value:SetText(value and money(value) or DASH)
  end
  fields.buy:SetText(e.buyUnder and Core.moneyText(e.buyUnder) or "")
  fields.sell:SetText(e.sellOver and Core.moneyText(e.sellOver) or "")
  if not (e.buyUnder and e.sellOver) then suggestBands() end
  fields.target:SetText(format("%d", e.target or r.held))
  suggestButton:SetEnabled(Core.suggest(r.market, r.region) ~= nil)
  veil:Show()
  updateEditor()
  fields.target:SetFocus()
end

for i, box in ipairs(fields) do
  box:SetScript("OnTextChanged", updateEditor)
  box:SetScript("OnEnterPressed", saveEditor)
  box:SetScript("OnEscapePressed", closeEditor)
  box:SetScript("OnTabPressed", function() fields[i % #fields + 1]:SetFocus() end)
end
suggestButton:SetScript("OnClick", suggestBands)
saveButton:SetScript("OnClick", saveEditor)
cancelButton:SetScript("OnClick", closeEditor)
dlgClose:SetScript("OnClick", closeEditor)

function ns.clickRow(r, button)
  if not r then return end
  if button == "RightButton" then
    for i, e in ipairs(db.items) do
      if e == r.entry then table.remove(db.items, i) end
    end
    chat(format(L.removed, C_Item.GetItemInfo(r.entry.id) or r.entry.id))
    return refresh()
  end
  openEditor(r)
end

checkButton:SetScript("OnClick", refresh)
f:SetScript("OnShow", refresh)
f:SetScript("OnHide", closeEditor)
f:SetScript("OnMouseWheel", function(_, delta)
  state.offset = state.offset - delta
  ns.render()
end)

-- Shift-click on an item link while the window is open tracks the item.
local function onLink(link)
  if f:IsShown() and type(link) == "string" and not veil:IsShown() then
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
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" then
    if arg ~= addonName then return end
    -- Saved items keep their id and target; the former plan's name and dates are no longer read.
    StockpileDB = StockpileDB or {}
    db = StockpileDB
    db.items = db.items or {}
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    ns.render()
  elseif event == "AUCTION_HOUSE_SHOW" then
    if not db or not Tsm.available() then return end
    compute()
    local t = state.sum
    if t.buys + t.sells > 0 then chat(format(L.ahDeals, t.buys, t.sells)) end
    ns.render()
  else
    refresh()
  end
end)

SLASH_SELOSTOCKPILE1 = "/stockpile"
SlashCmdList.SELOSTOCKPILE = function() f:SetShown(not f:IsShown()) end
