-- Core unit tests, run by test-core.mjs (never loaded by the game: not in the .toc).
local _, ns = ...
local core = ns.core
local count = 0

local function eq(actual, expected, what)
  count = count + 1
  if actual ~= expected then
    error(string.format("%s: expected [%s], got [%s]", what, tostring(expected), tostring(actual)), 2)
  end
end
-- A tooltip's lines as "kind=text" joined by " | ".
local function tip(lines)
  local out = {}
  for i, line in ipairs(lines) do out[i] = line.kind .. "=" .. line.text end
  return table.concat(out, " | ")
end

-- Volume: whole percents read from the CVar, one wheel notch.
eq(core.percent("0.64"), 64, "percent")
eq(core.percent("0.29"), 29, "percent: a float just under its value is rounded")
eq(core.percent(nil), 0, "percent: no CVar")
eq(core.stepVolume(64, 1, false), 65, "wheel up")
eq(core.stepVolume(64, -1, false), 63, "wheel down")
eq(core.stepVolume(64, 1, true), 74, "Shift + wheel up")
eq(core.stepVolume(64, -1, true), 54, "Shift + wheel down")
eq(core.stepVolume(100, 1, false), 100, "wheel up at 100")
eq(core.stepVolume(0, -1, false), 0, "wheel down at 0")
eq(core.stepVolume(95, 1, true), 100, "Shift + wheel past 100")
eq(core.stepVolume(5, -1, true), 0, "Shift + wheel past 0")

-- Next real device: count includes the system default, index 0.
eq(core.nextDevice(0, 0), nil, "device: none at all")
eq(core.nextDevice(1, 0), nil, "device: the default only")
eq(core.nextDevice(1, 2), nil, "device: gone, none left")
eq(core.nextDevice(2, 1), nil, "device: one, in use")
eq(core.nextDevice(2, 0), 1, "device: one, while on the default")
eq(core.nextDevice(4, 1), 2, "device: next")
eq(core.nextDevice(4, 3), 1, "device: last to first")
eq(core.nextDevice(4, 0), 1, "device: default to first")
eq(core.nextDevice(3, 7), 1, "device: gone, back to first")
eq(core.nextDevice(2, 7), 1, "device: gone, one left")

-- A real device: neither the system default nor gone.
eq(core.isRealDevice(3, 0), false, "real: the system default")
eq(core.isRealDevice(3, 1), true, "real: the first")
eq(core.isRealDevice(3, 2), true, "real: the last")
eq(core.isRealDevice(3, 3), false, "real: gone")
eq(core.isRealDevice(0, 0), false, "real: no device at all")

-- One volume per device: by name, 0 for the system default.
local volumes = {}
eq(core.switchVolume(volumes, "HP", "Casque", 20), 20, "switch: nothing saved, the volume stays")
eq(volumes.HP, 20, "switch: the device left keeps its volume")
eq(volumes.Casque, 20, "switch: the kept volume becomes the new device's")
volumes.Casque = 10 -- the wheel
eq(core.switchVolume(volumes, "Casque", "HP", 10), 20, "switch: back to the first's volume")
eq(core.switchVolume(volumes, "HP", "Casque", 20), 10, "switch: and to the second's")
eq(core.switchVolume(volumes, "HP", "Casque", 55), 10, "switch: volume changed outside the addon")
eq(volumes.HP, 20, "switch: a saved volume is changed by the addon only")
eq(core.switchVolume(volumes, "HP", "HP", 20), 20, "switch: two devices of the same name share one")
eq(core.switchVolume(volumes, 0, "HP", 64), 20, "switch: from the system default")
eq(volumes[0], 64, "switch: the system default has its own")
eq(core.switchVolume(volumes, 0, "Système par défaut", 30), 30, "switch: a device named as the default")
eq(volumes[0], 64, "switch: which is not the default")
volumes.Casque = 0
eq(core.switchVolume(volumes, "HP", "Casque", 20), 0, "switch: a saved 0 is a volume")

-- Flip: the step saved by Stockpile; going on from 1 to 5, 6 is done.
eq(core.flipStep(nil), nil, "flip: no addon data")
eq(core.flipStep({}), nil, "flip: no flip ever")
eq(core.flipStep({ shopping = {} }), nil, "flip: no step")
eq(core.flipStep({ shopping = { step = 1 } }), 1, "flip: step 1")
eq(core.flipStep({ shopping = { step = 6 } }), 6, "flip: done")
eq(core.flipGoing(nil), false, "going: none")
eq(core.flipGoing(1), true, "going: step 1")
eq(core.flipGoing(5), true, "going: step 5")
eq(core.flipGoing(6), false, "going: done")

-- The micro menu's bar, from its buttons' names.
eq(core.microBar({}), nil, "bar: no name")
eq(core.microBar({ "EllesmereUIDataBarsBar1", "CharacterMicroButton", "EWB_MM_x" }), nil, "bar: other names")
eq(core.microBar({ "Foo", "EWB_MM_EDB3_7_guild", "EWB_MM_EDB3_7_menu" }), "EllesmereUIDataBarsBar3", "bar: found")
eq(core.microBar({ "EWB_MM_EDB12_1_menu", "EWB_MM_EDB2_4_menu" }), "EllesmereUIDataBarsBar2", "bar: two, the lowest id")

-- Tooltips.
eq(tip(core.rxpTip(true, true)), "title=RestedXP | hint=Clic : cacher", "rxp: shown")
eq(tip(core.rxpTip(true, false)), "title=RestedXP | hint=Clic : afficher", "rxp: hidden")
eq(tip(core.rxpTip(false)), "title=RestedXP | warn=RestedXP n'est pas chargé.", "rxp: missing")

eq(tip(core.stockpileTip(true, false, 2, false)), "title=Stockpile | new=Flip en cours : étape 2 sur 5"
  .. " | hint=Clic : ouvrir sur le dernier onglet | hint=Clic droit : ouvrir le flip", "stockpile: flip")
eq(tip(core.stockpileTip(true, true, 2, true)), "title=Stockpile | new=Flip en cours : étape 2 sur 5"
  .. " | hint=Clic : fermer | hint=Clic droit : fermer le flip", "stockpile: flip, both windows open")
eq(tip(core.stockpileTip(true, false, 6, false)), "title=Stockpile | muted=Flip terminé"
  .. " | hint=Clic : ouvrir sur le dernier onglet | hint=Clic droit : ouvrir le flip", "stockpile: done flip")
eq(tip(core.stockpileTip(true, false, nil, false)), "title=Stockpile"
  .. " | hint=Clic : ouvrir sur le dernier onglet | muted=Aucun flip en cours", "stockpile: no flip")
eq(tip(core.stockpileTip(true, false, nil, true)), "title=Stockpile | hint=Clic : ouvrir sur le dernier onglet"
  .. " | hint=Clic droit : fermer le flip | muted=Aucun flip en cours", "stockpile: no flip, its window left open")
eq(tip(core.stockpileTip(false)), "title=Stockpile | warn=Stockpile n'est pas chargé.", "stockpile: missing")

local HINTS = " | hint=Molette : ± 1 % · Maj : ± 10 % | hint=Clic : couper / rétablir le son"
local NEXT = " | hint=Clic droit : source suivante · Maj : liste"
eq(tip(core.volumeTip(64, false, "Casque", false, true)),
  "title=Volume : 64 % | muted=Source : Casque" .. HINTS .. NEXT, "volume: normal")
eq(tip(core.volumeTip(64, true, "Casque", false, true)),
  "title=Volume : 64 % (son coupé) | muted=Source : Casque" .. HINTS .. NEXT, "volume: muted")
eq(tip(core.volumeTip(64, false, "Realtek 100%", true, true)),
  "title=Volume : 64 % | new=Source : Realtek 100%" .. HINTS .. NEXT, "volume: changed source")
eq(tip(core.volumeTip(64, false, nil, false, true)),
  "title=Volume : 64 % | muted=Source : Système par défaut" .. HINTS .. NEXT, "volume: system default")
eq(tip(core.volumeTip(64, false, "Casque", false, false)),
  "title=Volume : 64 % | muted=Source : Casque" .. HINTS .. " | muted=Aucune autre source", "volume: single source")

print(string.format("%d core assertions passed", count))
