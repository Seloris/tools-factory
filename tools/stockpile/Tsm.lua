local _, ns = ...

-- Reads counts and prices from TradeSkillMaster's public API (TradeSkillMaster/App/API.lua).
local Tsm = {}
ns.Tsm = Tsm

function Tsm.available() return TSM_API ~= nil end

-- Its auction window shows: what is bought then, TSM counts itself.
function Tsm.auctionShown()
  if not TSM_API then return false end
  local ok, shown = pcall(TSM_API.IsUIVisible, "AUCTION")
  return ok and shown or false
end

local function price(source, itemString)
  if not TSM_API then return nil end
  local ok, value = pcall(TSM_API.GetCustomPriceValue, source, itemString)
  return ok and value or nil
end

-- Region sold per day; TSM rounds a custom price to a whole number: read it in thousandths.
local function soldPerDay(s)
  local sold = price("DBRegionSoldPerDay * 1000", s)
  return sold and sold / 1000
end

-- Average sale price (region sale average, else market value), sold per day and sale rate, for a flip and the market
-- indicator; nil when unknown.
function Tsm.saleStats(itemID)
  local s = "i:" .. itemID
  local rate = price("DBRegionSaleRate * 1000", s)
  return price("DBRegionSaleAvg", s) or price("DBMarket", s), soldPerDay(s), rate and rate / 1000
end

-- The figures TSM's own item tooltip shows, in its order, as { ns.L key, value, decimal }; a source missing on this client
-- is left out. Rates and counts read in thousandths, as TSM's tooltip does.
local FIGURES = { { "tipMarket", "DBMarket" }, { "tipMinBuyout", "DBMinBuyout" }, { "tipHistorical", "DBHistorical" },
  { "tipRegionMarket", "DBRegionMarketAvg" }, { "tipRegionSale", "DBRegionSaleAvg" },
  { "tipSaleRate", "DBRegionSaleRate", true }, { "tipSoldPerDay", "DBRegionSoldPerDay", true } }

function Tsm.figures(itemID)
  local s, out = "i:" .. itemID, {}
  for _, f in ipairs(FIGURES) do
    local v = price(f[3] and f[2] .. " * 1000" or f[2], s)
    if v then out[#out + 1] = { f[1], f[3] and v / 1000 or v, f[3] } end
  end
  return out
end

-- Held sums every character's bags, bank, mail and auctions, plus the warband bank, as TSM counts them
-- (Core.incomingCount adds what it does not count yet).
function Tsm.read(itemID)
  local s = "i:" .. itemID
  local ok, player, alts, auctions, altAuctions = pcall(TSM_API.GetPlayerTotals, s)
  local okW, warbank = pcall(TSM_API.GetWarbankQuantity, s)
  local okB, bank = pcall(TSM_API.GetBankQuantity, s)
  local okM, mail = pcall(TSM_API.GetMailQuantity, s)
  local lowest, market = price("DBMinBuyout", s), price("DBMarket", s)
  return {
    sold = soldPerDay(s),
    posted = ok and (auctions + altAuctions) or 0,
    held = (ok and (player + alts + auctions + altAuctions) or 0) + (okW and warbank or 0),
    bank = okB and bank or 0,
    mail = okM and mail or 0,
    alts = ok and alts or 0,
    warbank = okW and warbank or 0,
    bags = C_Item.GetItemCount(itemID),
    price = lowest or market,
    paid = price("SmartAvgBuy", s),
    market = market,
    region = price("DBRegionMarketAvg", s),
    lowest = lowest,
  }
end
