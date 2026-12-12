-- ui: the row and its three buttons, the sound CVars and devices, RestedXP, Stockpile and Ellesmere UI.
local addonName, ns = ...
local L, core = ns.L, ns.core
local GetCVar, SetCVar = C_CVar.GetCVar, C_CVar.SetCVar

-- The person's Ellesmere micro menu, measured on its profile.
-- shortcut: constants, not read from that profile; edit them if its scale changes.
local HEIGHT, SLOT, ICON, GAP, PAD, COUNT = 36, 30, 23, 7.2, 7, 13
local ACCENT, GOLD, RED, GREY = { 0, 0.81, 1 }, { 1, 0.82, 0 }, { 1, 0.23, 0.19 }, { 0.56, 0.56, 0.56 }
local WHITE, OFF = { 1, 1, 1 }, { 1, 1, 1, 0.35 }
local TIP = { title = WHITE, hint = { 0, 1, 0 }, muted = { 0.65, 0.65, 0.65 }, new = ACCENT, warn = { 1, 0.5, 0.25 } }
local PLAIN = "Interface\\Buttons\\WHITE8X8"
local VOLUME, SOUND, DEVICE = "Sound_MasterVolume", "Sound_EnableAllSound", "Sound_OutputDriverIndex"

local function chat(text)
  DEFAULT_CHAT_FRAME:AddMessage(L.CHAT:format(text), 1, 1, 0)
end

local function setIcon(texture, name)
  texture:SetTexture("Interface\\AddOns\\" .. addonName .. "\\media\\" .. name .. ".png", nil, nil, "TRILINEAR")
end

-- Row -------------------------------------------------------------------------

local row = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
row:SetSize(2 * PAD + 3 * SLOT + 2 * GAP, HEIGHT)
row:SetPoint("BOTTOM")
row:SetMovable(true)
row:SetClampedToScreen(true)
row:SetBackdrop({ bgFile = PLAIN, edgeFile = PLAIN, edgeSize = 1 })
row:SetBackdropColor(0, 0, 0, 0.7)
row:SetBackdropBorderColor(0, 0, 0, 0.8)

local moveFrame = CreateFrame("Frame", nil, row, "BackdropTemplate")
moveFrame:SetPoint("TOPLEFT", -3, 3)
moveFrame:SetPoint("BOTTOMRIGHT", 3, -3)
moveFrame:SetBackdrop({ edgeFile = PLAIN, edgeSize = 1 })
moveFrame:SetBackdropBorderColor(unpack(GOLD))
moveFrame:Hide()

-- Puts the row at its saved position, else against Ellesmere UI's bar when its micro menu is built. Our frame is not
-- protected, so anchoring it to that protected bar is allowed in combat.
local function place()
  local p = BarDB.position
  if p then
    row:ClearAllPoints()
    row:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    return
  end
  if not C_AddOns.IsAddOnLoaded("EllesmereUIDataBars") then return end
  local names = {}
  for name in pairs(_G) do
    if type(name) == "string" and name:find("^EWB_MM_") then names[#names + 1] = name end
  end
  local bar = _G[core.microBar(names) or ""]
  if not bar then return end
  row:ClearAllPoints()
  row:SetPoint("LEFT", bar, "RIGHT")
end

-- Buttons ---------------------------------------------------------------------

local hovered -- the button under the mouse
local buttons = {}

-- The buttons take a drag only while Shift is held: otherwise a click whose mouse moved a little would be a drag, with
-- no OnClick. Left alone during the move, so that its end is always told.
local function armDrag()
  if moveFrame:IsShown() then return end
  for _, b in ipairs(buttons) do
    if IsShiftKeyDown() then b:RegisterForDrag("LeftButton") else b:RegisterForDrag() end
  end
end

-- A button of the row; its owner sets paint() (icon, line, dot), tip() (tooltip lines) and click(right, shift).
local function newButton(index, icon)
  local b = CreateFrame("Button", nil, row)
  buttons[index] = b
  b:SetSize(SLOT, SLOT)
  b:SetPoint("LEFT", PAD + (index - 1) * (SLOT + GAP), 0)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(ICON, ICON)
  b.icon:SetPoint("CENTER")
  setIcon(b.icon, icon)

  b.line = b:CreateTexture(nil, "OVERLAY")
  b.line:SetColorTexture(unpack(ACCENT))
  b.line:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 5, 0)
  b.line:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", -5, 0)
  b.line:SetHeight(2)
  b.line:Hide()

  local function showTip()
    if b.menuOpen then return end -- it would cover the menu
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    for i, l in ipairs(b.tip()) do
      local c = TIP[l.kind]
      if i == 1 then GameTooltip:SetText(l.text, c[1], c[2], c[3]) else GameTooltip:AddLine(l.text, c[1], c[2], c[3]) end
    end
    GameTooltip:Show()
  end

  -- Shows the state again, in the tooltip too while it is open.
  function b.refresh()
    b.paint()
    if GameTooltip:IsShown() and GameTooltip:IsOwned(b) then showTip() end
  end

  b:SetScript("OnEnter", function()
    hovered = b
    b.paint()
    showTip()
  end)
  b:SetScript("OnLeave", function()
    hovered = nil
    b.changed = nil
    b.paint()
    GameTooltip:Hide()
  end)

  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, mouse)
    local right, shift = mouse == "RightButton", IsShiftKeyDown()
    if shift and not right then return end -- the move's gesture
    b.click(right, shift)
    b.refresh()
  end)

  b:SetScript("OnDragStart", function()
    if not IsShiftKeyDown() then return end
    GameTooltip:Hide()
    moveFrame:Show()
    row:StartMoving()
  end)
  b:SetScript("OnDragStop", function()
    if not moveFrame:IsShown() then return end
    moveFrame:Hide()
    row:StopMovingOrSizing()
    BarDB.position = { x = row:GetLeft(), y = row:GetBottom() }
    place()
    armDrag()
  end)
  return b
end

local function iconColor(b, loaded)
  return not loaded and OFF or hovered == b and ACCENT or WHITE
end

-- RestedXP --------------------------------------------------------------------

local rxpButton = newButton(1, "restedxp")

-- RestedXP's own table, nil when it is not loaded.
local function restedXP()
  local ace = LibStub and LibStub("AceAddon-3.0", true)
  local rxp = ace and ace:GetAddon("RXPGuides", true)
  return rxp and rxp.settings and rxp.settings.profile and rxp.settings.ToggleActive and rxp
end

function rxpButton.paint()
  local rxp = restedXP()
  rxpButton.icon:SetVertexColor(unpack(iconColor(rxpButton, rxp)))
  rxpButton.line:SetShown(rxp and rxp.settings.profile.showEnabled or false)
end

function rxpButton.tip()
  local rxp = restedXP()
  return core.rxpTip(rxp, rxp and rxp.settings.profile.showEnabled)
end

function rxpButton.click(right)
  if right then return end
  local rxp = restedXP()
  if rxp then rxp.settings.ToggleActive() else chat(L.RXP_MISSING) end
end

-- Stockpile -------------------------------------------------------------------

local stockpile = newButton(2, "gavel")

local dotEdge = stockpile:CreateTexture(nil, "OVERLAY", nil, 1)
dotEdge:SetSize(8, 8)
dotEdge:SetPoint("TOPRIGHT")
setIcon(dotEdge, "dot")
dotEdge:SetVertexColor(0, 0, 0)
local dot = stockpile:CreateTexture(nil, "OVERLAY", nil, 2)
dot:SetSize(6, 6)
dot:SetPoint("CENTER", dotEdge)
setIcon(dot, "dot")
dot:SetVertexColor(unpack(GOLD))

-- Its main window and its flip's, the two its slash command toggles; nil when it is not loaded.
local function windows()
  return SeloStockpileFrame, SeloStockpileListFrame
end

function stockpile.paint()
  local main = windows()
  stockpile.icon:SetVertexColor(unpack(iconColor(stockpile, main)))
  stockpile.line:SetShown(main and main:IsShown() or false)
  -- shortcut: a flip started or ended with the windows already open shows at the next open, close or hover.
  local going = main ~= nil and core.flipGoing(core.flipStep(StockpileDB))
  dotEdge:SetShown(going)
  dot:SetShown(going)
end

function stockpile.tip()
  local main, flip = windows()
  if not main then return core.stockpileTip(false) end
  return core.stockpileTip(true, main:IsShown(), core.flipStep(StockpileDB), flip:IsShown())
end

function stockpile.click(right)
  local main, flip = windows()
  if not main then
    chat(L.STOCKPILE_MISSING)
  elseif not right then
    main:SetShown(not main:IsShown())
  elseif flip:IsShown() or core.flipStep(StockpileDB) then
    flip:SetShown(not flip:IsShown())
  else
    chat(L.FLIP_NONE_CHAT)
  end
end

-- Volume ----------------------------------------------------------------------

local volume = newButton(3, "speaker")
volume.text = volume:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
volume.text:SetPoint("TOP", 0, 2)

local function isMuted() return GetCVar(SOUND) == "0" end
local function device() return tonumber(GetCVar(DEVICE)) or 0 end
local function nextDevice() return core.nextDevice(Sound_GameSystem_GetNumOutputDrivers(), device()) end

-- The name of a real device, nil for the system default or a device that is gone.
local function source(index)
  return core.isRealDevice(Sound_GameSystem_GetNumOutputDrivers(), index)
    and Sound_GameSystem_GetOutputDriverNameByIndex(index) or nil
end

local function setVolume(percent) SetCVar(VOLUME, tostring(percent / 100)) end

local function useDevice(index)
  local old = device()
  if index == old then return end -- no needless cut
  local percent = core.switchVolume(BarDB.volumes, source(old) or 0, source(index) or 0, core.percent(GetCVar(VOLUME)))
  SetCVar(DEVICE, tostring(index))
  setVolume(percent) -- before the restart: the new device never plays at the old one's volume
  volume.changed = hovered == volume
  Sound_GameSystem_RestartSoundSystem()
end

function volume.paint()
  local muted = isMuted()
  local color = muted and RED or iconColor(volume, true)
  setIcon(volume.icon, muted and "speaker-muted" or "speaker")
  volume.icon:SetVertexColor(unpack(color))
  volume.text:SetText(L.PERCENT:format(core.percent(GetCVar(VOLUME))))
  volume.text:SetTextColor(unpack(muted and GREY or color))
end

function volume.tip()
  return core.volumeTip(core.percent(GetCVar(VOLUME)), isMuted(), source(device()), volume.changed, nextDevice() ~= nil)
end

-- The real devices, above the button.
local function openSources()
  local last = Sound_GameSystem_GetNumOutputDrivers() - 1
  if last < 1 then return end
  GameTooltip:Hide()
  local menu = MenuUtil.CreateContextMenu(volume, function(_, root)
    root:AddMenuReleasedCallback(function() volume.menuOpen = false end)
    for i = 1, last do
      root:CreateRadio(Sound_GameSystem_GetOutputDriverNameByIndex(i), function() return device() == i end, function()
        useDevice(i)
        return MenuResponse.Close
      end)
    end
  end)
  if menu then
    volume.menuOpen = true
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOM", volume, "TOP", 0, 4)
  end
end

function volume.click(right, shift)
  if not right then
    SetCVar(SOUND, isMuted() and "1" or "0")
  elseif shift then
    openSources()
  else
    local index = nextDevice()
    if index then useDevice(index) end
  end
end

volume:EnableMouseWheel(true)
volume:SetScript("OnMouseWheel", function(_, delta)
  local percent = core.percent(GetCVar(VOLUME))
  local new = core.stepVolume(percent, delta, IsShiftKeyDown())
  if new == percent then return end
  BarDB.volumes[source(device()) or 0] = new
  setVolume(new)
end)

-- Events ----------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
  if event == "CVAR_UPDATE" then
    if name == DEVICE and hovered == volume then volume.changed = true end
    if name == VOLUME or name == SOUND or name == DEVICE then volume.refresh() end
  elseif event == "MODIFIER_STATE_CHANGED" then
    armDrag()
  elseif event == "PLAYER_REGEN_ENABLED" then
    events:UnregisterEvent(event)
    C_Timer.After(0, place) -- after Ellesmere UI's own handler, which builds the missing buttons
  elseif event == "PLAYER_LOGIN" then -- every addon is loaded, saved variables included, Ellesmere UI's bars built
    BarDB = BarDB or {}
    BarDB.volumes = BarDB.volumes or {}
    if EllesmereUI and EllesmereUI.GetFontPath then -- as its own counters (the shadow is carried by the font object)
      local flags = EllesmereUI.GetFontOutlineFlag()
      EllesmereUI.PrimeFontShadow(volume.text, flags == "" and EllesmereUI.GetFontUseShadow())
      volume.text:SetFont(EllesmereUI.GetFontPath("dataBars"), COUNT, flags)
    end
    local rxp = restedXP()
    -- Not on ToggleActive: RestedXP's close button captured the function itself.
    if rxp and rxp.v2 and rxp.v2.events then hooksecurefunc(rxp.v2.events, "Trigger", rxpButton.refresh) end
    local main, flip = windows()
    for _, window in pairs({ main, flip }) do
      window:HookScript("OnShow", stockpile.refresh)
      window:HookScript("OnHide", stockpile.refresh)
    end
    rxpButton.paint()
    stockpile.paint()
    volume.paint()
    events:RegisterEvent("CVAR_UPDATE")
    events:RegisterEvent("MODIFIER_STATE_CHANGED")
    place()
    if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED") end -- the micro menu is not built in combat
  end
end)
