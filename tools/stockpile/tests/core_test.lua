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
  return C.row(t)
end
local r = row({ held = 23, price = 152000, paid = 168200, buyUnder = 160000, sellOver = 210000, target = 40 })
eq(r.signal, "buy", "price under buy under")
eq(r.n, 17, "buy target minus held")
eq(r.cost, 17 * 152000, "buy cost")
near(r.gain, 807500, "buy gain at sell over after the cut")
eq(C.pct(r.band), "-5%", "buy band pct")
eq(row({ held = 23, price = 160000, buyUnder = 160000, sellOver = 210000, target = 40 }).signal, "buy", "price at buy under")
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
eq(r.post, 70, "post what is left in the bags")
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

print(string.format("%d core assertions passed", count))
