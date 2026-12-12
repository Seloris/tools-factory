local _, ns = ...

-- The Vendor tab's reading and purchases, Scan.lua and Vendor.lua as the game loads them, on tests/wow_stub.lua.
local game, L = ns.game, ns.L

local passed = 0
local function eq(got, want, what)
  passed = passed + 1
  if got ~= want then error(string.format("%s: got %s, want %s", what, tostring(got), tostring(want)), 2) end
end

local function button(text)
  for _, f in ipairs(game.frames) do
    if f.text and f.scripts.OnClick and f.text:find(text, 1, true) then return f end
  end
  error("no button " .. text, 3)
end
local function row(i) return game.rows[i] end
local function click(i) row(i).buy:click() end
local function at(id)   -- the row of an item's first line
  for i = 1, game.shown do if row(i).line.id == id then return i end end
  error("no line of item " .. id, 2)
end
local function count(what)
  local n = 0
  for _, s in ipairs(game.sent) do if s.what == what then n = n + 1 end end
  return n
end
local function noted(text)
  for _, f in ipairs(game.frames) do
    if f.text and not f.scripts.OnClick and f.text:find(text, 1, true) then return true end
  end
  return false
end

-- The item being searched answers: auctions { price, auctionID }, one unit each.
local function answer(id, auctions)
  game.listings[id] = {}
  for i, a in ipairs(auctions) do game.listings[id][i] = { buyoutAmount = a[1], quantity = 1, auctionID = a[2] } end
  game.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id })
end
local function commodity(id, price, n)
  game.listings[id] = { { unitPrice = price, quantity = n, numOwnerItems = 0 } }
  game.fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
end

-- Every auction bid on once, under the vendor price, 100.
local function checkBids()
  local bids = {}
  for _, s in ipairs(game.sent) do
    if s.what == "bid" then
      eq(bids[s[1]], nil, "no auction bought twice")
      eq(s[2] < 100, true, "never at the vendor price or above")
      bids[s[1]] = true
    end
  end
end

-- A vendor scan's browse answered: rows { id, lowest, quantity }. Long after the last one: no search counts any more.
local function scan(...)
  game.advance(120)
  checkBids()
  game.searched, game.sent = {}, {}
  button(L.vendorScan):click()
  local rows = {}
  for i, r in ipairs({ ... }) do
    rows[i] = { itemKey = { itemID = r[1] }, minPrice = r[2], totalQuantity = r[3] }
  end
  game.afterBrowse(rows)
end
local function stop()
  local b = button("Stop reading listings")
  b:click()
end
local function searches(n)   -- sent by another addon
  for _ = 1, n do C_AuctionHouse.SendSellSearchQuery() end
end

-- What Shopping.lua's purchase hooks read during the call: the line bought.
local hooked
for _, name in ipairs({ "PlaceBid", "ConfirmCommoditiesPurchase" }) do
  hooksecurefunc(C_AuctionHouse, name, function() hooked = ns.vendorBuying end)
end

game.fire("ADDON_LOADED", "SeloStockpile")
ns.render()

-- Lines at once, the best first, the first searched; read and left alone, one click buys.
scan({ 1, 40, 2 }, { 2, 50, 1 })
eq(game.shown .. ":" .. row(1).line.id .. ":" .. game.searched[1], "2:1:1", "lines shown before any listing is read")
answer(1, { { 40, 11 }, { 60, 12 } })
answer(2, { { 50, 21 }, { 100, 22 } })
eq(game.shown, 3, "an auction at the vendor price is not listed")
game.advance(1)
click(1)
eq(game.sent[1][1] .. ":" .. game.sent[1][2], "11:40", "read: one click buys the auction at its buyout")
eq(hooked.id .. ":" .. hooked.n, "1:1", "the purchase hooks know the item and how many")
eq(ns.vendorBuying, nil, "for that call only")
click(1)
eq(#game.sent, 1, "no second purchase while the first waits")
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 11)

-- 1. The row's line has just changed: a click asks, the next one buys; Buy all takes the first line at once.
eq(row(1).line.auctionID, 21, "bought: the next line took its place")
click(1)
eq(#game.sent, 1, "a click as the line changes never buys")
eq(row(1).buy.text:find("Confirm", 1, true), 1, "it asks")
game.advance(1)
click(1)
eq(game.sent[2][1], 21, "the next click buys that line")
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 21)
button("Buy all"):click()
eq(game.sent[3][1], 12, "Buy all goes on with the next line")
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 12)
eq(game.shown, 0, "all bought")

-- 1. The last listing moves the lines just before the click.
scan({ 1, 40, 1 }, { 2, 50, 3 })
answer(2, { { 50, 21 } })
game.advance(1)
eq(row(1).line.id, 1, "the biggest first")
answer(1, { { 70, 11 } })
eq(row(1).line.id, 2, "the last listing read moves another line there")
click(1)
eq(#game.sent, 0, "which that click does not buy")

-- Unread: the first click reads it before the others, the second buys; the reading waits, then goes on by itself.
scan({ 1, 40, 5 }, { 2, 50, 3 }, { 3, 60, 1 })
click(3)
eq(row(3).buy.enabled, false, "Buy waits for the search on its way")
answer(1, { { 40, 11 } })
eq(table.concat(game.searched, ","), "1,3", "the item asked is searched next")
game.advance(1)
answer(3, { { 60, 31 } })
eq(table.concat(game.searched, ","), "1,3", "then the reading waits")
eq(row(3).line.id, 3, "the line asked stays in place")
-- 4. 10 seconds from the answer, not from the click.
game.advance(9.5)
eq(#game.searched, 2, "held 10 seconds after the answer")
click(3)
eq(game.sent[1][1], 31, "the next click buys it")
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 31)
game.advance(9)
eq(#game.searched, 2, "held after a purchase too")
game.advance(2)
eq(game.searched[3], 2, "then the reading goes on")
stop()
eq(game.shown, 2, "Stop keeps the lines, read or not")

-- 3. After Stop, an unread line is read alone; a click on another one meanwhile reads that one.
scan({ 1, 40, 5 }, { 2, 50, 3 }, { 3, 60, 1 })
stop()
click(2)
click(3)
answer(2, { { 50, 21 } })
answer(3, { { 60, 31 } })
eq(table.concat(game.searched, ","), "1,2,3", "both read")
eq(#game.sent, 0, "none bought by the click that asks")
game.advance(1)
click(3)
eq(game.sent[1][1], 31, "the one asked last is bought by the next click")
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 31)

-- 5, 6. At the game's limit: the search asked waits, with no note, while Buy stays enabled and another click replaces it.
scan({ 1, 40, 5 }, { 2, 50, 3 }, { 3, 60, 1 })
searches(100)
answer(1, { { 40, 11 } })
click(at(2))
eq(#game.searched, 1, "no search past the limit")
eq(noted("no answer"), false, "an item that waits for the limit has not missed its answer")
eq(row(1).buy.enabled, true, "Buy stays enabled at the limit")
game.advance(15)
eq(row(at(2)).buy.text, L.vendorWait, "the item asked stays asked as long as it waits")
click(at(1))
game.advance(1)
click(at(1))
eq(game.sent[1][1], 11, "and buys")
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 11)
game.advance(45)
eq(game.searched[2], 2, "the reading goes on past the limit")
stop()
searches(100)
click(at(3))
eq(#game.searched, 2, "a line read alone keeps to the limit too")
game.advance(61)
eq(game.searched[3], 3, "and is read once it frees up")
stop()
game.advance(61)
searches(95)
click(at(3))
eq(game.searched[4], 3, "a line read alone takes the searches kept for clicks")
stop()

-- 7. A dropped search is sent again once, a second later; dropped again, its item is skipped at once.
scan({ 1, 40, 5 }, { 2, 50, 3 })
game.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
game.advance(1)
eq(table.concat(game.searched, ","), "1,1", "sent again")
game.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
eq(table.concat(game.searched, ","), "1,1,2", "then skipped at once")
answer(2, {})
eq(game.shown .. ":" .. row(1).line.id, "1:1", "an item skipped keeps its line")

-- 2. A commodity: quoted, confirmed for the quantity quoted, once.
local function commodities()
  scan({ 1, 40, 5 }, { 2, 50, 3 })
  commodity(1, 40, 5)
  commodity(2, 50, 3)
  game.advance(1)
end
commodities()
click(1)
eq(game.sent[1].what .. ":" .. game.sent[1][1] .. ":" .. game.sent[1][2], "quote:1:5", "the first click asks the price")
game.fire("COMMODITY_PRICE_UPDATED", 40, 200)
click(1)
click(1)
eq(count("confirm") .. ":" .. game.sent[2][1] .. ":" .. game.sent[2][2], "1:1:5", "the second click buys, once")
game.advance(60)
eq(row(1).buy.enabled, false, "a purchase confirmed is never let go")
game.fire("COMMODITY_PURCHASE_SUCCEEDED")
eq(game.shown, 1, "bought")

-- 2. A dearer quote is dropped; one with no answer is let go, its line kept, and its late answer buys nothing.
commodities()
click(1)
game.fire("COMMODITY_PRICE_UPDATED", 100, 500)
click(1)
eq(count("confirm"), 0, "never above the listed price")
commodities()
click(1)
eq(row(2).buy.enabled, false, "Buy waits for the quote")
game.advance(11)
eq(row(2).buy.enabled, true, "a quote with no answer is let go")
eq(game.shown .. ":" .. tostring(noted("no answer")), "2:true", "its line stays, a note says so")
click(2)
click(2)
eq(count("quote"), 1, "no other commodity is quoted while its answer may still come")
game.fire("COMMODITY_PRICE_UPDATED", 10, 30)
click(2)
eq(count("confirm"), 0, "a late answer confirms nothing")
click(1)
eq(count("quote"), 2, "the same line can be asked again at once")
game.fire("COMMODITY_PRICE_UPDATED", 40, 200)
click(1)
eq(count("confirm"), 1, "and bought")
game.fire("COMMODITY_PURCHASE_SUCCEEDED")
game.advance(11)
click(1)
eq(count("quote") .. ":" .. game.sent[#game.sent][1], "3:2", "the other one is quoted later")
game.fire("COMMODITY_PRICE_UNAVAILABLE")

-- A quote left open during the reading holds it 10 seconds from the quote, then is let go.
scan({ 1, 40, 5 }, { 2, 50, 3 }, { 3, 60, 1 })
commodity(1, 40, 5)
click(at(1))
commodity(2, 50, 3)
game.advance(1)
click(at(1))
game.advance(5)
game.fire("COMMODITY_PRICE_UPDATED", 40, 200)
game.advance(9)
eq(#game.searched .. ":" .. row(1).buy.text:sub(1, 7), "2:Confirm", "held 10 seconds after the quote")
game.advance(2)
eq(#game.searched .. ":" .. row(1).buy.text, "3:" .. L.vendorBuy, "then let go, the reading goes on")
stop()

-- A quoted line that moves to another row is not confirmed by a click sent as it does.
scan({ 1, 40, 1 }, { 2, 50, 3 })
commodity(2, 50, 3)
commodity(1, 40, 1)
game.advance(1)
click(2)
game.fire("COMMODITY_PRICE_UPDATED", 40, 40)
StockpileDB.vendor.min = 55
ns.render()
click(1)
eq(row(1).line.id .. ":" .. count("confirm"), "1:0", "a quoted line new in its row is not confirmed")
game.advance(1)
click(1)
eq(count("confirm"), 1, "then it is")
game.fire("COMMODITY_PURCHASE_SUCCEEDED")
StockpileDB.vendor.min = 1

-- The auction house takes no message yet: nothing is sent, the line stays.
commodities()
game.ready = false
click(1)
eq(#game.sent .. ":" .. game.shown, "0:2", "busy: no purchase sent, no line lost")
game.ready = true
click(1)
eq(#game.sent, 1, "then it is")

-- A line's click searches its item, never during the reading or a purchase; an open quote is let go.
-- The flip's read held back is told once the reading or the purchase ends, not before.
scan({ 1, 40, 5 }, { 2, 50, 3 })
game.advance(1)
game.unheld, game.clicked = 0, nil
row(1):click()
eq(game.clicked, nil, "no item searched during the reading")
commodity(1, 40, 5)
game.advance(1)
eq(game.unheld, 0, "the flip's read waits for the reading")
commodity(2, 50, 3)
game.advance(1)
eq(game.unheld, 1, "and is told at its end")
click(1)
row(1):click()
eq(game.clicked, nil, "nor while a quote is asked")
game.fire("COMMODITY_PRICE_UPDATED", 40, 200)
row(1):click()
eq(game.clicked .. ":" .. row(1).buy.text, "1:" .. L.vendorBuy, "then it searches the item and lets the quote go")
eq(ns.vendor.busy(), false, "which holds the flip's read no more")
game.unheld = 0
scan()
game.advance(1)
eq(game.unheld, 1, "a scan that finds nothing tells it too")

checkBids()
eq(game.failed, nil, "the tab always draws")
print(string.format("%d vendor assertions passed", passed))
