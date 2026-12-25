-- The recipes and prices the Profit tab's ways of counting are tried on.

local rig = {}
local function noop() end

CreateFrame = function()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
GetTime = function() return 1000 end
time = function() return 100000 end

local BELT, LINEN, RECIPE, DUST, ESSENCE = 5000, 2589, 300, 10940, 10938

-- What a vendor pays is the eleventh return: 80c for the belt.
C_Item = { GetItemInfo = function(itemID)
    return "item " .. itemID, "link", 1, 1, 1, "", "", 1, "", "", itemID == BELT and 80 or 1
end }

local recipe = { recipeID = RECIPE, name = "Linen Belt", outputItemID = BELT,
    quantityMin = 1, quantityMax = 1, reagents = { { itemID = LINEN, quantity = 7 } } }

-- Two listings to sell: the first runs out and keeps its deposit, so one
-- deposit counts. A sale hands the deposit back.
local settings = { undercutCopper = 1, auctionCut = 0.05, expectedRelists = 2, minProfit = 0,
    staleAfterSeconds = 48 * 3600, valueOwnedMaterials = true, unscannedMarkupPercent = 50,
    priceUnscannedCrafts = true }

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterEvent = noop
rig.commands, rig.printed = {}, {}
ns.RegisterCommand = function(name, _, fn) rig.commands[name] = fn end
ns.Print = function(text) rig.printed[#rig.printed + 1] = text end
ns.PrintRaw = function(text) rig.printed[#rig.printed + 1] = text end
ns.Debug, ns.Warn = noop, noop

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
    Find = function() return { recipe } end,
    GetDisplayLink = function() return "[Linen Belt]" end,
}
ns.Inventory = {
    GetBagCount = function() return 0 end, GetCharacterBagCount = function() return 0 end,
    GetBankCount = function() return 0 end, GetOwnedCount = function() return 0 end,
    GetAltTotal = function() return 0 end,
}
ns.Vendor = { GetUnitPrice = function() return nil end }
ns.Scanner = { GetCommodityStatus = function() return true end }
ns.Auctions = { GetRoom = function() return nil, 0, 0, 0, 0, 0 end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

-- A deposit of 3c a belt is known from the last listing, but a listing on
-- Forever never pays less than 1s, so the 1s is what is held and lost.
-- These checks set a 1s least deposit (Forever's rule from 2026-11-06 to
-- 2026-11-10) to test the floor; the 1c rule now is in test_mindeposit.lua.
ns.Posting = { MIN_DEPOSIT = 100, GetCachedUnitDeposit = function() return 3 end }

local Profit = ns.Profit
-- The belt disenchants to 2s of materials on average, and needs Enchanting 50.
-- `rig.enchanterSkill` is who can disenchant: nil until a suite sets it.
rig.disenchantable = true
ns.Disenchant = {
    IsDisenchantable = function() return rig.disenchantable end,
    GetValue = function()
        if rig.disenchantable then
            -- As Disenchant:GetValue hands them back since the value became
            -- an average: every outcome counted, the usual one marked likely.
            return 200, nil, { outcomes = {
                { itemID = DUST, counted = true, likely = true },
                { itemID = ESSENCE, counted = true, likely = false },
            } }
        end
    end,
    GetBestEnchanter = function() return rig.enchanterSkill, rig.enchanterSkill and "Ana" or nil end,
    GetItemFacts = function() return { skill = 50 } end,
}

rig.noop, rig.BELT, rig.LINEN, rig.RECIPE, rig.DUST = noop, BELT, LINEN, RECIPE, DUST
rig.settings, rig.ns, rig.Profit = settings, ns, Profit
return rig
