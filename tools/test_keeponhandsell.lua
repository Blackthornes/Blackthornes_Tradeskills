-- Keep on Hand on the auction house's Sell list (2026-12-05): copies the
-- keep needs are never listed; what alts hold counts first.
local rig = dofile(lfs_cwd .. "/tools/rig_sell_bags.lua")
local ns, Posting, LineFor = rig.ns, rig.Posting, rig.LineFor
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

C_Container = {
    GetContainerNumSlots = function(bag) return rig.bags[bag] and #rig.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local entry = rig.bags[bag] and rig.bags[bag][slot]
        if not entry then return nil end
        return {
            itemID = entry.itemID,
            stackCount = entry.stackCount,
            isLocked = entry.isLocked and true or false,
        }
    end,
}

-- The client's own item data, in the order C_Item.GetItemInfo returns it.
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
            0                               -- bindType
    end,
}
ns.Config = {
    Get = function(_, k)
        if k == "undercutCopper" then return 1 end
        if k == "staleAfterSeconds" then return 48 * 3600 end
        if k == "postDuration" then return 2 end
        if k == "allowPostingAtALoss" then return false end
        return nil
    end,
    GetPriceTable = function() return {} end,
    GetCharacterKey = function() return playerKey end,
}
playerKey = "Player-1-ME"

ns.Recipes = {
    GetAccountWide = function() return {} end,
}

ns.Queue = {
    GetShoppingList = function()
        local list = {}
        return list
    end,
}
assert(loadfile(lfs_cwd .. "/Logic/KeepHere.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/SisterKeeps.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepOnHand.lua"))("Blackthornes_TS", ns)
ns.Inventory.GetOwnedCount = function(self, itemID) return self:GetBagCount(itemID) end
ns.Queue.GetAll = function() return {} end
local altHeld = {}
ns.Queue.HeldBy = function(_, key, itemID) return altHeld[key] and altHeld[key][itemID] or 0 end

local check = Suite.Same

local WHEEL, PLAIN = 4400, 2770

local function Reset(keep, carried, alt)
    Posting.chosenQuantity = {}
    rig.commodities = { [WHEEL] = true, [PLAIN] = true }
    rig.prices = { [WHEEL] = { market = 1000 }, [PLAIN] = { market = 1000 } }
    rig.bags = { [0] = { { itemID = WHEEL, stackCount = carried }, { itemID = PLAIN, stackCount = 3 } } }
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
