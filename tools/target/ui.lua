-- ui: the window of secure lines, the mob list, the import box.
local addonName, ns = ...
local L, core = ns.L, ns.core

-- W leaves 234 px to a name: the game's longest one (30 letters) fits whole.
local W, PAD, HEAD, ROW_H, LINES, LIST_ROWS = 280, 12, 34, 22, 12, 15
local PLAIN = "Interface\\Buttons\\WHITE8X8"

local db -- TargetDB: mobs ({ name, mark, on }, the list's order) and position, the window's once moved
local open = false -- whether the person wants the window shown; in combat it follows later
local offset, listOffset = 0, 0
local told = false -- the combat message, once per combat

local function chat(text)
  DEFAULT_CHAT_FRAME:AddMessage(L.CHAT:format(text), 1, 1, 0)
end

local function markIcon(mark) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. mark end

local function newText(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetJustifyH("LEFT")
  return fs
end

local function newButton(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 20)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function newFrame(name, title, onClose)
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetWidth(W)
  f:SetBackdrop({ bgFile = PLAIN, edgeFile = PLAIN, edgeSize = 1 })
  f:SetBackdropColor(0.024, 0.024, 0.03, 0.88)
  f:SetBackdropBorderColor(0.235, 0.235, 0.235, 1)
  f:EnableMouse(true)
  f:Hide()
  local head = newText(f, "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", PAD, -10)
  head:SetText(title)
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", onClose)
  return f
end

-- Window ----------------------------------------------------------------------

-- Protected, as it holds secure buttons: out of this main chunk, only redraw and the drag touch it, out of combat.
local setOpen -- defined below, once apply exists
local window = newFrame(nil, L.TITLE, function() setOpen(false) end)
window:SetMovable(true)
window:SetClampedToScreen(true)
window:EnableMouseWheel(true)

local empty = newText(window, "GameFontHighlight")
empty:SetPoint("TOPLEFT", PAD, -HEAD - 4)
empty:SetWidth(W - 2 * PAD)

local lines = {}
for i = 1, LINES do
  local line = CreateFrame("Button", nil, window, "SecureActionButtonTemplate")
  line:SetSize(W - 2 * PAD, ROW_H)
  line:SetPoint("TOPLEFT", PAD, -HEAD - (i - 1) * ROW_H)
  line:RegisterForClicks("LeftButtonUp")
  line:SetAttribute("useOnKeyDown", false) -- one firing, whatever ActionButtonUseKeyDown says
  line:SetAttribute("type1", "macro")
  local hover = line:CreateTexture(nil, "HIGHLIGHT")
  hover:SetColorTexture(1, 1, 1, 0.1)
  hover:SetAllPoints()
  line.icon = line:CreateTexture(nil, "ARTWORK")
  line.icon:SetSize(16, 16)
  line.icon:SetPoint("LEFT")
  line.name = newText(line, "GameFontHighlight")
  line.name:SetPoint("LEFT", 22, 0)
  lines[i] = line
end

local dragging = false

local function stopDrag()
  if not dragging then return end
  dragging = false
  window:StopMovingOrSizing()
  db.position = { x = window:GetLeft(), y = window:GetTop() }
end

-- The only place the window changes; in combat it does nothing, PLAYER_REGEN_ENABLED calls it again.
local function redraw()
  if InCombatLockdown() then return end
  stopDrag()
  local p = db.position
  window:ClearAllPoints()
  window:SetPoint("TOPLEFT", UIParent, p and "BOTTOMLEFT" or "CENTER", p and p.x or 320, p and p.y or 150)
  local mobs = core.ticked(db.mobs)
  offset = core.clampOffset(offset, #mobs, LINES)
  for i, line in ipairs(lines) do
    local mob = mobs[offset + i]
    if mob then
      line.icon:SetTexture(markIcon(mob.mark))
      line.name:SetText(mob.name)
      line:SetAttribute("macrotext1", core.macro(mob.name, mob.mark))
    end
    line:SetShown(mob ~= nil)
  end
  empty:SetText(#db.mobs == 0 and L.NO_MOB or L.NONE_TICKED)
  empty:SetShown(#mobs == 0)
  window:SetHeight(HEAD + math.max(2, math.min(#mobs, LINES)) * ROW_H + PAD)
  window:SetShown(open)
end

-- After something the person asked: shown now, or announced when combat holds it back.
local function apply()
  if InCombatLockdown() and not told then
    told = true
    chat(L.COMBAT)
  end
  redraw()
end

function setOpen(shown)
  open = shown
  apply()
end

window:SetScript("OnMouseWheel", function(_, delta)
  if InCombatLockdown() then return end
  offset = offset - delta
  redraw()
end)

-- Mob list ---------------------------------------------------------------------

-- This frame and the import box are not protected: neither parent of nor anchored to the window, they work in combat.
local list = newFrame("SeloTargetListFrame", L.LIST_TITLE, function(self) self:GetParent():Hide() end)
list:SetHeight(HEAD + LIST_ROWS * ROW_H + PAD)
list:SetPoint("CENTER", -160, 0)
list:SetFrameStrata("DIALOG")
list:EnableMouseWheel(true)
tinsert(UISpecialFrames, "SeloTargetListFrame") -- Escape closes it

local listEmpty = newText(list, "GameFontHighlight")
listEmpty:SetPoint("TOPLEFT", PAD, -HEAD - 4)
listEmpty:SetWidth(W - 2 * PAD)
listEmpty:SetText(L.NO_MOB)

local rows = {}

local function drawList()
  listOffset = core.clampOffset(listOffset, #db.mobs, LIST_ROWS)
  for i, row in ipairs(rows) do
    local mob = db.mobs[listOffset + i]
    row.mob = mob
    if mob then
      row.check:SetChecked(mob.on)
      row.mark:SetNormalTexture(markIcon(mob.mark))
      row.name:SetText(mob.name)
    end
    row:SetShown(mob ~= nil)
  end
  listEmpty:SetShown(#db.mobs == 0)
end

local function openMarks(row)
  local mob = row.mob
  MenuUtil.CreateContextMenu(row.mark, function(_, root)
    for mark, name in ipairs(L.MARKS) do
      root:CreateRadio(("|T%s:0|t %s"):format(markIcon(mark), name), function() return mob.mark == mark end, function()
        mob.mark = mark
        drawList()
        apply()
        return MenuResponse.Close
      end)
    end
  end)
end

for i = 1, LIST_ROWS do
  local row = CreateFrame("Frame", nil, list)
  row:SetSize(W - 2 * PAD, ROW_H)
  row:SetPoint("TOPLEFT", PAD, -HEAD - (i - 1) * ROW_H)
  row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  row.check:SetSize(22, 22)
  row.check:SetPoint("LEFT", -4, 0)
  row.check:SetScript("OnClick", function(self)
    row.mob.on = self:GetChecked()
    apply()
  end)
  row.mark = CreateFrame("Button", nil, row)
  row.mark:SetSize(16, 16)
  row.mark:SetPoint("LEFT", 22, 0)
  row.mark:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  row.mark:SetScript("OnClick", function() openMarks(row) end)
  row.name = newText(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 44, 0)
  rows[i] = row
end

list:SetScript("OnShow", drawList)
list:SetScript("OnMouseWheel", function(_, delta)
  listOffset = listOffset - delta
  drawList()
end)

-- Import box ------------------------------------------------------------------

local import = newFrame("SeloTargetImportFrame", L.IMPORT_TITLE, function(self) self:GetParent():Hide() end)
import:SetHeight(300)
import:SetPoint("CENTER", 160, 0)
import:SetFrameStrata("DIALOG")
tinsert(UISpecialFrames, "SeloTargetImportFrame")

local hint = newText(import, "GameFontHighlightSmall")
hint:SetPoint("TOPLEFT", PAD, -HEAD)
hint:SetWidth(W - 2 * PAD)
hint:SetText(L.IMPORT_HINT)

local scroll = CreateFrame("ScrollFrame", "SeloTargetImportScroll", import, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", PAD + 4, -HEAD - 34)
scroll:SetPoint("BOTTOMRIGHT", -PAD - 22, 84)
local paper = import:CreateTexture(nil, "BORDER")
paper:SetColorTexture(1, 1, 1, 0.06)
paper:SetPoint("TOPLEFT", scroll, -4, 4)
paper:SetPoint("BOTTOMRIGHT", scroll, 4, -4)

local box = CreateFrame("EditBox", nil, scroll)
box:SetMultiLine(true)
box:SetMaxLetters(0)
box:SetAutoFocus(false)
box:SetFontObject("ChatFontNormal")
box:SetWidth(W - 2 * PAD - 26)
box:SetScript("OnEscapePressed", function() import:Hide() end)
scroll:SetScrollChild(box)
scroll:EnableMouse(true) -- the box is only as high as its text
scroll:SetScript("OnMouseDown", function() box:SetFocus() end)

local problem = newText(import, "GameFontHighlightSmall")
problem:SetPoint("TOPLEFT", import, "BOTTOMLEFT", PAD, 74)
problem:SetWidth(W - 2 * PAD)
problem:SetTextColor(1, 0.29, 0.29)

newButton(import, L.IMPORT, 80, function()
  local count, why = core.import(db, box:GetText())
  if not count then
    problem:SetText(why)
    return
  end
  import:Hide()
  offset, listOffset = 0, 0
  chat(L.IMPORTED:format(count))
  drawList()
  apply()
end):SetPoint("BOTTOMRIGHT", -PAD, PAD)

import:SetScript("OnShow", function()
  box:SetText("")
  problem:SetText("")
  box:SetFocus()
end)

-- The window's title bar: the drag, List and Import ---------------------------

local grip = CreateFrame("Frame", nil, window)
grip:SetPoint("TOPLEFT")
grip:SetPoint("BOTTOMRIGHT", window, "TOPRIGHT", -30, -HEAD)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
grip:SetScript("OnDragStart", function()
  if InCombatLockdown() then return end
  dragging = true
  window:StartMoving()
end)
grip:SetScript("OnDragStop", stopDrag)

newButton(grip, L.IMPORT, 64, function() import:SetShown(not import:IsShown()) end):SetPoint("RIGHT", -2, 2)
newButton(grip, L.LIST, 50, function() list:SetShown(not list:IsShown()) end):SetPoint("RIGHT", -70, 2)

-- Events and slash command ----------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name ~= addonName then return end
    TargetDB = TargetDB or {}
    TargetDB.mobs = TargetDB.mobs or {}
    db = TargetDB
    redraw()
  elseif event == "PLAYER_REGEN_DISABLED" then -- the last moment the window may still be touched
    stopDrag()
  else
    told = false
    redraw()
  end
end)

SLASH_SELOTARGET1 = "/selotarget"
SlashCmdList.SELOTARGET = function() setOpen(not open) end
