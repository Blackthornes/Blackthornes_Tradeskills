-- Less work to rank the Profit and Level Up lists (2026-12-25), the answers
-- the same. Walked in the whole addon (tools/fullgame.lua), made-up save.
--
--   1. While a list is ranked, what a material costs is looked up once
--      (Cost:Keeping), and every other ask is answered afresh.
--   2. A price or a setting changed partway counts for the crafts after it.
--   3. A grey craft that will not be listed is never priced.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-8s %s", label, tostring(got):sub(1, 60), ok and "ok" or
        ("WRONG, wanted " .. tostring(want):sub(1, 60))))
end

local guid = "Player-1-00000001"
local db, items, slots = Full.Save({ recipes = 60, items = 300 })
-- Three materials shared by all, one of them made by the first craft, and
-- some of them in the bags.
for index = 1, 60 do
    local recipe = db.characters[guid].recipes[50000 + index]
    recipe.reagents = { { itemID = 1010, quantity = 3 }, { itemID = 1200, quantity = 1 + index % 4 },
        { itemID = index % 2 == 0 and 1299 or 1011, quantity = 2 } }
    if index > 20 then recipe.skillUp.tier = "trivial" end
end
db.characters[guid].recipes[50001].reagents = { { itemID = 1012, quantity = 1 } }
db.characters[guid].recipes[50001].outputItemID = 1299
local game = Full.New({ db = db, items = items, slots = slots })
local ns = game.ns
check("every file loads", #game.loadFailed, 0)
game:Login()
local Cost, Prices, Profit, LevelUp = ns.Cost, ns.Prices, ns.Profit, ns.LevelUp

local function Text(v, depth)
    depth = depth or 0
    if type(v) ~= "table" then return tostring(v) end
    if depth > 7 then return "deep" end
    local parts = {}
    for key, value in pairs(v) do parts[#parts + 1] = tostring(key) .. "=" .. Text(value, depth + 1) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

-- Every look at a price, by item.
local asks, most = {}, 0
local UnitCost = Cost.GetReagentUnitCost
Cost.GetReagentUnitCost = function(self, itemID, ...)
    asks[itemID] = (asks[itemID] or 0) + 1
    if asks[itemID] > most then most = asks[itemID] end
    return UnitCost(self, itemID, ...)
end
local function Asked(fn) asks, most = {}, 0 return fn() end

local OPTS = { sortBy = "profit", method = "best", near = true, includeUnpriceable = true }
local function Ranked() return Text({ Profit:GetRanked(OPTS) }) end
local function Levels(opts) return Text(LevelUp:GetRanked(opts or {})) end
local Keeping = Cost.Keeping

print("1. a material is looked up once a ranking")
for _, owned in ipairs({ false, true }) do
    ns.Config:Set("valueOwnedMaterials", owned)
    local kept = Asked(Ranked)
    check("Profit: each asked once", most, 1)
    Cost.Keeping = nil
    check("the same list as asking each time", kept == Asked(Ranked), true)
    check("which asked many times", most > 20, true)
    Cost.Keeping = Keeping
    kept = Asked(Levels)
    check("Level Up: each asked once", most, 1)
    Cost.Keeping = nil
    check("the same rows as asking each time", kept == Asked(Levels), true)
    Cost.Keeping = Keeping
end
Asked(function() Cost:GetCraftCost(50004) Cost:GetCraftCost(50004) end)
check("outside a ranking every ask is afresh", most, 2)

print("2. changes partway")
local function Total(ranking, id)
    ranking.results = {}
    Profit:RankOne(ranking, { recipeID = id, recipe = ns.Recipes:Get(id) })
    return ranking.results[1] and ranking.results[1].cost.total
end
local ranking = Profit:BeginRanked({ method = "best", minProfit = -math.huge, minMargin = -math.huge })
local before = Total(ranking, 50004)
check("as asked on its own", before, Cost:GetCraftCost(50004).total)
Prices:SetMine(1010, 99999, "use")
local after = Total(ranking, 50006)
check("a price the player sets counts for the next craft", after, Cost:GetCraftCost(50006).total)
check("and moved it", after > 200000, true)
Prices:SetMine(1010, nil)
ns.Config:Set("valueOwnedMaterials", false)
check("so does a setting", Total(ranking, 50004), Cost:GetCraftCost(50004).total)
Asked(function()
    Total(ranking, 50004)
    game.now = game.now + Cost.KEEP_SECONDS + 1
    Total(ranking, 50004)
end)
check("and the notes start again after a second", most, 1)
local ok = pcall(Cost.Keeping, Cost, {}, function() error("odd") end)
check("an error comes through", ok, false)
check("and leaves nothing kept", Cost.kept, nil)
check("answers come back whole", select("#", Cost:Keeping({}, function() return nil, 2, nil end)), 3)

print("3. a grey craft is not priced")
local priced = {}
local GetCraftCost = Cost.GetCraftCost
Cost.GetCraftCost = function(self, id, depth, ...)
    if not depth or depth == 0 then priced[id] = true end
    return GetCraftCost(self, id, depth, ...)
end
local function Count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
for _, opts in ipairs({ {}, { craftableOnly = true }, { search = "craft 1" } }) do
    priced = {}
    local short = LevelUp:GetRanked(opts)
    local fewer = Count(priced)
    -- The longer way: every row, then the ones to leave out.
    local all, left = {}, {}
    for key, value in pairs(opts) do all[key] = value end
    all.includeTrivial, all.craftableOnly = true, nil
    for _, row in ipairs(LevelUp:GetRanked(all)) do
        if row.tier ~= "trivial" and not (opts.craftableOnly and row.craftableNow < 1) then left[#left + 1] = row end
    end
    check("the same rows", Text(short) == Text(left) and #short > 0, true)
    check("only those are priced", fewer, #short)
end
check("Show Grey still lists them", #LevelUp:GetRanked({ includeTrivial = true }), 60)
local counted = 0
local GetCraftableCount = Profit.GetCraftableCount
Profit.GetCraftableCount = function(self, id, ...) counted = counted + 1 return GetCraftableCount(self, id, ...) end
LevelUp:GetRanked({})
check("how many can be made is asked of each all the same", counted >= 60, true)
check("no errors along the way", #game.errors, 0)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then error("kept costs checks failed") end
