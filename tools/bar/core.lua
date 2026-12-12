-- core: pure logic, no frame, no WoW API (its tests run on Lua 5.3).
local addonName, ns = ...
local L = ns.L

local core = {}
ns.core = core

-- The master volume's CVar (a string, 0 to 1) in whole percents.
function core.percent(cvar)
  return math.floor((tonumber(cvar) or 0) * 100 + 0.5)
end

-- The volume after a wheel notch (delta 1 or -1): 1 point, 10 with Shift.
function core.stepVolume(percent, delta, shift)
  return math.max(0, math.min(100, percent + delta * (shift and 10 or 1)))
end

-- The real output device after the current one, the last back to the first; the first one from the system default or a
-- device that is gone; nil without another one. Indexes are the game's: 0 is the system default, which count includes.
function core.nextDevice(count, current)
  local last = count - 1
  if last < 1 then return nil end
  if current < 1 or current > last then return 1 end
  if last == 1 then return nil end
  return current % last + 1
end

-- Whether index is a real output device: neither the system default nor a device that is gone.
function core.isRealDevice(count, index)
  return index > 0 and index < count
end

-- The volume of the device switched to: its saved one, else the current percent, which becomes its own. The device left
-- keeps percent too when it has none saved. volumes: percents by device name, 0 (no name) for the system default.
function core.switchVolume(volumes, from, to, percent)
  volumes[from] = volumes[from] or percent
  volumes[to] = volumes[to] or percent
  return volumes[to]
end

-- The step of Stockpile's flip in its saved variable: 1 to 5 going on, 6 done, nil without one.
function core.flipStep(db)
  return db and db.shopping and db.shopping.step
end

function core.flipGoing(step)
  return step ~= nil and step < 6
end

-- The frame name of Ellesmere UI's bar holding the micro menu, from the micro menu buttons among names, or nil.
function core.microBar(names)
  local id
  for _, name in ipairs(names) do
    local n = tonumber(name:match("^EWB_MM_EDB(%d+)_"))
    if n and (not id or n < id) then id = n end
  end
  return id and string.format("EllesmereUIDataBarsBar%d", id)
end

-- Tooltips: lines { text, kind }, kind being "title", "hint" (a click), "muted", "new" (blue) or "warn".
local function line(kind, text) return { kind = kind, text = text } end

function core.rxpTip(loaded, shown)
  return {
    line("title", L.RXP),
    loaded and line("hint", shown and L.RXP_HIDE or L.RXP_SHOW) or line("warn", L.RXP_MISSING),
  }
end

-- open, flipOpen: whether the main window and the flip's are.
function core.stockpileTip(loaded, open, step, flipOpen)
  local tip = { line("title", L.STOCKPILE) }
  local function add(kind, text) tip[#tip + 1] = line(kind, text) end
  if not loaded then
    add("warn", L.STOCKPILE_MISSING)
    return tip
  end
  if core.flipGoing(step) then
    add("new", L.FLIP_STEP:format(step))
  elseif step then
    add("muted", L.FLIP_DONE)
  end
  add("hint", open and L.STOCKPILE_CLOSE or L.STOCKPILE_OPEN)
  if flipOpen then
    add("hint", L.FLIP_CLOSE)
  elseif step then
    add("hint", L.FLIP_OPEN)
  end
  if not step then add("muted", L.FLIP_NONE) end
  return tip
end

-- source: the device's name, nil for the system default; changed: since the mouse entered; another: there is a next one.
function core.volumeTip(percent, muted, source, changed, another)
  return {
    line("title", (muted and L.VOLUME_MUTED or L.VOLUME):format(percent)),
    line(changed and "new" or "muted", L.SOURCE:format(source or L.SOURCE_DEFAULT)),
    line("hint", L.WHEEL),
    line("hint", L.MUTE),
    another and line("hint", L.SOURCE_NEXT) or line("muted", L.SOURCE_ALONE),
  }
end
