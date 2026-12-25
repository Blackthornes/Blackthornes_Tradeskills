-- Road to 300 and Learn Next outside WoW (a player's report, 2026-11-28).
-- The Alchemy road said to train Troll's Blood Elixir at the Undercity
-- trainer, but Forever teaches it only from a recipe that drops; and the
-- arrow led to a spot above ground, just outside Undercity. What must hold:
--   1. Troll's Blood Elixir and Elixir of Fortitude have no trainer price
--      and are not on the Alchemy road as trainer steps.
--   2. A trainer's own window that does show one still wins.
--   3. The Apothecarium's trainers are placed in Undercity, on its own map,
--      not on Silverpine's map above ground.

Suite.Keep({ "time", "GetTime", "UnitFactionGroup", "GetRealZoneText", "GetLocale", "UnitLevel",
  "C_Timer", "C_Map", "IsPlayerSpell" })

local check = Suite.Same

local rig = dofile(lfs_cwd .. "/tools/rig_trainer.lua")
local Fresh = rig.Fresh
UnitFactionGroup = function() return "Horde" end
GetRealZoneText = function() return "Tirisfal Glades" end
UnitLevel = function() return 30 end

local TROLLS_BLOOD, FORTITUDE, LESSER_TROLLS_BLOOD = 3451, 3450, 3176
local function OnRoad(ns, id)
  for _, c in ipairs(ns.RoadPlan:Candidates(171)) do
    if c.record.recipeID == id then return c end
  end
end

print("\nrecipes Forever teaches only from a recipe item")
local ns = Fresh()
check("Troll's Blood Elixir has no trainer price", ns.RecipeBook:Get(TROLLS_BLOOD).trainerCost, nil)
check("Elixir of Fortitude has no trainer price", ns.RecipeBook:Get(FORTITUDE).trainerCost, nil)
local troll = OnRoad(ns, TROLLS_BLOOD)
check("Troll's Blood Elixir is not a trainer step", troll and troll.place and troll.place.kind or "none", "none")
local fort = OnRoad(ns, FORTITUDE)
check("Elixir of Fortitude is not a trainer step", fort and fort.place and fort.place.kind or "none", "none")
check("its recipe item is still known", ns.RecipeBook:Get(TROLLS_BLOOD).recipeItems ~= nil, true)
local lesser = OnRoad(ns, LESSER_TROLLS_BLOOD)
check("Lesser Troll's Blood Elixir is still a trainer step", lesser and lesser.place and lesser.place.kind, "trainer")

print("\na trainer's own window wins")
local ns2 = Fresh()
ns2.db.trainerRecipes = { [TROLLS_BLOOD] = { cost = 2880, skill = 180 } }
ns2.RecipeBook:Invalidate()
check("seen at a trainer, it has the price", ns2.RecipeBook:Get(TROLLS_BLOOD).trainerCost, 2880)

print("\nthe Apothecarium is in Undercity")
local place = ns.LearnNext:TrainerFor(171, 225)
check("the Expert trainer", place and place.name, "Doctor Herbert Halsey")
check("in Undercity", place and place.zone, "Undercity")
check("across Undercity's map", place and math.floor(place.x + 0.5), 48)
check("down Undercity's map", place and math.floor(place.y + 0.5), 73)
check("named Undercity", ns.LearnNext.ZoneName(place), "Undercity")
local lesserPlace = lesser and lesser.place
check("the road's trainer step is in Undercity", lesserPlace and ns.LearnNext.ZoneName(lesserPlace), "Undercity")
check("and on Undercity's map", lesserPlace and lesserPlace.zone, "Undercity")
