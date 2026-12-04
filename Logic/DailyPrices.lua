-- Blackthornes Tradeskills -- Logic/DailyPrices.lua
-- The daily price list (the Blackthornes Prices addon), asked last.
--
-- The owner said build it (2026-12-03, from the price trends mockup). Read
-- only, inside a pcall, with no TOC dependency, through the Prices addon's
-- own calls (kept stable in that repo, Core.lua):
--
--   _G.BlackthornesPrices:Get(itemID)     -- market, cheapest, quantity, at
--   _G.BlackthornesPrices:Trends(itemID)  -- week, month, soldPerDay, days, at
--
-- Both answer for the whole region on the player's side. Prices:GetValue
-- asks here only when your scans, your other account, your guild, your
-- realm, TSM and Auctionator all had nothing ("rival" never asks). The
-- tooltip and the Sell list also read the trends: a week's and a month's
-- average, about how many sell a day, and so how long what's listed takes
-- to sell.
--
-- Shown only when it can be trusted: Trend, Sold a Day and Sells In are
-- left out when the list is more than STALE_AFTER old; Week Average needs
-- WEEK_DAYS of prices behind it and Month Average and Trend MONTH_DAYS.
-- Prices are read many times a redraw, so each answer is kept CACHE_FOR
-- seconds. Prices are by item ID, so nothing secret is ever read.

local _, ns = ...

local DailyPrices = ns.NewModule("DailyPrices")

DailyPrices.CACHE_FOR = 60
DailyPrices.STALE_AFTER = 3 * 86400
DailyPrices.WEEK_DAYS = 7
DailyPrices.MONTH_DAYS = 30
-- Under this, up or down, reads as steady (the Last 7 Days line uses the same).
DailyPrices.STEADY = 0.10
DailyPrices.MAX_PRICE = 1e11          -- above this is not a price (10 million gold)
DailyPrices.ASKS = { market = true, min = true, lowest = true }

local cache = {}                      -- [itemID] = { info or false, at }
DailyPrices.used = 0                  -- prices taken from the list this session

local function Source()
    local addon = rawget(_G, "BlackthornesPrices")
    if type(addon) ~= "table" or type(addon.Get) ~= "function" then return nil end
    return addon
end

function DailyPrices:Loaded()
    return Source() ~= nil
end

local function Money(value)
    if type(value) ~= "number" or value ~= value or value <= 0 or value > DailyPrices.MAX_PRICE then
        return nil
    end
    return math.floor(value + 0.5)
end

local function Count(value)
    if type(value) ~= "number" or value ~= value or value < 0 then return nil end
    return value
end

local function Read(addon, itemID)
    local ok, market, cheapest, quantity, at = pcall(addon.Get, addon, itemID)
    if not ok then return nil end
    market = Money(market)
    if not market then return nil end
    local info = {
        market = market,
        cheapest = Money(cheapest),
        quantity = Count(quantity),
        at = type(at) == "number" and at or nil,
        days = 0,
    }
    if type(addon.Trends) == "function" then
        local okT, week, month, sold, days = pcall(addon.Trends, addon, itemID)
        if okT then
            info.week = Money(week)
            info.month = Money(month)
            info.soldPerDay = Count(sold)
            info.days = type(days) == "number" and days or 0
        end
    end
    return info
end

--- Everything the list knows about an item, or nil:
--- { market, cheapest, quantity, at, week, month, soldPerDay, days }.
function DailyPrices:Info(itemID)
    if type(itemID) ~= "number" then return nil end
    local addon = Source()
    if not addon then return nil end
    local now = GetTime and GetTime() or 0
    local entry = cache[itemID]
    if entry and now - entry[2] < self.CACHE_FOR then return entry[1] or nil end
    local info = Read(addon, itemID)
    cache[itemID] = { info or false, now }
    return info
end

--- The list's price for one, in copper, or nil. Same `which` as
--- Prices:GetValue: the cheapest for "min" and "lowest", else the market.
function DailyPrices:GetValue(itemID, which)
    which = which or "market"
    if not self.ASKS[which] then return nil end
    local info = self:Info(itemID)
    if not info then return nil end
    if which == "market" then return info.market end
    return info.cheapest or info.market
end

--- How old the list is, in seconds, or nil.
function DailyPrices.Age(info)
    if type(info) ~= "table" or not info.at then return nil end
    return math.max(0, time() - info.at)
end

--- True while the list is new enough for Trend, Sold a Day and Sells In.
function DailyPrices.Fresh(info)
    local age = DailyPrices.Age(info)
    return age ~= nil and age <= DailyPrices.STALE_AFTER
end

function DailyPrices.Week(info)
    if type(info) ~= "table" or (info.days or 0) < DailyPrices.WEEK_DAYS then return nil end
    return info.week
end

function DailyPrices.Month(info)
    if type(info) ~= "table" or (info.days or 0) < DailyPrices.MONTH_DAYS then return nil end
    return info.month
end

--- The week's average against the month's, as a fraction (0.11 is up 11%),
--- or nil while there are too few days or the list is old.
function DailyPrices.Trend(info)
    if not DailyPrices.Fresh(info) then return nil end
    local week, month = info.week, DailyPrices.Month(info)
    if not (week and month and month > 0) then return nil end
    return (week - month) / month
end

--- About how many sell a day, or nil when the list is old or doesn't know.
function DailyPrices.SoldPerDay(info)
    if not DailyPrices.Fresh(info) then return nil end
    return info.soldPerDay
end

--- About how many days what's listed now takes to sell, from a count up
--- and a count sold a day. nil when either is missing or nothing sells.
function DailyPrices.SellsIn(listed, perDay)
    if type(listed) ~= "number" or type(perDay) ~= "number" or perDay <= 0 or listed < 0 then
        return nil
    end
    return math.max(1, math.floor(listed / perDay + 0.5))
end

--- Sells In from two numbers of the same place: your own count listed
--- with your own sold a day, else the list's count with the list's sold a
--- day (while the list is new). Never one of each: your scan counts one
--- auction house and the list the whole region, and mixed they said about
--- 2 days for what takes 15 (found 2026-12-04).
-- @param ownListed how many your scan saw listed, or nil
-- @param ownPerDay sold a day from your scans (or TSM), or nil
-- @param info the list's answer (DailyPrices:Info), or nil
function DailyPrices.SellsInFor(ownListed, ownPerDay, info)
    if type(ownListed) == "number" and type(ownPerDay) == "number" then
        return DailyPrices.SellsIn(ownListed, ownPerDay)
    end
    if type(info) ~= "table" or not DailyPrices.Fresh(info) then return nil end
    return DailyPrices.SellsIn(info.quantity, DailyPrices.SoldPerDay(info))
end

--- What the Sell list's second line says for an item: the price trend (a
--- fraction) and about how many days to sell, each nil when not known.
--- Your own scans win, the list fills in what they don't have; Sells In
--- takes both its numbers from one of them (SellsInFor).
function DailyPrices:Outlook(itemID)
    local prices = ns.Prices
    local trend, perDay, listed

    if prices and type(prices.GetTrend) == "function" then
        local ok, own = pcall(prices.GetTrend, prices, itemID)
        if ok and type(own) == "number" then trend = own end
    end
    if prices and type(prices.GetUnitsSoldPerDay) == "function" then
        local ok, own = pcall(prices.GetUnitsSoldPerDay, prices, itemID)
        if ok and type(own) == "number" then perDay = own end
    end
    local record = prices and type(prices.Get) == "function" and prices:Get(itemID)
    if type(record) == "table" and type(record.quantity) == "number" and record.seen then
        listed = record.quantity
    end

    local info = self:Info(itemID)
    if info and trend == nil then trend = DailyPrices.Trend(info) end
    return trend, DailyPrices.SellsInFor(listed, perDay, info)
end

--- Forget kept answers (a new list was loaded, or for the tests).
function DailyPrices:Forget()
    cache = {}
end

--- Called by Prices:GetValue when it hands out a price from the list.
function DailyPrices:Used()
    self.used = self.used + 1
end
