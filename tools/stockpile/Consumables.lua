local _, ns = ...
local L, Core = ns.L, ns.Core
local ui, vendor = ns.ui, ns.vendor
local format, money = string.format, Core.money

-- My consumables, Deals' last sub-tab: a stock kept for one's own use, bought at or under a limit. The lines, their state
-- and their purchases are Core.lua's (Core.consumable) and Vendor.lua's (vendor.consumables, vendor.buy).
local consumables = { buys = {} }   -- buys: the lines to buy, as the last fill found them
ns.consumables = consumables

local ROW_H = 24
local DIM, ORANGE, DASH = "|cffa8a8a8", "|cffffb400", "|cff808080—|r"

local COLS = { { "item", 190, "LEFT" }, { "stock", 140 }, { "price", 96 }, { "avg", 96 }, { "limit", 96 }, { "max", 110 },
  { "n", 60 }, { "cost", 106 }, { "act", 236, "CENTER" } }
local HEAD = { item = L.colItem, stock = L.colStock, price = L.colPrice, avg = L.colAvgMarket, limit = L.colLimit,
  max = L.colMaxPrice, n = L.colN, cost = L.colCost, act = "" }

local lines = ui.newTableFrame()
lines:SetPoint("TOPLEFT", ns.subs, "BOTTOMLEFT", 0, -22)   -- under the sub-tabs and the notes
lines:SetPoint("TOPRIGHT", ns.subs, "BOTTOMRIGHT", 0, -22)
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
local notes = ui.text(lines, "GameFontHighlightSmall")
notes:SetPoint("TOPLEFT", ns.subs, "BOTTOMLEFT", 0, -5)
notes:SetPoint("RIGHT")

-- A box saved as soon as what is typed reads (save(text), true when it does), showing what is saved once left. The lines keep
-- their order while one is typed in.
local boxes = {}
local function newBox(parent, width, save)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(width, 18)
  box:SetAutoFocus(false)
  box:SetJustifyH("RIGHT")
  box:SetFontObject(GameFontHighlightSmall)
  box:SetScript("OnTextChanged", function(self, typed)
    if typed and save(self:GetText()) then ns.render() end
  end)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:SetScript("OnEditFocusLost", function() C_Timer.After(0, ns.render) end)   -- later: a render may take the focus away
  boxes[#boxes + 1] = box
  return box
end
local function show(box, text) if not box:HasFocus() then box:SetText(text) end end

function consumables.blur()
  for _, box in ipairs(boxes) do
    if box:HasFocus() then box:ClearFocus() end   -- losing it draws the window again
  end
end

local pctLabel = ui.text(lines, "GameFontHighlightSmall")
pctLabel:SetPoint("LEFT", ns.subs, "LEFT", 566, 0)
pctLabel:SetText(L.consPct)
local pctBox = newBox(lines, 30, function(text)
  local pct = Core.limitPct(text)
  StockpileDB.consumables.pct = pct or StockpileDB.consumables.pct
  return pct
end)
pctBox:SetPoint("LEFT", pctLabel, "RIGHT", 12, 0)
local pctOff = ui.text(lines, "GameFontHighlightSmall")
pctOff:SetPoint("LEFT", pctBox, "RIGHT", 4, 0)
pctOff:SetText(L.consPctOff)

-- The list -----------------------------------------------------------------------------------------------------

local function nameOf(id) return C_Item.GetItemInfo(id) or format("%d", id) end

function consumables.track(id)
  local items = StockpileDB.consumables.items
  if Core.listFind(items, id) then return end
  consumables.blur()   -- the lines change places
  items[#items + 1] = { id = id }
  ui.chat(format(L.consAdded, nameOf(id)))
  ns.refresh()
end

local function untrack(id)
  local items = StockpileDB.consumables.items
  local _, i = Core.listFind(items, id)
  if not i then return end
  consumables.blur()
  table.remove(items, i)
  vendor.forget(id)
  ui.chat(format(L.consRemoved, nameOf(id)))
  ns.refresh()
end

-- Right-click: a menu with Stop tracking; without the client's context menu, stops tracking at once (as ns.clickRow).
local function menu(owner, id)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then return untrack(id) end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(C_Item.GetItemInfo(id) or "")
    root:CreateButton(L.untrack, function() untrack(id) end)
  end)
end

-- Lines --------------------------------------------------------------------------------------------------------

local function newRow(i)
  local row = CreateFrame("Button", nil, lines)
  ui.spanBelow(row, header, -(i - 1) * ROW_H, ROW_H)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  ui.fill(row, "HIGHLIGHT", 1, 1, 1, 0.05):SetAllPoints()
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(18, 18)
  row.icon:SetPoint("LEFT", 8, 0)
  row.cells = {}
  for key in pairs(HEAD) do row.cells[key] = ui.text(row, "GameFontHighlight") end
  ui.layout(row, row.cells, COLS)
  -- Stock: what is held, the target's box, then the meter.
  row.cells.stock:SetFontObject(GameFontHighlightSmall)
  row.cells.stock:SetWidth(48)
  row.target = newBox(row, 40, function(text)
    local n = Core.batchQty(text)
    if not n and text ~= "" then return false end
    row.r.entry.target = n
    return true
  end)
  row.target:SetNumeric(true)
  row.target:SetMaxLetters(5)
  row.target:SetPoint("LEFT", row.cells.stock, "RIGHT", 10, 0)
  row.meter = ui.newMeter(row, 24)
  row.meter:SetPoint("LEFT", row.target, "RIGHT", 6, 0)
  row.max = newBox(row, 88, function(text)
    local v = Core.maxPrice(text)
    if not v and text ~= "" then return false end
    row.r.entry.max = v
    return true
  end)
  row.max:SetPoint("RIGHT", row.cells.max)
  row.buy = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  row.buy:SetSize(224, 20)
  row.buy:SetPoint("CENTER", row.cells.act)
  row.buy:SetScript("OnClick", function() vendor.buy(row.r.next, GetTime() - row.since) end)
  row:SetScript("OnReceiveDrag", ui.onDrop)
  row:SetScript("OnClick", function(self, button)
    if GetCursorInfo() then return ui.onDrop() end
    if button == "RightButton" then return menu(self, self.r.id) end
    vendor.search(self.r)
  end)
  row:SetScript("OnEnter", function(self) ns.showTip(self, ns.itemRow({ id = self.r.id })) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function fillRow(row, r)
  local c, src = row.cells, r.next and r.next.src
  if row.r and row.r.id ~= r.id then   -- what is typed never lands on another item
    row.target:ClearFocus()
    row.max:ClearFocus()
  end
  -- when this purchase took the row (Core.vendorReady)
  if not row.r or row.r.id ~= r.id or row.src ~= src then row.since = GetTime() end
  row.r, row.src = r, src
  row.icon:SetTexture(C_Item.GetItemIconByID(r.id))
  c.item:SetText(ui.itemLabel(r.id))
  c.stock:SetText((r.held and format("%d", r.held) or DASH) .. " /")
  show(row.target, r.target and format("%d", r.target) or "")
  local metered = r.held ~= nil and r.target ~= nil
  row.meter:SetShown(metered)
  if metered then row.meter.place(r.held / r.target) end
  for _, key in ipairs({ "price", "avg", "limit", "cost" }) do c[key]:SetText(r[key] and money(r[key]) or DASH) end
  show(row.max, r.max and Core.moneyText(r.max) or "")
  c.n:SetText(r.n and format("%d", r.n) or DASH)
  row.buy:SetShown(r.next ~= nil)
  if r.next then
    local text, enabled = vendor.buyText(r.next)
    row.buy:SetText(text)
    row.buy:SetEnabled(enabled)
  end
  local word = L["consSet_" .. r.state]
  c.act:SetText(word and ((r.state == "target" or r.state == "max") and ORANGE or DIM) .. word .. "|r"
    or r.state == "none" and DASH or "")
end

-- Render (from UI.lua's ns.render) -------------------------------------------------------------------------------

local place = {}   -- each item's place in the list, as last shown

-- on: the sub-tab shows, shown lines at most; counted: Deals shows, whose row of sub-tabs counts the lines to buy.
function consumables.fill(on, counted, shown)
  if not on then consumables.blur() end
  local list = counted and vendor.consumables() or {}
  consumables.buys = {}
  for _, r in ipairs(list) do
    if r.state == "buy" then table.insert(consumables.buys, r) end
  end
  lines:SetShown(on and #list > 0)
  if not on then return end
  local typing = false
  for _, box in ipairs(boxes) do typing = typing or box:HasFocus() end
  if typing then
    table.sort(list, function(a, b) return place[a.id] < place[b.id] end)
  else
    for i, r in ipairs(list) do place[r.id] = i end
  end
  show(pctBox, format("%d", StockpileDB.consumables.pct))
  notes:SetText(vendor.consumableNotes())
  ui.fillTable(list, consumables.rows, newRow, fillRow, shown)
end
consumables.rows = {}
