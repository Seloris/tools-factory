local _, ns = ...

-- Reads counts and prices from TradeSkillMaster's public API (TradeSkillMaster/App/API.lua).
local Tsm = {}
ns.Tsm = Tsm

function Tsm.available() return TSM_API ~= nil end

local function price(source, itemString)
  local ok, value = pcall(TSM_API.GetCustomPriceValue, source, itemString)
  return ok and value or nil
end

-- Average sale price (region sale average, else market value) and sold per day, for a flip; nil when unknown.
function Tsm.saleStats(itemID)
  local s = "i:" .. itemID
  local sold = price("DBRegionSoldPerDay * 1000", s)   -- TSM rounds a custom price to a whole number: read it in thousandths
  return price("DBRegionSaleAvg", s) or price("DBMarket", s), sold and sold / 1000
end

-- Held sums every character's bags, bank, mail and auctions, plus the warband bank.
function Tsm.read(itemID)
  local s = "i:" .. itemID
  local ok, player, alts, auctions, altAuctions = pcall(TSM_API.GetPlayerTotals, s)
  local okW, warbank = pcall(TSM_API.GetWarbankQuantity, s)
  local okB, bank = pcall(TSM_API.GetBankQuantity, s)
  local lowest, market = price("DBMinBuyout", s), price("DBMarket", s)
  return {
    posted = ok and (auctions + altAuctions) or 0,
    held = (ok and (player + alts + auctions + altAuctions) or 0) + (okW and warbank or 0),
    bank = okB and bank or 0,
    bags = C_Item.GetItemCount(itemID),
    price = lowest or market,
    paid = price("SmartAvgBuy", s),
    market = market,
    region = price("DBRegionMarketAvg", s),
    lowest = lowest,
  }
end
