-- Road to 300's camp stations and Enchanting rods (the owner said build
-- them, 2026-12-01). What must hold:
--   1. A recipe that needs a camp station (an Iron Oven, a Loom) stays off
--      the road until the character knows the recipe that builds one or
--      carries one, bags or bank. Another character's road asks what it
--      knows.
--   2. An enchant that needs a Runed Rod the character doesn't hold gets a
--      step to make the plainest rod that does, once, before it; a better
--      rod held does what a plainer one does, so no step.
--   3. Until that rod can be learned, the enchant stays off the road.
--   4. The rod's step says to keep it.

local GLOBALS = { "time", "GetTime", "UnitFactionGroup", "GetRealZoneText", "GetLocale",
  "UnitLevel", "C_Timer", "C_Map" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.Print = function() end
ns.Debug = function() end

time = function() return 1000 end
GetTime = function() return 1000 end
UnitFactionGroup = function() return "Alliance" end
GetRealZoneText = function() return "Ironforge" end
GetLocale = function() return "enUS" end
UnitLevel = function() return 60 end
C_Timer = nil
C_Map = nil

ns.Config = {
  Get = function(_, key) return ({ auctionCut = 0.05, valueOwnedMaterials = true })[key] end,
  GetCharacterKey = function() return "me" end,
}
ns.Util = {
  FormatMoney = function(c) return tostring(c) .. "c" end,
  HasFunction = function() return false end,
  GetItemLabel = function(id) return "item " .. id end,
  Uncolored = function(text) return text end,
  GetVendorSellPrice = function() return nil end,
}

-- Enchanting: two rods (Copper, then Silver, then Golden), and enchants that
-- need each. Cooking: Hot Smoked Bass needs an Iron Oven.
local OVEN, OVEN_ITEM = 2257, 279982
local COPPER_ROD, SILVER_ROD, GOLDEN_ROD = 6218, 6339, 11130
ns.RECIPE_BOOK = {
  PROFESSIONS = { [333] = "Enchanting", [185] = "Cooking" },
  RECIPES = {
    [7421] = { 333, 1, COPPER_ROD, 1, 1, { 6217, 1 }, "Runed Copper Rod", s = 1 },
    [7418] = { 333, 1, 5000, 1, 1, { 10940, 1 }, "Enchant Bracer - Minor Health", s = 1 },
    [7795] = { 333, 30, SILVER_ROD, 1, 1, { 6338, 1 }, "Runed Silver Rod", s = 1 },
    [13419] = { 333, 30, 5001, 1, 1, { 10940, 1 }, "Enchant Cloak - Minor Agility", s = 1 },
    [13628] = { 333, 60, GOLDEN_ROD, 1, 1, { 11128, 1 }, "Runed Golden Rod", s = 1 },
    [13500] = { 333, 30, 5002, 1, 1, { 10998, 1 }, "Enchant Gloves - Cheap", s = 1 },
    [18242] = { 185, 1, 13927, 1, 1, { 13756, 1 }, "Hot Smoked Bass", s = 1 },
    [2544] = { 185, 1, 2683, 1, 1, { 2675, 1 }, "Crab Cake", s = 1 },
    [1263067] = { 185, 300, OVEN_ITEM, 1, 1, { 3575, 10 }, "Iron Oven" },
  },
  ITEMS = {},
  STATIONS = { [18242] = OVEN },
  STATION_MAKERS = { [OVEN] = { 1263067, OVEN_ITEM, "Iron Oven" } },
  RODS = { [7418] = 1, [13419] = 3, [13500] = 7 },
  ROD_MAKERS = {
    { 1, 7421, COPPER_ROD, "Runed Copper Rod" },
    { 3, 7795, SILVER_ROD, "Runed Silver Rod" },
    { 7, 13628, GOLDEN_ROD, "Runed Golden Rod" },
  },
}
ns.LEARN_SPOTS = {
  SKILLS = {
    [7421] = { 1, 5, 10 },
    [7418] = { 1, 40, 80 },
    [7795] = { 30, 40, 60 },
    [13419] = { 30, 75, 100 },
    [13628] = { 60, 80, 100 },
    [13500] = { 30, 75, 100 },
    [18242] = { 1, 50, 100 },
    [2544] = { 1, 50, 100 },
    [1263067] = { 300, 300, 300 },
  },
  TRAINERS = {}, MATERIALS = {}, MADE = {}, VENDORS = {},
}

-- The gloves' dust is cheapest, then the bracer's and cloak's; the bass's
-- fish is cheaper than the crab.
local prices = { [6217] = 30, [10940] = 10, [6338] = 50, [11128] = 80, [10998] = 1,
  [13756] = 1, [2675] = 20, [3575] = 30 }
ns.Prices = { GetValue = function(_, id) return prices[id] end, scanCount = 1 }
ns.Vendor = {
  GetUnitPrice = function() return nil end,
  IsLimited = function() return false end,
  GetTable = function() return {} end,
}
local bags, bank = {}, {}
ns.Inventory = {
  changes = 1,
  GetBagCount = function(_, id) return bags[id] or 0 end,
  GetBankCount = function(_, id) return bank[id] or 0 end,
  GetCharacterBagCount = function(_, _, id) return bags[id] or 0 end,
}
local known = {}
ns.Recipes = {
  GetAny = function() return nil end,
  GetAll = function() return {} end,
  GetAccountWide = function() return known end,
  GetShortCharacterName = function(_, key) return key end,
  GetLearnedProfessions = function() return {} end,
}
ns.db = { characters = { me = { recipesCachedAt = 5 } } }
ns.charDb = {}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/RecipeBook.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Waypoints.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/LearnNext.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/RoadPlan.lua"))("Blackthornes_TS", ns)
ns.LevelUp = { GetReturns = function() return nil end }

local Road = ns.RoadPlan
local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-56s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-56s %s", label, tostring(got)))
  end
end

local function Names(list)
  local names = {}
  for _, candidate in ipairs(list) do names[candidate.record.name] = true end
  return names
end

-- The book is read once and kept; a new character's knowledge reads anew.
local function Fresh()
  if ns.RecipeBook.Invalidate then ns.RecipeBook:Invalidate() end
end

print("\ncamp stations")
check("the book carries the station", ns.RecipeBook:Get(18242).station, OVEN)
check("and the rod", ns.RecipeBook:Get(13419).rod, 3)
local cooking = Names(Road:Candidates(185))
check("no oven: Hot Smoked Bass stays off", cooking["Hot Smoked Bass"], nil)
check("Crab Cake needs none", cooking["Crab Cake"], true)
check("one left off for a station", Road.stationOff[185], 1)

bags[OVEN_ITEM] = 1
check("an oven in the bags: it's on", Names(Road:Candidates(185))["Hot Smoked Bass"], true)
bags[OVEN_ITEM] = nil
bank[OVEN_ITEM] = 2
check("one in the bank counts too", Names(Road:Candidates(185))["Hot Smoked Bass"], true)
bank[OVEN_ITEM] = nil

known[1263067] = { knownBy = { "me" } }
Fresh()
check("knows the oven's recipe: it's on", Names(Road:Candidates(185))["Hot Smoked Bass"], true)
check("nothing left off", Road.stationOff[185], 0)
known[1263067] = nil
Fresh()

local cheapest = Road:Candidates(185)
for _, candidate in ipairs(cheapest) do candidate.price = Road.Price(candidate.record) end
local cookPlan = Road:Plan({ line = 185, skill = 1, max = 300, level = 60, candidates = cheapest })
check("the road makes Crab Cake, not the bass", cookPlan.steps[1] and cookPlan.steps[1].name, "Crab Cake")

print("\nanother character's road asks what it knows")
local alt = Names(Road:KnownCandidates(185, { [18242] = true, [2544] = true }))
check("knows the bass, not the oven: off", alt["Hot Smoked Bass"], nil)
alt = Names(Road:KnownCandidates(185, { [18242] = true, [1263067] = true }))
check("knows the oven too: on", alt["Hot Smoked Bass"], true)

print("\nEnchanting's rods")
local function EnchantPlan()
  local list = Road:Candidates(333)
  for _, candidate in ipairs(list) do candidate.price = Road.Price(candidate.record) end
  return Road:Plan({ line = 333, skill = 1, max = 300, level = 60, candidates = list, stop = 150 })
end
local function Find(plan, name)
  for index, step in ipairs(plan.steps) do
    if step.name == name then return step, index end
  end
end

local plan = EnchantPlan()
local copper, copperAt = Find(plan, "Runed Copper Rod")
local bracer, bracerAt = Find(plan, "Enchant Bracer - Minor Health")
check("a step makes the Copper Rod", copper ~= nil, true)
check("before the first enchant", copper and bracer and copperAt < bracerAt, true)
check("once", copper and copper.crafts, 1)
check("it's marked a rod", copper and copper.rod, true)
check("orange at 1: it gives the first point", copper and copper.to, 2)
check("its cost counts", copper and copper.cost, 30)

local silver, silverAt = Find(plan, "Runed Silver Rod")
local cloak, cloakAt = Find(plan, "Enchant Cloak - Minor Agility")
check("the Silver Rod comes before the cloak", silver and cloak and silverAt < cloakAt, true)
check("made right where the cloak takes over", silver and cloak and silver.to == cloak.from, true)

local gloves, glovesAt = Find(plan, "Enchant Gloves - Cheap")
local golden, goldenAt = Find(plan, "Runed Golden Rod")
check("the gloves wait for the Golden Rod at 60", gloves and gloves.from >= 60, true)
check("the Golden Rod comes first", golden and gloves and goldenAt < glovesAt, true)
check("the cloak covers 41 to 60 meanwhile", cloak and cloak.to, 60)

local texts = Road.Texts(silver, "Enchanting", 60, 333)
local said = false
for _, line in ipairs(texts.lines) do
  if line == "Keep this rod. The next enchants need it." then said = true end
end
check("the rod's step says to keep it", said, true)

print("\na rod held")
bags[SILVER_ROD] = 1
plan = EnchantPlan()
check("a Silver Rod held: no Silver Rod step", Find(plan, "Runed Silver Rod"), nil)
check("it does a Copper Rod's work too", Find(plan, "Runed Copper Rod"), nil)
check("the Golden Rod still comes", Find(plan, "Runed Golden Rod") ~= nil, true)
bags[SILVER_ROD] = nil
bank[GOLDEN_ROD] = 1
plan = EnchantPlan()
local rodSteps = 0
for _, step in ipairs(plan.steps) do if step.rod then rodSteps = rodSteps + 1 end end
check("a Golden Rod in the bank: no rod steps", rodSteps, 0)
check("the gloves start at 30, where they're learned", (Find(plan, "Enchant Gloves - Cheap") or {}).from, 30)
bank[GOLDEN_ROD] = nil

print("\nmasks")
check("Silver does Copper's work", Road.Covers(3, 1), true)
check("Copper doesn't do Silver's", Road.Covers(1, 3), false)
check("no rod at all", Road.Covers(0, 1), false)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failures > 0 then error(string.format("%d road filter check(s) failed", failures)) end
print("  all road filter checks passed")
print("")
