-- core: pure logic, no frame, no WoW API (its tests run on Lua 5.3).
local addonName, ns = ...
local L = ns.L

local core = {}
ns.core = core

local MACRO_MAX = 255 -- bytes the game keeps of a secure button's macro text

-- The mark (1 star to 8 skull, the game's order) of the index-th mob of the list.
function core.defaultMark(index)
  return (index - 1) % 8 + 1
end

-- Clears the target first, so that a mob out of range leaves nothing to mark; `!` keeps a mark already there.
function core.macro(name, mark)
  return string.format("/cleartarget\n/targetexact %s\n/tm [harm,nodead] !%d", name, mark)
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The mobs { name, mark, on } of a text exported by Farm Ticker (farm-board FR-16), or nil and what is wrong, with the
-- line's number in the text as pasted.
local function parse(text)
  text = text:gsub("%s+$", "")
  if text == "" then return nil, L.EMPTY_TEXT end
  local mobs, seen, header, n = {}, {}, false, 0
  for line in (text .. "\n"):gmatch("(.-)\n") do
    n = n + 1
    line = trim(line)
    if not header then
      if line == "SELOFARM1" then
        header = true
      elseif line ~= "" then
        return nil, L.BAD_HEADER:format(n)
      end
    else
      local id, name = line:match("^(%d+)%s*;%s*(.*)$")
      id = tonumber(id)
      local mark = core.defaultMark(#mobs + 1)
      local problem = not id and L.NO_NUMBER
        or seen[id] and L.SAME_NUMBER
        or name == "" and L.NO_NAME
        or name:find("[;%[%]|%c]") and L.BAD_NAME
        or #core.macro(name, mark) > MACRO_MAX and L.LONG_NAME
      if problem then return nil, problem:format(n) end
      seen[id] = true
      mobs[#mobs + 1] = { name = name, mark = mark, on = true }
    end
  end
  if #mobs == 0 then return nil, L.NO_LINES end
  return mobs
end

-- Replaces db's whole list and returns the number of mobs, or leaves it and returns nil and what is wrong.
function core.import(db, text)
  local mobs, problem = parse(text)
  if not mobs then return nil, problem end
  db.mobs = mobs
  return #mobs
end

-- The mobs shown in the window, in the list's order.
function core.ticked(mobs)
  local out = {}
  for _, mob in ipairs(mobs) do
    if mob.on then out[#out + 1] = mob end
  end
  return out
end

-- How many of count lines are scrolled past, rows being visible: never past the last one.
function core.clampOffset(offset, count, rows)
  return math.max(0, math.min(offset, count - rows))
end
