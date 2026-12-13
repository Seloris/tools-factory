local addonName, ns = ...
local L, Core, Tsm, Scan = ns.L, ns.Core, ns.Tsm, ns.Scan
local format, floor, max, min = string.format, math.floor, math.max, math.min
local money, pct = Core.money, Core.pct

local W, H, ROW_H, ROWS, DEAL_H, DEALS = 1202, 600, 24, 15, 65, 5
local DIM, ORANGE, GREEN, RED, GREY, GOLD = "|cffa8a8a8", "|cffffb400", "|cff3fe03f", "|cffff4a4a", "|cff808080", "|cffffd100"
local DASH = GREY .. "—|r"
local C_BUY, C_SELL, C_SET = { 0.25, 0.88, 0.25 }, { 1, 0.82, 0 }, { 1, 0.71, 0 }
local C_HOME, C_BW = { 0.54, 0.71, 1 }, { 0.78, 0.61, 0.23 }
local BLACKWATER = "Blackwater"

local db
-- house: the open auction house's ("Horde", "Alliance" or "Blackwater"), nil when closed; scanned: items read so far.
-- picks: the flips ticked for the next flip, by item id, for the session; histOpen: the History lines opened, by flip id.
-- loaded: when the UI loaded, TSM's prices with it.
local state = { tab = "deals", offset = 0, list = {}, sum = Core.summary({}), tsm = false, flip = Core.flips({}, {}, {}),
  picks = {}, histOpen = {}, loaded = time() }

local function signed(value, text) return (value >= 0 and GREEN or RED) .. text .. "|r" end
local function chat(msg) DEFAULT_CHAT_FRAME:AddMessage(msg) end

-- The market indicator's word in its colour (Core.market), « — » without one.
local MARKET = { hot = GREEN, good = GOLD, slow = ORANGE, trap = RED, cheap = "|cff8ab5ff", normal = DIM }
local function marketWord(m) return m and MARKET[m.kind] .. L[m.kind] .. "|r" or DASH end
-- The flip indicator's word in its colour (Core.flipKind).
local FLIP = { quick = GREEN, good = GOLD, slow = ORANGE, trap = RED }
local function flipWord(kind) return FLIP[kind] .. L[kind] .. "|r" end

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

-- Copy to TSM: a box holding an import string, selected for Ctrl+C (an addon cannot write the clipboard); typing cannot
-- change it; Escape, Enter and the close button call d.onClose; a click beside the box gives it its focus back.
local function newCopyDialog(parent, width, title, hint)
  local d = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  d:SetSize(width, 104)
  d:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  d:SetBackdropColor(0.04, 0.04, 0.047, 0.97)
  d:SetBackdropBorderColor(0.35, 0.29, 0.125, 1)
  d:EnableMouse(true)
  local head = text(d, "GameFontHighlightLarge")
  head:SetPoint("TOPLEFT", 16, -14)
  head:SetText(title)
  local x = CreateFrame("Button", nil, d, "UIPanelCloseButton")
  x:SetPoint("TOPRIGHT", -4, -4)
  local box = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
  box:SetSize(width - 38, 20)
  box:SetPoint("TOPLEFT", 22, -42)
  box:SetAutoFocus(false)
  local help = text(d, "GameFontHighlightSmall")
  help:SetPoint("TOPLEFT", 16, -70)
  help:SetWidth(width - 32)
  help:SetWordWrap(true)
  help:SetText(hint)
  d.box = box
  d.onClose = function()
    box:ClearFocus()
    d:Hide()
  end
  function d.open(s)   -- its parent shown first, or the box cannot take the focus
    box.value = s
    box:SetText(s)
    d:Show()
    box:SetFocus()
    box:HighlightText()
  end
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput then
      self:SetText(self.value)
      self:HighlightText()
    end
  end)
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  box:SetScript("OnMouseUp", box.HighlightText)
  box:SetScript("OnEscapePressed", function() d.onClose() end)
  box:SetScript("OnEnterPressed", function() d.onClose() end)
  x:SetScript("OnClick", function() d.onClose() end)
  d:SetScript("OnMouseDown", function() box:SetFocus() end)
  d:Hide()
  return d
end

-- Resize grip in a window's bottom-right corner, the game's own look: dragging it resizes the window between its default
-- size (minW, minH) and the screen, its top-left corner staying put; a double-click restores the default size; onDone
-- saves the size.
local function newGrip(frame, minW, minH, onDone)
  frame:SetResizable(true)
  if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end   -- the addon saves it, not the game's layout cache
  local g = CreateFrame("Button", nil, frame)
  g:SetSize(16, 16)
  g:SetPoint("BOTTOMRIGHT", -1, 1)
  g:SetFrameLevel(frame:GetFrameLevel() + 10)   -- over the footer buttons near the corner
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local function pinTopLeft()
    local left, top = frame:GetLeft(), frame:GetTop()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
  g:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    pinTopLeft()
    -- up to the screen's right and bottom edges from the pinned corner (in the frame's units), never past the screen size
    local maxW = min(UIParent:GetWidth(), UIParent:GetWidth() / frame:GetScale() - frame:GetLeft())
    local maxH = min(UIParent:GetHeight(), frame:GetTop())
    maxW, maxH = max(minW, maxW), max(minH, maxH)
    if frame.SetResizeBounds then
      frame:SetResizeBounds(minW, minH, maxW, maxH)
    else
      frame:SetMinResize(minW, minH)
      frame:SetMaxResize(maxW, maxH)
    end
    frame:StartSizing("BOTTOMRIGHT")
  end)
  g:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    onDone()
  end)
  g:SetScript("OnDoubleClick", function()
    pinTopLeft()
    frame:SetSize(minW, minH)
    onDone()
  end)
  return g
end

-- A saved size { w, h }, kept between the default size and the screen's.
local function fitSize(saved, minW, minH)
  return max(minW, min(saved[1], UIParent:GetWidth())), max(minH, min(saved[2], UIParent:GetHeight()))
end

-- for the shopping list window (Shopping.lua)
ns.ui = { text = text, fill = fill, itemLabel = itemLabel, chat = chat, newCopyDialog = newCopyDialog, newGrip = newGrip,
  fitSize = fitSize }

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
local function newMeter(parent, w)
  w = w or 56
  local m = CreateFrame("Frame", nil, parent)
  m:SetSize(w, 6)
  fill(m, "BACKGROUND", 0.165, 0.165, 0.165):SetAllPoints()
  local bar = fill(m, "ARTWORK", 0.54, 0.71, 1)
  bar:SetPoint("TOPLEFT")
  bar:SetPoint("BOTTOMLEFT")
  m.place = function(ratio)
    bar:SetShown(ratio > 0)
    bar:SetWidth(max(1, min(1, ratio) * w))
  end
  return m
end

local title = text(f, "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -11)
title:SetText(L.title)
local sub = text(f, "GameFontHighlightLarge")
sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
sub:SetText(L.subtitle)
local autoOpen = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
autoOpen:SetSize(22, 22)
autoOpen:SetPoint("LEFT", sub, "RIGHT", 18, 0)
local autoOpenLabel = text(f, "GameFontHighlightSmall")
autoOpenLabel:SetPoint("LEFT", autoOpen, "RIGHT", 2, 0)
autoOpenLabel:SetText(L.autoOpen)
autoOpen:SetScript("OnClick", function(self) db.autoOpen = self:GetChecked() end)

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)

-- A tab or a sub-tab, and its look: chosen or not.
function ns.ui.tabButton(parent, w, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.line = fill(b, "ARTWORK", 1, 0.82, 0)
  b.line:SetPoint("BOTTOMLEFT")
  b.line:SetPoint("BOTTOMRIGHT")
  b.line:SetHeight(2)
  b.label = text(b, "GameFontHighlight", "CENTER")
  b.label:SetPoint("CENTER")
  return b
end
function ns.ui.paintTab(b, on)
  b.bg:SetColorTexture(1, 1, 1, on and 0.14 or 0.07)
  b.line:SetShown(on)
  b.label:SetTextColor(on and 1 or 0.66, on and 1 or 0.66, on and 1 or 0.66)
end

local tabs = {}
local function newTab(key, label, anchor)
  local b = ns.ui.tabButton(f, 104, 26)
  if anchor then b:SetPoint("RIGHT", anchor, "LEFT", -8, 0) else b:SetPoint("TOPRIGHT", -44, -6) end
  b.label:SetText(label)
  b:SetScript("OnClick", function() state.tab, state.offset, db.tab = key, 0, key; ns.render() end)
  tabs[key] = b
  return b
end
newTab("deals", L.tabDeals, newTab("goods", L.tabGoods, newTab("flip", L.tabFlip, newTab("history", L.tabHistory,
  newTab("vendor", L.tabVendor)))))
local function newBadge(tab)
  local badge = CreateFrame("Frame", nil, tab)
  badge:SetSize(20, 14)
  badge:SetPoint("LEFT", tab.label, "RIGHT", 6, 0)
  fill(badge, "BACKGROUND", 1, 0.71, 0):SetAllPoints()
  badge.text = text(badge, "GameFontNormalSmall", "CENTER")
  badge.text:SetPoint("CENTER")
  badge.text:SetTextColor(0, 0, 0)
  badge.text:SetShadowOffset(0, 0)
  return badge
end
local badge, flipBadge = newBadge(tabs.deals), newBadge(tabs.flip)

-- The four cards: Buy now, Sell now, Profit waiting, Stock on Deals and Goods; the two houses, Rules, Flips on Flip.
local cards = {}
local CARD_W = (W - 32 - 30) / 4   -- follows the window's width (relayout)
for i = 1, 4 do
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
  c.value = text(c, "GameFontHighlightLarge")
  c.value:SetPoint("TOPLEFT", c.label, "BOTTOMLEFT", 0, -5)
  c.note = text(c, "GameFontDisableSmall")
  c.note:SetPoint("TOPLEFT", c.value, "BOTTOMLEFT", 0, -5)
  c.note:SetWidth(CARD_W - 20)
  -- A house's scan in progress, along the card's foot.
  c.prog = CreateFrame("Frame", nil, c)
  c.prog:SetSize(CARD_W - 24, 3)
  c.prog:SetPoint("BOTTOMLEFT", 12, 3)
  fill(c.prog, "BACKGROUND", 0.165, 0.165, 0.165):SetAllPoints()
  c.prog.bar = fill(c.prog, "ARTWORK", 1, 0.82, 0)
  c.prog.bar:SetPoint("TOPLEFT")
  c.prog.bar:SetPoint("BOTTOMLEFT")
  c.prog:Hide()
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

-- The Rules card on Flip: each box is saved as soon as what is typed reads, and shows the saved rule when left.
local rulesPanel = CreateFrame("Frame", nil, cards[3])
rulesPanel:SetAllPoints()
local ruleBoxes = {}
local function ruleText(key)
  local v = db.flipRules[key]
  return key == "gold" and Core.moneyText(v) or format("%g", v)
end
local function ruleWord(anchor, s, x, y)
  local fs = text(rulesPanel, "GameFontHighlightSmall")
  if anchor then fs:SetPoint("LEFT", anchor, "RIGHT", x, 0) else fs:SetPoint("TOPLEFT", 12, y) end
  fs:SetText(s)
  return fs
end
local function ruleBox(key, anchor, width)
  local box = CreateFrame("EditBox", nil, rulesPanel, "InputBoxTemplate")
  box:SetSize(width, 14)
  box:SetPoint("LEFT", anchor, "RIGHT", 9, 0)
  box:SetAutoFocus(false)
  box:SetJustifyH("RIGHT")
  box:SetFontObject(GameFontHighlightSmall)
  box:SetScript("OnTextChanged", function(self, user)
    local v = user and Core.ruleValue(key, self:GetText())
    if v then
      db.flipRules[key] = v
      ns.rulesChanged()
    end
  end)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:SetScript("OnEditFocusLost", function(self) self:SetText(ruleText(key)) end)
  ruleBoxes[key] = box
  return box
end
do
  local sold = ruleWord(nil, L.ruleSold, 0, -22)
  sold:SetTextColor(0.66, 0.66, 0.66)
  ruleBox("sold", ruleWord(sold, L.atLeast, 6), 30)
  local profit = ruleWord(nil, L.ruleProfit, 0, -37)
  profit:SetTextColor(0.66, 0.66, 0.66)
  local each = ruleWord(ruleBox("pct", ruleWord(profit, L.atLeast, 6), 26), L.ruleEach, 3)
  ruleWord(ruleBox("gold", each, 38), L.ruleLine, 3)
end
rulesPanel:Hide()

local warn = CreateFrame("Frame", nil, f)
warn:SetPoint("TOPLEFT", 16, -116)
warn:SetPoint("TOPRIGHT", -16, -116)
warn:SetHeight(32)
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
content:SetHeight(1)

local function onDrop()
  local kind, id = GetCursorInfo()
  if kind == "item" then
    ClearCursor()
    ns.track(id)
  end
end
f:SetScript("OnReceiveDrag", onDrop)
f:SetScript("OnMouseUp", onDrop)
ns.ui.onDrop, ns.ui.newMeter = onDrop, newMeter   -- for My consumables (Consumables.lua)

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

-- A table's sortable header: a click changes its order (ns.cycleSort), an arrow beside its label shows it. On Goods and Flip
-- (field given), a click orders by that field.
local sortHeads = {}
local function sortHead(cell, key, field)
  local b = CreateFrame("Button", nil, cell:GetParent())
  b:SetAllPoints(cell)
  fill(b, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
  b.arrow = b:CreateTexture(nil, "ARTWORK")
  b.arrow:SetSize(12, 12)
  b.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
  b.cell, b.key, b.field = cell, key, field
  b:SetScript("OnClick", function() ns.cycleSort(key, field) end)
  sortHeads[#sortHeads + 1] = b
end

local function paintSortHeads()
  for _, b in ipairs(sortHeads) do
    local dir = db.sort[b.key]
    if b.key == "goods" then
      dir = dir and dir.field == b.field and dir.dir or nil
    elseif b.field then
      dir = dir == b.field and "desc" or nil
    end
    b.arrow:SetShown(dir ~= nil)
    b.arrow:SetTexCoord(0, 1, dir == "asc" and 1 or 0, dir == "asc" and 0 or 1)   -- flipped: points up
    b.arrow:ClearAllPoints()
    local x = min(b.cell:GetStringWidth(), b.cell:GetWidth() - 13) + 1   -- inside the cell, at the label's open end
    if b.cell:GetJustifyH() == "LEFT" then
      b.arrow:SetPoint("LEFT", b.cell, "LEFT", x, 0)
    else
      b.arrow:SetPoint("RIGHT", b.cell, "RIGHT", -x, 0)
    end
  end
end

-- Deals tab: Buy now | Sell now ---------------------------------------------------

-- COL_W, dealsShown (cards a column holds) and rowsShown (lines a table holds) follow the window's size (relayout); the
-- cards and lines are made as they are first needed.
local COL_W, dealsShown, rowsShown = (W - 32 - 14) / 2, DEALS, ROWS

local function newDeal(col)
  local kind, color = col.kind, col.color
  local d = CreateFrame("Button", nil, col)
  d:SetHeight(DEAL_H)
  fill(d, "BACKGROUND", 1, 1, 1, 0.04):SetAllPoints()
  fill(d, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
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
  d.mk = text(d, "GameFontHighlightSmall", "RIGHT")   -- the market indicator, left of the quantity
  d.mk:SetPoint("RIGHT", d.qty, "LEFT", -10, 0)
  d.gauge = newGauge(d, 110, 8)
  d.gauge:SetPoint("TOPLEFT", 10, -26)
  d.price = text(d, "GameFontHighlightSmall")
  d.price:SetPoint("LEFT", d.gauge, "RIGHT", 8, 0)
  d.avg = text(d, "GameFontHighlightSmall")
  d.avg:SetPoint("TOPLEFT", 10, -38)
  d.info = text(d, "GameFontHighlightSmall")
  d.info:SetPoint("TOPLEFT", 10, -51)
  d.meter = newMeter(d)
  d.meter:SetPoint("LEFT", d.info, "RIGHT", 6, 0)
  d.go = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
  d.go:SetSize(104, 22)
  d.go:SetPoint("TOPRIGHT", -8, -8)
  d.gain = text(d, "GameFontHighlightSmall", "CENTER")
  d.gain:SetPoint("TOP", d.go, "BOTTOM", 0, -4)
  d.go:SetScript("OnClick", function() ns.act(d.r) end)
  if kind == "sell" then   -- how many to post, beside Post
    d.qty:SetPoint("TOPRIGHT", -164, -7)
    d.info:SetPoint("TOPRIGHT", -10, -51)
    d.box = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    d.box:SetSize(36, 18)
    d.box:SetPoint("RIGHT", d.go, "LEFT", -10, 0)
    d.box:SetAutoFocus(false)
    d.box:SetNumeric(true)
    d.box:SetMaxLetters(5)
    d.box:SetJustifyH("RIGHT")
    d.box:SetFontObject(GameFontHighlightSmall)
    d.box:SetScript("OnTextChanged", function(self, user) if user then ns.typeBatch(d.r, self:GetText()) end end)
    d.box:SetScript("OnEnterPressed", d.box.ClearFocus)
    d.box:SetScript("OnEscapePressed", d.box.ClearFocus)
    d.box:SetScript("OnEditFocusLost", function() ns.render() end)
  end
  d:SetScript("OnEnter", function(self) ns.showTip(self, self.r) end)
  d:SetScript("OnLeave", GameTooltip_Hide)
  d:SetScript("OnReceiveDrag", onDrop)
  d:SetScript("OnClick", function(self)
    if GetCursorInfo() then return onDrop() end
    ns.searchRow(self.r)
  end)
  col.cards[#col.cards + 1] = d
  return d
end

local columns = {}
for i, kind in ipairs({ "buy", "sell" }) do
  local col = CreateFrame("Frame", nil, f)
  col:SetSize(COL_W, 24 + DEALS * (DEAL_H + 6))
  col:SetPoint("TOPLEFT", content, "TOPLEFT", (i - 1) * (COL_W + 14), 0)
  local color = kind == "buy" and C_BUY or C_SELL
  col.kind, col.color = kind, color
  local t = text(col, "GameFontNormal")
  t:SetPoint("TOPLEFT", 0, 0)
  t:SetText(kind == "buy" and L.colBuy or L.colSell)
  t:SetTextColor(color[1], color[2], color[3])
  local gain = text(col, "GameFontDisableSmall", "RIGHT")
  gain:SetPoint("TOPRIGHT", 0, -2)
  gain:SetText(L.colGain:upper())
  sortHead(gain, kind)
  local note = text(col, "GameFontDisableSmall", "RIGHT")
  note:SetPoint("RIGHT", gain, "LEFT", -20, 0)
  note:SetText(kind == "buy" and L.colBuyNote or L.colSellNote)
  local line = fill(col, "ARTWORK", 0.2, 0.2, 0.2)
  line:SetPoint("TOPLEFT", 0, -18)
  line:SetPoint("TOPRIGHT", 0, -18)
  line:SetHeight(1)
  col.empty = text(col, "GameFontDisable", "CENTER")
  col.empty:SetPoint("TOPLEFT", 10, -44)
  col.empty:SetPoint("TOPRIGHT", -10, -44)
  col.empty:SetWordWrap(true)
  col.cards = {}
  columns[kind] = col
end

-- Deals, at the faction auction house: the next batch to post, or why nothing is due, right of the sub-tabs (ns.subs).
local NEXT_H = 34
local nextBar = CreateFrame("Frame", nil, f)
nextBar:SetHeight(NEXT_H - 6)
nextBar:SetPoint("TOPLEFT", content, "TOPLEFT", 556, 0)
nextBar:SetPoint("TOPRIGHT", content, "TOPRIGHT")
fill(nextBar, "BACKGROUND", C_SELL[1], C_SELL[2], C_SELL[3], 0.08):SetAllPoints()
nextBar.go = CreateFrame("Button", nil, nextBar, "UIPanelButtonTemplate")
nextBar.go:SetSize(480, 24)
nextBar.go:SetPoint("LEFT", 2, 0)
nextBar.go:SetScript("OnClick", function() ns.postNext() end)
nextBar.note = text(nextBar, "GameFontNormal")
nextBar.note:SetPoint("LEFT", 10, 0)
nextBar.note:SetPoint("RIGHT", -10, 0)
nextBar:Hide()

local strip = CreateFrame("Frame", nil, f)
strip:SetHeight(22)
strip:SetPoint("BOTTOMLEFT", 16, 48)
strip:SetPoint("BOTTOMRIGHT", -16, 48)
fill(strip, "BACKGROUND", 1, 1, 1, 0.03):SetAllPoints()
local stripText = text(strip, "GameFontHighlightSmall")
stripText:SetPoint("LEFT", 10, 0)
stripText:SetPoint("RIGHT", -10, 0)
local stripSkip = text(strip, "GameFontHighlightSmall", "RIGHT")   -- Flip: the items left out, by rule
stripSkip:SetPoint("RIGHT", -10, 0)

-- Goods tab: every tracked item -----------------------------------------------------

-- 1170 in all, the default window's lines; stock, profit: room for the sort arrow; act: the Buy and Sell buttons
local COLS = { { "item", 166, "LEFT" }, { "stock", 110 }, { "buy", 75 }, { "price", 75 }, { "avg", 80 }, { "sold", 84 },
  { "sell", 75 }, { "gauge", 96, "CENTER" }, { "signal", 80, "CENTER" }, { "market", 62, "CENTER" }, { "paid", 75 },
  { "profit", 96 }, { "act", 96, "CENTER" } }
local HEADERS = { item = L.colItem, stock = L.colStock, buy = GREEN .. L.colBuyUnder .. "|r", price = L.colPrice,
  avg = L.colAvgMarket, sold = L.colSold, sell = GOLD .. L.colSellOver .. "|r", gauge = L.colGauge, signal = L.colSignal, market = L.colMarket, paid = L.colPaid,
  profit = L.colProfit, act = "" }
local function widthOf(cols)
  local total = 0
  for _, col in ipairs(cols) do total = total + col[2] end
  return total
end
local COLX = {}   -- each column's left edge, from the row's right edge
do
  local x = -widthOf(COLS)
  for _, col in ipairs(COLS) do COLX[col[1]] = x; x = x + col[2] end
end

-- A table under the content's top, as wide as the window; its height follows rowsShown (relayout).
local function newTableFrame()
  local t = CreateFrame("Frame", nil, f)
  t:SetHeight(20 + ROWS * ROW_H)
  t:SetPoint("TOPLEFT", content, "TOPLEFT")
  t:SetPoint("TOPRIGHT", content, "TOPRIGHT")
  return t
end

-- A table's line or category header: the full width of its anchor, under it.
local function spanBelow(frame, anchor, y, height)
  frame:SetHeight(height)
  frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
  frame:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, y)
end

local goods = newTableFrame()
goods:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -NEXT_H)   -- under the sub-tabs
goods:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -NEXT_H)
goods.empty = text(goods, "GameFontDisable", "CENTER")
goods.empty:SetPoint("TOP", 0, -44)
goods.empty:SetText(L.subEmptyGoods)

-- Lays the columns on a row-like frame from its right edge, each cell inset 6 px; the item name (the first column),
-- after the bar and the icon, takes the width the window gains.
local function layout(frame, cells, cols)
  local x = -widthOf(cols)
  for _, col in ipairs(cols) do
    local key, width, justify = col[1], col[2], col[3]
    if key == "item" then
      cells[key]:SetPoint("LEFT", frame, "LEFT", 30, 0)
      cells[key]:SetPoint("RIGHT", frame, "RIGHT", x + width - 6, 0)
    else
      cells[key]:SetPoint("LEFT", frame, "RIGHT", x + 6, 0)
      cells[key]:SetWidth(width - 12)
    end
    cells[key]:SetJustifyH(justify or "RIGHT")
    x = x + width
  end
end

local header = CreateFrame("Frame", nil, goods)
header:SetHeight(20)
header:SetPoint("TOPLEFT")
header:SetPoint("TOPRIGHT")
local headerCells = {}
for key, label in pairs(HEADERS) do
  headerCells[key] = text(header, "GameFontDisableSmall")
  headerCells[key]:SetText(label:upper())
end
layout(header, headerCells, COLS)
sortHead(headerCells.item, "goods", "name")
sortHead(headerCells.stock, "goods", "held")
sortHead(headerCells.profit, "goods", "profit")

local rows = {}
local function newRow(i)
  local row = CreateFrame("Button", nil, goods)
  spanBelow(row, header, -(i - 1) * ROW_H, ROW_H)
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
  layout(row, row.cells, COLS)
  -- Stock: the count, then the meter at the right of the cell.
  row.cells.stock:SetFontObject(GameFontHighlightSmall)
  row.cells.stock:SetWidth(COLX.buy - COLX.stock - 12 - 30)
  row.meter = newMeter(row, 24)
  row.meter:SetPoint("LEFT", row, "RIGHT", COLX.buy - 30, 0)
  row.gauge = newGauge(row, 86, 10)
  row.gauge:SetPoint("LEFT", row, "RIGHT", COLX.gauge + 5, 0)
  row.pill = fill(row, "BORDER", 1, 1, 1)
  row.pill:SetSize(70, 18)
  row.pill:SetPoint("LEFT", row, "RIGHT", COLX.signal + 5, 0)
  row:SetScript("OnReceiveDrag", onDrop)
  row:SetScript("OnClick", function(self, button)
    if GetCursorInfo() then return onDrop() end
    ns.clickRow(self.r, button, self)
  end)
  row:SetScript("OnEnter", function(self) ns.showTip(self, self.r) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  -- Buy, whatever the signal: searches the item, buys nothing
  row.buy = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  row.buy:SetSize(44, 20)
  row.buy:SetPoint("LEFT", row, "RIGHT", COLX.act + 4, 0)
  row.buy:SetText(L.vendorBuy)
  row.buy:SetScript("OnClick", function() ns.searchRow(row.r) end)
  -- Sell, whatever the signal: disabled with none in the bags, its tooltip then saying where they are
  row.sell = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  row.sell:SetSize(44, 20)
  row.sell:SetPoint("LEFT", row.buy, "RIGHT", 4, 0)
  row.sell:SetText(L.sell)
  row.sell:SetMotionScriptsWhileDisabled(true)
  row.sell:SetScript("OnClick", function() ns.sellRow(row.r) end)
  row.sell:SetScript("OnEnter", function(self) ns.sellTip(self, row.r) end)
  row.sell:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

-- Flip tab: what to buy at Blackwater and resell at home ------------------------------

local FCOLS = { { "item", 230, "LEFT" }, { "bw", 110 }, { "target", 115 }, { "avg", 100 }, { "sold", 95 },
  { "flip", 70, "CENTER" }, { "each", 140 }, { "n", 80 }, { "total", 115 } }   -- each, total: room for the sort arrow
local FHEAD = { item = L.colItem, bw = L.colBw, target = L.colTarget, avg = L.colAvg, sold = L.colSold, flip = L.colFlip,
  each = L.colEach, n = L.colN, total = L.colTotal }

local flips = newTableFrame()
local flipHeader = CreateFrame("Frame", nil, flips)
flipHeader:SetHeight(20)
flipHeader:SetPoint("TOPLEFT")
flipHeader:SetPoint("TOPRIGHT")
local flipHeaderCells = {}
for key, label in pairs(FHEAD) do
  flipHeaderCells[key] = text(flipHeader, "GameFontDisableSmall")
  flipHeaderCells[key]:SetText(label:upper())
end
layout(flipHeader, flipHeaderCells, FCOLS)
sortHead(flipHeaderCells.each, "flip", "each")
sortHead(flipHeaderCells.total, "flip", "total")
-- The item column also holds the checkbox that picks the line for the next flip, before the icon.
local function shiftItem(cell) cell:SetPoint("LEFT", cell:GetParent(), "LEFT", 52, 0) end
shiftItem(flipHeaderCells.item)

local flipRows = {}
local function newFlipRow(i)
  local row = CreateFrame("Button", nil, flips)
  spanBelow(row, flipHeader, -(i - 1) * ROW_H, ROW_H)
  fill(row, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
  row.bar = fill(row, "ARTWORK", C_BUY[1], C_BUY[2], C_BUY[3])
  row.bar:SetSize(4, 18)
  row.bar:SetPoint("LEFT")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 30, 0)
  row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  row.check:SetSize(22, 22)
  row.check:SetPoint("LEFT", 6, 0)
  row.check:SetScript("OnClick", function(self)   -- usable during a flip too: Add to flip, or the next one
    if row.r then state.picks[row.r.id] = self:GetChecked() or nil end
    ns.render()
  end)
  row.cells = {}
  for key in pairs(FHEAD) do row.cells[key] = text(row, "GameFontHighlight") end
  layout(row, row.cells, FCOLS)
  shiftItem(row.cells.item)
  row:SetScript("OnClick", function(self) ns.flipClick(self.r) end)
  row:SetScript("OnEnter", function(self) ns.flipTip(self, self.r) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

-- Footer ------------------------------------------------------------------------

local footLine = fill(f, "ARTWORK", 0.2, 0.2, 0.2)
footLine:SetPoint("BOTTOMLEFT", 16, 40)
footLine:SetPoint("BOTTOMRIGHT", -16, 40)
footLine:SetHeight(1)
local hint = text(f, "GameFontHighlightSmall")
hint:SetPoint("BOTTOMLEFT", 16, 10)
hint:SetWordWrap(true)
local checkButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
checkButton:SetSize(156, 24)
checkButton:SetPoint("BOTTOMRIGHT", -18, 10)   -- clear of the resize grip
local tsmButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
tsmButton:SetSize(156, 24)
tsmButton:SetPoint("RIGHT", checkButton, "LEFT", -8, 0)
tsmButton:SetText(L.copyTsm)
local rescanButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")   -- Flip: in Copy to TSM's place
rescanButton:SetSize(156, 24)
rescanButton:SetPoint("RIGHT", checkButton, "LEFT", -8, 0)
rescanButton:SetMotionScriptsWhileDisabled(true)
rescanButton:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
  GameTooltip:Show()
end)
rescanButton:SetScript("OnLeave", GameTooltip_Hide)
rescanButton:Hide()

local listButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")   -- Flip: Start flip, or Open flip during one
listButton:SetSize(156, 24)
listButton:SetPoint("RIGHT", rescanButton, "LEFT", -8, 0)
do   -- a block: the file is at Lua's 200 locals
  local function useTicked(fn)
    fn(Core.picked(Core.sortBy(state.flip.list, db.sort.flip, "desc"), state.picks).rows)
    wipe(state.picks)
    ns.render()
  end
  listButton:SetScript("OnClick", function()
    if ns.shop.active() then return ns.shop.toggle() end
    useTicked(ns.shop.start)
  end)
  local add = CreateFrame("Button", nil, listButton, "UIPanelButtonTemplate")   -- Add to flip, shown during a flip
  listButton.add = add
  add:SetSize(156, 24)
  add:SetPoint("RIGHT", listButton, "LEFT", -8, 0)
  add:SetMotionScriptsWhileDisabled(true)
  add:SetScript("OnEnter", rescanButton:GetScript("OnEnter"))
  add:SetScript("OnLeave", GameTooltip_Hide)
  add:SetScript("OnClick", function() useTicked(ns.shop.add) end)
end

-- Above the Goods table and the Deals columns, on one row: the sub-tabs, one choice for both tabs, saved as db.kind, then on
-- Deals alone My consumables, saved apart (db.consumables.shown); at its right, on Goods, the price resets, over every
-- tracked item whatever the sub-tab.
do
  local bar = CreateFrame("Frame", nil, f)
  ns.subs = bar
  bar:SetHeight(NEXT_H - 6)
  bar:SetPoint("TOPLEFT", content, "TOPLEFT")
  bar:SetPoint("TOPRIGHT", content, "TOPRIGHT")
  local kinds, resets = {}, {}
  for i, key in ipairs({ "all", "equipment", "components", "consumables" }) do
    local b = ns.ui.tabButton(bar, i == 4 and 156 or 124, 24)
    b:SetPoint("LEFT", (i - 1) * 130, 0)
    b:SetScript("OnClick", function()
      for _, d in ipairs(columns.sell.cards) do d.box:ClearFocus() end   -- the card may show another item
      ns.consumables.blur()
      state.offset = 0
      if key ~= "consumables" then db.kind = key end
      if state.tab == "deals" then db.consumables.shown = key == "consumables" end
      ns.render()
    end)
    kinds[key] = b
  end
  for i, key in ipairs({ "resetAll", "resetUnheld" }) do
    local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    b:SetSize(156, 24)
    b:SetPoint("RIGHT", -(i - 1) * 164, 0)
    b:SetText(L[key])
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnEnter", rescanButton:GetScript("OnEnter"))
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnClick", function() ns.askReset(key == "resetUnheld") end)
    resets[key] = b
  end

  -- Deals shows My consumables in place of the deals.
  function ns.onConsumables() return state.tab == "deals" and db.consumables.shown == true end

  -- sub: the tab's rows by sub-tab (Core.byKind; on Deals, the consumables to buy too), nil to hide the row.
  function ns.fillSubs(sub)
    bar:SetShown(sub ~= nil)
    if not sub then return end
    local shown = ns.onConsumables() and "consumables" or db.kind
    for key, b in pairs(kinds) do
      b:SetShown(sub[key] ~= nil)
      b.label:SetText(format(L.subTab, L["kind_" .. key], #(sub[key] or {})))
      ns.ui.paintTab(b, key == shown)
    end
    for key, b in pairs(resets) do
      b:SetShown(state.tab == "goods")
      local any = #Core.resetPlan(state.list, key == "resetUnheld").list > 0
      b:SetEnabled(any)
      b.tip = (not state.tsm and L.resetNoTsm) or L[key .. (any and "Tip" or "None")]
    end
  end

  -- A row's sub-tab (Core.itemKind), read at each render: nil until the game has loaded the item, asked for here.
  function ns.kindOf(r)
    local name, _, quality, _, _, _, _, _, slot, _, _, _, _, bind = C_Item.GetItemInfo(r.entry.id)
    if not name then C_Item.RequestLoadItemDataByID(r.entry.id) end
    return Core.itemKind(quality, slot, bind)
  end

  -- The Deals tab's sub-tab: its deals, { buy, sell }, each in its column's order, its « Almost there », and the deals of
  -- every sub-tab, for ns.fillSubs.
  function ns.pickDeals()
    local all, by = {}, { buy = {}, sell = {} }
    for _, r in ipairs(state.list) do
      if by[r.signal] then all[#all + 1] = r end
    end
    local sub = Core.byKind(all, ns.kindOf)
    for _, r in ipairs(sub[db.kind]) do table.insert(by[r.signal], r) end
    for kind, list in pairs(by) do by[kind] = Core.sortBy(list, "gain", db.sort[kind]) end
    sub.consumables = ns.consumables.buys
    return by, Core.summary(Core.byKind(state.list, ns.kindOf)[db.kind]).near, sub
  end

  -- An item's average market price, region sold per day and sale rate, on one line.
  function ns.avgLine(r)
    local avg = Core.average(r.market, r.region)
    return format(L.avgLine, avg and money(avg) or DASH, Core.sales(r.sold, r.rate))
  end

  -- The mark before a locked item's name: the game's padlock where this client has it.
  local art = "bankslot-icon-lock-c60"
  ns.lockMark = C_Texture.GetAtlasInfo(art) and "|A:" .. art .. ":16:16|a " or ORANGE .. L.lockMark .. "|r "
end

-- Data -----------------------------------------------------------------------

local isCommodity   -- set with the actions: true when the item posts as a quantity, nil while unknown

-- This character's auctions still listed, by item id: state.read, the last read at the open auction house (nil while
-- unknown); state.pending, the posts since (Core.listedNow); state.owned, both, set by compute.
state.pending = {}
local function queryOwned() if state.house then C_AuctionHouse.QueryOwnedAuctions({}) end end

local function houseName(house) return house == BLACKWATER and L.blackwater or house end
ns.houseName = houseName   -- for the Sell recap (Shopping.lua)

-- This realm's scans, by house: { time, count, items, full, gone } (full, gone: Core.currentLowest).
local function scans()
  local realm = GetRealmName()
  db.scans[realm] = db.scans[realm] or {}
  return db.scans[realm]
end

-- TSM's sales data per item, read once per window opening or scan: bag changes recompute the flips without TSM calls.
local statsCache = {}
local function saleStats(id)
  local s = statsCache[id]
  if not s then
    s = { Tsm.saleStats(id) }
    statsCache[id] = s
  end
  return s[1], s[2], s[3]
end

-- What this realm and faction's characters bought and TSM does not count yet (Core.incoming).
function ns.incoming() return Core.incoming(db.incoming, GetRealmName(), UnitFactionGroup("player")) end

-- An item's counts (Tsm.read) with what was just bought, and its price now: the lowest buyout of the faction house's last
-- scan or of TSM, the newer (current, source: Core.currentLowest), else TSM's market value. Read once until the next
-- compute, for Goods and My consumables; nil without TSM.
function ns.itemNow(id)
  if not Tsm.available() then return nil end
  local d = state.now[id]
  if d then return d end
  d = Tsm.read(id)
  Core.incomingCount(d, ns.incoming(), UnitName("player"), id)
  d.current, d.source = Core.currentLowest(scans()[UnitFactionGroup("player")], id, time(), state.loaded, d.lowest)
  d.price = d.current or d.market
  state.now[id] = d
  return d
end
state.now = {}

-- A saved item's row (Core.row). The market indicator's current price is the lowest buyout price now takes (r.source says
-- where it comes from).
function ns.itemRow(e)
  local tsm, home = Tsm.available(), scans()[UnitFactionGroup("player")]
  local d = ns.itemNow(e.id) or { held = 0, bags = C_Item.GetItemCount(e.id), bank = 0 }
  local it, lowest = home and home.items[e.id], d.current
  local usual, _, rate
  if tsm then usual, _, rate = saleStats(e.id) end
  local r = Core.row({ held = d.held, posted = d.posted, bags = d.bags, bank = d.bank, price = d.price,
    paid = d.paid or e.paid, buyUnder = e.buyUnder, sellOver = e.sellOver, target = e.target, sold = d.sold, batch = e.batch,
    listed = state.owned and (state.owned[e.id] or 0), current = lowest, usual = usual, rate = rate,
    ahead = it and lowest and Core.ahead(it[3], lowest) or 0 })
  r.entry, r.market, r.region, r.lowest, r.source, r.counts = e, d.market, d.region, lowest, d.source, d
  r.rate = rate
  return r
end

local function compute()
  local list = {}
  state.now = {}
  state.owned = state.read and Core.listedNow(state.read, state.pending, GetTime())
  for i, e in ipairs(db.items) do list[i] = ns.itemRow(e) end
  state.list, state.sum, state.tsm = Core.sortGoods(list), Core.summary(list), Tsm.available()
end

-- Resale is at the logged-in character's faction house; no flip without TSM or without both scans.
local function computeFlips()
  local s = scans()
  local bw, home = s[BLACKWATER], s[UnitFactionGroup("player")]
  local ready = state.tsm and bw and home
  state.flip = Core.flips(ready and bw.items or {}, ready and home.items or {}, db.flipRules, saleStats)
  state.flipReady = ready and true or false
end

local function fillDeal(d, r)
  d.r = r
  d.icon:SetTexture(C_Item.GetItemIconByID(r.entry.id))
  d.name:SetText(itemLabel(r.entry.id))
  d.gauge.place(r.gauge)
  d.mk:SetText(marketWord(r.indicator))
  d.avg:SetText(ns.avgLine(r))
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
    d.info:SetText(DIM .. format(L.listedBatch, r.listed and format("%d", r.listed) or "—", r.batch, r.bags)
      .. (r.bank > 0 and format(L.inBank, r.bank) or "") .. (r.paid and format(L.paidEach, money(r.paid)) or "") .. "|r")
    d.meter:Hide()
    d.box:SetShown(r.bags > 0 and isCommodity(r.entry.id) == true)   -- the batch size; a non-commodity posts one per click
    if not d.box:HasFocus() then d.box:SetText(format("%d", r.batch)) end
    local full = r.bags > 0 and r.post == 0   -- a batch already listed
    -- at the auction house, Post waits for its own auctions to be read, so a batch is never posted twice
    d.go:SetEnabled(not full and not (state.house and not state.owned))
    d.go:SetText((r.post > 0 and format(L.post, r.post)) or (full and L.batchListed) or (r.bank > 0 and L.inTheBank)
      or L.elsewhere)
    local gain = r.gain and money(r.gain, true)
    d.gain:SetText(gain and signed(r.gain, r.bags < r.n and format(L.gainOn, gain, r.n) or gain) or "")
  end
end

-- The next action, over the sell deals in their order; state.next is the deal the big button posts.
local function fillNext(sells)
  local a = state.owned and Core.nextBatch(sells)
  state.next = a and a.post
  nextBar.go:SetShown(state.next ~= nil)
  nextBar.note:SetShown(state.next == nil)
  local r = state.next
  if r then
    local name = C_Item.GetItemInfo(r.entry.id) or ("item:" .. r.entry.id)
    local n = isCommodity(r.entry.id) == false and 1 or r.post   -- a non-commodity posts one per click
    nextBar.go:SetText(format(L.nextPost, n, name, money(Core.unitPrice(r.price))))
  elseif not state.owned then
    nextBar.note:SetText(L.nextReading)
  elseif a then
    local w, name = a.wait, C_Item.GetItemInfo(a.wait.entry.id) or ("item:" .. a.wait.entry.id)
    local h = Core.comeBack(w.listed, w.sold)
    nextBar.note:SetText(h and format(L.nextWait, w.listed, name, h) or format(L.nextWaitLater, w.listed, name))
  else
    nextBar.note:SetText(L.nextNone)
  end
end

local PILL = { buy = C_BUY, sell = C_SELL }

local function fillRow(row, r)
  local tsm, c = state.tsm, row.cells
  row.r = r
  row.icon:SetTexture(C_Item.GetItemIconByID(r.entry.id))
  c.item:SetText((r.entry.locked and ns.lockMark or "") .. itemLabel(r.entry.id))
  local target = r.target and format("%d", r.target) or DIM .. "—|r"
  c.stock:SetText((tsm and format("%d", r.held) or DASH) .. " / " .. target)
  local metered = tsm and r.target and r.target > 0
  row.meter:SetShown(metered)
  if metered then row.meter.place(r.held / r.target) end
  c.buy:SetText(r.buyUnder and money(r.buyUnder) or DASH)
  c.sell:SetText(r.sellOver and money(r.sellOver) or DASH)
  c.price:SetText(r.price and money(r.price) or DASH)
  local avg = Core.average(r.market, r.region)
  c.avg:SetText(avg and money(avg) or DASH)
  c.sold:SetText((r.sold or r.rate) and Core.sales(r.sold, r.rate) or DASH)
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
  c.market:SetText(marketWord(r.indicator))
  c.paid:SetText(r.paid and money(r.paid) or DASH)
  c.profit:SetText(r.profit and signed(r.profit, money(r.profit, true)) or DASH)
  row.sell:SetEnabled(r.bags > 0)
end

local DEAL_CARDS = { L.cardBuy, L.cardSell, L.cardProfit, L.cardStock }

local function fillCards(t, tsm, n)
  local buy, sell, profit, stock = cards[1], cards[2], cards[3], cards[4]
  for i, c in ipairs(cards) do
    c.label:SetText(DEAL_CARDS[i]:upper())
    c.value:SetFontObject(GameFontHighlightLarge)
    c.prog:Hide()
  end
  rulesPanel:Hide()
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

-- Percent of a scan in progress against the house's previous scan; nil without one.
local function scanPct(house)
  if state.depthOf and state.depthOf > 0 then return min(99, floor(state.depthDone / state.depthOf * 100)) end
  local last = scans()[house]
  if last and last.count > 0 then return min(99, floor((state.scanned or 0) / last.count * 100)) end
end

local function houseCard(c, house, color, unscanned)
  local scan = scans()[house]
  local running = Scan.running() and state.scanning == house
  local p = running and scanPct(house)
  c.paint(color)
  c.label:SetText(format(L.cardHouse, houseName(house)):upper())
  c.value:SetFontObject(GameFontHighlight)
  c.prog:SetShown(p and true or false)
  if running then
    local n = Core.thousands(state.scanned or 0)
    c.value:SetText(p and format(L.scanningPct, p) or L.scanningNow)
    c.note:SetText(state.depthOf and format(L.scanningDepth, state.depthDone, state.depthOf)
      or p and format(L.scanningOf, n, Core.thousands(scan.count)) or format(L.scanningItems, n))
    if p then c.prog.bar:SetWidth(max(1, (CARD_W - 24) * p / 100)) end
  elseif not scan then
    c.value:SetText(GREY .. L.neverScanned .. "|r")
    c.note:SetText(unscanned)
  else
    local age, old = Core.scanAge(time() - scan.time)
    c.value:SetText(old and ORANGE .. age .. "|r" or age)
    local when = date("%Y%m%d", scan.time) == date("%Y%m%d") and format(L.today, date("%H:%M", scan.time))
      or date("%b %d %H:%M", scan.time)
    c.note:SetText(format(L.scanNote, Core.thousands(scan.count), when) .. (old and L.mayHaveMoved or ""))
  end
end

local function fillFlipCards(tsm)
  local t, home = state.flip, UnitFactionGroup("player")
  houseCard(cards[1], home, C_HOME, "")
  houseCard(cards[2], BLACKWATER, C_BW, L.bwWhere)
  local rules, fc = cards[3], cards[4]
  rules.paint(nil)
  rules.label:SetText(L.cardRules:upper())
  rules.value:SetText("")
  rules.note:SetText("")
  rules.prog:Hide()
  rulesPanel:Show()
  for key, box in pairs(ruleBoxes) do
    if not box:HasFocus() then box:SetText(ruleText(key)) end
  end
  fc.label:SetText(L.cardFlips:upper())
  fc.value:SetFontObject(GameFontHighlightLarge)
  fc.prog:Hide()
  fc.paint(state.flipReady and #t.list > 0 and C_BUY)
  if not tsm then
    fc.value:SetText(DASH)
    fc.note:SetText(L.noPrices)
  elseif not state.flipReady then
    fc.value:SetText(DASH)
    fc.note:SetText(L.scanBothNote)
  elseif #t.list == 0 then
    fc.value:SetText(L.flipsNone)
    fc.note:SetText(L.noFlipNote)
  else
    fc.value:SetText(GREEN .. format(L.flipsValue, #t.list, money(t.spend)) .. "|r")
    fc.note:SetText(format(L.flipsNote, GREEN .. money(t.profit, true) .. "|r"))
  end
end

local function fillFlipRow(row, r)
  local c = row.cells
  row.r = r
  row.icon:SetTexture(C_Item.GetItemIconByID(r.id))
  row.check:SetChecked(state.picks[r.id] == true)
  c.item:SetText(itemLabel(r.id))
  c.bw:SetText(money(r.buy))
  c.target:SetText(money(r.target) .. (r.capped and L.capTag or ""))
  c.avg:SetText(money(r.avg))
  c.sold:SetText(Core.soldRate(r.sold, r.rate))
  c.flip:SetText(flipWord(r.kind))
  c.each:SetText(GREEN .. money(r.each, true) .. "|r" .. format(L.pctTag, pct(r.pct)))
  c.n:SetText(format("%d", r.n))
  c.total:SetText(GREEN .. money(r.total, true) .. "|r")
  local alpha = (r.kind == "slow" or r.kind == "trap") and 0.5 or 1   -- greyed, still tickable
  for _, cell in pairs(c) do cell:SetAlpha(alpha) end
  row.icon:SetAlpha(alpha)
  row.bar:SetAlpha(alpha)
end

local function skipText(t)
  local parts = {}
  if t.slow > 0 then parts[#parts + 1] = format(L.skipSlow, t.slow, ruleText("sold")) end
  if t.low > 0 then parts[#parts + 1] = format(L.skipLow, t.low) end
  if t.dear > 0 and #t.list == 0 then parts[#parts + 1] = format(L.skipDear, Core.thousands(t.dear)) end
  return #parts > 0 and DIM .. L.skipped .. table.concat(parts, " · ") .. "|r" or ""
end

-- The empty panel: on Deals and Goods with nothing tracked, on My consumables (cons) with no consumable; on Flip until both
-- houses are scanned, or with no flip.
local function emptyPanel(onFlip, tsm, n, cons)
  if cons then
    emptyTitle:SetText(L.consEmptyTitle)
    emptyText:SetText(L.consEmptyText)
    return #db.consumables.items == 0
  end
  if not onFlip then
    emptyTitle:SetText(L.emptyTitle)
    emptyText:SetText(L.emptyText)
    return n == 0
  end
  if not tsm then return false end
  if state.flipReady then
    emptyTitle:SetText(L.noFlipTitle)
    emptyText:SetText(L.noFlipText)
    return #state.flip.list == 0
  end
  local s, home = scans(), UnitFactionGroup("player")
  local homeDone, bwDone = s[home] ~= nil, s[BLACKWATER] ~= nil
  emptyTitle:SetText((homeDone and format(L.flipStart, L.blackwater)) or (bwDone and format(L.flipStart, home))
    or L.flipStartBoth)
  emptyText:SetText(format(L.flipSteps, home, homeDone and L.done or "", bwDone and L.done or ""))
  return true
end

-- Goods and Flip: the list from the scroll offset on shown lines (rowsShown unless given).
local function fillTable(list, slots, newSlot, fillOne, shown)
  shown = shown or rowsShown
  state.offset = max(0, min(state.offset, #list - shown))
  for i = #slots + 1, shown do slots[i] = newSlot(i) end
  for i, row in ipairs(slots) do
    local e = i <= shown and list[i + state.offset] or nil
    row:SetShown(e ~= nil)
    if e then fillOne(row, e) end
  end
end
-- for the Vendor tab (Vendor.lua): fields, not locals, the main chunk being near Lua 5.1's 200 locals
ns.ui.newTableFrame, ns.ui.layout, ns.ui.spanBelow, ns.ui.fillTable = newTableFrame, layout, spanBelow, fillTable

-- Deals: a column's cards from the scroll offset, as many as fit.
local function fillColumn(col, shown)
  for _, d in ipairs(col.cards) do d:Hide() end
  for j = 1, dealsShown do
    local e = shown[j + state.offset]
    if not e then break end
    local d = col.cards[j] or newDeal(col)
    fillDeal(d, e)
    d:Show()
    d:ClearAllPoints()
    d:SetPoint("TOPLEFT", 0, -24 - (j - 1) * (DEAL_H + 6))
    d:SetPoint("TOPRIGHT", 0, -24 - (j - 1) * (DEAL_H + 6))
  end
end

-- History tab: one line per flip, newest first; a click opens its steps' times and its items ----------------------
-- One block: the main chunk is near Lua 5.1's 200 locals.
local history, histSummary, fillHistory
do
  -- A flip line's columns; an item line, under its own header, puts its figures in the same columns.
  local HCOLS = { { "what", 260, "LEFT" }, { "time", 110 }, { "count", 120 }, { "spent", 110 }, { "revenue", 110 },
    { "profit", 110 }, { "hour", 110 }, { "status", 110 } }
  local HHEAD = { what = L.colDate, time = L.colDuration, count = L.colItems, spent = L.colSpent, revenue = L.colRevenue,
    profit = L.colRealized, hour = L.colPerHour, status = L.colStatus }
  local IHEAD = { what = L.colItem, time = L.colBuyTime, count = L.colBoughtOf, spent = L.colPaid, revenue = L.colRevenue,
    profit = L.colRealized, hour = L.colSellTime, status = L.colSoldOf }
  local STATUS = { going = { GOLD, L.going, C_SELL }, done = { GREEN, L.doneFlip, C_BUY }, cancelled = { GREY, L.cancelled } }

  histSummary = text(f, "GameFontHighlightLarge")
  histSummary:SetPoint("TOPLEFT", 16, -66)
  history = newTableFrame()
  local histHeader = CreateFrame("Frame", nil, history)
  histHeader:SetHeight(20)
  histHeader:SetPoint("TOPLEFT")
  histHeader:SetPoint("TOPRIGHT")
  local histHeaderCells = {}
  for key, label in pairs(HHEAD) do
    histHeaderCells[key] = text(histHeader, "GameFontDisableSmall")
    histHeaderCells[key]:SetText(label:upper())
  end
  layout(histHeader, histHeaderCells, HCOLS)

  local histRows = {}
  local function newHistRow(i)
    local row = CreateFrame("Button", nil, history)
    spanBelow(row, histHeader, -(i - 1) * ROW_H, ROW_H)
    fill(row, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
    row.bar = fill(row, "ARTWORK", 1, 1, 1)
    row.bar:SetSize(4, 18)
    row.bar:SetPoint("LEFT")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 30, 0)
    row.wide = text(row, "GameFontHighlightSmall")   -- the steps' times, across the line
    row.wide:SetPoint("LEFT", 30, 0)
    row.cells = {}
    for key in pairs(HHEAD) do row.cells[key] = text(row, "GameFontHighlight") end
    layout(row, row.cells, HCOLS)
    row:SetScript("OnClick", function(self)
      local rec = self.e and not self.e.it and not self.e.head and not self.e.steps and self.e.rec
      if not rec then return end
      state.histOpen[rec.id] = not state.histOpen[rec.id] or nil
      ns.render()
    end)
    return row
  end

  local function dur(seconds) return seconds and Core.duration(seconds) or DASH end
  local function gain(copper) return copper and signed(copper, money(copper, true)) or DASH end

  -- A History line: a flip (e.rec), its steps' times (e.steps), the item header (e.head) or an item (e.it).
  local function fillHistRow(row, e)
    local c, rec, now = row.cells, e.rec, time()
    row.e = e
    local wide = e.steps == true
    row.wide:SetShown(wide)
    for _, cell in pairs(c) do cell:SetShown(not wide) end
    row.icon:SetShown(e.it ~= nil)
    row.bar:SetShown(e.it == nil and not e.head and not wide)
    c.what:SetPoint("LEFT", row, "LEFT", (e.it or e.head) and 52 or 30, 0)   -- an opened flip's lines indented
    for _, cell in pairs(c) do cell:SetFontObject(e.head and GameFontDisableSmall or GameFontHighlight) end
    if wide then
      local t = Core.historySteps(rec, now)
      row.wide:SetText(DIM .. format(L.histSteps, dur(t[1]), dur(t[2]), dur(t[3]), dur(t[4]), dur(t[5])) .. "|r")
    elseif e.head then
      for key, label in pairs(IHEAD) do c[key]:SetText(label:upper()) end
    elseif e.it then
      local it, v = e.it, Core.historyItem(rec, e.it)
      row.icon:SetTexture(C_Item.GetItemIconByID(it.id))
      c.what:SetText(itemLabel(it.id) .. DIM .. ((v.mark == "notBought" and L.notBought)
        or (v.mark == "unsold" and format(L.unsold, it.bought - it.sold)) or "") .. "|r")
      c.time:SetText(dur(v.buyTime))
      c.count:SetText(format("%d / %d", it.bought, it.n or 0))
      c.spent:SetText(v.paid and money(v.paid) or DASH)
      c.revenue:SetText(money(it.revenue))
      c.profit:SetText(gain(v.profit))
      c.hour:SetText(dur(v.sellTime))
      c.status:SetText(format("%d / %d", it.sold, it.posted))
    else
      local v, st = Core.historyView(rec, now), STATUS[rec.status]
      local color = st[3] or { 0.5, 0.5, 0.5 }
      row.bar:SetColorTexture(color[1], color[2], color[3])
      c.what:SetText((state.histOpen[rec.id] and "- " or "+ ") .. date("%d %b %H:%M", rec.start))
      c.time:SetText(dur(v.duration))
      c.count:SetText(format("%d", v.items))
      c.spent:SetText(money(v.spent))
      c.revenue:SetText(money(v.revenue))
      c.profit:SetText(gain(v.profit))
      c.hour:SetText(gain(v.perHour))
      c.status:SetText(st[1] .. st[2] .. "|r")
    end
  end

  -- History tab: the summary line over the flips kept, newest first, an opened flip followed by its steps and items.
  -- The Vendor tab (vendor): the same window cleared, its lines filled by Vendor.lua, its empty text given back.
  -- On the other tabs it only gives back the cards and Check prices; true when it filled the window.
  function fillHistory(on, vendor)
    local whole = on or vendor
    for _, c in ipairs(cards) do c:SetShown(not whole) end
    histSummary:SetShown(on)
    history:Hide()
    checkButton:SetShown(not whole)
    local vTitle, vText = ns.vendor.fill(vendor)
    if not whole then return false end
    for _, part in ipairs({ warn, ns.subs, nextBar, columns.buy, columns.sell, strip, goods, flips, tsmButton, listButton,
      rescanButton }) do part:Hide() end
    content:ClearAllPoints()
    content:SetPoint("TOPLEFT", 16, -118)
    content:SetPoint("TOPRIGHT", -16, -118)
    hint:SetWidth(f:GetWidth() - 32 - 20)
    if vendor then
      emptyTitle:SetText(vTitle or "")
      emptyText:SetText(vText or "")
      empty:SetShown(vTitle ~= nil)
      hint:SetText(L.hintVendor)
      return true
    end
    local kept = StockpileDB.flipHistory and StockpileDB.flipHistory.flips or {}
    local s = Core.historySummary(kept, time())
    histSummary:SetText(format(L.histSummary, s.week, gain(s.profit), gain(s.perHour)))
    emptyTitle:SetText(L.histEmptyTitle)
    emptyText:SetText(L.histEmptyText)
    empty:SetShown(#kept == 0)
    local list = {}
    for _, rec in ipairs(kept) do
      list[#list + 1] = { rec = rec }
      if state.histOpen[rec.id] then
        list[#list + 1] = { rec = rec, steps = true }
        list[#list + 1] = { rec = rec, head = true }
        for _, it in ipairs(rec.items) do list[#list + 1] = { rec = rec, it = it } end
      end
    end
    history:SetShown(#list > 0)
    fillTable(list, histRows, newHistRow, fillHistRow)
    hint:SetText(L.hintHistory)
    return true
  end
end

-- Goods cycles the order of the field clicked, Deals that of the gain; Flip orders by the field clicked, biggest first.
function ns.cycleSort(key, field)
  if key == "goods" then
    db.sort.goods = Core.goodsSort(db.sort.goods, field)
  elseif field then
    db.sort[key] = field
  else
    db.sort[key] = Core.nextSort(db.sort[key])
  end
  ns.render()
end

-- The window's size: the cards and the Deals columns share its width, the tables and the columns hold more lines in
-- its height.
local function relayout()
  local w, h = f:GetSize()
  CARD_W = (w - 32 - 30) / 4
  for i, c in ipairs(cards) do
    c:SetWidth(CARD_W)
    c:SetPoint("TOPLEFT", 16 + (i - 1) * (CARD_W + 10), -42)
    c.note:SetWidth(CARD_W - 20)
    c.prog:SetWidth(CARD_W - 24)
  end
  COL_W = (w - 32 - 14) / 2
  rowsShown = ROWS + floor((h - H) / ROW_H)
  dealsShown = DEALS + floor((h - H) / (DEAL_H + 6))
  for _, col in pairs(columns) do col:SetSize(COL_W, 24 + dealsShown * (DEAL_H + 6)) end
  goods:SetHeight(20 + rowsShown * ROW_H)
  flips:SetHeight(20 + rowsShown * ROW_H)
  history:SetHeight(20 + rowsShown * ROW_H)
  ns.vendor.lines:SetHeight(20 + rowsShown * ROW_H)
end

function ns.render()
  if not db or not f:IsShown() then return end
  local tsm, list, t, onDeals = state.tsm, state.list, state.sum, state.tab == "deals"
  local onFlip, flip = state.tab == "flip", state.flip
  local n = #list
  for key, b in pairs(tabs) do ns.ui.paintTab(b, key == state.tab) end
  ns.paintReset()
  local count = t.buys + t.sells
  badge:SetShown(tsm and count > 0)
  badge.text:SetText(format("%d", count))
  flipBadge:SetShown(#flip.list > 0)
  flipBadge.text:SetText(format("%d", #flip.list))
  empty:SetPoint("TOP", content, "TOP", 0, onDeals and -NEXT_H - 26 or -26)   -- under Deals' sub-tabs
  local cons = ns.onConsumables()
  ns.consumables.fill(cons, onDeals, tsm and rowsShown or rowsShown - 2)   -- two lines less under the TSM banner
  if fillHistory(state.tab == "history", state.tab == "vendor") then return end
  if onFlip then fillFlipCards(tsm) else fillCards(t, tsm, n) end

  warn:SetShown(not tsm)
  content:ClearAllPoints()
  content:SetPoint("TOPLEFT", 16, tsm and -118 or -158)
  content:SetPoint("TOPRIGHT", -16, tsm and -118 or -158)
  empty:SetShown(emptyPanel(onFlip, tsm, n, cons))

  paintSortHeads()
  local showDeals = onDeals and n > 0 and not cons
  local barShown = showDeals and tsm and state.house == UnitFactionGroup("player")
  nextBar:SetShown(barShown)
  for _, col in pairs(columns) do col:SetShown(showDeals) end
  local by, near, sub
  if onDeals then by, near, sub = ns.pickDeals() end
  if showDeals then
    state.offset = max(0, min(state.offset, max(#by.buy, #by.sell) - dealsShown))
    if barShown then fillNext(by.sell) end
    for i, kind in ipairs({ "buy", "sell" }) do
      local col = columns[kind]
      col:ClearAllPoints()
      col:SetPoint("TOPLEFT", content, "TOPLEFT", (i - 1) * (COL_W + 14), -NEXT_H)   -- under the sub-tabs
      col.empty:SetShown(#by[kind] == 0)
      col.empty:SetText((not tsm and L.noPrices) or (db.kind ~= "all" and L.subEmptyDeals)
        or (kind == "buy" and L.noBuyText) or L.noSellText)
      fillColumn(col, by[kind])
    end
  end
  if onFlip then
    strip:SetShown(state.flipReady)
    local picked = Core.picked(flip.list, state.picks)
    stripText:SetText((#picked.rows > 0 and format(L.sumPicked, #picked.rows, picked.items, money(picked.spend), GREEN
      .. money(picked.profit, true) .. "|r"))
      or (#flip.list > 0 and format(L.sumLine, #flip.list, money(flip.spend), GREEN .. money(flip.profit, true) .. "|r"))
      or L.sumNone)
    stripSkip:SetText(skipText(flip))
  else
    strip:SetShown(showDeals and tsm and #near > 0)
    if near then stripText:SetText(nearText(near)) end
    stripSkip:SetText("")
  end

  local onGoods = state.tab == "goods" and n > 0
  if onGoods then sub = Core.byKind(list, ns.kindOf) end
  goods:SetShown(onGoods)
  ns.fillSubs(sub)
  if onGoods then
    local kept = sub[db.kind]
    goods.empty:SetShown(#kept == 0)
    kept = Core.sortGoodsBy(kept, db.sort.goods, function(r) return (C_Item.GetItemInfo(r.entry.id)) end)
    fillTable(kept, rows, newRow, fillRow, tsm and rowsShown or rowsShown - 1)   -- one line less under the TSM banner
  end

  flips:SetShown(onFlip and #flip.list > 0)
  if onFlip then
    fillTable(Core.sortBy(flip.list, db.sort.flip, "desc"), flipRows, newFlipRow, fillFlipRow)
    local p = Scan.running() and scanPct(state.scanning)
    local last, rescanning = state.house and scans()[state.house], Scan.rescanning()
    tsmButton:Hide()
    listButton:Show()
    local busy, ticked = ns.shop.active(), Core.picked(flip.list, state.picks).rows
    listButton:SetText(busy and L.openFlip or format(L.startFlip, #ticked))
    listButton:SetEnabled(busy or #ticked > 0)
    listButton.add:SetShown(busy)
    if busy then
      local n, open, tip = ns.shop.addable(ticked)
      listButton.add:SetText(format(L.addFlip, n))
      listButton.add:SetEnabled(open and n > 0)
      listButton.add.tip = tip
    end
    rescanButton:Show()
    rescanButton:SetEnabled(rescanning or (last ~= nil and not Scan.running()))
    rescanButton:SetText(rescanning and L.rescanStop or L.rescan)
    rescanButton.tip = (state.house and not last) and L.rescanNone or L.rescanTip
    hint:SetWidth(f:GetWidth() - 32 - (busy and 672 or 508))   -- the Flip footer's buttons: three, four during a flip
    hint:SetText(state.flipReady and (busy and L.hintFlipAdd or L.hintFlip) or L.hintScan)
    checkButton:SetEnabled(state.house ~= nil and not Scan.running())
    checkButton:SetText((rescanning and not state.depthOf and format(L.rescanningButton, Core.thousands(state.scanned or 0),
      Core.thousands(state.rescanTotal or 0)))
      or (Scan.running() and (p and format(L.scanningButton, p) or L.scanningBusy))
      or (state.house and format(L.scanAt, houseName(state.house))) or L.openAnyAH)
    return
  end

  hint:SetText((cons and L.hintConsumables) or (n == 0 and L.hintFirst) or (not tsm and L.hintNoTsm) or (onDeals and L.hintDeals) or L.hintGoods)
  checkButton:SetEnabled(tsm and (cons and #db.consumables.items or n) > 0)
  checkButton:SetText(tsm and L.checkPrices or L.tsmNeeded)
  listButton:Hide()
  rescanButton:Hide()
  tsmButton:Show()
  tsmButton:SetEnabled(n > 0)
  hint:SetWidth(f:GetWidth() - 32 - 344)
end

-- Items' data received: drawn at most once every 0.1 s, as a vendor scan asks for the whole house's, thousands of events.
ns.infoReceived = Core.soon(C_Timer.After, 0.1, ns.render)

local function refresh()
  if not db or not f:IsShown() then return end
  compute()
  computeFlips()
  ns.render()
end

ns.refresh = refresh   -- for Shopping.lua: a purchase changes what is held

function ns.rulesChanged()
  computeFlips()
  ns.render()
end

-- Scans the open auction house, or rescans the items of its last scan (ids); only a whole one replaces the house's last
-- scan. after (the Vendor tab's scan): after(browse rows) once the scan is recorded, after(nil) when it stops.
local function scanHouse(ids, after)
  local house = state.house
  if not house or Scan.running() then return end
  state.scanning, state.scanned, state.depthOf, state.rescanTotal = house, 0, nil, ids and #ids
  local handlers = {
    onProgress = function(n)
      state.scanned = n
      ns.render()
    end,
    onDone = function(items, n, rows)
      local last = ids and scans()[house]
      scans()[house] = { time = time(), count = n, items = items, full = last and last.full or not ids and time() or nil,
        gone = last and Core.rescanGone(last, items, time(), function(id)
          local class = select(6, C_Item.GetItemInfoInstant(id))
          return class == Enum.ItemClass.Weapon or class == Enum.ItemClass.Armor
        end) or nil }
      wipe(statsCache)
      ns.vendor.forget()   -- what My consumables read is older
      ns.shop.scanned(house, items, saleStats)
      chat(format(ids and L.rescanDone or L.scanDone, houseName(house), Core.thousands(n)))
      refresh()
      if after then
        state.scanning = nil   -- what follows (the Vendor tab's searches) is not this house's scan
        after(rows)
      end
    end,
    onStop = function(reason)
      chat(format(ids and L.rescanStopped or L.scanStopped, reason))
      ns.render()
      if after then after(nil) end
    end,
  }
  if ids then Scan.rescan(ids, handlers) else Scan.start(handlers) end
  ns.render()
end

function ns.scan(after) scanHouse(nil, after) end
-- The percent of the house's scan going on, nil when unknown.
function ns.scanPct() return Scan.running() and state.scanning and scanPct(state.scanning) end

-- A search that is no house's scan: no house card shows it.
function ns.notScanning() state.scanning, state.depthOf = nil, nil end

-- Rescan searches the items of the house's last scan, a batch at a time; clicked while it runs, it stops it.
function ns.rescan()
  if Scan.rescanning() then return Scan.stop(L.stopByYou) end
  local last = state.house and scans()[state.house]
  if last then scanHouse(Core.rescanIds(last.items)) end
end

-- The shopping list's price depth search, at the Blackwater auction house: the depth of its ids listed in Blackwater's last
-- scan, written into that scan, so flips count only the listings that pay; onEnd(flip list) once read, else onEnd();
-- quiet (read by itself): no chat line but a stop's.
function ns.depthSearch(ids, onEnd, quiet)
  local bw, wanted = scans()[BLACKWATER], {}
  if state.house ~= BLACKWATER then chat(L.openBw); return onEnd() end
  if Scan.running() then chat(L.depthBusy); return onEnd() end
  for _, id in ipairs(ids) do
    if bw and bw.items[id] then wanted[#wanted + 1] = id end
  end
  if #wanted == 0 then
    if not quiet then chat(L.depthNone) end
    return onEnd()
  end
  state.scanning, state.scanned, state.depthDone, state.depthOf, state.rescanTotal = BLACKWATER, 0, 0, #wanted, nil
  Scan.depth(bw.items, wanted, {
    onProgress = function(_, done, total)
      state.depthDone, state.depthOf = done, total
      ns.render()
    end,
    onDone = function()
      computeFlips()   -- not refresh(): the main window may be closed while the list is open
      ns.render()
      if not state.flipReady and not quiet then chat(L.depthNoFlips) end   -- no flips computed: nothing to size by
      onEnd(state.flipReady and state.flip.list or nil)
    end,
    onStop = function(reason)
      chat(format(L.depthStopped, reason))
      computeFlips()
      ns.render()
      onEnd()
    end,
  })
  ns.render()
end

-- Sell's price, a flip's or a Goods line's: the item's lowest buyout listed by others at the open auction house now, else
-- price now's source for that house: onEnd(Core.sellPrice's), nil when the search was stopped or got no answer (a chat
-- line says why) and there is none to propose.
function ns.lowestNow(id, onEnd)
  local items = { [id] = { 0, 0 } }   -- the depth search's one-item table, never a house's scan
  state.scanning, state.depthOf = nil, nil   -- no house card shows it as a scan
  local scan = scans()[state.house]
  local function price(live)
    local d = Tsm.available() and Tsm.read(id) or {}
    return Core.sellPrice(live, scan, id, time(), state.loaded, d.lowest, d.market)
  end
  local function stopped(reason)
    local p = price()
    if not p.price or reason == L.stopClosed then p = nil end   -- the house closed: nowhere to sell
    chat(format(p and L.sellNotLive or L.sellStopped, reason))
    ns.render()
    onEnd(p)
  end
  Scan.depth(items, { id }, {
    onProgress = function() end,
    onDone = function(_, _, answered)
      if not answered[id] then return stopped(L.stopNoAnswer) end
      local d = items[id][3]
      ns.render()
      onEnd(price(d and d[1][1]))
    end,
    onStop = stopped,
  }, true)
end

function ns.isCommodity(id) return isCommodity(id) end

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

local commodityOf = {}
isCommodity = function(itemID)
  if commodityOf[itemID] == nil then
    local location = findInBags(itemID)
    local status = location and C_AuctionHouse.GetItemCommodityStatus(location)
    if status == Enum.ItemCommodityStatus.Commodity or status == Enum.ItemCommodityStatus.Item then
      commodityOf[itemID] = status == Enum.ItemCommodityStatus.Commodity
    end
  end
  return commodityOf[itemID]
end

-- Posts quantity of the item at unit each for 24 hours: duration 3 on WoW Forever, whose durations are 2, 8 and 24 hours.
-- Called from a Post click only (a deal's confirmation, the flip's Sell): posting needs a hardware event.
-- Returns the quantity posted (a non-commodity one per click), nil when nothing was posted.
local function postAt(id, quantity, unit)
  if not auctionHouseOpen() then return end
  local location = findInBags(id)
  if not location then return chat(L.notInBags) end
  local status = C_AuctionHouse.GetItemCommodityStatus(location)
  quantity = min(quantity, C_Item.GetItemCount(id))   -- the bags may have changed since the confirmation opened
  if status == Enum.ItemCommodityStatus.Commodity then
    C_AuctionHouse.PostCommodity(location, 3, quantity, unit)
  elseif status == Enum.ItemCommodityStatus.Item then
    quantity = 1 -- shortcut: a non-commodity posts one per click; post stacks of unique items if it ever matters
    C_AuctionHouse.PostItem(location, 3, 1, nil, unit)
  else
    C_Item.RequestLoadItemDataByID(id)
    return chat(L.tryAgain)
  end
  chat(format(L.posted, quantity, C_Item.GetItemInfo(id) or id, money(unit)))
  -- counted as listed at once, so the same batch is not offered again before the server shows it; read back after 2 s
  -- (a failed post too), and refreshed once the post leaves pending
  state.pending[#state.pending + 1] = { id = id, n = quantity, at = GetTime() }
  C_Timer.After(2, queryOwned)
  C_Timer.After(Core.PENDING_FOR, refresh)
  refresh()
  return quantity
end
ns.postAt = postAt
local function doPost(r, quantity, unit) return postAt(r.entry.id, quantity, unit) end

-- The open auction house's house ("Horde", "Alliance" or "Blackwater"), nil when closed.
function ns.house() return state.house end

-- Every post goes through the confirmation (built with the editor, below): nothing is posted before its Post click.
local openPost
local function post(r, quantity)
  if not auctionHouseOpen() then return end
  if not r.price then return chat(L.noPrice) end
  if not findInBags(r.entry.id) then return chat(L.notInBags) end
  openPost(r, quantity)
end

-- On the buying side: from the Sell or Auctions tab too.
local function search(itemID)
  if not auctionHouseOpen() then return end
  local name = C_Item.GetItemInfo(itemID)
  local bar = AuctionHouseFrame.SearchBar
  -- TSM's own auction window keeps Blizzard's shown but shrunk: the search runs there, out of sight.
  if Tsm.auctionShown() then return chat(L.useDefaultAH) end
  if name and bar and bar.SetSearchText then
    if AuctionHouseFrameDisplayMode then
      pcall(AuctionHouseFrame.SetDisplayMode, AuctionHouseFrame, AuctionHouseFrameDisplayMode.Buy)
    end
    bar:SetSearchText(name)
    bar:StartSearch()
  end
end

-- A deal's button: Buy searches the item, Post lists the batch due (a batch, less what is still listed, from the bags).
function ns.act(r)
  if not r then return end
  if r.signal == "buy" then return ns.searchRow(r) end
  if r.bags > 0 and r.post == 0 then return end   -- a batch still listed
  post(r, r.post)
end

-- The big button: the next batch due; the bar then moves to the next item due.
function ns.postNext() if state.next then post(state.next, state.next.post) end end

-- A batch size typed on a sell card is saved for the item while it reads, an empty box going back to the default;
-- the box shows the batch again when left.
function ns.typeBatch(r, typed)
  if not r then return end
  local n = Core.batchQty(typed)
  if not n and typed ~= "" then return end
  r.entry.batch = n
  refresh()
end

-- A flip line searches its item at the open auction house; not during a scan, whose results the search would replace.
function ns.flipClick(r)
  if r and not Scan.running() then search(r.id) end
end

-- A deal's or a Goods line's item, searched as a Vendor line's is: never during the reading or a purchase either.
function ns.searchRow(r)
  if r then ns.vendor.search({ id = r.entry.id }) end
end

local function line(k, v) GameTooltip:AddDoubleLine(k, v, 0.66, 0.66, 0.66, 1, 1, 1) end

-- A titled section, a blank line above it; right: a word on the title's line.
local function section(title, right)
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(title, right or "", 1, 0.82, 0)
end

-- A sentence wraps at the tooltip's width instead of widening it; muted unless coloured.
local function note(s, r, g, b) GameTooltip:AddLine(s, r or 0.6, g or 0.6, b or 0.6, true) end

-- An opaque backing under Stockpile's own tooltips, whatever skin draws over it (the alphas add up), hidden with the
-- tooltip so that other tooltips keep their look.
local tipBack = GameTooltip:CreateTexture(nil, "BACKGROUND", nil, -8)
tipBack:SetColorTexture(0.03, 0.03, 0.04, 0.95)
tipBack:SetPoint("TOPLEFT", 2, -2)
tipBack:SetPoint("BOTTOMRIGHT", -2, 2)
tipBack:Hide()
GameTooltip:HookScript("OnHide", function() tipBack:Hide() end)
hooksecurefunc(GameTooltip, "SetOwner", function() tipBack:Hide() end)   -- reused by another tooltip without a hide
local function tipShow()
  tipBack:Show()
  GameTooltip:Show()
end

-- The market's numbers; explain: the indicator word on the title and what it means under it.
local function addMarket(m, explain)
  if not m then return end
  section(L.tipSecMarket, explain and marketWord(m))
  if explain then note(L[m.kind .. "Tip"]) end
  line(L.tipMkPrice, format(L.tipMkVs, money(m.cur), money(m.usual), pct(m.gap)))
  line(L.tipMkDays, m.days and Core.perDay(m.days) or DASH)
  line(L.tipMkSold, m.sold and Core.perDay(m.sold) or DASH)
  line(L.tipMkRate, m.rate and Core.saleRate(m.rate) or DASH)
end

-- Under every row's tooltip: TSM's own figures, less the sale rate and sold per day the Market section (m) already
-- shows, then each house's last scan of the item, Blackwater's cheapest price levels (else, and at the faction house,
-- its lowest buyout and quantity listed) and the scan's age.
local DEPTH_SHOWN = 4
local function addDetail(id, m)
  local titled = false
  for _, fig in ipairs(Tsm.figures(id)) do
    local key, v = fig[1], fig[2]
    if key == "tipSaleRate" then v = Core.saleRate(v) elseif fig[3] then v = Core.perDay(v) else v = money(v) end
    local shown = m and ((key == "tipSaleRate" and m.rate and Core.saleRate(m.rate) == v)
      or (key == "tipSoldPerDay" and m.sold and Core.perDay(m.sold) == v))
    if not shown then
      if not titled then section(L.tipSecTsm) end
      titled = true
      line(L[key], v)
    end
  end
  titled = false
  for _, house in ipairs({ UnitFactionGroup("player"), BLACKWATER }) do
    local scan = scans()[house]
    local it = scan and scan.items[id]
    if it then
      local parts = {}
      for i, l in ipairs(house == BLACKWATER and it[3] or { { it[1], it[2] } }) do   -- a faction scan's old depth ignored
        if i > DEPTH_SHOWN then break end
        parts[i] = money(l[1]) .. format(" × %d", l[2])
      end
      if not titled then section(L.tipSecScans) end
      titled = true
      line(format(L.tipScan, houseName(house), (Core.scanAge(time() - scan.time))), table.concat(parts, DIM .. ", |r"))
    end
  end
end

-- noClick: no click hint (a flip window line past the Buy step, whose click does nothing).
function ns.flipTip(owner, r, noClick)
  if not r then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddDoubleLine(itemLabel(r.id), flipWord(r.kind))
  note(L[r.kind .. "FlipTip"])
  section(L.tipSecFlip)
  line(L.tipBw, money(r.buy) .. format(" × %d", r.listed))
  if r.top > r.buy then line(L.tipTop, money(r.top)) end
  line(format(L.tipHome, UnitFactionGroup("player")), money(r.home) .. format(" × %d", r.homeListed))
  if r.capped then line(L.tipCap, money(r.cap)) end
  line(L.tipCut, money(r.target * Core.CUT))
  line(L.tipEach, GREEN .. money(r.each, true) .. " (" .. pct(r.pct) .. ")|r")
  line(r.all and format(L.tipBuyAll, r.n) or format(L.tipBuyDays, r.n), money(r.cost))
  if r.single then note(format(L.tipSingle, r.n, money(r.top)), 1, 0.71, 0) end
  if r.blind then note(L.tipNoDepth) end
  addMarket(r.indicator)
  addDetail(r.id, r.indicator)
  if not noClick then GameTooltip:AddLine(L.tipClick, C_BUY[1], C_BUY[2], C_BUY[3]) end
  tipShow()
end

-- A flip window line: the Flip tab's tooltip while it lists the item, else the item's own with TSM and the scans.
function ns.lineTip(owner, id, noClick)
  for _, r in ipairs(state.flip.list) do
    if r.id == id then return ns.flipTip(owner, r, noClick) end
  end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(id)
  addDetail(id)
  tipShow()
end

-- A linked or dropped item, tracked on the list shown: My consumables or Goods. fill(entry): the flip's Add to Goods sets the
-- entry's prices, whether the item was tracked or not.
function ns.track(itemID, fill)
  if not db or not itemID then return end
  if not fill and ns.onConsumables() then return ns.consumables.track(itemID) end
  local e
  for _, x in ipairs(db.items) do
    if x.id == itemID then e = x end
  end
  if not e then
    e = { id = itemID }
    db.items[#db.items + 1] = e
    if not fill then chat(format(L.added, C_Item.GetItemInfo(itemID) or itemID)) end   -- Add to Goods has its own line
  elseif not fill then
    return
  end
  if fill then fill(e) end
  refresh()
end

-- The flip left Receive for Sell: what was received is tracked, one chat line for the items added.
function ns.trackReceived(fl)
  local added = Core.flipReceived(fl, db.items, db.flipRules.pct, db.consumables.items)
  for i, id in ipairs(added) do added[i] = select(2, C_Item.GetItemInfo(id)) or itemLabel(id) end
  if #added > 0 then chat(format(L.receivedGoods, table.concat(added, ", "))) end
  refresh()
end

function ns.showTip(owner, r)
  if not r then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(r.entry.id)
  if state.tsm then
    section(L.tipSecHeld)
    line(L.tipBags, format("%d", r.bags))
    line(L.tipBank, format("%d", r.bank))
    line(L.tipHeld, format("%d", r.held))
  end
  addMarket(r.indicator, true)
  addDetail(r.entry.id, r.indicator)
  tipShow()
end

-- A Goods line's Sell, whatever the signal: what the bags hold, through the flip's Sell recap (Shopping.lua), its price
-- read live at the open auction house.
function ns.sellRow(r)
  if not r or r.bags == 0 or not auctionHouseOpen() then return end
  if Scan.running() then return chat(L.sellBusy) end
  ns.shop.sellGoods(r.entry.id, r.bags, r.paid)
end

-- Sell's tooltip: at an auction house, what it does; elsewhere, to open one; with none in the bags, where they are.
local function sellLines(r, tip)
  if r.bags > 0 then
    tip:SetText(L.sellGoodsTip, 1, 1, 1, 1, true)
    if not state.house then tip:AddLine(L.sellOpenAH, 1, 0.29, 0.29, true) end
  else
    tip:SetText(L.sellNotInBags, 1, 1, 1)
    local where = Core.whereHeld(r.counts or {})
    for _, w in ipairs(where) do tip:AddDoubleLine(L["where_" .. w[1]], format("%d", w[2]), 0.66, 0.66, 0.66, 1, 1, 1) end
    if #where == 0 then tip:AddLine(state.tsm and L.sellNoneHeld or L.sellNoTsm, 0.66, 0.66, 0.66, true) end
  end
end

function ns.sellTip(owner, r)
  if not r then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  sellLines(r, GameTooltip)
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
dlg:SetSize(500, 362)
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

dlg.avg = text(dlg, "GameFontHighlightSmall")
dlg.avg:SetPoint("TOPLEFT", 16, -83)

local dlgGauge = newGauge(dlg, 468, 14)
dlgGauge:SetPoint("TOPLEFT", 16, -106)
for _, item in ipairs({ { L.buyZone, "LEFT", C_BUY }, { L.gaugeLegend, "" }, { L.sellZone, "RIGHT", C_SELL } }) do
  local fs = text(dlg, "GameFontDisableSmall", item[2] == "" and "CENTER" or item[2])
  fs:SetPoint("TOP" .. item[2], dlgGauge, "BOTTOM" .. item[2], 0, -3)
  fs:SetText(item[1])
  if item[3] then fs:SetTextColor(item[3][1], item[3][2], item[3][3]) end
end

local fields = {}
for i, item in ipairs({ { "buy", L.fldBuy, C_BUY }, { "sell", L.fldSell, C_SELL }, { "target", L.fldTarget } }) do
  local y = -144 - (i - 1) * 28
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

dlg.lock = CreateFrame("CheckButton", nil, dlg, "UICheckButtonTemplate")
dlg.lock:SetSize(22, 22)
dlg.lock:SetPoint("TOPLEFT", 13, -229)
dlg.lockLabel = text(dlg, "GameFontHighlight")
dlg.lockLabel:SetPoint("LEFT", dlg.lock, "RIGHT", 2, 0)
dlg.lockLabel:SetText(L.lock)

local marginBox = CreateFrame("Frame", nil, dlg)
marginBox:SetSize(468, 40)
marginBox:SetPoint("TOPLEFT", 16, -258)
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

-- Copy to TSM: the TSM group import string, selected for Ctrl+C, over the window like the editor.
local copyDlg = newCopyDialog(veil, 500, L.copyTsmTitle, L.copyTsmHint)
copyDlg:SetPoint("TOP", 0, -56)

-- Post confirmation: what will be posted, the live lowest searched at once, the price editable; posts only on Post.
local postDlg = CreateFrame("Frame", nil, veil, "BackdropTemplate")
postDlg:SetSize(460, 252)
postDlg:SetPoint("TOP", 0, -56)
postDlg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
postDlg:SetBackdropColor(0.04, 0.04, 0.047, 0.97)
postDlg:SetBackdropBorderColor(0.35, 0.29, 0.125, 1)
postDlg:EnableMouse(true)
postDlg:Hide()
postDlg.icon = postDlg:CreateTexture(nil, "ARTWORK")
postDlg.icon:SetSize(18, 18)
postDlg.icon:SetPoint("TOPLEFT", 16, -14)
postDlg.name = text(postDlg, "GameFontHighlightLarge")
postDlg.name:SetPoint("LEFT", postDlg.icon, "RIGHT", 6, 0)
postDlg.close = CreateFrame("Button", nil, postDlg, "UIPanelCloseButton")
postDlg.close:SetPoint("TOPRIGHT", -4, -4)
postDlg.info = text(postDlg, "GameFontHighlight")   -- quantity, duration, average price and sales, where the price comes from
postDlg.info:SetPoint("TOPLEFT", 16, -44)
postDlg.info:SetWidth(428)
postDlg.info:SetWordWrap(true)
postDlg.info:SetSpacing(4)
postDlg.eachLabel = text(postDlg, "GameFontHighlight")
postDlg.eachLabel:SetPoint("TOPLEFT", 16, -128)
postDlg.eachLabel:SetText(L.confirmEach)
local postBox = CreateFrame("EditBox", nil, postDlg, "InputBoxTemplate")
postBox:SetSize(110, 20)
postBox:SetPoint("LEFT", postDlg.eachLabel, "LEFT", 110, 0)
postBox:SetAutoFocus(false)
postBox:SetJustifyH("RIGHT")
postDlg.total = text(postDlg, "GameFontHighlight")
postDlg.total:SetPoint("LEFT", postBox, "RIGHT", 12, 0)
postDlg.live = text(postDlg, "GameFontHighlight")
postDlg.live:SetPoint("TOPLEFT", 16, -156)
postDlg.live:SetWidth(428)
postDlg.warn = text(postDlg, "GameFontHighlight")
postDlg.warn:SetPoint("TOPLEFT", 16, -176)
postDlg.warn:SetWidth(428)
postDlg.warn:SetWordWrap(true)
postDlg.go = CreateFrame("Button", nil, postDlg, "UIPanelButtonTemplate")
postDlg.go:SetSize(110, 24)
postDlg.go:SetPoint("BOTTOMRIGHT", -16, 14)
postDlg.cancel = CreateFrame("Button", nil, postDlg, "UIPanelButtonTemplate")
postDlg.cancel:SetSize(110, 24)
postDlg.cancel:SetPoint("RIGHT", postDlg.go, "LEFT", -8, 0)
postDlg.cancel:SetText(L.cancel)

-- The post being confirmed: { r, n, house, planned, age, searched, live, failed, under, stale, armed }, nil when closed.
local posting

local function updatePost()
  local p = posting
  if not p then return end
  local source = p.fromLive and L.srcLive or p.r.lowest and L[p.r.source] or L.srcTsmMarket
  postDlg.info:SetText(format(L.confirmQty, p.n, p.n) .. "\n" .. L.confirmDuration .. "\n"
    .. ns.avgLine(p.r) .. "\n" .. format(L.confirmSource, source, p.scanText))
  local unit = Core.parsePrice(postBox:GetText())
  unit = unit and unit > 0 and unit   -- posted as typed
  postDlg.total:SetText(unit and format(L.confirmTotal, money(unit * p.n), money(unit))
    or RED .. L.confirmBadPrice .. "|r")
  local done = p.searched or p.failed
  postDlg.live:SetText(not done and DIM .. L.liveSearching .. "|r"
    or p.failed and format(L.liveFailed, p.failed)
    or p.live and format(L.liveLowest, money(p.live), p.liveQty) or L.liveNone)
  postDlg.warn:SetText(p.under and RED .. Core.underText(p.planned, p.live) .. "|r"
    or p.stale and RED .. L.warnStale .. "|r" or "")
  postDlg.go:SetText(p.armed and L.postAnyway or L.postButton)
  postDlg.go:SetEnabled(done and unit and true or false)
end

-- The search's answer: the proposal, then the box opens for typing.
local function postChecked(p)
  if posting ~= p then return end
  local price
  price, p.under, p.stale = Core.postCheck(p.planned, p.searched, p.live, p.age)
  p.fromLive = p.under
  postBox:SetText(Core.moneyText(price))
  postBox:Enable()
  updatePost()
end

-- An item's live depth (others' listings, cheapest first, at least one) goes back into the house's scan, when it has one,
-- so the tables follow once refreshed; returns the quantity listed.
function ns.liveListings(house, id, levels)
  local s, q = scans()[house], 0
  for _, l in ipairs(levels) do q = q + l[2] end
  if s then
    if not s.items[id] then s.count = s.count + 1 end
    s.items[id] = { levels[1][1], q, levels, time() }   -- [4]: read live (Core.currentLowest)
    ns.shop.scanned(house, { [id] = s.items[id] }, saleStats, id)
  end
  return q
end

-- The panel gets its answer, the house's scan the live depth.
local function liveRead(p, levels)
  p.searched = true
  if levels then p.live, p.liveQty = levels[1][1], ns.liveListings(p.house, p.r.entry.id, levels) end
  refresh()
  postChecked(p)
end

openPost = function(r, quantity)
  local id, house = r.entry.id, state.house or Scan.houseHere()
  local s = scans()[house]
  local it = s and s.items[id]
  -- age: of the item's freshest price (a live read, else the scan), for the second click; the label shows the scan's
  local p = { r = r, n = isCommodity(id) == false and 1 or quantity, house = house,
    planned = Core.unitPrice(r.price), age = it and time() - (it[4] or s.time),
    scanText = it and format(L.confirmScan, houseName(house), (Core.scanAge(time() - s.time)))
      or format(L.confirmNoScan, houseName(house)) }
  posting = p
  dlg:Hide()
  copyDlg:Hide()
  postDlg.icon:SetTexture(C_Item.GetItemIconByID(id))
  postDlg.name:SetText(itemLabel(id))
  postBox:SetText(Core.moneyText(p.planned))
  postBox:Disable()   -- until the search answers, which may replace the price
  veil:Show()
  postDlg:Show()
  updatePost()
  -- the Flip cards show no scan progress for it (a post search running cleared it already)
  if not Scan.running() then state.scanning, state.depthOf = nil, nil end
  local started = Scan.price(id, {   -- after a post search still running, if any
    onProgress = function() end,
    onDone = function(items) liveRead(p, items[id][3]) end,
    onStop = function(reason)
      p.failed = reason
      postChecked(p)
    end,
  })
  if not started then   -- a scan holds the auction house: no search now
    p.failed = L.searchBusy
    postChecked(p)
  end
end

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
  copyDlg.box:ClearFocus()
  postBox:ClearFocus()
  editing, posting = nil, nil   -- a post's search still running writes its scan, but opens nothing
  postDlg:Hide()
  ns.resetDlg:Hide()
  veil:Hide()
end

-- A price reset's confirmation (ns.askReset): what it covers, how many items change and how many locked ones are kept, as
-- the click will find them (painted at each render). Cancel, the close button and Escape (which closes the window, whose
-- OnHide closes the dialog) change nothing.
do
  local d = CreateFrame("Frame", nil, veil, "BackdropTemplate")
  ns.resetDlg = d
  d:SetSize(460, 206)
  d:SetPoint("TOP", 0, -56)
  d:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  d:SetBackdropColor(0.04, 0.04, 0.047, 0.97)
  d:SetBackdropBorderColor(0.35, 0.29, 0.125, 1)
  d:EnableMouse(true)
  d:Hide()
  local head = text(d, "GameFontHighlightLarge")
  head:SetPoint("TOPLEFT", 16, -14)
  local body = text(d, "GameFontHighlight")
  body:SetPoint("TOPLEFT", 16, -44)
  body:SetWidth(428)
  body:SetWordWrap(true)
  body:SetSpacing(4)
  local x = CreateFrame("Button", nil, d, "UIPanelCloseButton")
  x:SetPoint("TOPRIGHT", -4, -4)
  x:SetScript("OnClick", closeEditor)
  local go = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
  go:SetSize(110, 24)
  go:SetPoint("BOTTOMRIGHT", -16, 14)
  go:SetText(L.reset)
  local cancel = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
  cancel:SetSize(110, 24)
  cancel:SetPoint("RIGHT", go, "LEFT", -8, 0)
  cancel:SetText(L.cancel)
  cancel:SetScript("OnClick", closeEditor)

  function ns.paintReset()
    if not d:IsShown() then return end
    local plan = Core.resetPlan(state.list, d.unheld)
    body:SetText(format(L.resetAsk, d.unheld and L.resetUnheldTip or L.resetAllTip, #plan.list, plan.locked))
    go:SetEnabled(#plan.list > 0)
  end
  function ns.askReset(unheld)
    d.unheld = unheld
    head:SetText(unheld and L.resetUnheld or L.resetAll)
    dlg:Hide()
    copyDlg:Hide()
    d:Show()
    veil:Show()
    refresh()   -- what TSM suggests now; paints the dialog
  end
  go:SetScript("OnClick", function()
    local n = Core.resetApply(Core.resetPlan(state.list, d.unheld))
    closeEditor()
    chat(format(L.resetDone, n))
    refresh()
  end)
end

local function confirmPost()
  local p, unit = posting, Core.parsePrice(postBox:GetText())
  if not p or not (p.searched or p.failed) or not unit or unit <= 0 then return end
  if p.stale and not p.armed then
    p.armed = true
    return updatePost()
  end
  closeEditor()
  doPost(p.r, p.n, unit)
end

postBox:SetScript("OnTextChanged", function(_, userInput)
  -- a new price asks its own second click, and is no longer the undercut proposed
  if userInput and posting then posting.armed, posting.under = nil, nil end
  updatePost()
end)
postBox:SetScript("OnEnterPressed", confirmPost)
postBox:SetScript("OnEscapePressed", closeEditor)
postDlg.go:SetScript("OnClick", confirmPost)
postDlg.cancel:SetScript("OnClick", closeEditor)
postDlg.close:SetScript("OnClick", closeEditor)

local function saveEditor()
  local buy, sell, target = readFields()
  if not editing or Core.bandError(buy, sell, target) then return end
  editing.entry.buyUnder, editing.entry.sellOver, editing.entry.target = buy, sell, target
  editing.entry.locked = dlg.lock:GetChecked() or nil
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
  dlg.avg:SetText(ns.avgLine(r))
  dlg.lock:SetChecked(e.locked == true)
  fields.buy:SetText(e.buyUnder and Core.moneyText(e.buyUnder) or "")
  fields.sell:SetText(e.sellOver and Core.moneyText(e.sellOver) or "")
  if not (e.buyUnder and e.sellOver) then suggestBands() end
  fields.target:SetText(format("%d", e.target or r.held))
  suggestButton:SetEnabled(Core.suggest(r.market, r.region) ~= nil)
  copyDlg:Hide()
  dlg:Show()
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

-- Built on each opening, so it holds the items tracked now; typing cannot change it.
local function openCopy()
  local ids = {}
  for i, e in ipairs(db.items) do ids[i] = e.id end
  dlg:Hide()
  veil:Show()
  copyDlg.open(Core.tsmImport(ids))   -- never nil: the button is disabled with nothing tracked
end
-- A click beside the box gives it its focus back, so Escape still closes it.
veil:SetScript("OnMouseDown", function() if copyDlg:IsShown() then copyDlg.box:SetFocus() end end)
copyDlg.onClose = closeEditor
tsmButton:SetScript("OnClick", openCopy)

local function untrack(r)
  for i, e in ipairs(db.items) do
    if e == r.entry then table.remove(db.items, i) end
  end
  Core.flipUntrack(db.shopping, r.entry.id)
  chat(format(L.removed, C_Item.GetItemInfo(r.entry.id) or r.entry.id))
  refresh()
end

-- Right-click: a menu with Buy, Sell (disabled with none in the bags), Lock or Unlock prices, and Stop tracking; without
-- the client's context menu, stops tracking at once as before.
function ns.clickRow(r, button, owner)
  if not r then return end
  if button ~= "RightButton" then return openEditor(r) end
  if not (MenuUtil and MenuUtil.CreateContextMenu) then return untrack(r) end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(C_Item.GetItemInfo(r.entry.id) or "")
    root:CreateButton(L.vendorBuy, function() ns.searchRow(r) end)
    local sell = root:CreateButton(L.sell, function() ns.sellRow(r) end)
    if r.bags == 0 then
      sell:SetEnabled(false)
      sell:SetTooltip(function(tip) sellLines(r, tip) end)   -- the menu passes its own tooltip
    end
    root:CreateButton(r.entry.locked and L.unlock or L.lock, function()
      r.entry.locked = not r.entry.locked or nil
      ns.render()
    end)
    root:CreateButton(L.untrack, function() untrack(r) end)
  end)
end

checkButton:SetScript("OnClick", function()
  if state.tab == "flip" then return ns.scan() end
  ns.vendor.forget()
  refresh()
end)
rescanButton:SetScript("OnClick", ns.rescan)

-- Size and place, saved account-wide whenever the person changes them; not while FR-95 opened the window beside the
-- auction house (moved, maybe scaled and at its default size, for that opening only: OnHide restores the saved ones).
local function saveLayout()
  if state.autoOpened then return end
  local point, _, rel, x, y = f:GetPoint()
  db.window = { size = { f:GetSize() }, point = { point, rel, x, y } }
end

local function applyLayout()
  local win = db.window
  f:SetScale(1)
  if win.size then f:SetSize(fitSize(win.size, W, H)) end
  f:ClearAllPoints()
  if win.point then f:SetPoint(win.point[1], UIParent, win.point[2], win.point[3], win.point[4]) else f:SetPoint("CENTER") end
end

f:SetScript("OnDragStop", function()
  f:StopMovingOrSizing()
  saveLayout()
end)
f:SetScript("OnSizeChanged", function()
  relayout()
  ns.render()
end)
newGrip(f, W, H, saveLayout)

local ageTicker   -- the scans age while the window is open, and with them price now: no event for that
f:SetScript("OnShow", function()
  wipe(statsCache)
  autoOpen:SetChecked(db.autoOpen)
  refresh()
  ageTicker = C_Timer.NewTicker(60, refresh)
end)
f:SetScript("OnHide", function()
  closeEditor()
  state.autoOpened = nil   -- closed by hand: the next opening decides again
  applyLayout()
  if ageTicker then ageTicker:Cancel() end
end)
f:SetScript("OnMouseWheel", function(_, delta)
  for _, d in ipairs(columns.sell.cards) do d.box:ClearFocus() end   -- a scrolled card shows another item
  ns.consumables.blur()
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
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:RegisterEvent("OWNED_AUCTIONS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED")
events:RegisterEvent("AUCTION_CANCELED")
events:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
-- This character's auctions: asked when the auction house opens, a second after a post or a cancel, and again once the
-- server takes queries while they are unread or a post is pending (a query it dropped).
events:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" then
    if arg ~= addonName then return end
    -- Saved items keep their id and target; the former plan's name and dates are no longer read.
    StockpileDB = StockpileDB or {}
    db = StockpileDB
    db.items = db.items or {}
    db.scans = db.scans or {}
    db.incoming = db.incoming or {}
    Core.consumablesInit(db)
    db.flipRules = db.flipRules or { sold = 1, pct = 10, gold = 10000 }
    db.flipRules.undercut = nil   -- the former Undercut rule: every undercut is 1 copper now
    db.folded = nil   -- the former categories' fold state
    -- goods: { field, dir } (Core.goodsSort), nil: default; buy and sell: their gain's order, "desc", "asc" or nil: default;
    -- Flip's field, "each" or "total"
    db.sort = db.sort or {}
    db.sort.goods = Core.savedSort(db.sort.goods)
    db.kind = db.kind or "all"   -- the sub-tab of Goods and Deals
    if db.sort.flip ~= "total" then db.sort.flip = "each" end
    if db.autoOpen == nil then db.autoOpen = true end
    state.tab = db.tab or "deals"   -- the tab last opened
    db.window = db.window or {}   -- the window's size and place: { size = { w, h }, point = { point, relativePoint, x, y } }
    applyLayout()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    ns.infoReceived()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    state.house, state.read, state.pending = nil, nil, {}
    if postDlg:IsShown() then closeEditor() end   -- nothing to post to any more
    refresh()   -- the window stays open, auto-opened or not
  elseif event == "OWNED_AUCTIONS_UPDATED" then
    if not state.house then return end
    local infos = {}
    for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do infos[#infos + 1] = C_AuctionHouse.GetOwnedAuctionInfo(i) end
    state.read = Core.owned(infos)
    refresh()
  elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
    if (not state.read or #state.pending > 0) and not Scan.running() then queryOwned() end   -- the scan has its turn
  elseif event == "AUCTION_HOUSE_AUCTION_CREATED" or event == "AUCTION_CANCELED" then
    C_Timer.After(1, queryOwned)
  elseif event == "AUCTION_HOUSE_SHOW" then
    state.house = Scan.houseHere()
    queryOwned()
    if db and db.autoOpen and not f:IsShown() then
      -- Next frame: the default auction house window is shown by then (TradeSkillMaster's moves it off screen instead).
      C_Timer.After(0, function()
        if not state.house or f:IsShown() then return end
        local ah = AuctionHouseFrame
        local k = ah and ah:IsShown() and ah:GetRight() and ah:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local right, top = k and ah:GetRight() * k + 12, k and ah:GetTop() * k
        if right and right < UIParent:GetRight() then
          -- At its default size when the saved one does not fit, scaled down to fit right of it, not over it; OnHide
          -- restores the saved size, place and scale for an opening by hand.
          local room = UIParent:GetRight() - right
          if room < f:GetWidth() then f:SetSize(W, H) end
          local s = max(0.6, min(1, room / W))
          f:SetScale(s)
          f:ClearAllPoints()
          f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right / s, top / s)
        end
        f:Show()   -- on state.tab, the tab last opened
        state.autoOpened = true
      end)
    end
    if not db or not Tsm.available() then return ns.render() end
    compute()
    local t = state.sum
    if t.buys + t.sells > 0 then chat(format(L.ahDeals, t.buys, t.sells)) end
    ns.render()
  else
    refresh()
  end
end)

-- /flip: the flip window on its step; with no flip going on, the Flip tab, where one starts.
local function openFlip()
  if ns.shop.active() then return ns.shop.open() end
  state.tab, state.offset, db.tab = "flip", 0, "flip"
  f:Show()
  ns.render()
  chat(L.noFlipOpen)
end

SLASH_SELOSTOCKPILE1 = "/stockpile"
SlashCmdList.SELOSTOCKPILE = function(msg)
  local cmd = strtrim(msg or ""):lower()
  if cmd == "list" then return ns.shop.toggle() end
  if cmd == "flip" then return openFlip() end
  f:SetShown(not f:IsShown())
end
SLASH_SELOSTOCKPILEFLIP1 = "/flip"
SlashCmdList.SELOSTOCKPILEFLIP = openFlip
