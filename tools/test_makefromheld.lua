-- A sub-craft whose materials are in your bags is made, even when its item
-- costs a little less to buy.
--
-- 2026-12-05: a Rough Copper Vest queued with 68 Copper Ore in the bags and
-- Smelt Copper known. The ore's lowest listing had passed the bar's, so the
-- queue bought the four bars and left the ore where it was. Now the smelt is
-- queued, the row says buying is cheaper, and Buy instead takes it off.
--
-- Drives the real Cost.lua and Queue.lua, for one character and shared
-- across characters.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end
ns.Print = function() end

time = function() return 1000000 end

local VEST, BAR, ORE = 2847, 2840, 2770
local ME = "Player-ME"

ns.Util = { IsBoundOnPickup = function() return false end }

local settings = { valueOwnedMaterials = true }
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return ME end,
}

local recipes = {
    [12260] = { recipeID = 12260, name = "Rough Copper Vest", outputItemID = VEST, quantityMin = 1,
        skillLineID = 2938, reagents = { { itemID = BAR, quantity = 4 } } },
    [2657] = { recipeID = 2657, name = "Smelt Copper", outputItemID = BAR, quantityMin = 1,
        skillLineID = 2946, reagents = { { itemID = ORE, quantity = 1 } } },
}

ns.Recipes = {
    GetAll = function() return recipes end,
    Get = function(_, id) return recipes[id] end,
    GetAny = function(_, id) return recipes[id], ME end,
    GetCharacterName = function() return "Me" end,
}

local bags = {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end,
    GetOwnedCount = function(_, id) return bags[id] or 0 end,
    GetAltTotal = function() return 0 end,
}

-- The ore lists a little above the bar: buying bars is cheaper.
local auction = { [ORE] = 190, [BAR] = 178 }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end }

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)

ns.Profit = { Analyse = function() return { priceable = false } end }

local Queue, Cost = ns.Queue, ns.Cost
local choice = {}
Cost.ItemChoice = function(_, itemID) return choice[itemID] end

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function entryFor(recipeID)
    for _, entry in ipairs(Queue:GetAll()) do
        if entry.recipeID == recipeID then return entry end
    end
end

local function row(itemID)
    for _, line in ipairs(Queue:GetShoppingList()) do
        if line.itemID == itemID then return line end
    end
end

local function start(held, picked)
    bags = { [ORE] = held }
    choice = picked or {}
    ns.db = { queue = {}, characters = { [ME] = { name = "Me", realm = "Forever", recipes = recipes } } }
    Cost:InvalidateIndex()
    Queue:Add(12260, 1)
end

for _, mode in ipairs({ "one character", "shared with alts" }) do
    settings.queueAltCrafting = mode == "shared with alts"

    print(("\n68 ore in the bags, %s"):format(mode))
    start(68)
    local smelt = entryFor(2657)
    check("Smelt Copper is queued", smelt ~= nil and smelt.quantity == 4)
    check("made by the one playing", smelt.crafter == ME)
    check("and says buying is cheaper", smelt.buyCheaper == true)
    check("no bars on the shopping list", row(BAR) == nil or row(BAR).shortfall == 0)
    check("the ore comes from the bags", row(ORE) == nil or row(ORE).shortfall == 0)

    print(("\nonly 2 ore, %s"):format(mode))
    start(2)
    check("the bars are bought, as before", entryFor(2657) == nil)
    check("4 bars to buy", row(BAR) and row(BAR).shortfall == 4)

    print(("\nset to Buy on the Level Up tab, %s"):format(mode))
    start(68, { [BAR] = "buy" })
    check("the bars are bought", entryFor(2657) == nil)

    print(("\nBuy instead, %s"):format(mode))
    start(68)
    check("Smelt Copper is queued", entryFor(2657) ~= nil)
    check("Buy instead takes it off", Queue:BuyInstead(entryFor(2657)) == true)
    Queue:RebuildDependencies()
    check("and it does not come back", entryFor(2657) == nil)
    check("4 bars to buy", row(BAR) and row(BAR).shortfall == 4)

    -- After a /reload (the code loaded again, the same save) it stays off
    -- (2026-12-06: the smelt came back).
    assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
    Queue = ns.Queue
    Queue:HoldingsChanged({ [ORE] = true })
    Queue:RebuildDependencies()
    check("after a /reload it still does not come back", entryFor(2657) == nil)
    -- A new queue starts fresh.
    Queue:Clear()
    Queue:Add(12260, 1)
    check("a new queue smelts from the bags again", entryFor(2657) ~= nil)

    -- Some bars held already: the ore covers what is still short
    -- (2026-12-06: 2 bars were bought and the ore left in the bags).
    print(("\n2 bars and 2 ore, %s"):format(mode))
    bags = { [ORE] = 2, [BAR] = 2 }
    choice = {}
    ns.db = { queue = {}, characters = { [ME] = { name = "Me", realm = "Forever", recipes = recipes,
        inventory = bags } } }
    Cost:InvalidateIndex()
    Queue:Add(12260, 1)
    smelt = entryFor(2657)
    check("the 2 bars still short are smelted", smelt ~= nil and smelt.quantity == 2)
    check("no bars to buy", row(BAR) == nil or row(BAR).shortfall == 0)
end

print(("\n%d checks passed"):format(checks))
