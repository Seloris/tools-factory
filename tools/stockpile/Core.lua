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

-- "1g 49s", "58s", "2g10s5c", or a bare number of gold ("1.49"); nil when anything else is typed.
function Core.parseMoney(text)
  if not text then return nil end
  local s = text:gsub("^%s+", ""):gsub("%s+$", "")
  local gold = tonumber(s:match("^%d+%.?%d*$") or "")
  if gold then return floor(gold * 10000 + 0.5) end
  local total, unit = 0, { g = 10000, s = 100, c = 1 }
  local rest = s:gsub("(%d+)%s*([gsc])", function(n, u)
    total = total + tonumber(n) * unit[u]
    return ""
  end)
  if s == "" or rest:match("%S") then return nil end
  return total
end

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

function Core.suggest(market, region)
  local base = market or region
  if not base then return nil end
  return floor(base * SUGGEST_BUY + 0.5), floor(base * SUGGEST_SELL + 0.5)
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
-- paid each, buyUnder, sellOver, target, sold (per day), batch (saved), listed (this character's own auctions of the
-- item, nil while unknown).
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
  elseif price <= buy and r.target and held < r.target then
    r.signal, r.n = "buy", r.target - held
    r.band = (price - buy) / buy
    r.cost = r.n * price
    r.gain = r.n * (sell * CUT - price)
  else
    r.signal = "wait"
    if r.target and held < r.target then r.near, r.nearKind = (price - buy) / buy, "buy" end
    if unposted > 0 and price < sell and (not r.near or (sell - price) / sell < r.near) then r.near, r.nearKind = (sell - price) / sell, "sell" end
  end
  return r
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

-- A live lowest (a post's search) stands for price now this long; a scan older than this, with no live search, asks a
-- second click before posting.
local POST_FRESH = 15 * 60

-- What a post asks each: rounded down to whole silver, at least 1s.
function Core.unitPrice(price) return max(100, floor(price / 100) * 100) end

-- Under the live lowest, in whole silver: 65s 98c and 66s give 65s.
function Core.undercut(lowest) return Core.unitPrice(lowest - 1) end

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

-- Item categories, in display order; an item's comes from its class and subclass (Trade Goods 7 / Herb 9,
-- Consumable 0, Weapon 2, Armor 4), anything else, or info not loaded yet, is Misc.
Core.CATEGORIES = { "plants", "elixirs", "misc", "equipment" }
function Core.category(classID, subclassID)
  if classID == 7 and subclassID == 9 then return "plants" end
  if classID == 0 then return "elixirs" end
  if classID == 2 or classID == 4 then return "equipment" end
  return "misc"
end

-- The rows grouped by category: a header { header = category, count } above its rows, which keep their order;
-- a folded category shows its header only, an empty one nothing.
function Core.group(rows, catOf, folded)
  local by = {}
  for _, r in ipairs(rows) do
    local c = catOf(r)
    by[c] = by[c] or {}
    by[c][#by[c] + 1] = r
  end
  local out = {}
  for _, c in ipairs(Core.CATEGORIES) do
    local list = by[c]
    if list then
      out[#out + 1] = { header = c, count = #list }
      if not folded[c] then
        for _, r in ipairs(list) do out[#out + 1] = r end
      end
    end
  end
  return out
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

function Core.perDay(n)
  if n < 10 then return format("%.1f", floor(n * 10 + 0.5) / 10) end
  return format("%d", floor(n + 0.5))
end

-- A rule typed in the Rules card, nil when it does not read: sold per day and percent as numbers, gold as money.
function Core.ruleValue(key, text)
  local v
  if key == "gold" then v = Core.parseMoney(text) else v = tonumber(text) end
  if v and v >= 0 then return v end
end

-- bw, home: folded scans; rules: sold (per day), pct (profit each, of the Blackwater price), gold (copper, on the line);
-- stats(itemID): average sale price and sold per day, nil when unknown.
-- Every Blackwater item lands in one place: a flip, dear (not cheaper than the target), slow or low (profit too low).
function Core.flips(bw, home, rules, stats)
  local t = { list = {}, spend = 0, profit = 0, dear = 0, slow = 0, low = 0 }
  for id, b in pairs(bw) do
    local h, buy, listed = home[id], b[1], b[2]
    if not h or buy >= h[1] then
      t.dear = t.dear + 1
    else
      local avg, sold, rate = stats(id)
      if not (avg and sold) or sold < rules.sold then
        t.slow = t.slow + 1
      else
        local cap = floor(avg * FLIP_CAP)
        local target = min(h[1], cap)
        local days = max(1, floor(sold * FLIP_DAYS))
        if buy >= target then
          t.dear = t.dear + 1
        else
          -- The listings, cheapest first, up to the highest price that still makes the profit each; no depth scanned
          -- (an older scan) counts one at the lowest, never the whole quantity listed.
          local levels = b[3] or { { buy, 1 } }
          local n, cost, used, top = 0, 0, 0, buy
          for _, l in ipairs(levels) do
            local p = l[1]
            if n >= days or (target * CUT - p) * 100 < rules.pct * p then break end
            local q = min(l[2], days - n)
            n, cost, used, top = n + q, cost + q * p, used + 1, p
          end
          local total = n * target * CUT - cost
          -- no depth read: the gold rule weighs what the listings could reach, so the flip shows and can be ticked
          local gate = b[3] and total or (target * CUT - buy) * min(listed, days)
          if n == 0 or gate < rules.gold then
            t.low = t.low + 1
          else
            t.list[#t.list + 1] = { id = id, buy = buy, top = top, listed = listed, home = h[1], homeListed = h[2],
              target = target, capped = cap < h[1], cap = cap, avg = avg, sold = sold, each = total / n, pct = total / cost,
              n = n, all = n < days, single = b[3] ~= nil and used == 1 and n < days, blind = b[3] == nil, cost = cost, total = total,
              indicator = Core.market(h[1], avg, sold, rate, n, Core.ahead(h[3], h[1])) }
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
function Core.tsmImport(ids, group)
  if #ids == 0 then return nil end
  local parts = { "group:" .. (group or "Selo Stockpile") }
  for _, id in ipairs(ids) do parts[#parts + 1] = format("i:%d", id) end
  return table.concat(parts, ",")
end

-- Shopping list -----------------------------------------------------------------
-- A line: { id, n (quantity to buy), max (most to pay each, copper), bought, sent (mailed to the alt), spent (copper) }.

function Core.listFind(lines, id)
  for i, line in ipairs(lines) do
    if line.id == id then return line, i end
  end
end

-- An item already listed keeps its line as it is.
function Core.listAdd(lines, id, n, maxEach)
  local line = Core.listFind(lines, id)
  if line then return line end
  line = { id = id, n = n, max = maxEach, bought = 0, sent = 0, spent = 0 }
  lines[#lines + 1] = line
  return line
end

function Core.listRemove(lines, id)
  local _, i = Core.listFind(lines, id)
  if i then table.remove(lines, i) end
end

-- Unticking a flip removes its line only while nothing of it is bought: true when removed.
function Core.listUntick(lines, id)
  local line = Core.listFind(lines, id)
  if not line or line.bought > 0 then return false end
  Core.listRemove(lines, id)
  return true
end

-- A purchase of a listed item; nil when the item is not listed. Buying over the quantity still counts.
function Core.listBuy(lines, id, qty, paid)
  local line = Core.listFind(lines, id)
  if not line then return nil end
  line.bought, line.spent = line.bought + qty, line.spent + (paid or 0)
  return line
end

function Core.listDone(line) return line.bought >= line.n end

-- The quantity to buy typed in the list: a whole number from 1; false (unchanged) otherwise.
function Core.listSetQty(line, text)
  local n = tonumber((text or ""):match("^%s*(%d+)%s*$") or "")
  if not n or n < 1 then return false end
  line.n = n
  return true
end

-- After the shopping list's price depth search: each line still to buy whose item now has its depth and is still a flip
-- takes the flip's quantity on top of what it has bought, and the dearest listing that pays as the most each; a line whose
-- item no longer pays keeps its own, as does one whose search read nothing (blind). Returns lines sized, lines gone.
function Core.listResize(lines, flips)
  local byId, sized, gone = {}, 0, 0
  for _, r in ipairs(flips) do byId[r.id] = r end
  for _, line in ipairs(lines) do
    if not Core.listDone(line) then
      local r = byId[line.id]
      if not r then gone = gone + 1
      elseif not r.blind then line.n, line.max, sized = line.bought + r.n, r.top, sized + 1 end
    end
  end
  return sized, gone
end

function Core.listMarkBought(line) line.bought = max(line.bought, line.n) end

function Core.listClearBought(lines)
  for i = #lines, 1, -1 do
    if Core.listDone(lines[i]) then table.remove(lines, i) end
  end
end

-- Open lines then bought ones, each in list order; what is left to buy and the most it costs at the max prices;
-- got: what is bought up to each line's quantity, for the share bought.
function Core.listSummary(lines)
  local t = { open = {}, done = {}, left = 0, maxLeft = 0, spent = 0, items = 0, bought = 0, got = 0 }
  for _, line in ipairs(lines) do
    t.items, t.bought, t.spent = t.items + line.n, t.bought + line.bought, t.spent + line.spent
    t.got = t.got + min(line.bought, line.n)
    if Core.listDone(line) then
      t.done[#t.done + 1] = line
    else
      t.open[#t.open + 1] = line
      t.left = t.left + line.n - line.bought
      t.maxLeft = t.maxLeft + (line.n - line.bought) * line.max
    end
  end
  return t
end

-- What one mail carries to the alt: per line, what is bought and not yet sent, taken from the bags; whole stacks in bag
-- order while they fit, then one stack split for the rest. bags: { [id] = { { bag, slot, count }, ... } }.
-- list: the first perMail attachments { id, bag, slot, count, split }; mails: clicks needed; owed: bought, not sent.
function Core.mailPlan(lines, bags, perMail)
  local all, owed = {}, 0
  for _, line in ipairs(lines) do
    local rest = max(0, line.bought - line.sent)
    owed = owed + rest
    local stacks, used = bags[line.id] or {}, {}
    for i, s in ipairs(stacks) do
      if s[3] <= rest then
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
