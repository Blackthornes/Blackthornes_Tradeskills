-- Keep on Hand on the auction house's Sell list (2026-12-05): copies the
-- keep needs are never listed; what alts hold counts first.
local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

--------------------------------------------------------------------------------
-- A player with bags
--------------------------------------------------------------------------------

-- bags[bag][slot] = { itemID, stackCount, isLocked }
local bags = {}
local commodities = {}
local prices = {}
local bindTypes = {}
local reserved = {}
local recipes = {}

C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = bags[bag] and bags[bag][slot]
        if not entry then return nil end
        return {
            itemID = entry.itemID,
            stackCount = entry.stackCount,
            isLocked = entry.isLocked and true or false,
        }
    end,
}

-- The client's own item data, in the order C_Item.GetItemInfo returns it.
-- bindType is the fourteenth, which is the one under test here; the vendor
-- price is deliberately zero so no loss floor muddies these rows.
C_Item = {
    GetItemInfo = function(itemID)
        return ("item%d"):format(itemID),  -- name
            nil,                            -- link
            1,                              -- quality
            1, 1, "Trade Goods", "Cloth",   -- ilvl, minLevel, type, subType
            20,                             -- maxStack
            "", "",                         -- equipLoc, texture
            0,                              -- sellPrice
            0, 0,                           -- classID, subclassID
            bindTypes[itemID] or 0          -- bindType
    end,
    RequestLoadItemDataByID = function() end,
}

ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot)
        return { bag = bag, slot = slot, IsValid = function() return true end }
    end,
}

CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

GetTime = function() return os.clock() end
time = time or os.time

ns.db = {}
sisterKeepsOn = true
altUpgradesOn = true
ns.Config = {
    Get = function(_, k)
        if k == "undercutCopper" then return 1 end
        if k == "staleAfterSeconds" then return 48 * 3600 end
        if k == "postDuration" then return 2 end
        if k == "allowPostingAtALoss" then return false end
        if k == "sellHoldsSisterKeeps" then return sisterKeepsOn end
        if k == "sellHoldsAltUpgrades" then return altUpgradesOn end
        if k == "postAnyway" then return postAnyway end
        return nil
    end,
    GetPriceTable = function() return {} end,
    GetCharacterKey = function() return playerKey end,
}
playerKey = "Player-1-ME"

ns.Scanner = {
    isAuctionHouseOpen = false,
    IsCommodity = function(_, itemID) return commodities[itemID] == true end,
}

ns.Prices = {
    GetValue = function(_, itemID, key)
        local entry = prices[itemID]
        return entry and entry[key] or nil
    end,
}

ns.Inventory = {
    GetCarriedBags = function() return { 0, 1, 2, 3, 4, 5 } end,

    -- Locked slots still hold stock: the count is what is there, and whether
    -- any of it can be listed right now is a separate question.
    GetBagCount = function(_, itemID)
        local total = 0
        for _, slots in pairs(bags) do
            for _, entry in ipairs(slots) do
                if entry.itemID == itemID then total = total + entry.stackCount end
            end
        end
        return total
    end,
}

ns.Recipes = {
    GetAccountWide = function() return recipes end,
    GetCharacterName = function(_, key) return key == "Player-1-ALT" and "Ana Stormwood" or "?" end,
}
ns.FarmerGoals = { ItemName = function(itemID) return ("item%d"):format(itemID) end }

ns.Queue = {
    GetShoppingList = function()
        local list = {}
        for itemID in pairs(reserved) do list[#list + 1] = { itemID = itemID } end
        return list
    end,
}

ns.Cost = { FindRecipeForItem = function() return nil end }
ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepHere.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/SisterKeeps.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepOnHand.lua"))("Blackthornes_TS", ns)
ns.Inventory.GetOwnedCount = function(self, itemID) return self:GetBagCount(itemID) end
ns.Queue.GetAll = function() return {} end
ns.Queue.HeldBy = function(_, key, itemID) return altHeld[key] and altHeld[key][itemID] or 0 end
altHeld = {}

local Posting = ns.Posting

-- What a craft cost is not what this file is about, and the real Analyse wants
-- a whole recipe tree to answer. A flat figure keeps the crafted rows honest
-- without dragging costing into a test about which rows appear at all.
ns.Profit.Analyse = function(_, recipeID)
    return recipeID and { costPerUnit = 1 } or nil
end

local failures = 0

local function check(label, got, expected)
    local ok = got == expected
    if not ok then failures = failures + 1 end
    print(("  %-52s %-30s %s"):format(label, tostring(got), ok and "ok" or
        ("FAILED, expected " .. tostring(expected))))
end


local WHEEL, PLAIN = 4400, 2770

local function LineFor(lines, itemID)
    for _, line in ipairs(lines) do
        if line.itemID == itemID then return line end
    end
end

local function Reset(keep, carried, alt)
    postAnyway = nil
    Posting.chosenQuantity = {}
    ns.SisterKeeps:Forget()
    commodities = { [WHEEL] = true, [PLAIN] = true }
    reserved, recipes, bindTypes = {}, {}, {}
    prices = { [WHEEL] = { market = 1000 }, [PLAIN] = { market = 1000 } }
    bags = { [0] = { { itemID = WHEEL, stackCount = carried }, { itemID = PLAIN, stackCount = 3 } } }
    ns.db.keepOnHand = { [WHEEL] = keep }
    ns.db.characters = { ["Player-1-ME"] = {}, ["Player-1-ALT"] = {} }
    altHeld = { ["Player-1-ALT"] = { [WHEEL] = alt or 0 } }
end

-- Keep on Hand copies never go up for sale (2026-12-05): the Sell list
-- holds back what the keep still needs from this character's bags.
UnitGUID = function() return playerKey end

print("\nkeep on hand on the Sell list")
Reset(3, 5)
do
    local lines = Posting:GetPostable({ includeAll = true, showHeld = true })
    local line = LineFor(lines, WHEEL)
    check("keep 3 of 5: two list", line and line.count, 2)
    check("the plain item lists all", LineFor(lines, PLAIN) and LineFor(lines, PLAIN).count, 3)
end

Reset(3, 3)
do
    local lines = Posting:GetPostable({ includeAll = true, showHeld = true })
    local line = LineFor(lines, WHEEL)
    check("keep 3 of 3: held, with why", line and line.held, "Keep on Hand: 3")
    check("List all never picks it", Posting:GetNextPostable(nil, { line }) == nil, true)
end

Reset(3, 3, 3)
do
    local lines = Posting:GetPostable({ includeAll = true, showHeld = true })
    check("an alt holds the keep: all three list", LineFor(lines, WHEEL) and LineFor(lines, WHEEL).count, 3)
end

Reset(nil, 3)
do
    local lines = Posting:GetPostable({ includeAll = true, showHeld = true })
    check("no number: lists as before", LineFor(lines, WHEEL) and LineFor(lines, WHEEL).count, 3)
end

UnitGUID = nil
sisterKeepsOn, postAnyway, altHeld = nil, nil, nil

print("")
if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    error(("%d check(s) failed"):format(failures), 0)
end
print("all checks passed")
