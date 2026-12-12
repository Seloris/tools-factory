local _, ns = ...

-- The part of the game Scan.lua and Vendor.lua call, loaded before them for tests/vendor_test.lua: a clock, frames that
-- keep their text, their state and their scripts, and an auction house that answers only when the test says so.
local game = { now = 0, timers = {}, frames = {}, ready = true, searched = {}, sent = {}, listings = {}, chat = {} }
ns.game = game

local Widget = {}
function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:UnregisterAllEvents() self.events = {} end
function Widget:SetText(text) self.text = text end
function Widget:SetEnabled(on) self.enabled = on and true or false end
function Widget:HasFocus() return false end
function Widget:click() if self.enabled ~= false then self.scripts.OnClick(self) end end
local function newWidget()
  local w = setmetatable({ scripts = {}, events = {} }, { __index = function(_, key)
    if Widget[key] then return Widget[key] end
    if key:match("^%u") then return function() return newWidget() end end   -- any other method of a frame
  end })
  game.frames[#game.frames + 1] = w
  return w
end
CreateFrame = newWidget
SeloStockpileFrame = newWidget()

function game.fire(event, ...)
  for i = 1, #game.frames do
    local f = game.frames[i]
    if f.events[event] then f.scripts.OnEvent(f, event, ...) end
  end
end

function GetTime() return game.now end
C_Timer = { After = function(seconds, fn)
  game.timers[#game.timers + 1] = { at = game.now + seconds, fn = fn }
end }
function game.advance(seconds)
  local stop = game.now + seconds
  while true do
    local first
    for i, t in ipairs(game.timers) do
      if t.at <= stop and (not first or t.at < game.timers[first].at) then first = i end
    end
    if not first then break end
    local t = table.remove(game.timers, first)
    game.now = math.max(game.now, t.at)
    t.fn()
  end
  game.now = stop
end

function hooksecurefunc(owner, name, hook)
  local fn = owner[name]
  owner[name] = function(...)
    fn(...)
    hook(...)
  end
end
local function sends(what)
  return function(a, b) game.sent[#game.sent + 1] = { what = what, a, b } end
end
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return game.ready end,
  MakeItemKey = function(id) return { itemID = id } end,
  GetItemKeyInfo = function() return {} end,
  SendSearchQuery = function(key) game.searched[#game.searched + 1] = key.itemID end,
  SendSellSearchQuery = function() end, SendBrowseQuery = function() end, SearchForFavorites = function() end,
  SearchForItemKeys = function() end, CancelCommoditiesPurchase = function() end,
  StartCommoditiesPurchase = sends("quote"), ConfirmCommoditiesPurchase = sends("confirm"), PlaceBid = sends("bid"),
  GetNumItemSearchResults = function(key) return #game.listings[key.itemID] end,
  GetItemSearchResultInfo = function(key, i) return game.listings[key.itemID][i] end,
  GetNumCommoditySearchResults = function(id) return #game.listings[id] end,
  GetCommoditySearchResultInfo = function(id, i) return game.listings[id][i] end,
}
-- every item sells for 100 to a merchant
C_Item = { GetItemInfo = function() return 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 100 end, GetItemIconByID = function() end }
C_Container = { GetContainerNumSlots = function() return 0 end }
function UnitName() return "Tester" end
function GetRealmName() return "Realm" end
function GetMoney() return 1000000 end
function InCombatLockdown() return false end

-- What Vendor.lua takes from UI.lua.
ns.ui = {
  text = newWidget, fill = newWidget, newTableFrame = newWidget, layout = function() end, spanBelow = function() end,
  itemLabel = function(id) return "item " .. id end,
  chat = function(text) game.chat[#game.chat + 1] = text end,
  fillTable = function(list, slots, newSlot, fillOne)
    game.rows, game.shown = slots, #list
    for i, line in ipairs(list) do
      slots[i] = slots[i] or newSlot(i)
      fillOne(slots[i], line)
    end
  end,
}
function ns.house() return "Horde" end
function ns.scan(after) game.afterBrowse = after end
function ns.scanPct() end
function ns.notScanning() end
function ns.render()
  local ok, err = pcall(ns.vendor.fill, true)   -- the scan swallows a window that fails to draw: kept for the test
  if not ok then game.failed = game.failed or err end
end

-- What Scan.lua and Vendor.lua take from Shopping.lua: the flip's read held back, told when they end, then asking again.
game.unheld = 0
ns.shop = { readUnread = function() if not ns.vendor.busy() and not ns.Scan.running() then game.unheld = game.unheld + 1 end end }
function ns.flipClick(line) game.clicked = line.id end
