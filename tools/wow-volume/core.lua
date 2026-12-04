-- core: the game's sound CVars, no frame.
local addonName, ns = ...

local GetCVar, SetCVar = C_CVar.GetCVar, C_CVar.SetCVar
local core = {}
ns.core = core

-- CVar names CVAR_UPDATE reports for the state this addon shows.
core.WATCHED = { Sound_MasterVolume = true, Sound_EnableAllSound = true, Sound_OutputDriverIndex = true }

-- Master volume in whole percents, 0 to 100.
function core.GetVolume()
  return math.floor((tonumber(GetCVar("Sound_MasterVolume")) or 0) * 100 + 0.5)
end

function core.SetVolume(percent)
  percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
  if percent ~= core.GetVolume() then
    SetCVar("Sound_MasterVolume", tostring(percent / 100))
  end
end

-- The game's whole-sound switch, the one Ctrl+M toggles.
function core.IsMuted()
  return GetCVar("Sound_EnableAllSound") == "0"
end

function core.ToggleMute()
  SetCVar("Sound_EnableAllSound", core.IsMuted() and "1" or "0")
end

-- Output devices: 0-based indexes, the CVar's own values (0 is the system default).
function core.GetDevices()
  local devices = {}
  for i = 0, Sound_GameSystem_GetNumOutputDrivers() - 1 do
    devices[#devices + 1] = { index = i, name = Sound_GameSystem_GetOutputDriverNameByIndex(i) }
  end
  return devices
end

function core.GetDevice()
  return tonumber(GetCVar("Sound_OutputDriverIndex")) or 0
end

function core.SetDevice(index)
  if index ~= core.GetDevice() then
    SetCVar("Sound_OutputDriverIndex", tostring(index))
    Sound_GameSystem_RestartSoundSystem()
  end
end
