-- A new listing held to your own cheaper listing after it was gone (a bug
-- pass, 2026-12-14).
--
-- You have potions up at 1g and 2g, and others sell at 3g. The 1g one is
-- cancelled or sells, and your auctions are read again: one up, at 2g. The
-- next potion still listed at 1g, "You have one listed for less", for 10
-- minutes after the price check. Profit:YourCheapest read the scan's own
-- price (record.ownMin) and only let it go when none of yours was up.
--
-- What this pins down:
--   * with a dearer one still up, a new listing is held to the dearer one;
--   * with none up, the scan's own price is let go (the 2026-12-07 audit);
--   * before your auctions are read, the scan's word stands;
--   * another character's auctions don't hold yours.
--
-- (The world below is tools/test_ownlisting.lua's, with the real
-- Data/Auctions.lua reading the game's list of your auctions.)

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

-- Core/Util.lua builds a worker frame at load time; it only has to exist.
CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

GetTime = function() return os.clock() end
time = time or os.time

--------------------------------------------------------------------------------
-- The world this test describes
--------------------------------------------------------------------------------

local POTION = 3928         -- a commodity: sells by the unit, takes copper
local BELT   = 7357         -- an item auction: whole silver only
local HERB   = 2453         -- a reagent
local VIAL   = 3371         -- a second reagent

local POTION_RECIPE, BELT_RECIPE = 101, 102

local settings, bags, vendorSells

local recipes = {
    [POTION_RECIPE] = {
        recipeID = POTION_RECIPE, name = "Potion", outputItemID = POTION,
        quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = HERB, quantity = 2 }, { itemID = VIAL, quantity = 1 } },
    },
    [BELT_RECIPE] = {
        recipeID = BELT_RECIPE, name = "Belt", outputItemID = BELT,
        quantityMin = 1, quantityMax = 1,
        reagents = { { itemID = HERB, quantity = 3 } },
    },
}

ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Tester-Realm" end,
}

ns.Recipes = {
    GetAll = function() return recipes end,
    GetAny = function(_, recipeID) return recipes[recipeID], "Tester-Realm" end,
    Get = function(_, recipeID) return recipes[recipeID] end,
    GetCharacterName = function() return "Tester" end,
}

ns.Inventory = {
    GetBagCount = function(_, itemID) return bags[itemID] or 0 end,
    GetCharacterBagCount = function(_, _, itemID) return bags[itemID] or 0 end,
    GetBankCount = function() return 0 end,
    GetOwnedCount = function(_, itemID) return bags[itemID] or 0 end,
    GetAltTotal = function() return 0 end,
}

-- What a merchant CHARGES for a reagent. Nothing is sold by one here, so the
-- reagent prices below are the auction house's alone.
ns.Vendor = { GetUnitPrice = function() return nil end }

-- Commodity status: true, false, or nil for never held and never searched.
local commodityStatus = {}
ns.Scanner = {
    GetCommodityStatus = function(_, itemID) return commodityStatus[itemID] end,
    IsCommodity = function(_, itemID) return commodityStatus[itemID] == true end,
}

ns.Posting = { GetCachedUnitDeposit = function() return nil end }




-- What a vendor PAYS, read by Util.GetVendorSellPrice through the client's
-- own item cache. sellPrice is the eleventh return.
C_Item = {
    GetItemInfo = function(itemID)
        return "item", "link", 1, 1, 1, "", "", 1, "", "", vendorSells[itemID]
    end,
}

local priceTable = {}
ns.Config.GetPriceTable = function() return priceTable end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
ns.Config.GetRealmKey = function() return "Realm-Horde" end
ns.db = {}
ns.Scanner.isAuctionHouseOpen = true
-- The game's list of your auctions (what C_AuctionHouse.GetOwnedAuctionInfo answers).
local owned = {}
C_AuctionHouse = {
    GetNumOwnedAuctions = function() return #owned end,
    GetOwnedAuctionInfo = function(i) return owned[i] end,
}
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)

local Util, Prices, Cost, Profit = ns.Util, ns.Prices, ns.Cost, ns.Profit

local function Reset()
    settings = {
        undercutCopper = 1,
        auctionCut = 0.05,
        expectedRelists = 1,
        minProfit = 0,
        staleAfterSeconds = 48 * 3600,
        valueOwnedMaterials = true,
        unscannedMarkupPercent = 50,
        priceUnscannedCrafts = true,
    }

    bags = {}
    vendorSells = {}
    Util._ForgetItemMemo()
    commodityStatus = { [POTION] = true, [BELT] = false }

    for key in pairs(priceTable) do priceTable[key] = nil end

    Cost:InvalidateIndex()
end

--------------------------------------------------------------------------------

local failures = 0

local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-58s %-10s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end


local function Scan(itemID, market, rival, own, at)
    local low = math.min(rival or own, own or rival)
    Prices:Record(itemID, market, low, 3, at or time(), rival, own, nil, { low, 3 })
end

local GOLD = 10000
local POT = POTION
local function Own(id, unit, auctionID)
    return { auctionID = auctionID, itemKey = { itemID = id }, quantity = 1, unitPrice = unit, status = 0 }
end

print("\nbefore your auctions are read, the scan's word stands")
Reset()
Scan(POT, 3 * GOLD, 3 * GOLD, 1 * GOLD)
local price, basis = Profit:ChoosePostPrice(POT, nil, nil, true)
check("held to the 1g the scan saw", price, 1 * GOLD)
check("and says why", basis, "yours")

print("\nthe 1g one goes while the 2g one stays up")
owned = { Own(POT, 1 * GOLD, 11), Own(POT, 2 * GOLD, 12) }
ns.Auctions:ReadOwned({ final = true })
price = Profit:ChoosePostPrice(POT, nil, nil, true)
check("both up: held to 1g", price, 1 * GOLD)
owned = { Own(POT, 2 * GOLD, 12) }
ns.Auctions:ReadOwned({ final = true })
price, basis = Profit:ChoosePostPrice(POT, nil, nil, true)
check("held to the 2g one still up", price, 2 * GOLD)
check("still yours", basis, "yours")

print("\nnone of yours up")
owned = {}
ns.Auctions:ReadOwned({ final = true })
price, basis = Profit:ChoosePostPrice(POT, nil, nil, true)
check("lists under the others at 3g", price, 3 * GOLD - 1)
check("not held to yours", basis ~= "yours", true)

print("\nanother character's auctions don't hold yours")
local key = "Tester-Realm"
ns.Config.GetCharacterKey = function() return key end
key = "Alt-Realm"
owned = { Own(POT, 1 * GOLD, 21) }
ns.Auctions:ReadOwned({ final = true })
key = "Tester-Realm"
owned = {}
ns.Auctions:ReadOwned({ final = true })
price = Profit:ChoosePostPrice(POT, nil, nil, true)
check("the alt's 1g one holds nothing", price, 3 * GOLD - 1)

print("\na stack up keeps its size for Your Auctions")
owned = { Own(POT, 1 * GOLD, 31) }
owned[1].quantity = 20
ns.Auctions:ReadOwned({ final = true })
check("all 20 are counted", ns.Auctions.live[1].quantity, 20)

print(("\n%d failure(s)"):format(failures))
assert(failures == 0, "own listing checks failed")
