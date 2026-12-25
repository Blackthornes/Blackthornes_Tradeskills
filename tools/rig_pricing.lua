-- Prices, recipes and characters for the suites about what to list at.

local rig = {}
local function noop() end

CreateFrame = function()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
time = function() return 100000 end

local BAG, SATCHEL, WOOL = 4245, 4246, 2592       -- the satchel: never scanned
local BAG_RECIPE, SATCHEL_RECIPE = 201, 203

C_Item = { GetItemInfo = function(itemID)
    -- The eleventh return is what a vendor pays: 1c, out of the way here.
    return "item " .. itemID, "link", 1, 1, 1, "", "", 1, "", "", 1
end }

local function Recipe(recipeID, name, output)
    return { recipeID = recipeID, name = name, outputItemID = output,
             quantityMin = 1, quantityMax = 1, reagents = { { itemID = WOOL, quantity = 10 } } }
end
local itemAuction = {}

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local priceTable = {}
ns.Recipes = {
    GetAll = function() return rig.byCharacter[rig.current] or {} end,
    Get = function(_, recipeID) return (rig.byCharacter[rig.current] or {})[recipeID] end,
    GetAny = function(_, recipeID)
        local mine = (rig.byCharacter[rig.current] or {})[recipeID]
        if mine then return mine, rig.current end
        for key, list in pairs(rig.byCharacter) do
            if list[recipeID] then return list[recipeID], key end
        end
    end,
    GetAccountWide = function()
        local all = {}
        for _, list in pairs(rig.byCharacter) do
            for recipeID, recipe in pairs(list) do all[recipeID] = recipe end
        end
        return all
    end,
    GetCharacterName = function(_, key) return key end,
    IsDropped = function() return false end,
}
ns.Vendor = { GetUnitPrice = function() return nil end }
ns.Scanner = { GetCommodityStatus = function(_, itemID) return not itemAuction[itemID] end }
ns.Auctions = { GetRoom = function() return nil, 0, 0, 0, 0, 0 end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)

local Cost, Profit, Posting = ns.Cost, ns.Profit, ns.Posting

rig.BAG, rig.SATCHEL, rig.WOOL, rig.BAG_RECIPE = BAG, SATCHEL, WOOL, BAG_RECIPE
rig.SATCHEL_RECIPE, rig.Recipe, rig.itemAuction, rig.ns = SATCHEL_RECIPE, Recipe, itemAuction, ns
rig.priceTable, rig.Cost, rig.Profit, rig.Posting = priceTable, Cost, Profit, Posting
return rig
