local _, ns = ...

-- Pure logic, no frame and no WoW API: money is copper.
local Core = {}
ns.Core = Core

local CUT = 0.95             -- what reaches you after the 5% auction house cut
local SUGGEST_BUY, SUGGEST_SELL = 0.85, 1.2   -- "Suggest from TSM": buy under 85%, sell over 120% of market value
local GAUGE_BUY, GAUGE_SPAN = 0.30, 0.42      -- on the gauge, buy under sits at 30% and sell over at 72%
local NEAR_SHOWN = 3         -- items in the "Almost there" strip
Core.CUT = CUT

local floor, max, min, format = math.floor, math.max, math.min, string.format
local GOLD, SILVER, COPPER = "|cffffd100g|r", "|cffc8c8d0s|r", "|cffe8954cc|r"

-- fn behind a burst of events: however many calls, it runs at most once every seconds, after the first (after: C_Timer.After).
function Core.soon(after, seconds, fn)
  local queued
  return function()
    if queued then return end
    queued = true
    after(seconds, function()
      queued = nil
      fn()
    end)
  end
end

local function thousands(n)
  local s = format("%d", n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end
Core.thousands = thousands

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

-- Plain money for an input: "1g 48s 75c", zero parts left out.
function Core.moneyText(copper)
  local c = floor(copper + 0.5)
  local parts = {}
  if c >= 10000 then parts[#parts + 1] = format("%dg", floor(c / 10000)) end
  if floor(c / 100) % 100 > 0 then parts[#parts + 1] = format("%ds", floor(c / 100) % 100) end
  if c % 100 > 0 or c == 0 then parts[#parts + 1] = format("%dc", c % 100) end
  return table.concat(parts, " ")
end

-- The price editor and the Rules card: "1g 49s", "58s", "2g10s5c", or a bare number of gold ("1.49"); nil when anything
-- else is typed. bare: what a bare number counts, in copper (the sell panel's Core.parsePrice: 1, and no decimals).
function Core.parseMoney(text, bare)
  if not text then return nil end
  local s = text:gsub("^%s+", ""):gsub("%s+$", "")
  local n = tonumber(s:match(bare and "^%d+$" or "^%d+%.?%d*$") or "")
  if n then return floor(n * (bare or 10000) + 0.5) end
  local total, unit = 0, { g = 10000, s = 100, c = 1 }
  local rest = s:gsub("(%d+)%s*([gsc])", function(n, u)
    total = total + tonumber(n) * unit[u]
    return ""
  end)
  if s == "" or rest:match("%S") then return nil end
  return total
end

-- A sell panel's price (post confirmation, Sell recap): "1s99c", "1g 2s 3c", or a bare number of copper ("199").
function Core.parsePrice(text) return Core.parseMoney(text, 1) end

-- Bands -----------------------------------------------------------------------

-- nil when the bands can be saved, else the reason: a key of ns.L.
function Core.bandError(buy, sell, target)
  if not buy or buy <= 0 then return "badBuy" end
  if not sell or sell <= 0 then return "badSell" end
  if buy >= sell then return "badOrder" end
  if sell * 95 <= buy * 100 then return "badCut" end   -- integers: sell after the cut must pay more than buy
  if not target or target < 0 then return "badTarget" end
end

-- One round trip, after the cut: copper each and ratio against the buy price.
function Core.margin(buy, sell)
  local each = sell * CUT - buy
  return each, each / buy
end

-- The average market price: TSM's market value, else its region average.
function Core.average(market, region) return market or region end

function Core.suggest(market, region)
  local base = Core.average(market, region)
  if not base then return nil end
  return floor(base * SUGGEST_BUY + 0.5), floor(base * SUGGEST_SELL + 0.5)
end

-- A price reset over rows (those held nowhere only, with unheld): { list = { { entry, buy, sell } } to change, locked = the
-- locked items of those rows, kept }. An item without a suggestion, whose suggestion would not pay after the cut, or
-- already at it is in neither; a missing target stays missing.
function Core.resetPlan(rows, unheld)
  local plan = { list = {}, locked = 0 }
  for _, r in ipairs(rows) do
    local e = r.entry
    if not unheld or r.held == 0 then
      local buy, sell = Core.suggest(r.market, r.region)
      if e.locked then
        plan.locked = plan.locked + 1
      elseif not Core.bandError(buy, sell, 0) and (e.buyUnder ~= buy or e.sellOver ~= sell) then
        plan.list[#plan.list + 1] = { entry = e, buy = buy, sell = sell }
      end
    end
  end
  return plan
end

-- Returns how many items changed.
function Core.resetApply(plan)
  for _, c in ipairs(plan.list) do c.entry.buyUnder, c.entry.sellOver = c.buy, c.sell end
  return #plan.list
end

function Core.gaugePos(price, buy, sell)
  return max(0, min(1, GAUGE_BUY + GAUGE_SPAN * (price - buy) / (sell - buy)))
end

-- Market indicator ------------------------------------------------------------

-- Gaps are of the usual price, days are days of sales.
local MARKET = { near = 0.05, hot = 0.15, hotDays = 1, goodDays = 3, trap = 0.5, trapRate = 0.1, trapSold = 1 }

-- What is listed at or under price, from a scan's price levels; 0 without them.
function Core.ahead(levels, price)
  local n = 0
  for _, l in ipairs(levels or {}) do
    if l[1] <= price then n = n + l[2] end
  end
  return n
end

-- cur: current lowest buyout; usual: average sale price; sold: sold per day; rate: sale rate; qty: what is to sell; ahead:
-- what is listed at or under cur. { kind, gap, days (nil when nothing sells), cur, usual, sold, rate }, nil without prices.
-- kind: "trap", "cheap", "normal", "hot", "good" or "slow".
function Core.market(cur, usual, sold, rate, qty, ahead)
  if not (cur and usual and usual > 0) then return nil end
  local m = { gap = (cur - usual) / usual, sold = sold, rate = rate, cur = cur, usual = usual }
  if sold and sold > 0 then m.days = (qty + ahead) / sold end
  if m.gap > MARKET.trap and ((rate and rate < MARKET.trapRate) or (sold and sold < MARKET.trapSold)) then
    m.kind = "trap"
  elseif m.gap <= -MARKET.near then
    m.kind = "cheap"
  elseif m.gap < MARKET.near then
    m.kind = "normal"
  elseif m.days and m.days <= MARKET.hotDays and m.gap >= MARKET.hot then
    m.kind = "hot"
  elseif m.days and m.days <= MARKET.goodDays then
    m.kind = "good"
  else
    m.kind = "slow"
  end
  return m
end

-- Rows ------------------------------------------------------------------------

-- A batch: the one saved for the item, else about one day of sales, at least 20, at most what is held.
function Core.batchSize(saved, sold, held)
  return saved or min(max(20, floor((sold or 0) + 0.5)), held)
end

-- e: held (all characters, auctions included), posted (on the auction house), bags (this character), bank, price now,
-- current (the lowest buyout listed, nil when none is: no buy, price is then the market value), paid
-- each, buyUnder, sellOver, target, sold (per day), batch (saved), listed (this character's own auctions of the item, nil
-- while unknown).
-- signal: "none" (no price), "set" (no bands), "buy", "sell" or "wait".
function Core.row(e)
  local r = { held = e.held, bags = e.bags, bank = e.bank, price = e.price, paid = e.paid,
    buyUnder = e.buyUnder, sellOver = e.sellOver, target = e.target, sold = e.sold, listed = e.listed }
  local held, price, buy, sell = e.held, e.price, e.buyUnder, e.sellOver
  if price then
    r.worth = held * price * CUT
    if r.paid then r.paidAll = held * r.paid; r.profit = r.worth - r.paidAll end
  elseif r.paid then
    r.paidAll = held * r.paid
  end
  local unposted = held - (e.posted or 0)   -- goods already on the auction house are not asked again
  r.indicator = Core.market(e.current, e.usual, e.sold, e.rate, max(0, unposted), e.ahead or 0)
  if not price then r.signal = "none"; return r end
  if not (buy and sell) then r.signal = "set"; return r end
  r.gauge = Core.gaugePos(price, buy, sell)
  local kind = r.indicator and r.indicator.kind
  if price >= sell and unposted > 0 and kind ~= "trap" then   -- a trap's price will not hold: no sell
    -- one batch listed at a time: post what tops the listed up to a batch, from the bags; slow: one batch in all, before
    -- the price falls back
    r.batch = Core.batchSize(e.batch, e.sold, held)
    local n = kind == "slow" and min(unposted, r.batch) or unposted
    r.signal, r.n = "sell", n
    r.post = max(0, min(r.batch - (e.listed or 0), e.bags))
    r.band = (price - sell) / sell
    r.worthN = n * price * CUT
    if r.paid then r.gain = r.worthN - n * r.paid end
  elseif e.current and price <= buy and r.target and held < r.target then
    r.signal, r.n = "buy", r.target - held
    r.band = (price - buy) / buy
    r.cost = r.n * price
    r.gain = r.n * (sell * CUT - price)
  else
    r.signal = "wait"
    if e.current and r.target and held < r.target then r.near, r.nearKind = (price - buy) / buy, "buy" end
    if unposted > 0 and price < sell and (not r.near or (sell - price) / sell < r.near) then r.near, r.nearKind = (sell - price) / sell, "sell" end
  end
  return r
end

-- Where the goods not in the bags are, for a Goods line's Sell: { { place, n }, ... } in this order, empty places left
-- out. d: the counts read from TSM (bank, mail: this character's; alts: other characters'; warbank; posted: auctions).
function Core.whereHeld(d)
  local out = {}
  for _, k in ipairs({ "bank", "mail", "alts", "warbank", "posted" }) do
    if (d[k] or 0) > 0 then out[#out + 1] = { k, d[k] } end
  end
  return out
end

-- The batch typed on a sell card: a whole number from 1; nil when it does not read.
function Core.batchQty(text)
  local n = tonumber(text or "")
  if n and n >= 1 and floor(n) == n then return n end
end

-- This character's own auctions (GetOwnedAuctionInfo results), still listed, summed by item: { [itemID] = quantity }.
function Core.owned(infos)
  local t = {}
  for _, a in ipairs(infos) do
    if a.status ~= 1 and a.itemKey then   -- 1: sold, its gold waiting in the mail
      local id = a.itemKey.itemID
      t[id] = (t[id] or 0) + (a.quantity or 1)
    end
  end
  return t
end

-- What is listed now: the last read of the own auctions (by item) plus the posts made since that the server may not show
-- yet (pending: { id, n, at }), counted twice at worst (safe: a batch is offered late, never twice); a post 5 s old or
-- more is dropped from pending, the reads since trusted with or without it
-- (posted, or failed). The read is not changed.
local PENDING_FOR = 5
Core.PENDING_FOR = PENDING_FOR
function Core.listedNow(read, pending, now)
  local t = {}
  for id, n in pairs(read) do t[id] = n end
  for i = #pending, 1, -1 do
    local p = pending[i]
    if now - p.at >= PENDING_FOR then table.remove(pending, i) else t[p.id] = (t[p.id] or 0) + p.n end
  end
  return t
end

-- The next action among the sell deals, in their order: { post = row } for the first with a batch due, else
-- { wait = row } for the first with a batch still listed, else nil (nothing left in the bags).
function Core.nextBatch(sells)
  local wait
  for _, r in ipairs(sells) do
    if r.post > 0 then return { post = r } end
    if not wait and r.bags > 0 then wait = r end
  end
  return wait and { wait = wait }
end

-- When to come back: the hours the listed take to sell at the day's pace, 1 to 24 (posts last 24 h); nil without pace.
function Core.comeBack(listed, sold)
  if not sold or sold <= 0 then return nil end
  return max(1, min(24, math.ceil(listed * 24 / sold)))
end

-- Post confirmation -------------------------------------------------------------

-- A live lowest (a post's search) is called live this long; a scan older than this, with no live search, asks a
-- second click before posting.
local POST_FRESH = 15 * 60

-- What a post asks each: whole copper, at least 1c (WoW Forever prices commodities in copper, unlike retail).
function Core.unitPrice(price) return max(1, floor(price)) end

-- Every price Stockpile proposes under the live lowest: 1 copper under, at least 1c (75s gives 74s 99c).
function Core.undercut(lowest) return max(1, lowest - 1) end

-- The live lowest of a scan item ({ lowest, quantity, depth, read at }) read under POST_FRESH ago, else nil.
function Core.freshLowest(it, now)
  return it and it[4] and now - it[4] < POST_FRESH and it[1] or nil
end

-- The price the confirmation proposes for planned, whether it undercuts the live lowest (live: nil when none is listed
-- by others), and whether posting asks a second click: the search failed (searched false) and the item's scan is older
-- than POST_FRESH, or there is none (age nil).
function Core.postCheck(planned, searched, live, age)
  local under = (searched and live and planned > live) and true or false
  local stale = (not searched and (not age or age > POST_FRESH)) and true or false
  return under and Core.undercut(live) or planned, under, stale
end

-- The red line of a planned price above the live lowest: both named, then the price proposed.
function Core.underText(planned, live)
  return format(ns.L.warnUnder, Core.money(planned), Core.money(live), Core.money(Core.undercut(live)))
end

local RANK = { sell = 1, buy = 2, wait = 3, set = 4, none = 5 }

-- Sell, then Buy, the biggest gain first; then Wait, the nearest first; then Set prices; then no price.
function Core.sortGoods(rows)
  for i, r in ipairs(rows) do r.index = i end
  table.sort(rows, function(a, b)
    if RANK[a.signal] ~= RANK[b.signal] then return RANK[a.signal] < RANK[b.signal] end
    local ga, gb, na, nb = a.gain or 0, b.gain or 0, a.near or math.huge, b.near or math.huge
    if ga ~= gb then return ga > gb end
    if na ~= nb then return na < nb end
    return a.index < b.index
  end)
  return rows
end

-- A profit column's next order on a click: the default order, then biggest first ("desc"), then smallest first ("asc").
function Core.nextSort(dir)
  return (dir == nil and "desc") or (dir == "desc" and "asc") or nil
end

-- The rows ordered by field, "desc" or "asc", as a copy; rows without it last; ties keep the rows' order; no dir: rows.
function Core.sortBy(rows, field, dir)
  if not dir then return rows end
  local out, at = {}, {}
  for i, r in ipairs(rows) do out[i], at[r] = r, i end
  table.sort(out, function(a, b)
    local x, y = a[field], b[field]
    if (x == nil) ~= (y == nil) then return y == nil end
    if x ~= nil and x ~= y then
      if dir == "asc" then return x < y end
      return x > y
    end
    return at[a] < at[b]
  end)
  return out
end

-- Goods' order, { field = "profit", "name" or "held", dir }, nil for the list's own: after a click on a field's header, its
-- first direction (A to Z, else biggest first), then the other, then none.
function Core.goodsSort(sort, field)
  local first, second = "desc", "asc"
  if field == "name" then first, second = second, first end
  if not sort or sort.field ~= field then return { field = field, dir = first } end
  if sort.dir == first then return { field = field, dir = second } end
end

-- The saved Goods order: a former one, "desc" or "asc", was the profit's.
function Core.savedSort(v)
  if type(v) == "string" then return { field = "profit", dir = v } end
  return v
end

-- Goods' rows in that order, as Core.sortBy does; nameOf(row): the item's name, nil while the game has not loaded it.
function Core.sortGoodsBy(rows, sort, nameOf)
  if not sort then return rows end
  if sort.field == "name" then
    for _, r in ipairs(rows) do
      local name = nameOf(r)
      r.name = name and name:lower()
    end
  end
  return Core.sortBy(rows, sort.field, sort.dir)
end

-- An item's sub-tab, from C_Item.GetItemInfo's quality, equip slot and bind type: "equipment" (equippable, binds when
-- equipped, uncommon to epic) or "components"; nil while the game has not loaded it.
function Core.itemKind(quality, slot, bind)
  if not quality then return nil end
  local worn = slot and slot ~= "" and not slot:find("NON_EQUIP", 1, true)
  return worn and bind == 2 and quality >= 2 and quality <= 4 and "equipment" or "components"
end

-- The rows of each sub-tab, in their order; kindOf(row): Core.itemKind's, a row without one in all alone.
function Core.byKind(rows, kindOf)
  local t = { all = rows, equipment = {}, components = {} }
  for _, r in ipairs(rows) do
    local list = t[kindOf(r)]
    if list then list[#list + 1] = r end
  end
  return t
end

-- The cards, the Deals badge and the "Almost there" strip, over rows already sorted or not.
function Core.summary(rows)
  local t = { buys = 0, sells = 0, buyCost = 0, buyGain = 0, sellWorth = 0, sellGain = 0, worth = 0, paid = 0,
    profit = 0, profitPaid = 0, priced = false, near = {} }
  for _, r in ipairs(rows) do
    if r.signal == "buy" then
      t.buys, t.buyCost, t.buyGain = t.buys + 1, t.buyCost + r.cost, t.buyGain + r.gain
    elseif r.signal == "sell" then
      t.sells, t.sellWorth, t.sellGain = t.sells + 1, t.sellWorth + r.worthN, t.sellGain + (r.gain or 0)
    elseif r.signal == "wait" and r.near then
      t.near[#t.near + 1] = r
    end
    if r.worth then t.priced, t.worth = true, t.worth + r.worth end
    if r.paidAll then t.paid = t.paid + r.paidAll end
    if r.profit then t.profit, t.profitPaid = t.profit + r.profit, t.profitPaid + r.paidAll end
  end
  t.pct = t.profitPaid > 0 and t.profit / t.profitPaid or nil
  table.sort(t.near, function(a, b) return a.near < b.near end)
  for i = #t.near, NEAR_SHOWN + 1, -1 do t.near[i] = nil end
  return t
end

-- Flip ------------------------------------------------------------------------

local FLIP_CAP, FLIP_DAYS, SCAN_OLD = 1.2, 3, 2 * 3600   -- target capped at avg sale +20%, buy ~3 days of sales, scan old after 2 h
-- shortcut: a price depth keeps 20 levels, more than 3 days of sales reach; raise it if flips are missed.
local DEPTH_LEVELS = 20

-- Browse rows of a scan, folded per item: { [itemID] = { lowest buyout each, quantity listed } } and the item count; the
-- price depth, when searched, joins as a third field (depthAdd).
-- shortcut: gear variants fold under their base itemID.
function Core.fold(rows)
  local items, count = {}, 0
  for _, row in ipairs(rows) do
    local key, p, q = row.itemKey, row.minPrice, row.totalQuantity
    if key and (key.battlePetSpeciesID or 0) == 0 and p and p > 0 and q and q > 0 then   -- every pet shares the cage's id
      local it = items[key.itemID]
      if it then
        it[1], it[2] = min(it[1], p), it[2] + q
      else
        items[key.itemID], count = { p, q }, count + 1
      end
    end
  end
  return items, count
end

-- One listing of an item search folded into its price levels { { price each, quantity }, ... }, cheapest first, equal
-- prices merged; the shopping list's depth search records it through it.
function Core.depthAdd(levels, price, quantity)
  if not (price and price > 0 and quantity and quantity > 0) then return levels end
  for i, l in ipairs(levels) do
    if l[1] == price then l[2] = l[2] + quantity; return levels end
    if l[1] > price then
      table.insert(levels, i, { price, quantity })
      levels[DEPTH_LEVELS + 1] = nil
      return levels
    end
  end
  if #levels < DEPTH_LEVELS then levels[#levels + 1] = { price, quantity } end
  return levels
end

-- A rescan's items, in id order: those of the house's last scan.
function Core.rescanIds(items)
  local ids = {}
  for id in pairs(items) do ids[#ids + 1] = id end
  table.sort(ids)
  return ids
end

-- A batch's search (ids) folded into a rescan's items: each item listed takes its new lowest buyout and quantity, one
-- no longer listed drops out. Returns how many of the batch are listed.
function Core.rescanMerge(items, ids, rows)
  local got, n = Core.fold(rows), 0
  for _, id in ipairs(ids) do
    items[id] = got[id]
    if got[id] then n = n + 1 end
  end
  return n
end

-- The ids found no longer listed by rescans since the whole scan, { [id] = when }: those of last, the house's scan before
-- this rescan, and the ones it listed that items, the rescan's, do not. Gear is 0, unknown: a rescan does not find what is
-- listed only as variants.
function Core.rescanGone(last, items, now, isGear)
  local gone = {}
  for id, at in pairs(last.gone or {}) do gone[id] = at end
  for id in pairs(last.items) do
    if not items[id] then gone[id] = isGear(id) and 0 or now end
  end
  return gone
end

-- The game answers no more than SEARCH_MAX item searches in SEARCH_WINDOW seconds (TradeSkillMaster keeps to it on this
-- client too) and drops the others: the seconds to wait before one more, keeping some of them for a click. times: when
-- each was sent, oldest first, those out of the window dropped here.
local SEARCH_MAX, SEARCH_WINDOW = 100, 60
function Core.searchWait(times, now, keep)
  while times[1] and now - times[1] >= SEARCH_WINDOW do table.remove(times, 1) end
  local oldest = times[#times - (SEARCH_MAX - keep) + 1]
  return oldest and oldest + SEARCH_WINDOW - now or 0
end

-- The item a depth search reads next, brought to wanted[done + 1]: first (asked by a click, searched again when its last
-- search got no answer), else the first the game knows (known(id)), else the next one.
function Core.searchNext(wanted, done, first, known)
  local at = done + 1
  for i = done + 1, #wanted do
    if first and wanted[i] == first or not first and known(wanted[i]) then at = i; break end
  end
  if first and wanted[at] ~= first then
    table.insert(wanted, at, first)
  elseif at > done + 1 then
    table.insert(wanted, done + 1, (table.remove(wanted, at)))
  end
  return wanted[done + 1]
end

-- "scanned 25 min ago", and whether the scan is old.
function Core.scanAge(seconds)
  local L, m = ns.L, floor(seconds / 60)
  local h, text = floor(m / 60), nil
  if m < 1 then text = L.ageNow
  elseif h < 1 then text = format(L.ageMin, m)
  elseif h < 24 then text = format(L.ageHour, h, m % 60)
  else text = format(L.ageDay, floor(h / 24)) end
  return text, seconds >= SCAN_OLD
end

-- An item's lowest buyout now and where it comes from (a key of ns.L): the faction house's scan, or a live search since,
-- while it is newer than TSM's (tsmLowest): made since the UI loaded (loaded), when TSM's data loads too, or under
-- SCAN_WINS ago, an estimate: TSM does not tell its data's age; else TSM's. nil when such a scan does not list the item:
-- a whole one (scan.full, its time, kept by the rescans after it), or a rescan that searched it (scan.gone).
local SCAN_WINS = 30 * 60
function Core.currentLowest(scan, id, now, loaded, tsmLowest)
  local it = scan and scan.items[id]
  local at = it and (it[4] or scan.time) or scan and (scan.gone and scan.gone[id] or scan.full)
  if at and (at >= loaded or now - at < SCAN_WINS) then
    return it and it[1], Core.freshLowest(it, now) and "srcLive" or "srcScan"
  end
  return tsmLowest, "srcTsmMin"
end

-- What Sell proposes, 1 copper under lowest: live, the lowest others list now (no source), else, when nothing was read,
-- what price now takes, of scan, the house of the sale's: its lowest, TSM's min buyout or TSM's market value. { lowest,
-- price, source (a key of ns.L), age (of the scan's price) }, empty when none has a price.
function Core.sellPrice(live, scan, id, now, loaded, tsmLowest, market)
  if live then return { lowest = live, price = Core.undercut(live) } end
  local lowest, source = Core.currentLowest(scan, id, now, loaded, tsmLowest)
  if not lowest then lowest, source = market, "srcTsmMarket" end
  if not lowest then return {} end
  return { lowest = lowest, price = Core.undercut(lowest), source = source,
    age = source == "srcScan" and now - (scan.items[id][4] or scan.time) or nil }
end

function Core.perDay(n)
  if n < 10 then return format("%.1f", floor(n * 10 + 0.5) / 10) end
  return format("%d", floor(n + 0.5))
end

-- A sale rate, to two decimals wherever it shows: "0.45".
function Core.saleRate(rate) return format("%.2f", rate) end

-- Sold per day, then the sale rate in parentheses when known: "3.6 (0.45)".
function Core.soldRate(sold, rate)
  return Core.perDay(sold) .. (rate and " (" .. Core.saleRate(rate) .. ")" or "")
end

-- An item's region sales wherever its average market price shows: "3.6 (0.45)", "—" for each TradeSkillMaster lacks.
function Core.sales(sold, rate)
  if not (sold or rate) then return "—" end
  return (sold and Core.perDay(sold) or "—") .. " (" .. (rate and Core.saleRate(rate) or "—") .. ")"
end

-- A rule typed in the Rules card, nil when it does not read: sold per day and percent as numbers, gold as money.
function Core.ruleValue(key, text)
  local v
  if key == "gold" then v = Core.parseMoney(text) else v = tonumber(text) end
  if v and v >= 0 then return v end
end

-- The target sell price, and its cap: the faction house's lowest buyout, at most FLIP_CAP times the average sale price.
local function flipTarget(lowest, avg)
  local cap = floor(avg * FLIP_CAP)
  return min(lowest, cap), cap
end

-- bw, home: folded scans; rules: sold (per day), pct (profit each, of the Blackwater price), gold (copper, on the line);
-- stats(itemID): average sale price, sold per day and sale rate, nil when unknown.
-- Every Blackwater item lands in one place: a flip, dear (not cheaper than the target), slow or low (profit too low).
function Core.flips(bw, home, rules, stats)
  local t = { list = {}, spend = 0, profit = 0, dear = 0, slow = 0, low = 0 }
  for id, b in pairs(bw) do
    -- a depth read since the scan: its cheapest, not the scan's lowest, bought out since maybe
    local h, buy, listed = home[id], b[3] and b[3][1][1] or b[1], b[2]
    if not h or buy >= h[1] then
      t.dear = t.dear + 1
    else
      local avg, sold, rate = stats(id)
      if not (avg and sold) or sold < rules.sold then
        t.slow = t.slow + 1
      else
        local target, cap = flipTarget(h[1], avg)
        local days = max(1, floor(sold * FLIP_DAYS))
        if buy >= target then
          t.dear = t.dear + 1
        else
          -- The listings, cheapest first, up to the highest price that still makes the profit each; no depth read
          -- counts the whole quantity listed at the lowest, capped at the days of sales (Read price depth refines it).
          local levels = b[3] or { { buy, listed } }
          local n, cost, used, top = 0, 0, 0, buy
          for _, l in ipairs(levels) do
            local p = l[1]
            if n >= days or (target * CUT - p) * 100 < rules.pct * p then break end
            local q = min(l[2], days - n)
            n, cost, used, top = n + q, cost + q * p, used + 1, p
          end
          local total = n * target * CUT - cost
          if n == 0 or total < rules.gold then
            t.low = t.low + 1
          else
            local m = Core.market(h[1], avg, sold, rate, n, h[2])   -- days: what is listed at home, plus what is bought
            t.list[#t.list + 1] = { id = id, buy = buy, top = top, listed = listed, home = h[1], homeListed = h[2],
              target = target, capped = cap < h[1], cap = cap, avg = avg, sold = sold, rate = rate, each = total / n, pct = total / cost,
              n = n, days = days, all = n < days, single = b[3] ~= nil and used == 1 and n < days, blind = b[3] == nil, cost = cost, total = total,
              indicator = m, kind = Core.flipKind(m) }
            t.spend, t.profit = t.spend + cost, t.profit + total
          end
        end
      end
    end
  end
  table.sort(t.list, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return a.id < b.id
  end)
  return t
end

-- TradeSkillMaster group import string, in TSM's plain group list format ("group:{path}", then item strings, comma
-- separated): one item per id; nil without ids, as TSM refuses a list without items.
function Core.tsmImport(ids)
  if #ids == 0 then return nil end
  local parts = { "group:Selo Stockpile" }
  for _, id in ipairs(ids) do parts[#parts + 1] = format("i:%d", id) end
  return table.concat(parts, ",")
end

-- Flip ------------------------------------------------------------------------
-- A line: { id, n (quantity to buy), max (most to pay each, copper), bought, spent (copper), toSend (what Collect found in
-- the bags, up to bought), sent (mailed to the alt), received (on the alt), posted }.
-- The flip (StockpileDB.shopping): { lines, step (1 Buy, 2 Collect, 3 Send, 4 Receive, 5 Sell, 6 done; nil: none), base
-- (the alt's bag counts when it first saw Receive), untracked ({ [id] = true }: stopped tracking on Goods since it started) };
-- a line also keeps held (the buyer's bags at the start) and unknown
-- (a purchase whose price was not read), target (the target sell price) and each (the profit each the flip computed, after
-- the cut), both following the faction house's last scan (Core.flipRetarget), and live (the price Sell proposed for it
-- since). home: the realm and faction the flip sells at (nil: started before it was kept, and nothing sold since).

function Core.listFind(lines, id)
  for i, line in ipairs(lines) do
    if line.id == id then return line, i end
  end
end

-- An item already listed keeps its line as it is.
function Core.listAdd(lines, id, n, maxEach)
  local line = Core.listFind(lines, id)
  if line then return line end
  line = { id = id, n = n, max = maxEach, bought = 0, spent = 0, toSend = 0, sent = 0, received = 0, posted = 0 }
  lines[#lines + 1] = line
  return line
end

-- A purchase of a listed item; nil when the item is not listed. Buying over the quantity still counts.
function Core.listBuy(lines, id, qty, paid)
  local line = Core.listFind(lines, id)
  if not line then return nil end
  line.bought, line.spent = line.bought + qty, line.spent + (paid or 0)
  if not paid then line.unknown = true end   -- a price not read: the paid each is unknown
  return line
end

function Core.listDone(line) return line.bought >= line.n end

-- nil with nothing bought, or a purchase whose price was not read.
function Core.paidEach(line) return line.bought > 0 and not line.unknown and line.spent / line.bought or nil end

-- The flip indicator: trap on a fake home price, else quick within a day of sales, good within 3, slow longer or unknown.
function Core.flipKind(m)
  if m and m.kind == "trap" then return "trap" end
  local days = m and m.days
  if days and days <= MARKET.hotDays then return "quick" end
  if days and days <= MARKET.goodDays then return "good" end
  return "slow"
end

-- The flips ticked (picks: { [id] = true }), in the list's order: rows, items to buy, cost and profit.
function Core.picked(list, picks)
  local t = { rows = {}, items = 0, spend = 0, profit = 0 }
  for _, r in ipairs(list) do
    if picks[r.id] then
      t.rows[#t.rows + 1] = r
      t.items, t.spend, t.profit = t.items + r.n, t.spend + r.cost, t.profit + r.total
    end
  end
  return t
end

local function keepLines(fl, test)
  for i = #fl.lines, 1, -1 do
    if not test(fl.lines[i]) then table.remove(fl.lines, i) end
  end
end

-- The rows whose item is not in the flip.
function Core.flipNew(fl, rows)
  local out = {}
  for _, r in ipairs(rows) do
    if not Core.listFind(fl.lines, r.id) then out[#out + 1] = r end
  end
  return out
end

-- Adds the rows not in the flip at the Buy step, or at Collect, which then goes back to Buy with its counts; from Send on
-- the goods are on their way. Each line keeps what the bags held then (held), so that Collect counts only what came
-- since; have gives nil on the alt, whose bags are not the buyer's (flipHeld then). Returns the lines added.
function Core.flipAdd(fl, rows, have)
  if fl.step ~= 1 and fl.step ~= 2 then return 0 end
  local new = Core.flipNew(fl, rows)
  for _, r in ipairs(new) do
    local l = Core.listAdd(fl.lines, r.id, r.n, r.top)
    l.held, l.target, l.each = have(r.id), r.target, r.each
    if fl.base then fl.base[r.id] = nil end   -- Receive was seen before a Back: a new baseline for this item
  end
  if #new > 0 then fl.step, fl.back = 1, nil end
  return #new
end

-- A newer scan of the faction house (items): each line it lists takes its target sell price from it, its profit each too,
-- in place of a price Sell read before; one all posted, or without an average sale price (stats), stays as it is. Still to
-- buy, its most to pay each comes down to what makes pct percent at that target; only a price depth read raises it.
function Core.flipRetarget(fl, items, stats, pct)
  for _, l in ipairs(fl.lines) do
    local it, avg = items[l.id], stats(l.id)
    if it and avg and (l.received == 0 or l.posted < l.received) then
      local target = flipTarget(it[1], avg)
      if l.each and l.target then l.each = l.each + (target - l.target) * CUT end
      l.target, l.live = target, nil
      if fl.step <= 2 and not Core.listDone(l) then l.max = min(l.max, floor(target * CUT * 100 / (100 + pct))) end
    end
  end
end

-- One flip at a time: false while one goes on, or with nothing ticked.
function Core.flipStart(fl, rows, have)
  if fl.step or #rows == 0 then return false end
  fl.lines, fl.base, fl.step = {}, nil, 1
  Core.flipAdd(fl, rows, have)
  return true
end

-- On the buyer, before a purchase counts: what its bags hold, for the lines started or added on the alt.
function Core.flipHeld(fl, have)
  for _, l in ipairs(fl.lines) do
    if not l.held and l.bought == 0 then l.held = have(l.id) end
  end
end

-- What reached the bags since the flip started, up to what was bought.
local function collected(l, have) return min(max(0, have(l.id) - (l.held or 0)), l.bought) end

-- Purchases count at the Buy step only.
function Core.flipBuy(fl, id, qty, paid)
  if fl.step ~= 1 then return nil end
  return Core.listBuy(fl.lines, id, qty, paid)
end

-- The lines whose count(l) is over 0 stay, when there are any; otherwise all stay.
local function keepAny(fl, count)
  for _, l in ipairs(fl.lines) do
    if count(l) > 0 then return keepLines(fl, function(x) return count(x) > 0 end) end
  end
end

-- Next (Done buying at Buy), by hand, whether the step is complete or not: the step counts as done with what is known.
-- Buy: the lines with nothing bought leave. Collect: what reached the bags (have(id)) since the start, up to bought, is
-- what is sent and sold, a line with none leaving; with none in the bags at all, what was bought. Send: everything to send
-- counts as sent (mailed another way); Receive: everything sent counts as received; Sell: the flip is done.
-- onAlt: the bags hold what was received, so Collect keeps what was to send (what was bought for a line never counted).
-- False with no flip, or once done.
function Core.flipNext(fl, have, onAlt)
  local s = fl.step
  if not s or s > 5 then return false end
  if s == 1 then
    keepAny(fl, function(l) return l.bought end)
  elseif s == 2 then
    local any = false
    for _, l in ipairs(fl.lines) do any = any or collected(l, have) > 0 end
    -- what was already mailed (Back from Send or later, then Next) counts on top of what the bags hold
    for _, l in ipairs(fl.lines) do
      local n = any and min(l.sent + collected(l, have), l.bought) or l.bought
      if onAlt then n = l.toSend > 0 and l.toSend or l.bought end
      l.toSend = max(l.sent, n)
    end
    keepAny(fl, function(l) return l.toSend end)
  elseif s == 3 then
    for _, l in ipairs(fl.lines) do l.sent = max(l.sent, l.toSend) end
  elseif s == 4 then
    for _, l in ipairs(fl.lines) do l.received = max(l.received, l.sent) end
  end
  fl.step, fl.back = s + 1, nil
  return true
end

-- Back, by hand: the step before, its counts as they are, and it stays there until Next (back: no going on by itself);
-- the lines that left the flip do not come back.
function Core.flipBack(fl)
  if not fl.step or fl.step < 2 then return false end
  fl.step = fl.step - 1
  fl.back = fl.step
  return true
end

-- A mail that left: what it carried, { { id, count } } read from its attachments, counts as sent, then Send may end.
-- Returns the flip's items it carried, { { id, n } }, in order.
function Core.flipSent(fl, items)
  local out, byId = {}, {}
  for _, it in ipairs(items) do
    local l = Core.listFind(fl.lines, it[1])
    if l then
      l.sent = l.sent + it[2]
      if not byId[it[1]] then
        out[#out + 1] = { id = it[1], n = 0 }
        byId[it[1]] = out[#out]
      end
      byId[it[1]].n = byId[it[1]].n + it[2]
    end
  end
  Core.flipAdvance(fl)
  return out
end

-- A flip saved before the To buy fix, whose quantity was 1 for an item without price depth: what was bought is the
-- quantity, never less.
function Core.keepBought(fl)
  for _, l in ipairs(fl.lines) do l.n = max(l.n, l.bought) end
end

-- Send, Receive and Sell end by themselves once every line is sent, received or posted; a step gone back to waits for Next.
function Core.flipAdvance(fl)
  local s = fl.step
  if (s ~= 3 and s ~= 4 and s ~= 5) or fl.back == s then return end
  for _, l in ipairs(fl.lines) do
    if (s == 3 and l.sent < l.toSend) or (s == 4 and l.received < l.sent) or (s == 5 and l.posted < l.received) then return end
  end
  fl.step = s + 1
end

-- On the alt at Receive: the first call records its bag counts, then what is over them counts as received, never more
-- than sent, never lowered.
-- shortcut: the baseline is the alt's bags at its first look at Receive, and an item it gets elsewhere meanwhile counts as
-- received; track the mails taken if it ever matters.
function Core.flipReceive(fl, have)
  if fl.step ~= 4 then return end
  fl.base = fl.base or {}
  for _, l in ipairs(fl.lines) do
    fl.base[l.id] = fl.base[l.id] or have(l.id)   -- on its own for an item added since
    l.received = max(l.received, min(l.sent, max(0, have(l.id) - fl.base[l.id])))
  end
  Core.flipAdvance(fl)
end

function Core.flipPosted(fl, id, n)
  local l = Core.listFind(fl.lines, id)
  if not l then return end
  l.posted = l.posted + n
  Core.flipAdvance(fl)
end

-- Cancel flip, and New flip once done: nothing left of it.
function Core.flipCancel(fl) fl.lines, fl.step, fl.base, fl.back, fl.untracked = {}, nil, nil, nil, nil end

-- The step's lines: { line, a, b }, those still to do first, then the done ones, each in order; got of total for the
-- card. a, b: bought / to buy, in bags / bought, to send / sent, received / sent, to sell / paid each.
function Core.flipView(fl, have)
  local t = { open = {}, done = {}, got = 0, total = 0 }
  local s = fl.step
  for _, l in ipairs(fl.lines) do
    local a, b, got, of
    if s == 1 then a, b, got, of = l.bought, l.n, min(l.bought, l.n), l.n
    elseif s == 2 then a = collected(l, have); b, got, of = l.bought, a, l.bought
    elseif s == 3 then a, b, got, of = l.toSend - l.sent, l.sent, l.sent, l.toSend
    elseif s == 4 then a, b, got, of = l.received, l.sent, l.received, l.sent
    else a, b, got, of = l.received - l.posted, Core.paidEach(l), min(l.posted, l.received), l.received end
    local list = got >= of and t.done or t.open
    list[#list + 1] = { line = l, a = a, b = b }
    t.got, t.total = t.got + got, t.total + of
  end
  return t
end

-- What a line's bought cost: at the paid each, else (a price not read) at the most each.
function Core.lineTotal(line) return line.bought * (Core.paidEach(line) or line.max) end

-- Profit each: at the live price after the cut, less the paid each (else the most each), once Sell read it; else, once
-- the paid each is known, the target after the cut less it, so a dear purchase shows its loss at Buy; else the flip's.
function Core.profitEach(line)
  local paid = Core.paidEach(line)
  if line.live then return line.live * CUT - (paid or line.max) end
  if paid and line.target then return line.target * CUT - paid end
  return line.each
end

-- The expected profit of what is bought: bought x profit each, a line without one left out; nil when no line has one.
function Core.flipProfit(lines)
  local t
  for _, l in ipairs(lines) do
    local each = Core.profitEach(l)
    if each then t = (t or 0) + l.bought * each end
  end
  return t
end

-- What qty at unit brings after the cut, and the profit against the paid each (nil without it).
function Core.recap(qty, unit, paid)
  local worth = qty * unit * CUT
  return worth, paid and worth - qty * paid
end

-- How many of left to sell now: an auction lasts 24 h, so a day of sales (sold, TSM's region sold per day) is the ceiling,
-- and the region sale rate says how much of it to aim at (half when unknown); to the nearest, 1 to left; nil without sold.
-- shortcut: what is already posted is not deducted; subtract the item's own auctions if suggestions pile up.
local SELL_SHARES = { { 0.50, 1 }, { 0.30, 0.75 }, { 0.15, 0.50 }, { 0.05, 0.25 }, { 0, 0.10 } }   -- { sale rate from, share }
function Core.sellAdvice(sold, rate, left)
  if not sold then return nil end
  local share = 0.50
  for _, s in ipairs(rate and SELL_SHARES or {}) do
    if rate >= s[1] then share = s[2]; break end
  end
  return min(left, max(1, floor(sold * share + 0.5)))
end

-- The resale price the Sell step advises: the higher of the flip's target and the lowest price whose profit after the cut
-- makes pct percent of the paid each (strictly over it, so the Goods prices save), in copper; nil with neither.
function Core.advisedSell(target, paid, pct)
  local even = paid and floor(paid * (100 + pct) / 95) + 1
  return target and even and max(target, even) or target or even
end

-- Add to Goods, at the Sell step: the item's line leaves the flip, which then goes on as after a post. The line, else nil.
function Core.flipToGoods(fl, id)
  if fl.step ~= 5 then return nil end
  local l, i = Core.listFind(fl.lines, id)
  if not l then return nil end
  table.remove(fl.lines, i)
  Core.flipAdvance(fl)
  return l
end

-- The Goods entry Add to Goods fills: sell over the advised price; buy under the paid each when its own buy price is
-- missing or no longer pays back after the cut (FR-39 needs both; without a paid each it is cleared); its target kept,
-- else the quantity it brings; an older paid each kept when this one is unknown.
function Core.goodsFromFlip(e, sell, paid, qty)
  e.sellOver, e.target, e.paid = sell, e.target or qty, paid or e.paid
  if Core.bandError(e.buyUnder, sell, e.target) then e.buyUnder = paid end
end

-- Goods stopped tracking an item: the flip going on does not bring it back (Core.flipReceived).
function Core.flipUntrack(fl, id)
  if not fl.step then return end
  fl.untracked = fl.untracked or {}
  fl.untracked[id] = true
end

-- Receive left for Sell: each item received and not tracked joins items (StockpileDB.items), filled as Add to Goods does
-- for all that was received, and stays in the flip; one already tracked only keeps the paid each; one of consumables (My
-- consumables' items), kept for use, is never added. Returns the ids added.
function Core.flipReceived(fl, items, pct, consumables)
  local added = {}
  for _, l in ipairs(fl.lines) do
    if l.received > 0 then
      local e, paid = Core.listFind(items, l.id), Core.paidEach(l)
      if e then
        e.paid = paid or e.paid
      elseif not (fl.untracked and fl.untracked[l.id]) and not Core.listFind(consumables or {}, l.id) then
        e = { id = l.id }
        Core.goodsFromFlip(e, Core.advisedSell(l.target, paid, pct), paid, l.received)
        items[#items + 1], added[#added + 1] = e, l.id
      end
    end
  end
  return added
end

-- After the price depth search at the Buy step: each line still to buy whose item now has its depth and is still a flip
-- takes the flip's quantity on top of what it has bought, never past the flip's days of sales in all, and the dearest
-- listing that pays as the most each; a line whose item no longer pays stops at what it has bought (nothing left that
-- pays); one whose search read nothing (blind) keeps its own. Returns lines sized, lines gone.
function Core.listResize(lines, flips)
  local byId, sized, gone = {}, 0, 0
  for _, r in ipairs(flips) do byId[r.id] = r end
  for _, line in ipairs(lines) do
    if not Core.listDone(line) then
      local r = byId[line.id]
      if not r then line.n, gone = line.bought, gone + 1
      elseif not r.blind then
        line.n = min(line.bought + r.n, max(line.bought, r.days))
        line.max, line.each, line.target, sized = r.top, r.each, r.target, sized + 1
      end
    end
  end
  return sized, gone
end

-- What one mail carries to the alt: per line, what is to send and not yet sent, taken from the bags; whole stacks in bag
-- order while they fit, then one stack split for the rest. bags: { [id] = { { bag, slot, count }, ... } }.
-- list: the first perMail attachments { id, bag, slot, count, split }; mails: clicks needed; owed: to send, not sent.
function Core.mailPlan(lines, bags, perMail)
  local all, owed = {}, 0
  for _, line in ipairs(lines) do
    local rest = max(0, line.toSend - line.sent)
    owed = owed + rest
    local stacks, used = bags[line.id] or {}, {}
    for i, s in ipairs(stacks) do   -- a stack of exactly what is to send first, as TradeSkillMaster: no split then
      if rest > 0 and s[3] == rest then
        all[#all + 1] = { id = line.id, bag = s[1], slot = s[2], count = s[3], split = false }
        rest, used[i] = 0, true
      end
    end
    for i, s in ipairs(stacks) do
      if not used[i] and s[3] <= rest then
        all[#all + 1] = { id = line.id, bag = s[1], slot = s[2], count = s[3], split = false }
        rest, used[i] = rest - s[3], true
      end
    end
    for i, s in ipairs(stacks) do
      if rest > 0 and not used[i] then   -- every stack left is bigger than rest
        all[#all + 1] = { id = line.id, bag = s[1], slot = s[2], count = rest, split = true }
        rest = 0
      end
    end
  end
  local list = {}
  for i = 1, min(perMail, #all) do list[i] = all[i] end
  return { list = list, mails = math.ceil(#all / perMail), owed = owed }
end

-- Flip history -----------------------------------------------------------------
-- StockpileDB.flipHistory: { flips = { record, ... } }, newest first, the last HISTORY_KEEP kept. A record: { id, start,
-- finish, status ("going", "done", "cancelled"), step (the flip's step last seen; nil once the flip window ended), stepAt
-- (when that step began), steps ({ [1..5] = seconds }), doneAt (when the flip last reached done), last (latest sale or
-- return), items }. An item: { id, n, bought,
-- spent, unknown, posted, sold, revenue (after the cut), returned (expired or cancelled auctions), firstBuy, lastBuy,
-- firstPost, lastSale, left (its counts when it last left the flip, once added again) }. Times are wall-clock seconds (time()), so a flip spanning a logout counts the time away.
local HISTORY_KEEP, WEEK = 100, 7 * 86400

function Core.duration(seconds)
  local L, m = ns.L, floor(seconds / 60)
  local h = floor(m / 60)
  if m < 1 then return L.durNone end
  if h < 1 then return format(L.durMin, m) end
  if h < 24 then return format(L.durHour, h, m % 60) end
  return format(L.durDay, floor(h / 24), h % 24)
end

local function recordOf(hist, id)
  for _, r in ipairs(hist.flips) do
    if r.id == id then return r end
  end
end

local function itemOf(rec, id)
  for _, it in ipairs(rec.items) do
    if it.id == id then return it end
  end
end

-- Done once the flip window ended (or reached done) and every item posted is sold or came back.
local function historyCheck(rec, now)
  if rec.status ~= "going" or (rec.step and rec.step ~= 6) then return end
  for _, it in ipairs(rec.items) do
    if it.sold + it.returned < it.posted then return end
  end
  rec.status, rec.finish = "done", max(rec.last or 0, rec.doneAt or now)   -- never before the steps' end
end

-- After every change of the flip (fl, StockpileDB.shopping): a flip going on with no record gets one (fl.recId); a step
-- left credits its time; a purchase or a post stamps its time; the flip ending before done is a cancel, after done (New
-- flip) the record waits for its sales. An item keeps its record when its line leaves the flip.
function Core.historySync(hist, fl, now)
  local rec = fl.recId and recordOf(hist, fl.recId)
  if not rec then
    fl.recId = nil
    if not fl.step then return end
    local id = hist.flips[1] and max(now, hist.flips[1].id + 1) or now
    rec = { id = id, start = now, status = "going", step = fl.step, stepAt = now, steps = {}, items = {},
      doneAt = fl.step == 6 and now or nil }
    table.insert(hist.flips, 1, rec)
    for i = #hist.flips, HISTORY_KEEP + 1, -1 do hist.flips[i] = nil end
    fl.recId = id
  end
  local s = fl.step
  if s ~= rec.step then
    if rec.step and rec.step <= 5 then rec.steps[rec.step] = (rec.steps[rec.step] or 0) + now - rec.stepAt end
    if not s and rec.step ~= 6 and rec.status == "going" then rec.status, rec.finish = "cancelled", now end
    if s == 6 then rec.doneAt = now end
    rec.step, rec.stepAt = s, now
  end
  for _, l in ipairs(fl.lines) do
    local it = itemOf(rec, l.id)
    if not it then   -- its figures so far, with no time: purchases made before the record have none
      it = { id = l.id, bought = l.bought, posted = l.posted, sold = 0, revenue = 0, returned = 0 }
      rec.items[#rec.items + 1] = it
    end
    -- counts under the record's: the item left the flip and was added again, its new line goes on from them (left)
    local b = it.left or { bought = 0, spent = 0, posted = 0 }
    if b.bought + l.bought < it.bought or b.posted + l.posted < it.posted then
      b = { bought = it.bought, spent = it.spent or 0, posted = it.posted, unknown = it.unknown }
      it.left = b
    end
    local bought, posted = b.bought + l.bought, b.posted + l.posted
    if bought > it.bought then it.firstBuy, it.lastBuy = it.firstBuy or now, now end
    if posted > it.posted then it.firstPost = it.firstPost or now end
    it.n, it.bought, it.spent, it.unknown, it.posted = b.bought + l.n, bought, b.spent + l.spent, b.unknown or l.unknown, posted
  end
  if not s then fl.recId = nil end
  historyCheck(rec, now)
end

-- An auction house mail taken: kind "sold" (n sold for gross, before the cut) or "returned" (n back, expired or
-- cancelled), at (when the mail arrived). Counted on the oldest records holding the item, each capped at what it posted
-- and has not yet sold or got back. Returns the quantity counted.
function Core.historyMail(hist, kind, id, n, gross, at)
  local counted = 0
  for i = #hist.flips, 1, -1 do
    local rec = hist.flips[i]
    local it = itemOf(rec, id)
    local take = it and min(n - counted, it.posted - it.sold - it.returned) or 0
    if take > 0 then
      if kind == "sold" then
        it.sold, it.revenue = it.sold + take, it.revenue + gross * CUT * take / n
        it.lastSale = max(it.lastSale or 0, at)
      else
        it.returned = it.returned + take
      end
      rec.last = max(rec.last or 0, at)
      counted = counted + take
      historyCheck(rec, at)
    end
  end
  return counted
end

-- The time at each step, the current one running on.
function Core.historySteps(rec, now)
  local t = {}
  for i = 1, 5 do t[i] = (rec.steps[i] or 0) + ((rec.step == i) and now - rec.stepAt or 0) end
  return t
end

-- An item's figures: paid each (nil when unknown), time to buy and to sell (nil until known), realized profit (revenue
-- less paid each × sold; nil without a paid each), mark: notBought, or unsold once the flip ended with some not sold.
function Core.historyItem(rec, it)
  local paid = it.bought > 0 and not it.unknown and (it.spent or 0) / it.bought or nil
  local mark = (it.bought == 0 and "notBought") or (rec.status ~= "going" and it.sold < it.bought and "unsold") or nil
  return { sold = it.sold, revenue = it.revenue, paid = paid, mark = mark,
    buyTime = it.firstBuy and it.lastBuy - it.firstBuy,
    sellTime = it.firstPost and it.lastSale and max(0, it.lastSale - it.firstPost),
    profit = paid and it.revenue - it.sold * paid }
end

-- A flip's figures: duration (start to its end, or now while in progress), items, spent, revenue, realized profit (its
-- items' known profits) and profit per hour (nil under a minute).
function Core.historyView(rec, now)
  local t = { duration = (rec.finish or now) - rec.start, items = #rec.items, spent = 0, revenue = 0, profit = 0 }
  for _, it in ipairs(rec.items) do
    local v = Core.historyItem(rec, it)
    t.spent, t.revenue, t.profit = t.spent + (it.spent or 0), t.revenue + it.revenue, t.profit + (v.profit or 0)
  end
  t.perHour = t.duration >= 60 and t.profit * 3600 / t.duration or nil
  return t
end

-- The summary line: flips started in the last 7 days, total profit of the flips kept, and their profit per hour over the
-- flips that lasted a minute or more (nil without any).
function Core.historySummary(flips, now)
  local t, profit, seconds = { week = 0, profit = 0 }, 0, 0
  for _, rec in ipairs(flips) do
    local v = Core.historyView(rec, now)
    if rec.start >= now - WEEK then t.week = t.week + 1 end
    t.profit = t.profit + v.profit
    if v.perHour then profit, seconds = profit + v.profit, seconds + v.duration end
  end
  t.perHour = seconds > 0 and profit * 3600 / seconds or nil
  return t
end

-- Purchases --------------------------------------------------------------------
-- Those sent and waiting for the game's answer, q: { commodity = the last one confirmed (its answer names no item; one at
-- a time, so one still there at the next was refused without an answer), auctions = { [auctionID] = purchase } }. A purchase: { id, n, paid, vendor (the Vendor tab's, never the flip's),
-- tsm (made in TradeSkillMaster's window, which counts it itself) }.
function Core.purchaseSent(q, p, auctionID)
  if auctionID then q.auctions[auctionID] = p else q.commodity = p end
end

-- The purchase an answer is for, nil when it was refused or is not one of these.
function Core.purchaseAnswer(q, ok, auctionID)
  local p
  if auctionID then
    p, q.auctions[auctionID] = q.auctions[auctionID], nil
  else
    p, q.commodity = q.commodity, nil
  end
  return ok and p or nil
end

-- What was bought and TradeSkillMaster does not count until its character's mailbox is read (StockpileDB.incoming, all:
-- by realm, faction, character, then item): the characters of a realm and faction, { [name] = { [itemID] = quantity } }.
function Core.incoming(all, realm, faction)
  all[realm] = all[realm] or {}
  all[realm][faction] = all[realm][faction] or {}
  return all[realm][faction]
end

function Core.incomingAdd(chars, who, p)
  if p.tsm then return end
  chars[who] = chars[who] or {}
  Core.ledgerAdd(chars[who], p.id, p.n)
end

-- Adds them to an item's counts (Tsm.read), as TradeSkillMaster would: who's in the mail, the others' with the alts'.
function Core.incomingCount(d, chars, who, id)
  for name, items in pairs(chars) do
    local n, k = items[id] or 0, name == who and "mail" or "alts"
    d[k], d.held = d[k] + n, d.held + n
  end
end

-- who's open mailbox was read: all of it forgotten; false when there was nothing.
function Core.incomingRead(chars, who)
  local had = chars[who] ~= nil
  chars[who] = nil
  return had
end

-- My consumables ----------------------------------------------------------------
-- A stock kept for one's own use, bought only at or under a limit.

-- sv (StockpileDB).consumables: { pct = percent under the average market price, items = { { id, target, max } } }.
function Core.consumablesInit(sv)
  local c = sv.consumables or {}
  c.pct, c.items = c.pct or 15, c.items or {}
  sv.consumables = c
end

-- The percentage typed: a whole number from 0 to 99; nil when it does not read.
function Core.limitPct(text)
  local n = tonumber((text or ""):match("^%s*(%d+)%s*$") or "")
  return n and n <= 99 and n or nil
end

-- The max price typed, as a sell price; 0 does not read.
function Core.maxPrice(text)
  local v = Core.parsePrice(text)
  return v and v > 0 and v or nil
end

-- The most to pay each; nil without a max price nor an average market price.
function Core.consumableLimit(maxPrice, avg, pct)
  return maxPrice or avg and floor(avg * (100 - pct) / 100) or nil
end

-- A consumable's line. e: its saved entry; now: its counts and price now (ns.itemNow), nil without TradeSkillMaster; it:
-- its listings as Vendor.lua reads them, { id, unread, levels, auctions, own }, whose prices replace price now once read.
-- state: "buy", "target" (none set), "max" (no limit), "full", "unlisted", "dear" or "none" (no TradeSkillMaster). To buy:
-- n and cost, all that is at or under the limit, at most what is missing, and next, the purchase a Buy click makes
-- (vendor.buy): the whole for a commodity, top its dearest unit, the cheapest auction that fits for an item sold by auction.
function Core.consumable(e, now, pct, it)
  local r = { id = e.id, entry = e, target = e.target, max = e.max, state = "none" }
  if not now then return r end
  r.held, r.avg, r.price = now.held, Core.average(now.market, now.region), now.price
  r.limit, r.missing = Core.consumableLimit(e.max, r.avg, pct), max(0, (e.target or 0) - now.held)
  local low, fits = now.current, {}
  if it.auctions then
    r.price = nil
    for i, a in ipairs(it.auctions) do
      if not a.gone then
        local each = a[4] / a[2]   -- not a[1], rounded down
        r.price = min(r.price or each, each)
        if a[2] <= r.missing then fits[#fits + 1] = { src = a, each = each, n = a[2], cost = a[4], index = i } end
      end
    end
    table.sort(fits, function(a, b)
      if a.each ~= b.each then return a.each < b.each end
      return a.index < b.index
    end)
    low = fits[1] and fits[1].each
    r.price = low or r.price
  elseif it.levels then
    low = it.levels[1] and it.levels[1][1]
    r.price = low
  end
  r.state = (not e.target and "target") or (not r.limit and "max") or (r.missing == 0 and "full") or (not low and "unlisted")
    or (low > r.limit and "dear") or "buy"
  if r.state ~= "buy" then return r end
  r.n, r.cost = 0, 0
  local p = { id = e.id, item = it, src = it, own = it.own, unread = it.unread, top = low }
  if it.unread then
    r.n, r.cost = r.missing, r.missing * low
  elseif it.auctions then
    for _, a in ipairs(fits) do
      if a.each <= r.limit and r.n + a.n <= r.missing then r.n, r.cost = r.n + a.n, r.cost + a.cost end
    end
    local a = fits[1]
    p.src, p.n, p.cost, p.auctionID = a.src, a.n, a.cost, a.src[3]
  else
    for _, l in ipairs(it.levels) do
      local n = l[1] <= r.limit and min(l[2], r.missing - r.n) or 0
      if n > 0 then r.n, r.cost, p.top = r.n + n, r.cost + n * l[1], l[1] end
    end
  end
  p.n, p.cost = p.n or r.n, p.cost or r.cost
  p.each, r.next = p.cost / p.n, p
  return r
end

-- The purchase p for total is still wanted, r its line now (nil: not tracked any more): no dearer than listed, every unit
-- at or under the limit, no more than what is missing.
function Core.consumableOk(p, total, r)
  return r ~= nil and r.limit ~= nil and total <= p.cost and p.top <= r.limit and p.n <= r.missing
end

local CONSUMABLE_RANK = { buy = 1, dear = 2, unlisted = 3, target = 4, max = 4, full = 5, none = 6 }
function Core.sortConsumables(rows)
  for i, r in ipairs(rows) do r.index = i end
  table.sort(rows, function(a, b)
    local x, y = CONSUMABLE_RANK[a.state], CONSUMABLE_RANK[b.state]
    if x ~= y then return x < y end
    return a.index < b.index
  end)
  return rows
end

-- Vendor ----------------------------------------------------------------------
-- Auctions listed under what a merchant pays for them (no auction house cut: a merchant takes it all).

local function pays(each, vendor, minEach) return each < vendor and vendor - each >= minEach end

-- A vendor scan's candidates: the browse rows (pets left out) whose lowest buyout pays, as found items not read yet, the
-- biggest profit possible first: no listing is cheaper than the lowest, so none can make more than it does, each or in all;
-- sellOf(itemID): the price a merchant pays, 0 for none.
function Core.vendorCandidates(rows, sellOf, minEach)
  local found = {}
  for _, row in ipairs(rows) do
    local key, p = row.itemKey, row.minPrice
    if key and (key.battlePetSpeciesID or 0) == 0 and p and p > 0 and pays(p, sellOf(key.itemID), minEach) then
      found[#found + 1] = { id = key.itemID, key = key, vendor = sellOf(key.itemID), low = p,
        listed = max(1, row.totalQuantity or 1), unread = true }
    end
  end
  table.sort(found, function(a, b) return (a.vendor - a.low) * a.listed > (b.vendor - b.low) * b.listed end)
  return found
end

-- found: { { id, vendor, levels = { { price each, quantity } }, auctions = { { price each, quantity, auctionID, buyout } } } },
-- auctions for an item sold by auction, levels for a commodity; not read yet (unread), low and listed, its lowest buyout
-- and whole quantity. One line per auction that pays, one per commodity adding up its levels that pay (the game sells a
-- commodity's cheapest units first, and the levels that pay are the cheapest), one per item not read, at its most;
-- none gone (src.gone; a commodity's src is its item); each is the average a commodity line costs; biggest total profit
-- first, the lines of an item with a rank (the one a click asked for) no lower than that total: they stay where it was.
local function vendorLine(it, src, n, cost, auctionID)
  local total = it.vendor * n - cost
  return { id = it.id, item = it, src = src, n = n, cost = cost, each = cost / n, vendor = it.vendor,
    profit = it.vendor - cost / n, total = total, rank = max(total, it.rank or total), auctionID = auctionID,
    unread = it.unread }
end

function Core.vendorLines(found, minEach)
  local lines = {}
  for _, it in ipairs(found) do
    local vendor = it.vendor or 0
    if it.unread then
      if not it.gone and pays(it.low, vendor, minEach) then
        lines[#lines + 1] = vendorLine(it, it, it.listed, it.low * it.listed)
      end
    elseif it.auctions then
      for _, a in ipairs(it.auctions) do
        if not a.gone and pays(a[1], vendor, minEach) then
          lines[#lines + 1] = vendorLine(it, a, a[2], a[4] or a[1] * a[2], a[3])
        end
      end
    elseif not it.gone then
      local n, cost = 0, 0
      for _, l in ipairs(it.levels or {}) do
        if pays(l[1], vendor, minEach) then n, cost = n + l[2], cost + l[1] * l[2] end
      end
      if n > 0 then lines[#lines + 1] = vendorLine(it, it, n, cost) end
    end
  end
  table.sort(lines, function(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    return a.total > b.total
  end)
  return lines
end

-- A Buy click may buy the line at once: its listings are read, no reading moves the lines under the pointer, no other
-- item was asked for by the click before, and its row has shown it for CLICK_SETTLED seconds (shown, nil for Buy all,
-- which names no row): a click sent as another line took the row was meant for the one before.
local CLICK_SETTLED = 0.5
function Core.vendorReady(line, asked, reading, shown)
  return not line.unread and not reading and (asked == nil or asked == line.item) and (shown or CLICK_SETTLED) >= CLICK_SETTLED
end

-- A commodity's quote (its total for the line's quantity) is no more than the line's listed cost, and still pays.
function Core.vendorQuoteOk(line, total, minEach)
  return total ~= nil and total <= line.cost and pays(total / line.n, line.vendor, minEach)
end

-- A line bought for paid: it leaves the list, the scan's totals { spent, profit } count it; returns its profit.
function Core.vendorBought(totals, line, paid)
  local profit = line.vendor * line.n - paid
  line.src.gone = true
  totals.spent, totals.profit = totals.spent + paid, totals.profit + profit
  return profit
end

-- A character's bought ledger: { [itemID] = quantity the Vendor tab bought, not sold yet }.
function Core.ledgerAdd(ledger, id, n) ledger[id] = (ledger[id] or 0) + n end

function Core.ledgerForget(ledger, id, n)
  local left = (ledger[id] or 0) - n
  ledger[id] = left > 0 and left or nil
end

-- The bag slots { { bag, slot, count } } a merchant may take, never more than left in all: a slot sells whole, so a stack
-- bigger than what is left stays. Returns them and their count.
function Core.ledgerPick(left, slots)
  local pick, n = {}, 0
  for _, s in ipairs(slots) do
    if n + s[3] <= left then pick[#pick + 1], n = s, n + s[3] end
  end
  return pick, n
end

-- What the ledger lets sell of the bag slots held (slotsOf(itemID), as Core.ledgerPick takes them), all items summed:
-- what a sale really picks.
function Core.ledgerSellable(ledger, slotsOf)
  local n = 0
  for id, bought in pairs(ledger) do n = n + select(2, Core.ledgerPick(bought, slotsOf(id))) end
  return n
end
