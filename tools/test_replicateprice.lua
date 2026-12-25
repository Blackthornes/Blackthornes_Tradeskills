-- Quick full scan rows quote their whole quantity, commodities included.
--
-- The addon read a commodity row's buyout as the price of one. /bts verify on
-- Linen Cloth in game (2026-09-29) settled it: a fresh search said 40c each
-- and 84c market, while the quick scan had stored 83c as the cheapest and a
-- market of 13s 38c. Every reagent cost built on those numbers was inflated.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
local printed = {}
ns.Print = function(msg) printed[#printed + 1] = msg end
ns.PrintRaw, ns.Debug = function() end, function() end

ns.Util = {
    Comma = function(n) return tostring(n) end,
}

local settings = {}
local priceTable = {}
ns.Config = {
    Get = function(_, k) return settings[k] end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.db = {}

time = os.time
GetTime = function() return 1000 end

local browseResults, full = {}, false
C_AuctionHouse = {
    GetBrowseResults = function() return browseResults end,
    HasFullBrowseResults = function() return full end,
    RequestMoreBrowseResults = function() return true end,
    SendBrowseQuery = function() return true end,
    ReplicateItems = function() end,
}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)

local Prices, Scanner = ns.Prices, ns.Scanner

-- Run the worker straight through.
ns.Util.NewWorker = function(opts)
    return { Start = function(_, items)
        for _, item in ipairs(items) do opts.onItem(item) end
        if opts.onDone then opts.onDone() end
    end, Run = function(self, items) self:Start(items) end }
end
ns.Util.UnitPriceFromStack = function(_, total, quantity)
    if not quantity or quantity <= 1 or total < quantity then return total end
    return math.floor(total / quantity)
end

local LINEN, SWORD = 2589, 9999
local rows = {
    -- count, buyout (the whole row), itemID
    { 2, 83, LINEN },     -- 41.5c each
    { 250, 10000, LINEN },-- 40c each, a row bigger than a stack
    { 1, 45, LINEN },
    { 1, 5000, SWORD },   -- an item auction
}
C_AuctionHouse.GetReplicateItemInfo = function(index)
    local row = rows[index + 1]
    if not row then return nil end
    return "x", 0, row[1], 1, true, 1, "", 0, 0, row[2], 0, false, nil,
        "Rival", "Rival-TestRealm", 0, row[3], true
end
Scanner.GetCommodityStatus = function(_, itemID) return itemID == LINEN end

local check = Suite.Check

-- What the old reading left behind: a market 16 times too high.
priceTable[LINEN] = { market = 1338, min = 83, scans = 5, history = {}, seen = 1 }

print("\nreading a quick full scan")
Scanner:ReadReplicateResults(#rows)

local linen = Prices:Get(LINEN)
check("linen was recorded", linen ~= nil)
check("its cheapest is 40c each, not a whole row", linen and linen.min == 40)
check("its market is near 40c, not in silver", linen and linen.market and linen.market < 50)
check("the old history is kept", linen and linen.history ~= nil)

-- Only once: after that, market value averages across scans as usual.
check("the reset is remembered on the price", linen and linen.rowPriceFixed == true)
check("the old account-wide mark is not written", ns.db.commodityRowPriceFixed == nil)
linen.market = 60
Scanner:ReadReplicateResults(#rows)
check("a later scan averages instead of starting afresh", Prices:Get(LINEN).market > 45)
local sword = Prices:Get(SWORD)
check("an item auction of one is still its buyout", sword and sword.min == 5000)
