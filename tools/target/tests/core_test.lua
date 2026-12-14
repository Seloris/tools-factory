-- Core unit tests, run by test-core.mjs (never loaded by the game: not in the .toc).
local _, ns = ...
local core, L = ns.core, ns.L
local count = 0

local function eq(actual, expected, what)
  count = count + 1
  if actual ~= expected then
    error(string.format("%s: expected [%s], got [%s]", what, tostring(expected), tostring(actual)), 2)
  end
end

-- The list as "name:mark" joined by "|", an unticked mob between brackets.
local function show(mobs)
  local out = {}
  for i, mob in ipairs(mobs) do
    local s = string.format("%s:%d", mob.name, mob.mark)
    out[i] = mob.on and s or "(" .. s .. ")"
  end
  return table.concat(out, "|")
end

local function accepts(text, expected, what)
  local db = { mobs = { { name = "Old", mark = 5, on = false } } }
  local n, problem = core.import(db, text)
  eq(problem, nil, what .. ", no error")
  eq(show(db.mobs), expected, what)
  eq(n, #db.mobs, what .. ", count")
end

local function refuses(text, expected, what)
  local mobs = { { name = "Old", mark = 5, on = false } }
  local db = { mobs = mobs }
  local n, problem = core.import(db, text)
  eq(n, nil, what .. ", refused")
  eq(problem, expected, what)
  eq(db.mobs, mobs, what .. ", the list stays")
  eq(show(db.mobs), "(Old:5)", what .. ", untouched")
end

-- Import: accepted.
accepts("SELOFARM1\n2979;Venture Co. Supervisor\n3;Flesh Eater", "Venture Co. Supervisor:1|Flesh Eater:2", "valid")
accepts("SELOFARM1\r\n2979;Venture Co. Supervisor\r\n3;Flesh Eater\r\n", "Venture Co. Supervisor:1|Flesh Eater:2", "CRLF")
accepts("SELOFARM1\n3;Flesh Eater\n\n \n", "Flesh Eater:1", "trailing blank lines")
accepts("  \n SELOFARM1\n3;Flesh Eater  ", "Flesh Eater:1", "spaces around the text")
accepts("SELOFARM1 \n 3 ; Flesh Eater \n4;Boar", "Flesh Eater:1|Boar:2", "spaces around a line's parts")
accepts("SELOFARM1\n3;Boar\n4;Boar", "Boar:1|Boar:2", "one name, two numbers")
accepts("SELOFARM1\n1;Maury \"Club Foot\" Wilkins\n2;XT:4\n3;Zul'Farrak, Élan",
  "Maury \"Club Foot\" Wilkins:1|XT:4:2|Zul'Farrak, Élan:3", "the characters macros carry")

-- Import: refused, the list untouched.
refuses("", L.EMPTY_TEXT, "empty")
refuses(" \r\n\t\n", L.EMPTY_TEXT, "blanks only")
refuses("SELOFARM2\n3;Flesh Eater", L.BAD_HEADER:format(1), "wrong first line")
refuses("\n\nhello", L.BAD_HEADER:format(3), "wrong first line, after blank ones")
refuses("3;Flesh Eater", L.BAD_HEADER:format(1), "missing first line")
refuses("selofarm1\n3;Flesh Eater", L.BAD_HEADER:format(1), "first line in lower case")
refuses("SELOFARM1\n", L.NO_LINES, "first line alone")
refuses("SELOFARM1\n3;Flesh Eater\nBoar", L.NO_NUMBER:format(3), "no number")
refuses("SELOFARM1\n;Boar", L.NO_NUMBER:format(2), "nothing before the separator")
refuses("SELOFARM1\n-3;Boar", L.NO_NUMBER:format(2), "not a number")
refuses("SELOFARM1\n3;Flesh Eater\n\n4;Boar", L.NO_NUMBER:format(3), "blank line between two mobs")
refuses("\nSELOFARM1\n3;Flesh Eater\nBoar", L.NO_NUMBER:format(4), "the line's number counts leading blank lines")
refuses("SELOFARM1\n3;", L.NO_NAME:format(2), "no name")
refuses("SELOFARM1\n3; \n4;Boar", L.NO_NAME:format(2), "blank name")
refuses("SELOFARM1\n3;Boar\n4;Wolf\n3;Bear", L.SAME_NUMBER:format(4), "number twice")
refuses("SELOFARM1\n3;Boar\n03;Bear", L.SAME_NUMBER:format(3), "number twice, with a leading zero")
for _, char in ipairs({ ";", "[", "]", "|", "\t", "\r", "\1", "\127" }) do
  refuses("SELOFARM1\n3;Flesh" .. char .. "Eater", L.BAD_NAME:format(2), string.format("character %d", char:byte()))
end

-- Macro length, in bytes: the whole text, not the name.
local room = 255 - #core.macro("", 1)
accepts("SELOFARM1\n3;" .. string.rep("a", room), string.rep("a", room) .. ":1", "macro of 255 bytes")
refuses("SELOFARM1\n3;" .. string.rep("a", room + 1), L.LONG_NAME:format(2), "macro of 256 bytes")
refuses("SELOFARM1\n3;" .. string.rep("a", room - 1) .. "é", L.LONG_NAME:format(2), "an accent is two bytes")

-- Default marks: star to skull, then star again.
eq(core.defaultMark(1), 1, "mark: first")
eq(core.defaultMark(8), 8, "mark: eighth")
eq(core.defaultMark(9), 1, "mark: ninth")
eq(core.defaultMark(17), 1, "mark: seventeenth")

-- Macro: the name as it is.
for _, name in ipairs({ "Boar", "Zul'jin", "Maury \"Club Foot\" Wilkins", "XT:4", "Edwin, the Elder", "Élan 100%" }) do
  eq(core.macro(name, 4), "/cleartarget\n/targetexact " .. name .. "\n/tm [harm,nodead] !4", "macro: " .. name)
end

-- The window's lines: the ticked mobs, their marks unchanged.
local mobs = { { name = "A", mark = 1, on = true }, { name = "B", mark = 2, on = false }, { name = "C", mark = 3, on = true } }
eq(show(core.ticked(mobs)), "A:1|C:3", "ticked: in order, marks kept")
eq(#core.ticked({}), 0, "ticked: no mob")

-- Scroll.
eq(core.clampOffset(-1, 30, 12), 0, "scroll: before the first")
eq(core.clampOffset(5, 30, 12), 5, "scroll: inside")
eq(core.clampOffset(19, 30, 12), 18, "scroll: past the last")
eq(core.clampOffset(3, 5, 12), 0, "scroll: all visible")
eq(core.clampOffset(1, 0, 12), 0, "scroll: no line")

print(string.format("%d core assertions passed", count))
