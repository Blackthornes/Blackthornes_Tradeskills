-- Crafts landing with a long queue or list on screen, outside WoW.
--
-- Each craft made with the Profit tab up ranked every recipe twice, once in a
-- single frame, and each craft on that list walked the whole queue for its
-- room. Drives the real Queue, Auctions, Cost notes and Queue tab, and counts
-- the work.

local GLOBALS = { "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local failures = 0
local function check(label, got, want)
    local ok = got == want
    if not ok then failures = failures + 1 end
    print(("  %-62s %-8s %s"):format(label, tostring(got), ok and "ok" or ("FAILED, expected " .. tostring(want))))
end

local clock = 100
GetTime = function() return clock end
local later = {}
C_Timer = { After = function(_, fn) later[#later + 1] = fn end }

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = function() end, function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Util = {}
local config = { maxPostedPerItem = 50 }
ns.Config = { changes = 0, Get = function(_, key) return config[key] end,
    GetRealmKey = function() return "Test-Realm" end, GetCharacterKey = function() return "me" end }
ns.Inventory = { changes = 0, GetBagCount = function() return 0 end, GetBankCount = function() return 0 end,
    GetMailCount = function() return 0 end }
ns.Prices = { changes = 0 }
local recipes = { [1] = { outputItemID = 100, quantityMin = 2 }, [2] = { outputItemID = 100 },
    [3] = { outputItemID = 300 }, [4] = { outputItemID = 400 } }
local asked, droppedAsked = 0, 0
ns.Recipes = {
    GetAny = function(_, id) asked = asked + 1; return recipes[id] end,
    IsDropped = function(_, recipe) droppedAsked = droppedAsked + 1; return recipe.dropped == true end,
}
ns.db = { queue = {}, postLimits = {}, characters = {} }

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
local Queue, Cost, Auctions = ns.Queue, ns.Cost, ns.Auctions
Auctions.GetPostedCount = function() return 0 end
Auctions.GetFastSellerExtra = function() return 0 end

print("the queue's share of an item's room")
ns.db.queue = { { recipeID = 1, quantity = 3 }, { recipeID = 2, quantity = 4 }, { recipeID = 3, quantity = 1 },
    { recipeID = 1, quantity = 9, isDependency = true } }
local function Queued(itemID, ignore) return (select(4, Auctions:GetRoom(itemID, ignore))) end
local pass = {}
local function Noted(itemID, ignore) return Cost:Keeping(pass, Queued, itemID, ignore) end
check("two recipes of one item, no sub-craft", Queued(100), 10)
for _, itemID in ipairs({ 100, 300, 400 }) do
    for _, ignore in ipairs({ 0, 1, 2, 3 }) do
        if Noted(itemID, ignore) ~= Queued(itemID, ignore) then check("same with notes " .. itemID .. "/" .. ignore, false, true) end
    end
end
check("the same while a list is worked out", Noted(100, 1), 4)
asked = 0
for _ = 1, 50 do Noted(100); Noted(400) end
check("and the queue is not walked again in that frame", asked, 0)
ns.db.queue[2].quantity = 5
Queue.version = (Queue.version or 0) + 1
check("a changed queue is read again", Noted(100), 11)
table.remove(ns.db.queue, 3)
check("a craft taken off too", Noted(300), 0)
ns.db.queue[2].quantity, clock = 6, clock + 0.02
check("and the next frame reads it afresh", Noted(100), 12)

print("\none profit a craft in a redraw")
local analysed = {}
ns.Profit = {
    Analyse = function(_, id, _, method) analysed[#analysed + 1] = method; return { id = id, method = method } end,
    Counted = function(_, id) analysed[#analysed + 1] = "counted"; return { id = id, method = "counted" } end,
}
local first, second, best, noted
Queue:Keeping(function()
    first, second = Queue:KeptProfit(7, "counted"), Queue:EntryProfit({ recipeID = 7 })
    best = Queue:KeptProfit(7, "best")
    noted = Cost:Notes() ~= nil
end)
check("the row and the costs share it", first == second and #analysed == 2, true)
check("the best way is its own", best.method, "best")
check("what materials cost is noted for the redraw", noted, true)
check("and not after it", Cost:Notes(), nil)
analysed = {}
Queue:KeptProfit(7, "counted"); Queue:KeptProfit(7, "counted")
check("outside a redraw it is worked out each time", #analysed, 2)
analysed = {}
Queue:Keeping(function()
    Queue:KeptProfit(7, "counted")
    ns.Prices.changes = ns.Prices.changes + 1
    Queue:KeptProfit(7, "counted")
end)
check("a price moving works it out again", #analysed, 2)

print("\nwho can make a material")
local mine = {}
for id = 1, 200 do mine[id] = { name = "r" .. id, outputItemID = 1000 + id, reagents = {} } end
mine[201] = { outputItemID = 1005, reagents = {} }
mine[202] = { outputItemID = 1006, reagents = {}, dropped = true }
mine[300] = { outputItemID = 5000, reagents = { { itemID = 1005, quantity = 2 }, { itemID = 1006, quantity = 1 },
    { itemID = 77, quantity = 1 } } }
ns.db.characters = { me = { recipes = mine } }
recipes = mine
Cost.IsCooldownCraft = function() return false end
Cost.IsNeverSubCraft = function(_, id) return id == 201 end
local offered = {}
function Queue:PickMaker(itemID, _, makers)
    local ids = {}
    for _, maker in ipairs(makers[itemID] or {}) do ids[#ids + 1] = maker.recipeID end
    offered[itemID] = table.concat(ids, ",")
end
droppedAsked = 0
Queue.GetCrafter = function() return "me" end
Queue:DeriveAcrossCharacters({ { recipeID = 300, quantity = 1 } }, {}, 3, {})
check("one that is never a sub-craft is left out", offered[1005], "5")
check("and one of a dropped profession", offered[1006], "6")
check("nobody makes the third", offered[77], "")
check("only those three materials' recipes were judged", droppedAsked, 4)

print("\na craft landing, by tab")
local function Stub()
    return setmetatable({}, { __call = function() return Stub() end, __index = function() return Stub() end })
end
CreateFrame, UIParent, GameTooltip = function() return Stub() end, Stub(), Stub()
ns.Columns, ns.L, ns.UI = { Register = function() end }, false, { RegisterTab = function() end }
ns.ADDON_NAME, ns.COLORS = "Blackthornes_TS", setmetatable({}, { __index = function() return "ffffffff" end })
local chunk = assert(loadfile(lfs_cwd .. "/UI/Tab_Queue.lua"))
local loaded, why = pcall(chunk, "Blackthornes_TS", setmetatable(ns, { __index = function() return Stub() end }))
setmetatable(ns, nil)
if not loaded then print("  Tab_Queue.lua: " .. tostring(why)) end
local UI, atOnce, overFrames = ns.UI, 0, 0
UI.window = { IsShown = function() return true end }
UI.tabs = { profit = { refreshPicked = function() end }, gather = {} }
UI.RefreshActiveTab = function() atOnce = atOnce + 1 end
UI.RefreshActiveTabOverFrames = function() overFrames = overFrames + 1 end
ns.CraftPanel, ns.SellMarked = nil, nil
assert(loadfile(lfs_cwd .. "/Logic/Crafting.lua"))("Blackthornes_TS", ns)
local Crafting = ns.Crafting

local function Change(tab, landing, waiting)
    UI.activeTab, atOnce, overFrames, clock = tab, 0, 0, clock + 1
    ns.Inventory.snapshotTimer = waiting
    if landing then Crafting:Landing(function() UI:OnQueueUpdated() end) else UI:OnQueueUpdated() end
    return atOnce .. "/" .. overFrames
end
check("a click redraws Profit at once", Change("profit", false), "1/0")
check("a craft made: over frames", Change("profit", true), "0/1")
check("or with the bags' own redraw, when that is coming", Change("profit", true, {}), "0/0")
check("a tab with a short list redraws at once", Change("gather", true, {}), "1/0")
check("the mark goes with the craft", Crafting.landing, nil)
local ok = pcall(Crafting.Landing, Crafting, function() error("boom") end)
check("and after an error too", not ok and Crafting.landing, nil)

-- Two changes in one frame: the second redraw, a frame on, answers a click
-- at once if any of them was one.
later = {}
Change("profit", true, {})
Crafting:Landing(function() UI:OnQueueUpdated() end)
atOnce, overFrames = 0, 0
later[1]()
check("two crafts in a frame wait for the bags", atOnce .. "/" .. overFrames, "0/0")
later = {}
clock = clock + 1
Crafting:Landing(function() UI:OnQueueUpdated() end)
UI:OnQueueUpdated()
atOnce, overFrames = 0, 0
later[1]()
check("a craft and a click in one frame: at once", atOnce .. "/" .. overFrames, "1/0")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
if failures > 0 then error(("%d craft speed check(s) failed"):format(failures)) end
print("  craft speed: all checks passed")
