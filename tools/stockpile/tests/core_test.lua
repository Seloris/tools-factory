-- Core unit tests, run by test-core.mjs (never loaded by the game: not in the .toc).
local _, ns = ...
local C = ns.Core
local count = 0

local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function eq(actual, expected, what)
  count = count + 1
  if actual ~= expected then
    error(string.format("%s: expected [%s], got [%s]", what, tostring(expected), tostring(actual)), 2)
  end
end

-- Money: g/s/c, gold only from 1,000 g, sign on demand.
eq(plain(C.money(0)), "0g", "zero")
eq(plain(C.money(2267)), "22s 67c", "silver and copper")
eq(plain(C.money(4300)), "43s 00c", "padded copper")
eq(plain(C.money(67)), "67c", "copper only")
eq(plain(C.money(15200)), "1g 52s", "gold and silver")
eq(plain(C.money(2135900)), "213g 59s", "hundreds of gold")
eq(plain(C.money(26110000)), "2,611g", "thousands, gold only")
eq(plain(C.money(950100, true)), "+95g 01s", "signed gain")
eq(plain(C.money(-45100, true)), "-4g 51s", "signed loss")
eq(plain(C.money(2135949.6)), "213g 59s", "rounded copper")
eq(C.money(15200), "1|cffffd100g|r 52|cffc8c8d0s|r", "coin colours")

eq(C.pct(0.19), "+19%", "pct gain")
eq(C.pct(-0.18), "-18%", "pct loss")
eq(C.pct(-0.004), "+0%", "pct near zero")
eq(C.pct(nil), "—", "pct missing")

-- Dates: pure arithmetic on YYYY-MM-DD keys.
eq(C.longDate("2026-12-07"), "Mon 07 Dec", "weekday")
eq(C.shortDate("2026-12-16"), "16 Dec", "short date")
eq(C.daysBetween("2026-12-03", "2026-12-07"), 4, "days between")
eq(C.daysBetween("2026-12-30", "2027-01-02"), 3, "days across years")
eq(C.range("2026-12-07", "2026-12-16"), "7-16 Dec 2026", "range same month")
eq(C.range("2026-11-28", "2026-12-06"), "28 Nov - 6 Dec 2026", "range two months")
eq(C.range("2026-12-28", "2027-01-03"), "28 Dec 2026 - 3 Jan 2027", "range two years")
eq(C.validDate("2026-02-29"), false, "not a leap year")
eq(C.validDate("2028-02-29"), true, "leap year")

-- Title: a name and four ordered dates.
local name, d = C.parseTitle("Raid opening, 2026-12-07 2026-12-10 2026-12-14 2026-12-16")
eq(name, "Raid opening", "title name")
eq(d[1] .. d[4], "2026-12-072026-12-16", "title dates")
eq(C.parseTitle("Raid, 2026-12-10 2026-12-07 2026-12-14 2026-12-16"), nil, "dates out of order")
eq(C.parseTitle("Raid, 2026-12-07 2026-12-10 2026-12-14"), nil, "three dates")
eq(C.parseTitle("2026-12-07 2026-12-10 2026-12-14 2026-12-16"), nil, "no name")
eq(C.titleEditText("Raid", d), "Raid, 2026-12-07 2026-12-10 2026-12-14 2026-12-16", "title edit text")

local dates = { "2026-12-07", "2026-12-10", "2026-12-14", "2026-12-16" }

-- Plan: thirds sold from each selling day.
eq(C.planThirds(dates, "2026-12-06"), 0, "before first day")
eq(C.planThirds(dates, "2026-12-07"), 1, "first day")
eq(C.planThirds(dates, "2026-12-12"), 2, "second day")
eq(C.planThirds(dates, "2026-12-14"), 3, "third day")
eq(C.planThirds(dates, "2026-12-20"), 3, "after end")

-- Rows. Early rule before the first selling day: a third of the peak, fetched when not in bags.
local r = C.row({ held = 523, bags = 0, paid = 2267, price = 4300, prev = 5244 }, dates, "2026-12-03")
eq(r.early, true, "early fires")
eq(r.due, 174, "early third of 523")
eq(r.action, "fetch", "in the bank")
eq(C.row({ held = 60, bags = 0, paid = 9552, price = 15200 }, dates, "2026-12-03").due, 20, "early third of 60")
-- Once the third is sold, nothing more is due: the peak is kept.
eq(C.row({ held = 349, base = 523, bags = 0, paid = 2267, price = 4300 }, dates, "2026-12-03").due, 0, "early once")
-- Posted items count as sold: the tranche is not asked twice.
eq(C.row({ held = 90, posted = 30, bags = 60, paid = 9308, price = 9000 }, dates, "2026-12-07").due, 0, "posted tranche")
-- Under +50%: hold.
r = C.row({ held = 90, bags = 90, paid = 9308, price = 13500 }, dates, "2026-12-03")
eq(r.action, "hold", "under early threshold")
eq(r.due, 0, "nothing due")
-- In bags: sell what is due, capped by the bags.
r = C.row({ held = 90, bags = 10, paid = 9308, price = 9000 }, dates, "2026-12-07")
eq(r.due, 30, "first tranche")
eq(r.action, "sell", "sell from bags")
eq(r.n, 10, "capped by bags")
-- Stop rule: down 15% and below the previous snapshot sells all, even before the first day.
r = C.row({ held = 30, bags = 30, paid = 10000, price = 8400, prev = 8600 }, dates, "2026-12-03")
eq(r.stop, true, "stop fires")
eq(r.due, 30, "sell all")
eq(C.row({ held = 30, bags = 30, paid = 10000, price = 8400, prev = 8300 }, dates, "2026-12-03").stop, false, "not falling")
eq(C.row({ held = 30, bags = 30, paid = 10000, price = 8400 }, dates, "2026-12-03").stop, false, "no snapshot")

-- Figures: worth after the cut, break-even, today's change.
r = C.row({ held = 100, bags = 0, paid = 10000, price = 12000, prev = 10000 }, dates, "2026-12-03")
eq(r.gross, 1200000, "gross")
eq(r.worth, 1140000, "worth after cut")
eq(r.cost, 1000000, "cost")
eq(r.profit, 140000, "profit")
eq(C.pct(r.pct), "+14%", "profit pct")
eq(math.floor(r.breakEven + 0.5), 10526, "break-even")
eq(C.pct(r.change), "+20%", "today change")
-- No price: no figures, plan still applies.
r = C.row({ held = 9, bags = 9 }, dates, "2026-12-07")
eq(r.worth, nil, "no price")
eq(r.due, 3, "plan without price")
-- Buy: under target.
eq(C.row({ held = 523, target = 600 }, dates, "2026-12-03").toBuy, 77, "to buy")
eq(C.row({ held = 523, target = 500 }, dates, "2026-12-03").toBuy, 0, "at target")

-- Totals.
local t = C.totals({
  C.row({ held = 100, bags = 0, paid = 10000, price = 12000 }, dates, "2026-12-03"),
  C.row({ held = 10, target = 20, paid = 1000, price = 1000 }, dates, "2026-12-03"),
})
eq(t.invested, 1010000, "invested")
eq(t.gross, 1210000, "total gross")
eq(t.profit, 1149500 - 1010000, "total profit")
eq(t.toBuy, 10, "total to buy")
eq(t.buyCost, 10000, "buy cost")

-- Next step follows the plan phase.
local hold = { C.row({ held = 523, bags = 0, paid = 2267, price = 4300 }, dates, "2026-12-03") }
local s, note = C.nextStep(dates, "2026-12-03", hold)
eq(s, "Hold", "hold before first day despite early line")
eq(note, "first selling day Mon 07 Dec, in 4 days", "next step note")
eq(C.nextStep(dates, "2026-12-03", { C.row({ held = 1, target = 5 }, dates, "2026-12-03") }), "Buy", "buy before first day")
eq(C.nextStep(dates, "2026-12-07", { C.row({ held = 9, bags = 9 }, dates, "2026-12-07") }), "Sell", "tranche due")
eq(C.nextStep(dates, "2026-12-07", {}), "Add goods", "nothing tracked")
s, note = C.nextStep(dates, "2026-12-15", { C.row({ held = 0 }, dates, "2026-12-15") })
eq(note, "all out by Wed 16 Dec, in 1 day", "end note")

-- Snapshot: one per day, at the first compute.
local e = {}
C.takeSnapshot(e, 100, "2026-12-03")
C.takeSnapshot(e, 120, "2026-12-03")
eq(e.snap.price, 100, "first compute of the day kept")
eq(e.snap.prev, nil, "no previous day yet")
C.takeSnapshot(e, 90, "2026-12-05")
eq(e.snap.prev, 100, "previous day's snapshot")
eq(e.snap.price, 90, "new day's snapshot")

print(string.format("%d core assertions passed", count))
