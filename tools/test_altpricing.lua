-- A craft priced the same whoever is logged in.
--
-- The recipe behind an item was looked up among the logged-in character's
-- crafts only. On a bank alt posting what the crafter mailed it, and on the
-- Profit tab with "All characters" ticked, an alt's craft was then priced as
-- if nobody could make it:
--   * every listing yours: market value (your own old price), not the markup
--     over materials;
--   * never scanned: "output has no price data", so the row was hidden;
--   * a rival on an item auction: matched, never undercut, "the cost to make
--     this is unknown";
--   * listing below what the materials cost was not refused.
-- Sub-crafts still come from the logged-in character's own crafts.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "GetTime", "time", "C_Item" })

local rig = dofile(lfs_cwd .. "/tools/rig_pricing.lua")
local BAG, SATCHEL, WOOL, BAG_RECIPE = rig.BAG, rig.SATCHEL, rig.WOOL, rig.BAG_RECIPE
local SATCHEL_RECIPE, Recipe, itemAuction = rig.SATCHEL_RECIPE, rig.Recipe, rig.itemAuction
local ns, priceTable, Cost, Profit = rig.ns, rig.priceTable, rig.Cost, rig.Profit
local Posting = rig.Posting
local settings = { undercutCopper = 1, auctionCut = 0.05, expectedRelists = 1, minProfit = 0,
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
}

local check = Suite.Same

-- Wool at 30c, so ten of it is 3s of materials, and 4s 50c with the 50%
-- markup. Every listing of the bag is yours, at 2s.
ns.Prices:Record(WOOL, 30, 30, 200, time(), 30, nil)
ns.Prices:Record(BAG, 200, 200, 2, time(), nil, 200)

local function LogIn(key, recipesBy)
    rig.current, rig.byCharacter = key, recipesBy
    Cost:InvalidateIndex()
end

local function Prices(label)
    print("")
    print(label)
    local bag = Profit:Analyse(BAG_RECIPE)
    local satchel = Profit:Analyse(SATCHEL_RECIPE)
    -- Profit counts the market value when every listing is yours
    -- (2026-11-22); the markup the Sell tab lists at is kept as listsAt.
    check("the bag lists at the markup", bag.listsAt, 450)
    check("its profit counts the market value", bag.unitRevenue, 200)
    check("as nothing else is listed", bag.priceBasis, "uncontested")
    check("the never-scanned satchel is priced from materials", satchel.unitRevenue, 450)
    check("as an estimate", satchel.priceBasis, "derived")

    local price, basis = Profit:ChoosePostPrice(BAG)
    check("the Sell tab lists the bag at the markup", price, 450)
    check("for the same reason", basis, "uncontested")
end

local crafts = { [BAG_RECIPE] = Recipe(BAG_RECIPE, "Woolen Reagent Bag", BAG),
                 [SATCHEL_RECIPE] = Recipe(SATCHEL_RECIPE, "Woolen Satchel", SATCHEL) }

LogIn("Crafter", { Crafter = crafts })
Prices("logged in on the crafter")

LogIn("Bank", { Crafter = crafts, Bank = {} })
Prices("logged in on a bank alt that knows none of it")

print("")
print("a rival on an item auction, seen from the bank alt")

itemAuction[BAG] = true
ns.Prices:Record(BAG, 600, 600, 3, time(), 600, nil)
do
    local price, basis, why = Profit:ChoosePostPrice(BAG)
    check("it undercuts by the copper", price, 599)
    check("rather than matching", basis, "undercut")
    check("with no word of an unknown cost", why, nil)
end

print("")
print("listing below what the materials cost, from the bank alt")

check("2s is refused: the materials cost 3s", Posting:BelowCost(BAG, 200), 300)
check("4s is let through", Posting:BelowCost(BAG, 400), nil)
settings.allowPostingAtALoss = true
check("and 2s is let through with selling at a loss on", Posting:BelowCost(BAG, 200), nil)
settings.allowPostingAtALoss = nil

print("")
print("sub-crafts stay with who is logged in")

check("the bank alt is not offered the bag as a sub-craft", Cost:FindRecipeForItem(BAG), nil)
check("but prices it off the crafter's recipe", Cost:FindAnyRecipeForItem(BAG), BAG_RECIPE)
LogIn("Crafter", { Crafter = crafts })
check("the crafter is offered it", Cost:FindRecipeForItem(BAG), BAG_RECIPE)
