-- Post at Minimum Profit lists only what is in the bags at the minimum.
--
-- The owner (2026-11-17): turning it on made the Profit tab show every craft
-- as worth making, because the Profit tab prices crafts through the same
-- chooser the Sell tab lists at, and that chooser lifted every undercut
-- price up to the least that makes the Minimum Profit. Now only listing
-- what is already in the bags (Posting:GetPostPrice) gets the lift.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "GetTime", "time", "C_Item" })

local rig = dofile(lfs_cwd .. "/tools/rig_pricing.lua")
local BAG, WOOL, BAG_RECIPE, Recipe, ns = rig.BAG, rig.WOOL, rig.BAG_RECIPE, rig.Recipe, rig.ns
local priceTable, Cost, Profit, Posting = rig.priceTable, rig.Cost, rig.Profit, rig.Posting
GetTime = function() return 1000 end
local settings = { undercutCopper = 1, auctionCut = 0.05, expectedRelists = 1, minProfit = 100, postAtMinProfit = false,
    staleAfterSeconds = 48 * 3600, valueOwnedMaterials = true, unscannedMarkupPercent = 50,
    priceUnscannedCrafts = true }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return rig.current end,
    GetPriceTable = function() return priceTable end,
}
ns.Inventory = {
    GetBagCount = function() return 0 end, GetCharacterBagCount = function() return 0 end,
    GetBankCount = function() return 0 end, GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
}

local check = Suite.Same

local crafts = { [BAG_RECIPE] = Recipe(BAG_RECIPE, "Woolen Reagent Bag", BAG) }
rig.current, rig.byCharacter = "Crafter", { Crafter = crafts }
Cost:InvalidateIndex()

-- Ten wool at 30c is 3s of materials. Others sell the bag for 2s.
ns.Prices:Record(WOOL, 30, 30, 200, time(), 30, nil)
ns.Prices:Record(BAG, 200, 200, 3, time(), 200, nil)

local function Walk(label)
    print("")
    print(label)
    local row = Profit:Analyse(BAG_RECIPE)
    check("the Profit tab prices the bag at what others ask", row.unitRevenue, 199)
    check("so it shows a loss", row.profit ~= nil and row.profit < 0, true)
end

Walk("Post at Minimum Profit off")
local offPrice = Posting:GetPostPrice(BAG, false)
check("the Sell list follows others down", offPrice, 199)

settings.postAtMinProfit = true
Walk("Post at Minimum Profit on")
local onPrice, basis = Posting:GetPostPrice(BAG, false)
check("the bag in your bags lists at your minimum", basis, "minprofit")
check("at a price that covers the 3s of materials and 1s profit", onPrice ~= nil and onPrice >= 400, true)
local tabPrice = Profit:ChoosePostPrice(BAG)
check("a craft list asking the price still sees what others ask", tabPrice, 199)
settings.postAtMinProfit = false
