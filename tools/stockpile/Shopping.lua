local addonName, ns = ...
local L, Core, Scan = ns.L, ns.Core, ns.Scan
local text, fill, itemLabel, chat = ns.ui.text, ns.ui.fill, ns.ui.itemLabel, ns.ui.chat
local format, floor, max, min = string.format, math.floor, math.max, math.min
local money = Core.money

-- The flip window: the flips ticked on the Flip tab, in five steps: 1 Buy at Blackwater, 2 Collect the mail, 3 Send to
-- the alt, 4 Receive on the alt, 5 Sell at the faction's auction house.
local W, H, ROW_H, ROWS = 600, 430, 22, 8
local PER_MAIL = ATTACHMENTS_MAX_SEND or 12
local DIM, ORANGE, GREEN, GREY, RED = "|cffa8a8a8", "|cffffb400", "|cff3fe03f", "|cff808080", "|cffff4a4a"
local DASH = GREY .. "—|r"
local CANCEL_POPUP = "SELO_STOCKPILE_CANCEL_FLIP"

local db   -- StockpileDB.shopping: Core's flip { lines, step, base, recId }, plus alt and point
local hist   -- StockpileDB.flipHistory: { flips }, Core.historySync's records
-- mailbox: the mailbox is open; sending: the mail being filled, then sent; sel: the line clicked; reading: the item whose
-- lowest price Sell is reading; unread: lines whose price depth is still to read; world:
-- PLAYER_ENTERING_WORLD came, the bags are readable;
-- posts: the flip's posts waiting for the auction house's confirmation, oldest first
local state = { offset = 0, posts = {} }
local shop = {}
ns.shop = shop

function shop.active() return db ~= nil and db.step ~= nil end

local function itemName(id) return C_Item.GetItemInfo(id) or ("item:" .. id) end
local function itemLink(id) return select(2, C_Item.GetItemInfo(id)) or itemLabel(id) end
local function have(id) return C_Item.GetItemCount(id) end   -- in the bags
local function faction() return UnitFactionGroup("player") end
local function atFactionHouse() return ns.house() == faction() end

-- The character is the alt: its name, without case and realm.
local function isAlt()
  local alt = db.alt and strsplit("-", db.alt)
  return alt ~= nil and alt:lower() == (UnitName("player") or ""):lower()
end

-- What the bags hold as a line joins the flip: nil on the alt, whose bags are not the buyer's (Core.flipHeld).
local function heldNow(id) if not isAlt() then return have(id) end end

-- Window -------------------------------------------------------------------

local w = CreateFrame("Frame", "SeloStockpileListFrame", UIParent, "BackdropTemplate")
w:SetSize(W, H)
w:SetPoint("CENTER", 560, 0)
w:SetFrameStrata("HIGH")
w:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
w:SetBackdropColor(0.024, 0.024, 0.03, 0.88)
w:SetBackdropBorderColor(0.235, 0.235, 0.235, 1)
w:SetMovable(true)
w:SetClampedToScreen(true)
w:EnableMouse(true)
w:EnableMouseWheel(true)
w:RegisterForDrag("LeftButton")
w:SetScript("OnDragStart", w.StartMoving)
w:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, rel, x, y = self:GetPoint()
  if db then db.point = { point, rel, x, y } end
end)
w:Hide()
tinsert(UISpecialFrames, "SeloStockpileListFrame")

local title = text(w, "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 12, -10)
title:SetText(L.flipTitle)
local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -2, -2)
local depthButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")   -- Buy step only
depthButton:SetSize(130, 22)
depthButton:SetPoint("TOPRIGHT", -32, -6)
depthButton:SetText(L.readDepth)

-- The five steps: done in green, the current one underlined in gold.
local steps = {}
for i = 1, 5 do
  local s = CreateFrame("Frame", nil, w)
  s:SetHeight(18)
  s.bg = fill(s, "BACKGROUND", 1, 1, 1, 0.05)
  s.bg:SetAllPoints()
  s.line = fill(s, "ARTWORK", 0.2, 0.2, 0.2)
  s.line:SetPoint("BOTTOMLEFT")
  s.line:SetPoint("BOTTOMRIGHT")
  s.line:SetHeight(2)
  s.label = text(s, "GameFontHighlightSmall", "CENTER")
  s.label:SetPoint("CENTER", 0, 1)
  s.label:SetText(L.stepNames[i])
  steps[i] = s
end
local function placeSteps(width)
  local stepW = (width - 24 - 8) / 5
  for i, s in ipairs(steps) do
    s:SetWidth(stepW)
    s:SetPoint("TOPLEFT", 12 + (i - 1) * (stepW + 2), -36)
  end
end
placeSteps(W)

-- The card: what to do at this step, and how far it is.
local card = CreateFrame("Frame", nil, w)
card:SetPoint("TOPLEFT", 12, -60)
card:SetPoint("TOPRIGHT", -12, -60)
card:SetHeight(58)
fill(card, "BACKGROUND", 1, 1, 1, 0.06):SetAllPoints()
local cardEdge = fill(card, "ARTWORK", 1, 0.82, 0)
cardEdge:SetPoint("TOPLEFT")
cardEdge:SetPoint("BOTTOMLEFT")
cardEdge:SetWidth(2)
local cardBig = text(card, "GameFontHighlight")
cardBig:SetPoint("TOPLEFT", 10, -6)
cardBig:SetPoint("TOPRIGHT", -10, -6)
local cardDo = text(card, "GameFontHighlightSmall")
cardDo:SetPoint("TOPLEFT", 10, -22)
cardDo:SetPoint("TOPRIGHT", -10, -22)
local barBg = fill(card, "ARTWORK", 0.16, 0.16, 0.16)
barBg:SetPoint("TOPLEFT", 10, -36)
barBg:SetPoint("TOPRIGHT", -10, -36)
barBg:SetHeight(4)
local bar = fill(card, "OVERLAY", 0.25, 0.88, 0.25)
bar:SetPoint("TOPLEFT", barBg)
bar:SetHeight(4)
local cardCount = text(card, "GameFontHighlightSmall")
cardCount:SetPoint("TOPLEFT", 10, -44)
cardCount:SetPoint("TOPRIGHT", -10, -44)

-- Lines: item, the step's two figures, Profit each and Total, and Sell at the Sell step. The columns after the item's sit
-- from the line's right edge: the item name takes the width the window gains.
local A_X, B_X, P_X, T_X, GO_X = -356, -278, -200, -124, -46
local cols = CreateFrame("Frame", nil, w)
cols:SetPoint("TOPLEFT", 12, -124)
cols:SetPoint("TOPRIGHT", -12, -124)
cols:SetHeight(14)
local colItem = text(cols, "GameFontDisableSmall")
colItem:SetPoint("LEFT", 40, 0)
colItem:SetText(L.colItem:upper())
local colA = text(cols, "GameFontDisableSmall", "RIGHT")
colA:SetPoint("LEFT", cols, "RIGHT", A_X, 0)
colA:SetWidth(72)
local colB = text(cols, "GameFontDisableSmall", "RIGHT")
colB:SetPoint("LEFT", cols, "RIGHT", B_X, 0)
colB:SetWidth(74)
local colP = text(cols, "GameFontDisableSmall", "RIGHT")
colP:SetPoint("LEFT", cols, "RIGHT", P_X, 0)
colP:SetWidth(72)
colP:SetText(L.colEach:upper())
local colT = text(cols, "GameFontDisableSmall", "RIGHT")
colT:SetPoint("LEFT", cols, "RIGHT", T_X, 0)
colT:SetWidth(74)
colT:SetText(L.colBoughtTotal:upper())

-- rowsShown follows the window's height (OnSizeChanged); the lines are made as they are first needed.
local rows, rowsShown = {}, ROWS
local function newRow(i)
  local row = CreateFrame("Button", nil, w)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 12, -140 - (i - 1) * ROW_H)
  row:SetPoint("TOPRIGHT", -12, -140 - (i - 1) * ROW_H)
  fill(row, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
  row.sel = fill(row, "BACKGROUND", 1, 0.82, 0, 0.10)
  row.sel:SetAllPoints()
  row.tick = row:CreateTexture(nil, "ARTWORK")
  row.tick:SetSize(14, 14)
  row.tick:SetPoint("LEFT", 1, 0)
  row.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 20, 0)
  row.name = text(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 40, 0)
  row.name:SetPoint("RIGHT", row, "RIGHT", A_X - 6, 0)
  row.a = text(row, "GameFontHighlight", "RIGHT")
  row.a:SetPoint("LEFT", row, "RIGHT", A_X, 0)
  row.a:SetWidth(72)
  row.b = text(row, "GameFontHighlightSmall", "RIGHT")
  row.b:SetPoint("LEFT", row, "RIGHT", B_X, 0)
  row.b:SetWidth(74)
  row.p = text(row, "GameFontHighlightSmall", "RIGHT")
  row.p:SetPoint("LEFT", row, "RIGHT", P_X, 0)
  row.p:SetWidth(72)
  row.t = text(row, "GameFontHighlightSmall", "RIGHT")
  row.t:SetPoint("LEFT", row, "RIGHT", T_X, 0)
  row.t:SetWidth(74)
  row.go = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  row.go:SetSize(-GO_X, 20)
  row.go:SetPoint("LEFT", row, "RIGHT", GO_X, 0)
  row.go:SetScript("OnClick", function() shop.sell(row.line) end)
  row:SetScript("OnClick", function(self)
    -- Buy and Sell search the item (only a hint when the auction house is closed); flipClick skips during a scan, Sell's
    -- price read included
    if not (self.line and (db.step == 1 or db.step == 5)) then return end
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() and not Scan.running() then state.sel = self.line.id end
    ns.flipClick({ id = self.line.id })
    shop.render()
  end)
  row:SetScript("OnEnter", function(self)
    if self.line then ns.lineTip(self, self.line.id, db.step ~= 1) end
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local empty = CreateFrame("Frame", nil, w)
empty:SetPoint("TOPLEFT", 12, -40)
empty:SetPoint("TOPRIGHT", -12, -40)
empty:SetHeight(120)
local emptyTitle = text(empty, "GameFontNormalLarge", "CENTER")
emptyTitle:SetPoint("TOP", 0, -24)
emptyTitle:SetText(L.noFlipGoing)
local emptyText = text(empty, "GameFontHighlight", "CENTER")
emptyText:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -8)
emptyText:SetWidth(W - 60)
emptyText:SetWordWrap(true)
emptyText:SetText(L.noFlipGoingText)

-- Send step: the alt who sells at home, and the mail.
local mailPanel = CreateFrame("Frame", nil, w)
mailPanel:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, H - 320)   -- from the bottom, under the lines
mailPanel:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, H - 320)
mailPanel:SetHeight(44)
local altLine = fill(mailPanel, "ARTWORK", 0.2, 0.2, 0.2)
altLine:SetPoint("TOPLEFT")
altLine:SetPoint("TOPRIGHT")
altLine:SetHeight(1)
local altLabel = text(mailPanel, "GameFontDisableSmall")
altLabel:SetPoint("TOPLEFT", 0, -14)
altLabel:SetText(L.altLabel)
local altBox = CreateFrame("EditBox", nil, mailPanel, "InputBoxTemplate")
altBox:SetSize(110, 20)
altBox:SetPoint("LEFT", altLabel, "RIGHT", 10, 0)
altBox:SetAutoFocus(false)
altBox:SetMaxLetters(48)
altBox:SetScript("OnEnterPressed", altBox.ClearFocus)
altBox:SetScript("OnEscapePressed", altBox.ClearFocus)
local sendButton = CreateFrame("Button", nil, mailPanel, "UIPanelButtonTemplate")
sendButton:SetSize(180, 22)
sendButton:SetPoint("TOPRIGHT", 0, -8)
local mailNote = text(mailPanel, "GameFontHighlightSmall")
mailNote:SetPoint("TOPLEFT", 0, -34)
mailNote:SetPoint("TOPRIGHT", 0, -34)
mailNote:SetWordWrap(true)

-- Footer: what the step's buttons do, Back, Cancel flip, and Next (Done buying, New flip).
local footLine = fill(w, "ARTWORK", 0.2, 0.2, 0.2)
footLine:SetPoint("BOTTOMLEFT", 12, 40)
footLine:SetPoint("BOTTOMRIGHT", -12, 40)
footLine:SetHeight(1)
local mainButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
mainButton:SetSize(100, 22)
mainButton:SetPoint("BOTTOMRIGHT", -18, 10)   -- clear of the resize grip
local cancelButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
cancelButton:SetSize(90, 22)
cancelButton:SetText(L.cancelFlip)
cancelButton:SetPoint("RIGHT", mainButton, "LEFT", -6, 0)
local backButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
backButton:SetSize(60, 22)
backButton:SetText(L.back)
local footHint = text(w, "GameFontDisableSmall")
footHint:SetPoint("BOTTOMLEFT", 12, 10)
footHint:SetPoint("RIGHT", backButton, "LEFT", -8, 0)
footHint:SetHeight(24)
footHint:SetWordWrap(true)

local changed   -- set below: saves nothing (the flip is the saved table), re-renders both windows

-- Cancel flip asks first; confirmed, the flip ends and nothing is sold or sent back.
StaticPopupDialogs[CANCEL_POPUP] = {
  text = L.cancelAsk, button1 = L.cancelFlip, button2 = L.keepGoing,
  OnAccept = function() Core.flipCancel(db); changed() end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
cancelButton:SetScript("OnClick", function()
  local n = 0
  for _, line in ipairs(db.lines) do n = n + line.bought end
  StaticPopup_Show(CANCEL_POPUP, n)
end)

-- Done buying or Next, by hand at any step, or New flip once done; Back to the step before.
mainButton:SetScript("OnClick", function()
  local from = db.step
  if from == 6 then Core.flipCancel(db) else Core.flipNext(db, have, isAlt()) end
  if from == 4 then ns.trackReceived(db) end
  state.offset, state.sel = 0, nil
  changed()
end)
backButton:SetScript("OnClick", function()
  Core.flipBack(db)
  state.offset, state.sel = 0, nil
  changed()
end)

-- purchases: those waiting for their answer (Core.purchaseSent); commodityTotal: the price of the one being confirmed.
local purchases, commodityTotal = { auctions = {} }, nil

-- Read price depth: the Blackwater depth of the lines still to buy, then each takes how many its flip now says to buy;
-- auto: read by itself, no chat line but a stop's.
local function readDepth(auto)
  local ids = {}
  for _, line in ipairs(db.lines) do
    if not Core.listDone(line) then ids[#ids + 1] = line.id end
  end
  state.unread = nil
  depthButton:Disable()
  ns.depthSearch(ids, function(flipList)
    if flipList then
      local sized, gone = Core.listResize(db.lines, flipList)
      if not auto then chat(format(L.depthDone, sized) .. (gone > 0 and format(L.depthGone, gone) or "")) end
    end
    changed()
  end, auto)
end
depthButton:SetScript("OnClick", function() readDepth() end)

-- At the Blackwater auction house the Buy step reads the price depth by itself, so that no line is bought on a count
-- that prices every listing at the lowest; never while a commodity purchase waits, whose search it would replace,
-- nor during a Vendor tab's scan or purchase.
function shop.autoDepth()
  if not (db and db.step == 1 and ns.house() == "Blackwater") then return end
  state.unread = true   -- until a read starts: what holds it back now calls readUnread at its end
  if Scan.running() or commodityTotal or purchases.commodity or ns.vendor.busy() then return end
  for _, line in ipairs(db.lines) do
    if not Core.listDone(line) then return readDepth(true) end
  end
  state.unread = nil
end

-- At the end of a scan, a search or a purchase (a second after a commodity's, as the auction window may search then).
function shop.readUnread() if state.unread then shop.autoDepth() end end

-- Recap: the Sell step's price, read at the click, before posting ---------------

local recap = CreateFrame("Frame", nil, w, "BackdropTemplate")
recap:SetSize(340, 336)
recap:SetPoint("TOPLEFT", w, "TOPRIGHT", 8, -40)
recap:SetFrameStrata("DIALOG")
recap:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
recap:SetBackdropColor(0.04, 0.04, 0.055, 0.97)
recap:SetBackdropBorderColor(0.35, 0.35, 0.42, 1)
recap:EnableMouse(true)
recap:Hide()
local recapTitle = text(recap, "GameFontNormalLarge")
recapTitle:SetPoint("TOPLEFT", 12, -10)
recapTitle:SetWidth(316)
local kv = {}
local function recapRow(key, label, y)
  local k = text(recap, "GameFontHighlightSmall")
  k:SetPoint("TOPLEFT", 12, y)
  k:SetTextColor(0.66, 0.66, 0.66)
  k:SetText(label)
  local v = text(recap, "GameFontHighlightSmall", "RIGHT")
  v:SetPoint("TOPRIGHT", -12, y)
  v:SetWidth(150)
  kv[key] = { k = k, v = v }
end
recapRow("qty", L.recapQty, -36)
recapRow("sold", L.tipMkSold, -56)   -- how fast it sells, to choose the quantity
recapRow("rate", L.tipMkRate, -76)
recapRow("suggested", L.recapSuggested, -96)
recapRow("avg", L.colAvgMarket, -116)
recapRow("lowest", L.recapLowest, -136)
recapRow("price", L.recapPrice, -156)
recapRow("duration", L.recapDuration, -176)
recapRow("worth", L.recapWorth, -200)
recapRow("profit", L.recapProfit, -220)
recapRow("advised", L.recapAdvised, -240)
kv.duration.v:SetText(L.recapHours)
local recapLine = fill(recap, "ARTWORK", 0.2, 0.2, 0.2)
recapLine:SetPoint("TOPLEFT", 12, -194)
recapLine:SetPoint("TOPRIGHT", -12, -194)
recapLine:SetHeight(1)
local function recapBox(anchor, width)
  local box = CreateFrame("EditBox", nil, recap, "InputBoxTemplate")
  box:SetSize(width, 16)
  box:SetPoint("RIGHT", anchor, "RIGHT", 0, 0)
  box:SetAutoFocus(false)
  box:SetJustifyH("RIGHT")
  box:SetFontObject(GameFontHighlightSmall)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  return box
end
local qtyBox = recapBox(kv.qty.v, 46)
qtyBox:SetNumeric(true)
qtyBox:SetMaxLetters(5)
local priceBox = recapBox(kv.price.v, 110)
local recapWarn = text(recap, "GameFontHighlightSmall")
recapWarn:SetPoint("TOPLEFT", 12, -260)
recapWarn:SetWidth(316)
recapWarn:SetWordWrap(true)
recapWarn:SetTextColor(1, 0.29, 0.29)
local recapHelp = text(recap, "GameFontHighlightSmall")
recapHelp:SetPoint("TOPLEFT", 12, -288)
recapHelp:SetWidth(316)
recapHelp:SetWordWrap(true)
recapHelp:SetText(L.recapHelp)
local postButton = CreateFrame("Button", nil, recap, "UIPanelButtonTemplate")
postButton:SetSize(110, 22)
postButton:SetPoint("BOTTOMRIGHT", -12, 10)
local recapCancel = CreateFrame("Button", nil, recap, "UIPanelButtonTemplate")
recapCancel:SetSize(80, 22)
recapCancel:SetPoint("RIGHT", postButton, "LEFT", -6, 0)
recapCancel:SetText(L.cancel)
recapCancel:SetScript("OnClick", function() recap:Hide() end)
local toGoods = CreateFrame("Button", nil, recap, "UIPanelButtonTemplate")
toGoods:SetSize(110, 22)
toGoods:SetPoint("BOTTOMLEFT", 12, 10)
toGoods:SetText(L.toGoods)

-- The advised resale price of the line in the recap (Core.advisedSell), nil without target nor paid each.
local function advised(line)
  return Core.advisedSell(line.target, Core.paidEach(line), StockpileDB.flipRules.pct)
end

-- What the recap sells: the flip's line, else a Goods line sold by hand (recap.goods: { id, left, paid }).
local function recapItem()
  local g, line = recap.goods, recap.line
  if g then return g.id, g.left, g.paid end
  return line.id, line.received - line.posted, Core.paidEach(line)
end

-- The quantity typed (1 to what is left), the price typed, posted as is: what it brings after the cut and the profit on
-- what was paid.
local function recapRead()
  local _, left = recapItem()
  local qty = Core.batchQty(qtyBox:GetText())
  qty = qty and min(qty, left)
  local unit = Core.parsePrice(priceBox:GetText())
  if unit and unit < 1 then unit = nil end
  return qty, unit
end

local function updateRecap()
  local qty, unit = recapRead()
  local worth, profit
  if qty and unit then worth, profit = Core.recap(qty, unit, select(3, recapItem())) end
  kv.worth.v:SetText(worth and money(worth) or DASH)
  kv.profit.v:SetText(profit and ((profit >= 0 and GREEN or RED) .. money(profit, true) .. "|r") or DASH)
  local loss = profit and profit < 0
  local adv = recap.line and advised(recap.line)   -- a Goods sale has no advised price (FR-125)
  kv.advised.v:SetText(adv and money(adv) or DASH)
  recapWarn:SetText(loss and format(L.recapLoss, money(-profit), adv and money(adv) or DASH) or "")
  toGoods:SetEnabled(adv ~= nil)
  toGoods:SetShown(recap.line ~= nil)
  postButton:SetText(loss and L.postAnyway or L.postBtn)
  postButton:SetEnabled(qty ~= nil and unit ~= nil)
end
qtyBox:SetScript("OnTextChanged", updateRecap)
priceBox:SetScript("OnTextChanged", updateRecap)

-- p: Core.sellPrice's, empty without any price (it is then typed). goods: a Goods line sold by hand ({ id, left, paid })
-- instead of the flip's line, the recap then over the main window.
local function openRecap(line, p, goods)
  recap.line, recap.goods = line, goods
  local id, left = recapItem()
  local anchor = goods and SeloStockpileFrame or w
  recap:SetParent(anchor)
  recap:SetFrameStrata("DIALOG")
  recap:ClearAllPoints()
  if goods then recap:SetPoint("TOP", anchor, "TOP", 0, -56) else recap:SetPoint("TOPLEFT", w, "TOPRIGHT", 8, -40) end
  recapTitle:SetText(format(L.recapTitle, itemLabel(id)))
  local _, sold, rate = ns.Tsm.saleStats(id)
  kv.sold.v:SetText(sold and Core.perDay(sold) or DASH)
  kv.rate.v:SetText(rate and Core.saleRate(rate) or DASH)
  local d = ns.Tsm.available() and ns.Tsm.read(id) or {}
  local avg = Core.average(d.market, d.region)
  kv.avg.v:SetText(avg and money(avg) or DASH)
  local advice = Core.sellAdvice(sold, rate, left)
  kv.suggested.v:SetText(advice and format(L.recapOf, advice, left) or DASH)
  kv.lowest.k:SetText(p.age and format(L.confirmScan, ns.houseName(ns.house()), (Core.scanAge(p.age)))
    or L[p.source or "recapLowest"])
  kv.lowest.v:SetText(p.lowest and money(p.lowest) or GREY .. L.recapNone .. "|r")
  recapHelp:SetText(p.lowest and not p.source and L.recapHelp or L.recapHelpNotLive)
  qtyBox:SetText(format("%d", advice or left))
  priceBox:SetText(p.price and Core.moneyText(p.price) or "")
  recap:Show()
  updateRecap()
end

postButton:SetScript("OnClick", function()
  local line, goods = recap.line, recap.goods
  local qty, unit = recapRead()
  if not ((line or goods) and qty and unit) then return end
  local n = ns.postAt(recapItem(), qty, unit)
  if not n then return end
  -- counted once the auction house confirms the auction (AUCTION_HOUSE_AUCTION_CREATED), so a refused post is not; a
  -- Goods post waits in the same queue, so its confirmation is not taken for a flip post's, and counts for no flip
  state.posts[#state.posts + 1] = { id = recapItem(), n = n, at = GetTime(), goods = goods ~= nil }
  if goods then return recap:Hide() end
  recap:Hide()
  changed()
end)

-- Add to Goods: the item leaves the flip, what is left to sell tracked on Goods at the advised resale price.
toGoods:SetScript("OnClick", function()
  local line, sell = recap.line, advised(recap.line)
  if not (line and sell and Core.flipToGoods(db, line.id)) then return end
  local paid = Core.paidEach(line)
  ns.track(line.id, function(e) Core.goodsFromFlip(e, sell, paid, line.received - line.posted) end)
  chat(format(L.toGoodsDone, itemLink(line.id), money(sell)))
  recap:Hide()
  changed()
end)

-- A confirmed auction counts the oldest flip post waiting, those older than POST_WAIT seconds dropped (refused); a
-- Goods sale's post takes its turn and counts for nothing.
-- shortcut: a Deals post confirmed while a flip post waits would count for the flip; match the auction's item if it
-- ever matters.
local POST_WAIT = 10
local function auctionCreated()
  local now = GetTime()
  while state.posts[1] and now - state.posts[1].at > POST_WAIT do table.remove(state.posts, 1) end
  local p = table.remove(state.posts, 1)
  if not p or p.goods then return end
  Core.flipPosted(db, p.id, p.n)
  changed()
end

-- A scan of house (UI.lua), or a post's search of one item (only) written into it: a recap open on an older price closes,
-- and at the faction house of the flip's sale, its lines follow.
local function home() return GetRealmName() .. " " .. faction() end
function shop.scanned(house, items, stats, only)
  if recap:IsShown() and (not only or only == recapItem()) then recap:Hide() end
  if house ~= faction() or db.home ~= home() then return end
  Core.flipRetarget(db, items, stats, StockpileDB.flipRules.pct)
  shop.render()
end

-- Sell reads the lowest price at this auction house now, then opens the recap.
function shop.sell(line)
  if not line or state.reading then return end
  if Scan.running() then return chat(L.sellBusy) end
  recap:Hide()
  state.reading = line.id
  shop.render()
  ns.lowestNow(line.id, function(p)
    state.reading = nil
    if p and db.step == 5 and atFactionHouse() and Core.listFind(db.lines, line.id) then
      -- Profit each then follows the price proposed; none: back to the flip's
      line.live = p.price
      if have(line.id) > 0 then db.home = db.home or home() end   -- a flip started before it was kept: its seller
      openRecap(line, p)
    end
    shop.render()
  end)
end

-- A Goods line's Sell (UI.lua, at an open auction house): the same price read, then the same recap, for what the bags
-- hold (left), with the paid each TSM knows.
function shop.sellGoods(id, left, paid)
  if state.reading then return chat(L.sellReading) end
  recap:Hide()
  state.reading = id
  shop.render()
  ns.lowestNow(id, function(p)
    state.reading = nil
    if p and ns.house() and SeloStockpileFrame:IsShown() then
      openRecap(nil, p, { id = id, left = left, paid = paid })
    end
    shop.render()
  end)
end

-- Mail -----------------------------------------------------------------------

-- The flip's items in the bags that can be mailed: { [id] = { { bag, slot, count }, ... } }.
local function bagStacks()
  local listed, stacks = {}, {}
  for _, line in ipairs(db.lines) do listed[line.id] = true end
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and listed[info.itemID] and not info.isBound and not info.isLocked then
        stacks[info.itemID] = stacks[info.itemID] or {}
        table.insert(stacks[info.itemID], { bag, slot, info.stackCount })
      end
    end
  end
  return stacks
end

local SEND_TIMEOUT = 15   -- seconds for a mail to fill and leave; past it, its attachments go back to the bags

-- failed: the mail did not leave, so its attachments go back to the bags and nothing counts as sent.
local function stopSending(why, failed)
  if failed then ClearSendMail() end
  if why then chat(format(L.mailFailed, why)) end
  state.sending = nil
  changed()
end

-- A free slot of a plain bag, for a split stack.
local function freeSlot()
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if free > 0 and family == 0 then
      for slot = 1, C_Container.GetContainerNumSlots(bag) do
        if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
      end
    end
  end
end

-- What the mail being written carries: { { id, count } }, read from its slots.
local function attachments()
  local items = {}
  for i = 1, PER_MAIL do
    local _, id, _, count = GetSendMailItem(i)
    if id then items[#items + 1] = { id, count } end
  end
  return items
end

-- Sent once every attachment shows in the mail (the client may show the last one a moment later: MAIL_SEND_INFO_UPDATE);
-- what it carries then is what counts once it leaves.
local function sendWhenFilled()
  local q = state.sending
  if not (q and q.attached) or q.mailing then return end
  local items = attachments()
  if #items < q.attached then return end
  q.items, q.mailing = items, true
  SetSendMailMoney(0)
  SetSendMailCOD(0)
  SendMail(q.to, L.mailSubject, "")
end

-- As TradeSkillMaster mails (LibTSMService Mail/Internal/Send.lua): a stack to split goes first to a free bag slot, which
-- then stands for it in the mail's plan; each attachment is picked up from its bag slot and dropped on the mail's first
-- free slot; then SendMail, counted only on its success event.
local function attachAll()
  local q = state.sending
  if not q or q.split or q.attached then return end
  local plan = q.plan
  if #plan.list == 0 then return stopSending(L.whyGone, true) end
  for _, a in ipairs(plan.list) do
    if a.split then
      local bag, slot = freeSlot()
      if not bag then return stopSending(L.whyNoSlot, true) end
      C_Container.SplitContainerItem(a.bag, a.slot, a.count)
      local split = GetCursorInfo() == "item"
      if split then C_Container.PickupContainerItem(bag, slot) end
      if not split or GetCursorInfo() then
        ClearCursor()
        return stopSending(format(L.whySplit, itemName(a.id)), true)
      end
      q.split = { bag, slot, a }   -- BAG_UPDATE_DELAYED or ITEM_LOCK_CHANGED goes on once the new stack is in place
      return
    end
  end
  for _, a in ipairs(plan.list) do
    C_Container.PickupContainerItem(a.bag, a.slot)
    if GetCursorInfo() ~= "item" then
      ClearCursor()
      return stopSending(format(L.whyPickup, itemName(a.id)), true)
    end
    ClickSendMailItemButton()
    if GetCursorInfo() then
      ClearCursor()
      return stopSending(format(L.whyAttach, itemName(a.id)), true)
    end
  end
  q.attached = #plan.list
  sendWhenFilled()
end

-- The split stack in place, it and its source no longer locked: it stands for the split in the plan, and the mail goes on.
local function splitDone()
  local q = state.sending
  local s = q and q.split
  if not s then return end
  local a = s[3]
  local made, from = C_Container.GetContainerItemInfo(s[1], s[2]), C_Container.GetContainerItemInfo(a.bag, a.slot)
  if not made or made.isLocked or (from and from.isLocked) then return end
  q.split = nil
  a.bag, a.slot, a.split = s[1], s[2], false
  attachAll()
end

local function send()
  if not (state.mailbox and db.alt and db.step == 3) or state.sending then return end
  if GetCursorInfo() then return chat(L.mailBusy) end
  local plan = Core.mailPlan(db.lines, bagStacks(), PER_MAIL)
  if #plan.list == 0 then return end
  if SendMailFrame and not SendMailFrame:IsShown() and MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, MailFrameTab2, 2) end
  ClearSendMail()
  local q = { to = db.alt, plan = plan }
  state.sending = q
  changed()
  -- A mail that does not fill is dropped after SEND_TIMEOUT; once SendMail is called, only its success or MAIL_FAILED
  -- end it, so a late success still counts.
  -- shortcut: a mail sent with neither answer keeps Send busy until /reload.
  C_Timer.After(SEND_TIMEOUT, function()
    if state.sending == q and not q.mailing then stopSending(L.whyTimeout, true) end
  end)
  attachAll()
end
sendButton:SetScript("OnClick", send)

-- Only once the mail is gone are its items counted as sent, so a failed mail is sent again on the next click; once all
-- is sent, the flip goes on to Receive.
local function mailSent()
  local q = state.sending
  local parts = {}
  for i, c in ipairs(Core.flipSent(db, q.items)) do parts[i] = format("%d %s", c.n, itemLink(c.id)) end
  chat(format(L.sentChat, q.to, table.concat(parts, ", ")))
  stopSending()
end

-- Render ---------------------------------------------------------------------

local COLS = { { L.colBuyBought, L.colMax }, { L.colInBags, L.colBuyBought }, { L.colToSend, L.colSent },
  { L.colReceived, L.colSent }, { L.colToSell, L.colPaid } }

local function signed(copper) return (copper >= 0 and GREEN or RED) .. money(copper, true) .. "|r" end

local function fillLine(row, e, done)
  local line, s = e.line, db.step
  row.line = line
  row.tick:SetShown(done)
  row.sel:SetShown(((s == 1 or s == 5) and state.sel == line.id) or state.reading == line.id)
  row.icon:SetTexture(C_Item.GetItemIconByID(line.id))
  row.name:SetText(done and (GREY .. itemName(line.id) .. "|r") or itemLabel(line.id))
  if s == 1 then
    local b = format("%d", e.a)
    row.a:SetText((done and GREEN .. b .. "|r" or e.a > 0 and ORANGE .. b .. "|r" or b) .. format(" / %d", e.b))
    row.b:SetText(money(line.max))
  elseif s >= 5 then
    row.a:SetText(done and format(L.postedTag, line.posted) or format("%d", e.a))
    row.b:SetText(e.b and money(e.b) or DASH)
  else
    row.a:SetText(((s == 2 or s == 4) and e.a > 0 and not done) and ORANGE .. format("%d", e.a) .. "|r" or format("%d", e.a))
    row.b:SetText(format("%d", e.b))
  end
  local each = Core.profitEach(line)
  row.p:SetText(each and signed(each) or DASH)
  row.t:SetText(line.bought > 0 and money(Core.lineTotal(line)) or DASH)
  for _, f in ipairs({ row.b, row.p, row.t }) do f:SetAlpha(done and 0.55 or 1) end
  row.go:SetShown(s == 5 and not done)
  if s == 5 and not done then
    row.go:SetText(state.reading == line.id and L.reading or L.sell)
    row.go:SetEnabled(atFactionHouse() and not Scan.running() and not state.reading)
  end
end

local function fillMail()
  local alt = db.alt
  mailNote:SetText(alt and format(L.mailNote, alt) or L.altNote)
  if not alt then
    sendButton:SetText(L.setAltFirst)
    return sendButton:Disable()
  end
  local plan = Core.mailPlan(db.lines, bagStacks(), PER_MAIL)
  local label = format(L.sendTo, alt)
  if plan.owed > 0 and #plan.list == 0 then label = L.notInBagsYet
  elseif plan.mails > 1 then label = format(L.sendToOf, alt, plan.mails) end
  sendButton:SetText(label)
  sendButton:SetEnabled(state.mailbox and #plan.list > 0 and not state.sending)
  return plan
end

local function fillCard(s, v)
  local alt = db.alt or "?"
  local count
  if s == 1 then
    local spent = 0
    for _, line in ipairs(db.lines) do spent = spent + line.spent end
    cardBig:SetText(L.step1Big)
    cardDo:SetText(L.step1Do)
    local profit = Core.flipProfit(db.lines)
    count = format(L.step1Count, v.got, v.total, money(spent), profit and signed(profit) .. DIM or "—")
  elseif s == 2 then
    cardBig:SetText(L.step2Big)
    cardDo:SetText(L.step2Do)
    count = format(L.step2Count, v.got, v.total)
  elseif s == 3 then
    local plan = fillMail()
    cardBig:SetText(L.step3Big)
    cardDo:SetText(format(L.step3Do, v.total - v.got, plan and plan.mails or 0))
    count = ""
  elseif s == 4 then
    cardBig:SetText(format(L.step4Big, alt))
    cardDo:SetText(isAlt() and L.step4Do or format(L.step4Other, alt))
    count = format(L.step4Count, v.got, v.total)
  elseif s == 5 then
    cardBig:SetText(format(L.step5Big, faction()))
    cardDo:SetText(atFactionHouse() and L.step5Do or ORANGE .. format(L.step5Go, faction()) .. "|r")
    count = format(L.step5Count, v.got, v.total)
  else
    cardBig:SetText(GREEN .. L.step6Big .. "|r")
    cardDo:SetText(L.step6Do)
    count = format(L.step5Count, v.got, v.total)
  end
  cardCount:SetText(DIM .. count .. "|r")
  bar:SetWidth(max(1, (w:GetWidth() - 44) * (v.total > 0 and v.got / v.total or 0)))
end

local FOOT = { L.step1Foot, L.step2Foot, "", L.step4Foot, L.step5Foot, "" }   -- a step not complete: L.notDone

function shop.render()
  if not db or not w:IsShown() then return end
  local s = db.step
  empty:SetShown(s == nil)
  for _, part in ipairs({ card, cols, cancelButton, footHint, footLine }) do part:SetShown(s ~= nil) end
  for i, st in ipairs(steps) do
    st:SetShown(s ~= nil)
    local done, on = s and i < s, i == s
    st.bg:SetColorTexture(1, 1, 1, on and 0.12 or 0.05)
    st.line:SetColorTexture(done and 0.25 or on and 1 or 0.2, done and 0.88 or on and 0.82 or 0.2, done and 0.25 or on and 0 or 0.2)
    st.label:SetTextColor(done and 0.25 or on and 1 or 0.66, done and 0.88 or on and 1 or 0.66, done and 0.25 or on and 1 or 0.66)
  end
  depthButton:SetShown(s == 1)
  mailPanel:SetShown(s == 3)
  if s ~= 5 and not recap.goods then recap:Hide() end   -- a Goods sale stays open whatever the flip's step
  local shown, v = {}, nil
  if s then
    v = Core.flipView(db, have)
    fillCard(s, v)
    local c = COLS[min(s, 5)]
    colA:SetText(c[1]:upper())
    colB:SetText(c[2]:upper())
    for _, e in ipairs(v.open) do shown[#shown + 1] = { e, false } end
    for _, e in ipairs(v.done) do shown[#shown + 1] = { e, true } end
    depthButton:SetEnabled(#v.open > 0)
    cancelButton:SetShown(s < 6)
    backButton:SetShown(s > 1)
    backButton:ClearAllPoints()
    backButton:SetPoint("RIGHT", s < 6 and cancelButton or mainButton, "LEFT", -6, 0)
    footHint:SetText(s < 6 and v.got < v.total and L.notDone[s] or FOOT[s])
    mainButton:Show()
    mainButton:SetText((s == 1 and L.doneBuying) or (s == 6 and L.newFlip) or L.next)
    if not altBox:HasFocus() then altBox:SetText(db.alt or "") end
  else
    mainButton:Hide()
    backButton:Hide()
  end
  state.offset = max(0, min(state.offset, #shown - rowsShown))
  for i = #rows + 1, rowsShown do rows[i] = newRow(i) end
  for i, row in ipairs(rows) do
    local e = i <= rowsShown and shown[i + state.offset] or nil
    row:SetShown(e ~= nil)
    row.line = nil
    if e then fillLine(row, e[1], e[2]) end
  end
end

local infoReceived = Core.soon(C_Timer.After, 0.1, shop.render)   -- at most once every 0.1 s, as UI.lua's

-- The flip history follows every change of the flip: its steps' times, purchases, posts, its end.
local function record() Core.historySync(hist, db, time()) end

changed = function()
  record()
  shop.render()
  ns.render()
end

function shop.toggle() w:SetShown(not w:IsShown()) end
function shop.open() w:Show() end

-- Start flip: the ticked flips, each with the quantity Flip suggests and its dearest listing that pays as the most each.
function shop.start(picked)
  if not (db and Core.flipStart(db, picked, heldNow)) then return end
  db.home = home()
  state.offset, state.sel = 0, nil
  w:Show()
  changed()
  shop.autoDepth()
end

-- Add to flip: the ticked flips not in the flip join it (Core.flipAdd); a flip window closed by hand stays closed.
function shop.add(picked)
  local n = Core.flipAdd(db, picked, heldNow)
  if n == 0 then return end
  state.offset, state.sel = 0, nil
  chat(format(L.addedChat, n))
  changed()
  state.unread = true   -- away from Blackwater too
  shop.autoDepth()
end

-- The Add to flip button: how many of the ticked flips are not in the flip, whether its step takes them, its tooltip.
function shop.addable(picked)
  local n, open = #Core.flipNew(db, picked), db.step <= 2
  local why = (db.step == 6 and L.addDone) or (not open and L.addLate) or (n > 0 and L.addTip)
    or (#picked > 0 and L.addAll) or L.addNone
  return n, open, why
end

-- On the alt at Receive, what reached its bags counts as received.
local function receive()
  if db.step == 4 and isAlt() then
    Core.flipReceive(db, have)
    if db.step == 5 then ns.trackReceived(db) end
    record()
  end
end

altBox:SetScript("OnTextChanged", function(self, userInput)
  if not userInput then return end
  local name = strtrim(self:GetText())
  db.alt = name ~= "" and name or nil
  fillMail()
end)
w:SetScript("OnShow", shop.render)
w:SetScript("OnSizeChanged", function(_, width, h)
  placeSteps(width)
  rowsShown = ROWS + floor((h - H) / ROW_H)
  shop.render()
end)
ns.ui.newGrip(w, W, H, function()
  db.size = { w:GetSize() }
  local point, _, rel, x, y = w:GetPoint()
  db.point = { point, rel, x, y }   -- the grip pins the top-left corner
end)
w:SetScript("OnHide", function() if not recap.goods then recap:Hide() end end)
SeloStockpileFrame:HookScript("OnHide", function() if recap.goods then recap:Hide() end end)   -- a Goods sale
w:SetScript("OnMouseWheel", function(_, delta)
  state.offset = state.offset - delta
  shop.render()
end)

-- Purchases ------------------------------------------------------------------
-- The game's and TradeSkillMaster's auction windows both buy through C_AuctionHouse: what is bought is read from the
-- call, then counted when the game confirms the purchase. Purchases arrive by mail, so the bags cannot tell.

-- Any purchase counts as held at once (Core.incomingAdd); all but the Vendor tab's may be the flip's.
local function bought(p)
  if not p then return end
  Core.incomingAdd(ns.incoming(), UnitName("player"), p)
  C_Timer.After(p.tsm and 0.5 or 0, ns.refresh)   -- TSM counts its own a moment after the same answer
  if p.vendor then return end
  if not isAlt() then Core.flipHeld(db, have) end
  local line = Core.flipBuy(db, p.id, p.n, p.paid)
  if not line then return end
  chat(format(Core.listDone(line) and L.boughtDoneChat or L.boughtChat, p.n, itemLink(p.id), line.bought, line.n))
  changed()
end

-- A quote let go no longer holds the price depth read back.
hooksecurefunc(C_AuctionHouse, "CancelCommoditiesPurchase", function()
  commodityTotal = nil
  C_Timer.After(1, shop.readUnread)
end)
-- ns.vendorBuying: the Vendor tab's line being bought (Vendor.lua).
local function sent(id, n, paid, auctionID)
  local vendor = ns.vendorBuying ~= nil
  Core.purchaseSent(purchases, { id = id, n = n, paid = paid, vendor = vendor, tsm = not vendor and ns.Tsm.auctionShown() },
    auctionID)
end
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
  sent(itemID, quantity, commodityTotal)
  commodityTotal = nil
end)
-- The auction's item, else (no info for it any more) the row of the last item search that holds it.
local lastItemKey
local function auctionItem(auctionID)
  local info = C_AuctionHouse.GetAuctionInfoByID(auctionID)
  if info and info.itemKey then return info end
  if not lastItemKey then return nil end
  for i = 1, C_AuctionHouse.GetNumItemSearchResults(lastItemKey) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(lastItemKey, i)
    if r and r.auctionID == auctionID then return r end
  end
end
hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auctionID, bid)
  local l = ns.vendorBuying
  if l then return sent(l.id, l.n, bid, auctionID) end
  local info = auctionItem(auctionID)
  if info then sent(info.itemKey.itemID, info.quantity or 1, bid, auctionID) end
end)

-- Sales ----------------------------------------------------------------------
-- An auction house mail taken, from the game's mailbox or TradeSkillMaster's, counts for the flip history: a sale (its
-- invoice: item name, total price, count) or an auction back (expired or cancelled: its attachments). As
-- NaowhForever_Market's Ledger does, a take is read when it is asked, then counted only once the inbox shows it done
-- (fewer such mails, or attachments, than when asked), so a refused take (bags full) counts nothing and a second click
-- on the same mail counts once. pending: { [key] = { kind, id, sender, subject, money, link, copies, list } }, list the
-- takes asked, { n, gross, at }, oldest first.
-- shortcut: an auction house mail is kept 30 days, so its arrival (the sale's time) is read from its days left; a sale
-- of a flip's item posted from Deals counts for the flip, capped at what the flip posted.
local MAIL_DAYS = 30
local BACK = { AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT }
local ATTACHMENTS = ATTACHMENTS_MAX_RECEIVE or 16
local pending = {}

local function flipItemNamed(name)
  for _, rec in ipairs(hist.flips) do
    for _, it in ipairs(rec.items) do
      if C_Item.GetItemInfo(it.id) == name then return it.id end
    end
  end
end

-- The mails (a sale: same sender, subject and money still there) or attachments (an auction back: same item link) left.
local function copies(t)
  local n = 0
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, money = GetInboxHeaderInfo(i)
    if sender == t.sender and subject == t.subject then
      if t.link then
        for a = 1, ATTACHMENTS do
          if GetInboxItemLink(i, a) == t.link then n = n + 1 end
        end
      elseif money == t.money then
        n = n + 1
      end
    end
  end
  return n
end

local function ask(kind, id, sender, subject, money, link, take)
  local key = table.concat({ kind, tostring(sender), subject, tostring(money), tostring(link) }, "|")
  local p = pending[key]
  if not p then
    p = { kind = kind, id = id, sender = sender, subject = subject, money = money, link = link, list = {} }
    p.copies = copies(p)
    pending[key] = p
  end
  p.list[#p.list + 1] = take
end

-- Each take the inbox shows done is counted, the mails or attachments gone standing for the oldest takes asked.
local function settle()
  local n = 0
  for key, p in pairs(pending) do
    local now = copies(p)
    for _ = 1, min(p.copies - now, #p.list) do
      local t = table.remove(p.list, 1)
      n = n + Core.historyMail(hist, p.kind, p.id, t[1], t[2], t[3])
    end
    p.copies = now
    if #p.list == 0 then pending[key] = nil end
  end
  if n > 0 then ns.render() end
end

-- attachment: one (TakeInboxItem), all (AutoLootMailItem), or none (TakeInboxMoney).
local function mailTaken(index, attachment, money)
  if not hist or not index then return end
  local _, _, sender, subject, cash, _, daysLeft = GetInboxHeaderInfo(index)
  if not subject then return end
  local at = time() - floor((MAIL_DAYS - (daysLeft or MAIL_DAYS)) * 86400)
  local invoice, name, _, bid, _, _, _, _, _, _, count = GetInboxInvoiceInfo(index)
  if money and invoice == "seller" and (cash or 0) > 0 then
    local id = name and flipItemNamed(name)
    if id then ask("sold", id, sender, subject, cash, nil, { count or 1, bid or 0, at }) end
    return
  end
  if attachment == nil then return end
  for _, pattern in ipairs(BACK) do
    if subject:find((pattern:gsub("%%s", "")), 1, true) then
      local from, to = attachment == true and 1 or attachment, attachment == true and ATTACHMENTS or attachment
      for a = from, to do
        local _, id, _, qty = GetInboxItem(index, a)
        if id then ask("returned", id, sender, subject, nil, GetInboxItemLink(index, a), { qty or 1, 0, at }) end
      end
      return
    end
  end
end

hooksecurefunc("TakeInboxMoney", function(index) mailTaken(index, nil, true) end)
hooksecurefunc("TakeInboxItem", function(index, attachment) mailTaken(index, attachment or 1) end)
hooksecurefunc("AutoLootMailItem", function(index) mailTaken(index, true, true) end)

-- The inbox read with the mailbox open: TSM counts it on the next frame, if still open then; a frame later, what this
-- character bought is TSM's to count.
local function inboxRead()
  C_Timer.After(0, function()
    if not state.mailbox then return end
    C_Timer.After(0, function()
      if Core.incomingRead(ns.incoming(), UnitName("player")) then ns.refresh() end
    end)
  end)
end

-- Events ---------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "MAIL_SHOW",
  "MAIL_CLOSED", "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_SUCCESS", "MAIL_FAILED", "UI_ERROR_MESSAGE", "ITEM_LOCK_CHANGED",
  "COMMODITY_PRICE_UPDATED",
  "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW",
  "AUCTION_HOUSE_CLOSED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_AUCTION_CREATED", "MAIL_INBOX_UPDATE" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "ADDON_LOADED" then
    if a1 ~= addonName then return end
    StockpileDB = StockpileDB or {}
    StockpileDB.shopping = StockpileDB.shopping or { lines = {} }
    db = StockpileDB.shopping
    StockpileDB.flipHistory = StockpileDB.flipHistory or { flips = {} }
    hist = StockpileDB.flipHistory
    if not db.step then wipe(db.lines) end   -- the former shopping list's lines; its alt stays
    if not db.keptBought then   -- once: a flip saved while To buy read 1 without price depth
      Core.keepBought(db)
      db.keptBought = true
    end
    if db.size then w:SetSize(ns.ui.fitSize(db.size, W, H)) end
    if db.point then
      w:ClearAllPoints()
      w:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    end
  elseif not db then
    return
  elseif event == "PLAYER_ENTERING_WORLD" then
    -- (login, reload), neither on a zone change. The alt logging on at Receive: its bags as they are now are the baseline
    -- (Core.flipReceive). The window opens on a flip in progress, on any character; a flip done only waits for New flip
    state.world = true
    if (a1 or a2) and not isAlt() then Core.flipHeld(db, have) end
    if a1 then receive() end
    if (a1 or a2) and db.step and db.step < 6 then w:Show() end
  elseif event == "BAG_UPDATE_DELAYED" then
    if state.world and not isAlt() then Core.flipHeld(db, have) end
    receive()
    changed()
    splitDone()
  elseif event == "MAIL_SHOW" then
    state.mailbox = true
    -- the names of the flips' items, which a sold mail gives instead of the id, loaded before any mail is taken
    for _, rec in ipairs(hist.flips) do
      for _, it in ipairs(rec.items) do
        if it.sold + it.returned < it.posted then C_Item.RequestLoadItemDataByID(it.id) end
      end
    end
    shop.render()
  elseif event == "MAIL_CLOSED" then
    state.mailbox = false
    if state.sending and not state.sending.mailing then stopSending(L.whyClosed) end   -- a mail sent waits for its answer
    settle()
    wipe(pending)   -- a take not done by now was refused
    shop.render()
  elseif event == "MAIL_INBOX_UPDATE" then
    settle()
    inboxRead()
  elseif event == "MAIL_SEND_INFO_UPDATE" then
    sendWhenFilled()
    shop.render()
  elseif event == "MAIL_SEND_SUCCESS" or event == "MAIL_SUCCESS" then   -- TradeSkillMaster waits for MAIL_SUCCESS
    if state.sending and state.sending.mailing then mailSent() end
  elseif event == "MAIL_FAILED" then
    if state.sending then stopSending(state.sending.err or L.whyRefused, true) end
  elseif event == "UI_ERROR_MESSAGE" then
    -- (errorType, message): why the game refuses the mail, once it is sent
    if state.sending and state.sending.mailing then state.sending.err = a2 end
  elseif event == "ITEM_LOCK_CHANGED" then
    splitDone()
  elseif event == "COMMODITY_PRICE_UPDATED" then
    commodityTotal = a2   -- unit price, total price
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
    bought(Core.purchaseAnswer(purchases, true))
    C_Timer.After(1, shop.readUnread)
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    Core.purchaseAnswer(purchases, false)
    C_Timer.After(1, shop.readUnread)
  elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    if a1 then bought(Core.purchaseAnswer(purchases, true, a1)) end   -- also fires for a commodity, whose id was never recorded here
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    lastItemKey = a1
  elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
    auctionCreated()
  elseif event == "AUCTION_HOUSE_SHOW" then
    C_Timer.After(0, shop.render)   -- once UI.lua knows which house is open
    C_Timer.After(1, shop.autoDepth)   -- after the auction window's own opening queries, which would stop it
  elseif event == "AUCTION_HOUSE_CLOSED" then
    purchases.commodity = nil
    wipe(purchases.auctions)
    wipe(state.posts)
    commodityTotal, lastItemKey = nil, nil
    recap:Hide()
    C_Timer.After(0, shop.render)
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    infoReceived()
  end
end)
