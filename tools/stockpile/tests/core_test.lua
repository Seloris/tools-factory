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
local function near(actual, expected, what) eq(math.floor(actual + 0.5), expected, what) end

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

-- Money typed in the band editor.
eq(C.moneyText(14900), "1g 49s", "money text")
eq(C.moneyText(14875), "1g 48s 75c", "money text with copper")
eq(C.moneyText(5800), "58s", "money text silver")
eq(C.moneyText(0), "0c", "money text zero")
eq(C.parseMoney("1g 49s"), 14900, "parse g s")
eq(C.parseMoney(" 2g10s5c "), 21005, "parse packed")
eq(C.parseMoney("58s"), 5800, "parse silver")
eq(C.parseMoney("1.49"), 14900, "parse bare gold with decimals")
eq(C.parseMoney("16"), 160000, "parse bare gold")
eq(C.parsePrice("1s99c"), 199, "sell price: silver and copper")
eq(C.parsePrice("1g2s3c"), 10203, "sell price: gold, silver and copper packed")
eq(C.parsePrice("1g 2s 3c"), 10203, "sell price: gold, silver and copper spaced")
eq(C.parsePrice("199"), 199, "sell price: a bare number is copper")
eq(C.parsePrice("74.99"), nil, "sell price: a decimal does not read")
eq(C.parsePrice(" 75s "), 7500, "sell price: silver alone")
eq(C.parsePrice(""), nil, "sell price: empty")
eq(C.parsePrice("1g x"), nil, "sell price: trailing garbage")
eq(C.parseMoney(C.moneyText(14875)), 14875, "money text round trip")
eq(C.parseMoney(""), nil, "parse empty")
eq(C.parseMoney("abc"), nil, "parse garbage")
eq(C.parseMoney("1g x"), nil, "parse trailing garbage")
eq(C.parseMoney(nil), nil, "parse nil")

-- Bands: the round trip must pay after the 5% cut.
eq(C.bandError(14900, 21000, 60), nil, "valid bands")
eq(C.bandError(nil, 21000, 60), "badBuy", "no buy price")
eq(C.bandError(0, 21000, 60), "badBuy", "zero buy price")
eq(C.bandError(14900, nil, 60), "badSell", "no sell price")
eq(C.bandError(20000, 20000, 60), "badOrder", "equal prices")
eq(C.bandError(21000, 20000, 60), "badOrder", "sell under buy")
eq(C.bandError(9500, 10000, 60), "badCut", "exactly break-even after the cut")
eq(C.bandError(9500, 10001, 60), nil, "one copper over break-even")
eq(C.bandError(14900, 21000, nil), "badTarget", "no target")
eq(C.bandError(14900, 21000, 0), nil, "target zero sells only")
local each, ratio = C.margin(14900, 21000)
eq(each, 5050, "margin each")
eq(C.pct(ratio), "+34%", "margin pct")

-- Suggest from TSM: DBMarket, else the region average; 85% and 120%.
local b, s = C.suggest(17500, 18200)
eq(b, 14875, "suggest buy 85% of market")
eq(s, 21000, "suggest sell 120% of market")
b, s = C.suggest(nil, 10000)
eq(b, 8500, "suggest falls back to the region average")
eq(s, 12000, "suggest sell from the region average")
eq(C.suggest(nil, nil), nil, "suggest without values")
eq(C.bandError(C.suggest(17500)) == "badTarget", true, "suggestion passes the cut check")

-- Gauge: buy under at 30%, sell over at 72%, clamped.
near(C.gaugePos(110000, 110000, 135000) * 100, 30, "gauge at buy")
near(C.gaugePos(135000, 110000, 135000) * 100, 72, "gauge at sell")
near(C.gaugePos(141000, 110000, 135000) * 100, 82, "gauge over sell")
eq(C.gaugePos(1, 110000, 135000), 0, "gauge clamped low")
eq(C.gaugePos(999999, 110000, 135000), 1, "gauge clamped high")

-- Signals.
local function row(t)
  t.held = t.held or 0
  t.bags = t.bags or 0
  if t.current == nil then t.current = t.price end   -- false: nothing listed
  return C.row(t)
end
local r = row({ held = 23, price = 152000, paid = 168200, buyUnder = 160000, sellOver = 210000, target = 40 })
eq(r.signal, "buy", "price under buy under")
eq(r.n, 17, "buy target minus held")
eq(r.cost, 17 * 152000, "buy cost")
near(r.gain, 807500, "buy gain at sell over after the cut")
eq(C.pct(r.band), "-5%", "buy band pct")
eq(row({ held = 23, price = 160000, buyUnder = 160000, sellOver = 210000, target = 40 }).signal, "buy", "price at buy under")
r = row({ held = 23, price = 40000, current = false, buyUnder = 50000, sellOver = 70000, target = 40 })
eq(r.signal, "wait", "nothing listed, market value under buy under: no buy")
eq(r.nearKind, "sell", "nothing listed: not almost a buy, only a sell of what is held")
eq(r.worth, 23 * 40000 * 0.95, "nothing listed: still worth its market value")
eq(row({ held = 40, price = 150000, buyUnder = 160000, sellOver = 210000, target = 40 }).signal, "wait", "at target")
eq(row({ held = 41, price = 150000, buyUnder = 160000, sellOver = 210000, target = 40 }).signal, "wait", "over target")
eq(row({ held = 1, price = 150000, buyUnder = 160000, sellOver = 210000 }).signal, "wait", "no target never buys")

r = row({ held = 100, bags = 18, bank = 82, price = 141000, paid = 104000, buyUnder = 110000, sellOver = 135000, target = 100 })
eq(r.signal, "sell", "price over sell over")
eq(r.n, 100, "sell everything held")
eq(r.post, 18, "post capped by bags")
near(r.gain, 2995000, "sell gain after the cut against paid")
near(r.worthN, 13395000, "sell worth after the cut")
eq(C.pct(r.band), "+4%", "sell band pct")
eq(row({ held = 5, price = 135000, buyUnder = 110000, sellOver = 135000 }).signal, "sell", "price at sell over")
eq(row({ held = 0, price = 141000, buyUnder = 110000, sellOver = 135000, target = 0 }).signal, "wait", "nothing held")
-- Goods already on the auction house are not asked again.
r = row({ held = 100, posted = 30, bags = 70, price = 141000, paid = 104000, buyUnder = 110000, sellOver = 135000 })
eq(r.n, 70, "sell leaves posted goods out")
eq(r.post, 20, "post one batch, the rest stays in the bags")
near(r.gain, 70 * 29950, "gain on what is not posted")
r = row({ held = 30, posted = 30, price = 141000, buyUnder = 110000, sellOver = 135000 })
eq(r.signal, "wait", "everything posted: no sell deal")
eq(r.near, nil, "everything posted: nothing can come")
r = row({ held = 5, price = 141000, buyUnder = 110000, sellOver = 135000 })
eq(r.gain, nil, "no paid: no sell gain")
eq(r.post, 0, "nothing in bags")

eq(row({ held = 36, price = 18800, paid = 15800 }).signal, "set", "no bands")
eq(row({ held = 36, price = 18800, buyUnder = 14900 }).signal, "set", "one band only")
eq(row({ held = 36, buyUnder = 14900, sellOver = 21000, target = 60 }).signal, "none", "no price")
eq(row({ held = 36 }).signal, "none", "no price, no bands")

-- Wait: how near the closest signal is.
r = row({ held = 1289, price = 3540, buyUnder = 3400, sellOver = 4800, target = 1500 })
eq(r.signal, "wait", "between the bands")
eq(r.nearKind, "buy", "nearer the buy price")
near(r.near * 100, 4, "4% above the buy price")
r = row({ held = 145, price = 5640, buyUnder = 4000, sellOver = 6000, target = 150 })
eq(r.nearKind, "sell", "nearer the sell price")
near(r.near * 100, 6, "6% under the sell price")
r = row({ held = 40, price = 3500, buyUnder = 3400, sellOver = 4800, target = 40 })
eq(r.nearKind, "sell", "at target: only selling can come")
r = row({ held = 0, price = 3500, buyUnder = 3400, sellOver = 4800, target = 0 })
eq(r.near, nil, "nothing can come")

-- Figures: worth after the cut, profit if sold.
r = row({ held = 100, price = 12000, paid = 10000 })
eq(r.worth, 1140000, "worth after cut")
eq(r.paidAll, 1000000, "paid all")
eq(r.profit, 140000, "profit if sold")

-- Goods order: Sell, Buy (biggest gain first), Wait nearest first, Set prices, no price.
local list = {
  row({ held = 36, price = 18800 }),
  row({ held = 10, price = 3540, buyUnder = 3400, sellOver = 4800, target = 20 }),
  row({ held = 10, price = 3420, buyUnder = 3400, sellOver = 4800, target = 20 }),
  row({ held = 10 }),
  row({ held = 10, price = 3000, buyUnder = 3400, sellOver = 4800, target = 20 }),
  row({ held = 10, price = 3000, buyUnder = 3400, sellOver = 4800, target = 30 }),
  row({ held = 10, price = 5000, buyUnder = 3400, sellOver = 4800 }),
}
C.sortGoods(list)
local order = {}
for i, x in ipairs(list) do order[i] = x.signal .. (x.n and string.format("%d", x.n) or "") end
eq(table.concat(order, " "), "sell10 buy20 buy10 wait wait set none", "goods order")
eq(list[4].price, 3420, "nearest wait first")

-- Sell rows without paid each (no gain) sort with the others without failing.
local mixed = {}
for i = 1, 12 do
  mixed[i] = row({ held = i, price = 5000, paid = (i % 3 == 0) and 1000 or nil, buyUnder = 3400, sellOver = 4800 })
end
C.sortGoods(mixed)
eq(mixed[1].held, 12, "biggest gain first")
eq(mixed[12].held, 11, "no gain last, in tracking order")

-- Profit column order: default, then biggest first, then smallest first, then default again.
eq(C.nextSort(nil), "desc", "first click: biggest first")
eq(C.nextSort("desc"), "asc", "second click: smallest first")
eq(C.nextSort("asc"), nil, "third click: default order")

local function idsOf(rs)
  local s = {}
  for i, x in ipairs(rs) do s[i] = string.format("%d", x.id or 0) end   -- a category header: 0
  return table.concat(s, " ")
end
local byProfit = { { id = 1, profit = 50 }, { id = 2 }, { id = 3, profit = -20 }, { id = 4, profit = 50 }, { id = 5, profit = 300 },
  { id = 6 } }
eq(idsOf(C.sortBy(byProfit, "profit", "desc")), "5 1 4 3 2 6", "desc: biggest first, ties and no profit in their order, no profit last")
eq(idsOf(C.sortBy(byProfit, "profit", "asc")), "3 1 4 5 2 6", "asc: smallest first, no profit still last")
eq(idsOf(C.sortBy(byProfit, "profit", nil)), "1 2 3 4 5 6", "no order: the rows' order")
eq(idsOf(byProfit), "1 2 3 4 5 6", "the rows themselves keep their order")
eq(#C.sortBy({}, "profit", "desc"), 0, "nothing to sort")

-- Summary: the cards and the Deals badge.
local t = C.summary({
  row({ held = 23, price = 152000, paid = 168200, buyUnder = 160000, sellOver = 210000, target = 40 }),
  row({ held = 100, bags = 18, price = 141000, paid = 104000, buyUnder = 110000, sellOver = 135000, target = 100 }),
  row({ held = 36, price = 18800, paid = 15800 }),
  row({ held = 1289, price = 3540, buyUnder = 3400, sellOver = 4800, target = 1500 }),
})
eq(t.buys, 1, "buy deals")
eq(t.sells, 1, "sell deals")
eq(t.buyCost, 17 * 152000, "buy cost total")
near(t.sellWorth, 13395000, "sell worth total")
near(t.sellGain, 2995000, "sell gain total")
near(t.buyGain, 807500, "buy gain total")
eq(t.priced, true, "priced")
near(t.worth, (23 * 152000 + 100 * 141000 + 36 * 18800 + 1289 * 3540) * 0.95, "stock worth")
eq(t.paid, 23 * 168200 + 100 * 104000 + 36 * 15800, "stock paid")
eq(t.near[1].price, 3540, "almost there")
eq(C.summary({}).priced, false, "nothing tracked")
eq(C.summary({ row({ held = 3 }) }).buys, 0, "no price: no deal")

-- Almost there keeps the three nearest.
local waits = {}
for i = 1, 5 do waits[i] = row({ held = 10, price = 3400 + i * 10, buyUnder = 3400, sellOver = 9000, target = 20 }) end
t = C.summary(waits)
eq(#t.near, 3, "three nearest")
eq(t.near[1].price, 3410, "nearest first")

-- Scan: browse rows folded per item, lowest buyout and quantity summed; pets left out.
local items, n = C.fold({
  { itemKey = { itemID = 1, itemLevel = 10 }, minPrice = 500, totalQuantity = 3 },
  { itemKey = { itemID = 1, itemLevel = 20 }, minPrice = 400, totalQuantity = 2 },
  { itemKey = { itemID = 2 }, minPrice = 900, totalQuantity = 1 },
  { itemKey = { itemID = 82800, battlePetSpeciesID = 40 }, minPrice = 100, totalQuantity = 1 },
  { itemKey = { itemID = 3 }, minPrice = 0, totalQuantity = 4 },
})
eq(n, 2, "fold counts items")
eq(items[1][1], 400, "fold keeps the lowest buyout")
eq(items[1][2], 5, "fold sums the quantity")
eq(items[82800], nil, "fold leaves pets out")
eq(items[3], nil, "fold leaves rows without buyout out")
eq(select(2, C.fold({})), 0, "fold nothing")

-- Scan age: old after 2 hours.
local age, old = C.scanAge(30)
eq(age, "scanned just now", "age under a minute")
eq(old, false, "fresh scan")
eq(C.scanAge(25 * 60), "scanned 25 min ago", "age in minutes")
age, old = C.scanAge(2 * 3600 - 1)
eq(old, false, "just under 2 h is fresh")
age, old = C.scanAge(2 * 3600 + 10 * 60)
eq(age, "scanned 2 h 10 min ago", "age in hours")
eq(old, true, "2 h and more is old")
eq(C.scanAge(3 * 86400), "scanned 3 d ago", "age in days")

eq(C.perDay(4.2), "4.2", "sold per day under 10")
eq(C.perDay(18.4), "18", "sold per day from 10")
eq(C.saleRate(0.449), "0.45", "sale rate to two decimals")
eq(C.soldRate(3.6, 0.449),"3.6 (0.45)", "sold per day with its sale rate")
eq(C.soldRate(18.4, 0.1), "18 (0.10)", "sale rate kept to two decimals")
eq(C.soldRate(3.6, nil), "3.6", "no sale rate: sold per day alone")

-- Rules typed in the Rules card: nil keeps the previous value.
eq(C.ruleValue("sold", "1.5"), 1.5, "rule sold decimals")
eq(C.ruleValue("sold", "x"), nil, "rule sold garbage")
eq(C.ruleValue("sold", "-1"), nil, "rule sold negative")
eq(C.ruleValue("pct", "10"), 10, "rule pct")
eq(C.ruleValue("pct", ""), nil, "rule pct empty")
eq(C.ruleValue("gold", "15g"), 150000, "rule gold")
eq(C.ruleValue("gold", "abc"), nil, "rule gold garbage")

-- Flips: the validated mockup's five rows, plus one per skip reason.
local G = 10000
local function one(p, q) return { p, q, { { p, q } } } end   -- scanned at one price
local bw = {
  [1] = one(124000, 6), [2] = one(97500, 14), [3] = one(8200, 40), [4] = one(2100, 200), [5] = one(4100, 60),
  [10] = one(5000, 5),        -- dearer than at home
  [11] = one(5000, 5),        -- not listed at home
  [12] = one(5000, 5),        -- cheaper than at home, but over the capped target
  [13] = one(5000, 50),       -- sells under 1 a day
  [14] = one(5000, 50),       -- no TSM data
  [15] = one(10000, 100),     -- profit 999.1 each: under 10%
  [16] = one(10000, 9),       -- 1001 each on 9: under 1g on the line
}
local home = {
  [1] = { 198000, 3 }, [2] = { 165000, 9 }, [3] = { 15200, 20 }, [4] = { 3000, 400 }, [5] = { 6200, 30 },
  [10] = { 5000, 1 }, [12] = { 9000, 1 }, [13] = { 9000, 1 }, [14] = { 9000, 1 }, [15] = { 11578, 1 }, [16] = { 11580, 1 },
}
local stats = {
  [1] = { 171000, 4.2 }, [2] = { 126000, 2.1 }, [3] = { 13800, 18 }, [4] = { 2900, 60 }, [5] = { 5800, 35 },
  [12] = { 4000, 10 }, [13] = { 9000, 0.5 }, [15] = { 99999, 100 }, [16] = { 99999, 3 },
}
local function statsOf(id) local s = stats[id]; if s then return s[1], s[2] end end
local rules = { sold = 1, pct = 10, gold = G }
local fl = C.flips(bw, home, rules, statsOf)
local ids = {}
for i, x in ipairs(fl.list) do ids[i] = string.format("%d", x.id) end
eq(table.concat(ids, " "), "1 2 3 4 5", "flips by total profit")
eq(fl.list[1].target, 198000, "target is the faction lowest under the cap")
eq(fl.list[1].capped, false, "no cap")
eq(fl.list[1].n, 6, "buy all listed")
eq(fl.list[1].all, true, "capped by what is listed")
near(fl.list[1].each, 64100, "profit each after the cut")
near(fl.list[1].total, 384600, "profit on the line")
eq(fl.list[2].target, 151200, "target capped at avg sale + 20%")
eq(fl.list[2].capped, true, "cap applies")
eq(fl.list[2].n, 6, "3 days of sales")
eq(fl.list[2].all, false, "capped by 3 days")
eq(C.pct(fl.list[2].pct), "+47%", "profit percent of the Blackwater price")
eq(fl.list[4].n, 180, "3 days of 60 a day")
eq(fl.list[2].cost, 6 * 97500, "line cost")
eq(fl.spend, 2281000, "total to spend")
near(fl.profit, 1153440, "expected profit")
eq(fl.dear, 3, "not cheaper: dearer, not at home, over the cap")
eq(fl.slow, 2, "slow: under the minimum sales, no TSM data")
eq(fl.low, 2, "profit too low: percent, gold on the line")

rules.gold = 15 * G
eq(#C.flips(bw, home, rules, statsOf).list, 3, "15g a line drops Dreamfoil and Elemental Fire")
rules.gold, rules.pct = G, 0
eq(C.flips(bw, home, rules, statsOf).low, 1, "0% keeps the percent case")
rules.sold, rules.pct, rules.gold = 0, 0, 0
local minimal = C.flips({ [7] = { 100, 10 } }, { [7] = { 1000, 1 } }, rules, function() return 1000, 0.2 end)
eq(minimal.list[1].n, 1, "at least one to buy")
eq(#C.flips({}, home, rules, statsOf).list, 0, "no Blackwater scan: no flip")
eq(minimal.list[1].single, false, "no depth scanned: one at the lowest, no single price marker")
eq(minimal.list[1].blind, true, "no depth scanned: marked")
eq(fl.list[1].blind, false, "depth scanned: not marked")
local blindGate = C.flips({ [7] = { 500, 100 } }, { [7] = { 1100, 1 } }, { sold = 0, pct = 0, gold = G }, function() return 1100, 10 end)
eq(#blindGate.list, 1, "no depth: the gold rule weighs the line's quantity, so a flip under 1g each still shows")
eq(blindGate.list[1].n, 30, "no depth: to buy is the quantity listed at the lowest, capped at 3 days of sales, never 1")
eq(blindGate.list[1].cost, 30 * 500, "no depth: the cost of that quantity at the lowest")
eq(C.flips({ [7] = { 500, 20 } }, { [7] = { 1100, 1 } }, { sold = 0, pct = 0, gold = G }, function() return 1100, 10 end)
  .list[1].n, 20, "no depth: all listed when under 3 days of sales")
eq(#C.flips({ [7] = { 500, 10 } }, { [7] = { 1100, 1 } }, { sold = 0, pct = 0, gold = G }, function() return 1100, 10 end).list, 0,
  "no depth: 10 listed at 5s 45c each stay under 1g")

-- Flips over the price depth: Icecap, 1 at 8s 37c, then 73 at 22s 69c, over the 17s 98c target.
local icecap = { [9] = { 837, 1195, { { 837, 1 }, { 2269, 73 }, { 2369, 333 } } } }
local icecapStats = function() return 1499, 658 end
rules.sold, rules.pct, rules.gold = 2, 10, G
fl = C.flips(icecap, { [9] = { 2500, 10 } }, rules, icecapStats)
eq(#fl.list, 0, "one at a good price: 8s 71c profit, under 1g a line, the row disappears")
eq(fl.low, 1, "counted as profit too low")
rules.gold = 0
fl = C.flips(icecap, { [9] = { 2500, 10 } }, rules, icecapStats)
eq(fl.list[1].n, 1, "only the listing under the target is worth buying")
eq(fl.list[1].single, true, "single price marker")
eq(fl.list[1].cost, 837, "cost of that listing only")
near(fl.list[1].total, 871, "profit of that listing only")
eq(fl.list[1].listed, 1195, "total listed kept for the tooltip")
eq(fl.spend, 837, "spend over the listings worth buying")
-- Regression: the depth read after buying out the scan's lowest prices the flip from what is left, not that lowest.
fl = C.flips({ [9] = { 837, 1195, { { 2269, 73 }, { 2369, 333 } } } }, { [9] = { 2500, 10 } }, rules, icecapStats)
eq(#fl.list .. ":" .. fl.dear .. ":" .. fl.low, "0:1:0",
  "regression: the scan's lowest bought out, what is left is over the target: not cheaper (stale lowest said profit too low)")
fl = C.flips({ [9] = { 837, 1195, { { 1500, 50 }, { 2400, 10 } } } }, { [9] = { 2500, 10 } }, rules, icecapStats)
eq(fl.list[1].buy, 1500, "regression: Buy is the depth's cheapest, not the scan's stale lowest")
eq(fl.list[1].n, 50, "depth: only the 15s level pays against the 17s 98c target")
eq(fl.list[1].days, 1974, "the row carries its days of sales, for the depth sizing")

-- Several levels: the highest price that still meets the rules, then 3 days of sales.
local deep = { [8] = { 100, 65, { { 100, 5 }, { 150, 10 }, { 300, 50 } } } }
rules.sold, rules.pct, rules.gold = 0, 30, 0
fl = C.flips(deep, { [8] = { 400, 1 } }, rules, function() return 1000, 100 end)
local d = fl.list[1]
eq(d.n, 15, "levels at 1c and 1c 50 meet 30%, 3c does not")
eq(d.top, 150, "highest price worth paying")
eq(d.cost, 2000, "cost summed per level")
near(d.total, 3700, "profit summed per level")
near(d.each, 247, "profit each is the average")
eq(d.single, false, "two price levels")
eq(d.all, true, "limited by the prices, not by the sales")
fl = C.flips(deep, { [8] = { 400, 1 } }, rules, function() return 1000, 4 end)
d = fl.list[1]
eq(d.n, 12, "3 days of 4 a day cut the second level")
eq(d.cost, 1550, "part of the second level")
eq(d.all, false, "limited by 3 days")
fl = C.flips(deep, { [8] = { 400, 1 } }, rules, function() return 1000, 1 end)
eq(fl.list[1].n, 3, "3 days of 1 a day inside the first level")
eq(fl.list[1].single, false, "capped by the sales, not one price: no single price marker")
fl = C.flips({ [8] = { 380, 5, { { 380, 5 } } } }, { [8] = { 400, 1 } }, rules, function() return 1000, 100 end)
eq(#fl.list, 0, "first level already above the target after the cut: no flip")
eq(fl.low, 1, "counted as profit too low")

-- Price depth: listings folded into price levels, cheapest first, equal prices merged.
local lv = {}
for _, l in ipairs({ { 300, 2 }, { 100, 1 }, { 300, 5 }, { 200, 4 }, { 0, 3 }, { 150, nil } }) do C.depthAdd(lv, l[1], l[2]) end
eq(#lv, 3, "three levels, empty listings left out")
eq(lv[1][1] .. "/" .. lv[2][1] .. "/" .. lv[3][1], "100/200/300", "ascending prices")
eq(lv[3][2], 7, "equal prices merged")
lv = {}
for i = 30, 1, -1 do C.depthAdd(lv, i, 1) end
eq(#lv, 20, "the 20 cheapest levels kept")
eq(lv[20][1], 20, "dearer levels dropped")
C.depthAdd(lv, 25, 1)
eq(#lv, 20, "a 21st, dearer level is dropped")
eq(lv[20][1], 20, "the full list keeps its cheapest levels")
C.depthAdd(lv, 0.5, 1)
eq(lv[1][1] .. "/" .. lv[20][1], "0.5/19", "a cheaper level pushes the dearest out")

-- Flip indicator: Trap on a fake home price, else Quick within a day, Good within 3 days, Slow longer or without sales.
eq(C.flipKind({ kind = "hot", days = 1 }), "quick", "1 day exactly: quick")
eq(C.flipKind({ kind = "normal", days = 0.4 }), "quick", "whatever the market word: quick on the days")
eq(C.flipKind({ kind = "good", days = 1.01 }), "good", "just over a day: good")
eq(C.flipKind({ kind = "good", days = 3 }), "good", "3 days exactly: good")
eq(C.flipKind({ kind = "slow", days = 3.01 }), "slow", "over 3 days: slow")
eq(C.flipKind({ kind = "slow" }), "slow", "nothing sold: slow")
eq(C.flipKind(nil), "slow", "no sales data: slow")
eq(C.flipKind({ kind = "trap", days = 0.5 }), "trap", "a fake home price: trap, however fast")

-- Ticked flips: the lines, items, cost and profit of those picked, in the list's order.
local pickList = { { id = 1, n = 6, cost = 600, total = 300 }, { id = 2, n = 50, cost = 4100, total = 3120 },
  { id = 3, n = 3, cost = 930, total = 552 } }
local pk = C.picked(pickList, { [3] = true, [1] = true, [9] = true })
eq(#pk.rows .. ":" .. pk.items .. ":" .. pk.spend .. ":" .. pk.profit, "2:9:1530:852", "ticked: two lines, a tick off the list ignored")
eq(pk.rows[1].id, 1, "ticked: in the list's order")
eq(#C.picked(pickList, {}).rows, 0, "nothing ticked")

-- TSM group import string: the group path, then the tracked items.
eq(C.tsmImport({}), nil, "nothing tracked: no import string")
eq(C.tsmImport({ 2589 }), "group:Selo Stockpile,i:2589", "one item")
eq(C.tsmImport({ 36908, 2589, 52183 }), "group:Selo Stockpile,i:36908,i:2589,i:52183", "several items")

-- Flip lines: an item once, purchases counted from the auction house.
local lines = {}
local lotus = C.listAdd(lines, 13468, 6, 124000)
eq(#lines, 1, "add a line")
eq(lotus.bought .. lotus.sent .. lotus.toSend .. lotus.received .. lotus.posted, "00000", "a new line counts nothing")
eq(C.listAdd(lines, 13468, 9, 1), lotus, "adding again returns the line")
eq(#lines, 1, "no duplicate line")
eq(lotus.n .. "/" .. lotus.max, "6/124000", "re-adding keeps quantity and max")
C.listAdd(lines, 12363, 6, 97500)
eq(C.listBuy(lines, 99, 3, 100), nil, "a purchase of an item not listed is ignored")
local crystal = C.listFind(lines, 12363)
C.listBuy(lines, 12363, 2, 19500)
eq(crystal.bought, 2, "partial purchase")
eq(C.listDone(crystal), false, "partial: not done")
C.listBuy(lines, 12363, 4, 39000)
eq(C.listDone(crystal), true, "exact: done")
C.listBuy(lines, 12363, 2)
eq(crystal.bought, 8, "over target still counts")
eq(crystal.spent, 58500, "spent sums the prices paid, a missing price counts 0")
eq(C.paidEach(crystal), nil, "paid each: unknown once a price was not read")
eq(C.paidEach(lotus), nil, "paid each: nothing bought")
C.listBuy(lines, 13468, 4, 496000)
eq(C.paidEach(lotus), 124000, "paid each: spent over bought")

-- The flip, step by step: 1 Buy, 2 Collect, 3 Send, 4 Receive, 5 Sell, 6 done.
local picks = { { id = 1, n = 6, top = 124000, target = 198000 }, { id = 2, n = 6, top = 97500 }, { id = 3, n = 50, top = 8200 } }
local fl = { lines = {} }
local heldAtStart = { [3] = 4 }   -- the buyer already holds 4 of item 3
local function startHave(id) return heldAtStart[id] or 0 end
eq(C.flipStart(fl, {}, startHave), false, "start: nothing ticked")
eq(fl.step, nil, "start refused: no flip")
eq(C.flipStart(fl, picks, startHave), true, "start")
eq(fl.step .. ":" .. #fl.lines, "1:3", "start: step Buy, one line per tick")
eq(fl.lines[3].n .. "/" .. fl.lines[3].max, "50/8200", "start: the flip's quantity and dearest price that pays")
eq(fl.lines[3].held, 4, "start: what the bags held is kept")
eq(fl.lines[1].target, 198000, "start: the flip's target sell price is kept on the line")
eq(C.flipStart(fl, picks, startHave), false, "one flip at a time")
eq(C.flipBack(fl), false, "no step before Buy")
eq(fl.step, 1, "still buying")
eq(C.flipBuy(fl, 9, 1, 100), nil, "a purchase off the flip is ignored")
C.flipBuy(fl, 1, 6, 744000)
C.flipBuy(fl, 3, 30, 246000)
local v = C.flipView(fl, function() return 0 end)
eq(#v.open .. ":" .. #v.done, "2:1", "buy view: two still to buy, one bought")
eq(v.open[1].line.id .. "/" .. v.open[2].line.id .. "/" .. v.done[1].line.id, "2/3/1", "buy view: still to buy first, in order")
eq(v.open[2].a .. "/" .. v.open[2].b, "30/50", "buy view: bought over to buy")
eq(v.got .. "/" .. v.total, "36/62", "buy view: progress")
eq(C.flipNext(fl, startHave), true, "done buying, partly bought")
eq(fl.step .. ":" .. #fl.lines, "2:2", "collect: the line with nothing bought leaves")
eq(C.flipBuy(fl, 1, 1, 1), nil, "purchases count only at step Buy")
eq(fl.lines[1].bought, 6, "purchase after Buy not counted")

local bagsOf = { [1] = 6, [3] = 28 }
local function have(id) return bagsOf[id] or 0 end
v = C.flipView(fl, have)
eq(v.got .. "/" .. v.total, "30/36", "collect view: what came since the start, of bought")
bagsOf[3] = 3
eq(C.flipView(fl, have).got, 6, "collect view: fewer than held at the start counts none")
bagsOf[3] = 28
eq(#v.done .. ":" .. v.done[1].line.id, "1:1", "collect view: all in the bags is done")
bagsOf[1] = 9
eq(C.flipNext(fl, have), true, "next")
eq(fl.step, 3, "send step")
eq(fl.lines[1].toSend .. "/" .. fl.lines[2].toSend, "6/24", "to send: come since the start, capped at bought")
local plan = C.mailPlan(fl.lines, { [1] = { { 0, 1, 9 } }, [3] = { { 0, 2, 20 }, { 0, 3, 4 } } }, 12)
eq(#plan.list .. ":" .. plan.owed, "3:30", "send: the plan covers what is to send")
local carried = C.flipSent(fl, { { 1, 4 }, { 9, 5 }, { 1, 2 } })
eq(#carried .. ":" .. carried[1].id .. ":" .. carried[1].n, "1:1:6", "a mail sent: its flip items, summed, others left out")
eq(fl.lines[1].sent, 6, "a mail sent: what it carried counts as sent")
eq(fl.step, 3, "send: not all sent yet")
v = C.flipView(fl, have)
eq(v.open[1].a .. "/" .. v.open[1].b, "24/0", "send view: to send and sent")
C.flipSent(fl, {})
eq(fl.lines[2].sent .. ":" .. fl.step, "0:3", "an empty mail counts nothing")
C.flipSent(fl, { { 3, 24 } })
eq(fl.step, 4, "everything sent: receive step by itself")

local altBags = { [1] = 2, [3] = 0 }
local function altHave(id) return altBags[id] or 0 end
C.flipReceive(fl, altHave)
eq(fl.base[1] .. "/" .. fl.base[3], "2/0", "receive: what the alt held first is the baseline")
eq(fl.lines[1].received, 0, "receive: the alt's own stock does not count")
altBags[1], altBags[3] = 8, 10
C.flipReceive(fl, altHave)
eq(fl.lines[1].received .. "/" .. fl.lines[2].received, "6/10", "receive: over the baseline")
altBags[1] = 20
C.flipReceive(fl, altHave)
eq(fl.lines[1].received, 6, "receive: never more than sent")
altBags[3] = 4
C.flipReceive(fl, altHave)
eq(fl.lines[2].received, 10, "receive: a count that drops never lowers what was received")
eq(fl.step, 4, "receive: not all received")
altBags[3] = 24
C.flipReceive(fl, altHave)
eq(fl.step, 5, "everything received: sell step by itself")
C.flipReceive(fl, altHave)
eq(fl.step, 5, "receive does nothing past its step")

v = C.flipView(fl, have)
eq(v.open[1].a, 6, "sell view: left to sell")
eq(v.open[1].b, 124000, "sell view: paid each")
C.flipPosted(fl, 1, 6)
C.flipPosted(fl, 9, 6)
eq(fl.step, 5, "sell: a line left")
v = C.flipView(fl, have)
eq(#v.done .. ":" .. v.done[1].line.id, "1:1", "sell view: a line posted entirely is done")
eq(v.got .. "/" .. v.total, "6/30", "sell view: posted of received")
C.flipPosted(fl, 3, 20)
C.flipPosted(fl, 3, 4)
eq(fl.step, 6, "everything posted: the flip is done")
C.flipCancel(fl)
eq(tostring(fl.step) .. ":" .. #fl.lines .. ":" .. tostring(fl.base), "nil:0:nil", "cancel or new flip: nothing left")
eq(C.flipStart(fl, picks, startHave), true, "a new flip starts after")

-- Next and Back by hand, at any step, complete or not.
local none = function() return 0 end
eq(C.flipNext(fl, none), true, "next at Buy with nothing bought")
eq(fl.step .. ":" .. #fl.lines, "2:3", "nothing bought: every line stays")
eq(C.flipBack(fl), true, "back")
eq(fl.step, 1, "back to Buy")
C.flipBuy(fl, 1, 6, 744000)
C.flipBuy(fl, 3, 30, 246000)
C.flipNext(fl, startHave)
eq(C.flipNext(fl, none), true, "next at Collect with none in the bags")
eq(fl.step .. ":" .. fl.lines[1].toSend .. "/" .. fl.lines[2].toSend, "3:6/30", "none in the bags: what was bought is to send")
fl.lines[1].sent = 2
eq(C.flipNext(fl, none), true, "next at Send, partly sent (the mail failed, sent another way)")
eq(fl.step .. ":" .. fl.lines[1].sent .. "/" .. fl.lines[2].sent, "4:6/30", "next at Send: everything to send counts as sent")
eq(C.flipBack(fl), true, "back from Receive")
eq(fl.step .. ":" .. fl.lines[1].sent, "3:6", "back: the counts stay")
C.flipNext(fl, none)
fl.lines[2].received = 10
eq(C.flipNext(fl, none), true, "next at Receive, partly received")
eq(fl.step .. ":" .. fl.lines[1].received .. "/" .. fl.lines[2].received, "5:6/30", "next at Receive: everything sent is received")
eq(C.flipBack(fl), true, "back from Sell, everything received")
C.flipReceive(fl, function() return 99 end)
eq(fl.step, 4, "back: a step gone back to waits for Next, a bag change does not move it on")
eq(C.flipBack(fl) and C.flipBack(fl), true, "back to Collect, after mailing")
bagsOf[1], bagsOf[3] = 2, 4   -- mailed: gone from the bags, but 2 of item 1 came since
C.flipNext(fl, have)
eq(fl.step .. ":" .. #fl.lines .. ":" .. fl.lines[1].toSend .. "/" .. fl.lines[2].toSend, "3:2:6/30",
  "back to Collect then Next: what was mailed stays to send, no line drops")
C.flipNext(fl, none)
C.flipNext(fl, none)
eq(fl.step, 5, "next again up to Sell")
eq(C.flipNext(fl, none), true, "next at Sell")
eq(fl.step, 6, "next at Sell: the flip is done")
eq(C.flipNext(fl, none), false, "no next once done")
eq(C.flipBack(fl), true, "back from done")
eq(fl.step, 5, "back to Sell")
C.flipCancel(fl)
eq(C.flipNext(fl, none) or C.flipBack(fl), false, "no next nor back without a flip")

-- Next at Send with a line that has nothing to send: it stays at 0 and the flip goes on.
local zero = { step = 3, lines = { C.listAdd({}, 1, 5, 100), C.listAdd({}, 2, 5, 100) } }
zero.lines[1].toSend = 5
eq(C.flipNext(zero, none), true, "next at Send with a line to send 0")
eq(zero.step .. ":" .. zero.lines[1].sent .. "/" .. zero.lines[2].sent, "4:5/0", "nothing to send: nothing counted sent")

-- Add to flip: new items join at Buy, or at Collect, which goes back to Buy; refused from Send on.
local more = { { id = 1, n = 99, top = 1, target = 1, each = 1 }, { id = 4, n = 3, top = 700, target = 1500, each = 600 } }
local ad = { lines = {} }
eq(C.flipAdd(ad, more, none), 0, "add: no flip going on")
eq(#ad.lines .. ":" .. tostring(ad.step), "0:nil", "add: no flip, nothing started")
C.flipStart(ad, { { id = 1, n = 10, top = 500 }, { id = 2, n = 5, top = 300 } }, none)
eq(#C.flipNew(ad, more) .. ":" .. C.flipNew(ad, more)[1].id, "1:4", "add: an item already in the flip is left out")
eq(C.flipAdd(ad, more, function() return 2 end), 1, "add at Buy")
eq(ad.step .. ":" .. #ad.lines, "1:3", "add at Buy: the step stays")
local a4 = ad.lines[3]
eq(a4.n .. "/" .. a4.max .. "/" .. a4.target .. "/" .. a4.each .. "/" .. a4.held, "3/700/1500/600/2", "add: what Start flip gives")
eq(ad.lines[1].n .. "/" .. ad.lines[1].max .. "/" .. ad.lines[1].held, "10/500/0", "add: the line already there is untouched")
C.flipBuy(ad, 1, 10, 5000)
C.flipBuy(ad, 2, 5, 1000)
C.flipNext(ad, none)
eq(ad.step .. ":" .. #ad.lines, "2:2", "done buying: the added line with nothing bought leaves")
eq(C.flipAdd(ad, { more[1] }, none) .. ":" .. C.flipAdd(ad, {}, none) .. ":" .. ad.step, "0:0:2",
  "add at Collect, all in the flip or none ticked: the step stays")
eq(C.flipAdd(ad, more, none) .. ":" .. ad.step, "1:1", "add at Collect, an item that had left: back to Buy")
eq(ad.lines[1].bought .. "/" .. ad.lines[1].spent, "10/5000", "back to Buy: the bought counts are kept")
C.flipBuy(ad, 4, 3, 2100)
C.flipNext(ad, none)
local adBags = { [1] = 10, [2] = 5, [4] = 3 }
local function adHave(id) return adBags[id] or 0 end
C.flipNext(ad, adHave)
for step = 3, 6 do
  ad.step = step
  eq(C.flipAdd(ad, { { id = 7, n = 1, top = 1 } }, none) .. ":" .. ad.step .. ":" .. #ad.lines, "0:" .. step .. ":3", "add: refused past Collect")
end

-- Back from Send to Collect with part of it mailed, an item added: what was mailed and what is left both stay to send.
ad.step = 3
C.flipSent(ad, { { 1, 4 } })
C.flipBack(ad)
eq(C.flipAdd(ad, { { id = 5, n = 2, top = 100 } }, none) .. ":" .. ad.step .. ":" .. tostring(ad.back), "1:1:nil", "add after Back from Send")
C.flipBuy(ad, 5, 2, 200)
C.flipNext(ad, adHave)
adBags[1], adBags[5] = 6, 2
C.flipNext(ad, adHave)
eq(ad.lines[1].toSend .. "/" .. ad.lines[1].sent .. "/" .. ad.lines[4].toSend, "10/4/2", "partly mailed: the rest in the bags still goes")

-- Added once the alt has seen Receive: its own stock of the new item does not count as received.
ad.step, ad.base = 2, { [1] = 0, [2] = 0, [4] = 0, [6] = 1 }
C.flipAdd(ad, { { id = 6, n = 2, top = 100 } }, none)
eq(ad.base[6], nil, "add: an item that had left takes a new baseline")
ad.lines[5].bought, ad.lines[5].sent, ad.step = 2, 2, 4
C.flipReceive(ad, function(id) return id == 6 and 20 or 0 end)
eq(ad.base[6] .. ":" .. ad.lines[5].received, "20:0", "receive: an added item's baseline is taken on its own")
C.flipReceive(ad, function(id) return id == 6 and 22 or 0 end)
eq(ad.lines[5].received, 2, "receive: an added item over its baseline")

-- Next at Collect on the alt: its bags hold what it received, so nothing is counted again.
local onAlt = { step = 2, lines = { C.listAdd({}, 1, 10, 100), C.listAdd({}, 2, 3, 100) } }
local oa = onAlt.lines[1]
oa.bought, oa.toSend, oa.sent, oa.received, onAlt.lines[2].bought = 10, 6, 6, 6, 3
C.flipNext(onAlt, function(id) return id == 1 and 6 or 0 end, true)
eq(oa.toSend .. "/" .. onAlt.lines[2].toSend .. ":" .. #onAlt.lines, "6/3:2",
  "next at Collect on the alt: what was to send stays, a line never counted sends what was bought")

-- Added on the alt: no baseline, taken at the buyer's bags before anything is bought, once.
local far = { lines = {} }
C.flipStart(far, { { id = 1, n = 5, top = 100 } }, function() return nil end)
eq(far.lines[1].held, nil, "held: unset when started or added on the alt")
C.flipHeld(far, function() return 7 end)
C.flipHeld(far, function() return 9 end)
eq(far.lines[1].held, 7, "held: the buyer's bags at the first look, once")
far.lines[1].held, far.lines[1].bought = nil, 2
C.flipHeld(far, function() return 9 end)
eq(far.lines[1].held, nil, "held: never taken once some is bought")

-- A flip saved before the To buy fix: what was bought is the quantity, never less.
local old = { lines = { C.listAdd({}, 1, 1, 100), C.listAdd({}, 2, 40, 100) } }
old.lines[1].bought, old.lines[2].bought = 200, 3
C.keepBought(old)
eq(old.lines[1].n .. "/" .. old.lines[2].n, "200/40", "saved flip: 200 bought of 1 reads 200 / 200; a bigger quantity stays")

-- Sell: what the price brings after the cut and the profit.
local worth, profit = C.recap(30, 14979, 8000)
near(worth, 426902, "worth after the 5% cut")
near(profit, 186902, "profit on what was paid")
worth, profit = C.recap(6, 96999, 96000)
near(profit, -23106, "under what was paid: a loss")
eq(select(2, C.recap(1, 100, nil)), nil, "no paid each: no profit")

-- The ticket's Powerful Mojo: bought 5490 at Blackwater, 5495 at home: under the minimum profit after the cut, no flip.
local mojo = C.flips({ [5] = { 5490, 40, { { 5490, 40 } } } }, { [5] = { 5495, 100 } }, { sold = 1, pct = 10, gold = G },
  function() return 5500, 50 end)
eq(#mojo.list .. ":" .. mojo.low, "0:1", "a buy price that only breaks even before the cut is never advised")
mojo = C.flips({ [5] = { 5490, 40, { { 5490, 40 } } } }, { [5] = { 5495, 100 } }, { sold = 1, pct = 0, gold = 0 },
  function() return 5500, 50 end)
eq(#mojo.list, 0, "with no minimum profit, a sale that loses the cut is still no flip")

-- How many to sell: a day of sales times a share set by the sale rate.
for _, c in ipairs({ { 0.5, 100 }, { 0.499, 75 }, { 0.3, 75 }, { 0.299, 50 }, { 0.15, 50 }, { 0.149, 25 }, { 0.05, 25 },
  { 0.049, 10 }, { 0, 10 } }) do
  eq(C.sellAdvice(100, c[1], 1000), c[2], "sell advice: the share at rate " .. c[1])
end
eq(C.sellAdvice(100, nil, 1000), 50, "sell advice: sale rate unknown, half")
eq(C.sellAdvice(nil, 0.5, 100), nil, "sell advice: sold per day unknown, none")
eq(C.sellAdvice(25, 0.01, 100) .. ":" .. C.sellAdvice(24, 0.01, 100), "3:2", "sell advice: to the nearest, half up")
eq(C.sellAdvice(0.2, 0.01, 100) .. ":" .. C.sellAdvice(0, 0.5, 100), "1:1", "sell advice: at least 1")
eq(C.sellAdvice(100, 0.5, 12), 12, "sell advice: never more than what is left")

-- Advised resale: the higher of the flip's target and the lowest price that makes the minimum profit after the cut.
eq(C.advisedSell(5800, 5490, 10), 6357, "break-even after the cut plus 10%, over the target")
eq(C.advisedSell(7000, 5490, 10), 7000, "the target when it pays more")
eq(C.advisedSell(nil, 5490, 10), 6357, "no target kept (older flip): break-even plus the rule")
eq(C.advisedSell(7000, nil, 10), 7000, "no paid each: the target")
eq(C.advisedSell(nil, nil, 10), nil, "neither: no advice")
eq(C.advisedSell(nil, 9500, 0), 10001, "0%: strictly over break-even after the cut")
local adv = C.advisedSell(nil, 5490, 10)
eq((adv * C.CUT - 5490) * 100 >= 10 * 5490, true, "the advised price meets the minimum profit rule after the cut")

-- Add to Goods: the line leaves the flip, the rest of the step goes on.
local tg = { step = 5, lines = { { id = 1, received = 40, posted = 10 }, { id = 2, received = 5, posted = 5 } } }
local gone = C.flipToGoods(tg, 1)
eq(gone.id .. ":" .. #tg.lines, "1:1", "the line leaves the flip")
eq(tg.step, 6, "every line left posted: the flip is done")
tg = { step = 5, back = 5, lines = { { id = 1, received = 4, posted = 0 } } }
C.flipToGoods(tg, 1)
eq(#tg.lines .. ":" .. tg.step, "0:5", "gone back to Sell: waits for Next")
eq(C.flipToGoods({ step = 5, lines = {} }, 1), nil, "an item off the flip: nothing")
eq(C.flipToGoods({ step = 4, lines = { { id = 1, received = 4, posted = 0 } } }, 1), nil, "only at the Sell step")

-- The Goods entry it fills: sell over the advised price, buy under the paid each when its own does not fit, held as target.
local ge = {}
C.goodsFromFlip(ge, 6357, 5490, 30)
eq(ge.sellOver .. "/" .. ge.buyUnder .. "/" .. ge.target .. "/" .. ge.paid, "6357/5490/30/5490", "a new entry")
eq(C.bandError(ge.buyUnder, ge.sellOver, ge.target), nil, "its prices can be saved")
ge = { buyUnder = 5000, sellOver = 9000, target = 100 }
C.goodsFromFlip(ge, 6357, 5490, 30)
eq(ge.sellOver .. "/" .. ge.buyUnder .. "/" .. ge.target, "6357/5000/100", "a tracked item keeps its buy price and target")
ge = { buyUnder = 6400, sellOver = 9000 }
C.goodsFromFlip(ge, 6357, 5490, 30)
eq(ge.buyUnder .. "/" .. ge.target, "5490/30", "a buy price over the new sell price takes the paid each")
ge = {}
C.goodsFromFlip(ge, 7000, nil, 30)
eq(ge.sellOver .. ":" .. tostring(ge.buyUnder), "7000:nil", "no paid each: the sell price alone (Set prices)")
ge = { buyUnder = 8000, sellOver = 9000, target = 5, paid = 4000 }
C.goodsFromFlip(ge, 7000, nil, 30)
eq(tostring(ge.buyUnder) .. "/" .. ge.paid, "nil/4000", "no paid each: a Buy under over the new Sell over is cleared, the older paid each kept")
eq(C.bandError(6700, 7000, 5), "badCut", "a Buy under that no longer pays back after the cut ...")
ge = { buyUnder = 6700, target = 5 }
C.goodsFromFlip(ge, 7000, 5490, 30)
eq(ge.buyUnder, 5490, "... is replaced by the paid each")

-- Receive left for Sell: what was received is tracked on Goods, and stays in the flip.
local function num(n) return n and string.format("%d", math.floor(n)) or "nil" end
local function entry(e) return table.concat({ num(e.sellOver), num(e.buyUnder), num(e.target), num(e.paid) }, "/") end
local goods = { { id = 2, buyUnder = 100, sellOver = 900, target = 7, paid = 50 } }
local function bags(n) return function() return n end end
local rf = { lines = {} }
C.flipStart(rf, { { id = 1, n = 10, top = 6000, target = 5800 }, { id = 2, n = 5, top = 400, target = 600 }, { id = 3, n = 4, top = 10 } }, bags(0))
C.flipBuy(rf, 1, 10, 54900)
C.flipBuy(rf, 2, 5, 1000)
C.flipBuy(rf, 3, 4, 40)
C.flipNext(rf, bags(99))
C.flipNext(rf, bags(99))
C.flipSent(rf, { { 1, 10 }, { 2, 5 }, { 3, 4 } })
C.flipReceive(rf, bags(0))
C.flipReceive(rf, function(id) return ({ 10, 5, 0 })[id] end)
eq(rf.step, 4, "goods: item 3 not received yet, still at Receive")
C.listFind(rf.lines, 3).sent = 0   -- nothing of it on its way: 0 received, the step completes without it
C.flipReceive(rf, bags(0))
eq(rf.step, 5, "goods: everything sent is received")
eq(table.concat(C.flipReceived(rf, goods, 10), ","), "1", "goods: only the item not tracked is added, one with 0 received is not")
eq(#goods .. ":" .. entry(goods[2]), "2:6357/5490/10/5490", "goods: sell over the advised price, buy under the paid each, target what was received")
eq(entry(goods[1]), "900/100/7/200", "goods: a tracked item keeps its prices and target, its paid each alone follows")
eq(#rf.lines .. ":" .. C.listFind(rf.lines, 1).received .. ":" .. C.listFind(rf.lines, 1).posted, "3:10:0", "goods: the lines stay to sell")

-- Back then Next: nothing twice, what was edited meanwhile kept; an item received since is added.
goods[2].sellOver, goods[2].buyUnder, goods[2].target = 9999, 1, 2
C.flipBack(rf)
C.listFind(rf.lines, 3).sent = 4
C.flipNext(rf, bags(0))
eq(rf.step .. ":" .. table.concat(C.flipReceived(rf, goods, 10), ","), "5:3", "goods: Next again adds only what came since")
eq(#goods .. ":" .. entry(goods[2]), "3:9999/1/2/5490", "goods: edited prices and target stay")
eq(entry(goods[3]), "12/10/4/10", "goods: no target kept, break-even plus the rule")

-- Stopped tracking during the flip, before or after Receive: never brought back, unless tracked again by hand.
C.flipUntrack(rf, 1)
table.remove(goods, 2)
C.flipBack(rf)
C.flipNext(rf, bags(0))
eq(#C.flipReceived(rf, goods, 10) .. ":" .. #goods, "0:2", "goods: an item removed during the flip stays out")
C.flipBack(rf); C.flipBack(rf); C.flipBack(rf); C.flipBack(rf)
C.flipUntrack(rf, 4)   -- removed at Buy, before its line joins the flip
C.flipAdd(rf, { { id = 4, n = 1, top = 10 }, { id = 5, n = 2, top = 10, target = 50 } }, bags(0))
C.flipBuy(rf, 4, 1, 10)
C.flipBuy(rf, 5, 2)
for _ = 1, 4 do C.flipNext(rf, bags(0)) end
eq(rf.step .. ":" .. table.concat(C.flipReceived(rf, goods, 10), ","), "5:5", "goods: an item added to the flip midway is added, one removed before Receive is not")
eq(entry(goods[3]), "50/nil/2/nil", "goods: paid each unknown, the target alone sets Sell over")
goods[#goods + 1] = { id = 1, paid = 1 }
eq(#C.flipReceived(rf, goods, 10) .. ":" .. entry(goods[4]), "0:nil/nil/nil/5490", "goods: tracked again by hand, only its paid each is kept")

-- The manual Add to Goods after it: as today, the line leaves, the prices are set again, the target stays.
local left = C.flipToGoods(rf, 5)
C.goodsFromFlip(goods[3], 60, nil, left.received)
eq(tostring((C.listFind(rf.lines, 5))) .. ":" .. entry(goods[3]), "nil:60/nil/2/nil", "goods: Add to Goods still takes the item out")

-- No advised price: tracked without Sell over. A paid each unknown never clears the one kept. A new flip forgets removals.
local none2 = { step = 5, lines = { { id = 7, received = 3, posted = 0, bought = 3, spent = 0, unknown = true }, { id = 8, received = 1, posted = 0, bought = 1, spent = 0, unknown = true } } }
goods = { { id = 8, paid = 40 } }
eq(#C.flipReceived(none2, goods, 10) .. ":" .. entry(goods[2]) .. ":" .. goods[1].paid, "1:nil/nil/3/nil:40", "goods: no advised price, tracked without prices")
C.flipUntrack(none2, 7)
C.flipCancel(none2)
eq(none2.untracked, nil, "goods: the next flip adds it again")
C.flipUntrack(none2, 7)
eq(none2.untracked, nil, "goods: removed with no flip going on, nothing to remember")

-- Mail plan: owed = to send - sent, from the bags, whole stacks first in bag order, the rest split, 12 a mail.
local mail = { C.listAdd({}, 1, 6, 1), C.listAdd({}, 2, 6, 1), C.listAdd({}, 3, 6, 1) }
mail[1].toSend, mail[2].toSend, mail[3].toSend = 6, 7, 0
local bags = { [1] = { { 0, 1, 4 }, { 0, 2, 20 } }, [2] = { { 1, 1, 7 } }, [3] = { { 1, 2, 5 } } }
local plan = C.mailPlan(mail, bags, 12)
eq(#plan.list, 3, "mail: three attachments")
eq(plan.mails, 1, "mail: one mail")
local a, b, c = plan.list[1], plan.list[2], plan.list[3]
eq(a.id .. ":" .. a.count .. ":" .. tostring(a.split), "1:4:false", "mail: a whole stack first")
eq(b.id .. ":" .. b.count .. ":" .. tostring(b.split) .. ":" .. b.slot, "1:2:true:2", "mail: the rest split from the next stack")
eq(c.id .. ":" .. c.count .. ":" .. tostring(c.split), "2:7:false", "mail: over target sends what was bought")
local fit = C.mailPlan({ mail[1] }, { [1] = { { 0, 1, 20 }, { 0, 2, 6 } } }, 12)
eq(#fit.list .. ":" .. fit.list[1].slot .. ":" .. tostring(fit.list[1].split), "1:2:false", "mail: a stack that fits beats a split")
mail[1].sent = 6
eq(#C.mailPlan(mail, bags, 12).list, 1, "mail: what was sent is not sent again")
mail[1].sent = 4
local short = C.mailPlan(mail, { [1] = { { 0, 1, 1 } } }, 12)
eq(#short.list .. ":" .. short.list[1].count .. ":" .. short.owed, "1:1:9", "mail: capped by the bags, owed counts all")
mail[2].sent = 7
eq(#C.mailPlan(mail, bags, 12).list .. ":" .. C.mailPlan(mail, bags, 12).owed, "1:2", "mail: owed left")
mail[1].sent, mail[2].sent = 6, 7
eq(C.mailPlan(mail, bags, 12).owed, 0, "mail: nothing owed")
local exact = C.mailPlan({ { id = 1, toSend = 15, sent = 0 } }, { [1] = { { 0, 1, 5 }, { 0, 2, 15 } } }, 12).list
eq(#exact .. ":" .. exact[1].slot .. ":" .. exact[1].count .. ":" .. tostring(exact[1].split), "1:2:15:false",
  "mail: a stack of exactly what is to send goes first, whole, no split")
local after = C.mailPlan({ { id = 1, toSend = 15, sent = 0 } }, { [1] = { { 0, 1, 20 } } }, 12).list
eq(#after .. ":" .. after[1].count .. ":" .. tostring(after[1].split), "1:15:true", "mail: 15 of a stack of 20, one split")
local many = { C.listAdd({}, 5, 30, 1) }
many[1].toSend = 30
local ones = {}
for i = 1, 30 do ones[i] = { 0, i, 1 } end
local big = C.mailPlan(many, { [5] = ones }, 12)
eq(#big.list .. ":" .. big.mails, "12:3", "mail: 12 attachments a mail, one click per mail")
many[1].toSend = 12
local twelve = C.mailPlan(many, { [5] = ones }, 12)
eq(#twelve.list .. ":" .. twelve.mails, "12:1", "mail: exactly 12 attachments, one mail")
many[1].toSend = 13
local thirteen = C.mailPlan(many, { [5] = ones }, 12)
eq(#thirteen.list .. ":" .. thirteen.mails, "12:2", "mail: 13 attachments, two mails")

-- Batch size typed on a sell card: a whole number from 1.
eq(C.batchQty("200"), 200, "batch typed")
eq(C.batchQty("1"), 1, "batch of one")
eq(C.batchQty("0"), nil, "zero does not read")
eq(C.batchQty("-2"), nil, "negative does not read")
eq(C.batchQty("2.5"), nil, "not whole")
eq(C.batchQty(""), nil, "empty")
eq(C.batchQty("abc"), nil, "garbage")
eq(C.batchQty(nil), nil, "nil")

-- Batch size: saved, else about a day of sales, at least 20, at most held.
eq(C.batchSize(nil, 213.6, 1000), 214, "a day of sales, rounded")
eq(C.batchSize(nil, 4.2, 1000), 20, "at least 20")
eq(C.batchSize(nil, nil, 1000), 20, "no sales data: 20")
eq(C.batchSize(nil, 213.6, 150), 150, "at most held")
eq(C.batchSize(nil, 4.2, 12), 12, "held under 20")
eq(C.batchSize(nil, 50, 0), 0, "nothing held")
eq(C.batchSize(300, 213.6, 150), 300, "saved batch wins")

-- Sell batches: one batch listed at a time, topped up from the bags.
local function sell(t)
  t.held, t.price, t.buyUnder, t.sellOver = t.held or 1000, 141000, 110000, 135000
  return row(t)
end
r = sell({ bags = 1000, sold = 200, listed = 0 })
eq(r.batch, 200, "batch on the row")
eq(r.post, 200, "nothing listed: a whole batch")
eq(r.n, 1000, "the sell signal still counts everything not posted")
eq(sell({ bags = 1000, sold = 200, listed = 150 }).post, 50, "fewer than a batch listed: top it up")
eq(sell({ bags = 1000, sold = 200, listed = 200 }).post, 0, "a batch listed: nothing due")
eq(sell({ bags = 1000, sold = 200, listed = 260 }).post, 0, "more than a batch listed: nothing due")
eq(sell({ bags = 30, sold = 200, listed = 0 }).post, 30, "bags under the batch: what the bags hold")
eq(sell({ bags = 0, sold = 200, listed = 0 }).post, 0, "empty bags: nothing due")
eq(sell({ bags = 1000, sold = 200 }).post, 200, "listed unknown: a whole batch")
eq(sell({ bags = 1000, sold = 200 }).listed, nil, "listed unknown stays unknown")
eq(sell({ bags = 1000, sold = 200, batch = 500, listed = 100 }).post, 400, "saved batch")

-- Own auctions still listed, by item; sold ones left out.
local own = C.owned({ { itemKey = { itemID = 7 }, quantity = 150, status = 0 },
  { itemKey = { itemID = 7 }, quantity = 50, status = 0 }, { itemKey = { itemID = 7 }, quantity = 40, status = 1 },
  { itemKey = { itemID = 9 }, status = 0 }, { quantity = 3, status = 0 } })
eq(own[7], 200, "listed summed, sold left out")
eq(own[9], 1, "an auction without quantity counts one")
eq(next(C.owned({})), nil, "no auction")

-- Listed now: the last read plus the posts not yet old enough to trust a read with.
local read = { [7] = 100 }
local pending = { { id = 7, n = 200, at = 10 }, { id = 9, n = 20, at = 13 } }
local now = C.listedNow(read, pending, 12)
eq(now[7], 300, "a fresh post adds to the read, whatever other reads came")
eq(now[9], 20, "a post of an item not read yet")
eq(read[7], 100, "the read is not changed")
now = C.listedNow(read, pending, 10 + C.PENDING_FOR)
eq(now[7], 100, "an old post: the read is trusted")
eq(#pending, 1, "the old post leaves pending")
eq(now[9], 20, "a younger post stays")
eq(next(C.listedNow({}, {}, 0)), nil, "nothing read, nothing posted")

-- Next action: the first sell deal with a batch due, else the first still listed, else none.
local due = sell({ bags = 500, sold = 200, listed = 0 })
local full = sell({ bags = 500, sold = 200, listed = 200 })
local bank = sell({ bags = 0, sold = 200, listed = 0 })
eq(C.nextBatch({ full, bank, due }).post, due, "skips the listed and the empty bags")
eq(C.nextBatch({ due, full }).post, due, "first due in order")
eq(C.nextBatch({ bank, full }).wait, full, "nothing due: the batch still listed")
eq(C.nextBatch({ bank }), nil, "nothing in the bags")
eq(C.nextBatch({}), nil, "no sell deal")

-- When to come back: the listed at the day's pace, 1 to 24 hours.
eq(C.comeBack(200, 200), 24, "a day of sales listed")
eq(C.comeBack(50, 200), 6, "a quarter of a day")
eq(C.comeBack(1, 1000), 1, "at least an hour")
eq(C.comeBack(900, 200), 24, "at most a day")
eq(C.comeBack(200, nil), nil, "no pace")
eq(C.comeBack(200, 0), nil, "zero pace")

-- Rescan: the last scan's ids in order; each search refreshes its item or drops it.
local last = { [30] = { 500, 2 }, [10] = { 100, 1 }, [20] = { 200, 4 } }
eq(table.concat(C.rescanIds(last), " "), "10 20 30", "rescan ids in order")
eq(#C.rescanIds({}), 0, "no scan: nothing to rescan")
local fresh = { [5] = { 1, 1 } }
local rows = { { itemKey = { itemID = 10 }, minPrice = 90, totalQuantity = 3 },
  { itemKey = { itemID = 31 }, minPrice = 50, totalQuantity = 1 } }
eq(C.rescanMerge(fresh, { 10, 20, 30 }, rows), 1, "one of the batch still listed")
eq(fresh[10][1], 90, "new lowest buyout")
eq(fresh[10][2], 3, "new quantity listed")
eq(fresh[20], nil, "no longer listed: dropped out")
eq(fresh[30], nil, "another item's row is not this one")
eq(fresh[31], nil, "a row outside the batch is not taken")
eq(fresh[5][1], 1, "an earlier batch's item stays")
eq(C.rescanMerge(fresh, { 40 }, {}), 0, "empty answer: none listed")

-- Post confirmation: whole copper, every undercut 1 copper under the live lowest when the planned price is above it, a
-- second click when the item's scan is old and the live search failed.
eq(C.unitPrice(7049), 7049, "unit price: copper kept")
eq(C.unitPrice(42.6), 42, "unit price: whole copper")
eq(C.unitPrice(0), 1, "unit price: at least 1c")
eq(C.undercut(7500), 7499, "undercut 75s 00c: 74s 99c, never a silver down")
eq(C.undercut(6598), 6597, "undercut 65s 98c: 65s 97c")
eq(C.undercut(1), 1, "undercut 1c: 1c is the floor")
eq(plain(C.underText(9000, 7500)), "Your price 90s 00c was above the live lowest 75s 00c: 74s 99c proposed instead.",
  "the red line names the live lowest and the price proposed")
local p, under, stale = C.postCheck(9000, true, 7500, 3600)
eq(p, 7499, "planned above the live lowest: 1 copper under proposed")
eq(under, true, "planned above the live lowest: flagged")
eq(stale, false, "searched: never stale, whatever the scan age")
p, under = C.postCheck(6000, true, 6598, nil)
eq(p, 6000, "planned under the live lowest: kept")
eq(under, false, "planned under the live lowest: not flagged")
p, under = C.postCheck(6598, true, 6598, nil)
eq(p, 6598, "planned at the live lowest: kept")
eq(under, false, "planned at the live lowest: not flagged")
p, under, stale = C.postCheck(7000, true, nil, nil)
eq(p, 7000, "none listed by others: planned kept")
eq(under or stale, false, "none listed by others: no flag")
p, under, stale = C.postCheck(7000, false, nil, 900)
eq(p .. tostring(under) .. tostring(stale), "7000falsefalse", "search failed, scan 15 min old: one click")
eq(select(3, C.postCheck(7000, false, nil, 901)), true, "search failed, scan over 15 min old: two clicks")
eq(select(3, C.postCheck(7000, false, nil, nil)), true, "search failed, no scan of the item: two clicks")
eq(C.freshLowest({ 6598, 12, {}, 1000 }, 1000 + 899), 6598, "a live lowest read under 15 min ago stands")
eq(C.freshLowest({ 6598, 12, {}, 1000 }, 1000 + 900), nil, "15 min old: no longer live")
eq(C.freshLowest({ 6598, 12 }, 1000), nil, "a scan's lowest is not a live one")
eq(C.freshLowest(nil, 1000), nil, "no scan of the item")

-- Price now's lowest buyout and its source: the faction house's scan while it is newer than TSM's data, else TSM's.
do
  local T, H = 1000000, 3600
  -- what Deals reads of item 5 at T, TSM's lowest 27497: loaded is when the UI loaded, with TSM's data
  local function lowest(scan, loaded)
    local l, source = C.currentLowest(scan, 5, T, loaded, 27497)
    return tostring(l) .. " " .. tostring(source)
  end
  local function scan(ago, it) return { time = T - ago, full = T - ago, count = 1, items = { [5] = it } } end
  eq(lowest(scan(180, { 101650, 11 }), T - H), "101650 srcScan",
    "regression: a scan 3 min ago wins over TSM's hour-old min buyout")
  eq(lowest(nil, T - H), "27497 srcTsmMin", "no scan of this house: TSM's")
  eq(lowest(scan(H / 2 - 1, { 101650, 11 }), T), "101650 srcScan", "scan under 30 min old, before the last /reload: kept")
  eq(lowest(scan(H / 2, { 101650, 11 }), T), "27497 srcTsmMin", "scan 30 min old, before the last /reload: TSM's")
  eq(lowest(scan(5 * H, { 101650, 11 }), T - 6 * H), "101650 srcScan",
    "scan 5 h old made since TSM's data was loaded: still the newer one")
  eq(lowest(scan(5 * H, { 101650, 11 }), T - 5 * H), "101650 srcScan", "scan made the second the UI loaded: the scan's")
  eq(lowest(scan(180), T - H), "nil srcScan", "not listed in a fresh scan: no lowest, never TSM's stale one")
  eq(lowest(scan(5 * H), T), "27497 srcTsmMin", "not listed in an old scan: TSM's")
  eq(lowest(scan(5 * H, { 99000, 3, {}, T - 60 }), T), "99000 srcLive", "read live since an old scan: the live one")
  eq(lowest(scan(5 * H, { 99000, 3, {}, T - H }), T), "27497 srcTsmMin", "read live an hour ago, before the /reload: TSM's")
  eq(lowest(scan(5 * H, { 99000, 3, {}, T - H }), T - 2 * H), "99000 srcScan", "read live since the /reload: kept, no longer called live")
  eq(lowest(scan(5 * H, { 99000, 3, {}, T - 3 * H }), T), "27497 srcTsmMin", "read live 3 h ago, before the /reload: TSM's")
  eq(C.currentLowest(nil, 5, T, T), nil, "no scan nor TSM price: none")

  -- A rescan searches the last scan's items only: what it did not search is judged on the whole scan.
  local function rescan(full, gone) return { time = T - 60, full = full, gone = gone, count = 1, items = {} } end
  eq(lowest(rescan(T - 3 * H), T - 300), "27497 srcTsmMin", "absent from an old whole scan, so not searched since: TSM's")
  eq(lowest(rescan(T - 3 * H, { [5] = T - 60 }), T - 300), "nil srcScan", "found gone by the rescan: not listed")
  eq(lowest(rescan(T - 3 * H, { [5] = T - 2 * H }), T - 300), "27497 srcTsmMin", "found gone before the /reload: TSM's")
  eq(lowest(rescan(T - 900, { [5] = 0 }), T - H), "27497 srcTsmMin", "gear a rescan drops, maybe listed as variants: TSM's")
  eq(lowest(rescan(T - 900), T - H), "nil srcScan", "absent from a fresh whole scan, then rescanned: not listed")
  eq(lowest(rescan(nil), T - H), "27497 srcTsmMin", "a scan saved before whole scans were dated: TSM's")
  local gear = function(id) return id == 7 end
  local gone = C.rescanGone({ items = { [5] = { 1, 1 }, [6] = { 2, 1 }, [7] = { 3, 1 } }, gone = { [4] = 100, [5] = 100 } },
    { [6] = { 2, 1 } }, 500, gear)
  eq(gone[5] .. " " .. tostring(gone[6]) .. " " .. gone[7] .. " " .. gone[4], "500 nil 0 100",
    "rescan: gone now, still listed, gear unknown, gone earlier kept")
  eq(next(C.rescanGone({ items = {} }, {}, 500, gear)), nil, "first rescan of an empty scan: none gone")
end
-- Market indicator: the current price against the usual one, and the days to sell (qty + listed ahead) at sold per day.
local function mk(cur, sold, rate, qty, ahead) return C.market(cur, 1000, sold, rate, qty, ahead) end
eq(mk(1200, 10, 0.5, 5, 3).kind, "hot", "20% above, under a day: hot")
near(mk(1200, 10, 0.5, 5, 3).gap * 100, 20, "gap of the usual price")
near(mk(1200, 10, 0.5, 5, 3).days * 10, 8, "days: 8 at 10 a day")
eq(mk(1150, 10, 0.5, 10, 0).kind, "hot", "15% and 1 day exactly: hot")
eq(mk(1140, 10, 0.5, 5, 0).kind, "good", "under 15% above: good")
eq(mk(1200, 10, 0.5, 30, 0).kind, "good", "3 days exactly: good")
eq(mk(1200, 10, 0.5, 31, 0).kind, "slow", "over 3 days: slow")
eq(mk(1200, 10, 0.5, 25, 6).kind, "slow", "the listings ahead count")
eq(mk(1200, 0, 0.5, 5, 0).kind, "slow", "nothing sold: slow")
eq(mk(1200, 0, 0.5, 5, 0).days, nil, "nothing sold: no days")
eq(mk(1200, nil, nil, 5, 0).kind, "slow", "no sales data: slow")
eq(mk(1600, 10, 0.05, 1, 0).kind, "trap", "60% above, rate under 0.1: trap")
eq(mk(1600, 0.5, 0.5, 1, 0).kind, "trap", "60% above, under 1 a day: trap")
eq(mk(1600, 0.5, nil, 1, 0).kind, "trap", "no rate: judged on sold per day")
eq(mk(1600, 10, 0.5, 1, 0).kind, "hot", "60% above but sells: hot")
eq(mk(1500, 10, 0.05, 1, 0).kind, "hot", "50% exactly: no trap")
eq(mk(900, 10, 0.5, 1, 0).kind, "cheap", "below usual: cheap")
eq(mk(950, 10, 0.5, 1, 0).kind, "cheap", "5% under: cheap")
eq(mk(960, 10, 0.5, 1, 0).kind, "normal", "4% under: normal")
eq(mk(1040, 10, 0.5, 1, 0).kind, "normal", "4% above: normal")
eq(mk(1050, 10, 0.5, 1, 0).kind, "good", "5% above: good")
eq(C.market(nil, 1000, 10, 0.5, 1, 0), nil, "no current price: no indicator")
eq(C.market(1000, nil, 10, 0.5, 1, 0), nil, "no usual price: no indicator")
eq(C.ahead(nil, 120), 0, "no depth: nothing counted ahead")
eq(C.ahead({ { 100, 3 }, { 120, 5 }, { 150, 2 } }, 120), 8, "listed at or under the price")

-- Deals: no sell on a trap, one batch on a slow market, unchanged otherwise.
r = row({ held = 100, bags = 18, price = 141000, paid = 104000, buyUnder = 110000, sellOver = 135000,
  current = 141000, usual = 120000, sold = 4, rate = 0.3, ahead = 0 })
eq(r.indicator.kind, "slow", "row: slow market")
eq(r.signal, "sell", "slow: still a sell")
eq(r.n, 20, "slow: one batch (at least 20)")
eq(r.post, 18, "slow: post the batch from the bags")
near(r.gain, 20 * 29950, "slow: gain on the batch")
near(r.worthN, 20 * 133950, "slow: worth of the batch")
r = row({ held = 100, bags = 18, price = 141000, buyUnder = 110000, sellOver = 135000,
  current = 141000, usual = 90000, sold = 0.5, rate = 0.3, ahead = 0 })
eq(r.indicator.kind, "trap", "row: trap")
eq(r.signal, "wait", "trap: no sell")
eq(r.near, nil, "trap: not almost there")
r = row({ held = 100, bags = 18, price = 141000, buyUnder = 110000, sellOver = 135000,
  current = 141000, usual = 120000, sold = 200, rate = 0.5, ahead = 0 })
eq(r.indicator.kind, "hot", "row: hot")
eq(r.n, 100, "hot: sell everything")
eq(row({ held = 5, price = 141000, buyUnder = 110000, sellOver = 135000 }).indicator, nil, "no market data: no indicator")
r = row({ held = 5, price = 141000, current = 141000, usual = 120000, sold = 200, rate = 0.5 })
eq(r.signal, "set", "no bands: set prices")
eq(r.indicator.kind, "hot", "no bands: the indicator still shows")
r = row({ held = 5, current = 141000, usual = 120000, sold = 200, rate = 0.5 })
eq(r.signal, "none", "no price now")
eq(r.indicator.kind, "hot", "no price now: the indicator from the scan still shows")

-- Flips carry the indicator: home lowest against the usual price, the quantity to buy plus the home listings ahead.
fl = C.flips({ [7] = one(100, 10) }, { [7] = one(1000, 1) }, rules, function() return 800, 5, 0.3 end)
eq(fl.list[1].indicator.kind, "good", "flip: 25% above, 2.2 days")
near(fl.list[1].indicator.days * 10, 22, "flip: 10 to sell plus 1 listed, at 5 a day")
eq(fl.list[1].kind, "good", "flip indicator: 2.2 days, good")
eq(fl.list[1].rate, 0.3, "flip carries the sale rate for its Sold / day column")
fl = C.flips({ [7] = one(100, 10) }, { [7] = { 1000, 6 } }, rules, function() return 800, 5, 0.3 end)
near(fl.list[1].indicator.days * 10, 32, "flip days: 6 listed at home plus 10 to buy, at 5 a day")
eq(fl.list[1].kind, "slow", "flip indicator: over 3 days, slow")

-- After the price depth search at step Buy: lines still to buy take the flip's quantity and dearest price that pays.
local sized = { C.listAdd({}, 1, 1, 100), C.listAdd({}, 2, 4, 100), C.listAdd({}, 3, 4, 100), C.listAdd({}, 4, 3, 100),
  C.listAdd({}, 5, 20, 100) }
sized[2].bought = 1
sized[4].bought = 3
local a, b = C.listResize(sized, { { id = 1, n = 12, top = 150, days = 30 }, { id = 2, n = 5, top = 120, days = 30 },
  { id = 4, n = 9, top = 1, days = 30 }, { id = 5, n = 1, top = 90, blind = true, days = 30 } })
eq(a, 2, "two lines sized")
eq(b, 1, "one no longer pays")
eq(sized[1].n, 12, "quantity from the depth")
eq(sized[1].max, 150, "most each: the dearest listing that pays")
eq(sized[2].n, 6, "partly bought: the flip's quantity on top of what is bought")
eq(sized[3].n, 0, "regression: no longer a flip: stops at what is bought (none), no phantom quantity left to buy")
eq(sized[3].max, 100, "no longer a flip: keeps its max")
eq(sized[4].n, 3, "a bought line is left as it is")
eq(sized[5].n, 20, "no depth read (search timed out): the typed quantity stays")
eq(sized[1].each, nil, "resize without a profit each leaves none")
C.listResize(sized, { { id = 1, n = 14, top = 160, each = 700, days = 30 } })
eq(sized[1].each, 700, "resize: the flip's profit each follows")
-- Regression (report: 1000 to buy when only 100 were listed): a blind line of 1000, 100 bought at the lowest; the depth
-- read then finds nothing left that pays: the line stops at 100, done.
local blindLine = C.listAdd({}, 6, 1000, 500)
blindLine.bought = 100
eq(select(2, C.listResize({ blindLine }, {})), 1, "regression: counted as no longer paying")
eq(blindLine.n, 100, "regression: stops at the 100 bought, not 100 of 1000")
eq(C.listDone(blindLine), true, "regression: the line is done")
-- Regression: 60 bought, the depth still finds 80 that pay, the flip's days of sales are 100: 40 more, not 80.
local capped = C.listAdd({}, 7, 100, 500)
capped.bought = 60
C.listResize({ capped }, { { id = 7, n = 80, top = 520, days = 100 } })
eq(capped.n, 100, "regression: what is bought plus the depth's quantity never passes the days of sales")
capped.bought, capped.n = 120, 130
C.listResize({ capped }, { { id = 7, n = 80, top = 520, days = 100 } })
eq(capped.n, 120, "regression: bought past the days of sales already: nothing more to buy")

-- The flip window's Profit each and Total columns, and the expected profit of what is bought.
local pf = { lines = {} }
C.flipStart(pf, { { id = 1, n = 5, top = 1000, each = 300 }, { id = 2, n = 2, top = 500, each = -20 }, { id = 3, n = 4, top = 200 } },
  function() return 0 end)
local p1, p2, p3 = pf.lines[1], pf.lines[2], pf.lines[3]
eq(p1.each, 300, "start: the flip's profit each is kept")
eq(C.profitEach(p1), 300, "profit each: the flip's, without a live price")
eq(C.profitEach(p3), nil, "profit each: unknown for a flip saved before it was kept")
eq(C.lineTotal(p1), 0, "total: nothing bought")
eq(C.flipProfit(pf.lines), 0, "expected profit: nothing bought")
C.flipBuy(pf, 1, 3, 2700)
C.flipBuy(pf, 2, 2)
C.flipBuy(pf, 3, 1, 150)
eq(C.lineTotal(p1), 2700, "total: bought at the price paid")
eq(C.lineTotal(p2), 1000, "total: a price not read counts the max each")
eq(C.flipProfit(pf.lines), 3 * 300 - 2 * 20, "expected profit: bought x profit each, a line without one left out")
p1.live = 2000
eq(C.profitEach(p1), 2000 * C.CUT - 900, "profit each at Sell: the live price after the cut, less the paid each")
p2.live = 400
eq(C.profitEach(p2), 400 * C.CUT - 500, "profit each at Sell: the max each when the paid each is unknown")
p2.live = nil
eq(C.profitEach(p2), -20, "profit each: back to the flip's once Sell finds nothing listed")
eq(C.flipProfit({ p3 }), nil, "expected profit: unknown when no line has a profit each")
-- Regression: bought dearer than the flip planned (a commodity buy fills the cheapest, then dearer listings): the loss
-- shows at Buy, from the target after the cut less the paid each, not the flip's planned profit each.
local dear = { lines = {} }
C.flipStart(dear, { { id = 1, n = 10, top = 500, target = 1000, each = 450 } }, function() return 0 end)
local dl = dear.lines[1]
eq(C.profitEach(dl), 450, "nothing bought: the flip's profit each")
C.flipBuy(dear, 1, 10, 10 * 1100)
eq(C.profitEach(dl), 1000 * C.CUT - 1100, "regression: paid 11s each for a 10s target: the loss after the cut")
eq(C.flipProfit(dear.lines), 10 * (1000 * C.CUT - 1100), "regression: the expected profit is a loss")
dl.live = 1200
eq(C.profitEach(dl), 1200 * C.CUT - 1100, "the live price at Sell still wins")

-- A newer scan of the faction house: each line it lists takes its target sell price from it.
do
  local fl = { lines = {} }
  C.flipStart(fl, { { id = 1, n = 10, top = 500, target = 1000, each = 450 }, { id = 2, n = 1, top = 500, target = 1000, each = 450 },
    { id = 3, n = 1, top = 500, target = 1000, each = 450 }, { id = 4, n = 1, top = 500 } }, function() return 0 end)
  local a, b, c, old = fl.lines[1], fl.lines[2], fl.lines[3], fl.lines[4]
  local function stats(id) if id ~= 3 then return 1000, 5, 0.4 end end
  local function scan(items) C.flipRetarget(fl, items, stats, 10) end
  scan({ [1] = { 800, 4 }, [3] = { 800, 4 }, [4] = { 800, 4 } })
  eq(a.target, 800, "regression: a newer scan lowers the target of a flip going on")
  eq(C.profitEach(a), 450 - 200 * C.CUT, "nothing bought: the flip's profit each follows the new target")
  eq(b.target, 1000, "not listed in the scan: the target stays")
  eq(c.target, 1000, "no average sale price (TSM missing): the target stays")
  eq(old.target, 800, "a line saved without a target gets one")
  eq(old.each, nil, "and no profit each made up")
  scan({ [1] = { 800, 4 } })
  eq(C.profitEach(a), 450 - 200 * C.CUT, "the same scan again: nothing moves")
  C.flipBuy(fl, 1, 10, 10 * 600)
  scan({ [1] = { 5000, 4 } })
  eq(a.target, 1200, "an overpriced listing: capped at the average sale price + 20%")
  eq(C.profitEach(a), 1200 * C.CUT - 600, "bought: the profit each at the new target")
  eq(C.advisedSell(a.target, C.paidEach(a), 10), 1200, "the advised resale price too")
  a.live, b.live, a.received, a.posted = 1500, 900, 10, 4
  scan({ [1] = { 1100, 4 } })
  eq(a.live, nil, "the scan is newer than the price Sell read")
  eq(C.profitEach(a), 1100 * C.CUT - 600, "left to sell: at the scan's price")
  eq(b.live, 900, "not listed in the scan: the price Sell read stays")
  a.live, a.posted = 1099, 10
  scan({ [1] = { 700, 4 } })
  eq(a.live .. " " .. a.target, "1099 1100", "all posted: the line keeps the price it was posted at")
  C.listResize({ b }, { { id = 2, n = 1, top = 500, each = 260, target = 800, days = 15 } })
  eq(b.target, 800, "sized at Buy: the target its profit each comes from")
end

-- A lower target while buying: the most to pay each comes down with it, so that no line asks to buy what no longer pays.
do
  local fl = { lines = {} }
  C.flipStart(fl, { { id = 1, n = 10, top = 850, target = 1000, each = 100 } }, function() return 0 end)
  local l = fl.lines[1]
  local function scan(lowest) C.flipRetarget(fl, { [1] = { lowest, 4 } }, function() return 1000, 5, 0.4 end, 10) end
  scan(900)
  eq(l.max, 777, "the dearest that still makes 10% after the cut at 9s")
  eq((900 * C.CUT - l.max) * 100 >= 10 * l.max, true, "and it does")
  scan(1100)
  eq(l.max, 777, "a higher target: only a price depth read raises it")
  fl.step = 3
  scan(500)
  eq(l.max, 777, "no longer buying: the most paid each stays, it stands for a paid each not read")
  fl.step, l.bought = 1, 10
  scan(500)
  eq(l.max, 777, "all bought: it stays too")
end

-- Sell's price: the live lowest, else what price now takes of the house of the sale; 1 copper under, whichever it is.
do
  local T = 1000000
  local scan = { time = T - 600, full = T - 600, items = { [5] = { 900, 3 }, [6] = { 1, 3 } } }
  local function sell(live, s, id, loaded, low, market)
    local p = C.sellPrice(live, s, id or 5, T, loaded or T - 3600, low, market)
    return string.format("%s %s %s %s", tostring(p.lowest), tostring(p.price), tostring(p.source), tostring(p.age))
  end
  eq(sell(800, scan, 5, nil, 700, 600), "800 799 nil nil", "listed by others now: that price, whatever the scan and TSM say")
  eq(sell(nil, scan, 5, nil, 700, 600), "900 899 srcScan 600", "nothing read: the scan's, with its age")
  eq(sell(nil, scan, 6), "1 1 srcScan 600", "never under 1 copper")
  eq(sell(nil, scan, 7, nil, 700, 600), "600 599 srcTsmMarket nil", "not listed in a fresh scan: TSM's market value")
  eq(sell(nil, nil, 5, nil, 700, 600), "700 699 srcTsmMin nil", "house never scanned: TSM's min buyout")
  eq(sell(nil, nil, 5, nil, nil, 600), "600 599 srcTsmMarket nil", "no min buyout either: TSM's market value")
  eq(sell(nil, nil), "nil nil nil nil", "no price anywhere: empty, typed by hand")
  eq(sell(nil, { time = T - 7200, items = { [5] = { 900, 3, {}, T - 60 } } }, 5, T), "900 899 srcLive nil",
    "read live since an old scan: called a live search")
  eq(sell(nil, { time = T - 7200, items = { [5] = { 900, 3, {}, T - 1200 } } }, 5, T), "900 899 srcScan 1200",
    "read live 20 min ago: the age is that read's")
  scan.time = T - 7200
  eq(sell(nil, scan, 5, T, 700, 600), "700 699 srcTsmMin nil", "an old scan from before the last /reload: TSM's min buyout")
end

-- Goods Sell, not in the bags: where the goods are, in that order, the empty places left out.
local where = C.whereHeld({ bank = 3, mail = 0, alts = 5, warbank = 2, posted = 4 })
eq(#where, 4, "four places hold some, the mail none")
eq(where[1][1] .. where[1][2], "bank3", "bank first")
eq(where[2][1] .. where[2][2], "alts5", "then the other characters")
eq(where[3][1] .. where[3][2], "warbank2", "then the warband bank")
eq(where[4][1] .. where[4][2], "posted4", "then the auction house")
eq(#C.whereHeld({ bags = 0 }), 0, "nothing anywhere, or no TSM counts: no place")

-- Flip history: each flip recorded from Start flip to its last sale, its steps' times and each item's figures.
eq(C.duration(59), "< 1 min", "duration under a minute")
eq(C.duration(25 * 60), "25 min", "duration minutes")
eq(C.duration(2 * 3600 + 600), "2 h 10 min", "duration hours")
eq(C.duration(3 * 86400 + 5 * 3600), "3 d 5 h", "duration days")

local hist = { flips = {} }
local run = { lines = {} }
C.historySync(hist, run, 1000)
eq(#hist.flips, 0, "history: no flip going, nothing recorded")
C.flipStart(run, { { id = 1, n = 10, top = 500 }, { id = 2, n = 4, top = 900 } }, function() return 0 end)
C.historySync(hist, run, 1000)
local rec = hist.flips[1]
eq(#hist.flips .. ":" .. rec.start .. ":" .. rec.status, "1:1000:going", "history: started with the flip")
eq(run.recId, rec.id, "history: the flip points at its record")
C.historySync(hist, run, 1010)
eq(#hist.flips, 1, "history: a second sync adds nothing")
C.flipBuy(run, 1, 4, 2000)
C.historySync(hist, run, 1100)
C.flipBuy(run, 1, 6, 3000)
C.historySync(hist, run, 1400)
local it1 = rec.items[1]
eq(it1.bought .. ":" .. it1.firstBuy .. ":" .. it1.lastBuy, "10:1100:1400", "history: bought, first and last purchase")
eq(C.historyItem(rec, it1).buyTime, 300, "history: time to buy, first to last purchase")
eq(C.historyItem(rec, it1).paid, 500, "history: paid each")
C.flipNext(run, function(id) return id == 1 and 10 or 0 end)   -- Done buying: item 2 leaves the flip
C.historySync(hist, run, 1600)
eq(rec.steps[1], 600, "history: time at Buy")
eq(#rec.items, 2, "history: an item that left the flip stays in its record")
eq(C.historyItem(rec, rec.items[2]).mark, "notBought", "history: an item never bought is marked so")
C.flipNext(run, function(id) return id == 1 and 10 or 0 end)   -- Collect -> Send
C.historySync(hist, run, 1700)
C.flipBack(run)                                                 -- Send -> Collect
C.historySync(hist, run, 1750)
C.flipNext(run, function(id) return id == 1 and 10 or 0 end)
C.historySync(hist, run, 1800)
eq(rec.steps[2] .. ":" .. rec.steps[3], "150:50", "history: Back credits the step left, Collect counted twice")
C.flipNext(run, function() return 0 end)                        -- Send -> Receive (mailed another way)
C.historySync(hist, run, 1900)
local steps = C.historySteps(rec, 2000)
eq(steps[3] .. ":" .. steps[4], "150:100", "history: the current step's time runs on")
C.flipNext(run, function() return 0 end)                        -- Receive -> Sell
C.historySync(hist, run, 2000)
C.flipPosted(run, 1, 6)
C.historySync(hist, run, 2100)
C.flipPosted(run, 1, 4)                                         -- all posted: done by itself
C.historySync(hist, run, 2200)
eq(run.step .. ":" .. rec.steps[5] .. ":" .. rec.items[1].firstPost, "6:200:2100", "history: Sell time to all posted, first post")
eq(rec.status, "going", "history: posted, not sold: in progress")
C.flipCancel(run)                                               -- New flip
C.historySync(hist, run, 2300)
eq(run.recId, nil, "history: New flip unlinks the record")
eq(rec.status, "going", "history: New flip with sales to come stays in progress")

-- Sales: the oldest record with the item posted and not sold, capped at what it posted.
eq(C.historyMail(hist, "sold", 9, 1, 100, 2400), 0, "sale of an item off every flip: nothing counted")
eq(C.historyMail(hist, "sold", 1, 6, 6 * 1000, 2400), 6, "sale counted")
local iv = C.historyItem(rec, rec.items[1])
eq(iv.sold, 6, "sold")
near(iv.revenue, 5700, "revenue after the 5% cut")
eq(iv.profit, 2700, "realized profit: revenue less paid each times sold")
eq(C.historyMail(hist, "returned", 1, 3, 0, 2500), 3, "an expired auction counts as returned")
eq(C.historyMail(hist, "sold", 1, 5, 5000, 2600), 1, "a sale capped at what is still listed")
eq(rec.status .. ":" .. rec.finish, "done:2600", "done once sold plus returned reach posted, at the last sale")
iv = C.historyItem(rec, rec.items[1])
eq(iv.sellTime .. ":" .. iv.mark, "500:unsold", "time to sell, first post to last sale; returned left unsold")
local view = C.historyView(rec, 99999)
eq(view.duration .. ":" .. view.items .. ":" .. view.spent, "1600:2:5000", "flip figures")
near(view.revenue, 6650, "flip revenue")
eq(view.profit, 3150, "flip profit: 7 sold at 950 less 7 x 500")
near(view.perHour, 7088, "profit per hour over the whole flip")

-- Cancel at any step before done: cancelled, figures kept; sales on its auctions still count.
local run2 = { lines = {} }
C.flipStart(run2, { { id = 1, n = 2, top = 500 } }, function() return 0 end)
C.historySync(hist, run2, 3000)
local rec2 = hist.flips[1]
eq(rec2 ~= rec and hist.flips[2] == rec, true, "history: newest first")
C.flipBuy(run2, 1, 2, 1000)
C.historySync(hist, run2, 3020)
C.flipCancel(run2)
C.historySync(hist, run2, 3030)
eq(rec2.status .. ":" .. rec2.finish .. ":" .. rec2.steps[1], "cancelled:3030:30", "history: cancelled at Buy")
eq(C.historyItem(rec2, rec2.items[1]).mark, "unsold", "cancelled: what was bought and not sold is unsold")
eq(C.historyView(rec2, 5000).duration, 30, "cancelled: duration to the cancel")
eq(C.historyView(rec2, 5000).perHour, nil, "no profit per hour under a minute")

-- A flip bought and taken to its Sell step at once.
local function sellRun(h, id, n, now)
  local f = { lines = {} }
  C.flipStart(f, { { id = id, n = n, top = 100 } }, function() return 0 end)
  C.historySync(h, f, now)
  C.flipBuy(f, id, n, n * 100)
  for _ = 1, 4 do C.flipNext(f, function() return n end) end
  C.historySync(h, f, now + 10)
  return f
end

-- Items added to the flip enter its record; one that left with some bought, added again, goes on from its figures.
local ah = { flips = {} }
local af = { lines = {} }
C.flipStart(af, { { id = 1, n = 5, top = 100 }, { id = 2, n = 3, top = 100 } }, function() return 0 end)
C.historySync(ah, af, 100)
C.flipBuy(af, 1, 5, 500)
C.flipBuy(af, 2, 3, 300)
C.historySync(ah, af, 110)
C.flipNext(af, function() return 0 end)
C.historySync(ah, af, 120)
C.flipAdd(af, { { id = 3, n = 4, top = 50 } }, function() return 0 end)   -- at Collect: back to Buy
C.historySync(ah, af, 150)
local arec = ah.flips[1]
eq(#ah.flips .. ":" .. arec.step .. ":" .. arec.steps[2] .. ":" .. #arec.items, "1:1:30:3", "history: added, Collect's time kept, back at Buy")
C.flipBuy(af, 3, 4, 200)
C.historySync(ah, af, 160)
eq(arec.items[3].n .. ":" .. arec.items[3].bought .. ":" .. arec.items[3].firstBuy, "4:4:160", "history: the added item's purchases")
C.flipNext(af, function() return 0 end)
C.flipNext(af, function(id) return id == 2 and 0 or 5 end)   -- item 2 not in the bags: it leaves with 3 bought
C.flipBack(af)
C.flipAdd(af, { { id = 2, n = 4, top = 100 } }, function() return 0 end)
C.historySync(ah, af, 200)
eq(arec.items[2].n .. ":" .. arec.items[2].bought .. ":" .. arec.items[2].spent, "7:3:300", "history: added again, what it bought is kept")
C.flipBuy(af, 2, 4, 800)
C.historySync(ah, af, 210)
C.historySync(ah, af, 220)
eq(arec.items[2].bought .. ":" .. arec.items[2].spent .. ":" .. arec.items[2].firstBuy .. ":" .. arec.items[2].lastBuy, "7:1100:110:210",
  "history: added again, its purchases add up")
eq(#arec.items, 3, "history: added again, still one item")
C.flipCancel(af)
C.historySync(ah, af, 230)

-- Posted then moved to Goods, with a purchase whose price was not read: added again, posts add up, the paid stays unknown.
C.flipStart(af, { { id = 1, n = 5, top = 100 }, { id = 2, n = 1, top = 100 } }, function() return 0 end)
C.historySync(ah, af, 290)
C.flipBuy(af, 1, 5)
C.flipBuy(af, 2, 1, 100)
for _ = 1, 4 do C.flipNext(af, function() return 0 end) end
C.flipPosted(af, 1, 3)
C.historySync(ah, af, 300)
C.flipToGoods(af, 1)
C.historySync(ah, af, 310)
for _ = 1, 3 do C.flipBack(af) end
C.flipAdd(af, { { id = 1, n = 2, top = 100 } }, function() return 0 end)
C.historySync(ah, af, 320)
local ag = ah.flips[1].items[1]
eq(ag.bought .. ":" .. ag.posted, "5:3", "history: moved to Goods then added again, its counts are kept")
C.flipBuy(af, 1, 2, 200)
C.historySync(ah, af, 330)
for _ = 1, 4 do C.flipNext(af, function() return 0 end) end
C.flipPosted(af, 1, 2)
C.historySync(ah, af, 340)
eq(ag.bought .. ":" .. ag.posted .. ":" .. ag.firstPost, "7:5:300", "history: added again, its posts add up")
eq(C.historyItem(ah.flips[1], ag).paid, nil, "history: added again, an unknown paid stays unknown")

-- Two flips posting the same item: a sale goes to the oldest first, each capped at what it posted.
local two = { flips = {} }
local fa = sellRun(two, 7, 3, 100)
C.flipPosted(fa, 7, 3)
C.historySync(two, fa, 200)
local fb = sellRun(two, 7, 2, 300)
C.flipPosted(fb, 7, 2)
C.historySync(two, fb, 400)
eq(C.historyMail(two, "sold", 7, 4, 400, 500), 4, "a sale spread over two flips")
eq(two.flips[2].items[1].sold .. ":" .. two.flips[1].items[1].sold, "3:1", "oldest flip first, capped at what it posted")
eq(two.flips[2].status .. ":" .. two.flips[1].status, "done:going", "the oldest done, the newer still selling")
C.flipCancel(fb)                                                -- New flip, at done
C.historySync(two, fb, 600)
eq(two.flips[1].status, "going", "ending a flip once done is no cancel")

-- Back from done: the Sell step runs again, and the flip cannot end before it is done again.
local fc = sellRun(two, 8, 1, 1000)
C.flipPosted(fc, 8, 1)
C.historySync(two, fc, 1100)
C.flipBack(fc)
C.historySync(two, fc, 1200)
C.historyMail(two, "sold", 8, 1, 100, 1250)
local recC = two.flips[1]
eq(recC.status, "going", "back at Sell: all sold, still in progress")
C.flipNext(fc, function() return 0 end)
C.historySync(two, fc, 1300)
eq(recC.status .. ":" .. recC.finish .. ":" .. recC.steps[5], "done:1300:190", "done again: ends when the steps end")

-- A flip already going when the history arrived: its record starts now.
local old = { lines = {}, step = 3 }
C.listAdd(old.lines, 5, 3, 100).bought = 3
C.historySync(hist, old, 4000)
eq(hist.flips[1].start .. ":" .. hist.flips[1].step .. ":" .. hist.flips[1].items[1].bought, "4000:3:3", "history: a flip in progress starts now")
eq(hist.flips[1].items[1].firstBuy, nil, "history: purchases made before it have no time")

-- Summary: flips of the last 7 days, total profit and its average per hour.
local sum = C.historySummary(hist.flips, 4000)
eq(sum.week, 3, "summary: flips this week")
near(sum.profit, 3150, "summary: total profit")
near(sum.perHour, 7088, "summary: profit per hour over the flips that took time")
eq(C.historySummary(hist.flips, 4000 + 8 * 86400).week, 0, "summary: older than 7 days")
eq(C.historySummary({}, 1).perHour, nil, "summary: no flip, no average")

-- The last 100 flips are kept.
local many = { flips = {} }
for i = 1, 101 do
  local r = { lines = {} }
  C.flipStart(r, { { id = 1, n = 1, top = 1 } }, function() return 0 end)
  C.historySync(many, r, 100)
end
eq(#many.flips, 100, "history: 100 kept")
eq(many.flips[1].id > many.flips[2].id, true, "history: ids stay unique at the same second")

-- Vendor: candidates from the browse, lines from the depth, totals, the bought ledger.
local sells = { [1] = 100, [2] = 50, [3] = 0, [4] = 80 }
local function sellOf(id) return sells[id] or 0 end
local cands = C.vendorCandidates({
  { itemKey = { itemID = 4 }, minPrice = 79, totalQuantity = 3 },
  { itemKey = { itemID = 1 }, minPrice = 60, totalQuantity = 2 },
  { itemKey = { itemID = 2 }, minPrice = 50, totalQuantity = 1 },
  { itemKey = { itemID = 3 }, minPrice = 10, totalQuantity = 1 },
  { itemKey = { itemID = 4, battlePetSpeciesID = 7 }, minPrice = 1, totalQuantity = 1 },
  { itemKey = { itemID = 2, itemSuffix = 5 }, minPrice = 40, totalQuantity = 50 },
}, sellOf, 1)
eq(#cands .. ":" .. cands[1].id .. ":" .. cands[2].id .. ":" .. cands[3].id, "3:2:1:4",
  "vendor: equal, no sell price and pets left out, the biggest profit possible first")
eq(cands[1].key.itemSuffix .. ":" .. cands[1].low .. ":" .. cands[1].listed, "5:40:50", "vendor: a candidate keeps its row")
eq(#C.vendorCandidates({ { itemKey = { itemID = 4 }, minPrice = 79 } }, sellOf, 2), 0, "vendor: under the minimum left out")
eq(#C.vendorCandidates({ { itemKey = { itemID = 4 }, minPrice = 78 } }, sellOf, 2), 1, "vendor: just at the minimum kept")
eq(#C.vendorCandidates({ { minPrice = 5 }, { itemKey = { itemID = 1 } } }, sellOf, 1), 0,
  "vendor: a row with no item key or no lowest buyout left out")

-- Vendor: lines at once from the browse, then from each item's listings as they are read.
local early = C.vendorLines(cands, 1)
eq(#early .. ":" .. early[1].id .. ":" .. early[1].n .. ":" .. early[1].cost .. ":" .. early[1].total, "3:2:50:2000:500",
  "vendor: not read yet, a line at its lowest and whole quantity")
eq(early[1].unread, true, "vendor: not read yet, marked")
eq(C.vendorReady(early[1], nil, false), false, "vendor: a line not read is never bought at once")
eq(C.vendorReady(early[1], early[1].item, false), false, "vendor: nor when asked and left without an answer")
eq(#C.vendorLines(cands, 11), 1, "vendor: the minimum filters the lines not read too")
local asked = cands[1]
asked.rank = early[1].total
asked.unread, asked.auctions = nil, { { 49, 1, 701, 49 }, { 45, 1, 702, 45 }, { 50, 1, 703, 50 }, { 60, 1, 704, 60 } }
local read = C.vendorLines(cands, 1)
eq(#read .. ":" .. read[1].auctionID .. ":" .. read[2].auctionID, "4:702:701",
  "vendor: read, only its auctions under the vendor price, where the line asked for was")
eq(C.vendorReady(read[1], asked, false), true, "vendor: read and asked, the next click buys")
eq(C.vendorReady(read[3], asked, false), false, "vendor: another line is not bought by a click meant for the one asked")
eq(C.vendorReady(read[1], nil, false), true, "vendor: read, nothing else asked: one click buys")
eq(C.vendorReady(read[1], nil, true), false, "vendor: no line is bought while a reading moves them")
eq(C.vendorReady(read[1], nil, false, 0.4), false, "vendor: nor when it has just taken another line's row")
eq(C.vendorReady(read[1], nil, false, 0.5), true, "vendor: settled in its row, one click buys")
asked.rank = nil
eq(C.vendorLines(cands, 1)[1].id, 1, "vendor: let go, the order is by total profit again")
asked.auctions = {}
eq(#C.vendorLines(cands, 1), 2, "vendor: read with nothing left, no line")
cands[2].gone = true
eq(#C.vendorLines(cands, 1), 1, "vendor: a line not read leaves the list when gone")

-- Depth searches: the order, the click's item first, the game's limit.
local function all() return true end
local want = { "a", "b", "c", "d" }
eq(C.searchNext(want, 0, nil, all), "a", "search: in order")
eq(C.searchNext(want, 1, "d", all) .. table.concat(want), "dadbc", "search: the item asked goes first, the order kept")
eq(C.searchNext(want, 1, "d", all) .. table.concat(want), "dadbc", "search: asked again, unchanged")
eq(C.searchNext(want, 2, "a", all) .. table.concat(want), "aadabc", "search: no answer, then asked: searched again")
eq(C.searchNext(want, 3, nil, function(id) return id == "c" end) .. table.concat(want), "cadacb",
  "search: the first item the game knows")
eq(C.searchNext(want, 3, nil, function() return false end), "c", "search: none known, the next one")
eq(C.searchNext(want, 5, nil, all), nil, "search: all searched")
eq(C.searchNext(want, 5, "a", all), "a", "search: all searched, the item asked is still searched")
local times = { 0, 1 }
for i = 3, 90 do times[i] = 10 end
eq(C.searchWait({}, 5, 10), 0, "search: none sent, no wait")
eq(C.searchWait(times, 20, 10), 40, "search: 90 in the minute, the next waits for the oldest to leave it")
eq(C.searchWait(times, 20, 0), 0, "search: what is kept for a click goes at once")
eq(C.searchWait(times, 60, 10) .. ":" .. #times, "0:89", "search: out of the minute, no wait")

local found = {
  { id = 1, vendor = 100, levels = { { 99, 10 }, { 60, 5 }, { 100, 3 } } },
  { id = 4, vendor = 80, auctions = { { 70, 2, 501, 140 }, { 50, 1, 502, 50 } }, levels = { { 50, 1 } } },
  { id = 9, vendor = nil, levels = { { 1, 1 } } },
}
local lines = C.vendorLines(found, 1)
eq(#lines, 3, "vendor: one line per auction, one per commodity, equal to vendor and no sell price left out")
eq(lines[1].id .. ":" .. lines[1].n .. ":" .. lines[1].cost .. ":" .. lines[1].total, "1:15:1290:210",
  "vendor: a commodity adds up its levels that pay, biggest total profit first")
eq(lines[1].each == 86 and lines[1].profit == 14, true, "vendor: a commodity line's each is its average")
eq(lines[2].auctionID .. ":" .. lines[2].total, "502:30", "vendor: an auction keeps its id")
eq(lines[3].cost .. ":" .. lines[3].total, "140:20", "vendor: then the next auction, at its buyout")
local strict = C.vendorLines(found, 20)
eq(#strict .. ":" .. strict[1].n .. ":" .. strict[1].total, "2:5:200", "vendor: the minimum filters the levels at once")

eq(C.vendorQuoteOk(lines[1], 1290, 1), true, "vendor: a quote at the listed cost pays")
eq(C.vendorQuoteOk(lines[1], 1291, 1), false, "vendor: a quote above the listed cost refused, even if it still pays")
eq(C.vendorQuoteOk(lines[1], 1290, 15), false, "vendor: a quote under the minimum no longer pays")
eq(C.vendorQuoteOk(lines[1], nil, 1), false, "vendor: no quote, no purchase")
eq(C.vendorQuoteOk({ n = 2, cost = 300, vendor = 100 }, 200, 1), false, "vendor: never at the vendor price")

local totals = { spent = 0, profit = 0 }
eq(C.vendorBought(totals, lines[2], 50), 30, "vendor: profit of a purchase")
eq(C.vendorBought(totals, lines[1], 1200), 300, "vendor: profit at the price the game took")
eq(totals.spent .. ":" .. totals.profit, "1250:330", "vendor: totals sum the purchases")
local left = C.vendorLines(found, 1)
eq(#left .. ":" .. left[1].auctionID, "1:501", "vendor: bought lines leave the list")
left[1].src.gone = true   -- a line gone
eq(#C.vendorLines(found, 1), 0, "vendor: gone lines leave the list")

local mine, alt = {}, {}
C.ledgerAdd(mine, 1, 5)
C.ledgerAdd(mine, 1, 3)
C.ledgerAdd(alt, 1, 2)
eq(mine[1] .. ":" .. alt[1], "8:2", "ledger: added per character")
local pick, n = C.ledgerPick(8, { { 0, 1, 5 }, { 0, 2, 20 }, { 1, 3, 3 }, { 1, 4, 1 } })
eq(#pick .. ":" .. n .. ":" .. pick[2][2], "2:8:3", "ledger: never more than bought, a bigger stack stays")
eq(#C.ledgerPick(0, { { 0, 1, 1 } }) .. ":" .. select(2, C.ledgerPick(0, { { 0, 1, 1 } })), "0:0", "ledger: nothing left")
eq(#C.ledgerPick(5, {}) .. ":" .. select(2, C.ledgerPick(5, {})), "0:0", "ledger: no slot")
eq(C.ledgerSellable(mine, function() return { { 0, 1, 3 } } end) .. ":"
  .. C.ledgerSellable(mine, function() return { { 0, 1, 5 }, { 0, 2, 20 }, { 1, 3, 3 } } end), "3:8",
  "ledger: sellable capped at bought and at held")
eq(C.ledgerSellable(mine, function() return { { 0, 1, 20 } } end), 0,
  "ledger: only a stack bigger than bought held, nothing sellable")
C.ledgerForget(mine, 1, 6)
eq(mine[1], 2, "ledger: what is sold is forgotten")
C.ledgerForget(mine, 1, 2)
eq(mine[1], nil, "ledger: all sold, the item leaves")
eq(alt[1], 2, "ledger: the other character's untouched")

-- Purchases TradeSkillMaster does not count yet: sent, answered, held at once, forgotten when the mailbox is read.
local all, sent = {}, { auctions = {} }
local function chars(realm, faction) return C.incoming(all, realm or "Realm", faction or "Horde") end
local function answered(ok, auctionID)
  local p = C.purchaseAnswer(sent, ok, auctionID)
  if p then C.incomingAdd(chars(), "Ann", p) end
  return p
end
-- what TSM counts (held, mail, alts), then what who holds on realm and faction, purchases added: "held/mail/alts"
local function heldOf(id, who, realm, faction, d)
  d = d or { held = 10, mail = 2, alts = 3 }
  C.incomingCount(d, chars(realm, faction), who or "Ann", id)
  return string.format("%d/%d/%d", d.held, d.mail, d.alts), d
end
eq(heldOf(7), "10/2/3", "purchase: none")
C.purchaseSent(sent, { id = 7, n = 5 })
eq(heldOf(7), "10/2/3", "purchase: unanswered, it counts nothing")
answered(true)
eq(heldOf(7), "15/7/3", "purchase: confirmed, held in the mail, on top of what is held")
eq(answered(true), nil, "purchase: an answer to nothing sent")
C.purchaseSent(sent, { id = 7, n = 2 }, 91)
eq(answered(true, 90), nil, "purchase: another auction's answer")
answered(true, 91)
eq(answered(true, 91), nil, "purchase: an answer counts once")
eq(heldOf(7), "17/9/3", "purchase: two add up")
C.purchaseSent(sent, { id = 7, n = 100 })
eq(answered(false), nil, "purchase: refused")
C.purchaseSent(sent, { id = 8, n = 4 })
eq(answered(true).id, 8, "purchase: the next answer goes to its own purchase")
eq(heldOf(7), "17/9/3", "purchase: refused, it counts nothing")
eq(heldOf(8), "14/6/3", "purchase: an untracked item is recorded too")
C.purchaseSent(sent, { id = 7, n = 200 })
C.purchaseSent(sent, { id = 6, n = 10 })
eq(answered(true).id, 6, "purchase: one never answered, the next one's success is its own")
eq(answered(true), nil, "purchase: one never answered is forgotten by the next")
eq(heldOf(7) .. " " .. heldOf(6), "17/9/3 20/12/3", "purchase: one never answered counts nothing")
C.purchaseSent(sent, { id = 7, n = 50 }, 93)
C.purchaseSent(sent, { id = 5, n = 1 }, 94)
eq(answered(true, 94).id, 5, "purchase: an auction never answered, another's answer is its own")
eq(heldOf(7) .. " " .. heldOf(5), "17/9/3 11/3/3", "purchase: an auction never answered counts nothing")
C.purchaseSent(sent, { id = 9, n = 4, tsm = true })
C.purchaseSent(sent, { id = 9, n = 1, tsm = true }, 92)
eq(answered(true).tsm and answered(true, 92).id, 9, "purchase: in TSM's window, still answered for the flip")
eq(heldOf(9), "10/2/3", "purchase: in TSM's window, left to TSM")
C.purchaseSent(sent, { id = 9, n = 4, vendor = true })
eq(answered(true).vendor, true, "purchase: the Vendor tab's, marked")
eq(heldOf(9), "14/6/3", "purchase: the Vendor tab's counts as held")
eq(heldOf(7, nil, nil, nil, { held = 1, mail = 0, alts = 0 }), "8/7/0", "purchase: units used or sold meanwhile leave it")
-- the Buy signal
local function signalOf(id, tsmHeld, target)
  local _, d = heldOf(id, nil, nil, nil, { held = tsmHeld, mail = 0, alts = 0 })
  return row({ held = d.held, price = 100, buyUnder = 120, sellOver = 200, target = target })
end
eq(signalOf(7, 3, 10).signal, "wait", "purchase: target reached, no Buy")
eq(signalOf(7, 3, 12).n, 2, "purchase: a partial one leaves the rest to buy")
-- other characters
eq(heldOf(7, "Bob"), "17/2/10", "purchase: another character of the realm and faction counts it")
eq(heldOf(7, "Bob", "Elsewhere"), "10/2/3", "purchase: another realm does not")
eq(heldOf(7, "Bob", nil, "Alliance"), "10/2/3", "purchase: another faction does not")
C.incomingAdd(chars(), "Bob", { id = 7, n = 1 })
eq(heldOf(7), "18/9/4", "purchase: both characters'")
-- saved and read back: the same plain tables, by realm, faction, character and item
eq(all.Realm.Horde.Ann[7], 7, "purchase: what is saved")
all = { Realm = { Horde = { Ann = { [7] = 7, [8] = 4 }, Bob = { [7] = 1 } } } }
eq(heldOf(7), "18/9/4", "purchase: a saved record counts the same")
-- the mailbox read
eq(C.incomingRead(chars(), "Ann"), true, "mailbox: something was waiting")
eq(heldOf(7), "11/2/4", "mailbox: the character's forgotten, never another's")
eq(heldOf(8), "10/2/3", "mailbox: every item of it")
eq(C.incomingRead(chars(), "Ann"), false, "mailbox: a second read changes nothing")
eq(heldOf(7), "11/2/4", "mailbox: still the other's")
C.incomingAdd(chars(), "Ann", { id = 7, n = 3 })
eq(heldOf(7), "14/5/4", "mailbox: bought again after a read")

-- Average market price: market value, else the region's.
eq(C.average(100, 200), 100, "average: the market value")
eq(C.average(nil, 200), 200, "average: else the region's")
eq(C.average(nil, nil), nil, "average: none")

-- Price resets: back to TSM's suggestion, locked items kept.
local function good(id, held, market, e)
  e = e or {}
  e.id = id
  return { entry = e, held = held, market = market }
end
local goodsRows = {
  good(1, 0, 1000, { buyUnder = 1, sellOver = 2, target = 40, batch = 5 }),
  good(2, 7, 1000, { buyUnder = 1, sellOver = 2 }),
  good(3, 0, 1000, { buyUnder = 1, sellOver = 2, target = 1, locked = true }),
  good(4, 7, 1000, { buyUnder = 1, sellOver = 2, target = 1, locked = true }),
  good(5, 0, nil, { buyUnder = 1, sellOver = 2 }),
  good(6, 0, 1, { buyUnder = 1, sellOver = 2 }),
  good(7, 0, 1000, { buyUnder = 850, sellOver = 1200 }),
  good(8, 0, 1000),
}
goodsRows[#goodsRows + 1] = good(9, 0, nil, { buyUnder = 1, sellOver = 2 })
goodsRows[#goodsRows].region = 2000
local function ids(plan)
  local s = {}
  for i, x in ipairs(plan.list) do s[i] = string.format("%d", x.entry.id) end
  return table.concat(s, " ")
end
local plan = C.resetPlan(goodsRows, true)
eq(ids(plan), "1 8 9", "reset unheld: no TSM price, a few coppers, already there, locked and held left out")
eq(plan.locked, 1, "reset unheld: the unheld locked kept")
plan = C.resetPlan(goodsRows, false)
eq(ids(plan), "1 2 8 9", "reset all: held ones too")
eq(plan.locked, 2, "reset all: every locked kept")
eq(goodsRows[1].entry.buyUnder, 1, "reset: the plan changes nothing")
eq(C.resetApply(plan), 4, "reset: how many")
local function entryOf(i)
  local e = goodsRows[i].entry
  return table.concat({ tostring(e.buyUnder), tostring(e.sellOver), tostring(e.target), tostring(e.batch) }, "/")
end
eq(entryOf(1), "850/1200/40/5", "reset: the suggestion, target and batch kept")
eq(entryOf(2), "850/1200/nil/nil", "reset: no target, reset and still without")
eq(entryOf(3), "1/2/1/nil", "reset: a locked item's prices kept")
eq(entryOf(5), "1/2/nil/nil", "reset: no TSM price, kept")
eq(entryOf(6), "1/2/nil/nil", "reset: a price of a few coppers, kept")
eq(entryOf(8), "850/1200/nil/nil", "reset: no prices yet, set")
eq(entryOf(9), "1700/2400/nil/nil", "reset: from the region average alone")
plan = C.resetPlan(goodsRows, false)
eq(#plan.list .. ":" .. plan.locked, "0:2", "reset: nothing left to do")
eq(C.resetApply(plan), 0, "reset: nothing done")
eq(#C.resetPlan({}, true).list, 0, "reset: nothing tracked")
local arriving = { held = 0, mail = 0, alts = 0 }
C.incomingCount(arriving, chars(), "Ann", 7)
eq(#C.resetPlan({ good(7, arriving.held, 1000) }, true).list, 0, "reset unheld: a purchase not counted yet is held")
local lockedEntry = { id = 1, buyUnder = 10, sellOver = 20, target = 1, locked = true }
C.goodsFromFlip(lockedEntry, 5000, 1000, 3)
eq(lockedEntry.sellOver, 5000, "lock: Add to Goods still changes the prices")

-- Goods order: by profit, name or stock, one at a time, three clicks each.
local function clicks(sort, ...)
  local out = {}
  for i, field in ipairs({ ... }) do
    sort = C.goodsSort(sort, field)
    out[i] = sort and sort.field .. ":" .. sort.dir or "none"
  end
  return table.concat(out, " ")
end
eq(clicks(nil, "name", "name", "name", "name"), "name:asc name:desc none name:asc", "goods order: name, A to Z first")
eq(clicks(nil, "held", "held", "held"), "held:desc held:asc none", "goods order: stock, most held first")
eq(clicks(nil, "profit", "profit", "profit"), "profit:desc profit:asc none", "goods order: profit, biggest first")
eq(clicks(nil, "name", "held", "profit", "name"), "name:asc held:desc profit:desc name:asc", "goods order: another header starts over")
eq(C.savedSort("asc").field .. C.savedSort("asc").dir, "profitasc", "goods order: a former value is the profit's")
eq(C.savedSort("desc").dir, "desc", "goods order: the other one")
eq(C.savedSort(nil), nil, "goods order: none saved")
local savedOne = { field = "name", dir = "asc" }
eq(C.savedSort(savedOne), savedOne, "goods order: a new one as it is")
local names = { "Silk", nil, "apple", "Wool", "silk" }
local stocked = {}
for i, held in ipairs({ 5, 9, 0, 5, 7 }) do stocked[i] = { id = i, held = held, profit = held } end
local function nameOf(x) return names[x.id] end
local function ordered(sort) return idsOf(C.sortGoodsBy(stocked, sort, nameOf)) end
eq(ordered({ field = "name", dir = "asc" }), "3 1 5 4 2", "goods order: A to Z, case ignored, ties in order, unloaded last")
eq(ordered({ field = "name", dir = "desc" }), "4 1 5 3 2", "goods order: Z to A, unloaded still last")
eq(ordered({ field = "held", dir = "desc" }), "2 5 1 4 3", "goods order: most held first")
eq(ordered({ field = "held", dir = "asc" }), "3 1 4 5 2", "goods order: least held first")
eq(ordered(nil), "1 2 3 4 5", "goods order: the list's own")
names[2] = "Bolt"
eq(ordered({ field = "name", dir = "asc" }), "3 2 1 5 4", "goods order: a name just loaded takes its place")

-- Sub-tabs: equipment that binds when equipped, uncommon to epic; everything else a component; unknown data neither.
eq(C.itemKind(1, "INVTYPE_HEAD", 2), "components", "kind: common")
eq(C.itemKind(2, "INVTYPE_HEAD", 2), "equipment", "kind: uncommon")
eq(C.itemKind(3, "INVTYPE_HEAD", 2), "equipment", "kind: rare")
eq(C.itemKind(4, "INVTYPE_WEAPON", 2), "equipment", "kind: epic")
eq(C.itemKind(5, "INVTYPE_HEAD", 2), "components", "kind: legendary")
eq(C.itemKind(3, "INVTYPE_HEAD", 1), "components", "kind: bound on pickup")
eq(C.itemKind(3, "INVTYPE_HEAD", 0), "components", "kind: unbound")
eq(C.itemKind(3, "", 2), "components", "kind: no slot")
eq(C.itemKind(3, nil, 2), "components", "kind: no slot given")
eq(C.itemKind(3, "INVTYPE_NON_EQUIP_IGNORE", 2), "components", "kind: a non-equip slot")
eq(C.itemKind(nil, nil, nil), nil, "kind: not loaded yet")
local kinds = { "components", "equipment", nil, "components", "equipment" }
local near1 = row({ held = 10, price = 3410, buyUnder = 3400, sellOver = 9000, target = 20 })
local near2 = row({ held = 10, price = 3420, buyUnder = 3400, sellOver = 9000, target = 20 })
near1.id, near2.id = 1, 2
local sub = C.byKind({ near1, near2, { id = 3 }, { id = 4 }, { id = 5 } }, function(x) return kinds[x.id] end)
eq(#sub.all .. ":" .. #sub.equipment .. ":" .. #sub.components, "5:2:2", "sub-tabs: counts, the unknown in All alone")
eq(idsOf(sub.components) .. " / " .. idsOf(sub.equipment), "1 4 / 2 5", "sub-tabs: the list's order kept")
eq(C.summary({ sub.equipment[1] }).near[1], near2, "sub-tabs: Almost there of its items alone")
eq(#C.byKind({}, nameOf).equipment, 0, "sub-tabs: empty")
due.id, full.id = 1, 2
sub = C.byKind({ due, full }, function(x) return kinds[x.id] end)
eq(C.nextBatch(sub.components).post, due, "sub-tabs: the next batch of its items")
eq(C.nextBatch(sub.equipment).wait, full, "sub-tabs: never one out of sight")

-- Sold per day and sale rate beside the average market price, each "—" when TSM has none.
eq(C.sales(3.6, 0.449), "3.6 (0.45)", "sales: both")
eq(C.sales(3.6, nil), "3.6 (—)", "sales: no sale rate")
eq(C.sales(nil, 0.449), "— (0.45)", "sales: no sold per day")
eq(C.sales(0, 0), "0.0 (0.00)", "sales: none sold is a figure")
eq(C.sales(nil, nil), "—", "sales: neither")

-- Events drawn at most once every 0.1 s (Core.soon): the calls meanwhile share one run, the next one after it waits again.
do
  local timers, drawn = {}, 0
  local soon = C.soon(function(seconds, fn) timers[#timers + 1] = { seconds, fn } end, 0.1, function() drawn = drawn + 1 end)
  for _ = 1, 7000 do soon() end
  eq(#timers .. ":" .. timers[1][1] .. ":" .. drawn, "1:0.1:0", "the calls of one delay wait on one timer")
  timers[1][2]()
  eq(drawn, 1, "then runs once")
  soon()
  eq(#timers, 2, "a later call runs again")
  local again = 0
  local failing = C.soon(function(_, fn) timers[#timers + 1] = { 0, fn } end, 0.1, function() again = again + 1; error("draw") end)
  failing()
  pcall(timers[#timers][2])
  failing()
  pcall(timers[#timers][2])
  eq(again, 2, "a draw that fails does not stop the next ones")
end

-- My consumables: the limit, what is missing, the line's word, what to buy, the order. In a function: the main chunk is near its 200 locals.
(function()
  eq(C.consumableLimit(nil, 999, 15), 849, "limit: the percentage, rounded down")
  eq(C.consumableLimit(nil, 1000, 0), 1000, "limit: 0%")
  eq(C.consumableLimit(1200, 1000, 15), 1200, "limit: a higher max price wins")
  eq(C.consumableLimit(500, 1000, 15), 500, "limit: a lower one too")
  eq(C.consumableLimit(500, nil, 15), 500, "limit: a max price without an average")
  eq(C.consumableLimit(nil, nil, 15), nil, "limit: neither")
  eq(C.limitPct("0") .. ":" .. C.limitPct("99"), "0:99", "percentage: 0 to 99")
  eq(tostring(C.limitPct("100")) .. tostring(C.limitPct("1.5")) .. tostring(C.limitPct("")), "nilnilnil", "percentage: nothing else")
  eq(C.maxPrice("1s50c") .. ":" .. C.maxPrice("150"), "150:150", "max price: as the sell price")
  eq(tostring(C.maxPrice("0")) .. tostring(C.maxPrice("")), "nilnil", "max price: 0 does not read")

  local function line(e, now, it) return C.consumable(e, now, 15, it or { unread = true }) end
  local function now(held, current, market, region)
    return { held = held, current = current, price = current or market, market = market, region = region }
  end
  local function word(e, n) return line(e, n).state end
  eq(line({ target = 20 }, now(5, 800, 1000)).missing, 15, "missing: under the target")
  eq(line({ target = 20 }, now(20, 800, 1000)).missing, 0, "missing: at the target")
  eq(line({ target = 20 }, now(30, 800, 1000)).missing, 0, "missing: never under 0")
  eq(line({}, now(0, 800, 1000)).missing, 0, "missing: no target")
  local d = { held = 5, mail = 0, alts = 0, current = 800, market = 1000 }
  local chars = { Ann = { [7] = 4 }, Bob = { [7] = 3 } }
  C.incomingCount(d, chars, "Ann", 7)
  eq(line({ id = 7, target = 20 }, d).missing, 8, "missing: a purchase not counted yet, on an alt too")

  eq(word({ target = 20 }, now(5, 850, 1000)), "buy", "word: at the limit")
  eq(word({ target = 20 }, now(5, 851, 1000)), "dear", "word: 1 copper above")
  eq(word({ target = 20, max = 900 }, now(5, 851, 1000)), "buy", "word: under the max price")
  eq(word({ target = 20 }, now(5, 800, nil, 1000)), "buy", "word: the region average alone")
  eq(word({ target = 20 }, now(5, 1)), "max", "word: no limit")
  eq(word({}, now(5, 1)), "target", "word: no target first")
  eq(word({ target = 5 }, now(5, 800, 1000)), "full", "word: full")
  eq(word({ target = 20, max = 2000 }, now(5, nil, 1000)), "unlisted", "word: the market value alone is never offered")
  local none = line({ target = 20, max = 900 }, nil)
  eq(none.state .. ":" .. none.target .. ":" .. none.max .. ":" .. tostring(none.next), "none:20:900:nil", "word: no TradeSkillMaster")
  local unread = line({ target = 20 }, now(5, 800, 1000))
  eq(unread.n .. ":" .. unread.cost .. ":" .. tostring(unread.next.unread), "15:12000:true", "not read: the whole missing at price now")

  -- read: a commodity's levels, an item's auctions { each, quantity, auctionID, buyout }
  local function levels(...) return { levels = { ... } } end
  local function bought(r) return r.state .. ":" .. tostring(r.n) .. ":" .. tostring(r.cost) end
  eq(bought(line({ target = 10 }, now(0, 1, 100), levels({ 50, 4 }, { 85, 3 }, { 86, 9 }))), "buy:7:455", "units: at or under the limit only")
  eq(bought(line({ target = 5 }, now(0, 1, 100), levels({ 50, 4 }, { 85, 3 }))), "buy:5:285", "units: at most what is missing")
  eq(bought(line({ target = 5 }, now(0, 1, 100), levels({ 86, 4 }))), "dear:nil:nil", "units: none left")
  eq(line({ target = 5 }, now(0, 1, 100), levels({ 86, 4 })).price, 86, "units: the price read replaces price now")
  eq(bought(line({ target = 5 }, now(0, 1, 100), levels())), "unlisted:nil:nil", "units: none listed")
  local function lots(...) return { levels = {}, auctions = { ... } } end
  local r = line({ target = 5 }, now(0, 1, 100), lots({ 10, 6, 1, 60 }, { 70, 3, 2, 210 }, { 60, 1, 3, 60 }, { 80, 2, 4, 160 }))
  eq(bought(r) .. ":" .. r.next.auctionID .. ":" .. string.format("%d", r.price), "buy:4:270:3:60", "auctions: one too big left out, the cheapest first")
  r = line({ target = 5 }, now(0, 1, 100), lots({ 10, 6, 1, 60 }))
  eq(bought(r) .. ":" .. string.format("%d", r.price), "unlisted:nil:nil:10", "auctions: none that fits")
  eq(word({ target = 5 }, now(0, 1, 100)), "buy", "auctions: offered before the reading")
  eq(line({ target = 5 }, now(0, 1, 100), lots({ 85, 2, 1, 171 })).state, "dear", "auctions: half a copper above the limit")
  r = line({ target = 5 }, now(5, 1, 100), lots({ 10, 6, 1, 60 }))
  eq(r.state .. ":" .. string.format("%d", r.price), "full:10", "auctions: full still shows the lowest price")

  local order = {}
  for i, s in ipairs({ "full", "target", "none", "unlisted", "buy", "max", "dear", "buy" }) do order[i] = { state = s, id = i } end
  eq(idsOf(C.sortConsumables(order)), "5 8 7 4 2 6 1 3", "order: to buy, too dear, not listed, to set, full")

  local sv = { items = { { id = 1, target = 3 } } }
  C.consumablesInit(sv)
  eq(sv.consumables.pct .. ":" .. #sv.consumables.items .. ":" .. #sv.items .. ":" .. sv.items[1].target, "15:0:1:3", "saved: the defaults, Goods untouched")
  sv.consumables.pct = 0
  sv.consumables.items[1] = { id = 4 }
  C.consumablesInit(sv)
  eq(sv.consumables.pct .. ":" .. sv.consumables.items[1].id, "0:4", "saved: kept as they are")

  -- the flip's received items: a consumable never joins Goods by itself, its Goods line still follows
  local flip = { step = 5, lines = { { id = 4, received = 3, bought = 3, spent = 30 }, { id = 6, received = 3, bought = 3, spent = 30 } } }
  local tracked = {}
  eq(table.concat(C.flipReceived(flip, tracked, 10, sv.consumables.items), ",") .. ":" .. #tracked, "6:1", "flip: a consumable is not added to Goods")
  tracked = { { id = 4, paid = 1 } }
  C.flipReceived(flip, tracked, 10, sv.consumables.items)
  eq(tracked[1].paid, 10, "flip: one already on Goods is updated")
end)()

print(string.format("%d core assertions passed", count))
