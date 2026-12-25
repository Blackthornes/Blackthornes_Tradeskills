-- Road to 300 stays on the recipes it queued, outside WoW (a player's
-- report, 2026-12-25). Queue To 300 put a road in the queue and its
-- materials were bought; a price moved, and the road asked for other
-- recipes while the bags were full for the queued ones.
--
-- What must hold:
--   1. A queued road keeps its recipes, stretch by stretch, whatever
--      prices do, while their crafts are still queued.
--   2. Skip, Pick By, Stop At and taking the crafts off let it change.
--   3. A recipe still to learn is kept by its lines on the list to buy, and
--      stays kept once it is learned and the crafts are queued.
--   4. Queue Step keeps only the stretch it queued.
--   5. Another character's queued road changes nothing here.
--   6. An alt's road (what Butler mails) stays on what the alt queued.

Suite.Keep({ "GetTime", "time", "C_Timer", "UnitLevel" })

local function noop() end
GetTime = function() return 100 end
time = function() return 100000 end
UnitLevel = function() return 60 end
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.Util = { HasFunction = function() return false end }
local ME, ALT = "Player-1-ME", "Player-1-ALT"
local me = ME
local config = {}
ns.Config = {
    Get = function(_, key) return config[key] end,
    GetCharacterKey = function() return me end,
}
ns.Profit = { GetCraftableCount = function() return 0 end, Analyse = function() return nil end }
ns.Cost = { GetCraftCost = function() return nil end, FindRecipeForItem = function() return nil end }
ns.Inventory = { changes = 0, GetBagCount = function() return 0 end, GetBankCount = function() return 0 end,
    GetOwnedCount = function() return 0 end }

-- Three dishes at 225, each from one meat. Clam and Spider can be made to
-- 300; Fish is the one nobody queues.
local CLAM, SPIDER, FISH = 1, 2, 3
local COOKING = 185
local prices = {}
local knows = {}
local favor
local book = {}
local function Dish(id, name, meat, skill, yellow, grey)
    book[id] = { recipeID = id, name = name, outputItemID = 100 + id, skill = skill, yellow = yellow, grey = grey,
        reagents = { { itemID = meat, quantity = 1 } } }
end
Dish(10, "Clam Bites", CLAM, 200, 240, 280)
Dish(20, "Spider Sausage", SPIDER, 200, 300, 340)
Dish(30, "Boiled Fish", FISH, 200, 290, 330)
ns.Recipes = {
    GetAny = function(_, id) return book[id], me end,
    Get = function(_, id) return knows[id] and book[id] or nil end,
}

assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/RoadPlan.lua"))("Blackthornes_TS", ns)
local Queue, Road = ns.Queue, ns.RoadPlan
local check = Suite.Same

function Road:Candidates()
    local list = {}
    for _, id in ipairs({ 10, 20, 30 }) do
        if not self:IsSkipped(id) then
            list[#list + 1] = { record = book[id], known = knows[id] == true,
                place = not knows[id] and { kind = "vendor", name = "Cook", price = 0, favor = favor } or nil }
        end
    end
    return list
end
Road.Price = function(record)
    local meat = record.reagents[1].itemID
    return { cost = prices[meat], materials = 1,
        reagents = { { itemID = meat, quantity = 1, unit = prices[meat] } } }
end
Road.AltsHold = function() return 0 end

local function Fresh()
    me, config = ME, {}
    prices = { [CLAM] = 20, [SPIDER] = 30, [FISH] = 40 }
    knows = { [10] = true, [20] = true, [30] = true }
    ns.db = { queue = {}, characters = {} }
    ns.charDb = {}
    Road:Forget()
end
-- The road as "Clam Bites 225-280, ...", neighbors of one recipe joined.
local function Look(skill)
    Road:Forget()
    C_Timer.After = nil
    local plan = Road:Get({ line = COOKING, name = "Cooking", skill = skill or 225, max = 300 })
    C_Timer.After = noop
    local parts = {}
    for _, step in ipairs(plan.steps) do
        if not step.done then
            local last = parts[#parts]
            if last and last.name == step.name then last.to = step.to else
                parts[#parts + 1] = { name = step.name, from = step.from, to = step.to }
            end
        end
    end
    for i, part in ipairs(parts) do parts[i] = part.name .. " " .. part.from .. "-" .. part.to end
    return table.concat(parts, ", "), plan
end

-- 1.
Fresh()
local before, plan = Look()
check("the road starts on clams", before:match("^Clam Bites 225%-") ~= nil, true)
check("then the sausage", before:match("Spider Sausage %d+%-300$") ~= nil, true)
check("both go on the queue", Road:QueueAll(plan) >= 2, true)
prices = { [CLAM] = 50, [SPIDER] = 90, [FISH] = 10 }
check("prices move: the road stays on what it queued", (Look()), before)
check("one point up: still the same road", (Look(226)), (before:gsub("225", "226")))
local later = tonumber(before:match("Spider Sausage (%d+)"))
check("past the clams: the sausage", (Look(later + 1)), "Spider Sausage " .. (later + 1) .. "-300")
check("no more crafts asked for than are queued", (function()
    local _, again = Look()
    local crafts = {}
    for _, step in ipairs(again.steps) do
        if not step.done then crafts[step.recipeID] = (crafts[step.recipeID] or 0) + step.crafts end
    end
    for _, entry in ipairs(Queue:GetAll()) do
        if (crafts[entry.recipeID] or 0) > entry.quantity then return false end
    end
    return true
end)(), true)

-- The last crafts are made: the road is free to pick what is cheap now.
Queue:SetQuantity(10, 3)
check("three crafts left: only those are kept", (Look()):match("^Clam Bites 225%-228, Boiled Fish") ~= nil, true)

-- 2.
Queue:Remove(10)
check("clams taken off the queue: the road picks again", (Look()):match("^Boiled Fish 225%-") ~= nil, true)
ns.db.queue = {}
check("an empty queue: the cheap dish all the way", (Look()):find("Spider") == nil, true)

Fresh()
before, plan = Look()
Road:QueueAll(plan)
prices[FISH] = 10
Road:Skip(10, "Clam Bites")
check("a skipped recipe leaves the road", (Look()):find("Clam") == nil, true)
Road:BringBack(10)
check("and brought back it is kept again", (Look()), before)
config.roadPickBy = "fewest"
check("Pick By changed: nothing queued for it", Road.Kept(COOKING, ME)[10], nil)
config.roadPickBy = "real"
check("Pick By changed: the road picks again", (Look()):match("^Boiled Fish 225%-") ~= nil, true)
config.roadPickBy = nil
check("Pick By back: the queued road", (Look()), before)
config.roadStopAt = 225
check("Stop At still ends the road", (Look(210)):match("%-(%d+)$"), "225")
config.roadStopAt = nil

-- 3.
Fresh()
knows[10] = nil
before, plan = Look()
Road:QueueAll(plan)
check("the clams wait on the list to buy", #Queue:GetBuys() > 0, true)
prices = { [CLAM] = 50, [SPIDER] = 90, [FISH] = 10 }
check("a recipe still to learn is kept", (Look()), before)
knows[10] = true
check("learned: its crafts are queued", #Queue:QueueLearned(), 1)
check("and off the list to buy", #Queue:GetBuys(), 0)
check("and still kept", (Look()), before)

-- A queued recipe bought with Merchant's Favor, with too little left to buy
-- it twice, is still one step to where its color changes.
Fresh()
knows[10] = nil
favor = 100
Road.FavorHave = function() return 150 end
before, plan = Look()
Road:QueueAll(plan)
prices[FISH] = 10
local _, favored = Look()
check("bought with favor: the first step keeps its length",
    favored.steps[favored.current].to, plan.steps[plan.current].to)
favor = nil

-- 4.
Fresh()
before, plan = Look()
local first = plan.steps[plan.current]
check("Queue Step", Road:QueueStep(first, plan), true)
prices[FISH] = 10
check("only the stretch queued is kept", (Look()),
    "Clam Bites 225-" .. first.to .. ", Boiled Fish " .. first.to .. "-300")

-- Queued again after a change, the new road's stretches are the ones kept.
Queue:Remove(10)
local _, fishPlan = Look()
Road:QueueAll(fishPlan)
prices = { [CLAM] = 5, [SPIDER] = 5, [FISH] = 60 }
check("the road queued last is the one kept", (Look()):match("^Boiled Fish 225%-") ~= nil, true)

-- 5.
me = ALT
check("another character's queued road changes nothing", (Look()):find("Fish"), nil)

-- 6. The alt's road, read by the one playing.
check("the alt's own crafts are found by its key", Road.Kept(COOKING, ME)[30] ~= nil, true)
check("no GUID, nothing kept", Road.Kept(COOKING, nil), nil)
