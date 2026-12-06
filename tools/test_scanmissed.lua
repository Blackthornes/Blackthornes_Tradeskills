-- A price the newest scan did not read is marked on the Profit tab.
--
-- A player's report (2026-12-06): after the morning's scan a few crafts
-- still showed a profit, and sold at a loss once listed, though each had
-- dozens of listings. A page-by-page scan stops at the page limit, and an
-- item on a later page keeps the price of the scan before. The Profit tab
-- gave no sign: AGE stayed grey until a price was two days old, and it
-- read the made item's price only, never a material's.
--
-- What must hold:
--   1. After a scan that reads everything, nothing is marked.
--   2. After a scan that stops at the page limit, a craft whose own price
--      it did not reach is marked, and AGE is that old price's age.
--   3. The same for a craft whose material it did not reach: AGE is the
--      oldest price the profit is made from.
--   4. A material a vendor sells, one sold out in a whole scan, and one a
--      guildmate priced since are not marked.
--   5. The next scan that reads them takes the mark off.
--   6. With a guildmate's newer price or TSM's standing in for a material,
--      every one a craft needs costs that price. Two or more used to go up
--      your own older book.
--
-- Drives the real Prices.lua, Scanner.lua, Cost.lua and Profit.lua.

local GLOBALS = { "CreateFrame", "GetTime", "time", "C_Timer", "C_Item", "C_AuctionHouse" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local function Blank()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end

local now = 100000
CreateFrame = function() return Blank() end
GetTime = function() return 1000 end
time = function() return now end
C_Timer = {
    After = noop,
    NewTimer = function() return { Cancel = noop } end,
    NewTicker = function() return { Cancel = noop } end,
}
C_Item = { GetItemInfo = function() return "item", "link", 1, 1, 1, "", "", 20, "", "", nil end }
C_AuctionHouse = {}

local BAG, WOOL, THREAD, LINEN = 4245, 2592, 2320, 2589
local BAG_RECIPE = 201

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local settings = {
    undercutCopper = 1, auctionCut = 0.05, expectedRelists = 1, minProfit = 0,
    staleAfterSeconds = 48 * 3600, valueOwnedMaterials = true,
    unscannedMarkupPercent = 50, priceUnscannedCrafts = true,
}

local realm = "TestRealm-Alliance"
local priceTable = {}
ns.db = { commodity = { [BAG] = false, [WOOL] = true, [LINEN] = true } }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Tester-Realm" end,
    GetRealmKey = function() return realm end,
    GetPriceTable = function() return priceTable end,
}

local recipes = {
    [BAG_RECIPE] = {
        recipeID = BAG_RECIPE, name = "Woolen Bag", outputItemID = BAG,
        quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = WOOL, quantity = 10 }, { itemID = THREAD, quantity = 1 } },
    },
}
ns.Recipes = {
    GetAll = function() return recipes end,
    GetAny = function(_, recipeID) return recipes[recipeID], "Tester-Realm" end,
    Get = function(_, recipeID) return recipes[recipeID] end,
    GetCharacterName = function() return "Tester" end,
}
ns.Inventory = {
    GetBagCount = function() return 0 end,
    GetCharacterBagCount = function() return 0 end,
    GetBankCount = function() return 0 end,
    GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
    GetCarriedBags = function() return {} end,
}
-- A vendor sells the thread, so it has no auction price to grow old.
ns.Vendor = { GetUnitPrice = function(_, itemID) return itemID == THREAD and 100 or nil end }
ns.Posting = { GetCachedUnitDeposit = function() return nil end, NoteScanned = noop }
ns.Auctions = {
    GetRoom = function() return nil, 0, 0, 0, nil, 0 end,
    GetPostedCount = function() return 0 end,
}
ns.UI = { OnScanComplete = noop }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

local Prices, Scanner, Profit = ns.Prices, ns.Scanner, ns.Profit
ns.Util.NewWorker = nil     -- every sweep here is written at once

local passed, failed = 0, 0
local function check(label, got, want)
    if got == want then
        passed = passed + 1
        print(("  ok  %s"):format(label))
    else
        failed = failed + 1
        print(("  FAILED: %s (got %s, wanted %s)"):format(label, tostring(got), tostring(want)))
    end
end

local DAY = 86400

--- A scan that read every row: `book` is { [itemID] = unit price }.
local function WholeScan(book)
    local observations = {}
    for itemID, price in pairs(book) do
        observations[itemID] = {}
        for i = 1, 30 do
            observations[itemID][i] = { unitPrice = price, quantity = 1, isOwn = false }
        end
    end
    local startedAt = time()
    Prices:CommitScan(observations, time())
    local seen = {}
    for itemID in pairs(book) do seen[itemID] = true end
    Prices:ClearMissing(seen, startedAt, time())
end

--- A page-by-page scan that stopped at the page limit after these rows.
local function PageLimitScan(book)
    local results = {}
    for itemID, price in pairs(book) do
        results[#results + 1] = { itemKey = { itemID = itemID }, minPrice = price, totalQuantity = 30 }
    end
    Scanner.isScanning, Scanner.isBrowsing = true, true
    Scanner.scanStartedWall = time()
    Scanner:CommitBrowseResults(results, { capped = true })
end

local function Analyse()
    return Profit:Analyse(BAG_RECIPE)
end

print("\na scan that reads everything")
-- Wool 1s, the bag 30s: 10 wool and a thread make it for 11s.
WholeScan({ [BAG] = 3000, [WOOL] = 100, [LINEN] = 50 })
local a = Analyse()
check("the craft shows a profit", a.profit > 0, true)
check("its price was read just now", a.age, 0)
check("nothing is marked", Profit.AgeIsOld(a), false)

print("\nthe next day, a scan that stops at the page limit before the bag")
-- The bag fell to 15s overnight and wool is the same. Only wool and linen
-- sat on the pages read.
now = now + DAY
PageLimitScan({ [WOOL] = 100, [LINEN] = 50 })
a = Analyse()
check("the bag still shows yesterday's price", a.unitRevenue, 2999)
check("AGE is a day", a.age, DAY)
check("the scan missed it", a.scanMissed, true)
check("and the row is marked", Profit.AgeIsOld(a), true)
check("Prices says so for the bag", Prices:MissedByScan(BAG), true)
check("and not for wool", Prices:MissedByScan(WOOL), false)

print("\nthe same scan again, reaching the bag but not wool")
-- Wool is now 4s, so the bag costs 41s to make and sells for 15s.
now = now + 3600
PageLimitScan({ [BAG] = 1500, [LINEN] = 50 })
a = Analyse()
check("the bag's price is today's", a.unitRevenue, 1499)
check("wool still costs yesterday's price", a.totalCost, 1100)
check("AGE is the oldest price in the sum, wool's", a.age, 3600)
check("the scan missed a material", a.scanMissed, true)
check("and the row is marked", Profit.AgeIsOld(a), true)
check("a thread from the vendor has no price to miss", Prices:MissedByScan(THREAD), false)

print("\na guildmate priced wool since")
ns.GuildPrices = {
    IsOn = function() return true end,
    GetValue = function(_, itemID, _, _, since)
        if itemID == WOOL and (not since or since < now) then return 400, now end
        return nil
    end,
}
a = Analyse()
check("all ten cost their price, not the old book's", a.totalCost, 4100)
check("so wool is not marked", Prices:MissedByScan(WOOL), false)
check("nor the row", Profit.AgeIsOld(a), false)
check("AGE is their price's age", a.age, 0)
ns.GuildPrices = nil

print("\nPrefer TSM Prices, with TSM saying wool is 3s")
settings.preferTsmPrices = true
ns.TSMPrices = {
    GetValue = function(_, itemID) return itemID == WOOL and 300 or nil end,
}
a = Analyse()
check("all ten cost TSM's price", a.totalCost, 3100)
check("wool is not marked", Prices:MissedByScan(WOOL), false)
check("AGE is the bag's, read just now", a.age, 0)
settings.preferTsmPrices = nil
ns.TSMPrices = nil
a = Analyse()
check("switched off, wool is the old book's price again", a.totalCost, 1100)

print("\na scan that reads everything again")
now = now + 3600
WholeScan({ [BAG] = 1500, [WOOL] = 400 })
a = Analyse()
check("the cost is today's", a.totalCost, 4100)
check("the craft shows its loss", a.profit < 0, true)
check("AGE is now", a.age, 0)
check("nothing is marked", Profit.AgeIsOld(a), false)
check("linen sold out, which the scan saw", Prices:MissedByScan(LINEN), false)

print("\nno scan yet")
priceTable[BAG] = nil
priceTable[WOOL] = { market = 100, seen = now - 5 * DAY }
ns.db.lastFullScanByRealm, ns.db.lastCappedScanByRealm = nil, nil
ns.db.lastFullScan = nil
check("with no scan on record nothing is marked", Prices:MissedByScan(WOOL), false)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("\n%d check(s) passed, %d failed\n"):format(passed, failed))
if failed > 0 then error(("%d check(s) failed"):format(failed)) end
