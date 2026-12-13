local _, ns = ...

-- The consumables' reading and purchases through the Vendor tab's flow: Scan.lua and Vendor.lua on tests/wow_stub.lua.
local game, L, C, vendor = ns.game, ns.L, ns.Core, ns.vendor

local passed = 0
local function eq(got, want, what)
  passed = passed + 1
  if got ~= want then error(string.format("%s: got %s, want %s", what, tostring(got), tostring(want)), 2) end
end

-- What UI.lua gives: price now and the stock of each item, the live listings kept for the house's scan.
local now, live = {}, {}
function ns.itemNow(id) return now[id] end
function ns.liveListings(house, id, levels) live[#live + 1] = house .. ":" .. id .. ":" .. levels[1][1] end
ns.refresh = ns.render

game.fire("ADDON_LOADED", "SeloStockpile")
C.consumablesInit(StockpileDB)
local saved = StockpileDB.consumables

-- Two consumables at an average market price of 100, a limit of 85 then, listed at 50.
local function start()
  game.fire("AUCTION_HOUSE_CLOSED")
  vendor.forget()
  game.advance(120)
  game.searched, game.sent, game.chat, live = {}, {}, {}, {}
  saved.pct, saved.items = 15, { { id = 1, target = 10 }, { id = 2, target = 10 } }
  for id = 1, 2 do now[id] = { held = 0, market = 100, current = 50, price = 50 } end
end
local function line(id)
  for _, r in ipairs(vendor.consumables()) do if r.id == id then return r end end
end
local function click(id, shown) vendor.buy(line(id).next, shown or 1) end
local function text(id) return (vendor.buyText(line(id).next)) end
local function enabled(id) return (select(2, vendor.buyText(line(id).next))) end
local function count(what)
  local n = 0
  for _, s in ipairs(game.sent) do if s.what == what then n = n + 1 end end
  return n
end
local function noted(want) return vendor.consumableNotes():find(want, 1, true) ~= nil end
local function commodity(id, ...)
  game.listings[id] = {}
  for i, l in ipairs({ ... }) do game.listings[id][i] = { unitPrice = l[1], quantity = l[2], numOwnerItems = l[3] or 0 } end
  game.fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
end
local function auctions(id, ...)   -- { buyout, quantity, auctionID, own }
  game.listings[id] = {}
  for i, a in ipairs({ ... }) do
    game.listings[id][i] = { buyoutAmount = a[1], quantity = a[2], auctionID = a[3], containsOwnerItem = a[4] }
  end
  game.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id })
end

-- A commodity: read, quoted, confirmed.
start()
eq(line(1).n .. ":" .. line(1).cost, "10:500", "not read: what is missing, at price now")
click(1)
eq(table.concat(game.searched, ",") .. ":" .. #game.sent, "1:0", "the first click reads the listings, and buys nothing")
eq(text(1), L.vendorWait, "its line says so")
eq(tostring(enabled(1)) .. ":" .. tostring(enabled(2)), "false:false", "no Buy during the reading")
click(2)
eq(#game.searched, 1, "nor another reading")
commodity(1, { 40, 5, 5 }, { 60, 4 }, { 80, 3 }, { 90, 50 })
eq(line(1).price .. ":" .. line(1).n .. ":" .. line(1).cost, "60:7:480", "the units of others at or under the limit")
eq(table.concat(live, ","), "Horde:1:60", "what was read goes back into the house's scan")
eq(text(1) .. ":" .. tostring(enabled(1)), L.vendorBuy .. ":true", "Buy again")
click(1)
eq(game.sent[1].what .. ":" .. game.sent[1][1] .. ":" .. game.sent[1][2], "quote:1:7", "the next asks the price")
eq(enabled(2), false, "no other purchase while it waits")
eq(vendor.busy(), true, "the flip's background read waits")
game.fire("COMMODITY_PRICE_UPDATED", 68, 480)
eq(text(1):find("Confirm 7", 1, true), 1, "quoted: confirm")
local hooked
hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function() hooked = ns.vendorBuying end)
click(1)
click(1)
eq(count("confirm") .. ":" .. game.sent[2][1] .. ":" .. game.sent[2][2], "1:1:7", "the next buys, once")
eq(hooked.id .. ":" .. hooked.n, "1:7", "the purchase hooks know the item and how many")
now[1].held = 7   -- Shopping.lua counts it
game.fire("COMMODITY_PURCHASE_SUCCEEDED")
eq(game.chat[1], string.format(L.consBought, 7, "item 1", C.money(480 / 7)), "bought: the chat line")
eq(next(StockpileDB.vendor.bought["Tester-Realm"] or {}), nil, "not in the Vendor tab's ledger")
local spent
for _, f in ipairs(game.frames) do spent = spent or f.text == string.format(L.vendorTotals, C.money(0), "|cff3fe03f" .. C.money(0, true) .. "|r") end
eq(spent, true, "nor in its totals")
eq(vendor.busy(), false, "nothing going on any more")
-- After a commodity's purchase its listings are read again before the next.
eq(line(1).n, 3, "what is still missing")
click(1)
eq(#game.searched .. ":" .. count("quote"), "2:1", "read again before the next purchase")
commodity(1, { 90, 50 })
eq(line(1).state .. ":" .. line(1).price, "dear:90", "what was read replaces price now")
eq(noted(string.format(L.consNone, "item 1")), true, "nothing at or under the limit: said")
vendor.forget()
eq(line(1).state .. ":" .. line(1).price, "buy:50", "Check prices: price now again")
eq(vendor.consumableNotes(), "", "and no note")

-- Two read one after the other: one click still buys the first, unless it has just taken its row.
start()
click(1)
commodity(1, { 60, 10 })
click(2)
commodity(2, { 60, 10 })
click(1, 0.2)
eq(#game.sent, 0, "a click as the line changes sends nothing")
vendor.forget()
click(1)
commodity(1, { 60, 10 })
click(2)
commodity(2, { 60, 10 })
click(1)
eq(#game.sent .. ":" .. tostring(game.sent[1] and game.sent[1][1]), "1:1", "read before another: one click asks its price")

-- A quote above the listed cost, or the limit lowered, the target lowered or the item removed meanwhile: never confirmed.
local function quoted(total)
  start()
  click(1)
  commodity(1, { 60, 5 }, { 80, 50 })
  click(1)
  game.fire("COMMODITY_PRICE_UPDATED", total / 10, total)
end
quoted(701)
eq(count("confirm") .. ":" .. tostring(vendor.busy()), "0:false", "a quote above the listed cost is dropped")
eq(noted(string.format(L.consFailed, "item 1")), true, "and said")
click(1)
eq(#game.searched, 2, "then read again")
quoted(700)
click(1)
eq(count("confirm"), 1, "at the listed cost it is bought")
for what, change in pairs({
  ["the limit lowered"] = function() saved.items[1].max = 79 end,
  ["the target lowered"] = function() saved.items[1].target = 9 end,
  ["stock arrived"] = function() now[1].held = 1 end,
  ["the item removed"] = function() table.remove(saved.items, 1) end,
}) do
  quoted(700)
  local stale = line(1).next
  change()
  vendor.buy(stale, 1)
  eq(count("confirm") .. ":" .. tostring(vendor.busy()), "0:false", what .. " between quote and confirm: dropped")
end
quoted(700)
saved.items[1].target = 9
eq(text(1) .. ":" .. tostring(vendor.busy()) .. ":" .. line(1).n, "Buy:false:9", "shown again, the quote is let go")
eq(count("confirm") .. ":" .. #game.searched .. ":" .. line(1).price, "0:1:60", "and what was read kept")
quoted(700)
saved.items[1].max = 80
click(1)
eq(count("confirm"), 1, "a limit at the dearest unit still buys")
game.fire("COMMODITY_PURCHASE_FAILED")
eq(noted(string.format(L.consFailed, "item 1")), true, "refused: said")
eq(#game.chat, 0, "and not counted as bought")
quoted(700)
vendor.forget(1)
eq(vendor.busy(), false, "its reading forgotten, the quote is let go")

-- No answer to the quote, then no answer to the reading; its late answer is never another commodity's.
start()
click(1)
commodity(1, { 60, 10 })
click(1)
game.advance(11)
eq(tostring(noted("no answer")) .. ":" .. tostring(enabled(1)), "true:true", "a quote with no answer is let go")
click(2)
commodity(2, { 60, 20 })
click(2)
eq(count("quote"), 1, "no other commodity quoted while the late answer may come")
start()
click(1)
game.advance(6)
eq(tostring(noted("no answer")) .. ":" .. text(1) .. ":" .. tostring(enabled(1)), "true:Buy:true", "a reading with no answer")

-- Auctions: one click buys the cheapest that fits what is missing, at its buyout; then the next one.
start()
click(1)
auctions(1, { 200, 20, 11 }, { 250, 5, 12 }, { 180, 3, 13 }, { 240, 3, 14 }, { 100, 2, 15, true }, { 171, 2, 16 })
eq(line(1).n .. ":" .. line(1).cost, "8:430", "those at or under the limit that fit, the biggest and one's own left out")
eq(line(1).price, 50, "their lowest price")
click(1, 0.2)
eq(#game.sent, 0, "a click as the line changes never buys")
click(1)
eq(game.sent[1][1] .. ":" .. game.sent[1][2], "12:250", "the next buys the cheapest at its buyout")
now[1].held = 5
game.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 12)
eq(game.chat[1], string.format(L.consBought, 5, "item 1", C.money(50)), "bought: the chat line")
eq(line(1).n .. ":" .. #game.searched, "3:1", "the next one, with no new reading")
click(1)
eq(game.sent[2][1], 13, "is bought by the next click")
game.fire("AUCTION_HOUSE_SHOW_ERROR")
eq(tostring(noted(string.format(L.consFailed, "item 1"))) .. ":" .. line(1).next.auctionID, "true:14", "refused: said, the next auction takes its place")
start()
click(1)
auctions(1)
eq(line(1).state .. ":" .. tostring(line(1).price), "unlisted:nil", "none listed by others")

-- The house closed midway.
start()
click(1)
commodity(1, { 60, 10 })
click(1)
game.fire("COMMODITY_PRICE_UPDATED", 60, 600)
click(1)
game.fire("AUCTION_HOUSE_CLOSED")
eq(tostring(noted(string.format(L.consFailed, "item 1"))) .. ":" .. tostring(vendor.busy()), "true:false", "closed while buying: said")
eq(line(1).price, 50, "what was read is forgotten")
game.fire("COMMODITY_PURCHASE_SUCCEEDED")
eq(#game.chat, 0, "a late answer counts nothing")
start()
click(1)
game.fire("AUCTION_HOUSE_CLOSED")
local house = ns.house
function ns.house() end
click(1)
eq(tostring(enabled(1)) .. ":" .. #game.searched, "false:1", "closed: Buy disabled")
ns.house = house

-- Busy or poor: nothing sent, the line stays.
start()
click(1)
commodity(1, { 60, 10 })
game.ready = false
click(1)
game.ready = true
local getMoney = GetMoney
function GetMoney() return 599 end
click(1)
GetMoney = getMoney
eq(#game.sent .. ":" .. game.chat[1] .. ":" .. game.chat[2], "0:" .. L.vendorBusy .. ":" .. L.vendorNoMoney, "busy, then no gold")

-- One purchase at a time between the two lists.
local function button(want)
  for _, f in ipairs(game.frames) do
    if f.text and f.scripts.OnClick and f.text:find(want, 1, true) then return f end
  end
  error("no button " .. want, 2)
end
start()
ns.render()
button(L.vendorScan):click()
game.afterBrowse({ { itemKey = { itemID = 3 }, minPrice = 40, totalQuantity = 5 } })
eq(enabled(1), false, "no Buy during the Vendor tab's reading")
click(1)
eq(table.concat(game.searched, ","), "3", "nor a reading")
commodity(3, { 40, 5 })
game.advance(1)
game.rows[1].buy:click()
eq(count("quote") .. ":" .. tostring(enabled(1)), "1:false", "a Vendor purchase waiting blocks it")
game.fire("COMMODITY_PRICE_UPDATED", 40, 200)
click(1)
eq(#game.searched .. ":" .. count("confirm"), "2:0", "a Vendor quote left open is let go by its Buy")
commodity(1, { 60, 10 })
click(1)
eq(tostring(game.rows[1].buy.enabled) .. ":" .. game.sent[2][1], "false:1", "its purchase waiting blocks the Vendor tab's")
game.fire("COMMODITY_PRICE_UPDATED", 60, 600)
button("Buy all"):click()
eq(count("confirm"), 0, "Buy all never confirms a consumable")
eq(game.sent[#game.sent][1], 3, "it buys the Vendor tab's first line")
game.fire("COMMODITY_PRICE_UNAVAILABLE")
eq(vendor.consumableNotes(), "", "the Vendor tab's note is its own")
eq(game.failed, nil, "the Vendor tab always draws")

print(string.format("%d consumables assertions passed", passed))
