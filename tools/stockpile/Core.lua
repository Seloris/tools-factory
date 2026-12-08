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

-- Rows ------------------------------------------------------------------------

-- e: held (all characters, auctions included), posted (on the auction house), bags (this character), bank, price now,
-- paid each, buyUnder, sellOver, target.
-- signal: "none" (no price), "set" (no bands), "buy", "sell" or "wait".
function Core.row(e)
  local r = { held = e.held, bags = e.bags, bank = e.bank, price = e.price, paid = e.paid,
    buyUnder = e.buyUnder, sellOver = e.sellOver, target = e.target }
  local held, price, buy, sell = e.held, e.price, e.buyUnder, e.sellOver
  if price then
    r.worth = held * price * CUT
    if r.paid then r.paidAll = held * r.paid; r.profit = r.worth - r.paidAll end
  elseif r.paid then
    r.paidAll = held * r.paid
  end
  if not price then r.signal = "none"; return r end
  if not (buy and sell) then r.signal = "set"; return r end
  r.gauge = Core.gaugePos(price, buy, sell)
  local unposted = held - (e.posted or 0)   -- goods already on the auction house are not asked again
  if price >= sell and unposted > 0 then
    r.signal, r.n, r.post = "sell", unposted, min(unposted, e.bags)
    r.band = (price - sell) / sell
    r.worthN = unposted * price * CUT
    if r.paid then r.gain = r.worthN - unposted * r.paid end
  elseif price <= buy and r.target and held < r.target then
    r.signal, r.n = "buy", r.target - held
    r.band = (price - buy) / buy
    r.cost = r.n * price
    r.gain = r.n * (sell * CUT - price)
  else
    r.signal = "wait"
    if r.target and held < r.target then r.near, r.nearKind = (price - buy) / buy, "buy" end
    if unposted > 0 and (not r.near or (sell - price) / sell < r.near) then r.near, r.nearKind = (sell - price) / sell, "sell" end
  end
  return r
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
