local addonName, ns = ...
local L, Core = ns.L, ns.Core
local text, fill, itemLabel, chat = ns.ui.text, ns.ui.fill, ns.ui.itemLabel, ns.ui.chat
local format, floor, max, min = string.format, math.floor, math.max, math.min
local money = Core.money

-- The shopping list: flips ticked on the Flip tab, ticked off by the purchases, mailed to the alt.
local W, H, ROW_H, ROWS = 380, 466, 22, 10
local PER_MAIL = ATTACHMENTS_MAX_SEND or 12
local DIM, ORANGE, GREEN, GREY = "|cffa8a8a8", "|cffffb400", "|cff3fe03f", "|cff808080"
local GROUP = "Selo Shopping"

local db   -- StockpileDB.shopping: { lines (Core's list lines), alt, point, size = { w, h } }
local state = { offset = 0 }   -- mailbox: the mailbox is open; sending: the mail being filled, then sent
local shop = {}
ns.shop = shop

function shop.has(id) return db ~= nil and Core.listFind(db.lines, id) ~= nil end
function shop.count() return db and #db.lines or 0 end

local function itemName(id) return C_Item.GetItemInfo(id) or ("item:" .. id) end
local function itemLink(id) return select(2, C_Item.GetItemInfo(id)) or itemLabel(id) end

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
title:SetText(L.listTitle)
local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -2, -2)
local depthButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
depthButton:SetSize(130, 22)
depthButton:SetPoint("TOPRIGHT", -32, -6)
depthButton:SetText(L.readDepth)

-- Top card: what is left to buy.
local prog = CreateFrame("Frame", nil, w)
prog:SetPoint("TOPLEFT", 12, -34)
prog:SetPoint("TOPRIGHT", -12, -34)
prog:SetHeight(46)
fill(prog, "BACKGROUND", 1, 1, 1, 0.06):SetAllPoints()
local progEdge = fill(prog, "ARTWORK", 0.25, 0.88, 0.25)
progEdge:SetPoint("TOPLEFT")
progEdge:SetPoint("BOTTOMLEFT")
progEdge:SetWidth(2)
local progBig = text(prog, "GameFontHighlight")
progBig:SetPoint("TOPLEFT", 10, -6)
progBig:SetPoint("TOPRIGHT", -10, -6)
local barBg = fill(prog, "ARTWORK", 0.16, 0.16, 0.16)
barBg:SetPoint("TOPLEFT", 10, -23)
barBg:SetPoint("TOPRIGHT", -10, -23)
barBg:SetHeight(4)
local bar = fill(prog, "OVERLAY", 0.25, 0.88, 0.25)
bar:SetPoint("TOPLEFT", barBg)
bar:SetHeight(4)
local progNote = text(prog, "GameFontHighlightSmall")
progNote:SetPoint("TOPLEFT", 10, -31)
progNote:SetPoint("TOPRIGHT", -10, -31)

-- Lines: item, bought / quantity to buy (typed), max each; the bought ones under a separator. The columns after the
-- item's sit from the line's right edge: the item name takes the width the window gains.
local BOUGHT_X, QTY_X, MAX_X = 186 - (W - 24), 244 - (W - 24), 276 - (W - 24)
local cols = CreateFrame("Frame", nil, w)
cols:SetPoint("TOPLEFT", 12, -84)
cols:SetPoint("TOPRIGHT", -12, -84)
cols:SetHeight(14)
local colItem = text(cols, "GameFontDisableSmall")
colItem:SetPoint("LEFT", 40, 0)
colItem:SetText(L.colItem:upper())
for _, c in ipairs({ { L.colBought, BOUGHT_X, 90 }, { L.colMax, MAX_X, 80 } }) do
  local h = text(cols, "GameFontDisableSmall", "RIGHT")
  h:SetPoint("LEFT", cols, "RIGHT", c[2], 0)
  h:SetWidth(c[3])
  h:SetText(c[1]:upper())
end

local changed   -- set below: saves nothing (the list is the saved table), re-renders both windows

local function openMenu(row)
  local line = row.line
  MenuUtil.CreateContextMenu(row, function(_, root)
    root:CreateTitle(itemName(line.id))
    root:CreateButton(L.markBought, function() Core.listMarkBought(line); changed() end)
    root:CreateButton(L.removeLine, function() Core.listRemove(db.lines, line.id); changed() end)
  end)
end

-- The quantity to buy typed in a line: a whole number from 1, else the box shows the line's quantity again. The line is
-- the one the box held when it took the focus: a render meanwhile (a purchase, the wheel) may give the row another.
local function applyQty(box)
  local line = box.line
  box.line = nil
  if line and not Core.listSetQty(line, box:GetText()) then box:SetText(format("%d", line.n)) end
  changed()
end

-- rowsShown follows the window's height (OnSizeChanged); the lines are made as they are first needed.
local rows, rowsShown = {}, ROWS
local function newRow(i)
  local row = CreateFrame("Button", nil, w)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 12, -100 - (i - 1) * ROW_H)
  row:SetPoint("TOPRIGHT", -12, -100 - (i - 1) * ROW_H)
  row:RegisterForClicks("RightButtonUp")
  row.hl = fill(row, "HIGHLIGHT", 1, 1, 1, 0.05)
  row.hl:SetAllPoints()
  row.tick = row:CreateTexture(nil, "ARTWORK")
  row.tick:SetSize(14, 14)
  row.tick:SetPoint("LEFT", 1, 0)
  row.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 20, 0)
  row.name = text(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 40, 0)
  row.name:SetPoint("RIGHT", row, "RIGHT", BOUGHT_X, 0)
  row.strike = fill(row, "OVERLAY", 0.5, 0.5, 0.5)
  row.strike:SetHeight(1)
  row.strike:SetPoint("LEFT", row.name, "LEFT", 0, 0)
  row.bought = text(row, "GameFontHighlight", "RIGHT")
  row.bought:SetPoint("LEFT", row, "RIGHT", BOUGHT_X, 0)
  row.bought:SetWidth(QTY_X - BOUGHT_X - 6)
  row.qty = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
  row.qty:SetSize(28, 18)
  row.qty:SetPoint("LEFT", row, "RIGHT", QTY_X + 4, 0)
  row.qty:SetAutoFocus(false)
  row.qty:SetNumeric(true)
  row.qty:SetMaxLetters(5)
  row.qty:SetJustifyH("RIGHT")
  row.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  row.qty:SetScript("OnEscapePressed", function(self)
    if self.line then self:SetText(format("%d", self.line.n)) end
    self:ClearFocus()
  end)
  row.qty:SetScript("OnEditFocusGained", function(self) self.line = row.line end)
  row.qty:SetScript("OnEditFocusLost", applyQty)
  row.max = text(row, "GameFontHighlightSmall", "RIGHT")
  row.max:SetPoint("LEFT", row, "RIGHT", MAX_X, 0)
  row.max:SetWidth(80)
  row.sep = text(row, "GameFontDisableSmall")
  row.sep:SetPoint("BOTTOMLEFT", 0, 3)
  row.sep:SetText(L.listBoughtSep:upper())
  row.sepLine = fill(row, "ARTWORK", 0.16, 0.16, 0.16)
  row.sepLine:SetPoint("TOPLEFT")
  row.sepLine:SetPoint("TOPRIGHT")
  row.sepLine:SetHeight(1)
  row:SetScript("OnClick", function(self) if self.line then openMenu(self) end end)
  row:SetScript("OnEnter", function(self)
    if not self.line then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.line.id)
    GameTooltip:Show()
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
emptyTitle:SetText(L.listEmptyTitle)
local emptyText = text(empty, "GameFontHighlight", "CENTER")
emptyText:SetPoint("TOP", emptyTitle, "BOTTOM", 0, -8)
emptyText:SetWidth(W - 60)
emptyText:SetWordWrap(true)
emptyText:SetText(L.listEmptyText)

local hint = text(w, "GameFontDisableSmall")
hint:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, H - 326)   -- this and the alt's line: from the bottom, under the lines
hint:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, H - 326)
hint:SetWordWrap(true)
hint:SetText(L.listHint)

-- The alt who sells at home, and the mail.
local altLine = fill(w, "ARTWORK", 0.2, 0.2, 0.2)
altLine:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, H - 354)
altLine:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, H - 354)
altLine:SetHeight(1)
local altLabel = text(w, "GameFontDisableSmall")
altLabel:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, H - 368)
altLabel:SetText(L.altLabel)
local altBox = CreateFrame("EditBox", nil, w, "InputBoxTemplate")
altBox:SetSize(110, 20)
altBox:SetPoint("LEFT", altLabel, "RIGHT", 10, 0)
altBox:SetAutoFocus(false)
altBox:SetMaxLetters(48)
altBox:SetScript("OnEnterPressed", altBox.ClearFocus)
altBox:SetScript("OnEscapePressed", altBox.ClearFocus)
local sendButton = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
sendButton:SetSize(180, 22)
sendButton:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, H - 362)
local mailNote = text(w, "GameFontHighlightSmall")
mailNote:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, H - 390)
mailNote:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, H - 390)
mailNote:SetWordWrap(true)

local footLine = fill(w, "ARTWORK", 0.2, 0.2, 0.2)
footLine:SetPoint("BOTTOMLEFT", 12, 40)
footLine:SetPoint("BOTTOMRIGHT", -12, 40)
footLine:SetHeight(1)
local function footButton(label, width)
  local b = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(label)
  return b
end
local copyButton = footButton(L.copyTsm, 110)
copyButton:SetPoint("BOTTOMLEFT", 12, 10)
local clearAllButton = footButton(L.clearAll, 90)
clearAllButton:SetPoint("BOTTOMRIGHT", -18, 10)   -- clear of the resize grip
local clearBoughtButton = footButton(L.clearBought, 104)
clearBoughtButton:SetPoint("RIGHT", clearAllButton, "LEFT", -6, 0)

-- Copy to TSM: the group import string over the list.
local copy = ns.ui.newCopyDialog(w, W - 16, L.copyListTitle, L.copyListHint)
copy:SetPoint("TOP", 0, -34)
copy:SetFrameStrata("DIALOG")   -- over the lines' quantity boxes
copyButton:SetScript("OnClick", function()
  local ids = {}
  for i, line in ipairs(db.lines) do ids[i] = line.id end
  copy.open(Core.tsmImport(ids, GROUP))   -- never nil: the button is disabled on an empty list
end)

-- Read price depth: the Blackwater depth of the lines still to buy, then each takes how many its flip now says to buy.
depthButton:SetScript("OnClick", function()
  local ids = {}
  for _, line in ipairs(db.lines) do
    if not Core.listDone(line) then ids[#ids + 1] = line.id end
  end
  depthButton:Disable()
  ns.depthSearch(ids, function(flipList)
    if flipList then
      local sized, gone = Core.listResize(db.lines, flipList)
      chat(format(L.depthDone, sized) .. (gone > 0 and format(L.depthGone, gone) or ""))
    end
    changed()
  end)
end)

-- Mail -----------------------------------------------------------------------

-- The listed items in the bags that can be mailed: { [id] = { { bag, slot, count }, ... } }.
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
local function stopSending(msg, failed)
  if failed then ClearSendMail() end
  if msg then chat(msg) end
  state.sending = nil
  changed()
end

-- One attachment at a time: the client fills a slot later (MAIL_SEND_INFO_UPDATE), then the next goes; then the mail.
local function step()
  local q = state.sending
  if not q or q.mailing then return end
  if q.pending then
    if not HasSendMailItem(q.pending) then return end
    q.pending = nil
  end
  if q.i > #q.list then
    q.mailing = true
    return SendMail(q.to, L.mailSubject, "")
  end
  local a = q.list[q.i]
  if a.split then C_Container.SplitContainerItem(a.bag, a.slot, a.count) else C_Container.PickupContainerItem(a.bag, a.slot) end
  if GetCursorInfo() ~= "item" then return stopSending(L.mailFailed, true) end
  ClickSendMailItemButton(q.i)
  if GetCursorInfo() then
    ClearCursor()
    return stopSending(L.mailFailed, true)
  end
  q.pending, q.i = q.i, q.i + 1
  return step()
end

local function send()
  if not (state.mailbox and db.alt) or state.sending then return end
  if GetCursorInfo() then return chat(L.mailBusy) end
  local plan = Core.mailPlan(db.lines, bagStacks(), PER_MAIL)
  if #plan.list == 0 then return end
  if SendMailFrame and not SendMailFrame:IsShown() and MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, MailFrameTab2, 2) end
  ClearSendMail()
  local q = { list = plan.list, i = 1, to = db.alt }
  state.sending = q
  changed()
  -- shortcut: a mail whose slot or answer never comes is dropped after SEND_TIMEOUT; a mail that left meanwhile is not
  -- counted (its items would be owed again), check in game whether MAIL_SEND_SUCCESS can come that late.
  C_Timer.After(SEND_TIMEOUT, function()
    if state.sending == q then stopSending(L.mailFailed, true) end
  end)
  step()
end
sendButton:SetScript("OnClick", send)

-- Only once the mail is gone are its items counted as sent, so a failed mail is sent again on the next click.
local function mailSent()
  local q = state.sending
  local counts, order = {}, {}
  for _, a in ipairs(q.list) do
    local line = Core.listFind(db.lines, a.id)
    if line then line.sent = line.sent + a.count end
    if not counts[a.id] then order[#order + 1] = a.id end
    counts[a.id] = (counts[a.id] or 0) + a.count
  end
  local parts = {}
  for i, id in ipairs(order) do parts[i] = format("%d %s", counts[id], itemLink(id)) end
  stopSending(format(L.sentChat, q.to, table.concat(parts, ", ")))
end

-- Render ---------------------------------------------------------------------

local function fillLine(row, line)
  local done = Core.listDone(line)
  row.line = line
  row.tick:SetShown(done)
  row.icon:SetTexture(C_Item.GetItemIconByID(line.id))
  row.name:SetText(done and (GREY .. itemName(line.id) .. "|r") or itemLabel(line.id))
  row.strike:SetShown(done)
  row.strike:SetWidth(min(row.name:GetStringWidth(), w:GetWidth() - 24 + BOUGHT_X - 40))   -- the name's width
  local b = format("%d", line.bought)
  row.bought:SetText((done and GREEN .. b .. "|r" or line.bought > 0 and ORANGE .. b .. "|r" or b) .. " /")
  if not row.qty:HasFocus() then row.qty:SetText(format("%d", line.n)) end
  row.max:SetText(money(line.max))
  row.max:SetAlpha(done and 0.55 or 1)
end

local function showLineParts(row, on)
  for _, part in ipairs({ row.icon, row.name, row.bought, row.qty, row.max, row.hl }) do part:SetShown(on) end
  if not on then row.tick:Hide(); row.strike:Hide() end
  row.sep:SetShown(not on)
  row.sepLine:SetShown(not on)
end

local function fillCard(s, n)
  if s.bought == 0 then
    progBig:SetText(format(L.listToBuy, s.left, n))
    progNote:SetText(DIM .. format(L.listUpTo, money(s.maxLeft)) .. "|r")
  elseif #s.open == 0 then
    progBig:SetText(format(L.listAllBought, s.bought, n))
    progNote:SetText(DIM .. format(L.listSpent, money(s.spent)) .. "|r")
  else
    local parts = {}
    for i, line in ipairs(s.open) do parts[i] = format(L.listLeftItem, line.n - line.bought, itemLabel(line.id)) end
    progBig:SetText(L.listLeft .. table.concat(parts, ", "))
    progNote:SetText(DIM .. format(L.listSpentLeft, money(s.spent), money(s.maxLeft)) .. "|r")
  end
  bar:SetWidth(max(1, (w:GetWidth() - 44) * s.got / s.items))
end

local function fillMail()
  local alt = db.alt
  mailNote:SetText(alt and L.mailNote or L.altNote)
  if not alt then
    sendButton:SetText(L.setAltFirst)
    return sendButton:Disable()
  end
  local plan, anySent = Core.mailPlan(db.lines, bagStacks(), PER_MAIL), false
  for _, line in ipairs(db.lines) do anySent = anySent or line.sent > 0 end
  local label = format(L.sendTo, alt)
  if plan.owed == 0 and anySent then label = L.allSent
  elseif plan.owed > 0 and #plan.list == 0 then label = L.notInBagsYet
  elseif plan.mails > 1 then label = format(L.sendToOf, alt, plan.mails) end
  sendButton:SetText(label)
  sendButton:SetEnabled(state.mailbox and #plan.list > 0 and not state.sending)
end

function shop.render()
  if not db or not w:IsShown() then return end
  local s, n = Core.listSummary(db.lines), #db.lines
  empty:SetShown(n == 0)
  for _, part in ipairs({ prog, cols, hint }) do part:SetShown(n > 0) end
  if n > 0 then fillCard(s, n) end
  local shown = {}
  for _, line in ipairs(s.open) do shown[#shown + 1] = line end
  if #s.open > 0 and #s.done > 0 then shown[#shown + 1] = false end   -- the "Bought" separator
  for _, line in ipairs(s.done) do shown[#shown + 1] = line end
  state.offset = max(0, min(state.offset, #shown - rowsShown))
  for i = #rows + 1, rowsShown do rows[i] = newRow(i) end
  for i, row in ipairs(rows) do
    local e = shown[i + state.offset]
    if i > rowsShown then e = nil end   -- not the and/or form: false is the separator
    row:SetShown(e ~= nil)
    row.line = nil
    if e ~= nil then
      showLineParts(row, e ~= false)
      if e then fillLine(row, e) end
    end
  end
  copyButton:SetEnabled(n > 0)
  depthButton:SetEnabled(#s.open > 0)
  clearBoughtButton:SetEnabled(#s.done > 0)
  clearAllButton:SetEnabled(n > 0)
  if not altBox:HasFocus() then altBox:SetText(db.alt or "") end
  fillMail()
end

changed = function()
  shop.render()
  ns.render()
end

function shop.toggle() w:SetShown(not w:IsShown()) end

-- A Flip line ticked joins the list with the quantity Flip suggests and its dearest listing that pays as the most each;
-- unticked, it leaves the list only while nothing of it is bought.
function shop.tick(r, checked)
  if not (db and r) then return end
  if checked then
    Core.listAdd(db.lines, r.id, r.n, r.top)
    w:Show()
  else
    Core.listUntick(db.lines, r.id)
  end
  changed()
end

altBox:SetScript("OnTextChanged", function(self, userInput)
  if not userInput then return end
  local name = strtrim(self:GetText())
  db.alt = name ~= "" and name or nil
  fillMail()
end)
clearBoughtButton:SetScript("OnClick", function() Core.listClearBought(db.lines); changed() end)
clearAllButton:SetScript("OnClick", function() wipe(db.lines); changed() end)
w:SetScript("OnShow", shop.render)
w:SetScript("OnSizeChanged", function(_, _, h)
  rowsShown = ROWS + floor((h - H) / ROW_H)
  shop.render()
end)
ns.ui.newGrip(w, W, H, function()
  db.size = { w:GetSize() }
  local point, _, rel, x, y = w:GetPoint()
  db.point = { point, rel, x, y }   -- the grip pins the top-left corner
end)
w:SetScript("OnHide", function() copy.onClose() end)
w:SetScript("OnMouseWheel", function(_, delta)
  state.offset = state.offset - delta
  shop.render()
end)

-- Purchases ------------------------------------------------------------------
-- The game's and TradeSkillMaster's auction windows both buy through C_AuctionHouse: what is bought is read from the
-- call, then counted when the game confirms the purchase. Purchases arrive by mail, so the bags cannot tell.

-- commodities: confirmed purchases waiting for their answer, oldest first (the game answers them in order);
-- commodityTotal: the price of the purchase being confirmed; auctions: item buys by auction id.
local commodities, commodityTotal, auctions = {}, nil, {}

local function bought(p)
  local line = p and Core.listBuy(db.lines, p.id, p.n, p.paid)
  if not line then return end
  chat(format(Core.listDone(line) and L.boughtDoneChat or L.boughtChat, p.n, itemLink(p.id), line.bought, line.n))
  changed()
end

hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
  commodities[#commodities + 1] = { id = itemID, n = quantity, paid = commodityTotal }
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
  local info = auctionItem(auctionID)
  if info then auctions[auctionID] = { id = info.itemKey.itemID, n = info.quantity or 1, paid = bid } end
end)

-- Events ---------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "MAIL_SHOW", "MAIL_CLOSED",
  "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED",
  "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_CLOSED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "ADDON_LOADED" then
    if a1 ~= addonName then return end
    StockpileDB = StockpileDB or {}
    StockpileDB.shopping = StockpileDB.shopping or { lines = {} }
    db = StockpileDB.shopping
    if db.size then w:SetSize(ns.ui.fitSize(db.size, W, H)) end
    if db.point then
      w:ClearAllPoints()
      w:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    end
  elseif not db then
    return
  elseif event == "MAIL_SHOW" then
    state.mailbox = true
    shop.render()
  elseif event == "MAIL_CLOSED" then
    state.mailbox, state.sending = false, nil
    shop.render()
  elseif event == "MAIL_SEND_INFO_UPDATE" then
    step()
  elseif event == "MAIL_SEND_SUCCESS" then
    if state.sending and state.sending.mailing then mailSent() end
  elseif event == "MAIL_FAILED" then
    if state.sending then stopSending(L.mailFailed, true) end
  elseif event == "COMMODITY_PRICE_UPDATED" then
    commodityTotal = a2   -- unit price, total price
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
    bought(table.remove(commodities, 1))
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    table.remove(commodities, 1)
  elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    bought(auctions[a1])   -- also fires for a commodity, whose id was never recorded here
    auctions[a1] = nil
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    lastItemKey = a1
  elseif event == "AUCTION_HOUSE_CLOSED" then
    wipe(commodities)
    wipe(auctions)
    commodityTotal, lastItemKey = nil, nil
  else
    shop.render()
  end
end)
