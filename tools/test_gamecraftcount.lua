-- A craft the game allows is never refused for materials (Discord 2026-12-14).
--
-- A rogue with the Reagent Economy legacy perk ("Your class abilities no
-- longer require reagents purchaseable from vendors") crafted poisons with no
-- vials in the bags. The game's window made them; Tradeskills said "need
-- materials", because it divided the bags by the saved recipe's reagents and
-- never asked the game. While the profession window is open, the game's own
-- count for the character playing is asked too and the larger one wins, and a
-- reagent it showed it does not need is left out for the rest of the session.

local GLOBALS = { "CreateFrame", "GetTime", "time", "C_TradeSkillUI" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end
CreateFrame = function()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
GetTime = function() return 1000 end
time = function() return 100000 end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

local ME, ALT = "Player-1-00000001", "Player-1-00000002"
ns.Config = {
    Get = function() return nil end,
    GetCharacterKey = function() return ME end,
}
ns.Characters = { IsPlaying = function(_, key) return key == ME end }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Crafting.lua"))("Blackthornes_TS", ns)
local Profit, Crafting = ns.Profit, ns.Crafting

local POISON, DUST, VIAL = 8681, 2928, 3371
local owners = { [POISON] = ME }
ns.Recipes = {
    GetAny = function(_, id)
        if id ~= POISON then return nil end
        return { reagents = { { itemID = DUST, quantity = 1 }, { itemID = VIAL, quantity = 1 } } }, owners[id]
    end,
    GetCharacterName = function() return "Alt" end,
}
local bags = { [ME] = { [DUST] = 5, [VIAL] = 0 }, [ALT] = { [DUST] = 5, [VIAL] = 0 } }
ns.Inventory = {
    GetCharacterBagCount = function(_, key, itemID) return (bags[key] or {})[itemID] or 0 end,
}

local gameCount = 5
local asked = 0
C_TradeSkillUI = {
    GetRecipeInfo = function(id)
        asked = asked + 1
        if id ~= POISON then return nil end
        return { recipeID = id, learned = true, numAvailable = gameCount }
    end,
}

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-58s %-10s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

print("")
print("profession window open, the game says 5")
Crafting.isTradeSkillOpen = true
local ready, reason = Crafting:GetReadiness(POISON)
check("the poison is ready", ready, true)
check("with no reason against it", reason, nil)
check("the count is the game's", Profit:GetCraftableCount(POISON), 5)
check("the game was asked", asked > 0, true)

print("")
print("the larger count wins")
bags[ME][DUST] = 9
gameCount = 7
check("the game says 7, the dust makes 9", Profit:GetCraftableCount(POISON), 9)
gameCount = 0
check("the game says 0, the dust still makes 9", Profit:GetCraftableCount(POISON), 9)
bags[ME][DUST] = 5
gameCount = 5

print("")
print("window closed: the vial the game left out stays out")
Crafting.isTradeSkillOpen = false
check("five dust still make five", Profit:GetCraftableCount(POISON), 5)
bags[ME][DUST] = 3
check("three dust make three", Profit:GetCraftableCount(POISON), 3)
local closedReady, closedReason = Crafting:GetReadiness(POISON)
check("ready once the window opens", closedReady, true)
check("says to open the profession", closedReason, "open your profession")

print("")
print("a craft that needs nothing the game counts")
Profit.notNeeded = nil
Crafting.isTradeSkillOpen = true
gameCount = 20
bags[ME][DUST] = 0
check("open: the game's 20", Profit:GetCraftableCount(POISON), 20)
Crafting.isTradeSkillOpen = false
check("closed: the last count the game gave", Profit:GetCraftableCount(POISON), 20)
gameCount = 5
bags[ME][DUST] = 3

print("")
print("an alt's count is never the game's")
check("the alt has no vials: 0", Profit:GetCraftableCount(POISON, ALT), 0)

print("")
print("a game with no count keeps the bag count")
Crafting.isTradeSkillOpen = true
C_TradeSkillUI = { GetRecipeInfo = function() return { learned = true } end }
Profit.notNeeded = nil
check("no answer: bags say 0", Profit:GetCraftableCount(POISON), 0)
C_TradeSkillUI = { GetRecipeInfo = function() error("secret") end }
check("an error: bags say 0", Profit:GetCraftableCount(POISON), 0)

print("")
print("one read where the game ran ahead of the bags does not stick")
C_TradeSkillUI = {
    GetRecipeInfo = function(id)
        if id ~= POISON then return nil end
        return { recipeID = id, learned = true, numAvailable = gameCount }
    end,
}
Profit.notNeeded = nil
Crafting.isTradeSkillOpen = true
bags[ME][DUST], bags[ME][VIAL] = 4, 10
gameCount = 5
Profit:GetCraftableCount(POISON)
bags[ME][DUST] = 0
gameCount = 0
check("the dust is used up: 0", Profit:GetCraftableCount(POISON), 0)
check("not ready, needs materials", (Crafting:GetReadiness(POISON)), false)
Crafting.isTradeSkillOpen = false
check("window closed: still 0", Profit:GetCraftableCount(POISON), 0)

print("")
print("the game catching up brings the reagent back")
Profit.notNeeded = nil
Crafting.isTradeSkillOpen = true
bags[ME][DUST], bags[ME][VIAL] = 2, 20
gameCount = 2
check("2 dust, game 2", Profit:GetCraftableCount(POISON), 2)
bags[ME][DUST], bags[ME][VIAL] = 1, 19
Profit:GetCraftableCount(POISON)
gameCount = 1
check("game caught up: 1", Profit:GetCraftableCount(POISON), 1)
bags[ME][DUST], bags[ME][VIAL] = 0, 18
gameCount = 0
check("no dust, game 0: 0", Profit:GetCraftableCount(POISON), 0)
Crafting.isTradeSkillOpen = false
check("window closed, no dust: 0", Profit:GetCraftableCount(POISON), 0)

print("")
print("what a craft the bags make none of is short of")
bags[ME][DUST], bags[ME][VIAL] = 32, 0
local short = Profit:MissingMaterials(POISON)
check("one of two materials held", short.held, 1)
check("out of two", short.total, 2)
check("one missing", #short.missing, 1)
check("the vial", short.missing[1].itemID, VIAL)
check("none of it", short.missing[1].have, 0)
bags[ALT][VIAL] = 5
check("counted in the crafter's bags, not an alt's", #Profit:MissingMaterials(POISON).missing, 1)
check("a recipe not known: nothing", Profit:MissingMaterials(12345), nil)
Profit.notNeeded = { [ME] = { [POISON] = { [VIAL] = 32 } } }
check("a reagent the game showed it skips is not missing", #Profit:MissingMaterials(POISON).missing, 0)
Profit.notNeeded = nil

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " checks failed") end
