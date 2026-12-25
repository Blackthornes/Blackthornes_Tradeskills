-- A clock run by hand, bags and an auction house that shows a listing once it
-- is sent, for the suites about one post after another.

local rig = {}
local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return false end
rig.said = {}
ns.Print = function(text) rig.said[#rig.said + 1] = text end
ns.Warn = ns.Print
ns.PrintRaw, ns.Debug = function() end, function() end

--------------------------------------------------------------------------------
-- A clock and timers
--------------------------------------------------------------------------------

rig.clock = 100
GetTime = function() return rig.clock end
time = time or os.time

rig.timers = {}

rig.bags = {}
maxStacks = {}

C_Item = {
    GetItemInfo = function(itemID)
        return "item", nil, 2, 1, 1, "Consumable", "", maxStacks[itemID] or 20
    end,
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

ns.db = {}
ns.Config = {
    Get = function(_, k)
        if k == "undercutCopper" then return 1 end
        if k == "staleAfterSeconds" then return 48 * 3600 end
        if k == "postDuration" then return 2 end
        return nil
    end,
    GetPriceTable = function() return {} end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.Prices = { GetValue = function() return 1000 end }
ns.Inventory = {
    GetCarriedBags = function() return { 0 } end,
    GetBagCount = function(_, itemID)
        local total = 0
        for _, entry in ipairs(rig.bags[0] or {}) do
            if entry.itemID == itemID then total = total + entry.stackCount end
        end
        return total
    end,
    GetOwnedCount = function() return 0 end,
}
ns.Recipes = { GetAccountWide = function() return {} end, GetAny = function() return nil end }
ns.Queue = { GetShoppingList = function() return {} end, GetAll = function() return {} end }
ns.Cost = { FindRecipeForItem = function() return nil end }
ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
ns.Util.GetItemLabel = function(i) return "item" .. tostring(i) end
ns.Util.FormatMoney = function(c) return tostring(c) end
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)

rig.ns = ns
return rig
