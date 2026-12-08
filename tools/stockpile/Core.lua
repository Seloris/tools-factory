local _, ns = ...
local L = ns.L

-- Pure logic, no frame and no WoW API: dates are "YYYY-MM-DD" keys passed in, money is copper.
local Core = {}
ns.Core = Core

local CUT = 0.95    -- what reaches you after the 5% auction house cut
local EARLY = 1.5   -- up 50% against what you paid sells a third
local STOP = 0.85   -- down 15% against what you paid, and still falling, sells all

local floor, max, min, format = math.floor, math.max, math.min, string.format
local GOLD, SILVER, COPPER = "|cffffd100g|r", "|cffc8c8d0s|r", "|cffe8954cc|r"

local function thousands(n)
  local s = format("%d", n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end

-- Gold only from 1,000 g; else gold and silver; under 1 g, silver and copper.
function Core.money(copper, signed)
  local c = floor(copper + 0.5)
  local sign = ""
  if signed and c > 0 then sign = "+" elseif c < 0 then sign = "-" end
  c = c < 0 and -c or c
  local g, s, cp = floor(c / 10000), floor(c / 100) % 100, c % 100
  if g >= 1000 then return sign .. thousands(g) .. GOLD end
  if g > 0 then return format("%s%d%s %02d%s", sign, g, GOLD, s, SILVER) end
  if s > 0 then return format("%s%d%s %02d%s", sign, s, SILVER, cp, COPPER) end
  if cp > 0 then return format("%s%d%s", sign, cp, COPPER) end
  return "0" .. GOLD
end

function Core.pct(ratio)
  if not ratio then return "—" end
  local p = floor(ratio * 100 + 0.5)
  return (p >= 0 and "+" or "") .. format("%d", p) .. "%"
end

-- Dates ------------------------------------------------------------------

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }

local function split(key)
  local y, m, d = key:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  return tonumber(y), tonumber(m), tonumber(d)
end

local function monthDays(y, m)
  if m == 2 then return (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or 28 end
  return (m == 4 or m == 6 or m == 9 or m == 11) and 30 or 31
end

function Core.validDate(key)
  local y, m, d = split(key or "")
  return y ~= nil and m >= 1 and m <= 12 and d >= 1 and d <= monthDays(y, m)
end

-- Days since 1970-01-01 (Howard Hinnant's days_from_civil).
local function dayNumber(key)
  local y, m, d = split(key)
  if m <= 2 then y = y - 1 end
  local era = floor(y / 400)
  local yoe = y - era * 400
  local doy = floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
  return era * 146097 + yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy - 719468
end

function Core.daysBetween(from, to) return dayNumber(to) - dayNumber(from) end

function Core.shortDate(key)
  local _, m, d = split(key)
  return format("%02d %s", d, MONTHS[m])
end

function Core.longDate(key)
  return WEEKDAYS[(dayNumber(key) + 4) % 7 + 1] .. " " .. Core.shortDate(key)
end

function Core.range(from, to)
  local y1, m1, d1 = split(from)
  local y2, m2, d2 = split(to)
  if y1 ~= y2 then return format("%d %s %d - %d %s %d", d1, MONTHS[m1], y1, d2, MONTHS[m2], y2) end
  if m1 ~= m2 then return format("%d %s - %d %s %d", d1, MONTHS[m1], d2, MONTHS[m2], y2) end
  return format("%d-%d %s %d", d1, d2, MONTHS[m2], y2)
end

-- "Name, d1 d2 d3 end": the name, then the three selling days and the end date, in order.
function Core.parseTitle(text)
  local dates = {}
  for key in text:gmatch("%d%d%d%d%-%d%d%-%d%d") do dates[#dates + 1] = key end
  local name = (text:match("^(.-)%d%d%d%d%-") or ""):gsub("[%s,]+$", ""):gsub("^%s+", "")
  if name == "" or #dates ~= 4 then return nil end
  for i = 1, 4 do
    if not Core.validDate(dates[i]) or (i > 1 and dates[i] < dates[i - 1]) then return nil end
  end
  return name, dates
end

function Core.titleEditText(name, dates)
  return name .. ", " .. table.concat(dates, " ")
end

-- Plan and rows -------------------------------------------------------------

-- Thirds of the stockpile due by the plan on that day: one from the first selling day, two from the second, all from the third.
function Core.planThirds(dates, today)
  if today >= dates[3] then return 3 end
  if today >= dates[2] then return 2 end
  if today >= dates[1] then return 1 end
  return 0
end

-- e: held, posted (own auctions, counted in held), bags (this character), paid each, price now, prev (previous day's snapshot), base (peak held), target.
function Core.row(e, dates, today)
  local held, price, paid, prev = e.held or 0, e.price, e.paid, e.prev
  local r = { held = held, price = price, paid = paid, base = max(e.base or 0, held), target = e.target }
  r.early = (price and paid and paid > 0 and price >= paid * EARLY) or false
  r.stop = (price and paid and prev and price <= paid * STOP and price < prev) or false
  local thirds = Core.planThirds(dates, today)
  if r.early and thirds < 1 then thirds = 1 end
  if r.stop then thirds = 3 end
  -- Measured against the peak, so a tranche already sold or posted is never asked again.
  r.due = max(0, held - (e.posted or 0) - (r.base - floor(r.base * thirds / 3)))
  local bags = e.bags or 0
  if r.due == 0 then
    r.action = "hold"
  elseif bags > 0 then
    r.action, r.n = "sell", min(r.due, bags)
  else
    r.action, r.n = "fetch", r.due
  end
  r.toBuy = (e.target and held < e.target) and (e.target - held) or 0
  if price then
    r.gross = held * price
    r.worth = r.gross * CUT
    r.change = (prev and prev > 0) and (price - prev) / prev or nil
  end
  if paid then
    r.cost = held * paid
    r.breakEven = paid / CUT
    if r.worth then
      r.profit = r.worth - r.cost
      r.pct = r.cost > 0 and r.profit / r.cost or nil
    end
  end
  return r
end

function Core.totals(rows)
  local t = { lines = #rows, invested = 0, gross = 0, worth = 0, profit = 0, profitCost = 0, toBuy = 0, buyCost = 0,
    buyLines = 0, priced = false }
  for _, r in ipairs(rows) do
    t.invested = t.invested + (r.cost or 0)
    if r.gross then t.priced = true; t.gross = t.gross + r.gross; t.worth = t.worth + r.worth end
    if r.profit then t.profit = t.profit + r.profit; t.profitCost = t.profitCost + r.cost end
    if r.toBuy > 0 then
      t.buyLines = t.buyLines + 1
      t.toBuy = t.toBuy + r.toBuy
      t.buyCost = t.buyCost + r.toBuy * (r.price or 0)
    end
  end
  t.pct = t.profitCost > 0 and t.profit / t.profitCost or nil
  return t
end

local function inDays(n)
  if n == 0 then return L.today end
  if n == 1 then return L.inOneDay end
  return format(L.inDays, n)
end

-- The card follows the plan's phase: before the first selling day Buy or Hold, from it Sell or Hold.
function Core.nextStep(dates, today, rows)
  local note
  if today < dates[1] then
    note = format(L.noteFirst, Core.longDate(dates[1]), inDays(Core.daysBetween(today, dates[1])))
  elseif today < dates[2] then
    note = format(L.noteSecond, Core.longDate(dates[2]), inDays(Core.daysBetween(today, dates[2])))
  elseif today < dates[3] then
    note = format(L.noteThird, Core.longDate(dates[3]), inDays(Core.daysBetween(today, dates[3])))
  elseif today <= dates[4] then
    note = format(L.noteEnd, Core.longDate(dates[4]), inDays(Core.daysBetween(today, dates[4])))
  else
    note = format(L.notePassed, Core.longDate(dates[4]))
  end
  if #rows == 0 then return L.stepAdd, note end
  for _, r in ipairs(rows) do
    if today < dates[1] and r.toBuy > 0 then return L.stepBuy, note end
    if today >= dates[1] and r.due > 0 then return L.stepSell, note end
  end
  return L.stepHold, note
end

-- One price snapshot per item and day, taken at the first compute of the day; prev is the latest earlier day's.
function Core.takeSnapshot(e, price, today)
  if not price then return end
  local s = e.snap
  if not s then
    e.snap = { day = today, price = price }
  elseif s.day < today then
    s.prev, s.day, s.price = s.price, today, price
  end
end
