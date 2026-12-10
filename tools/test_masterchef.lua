-- Master Chef on Profit: Vendor (a player's report, 2026-12-10), walked in
-- the whole addon (tools/fullgame.lua).
--
-- A cook with Master Chef at 5 ranks makes 1.5 of a dish a craft, so a
-- dish sold to a vendor brings 1.5 times its vendor price. The Profit tab
-- left the perk out (a kabob at 7c that should read 12c, a steak at -76c
-- that should read +89c). Two ways the rank was lost:
--
--   1. The game gave the rank in currentRank and activeRank with
--      ranksPurchased at 0. 0 is a number, so it was taken and the others
--      never looked at.
--   2. The first read came before the ranks were filled in. That 0 was
--      kept until a trait event, and none comes when the ranks arrive.
--
-- Each walk checks Profit: Vendor's revenue and profit, and that the Profit
-- tab is redrawn once the ranks come in.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local CHEF, DISH = 110289, 50001
local GUID = "Player-1-00000001"

--- A game whose character cooks recipe 50001, with the Legacy config's
--- Master Chef node answering `node()` (a table of the node info fields).
local function NewGame(node)
    local db, items, slots = Full.Save({ recipes = 5, items = 50 })
    local character = db.characters[GUID]
    character.recipes[DISH].skillLineID = 2939
    character.professionLines[2939] = true
    local game = Full.New({ db = db, items = items, slots = slots })
    local env = game.env
    env.C_ClassTalents = { GetActiveConfigID = function() return 7 end }
    env.C_Traits = {
        GetConfigIDBySystemID = function(id) if id == 5 then return 42 end end,
        GetConfigIDByTreeID = function() return nil end,
        GetConfigInfo = function(configID)
            if configID == 42 then return { ID = 42, name = "", treeIDs = { 900 } } end
        end,
        GetTreeNodes = function() return { CHEF } end,
        GetNodeInfo = function(configID, nodeID)
            if configID ~= 42 or nodeID ~= CHEF then return { ID = 0 } end
            local info = { ID = nodeID, maxRanks = 5, entryIDs = { 1 } }
            for k, v in pairs(node()) do info[k] = v end
            return info
        end,
        GetEntryInfo = function() return { definitionID = 2 } end,
        GetDefinitionInfo = function() return { spellID = 1225457 } end,
        GetTreeCurrencyInfo = function() return {} end,
    }
    game:Login(15)
    game.vendor = game.ns.Util.GetVendorSellPrice(character.recipes[DISH].outputItemID)
    return game
end

local function VendorAnalysis(game)
    local analysis
    game:Do(function() analysis = game.ns.Profit:Analyse(DISH, nil, "vendor") end)
    return analysis
end

print("")
print("ranks bought")
do
    local game = NewGame(function() return { ranksPurchased = 5, currentRank = 5, activeRank = 5 } end)
    local a = VendorAnalysis(game)
    check("the Legacy config is found", game.ns.Legacy.configID, 42)
    check("Profit: Vendor sells 1.5 of the dish", a.revenue, game.vendor * 1.5)
    check("profit is 1.5 vendor prices less the cost", a.profit, game.vendor * 1.5 - a.totalCost)
    check("Sells is what one craft brings", a.revenue, a.unitRevenue * a.yield)
end

print("")
print("ranks the game gives with ranksPurchased at 0")
do
    local game = NewGame(function() return { ranksPurchased = 0, currentRank = 5, activeRank = 5 } end)
    check("Master Chef reads 5 ranks: x1.5", game.ns.Legacy:CookingYield(), 1.5)
    check("Profit: Vendor sells 1.5 of the dish", VendorAnalysis(game).revenue, game.vendor * 1.5)
end

print("")
print("ranks filled in after the first read, with no trait event")
do
    local ranks = 0
    local game = NewGame(function() return { ranksPurchased = ranks, currentRank = ranks } end)
    check("before the ranks are in: as before", VendorAnalysis(game).revenue, game.vendor)
    ranks = 5
    local redraws = 0
    game.ns.UI.RefreshActiveTabOverFrames = function() redraws = redraws + 1 end
    game:Frames(20 * 40, 0.05)
    check("read again later: Profit: Vendor sells 1.5", VendorAnalysis(game).revenue, game.vendor * 1.5)
    game:Frames(2, 0.05)
    check("the tab showing it is redrawn", redraws > 0, true)
    redraws = 0
    game:Frames(20 * 40, 0.05)
    VendorAnalysis(game)
    game:Frames(2, 0.05)
    check("ranks found are kept: no redraw after", redraws, 0)
end

print("")
print("no Master Chef")
do
    local game = NewGame(function() return { ranksPurchased = 0, currentRank = 0, activeRank = 0 } end)
    check("no ranks: the dish sells at its vendor price", VendorAnalysis(game).revenue, game.vendor)
end

print("")
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "master chef checks failed")
