-- "Profit at Average Price:" on the Profit tab (a Discord ask, 2026-12-10).
--
-- One odd listing skews the Profit tab: a 75s posting on an item that sells
-- for 7s makes the craft look like gold, because profit is counted at
-- today's cheapest listing. With the switch on, the tab counts the week's
-- average instead: the daily price list's week average first, then the
-- average of the player's own scans this week, else today's price as before.
--
-- What must hold:
--   1. Off (the default), nothing changes.
--   2. On, the week's average from the player's own scans is the sale.
--   3. On, the daily price list's week average comes first.
--   4. On, with no average known, today's price stands.
--   5. The sale the Sell tab would make (no method) never changes.
--   6. A cheapest listing under the average is the sale counted, with this
--      switch or List At: Average Price (a player's report, 2026-12-22: a
--      bar listed at 7s 94c counted at 48s 05c). What gets listed stays.

local GLOBALS = { "CreateFrame", "GetTime", "time", "C_Item" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

CreateFrame = function()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
GetTime = function() return 1000 end
local NOW = 2000000
time = function() return NOW end

local OIL, LINEN, RECIPE = 5000, 2589, 300
local DAY = 86400

-- A vendor pays 1c, so the auction house is always the sale here.
C_Item = { GetItemInfo = function(itemID)
    return "item " .. itemID, "link", 1, 1, 1, "", "", 20, "", "", 1
end }

local recipe = { recipeID = RECIPE, name = "Oil", outputItemID = OIL,
    quantityMin = 1, quantityMax = 1, reagents = { { itemID = LINEN, quantity = 7 } } }

local settings = { undercutCopper = 1, auctionCut = 0.05, expectedRelists = 2, minProfit = 0,
    staleAfterSeconds = 48 * 3600, valueOwnedMaterials = true, unscannedMarkupPercent = 50,
    priceUnscannedCrafts = true, ignoreDeposit = true }

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterEvent = noop
ns.RegisterCommand = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local priceTable = {}
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Me" end,
    GetPriceTable = function() return priceTable end,
}
ns.Recipes = {
    GetAll = function() return { [RECIPE] = recipe } end,
    Get = function() return recipe end,
    GetAny = function() return recipe, "Me" end,
    GetAccountWide = function() return { [RECIPE] = recipe } end,
    GetCharacterName = function() return "Me" end,
    IsDropped = function() return false end,
}
ns.Inventory = {
    GetBagCount = function() return 0 end, GetCharacterBagCount = function() return 0 end,
    GetBankCount = function() return 0 end, GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
}
ns.Vendor = { GetUnitPrice = function() return nil end }
ns.Scanner = { GetCommodityStatus = function() return true end }
ns.Auctions = { GetRoom = function() return nil, 0, 0, 0, 0, 0 end }
ns.Posting = { MIN_DEPOSIT = 1, GetCachedUnitDeposit = function() return 0 end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

local Profit, Prices = ns.Profit, ns.Prices

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-58s %-10s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

-- Linen at 10c: 70c of materials. Today one oil is listed, at 75s.
Prices:Record(LINEN, 10, 10, 500, NOW, 10, nil)
Prices:Record(OIL, 7500, 7500, 1, NOW, 7500, nil)

-- Earlier this week it sold for 7s: readings 6, 4 and 2 days back, and one
-- from three weeks ago at 1g that is too old to count.
local record = priceTable[OIL]
record.history = {}
Prices.AddReading(record, NOW - 21 * DAY, 10000, 5)
Prices.AddReading(record, NOW - 6 * DAY, 700, 5)
Prices.AddReading(record, NOW - 4 * DAY, 700, 5)
Prices.AddReading(record, NOW - 2 * DAY, 700, 5)

print("")
print("off, the default")
local a = Profit:Analyse(RECIPE, nil, "auction")
check("profit is counted at today's 75s listing", a.unitRevenue, 7499)
check("not as an average", a.priceAverage, nil)

print("")
print("on, with your own scans this week")
settings.profitAverage = true
a = Profit:Analyse(RECIPE, nil, "auction")
check("the week's average from your scans is the sale", a.unitRevenue, 700)
check("from your scans", a.priceAverage, "scans")
check("its basis says average", a.priceBasis, "average")
check("profit follows it", a.profit, 700 - 35 - 70)
a = Profit:Analyse(RECIPE, nil, "best")
check("Best counts it too", a.unitRevenue, 700)
check("the Sell tab's own sale is left alone", Profit:Analyse(RECIPE).unitRevenue, 7499)

print("")
print("on, with the daily price list's week average")
ns.DailyPrices = {
    Info = function(_, id) if id == OIL then return { week = 650, days = 9, at = NOW } end end,
    Fresh = function(info) return NOW - info.at < 3 * DAY end,
    Week = function(info) return info.days >= 7 and info.week or nil end,
}
a = Profit:Analyse(RECIPE, nil, "auction")
check("the list's week average comes first", a.unitRevenue, 650)
check("from the list", a.priceAverage, "list")

print("")
print("on, with too few days on the list and too few scans")
ns.DailyPrices.Info = function() return { week = 650, days = 3, at = NOW } end
record.history = {}
Prices.AddReading(record, NOW - DAY, 700, 5)
a = Profit:Analyse(RECIPE, nil, "auction")
check("today's price stands", a.unitRevenue, 7499)
check("not as an average", a.priceAverage, nil)

print("")
print("a cheapest listing far under the average")
ns.DailyPrices = nil
-- Usually 48s 05c, and now there are plenty at 7s 94c.
priceTable[OIL] = nil
Prices:Record(OIL, 794, 794, 50, NOW, 794, nil)
record = priceTable[OIL]
record.market = 4805
record.history = {}
for days = 1, 4 do Prices.AddReading(record, NOW - days * DAY, 4805, 5) end
a = Profit:Analyse(RECIPE, nil, "best")
check("Profit at Average Price: the cheapest listing is counted", a.unitRevenue, 793)
check("not as an average", a.priceAverage, nil)
settings.profitAverage, settings.listAt = false, "average"
a = Profit:Analyse(RECIPE, nil, "best")
check("List At: Average Price: the cheapest listing is counted", a.unitRevenue, 794)
check("profit follows it", math.floor(a.profit + 0.5), math.floor(794 * 0.95 - 70 + 0.5))
check("the pane is told it is not the listing price", a.countsCheapest, true)
check("the Queue and the craft pane count the same (Profit: AH)",
    Profit:AnalyseCounted(RECIPE, nil, nil).unitRevenue, 794)
check("/bts why has the price it lists at", a.listsAt, 4805)
check("it still lists at the average", Profit:Analyse(RECIPE).unitRevenue, 4805)
settings.profitAverage = true
check("both on, the same", Profit:Analyse(RECIPE, nil, "best").unitRevenue, 794)
settings.listAt = nil
local overcut = Profit.Overcut
Profit.Overcut = function() return 1500, "why" end
a = Profit:Analyse(RECIPE, nil, "best")
check("overcutting: the cheapest listing is counted", a.unitRevenue, 794)
check("and the pane is told it lists higher", a.countsCheapest and a.listsAt, 1500)
Profit.Overcut = overcut
settings.listAt = "average"
-- The average is the lower one: it is still what counts.
priceTable[OIL] = nil
Prices:Record(OIL, 7500, 7500, 1, NOW, 7500, nil)
priceTable[OIL].market = 700
priceTable[OIL].history = {}
for days = 1, 4 do Prices.AddReading(priceTable[OIL], NOW - days * DAY, 700, 5) end
a = Profit:Analyse(RECIPE, nil, "best")
check("a lower average still counts", a.unitRevenue, 700)
settings.profitAverage, settings.listAt = false, nil

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "profit average checks failed")
