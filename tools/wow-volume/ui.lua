-- ui: the full window, the mini bar, the addon-compartment entry and /volume; calls core only.
local addonName, ns = ...
local core = ns.core

ns.L = {
  TITLE = "Volume",
  MASTER = "Volume principal",
  MUTE = "Couper le son",
  DEVICE = "Périphérique de sortie",
  MUTED = "son coupé",
  TIP_VOLUME = "Volume principal : %d %%",
  TIP_CLICK = "Clic : ouvrir / fermer la fenêtre",
}
local L = ns.L

local SPEAKER_ON, SPEAKER_OFF = "chatframe-button-icon-speaker-on", "chatframe-button-icon-speaker-off"
local SPEAKER_ON_FILE, SPEAKER_OFF_FILE = "Interface\\Common\\VoiceChat-Speaker", "Interface\\Common\\VoiceChat-Muted"
local COMPARTMENT_ICON = SPEAKER_ON_FILE

local db -- WowVolumeDB: mode ("mini" | "full"), window and mini positions
local refreshing -- true while refresh() moves the sliders, so their callbacks do not write the CVar back

local function percentText(value)
  return value .. " %"
end

local function savePosition(frame, key)
  local point, _, relPoint, x, y = frame:GetPoint()
  db[key] = { point, relPoint, x, y }
end

local function restorePosition(frame, key, point, x, y)
  local p = db[key] or { point, point, x, y }
  frame:ClearAllPoints()
  frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

-- Dragging `handle` moves `frame`; its position is saved under `key`.
local function makeMovable(frame, handle, key)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  handle:EnableMouse(true)
  handle:RegisterForDrag("LeftButton")
  handle:SetScript("OnDragStart", function() frame:StartMoving() end)
  handle:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    savePosition(frame, key)
  end)
end

local function smallButton(parent, text)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(20, 18)
  button:SetText(text)
  return button
end

-- Full window ---------------------------------------------------------------

-- Named: UISpecialFrames (Escape closes) takes frame names.
local window = CreateFrame("Frame", "SeloVolumeFrame", UIParent, "BasicFrameTemplateWithInset")
window:SetSize(280, 190)
window:SetFrameStrata("DIALOG")
window:Hide()
tinsert(UISpecialFrames, window:GetName())

local titleBar = CreateFrame("Frame", nil, window)
titleBar:SetPoint("TOPLEFT")
titleBar:SetPoint("TOPRIGHT", -48, 0)
titleBar:SetHeight(24)
makeMovable(window, titleBar, "window")

local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOP", 0, -5)
title:SetText(L.TITLE)

local miniButton = smallButton(window, "-")
miniButton:SetPoint("TOPRIGHT", -26, -2)

local masterLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
masterLabel:SetPoint("TOPLEFT", 20, -40)
masterLabel:SetText(L.MASTER)

local masterValue = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
masterValue:SetPoint("TOPRIGHT", -20, -40)

local slider = CreateFrame("Frame", nil, window, "MinimalSliderWithSteppersTemplate")
slider:SetPoint("TOPLEFT", 16, -58)
slider:SetPoint("TOPRIGHT", -16, -58)
slider:SetHeight(20)
slider:Init(core.GetVolume(), 0, 100, 20, {})
slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
  if not refreshing then core.SetVolume(value) end
end, window)

local mute = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
mute:SetPoint("TOPLEFT", 16, -86)
mute:SetScript("OnClick", function() core.ToggleMute() end)

local muteLabel = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
muteLabel:SetPoint("LEFT", mute, "RIGHT", 2, 0)
muteLabel:SetText(L.MUTE)

local deviceLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
deviceLabel:SetPoint("TOPLEFT", 20, -126)
deviceLabel:SetText(L.DEVICE)

local device = CreateFrame("DropdownButton", nil, window, "WowStyle1DropdownTemplate")
device:SetPoint("TOPLEFT", 16, -144)
device:SetPoint("TOPRIGHT", -16, -144)
-- The generator runs on each open, so the device list is read again every time.
device:SetupMenu(function(_, root)
  for _, d in ipairs(core.GetDevices()) do
    root:CreateRadio(d.name, function() return d.index == core.GetDevice() end, function() core.SetDevice(d.index) end)
  end
end)

-- Mini bar -----------------------------------------------------------------

local bar = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
bar:SetSize(180, 26)
bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
bar:SetBackdropColor(0.04, 0.04, 0.05, 0.5)
bar:SetBackdropBorderColor(0.33, 0.33, 0.33, 0.6)
bar:Hide()
makeMovable(bar, bar, "mini")

local speaker = CreateFrame("Button", nil, bar)
speaker:SetSize(18, 18)
speaker:SetPoint("LEFT", 5, 0)
local speakerIcon = speaker:CreateTexture(nil, "ARTWORK")
local useAtlas = C_Texture.GetAtlasInfo(SPEAKER_ON) ~= nil -- else the file textures
speakerIcon:SetAllPoints()
speaker:SetScript("OnClick", function() core.ToggleMute() end)

local growButton = smallButton(bar, "+")
growButton:SetPoint("RIGHT", -3, 0)

local miniValue = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
miniValue:SetPoint("RIGHT", growButton, "LEFT", -4, 0)
miniValue:SetWidth(34)
miniValue:SetJustifyH("RIGHT")

local miniSlider = CreateFrame("Slider", nil, bar, "MinimalSliderTemplate")
miniSlider:SetPoint("LEFT", speaker, "RIGHT", 6, 0)
miniSlider:SetPoint("RIGHT", miniValue, "LEFT", -4, 0)
miniSlider:SetHeight(16)
miniSlider:SetMinMaxValues(0, 100)
miniSlider:SetValueStep(5)
miniSlider:SetObeyStepOnDrag(true)
miniSlider:SetScript("OnValueChanged", function(_, value)
  if not refreshing then core.SetVolume(value) end
end)

-- State -------------------------------------------------------------------

-- Shows the game's state in both views; called on each watched CVar change (its name) and on show (nil).
local function refresh(cvar)
  local volume, muted = core.GetVolume(), core.IsMuted()
  refreshing = true
  slider:SetValue(volume)
  miniSlider:SetValue(volume)
  refreshing = false

  masterValue:SetText(percentText(volume))
  miniValue:SetText(percentText(volume))
  mute:SetChecked(muted)

  -- Muted: greyed, still usable.
  local alpha = muted and 0.45 or 1
  slider:SetAlpha(alpha)
  miniSlider:SetAlpha(alpha)
  masterLabel:SetFontObject(muted and "GameFontDisable" or "GameFontNormal")
  masterValue:SetFontObject(muted and "GameFontDisable" or "GameFontHighlight")
  miniValue:SetFontObject(muted and "GameFontDisableSmall" or "GameFontHighlightSmall")
  if useAtlas then
    speakerIcon:SetAtlas(muted and SPEAKER_OFF or SPEAKER_ON)
  else
    speakerIcon:SetTexture(muted and SPEAKER_OFF_FILE or SPEAKER_ON_FILE)
  end

  -- The button's text only; the list itself is read on each open.
  if not cvar or cvar == "Sound_OutputDriverIndex" then device:GenerateMenu() end
end

window:SetScript("OnShow", function() refresh() end)
bar:SetScript("OnShow", function() refresh() end)

local function showFull()
  bar:Hide()
  window:Show()
  db.mode = "full"
end

local function showMini()
  window:Hide()
  bar:Show()
  db.mode = "mini"
end

local function toggleWindow()
  if window:IsShown() then window:Hide() else showFull() end
end

local function toggleMini()
  if bar:IsShown() then showFull() else showMini() end
end

miniButton:SetScript("OnClick", showMini)
growButton:SetScript("OnClick", showFull)

SLASH_SELOVOLUME1 = "/volume"
SLASH_SELOVOLUME2 = "/wv"
SlashCmdList.SELOVOLUME = function(msg)
  if strtrim(msg):lower() == "mini" then toggleMini() else toggleWindow() end
end

local function registerCompartment()
  AddonCompartmentFrame:RegisterAddon({
    text = L.TITLE,
    icon = COMPARTMENT_ICON,
    notCheckable = true,
    func = toggleWindow,
    funcOnEnter = function(button)
      GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
      GameTooltip:SetText(L.TITLE, 1, 1, 1)
      local line = L.TIP_VOLUME:format(core.GetVolume())
      if core.IsMuted() then line = line .. " (" .. L.MUTED .. ")" end
      GameTooltip:AddLine(line, 0.67, 0.67, 0.67)
      GameTooltip:AddLine(L.TIP_CLICK, 0, 1, 0)
      GameTooltip:Show()
    end,
    funcOnLeave = function() GameTooltip:Hide() end,
  })
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("CVAR_UPDATE")
events:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == addonName then
    WowVolumeDB = WowVolumeDB or {}
    db = WowVolumeDB
    restorePosition(window, "window", "CENTER", 0, 0)
    restorePosition(bar, "mini", "CENTER", 0, -200)
    registerCompartment()
    if db.mode == "mini" then bar:Show() end
  elseif event == "CVAR_UPDATE" and core.WATCHED[name] then
    refresh(name)
  end
end)
