-- Road to 300 on the shipped data, outside WoW (2026-12-01: the Tailoring
-- road stopped at 280 and Coarse Grinding Stone still went grey at 75).
-- What must hold:
--   1. Coarse Grinding Stone turns grey at 90, as the game's newer tables
--      say, not 75.
--   2. Runecloth Cuffs, a Forever pattern sold by Pexmit in Mount Hyjal, is
--      learned from him and is on the Tailoring road past 280.
--   3. The Tailoring road from 1 now goes past 280 to 295 for both sides,
--      where Runecloth Cuffs goes grey. Past 295 every Tailoring recipe on
--      Forever is a drop, needs a standing or is Mooncloth (a cooldown),
--      so the road still stops there.
--   4. Kor'gar in Riverglades sells the Thorium Tube schematic.
--   5. A seller the game showed stays as the game showed it.

local GLOBALS = { "time", "GetTime", "UnitFactionGroup", "GetRealZoneText", "GetLocale", "UnitLevel",
  "C_Timer", "C_Map" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-58s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-58s %s", label, tostring(got)))
  end
end

local function Fresh()
  local ns = {}
  ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
  ns.NewModule = function(name) local m = {} ns[name] = m return m end
  ns.Print = function() end
  ns.Debug = function() end
  ns.RegisterEvent = function() end
  ns.RegisterCommand = function() end
  ns.Config = { Get = function(_, k) return ({ auctionCut = 0.05, valueOwnedMaterials = true })[k] end,
    GetCharacterKey = function() return "me" end }
  ns.Util = { FormatMoney = tostring, HasFunction = function() return false end,
    GetItemLabel = function(id) return "item " .. id end, Uncolored = function(t) return t end,
    GetVendorSellPrice = function() return nil end }
  for _, f in ipairs({ "Data/RecipeBook.lua", "Data/ForeverRecipes.lua", "Data/LearnSpots.lua",
      "Data/ForeverTrainerRecipes.lua", "Data/ForeverVendorSpots.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
  end
  ns.Prices = { GetValue = function() return 5 end, scanCount = 1 }
  ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end,
    GetTable = function() return {} end }
  ns.Inventory = { changes = 1, GetBagCount = function() return 0 end, GetBankCount = function() return 0 end,
    GetCharacterBagCount = function() return 0 end }
  ns.Recipes = { GetAny = function() return nil end, GetAll = function() return {} end,
    GetAccountWide = function() return {} end,
    GetShortCharacterName = function(_, k) return k end, GetLearnedProfessions = function() return {} end }
  ns.db = { characters = { me = { recipesCachedAt = 5 } } }
  ns.charDb = {}
  for _, f in ipairs({ "Logic/Cost.lua", "Logic/RecipeBook.lua", "Logic/TrainerRecipes.lua",
      "Logic/Waypoints.lua", "Logic/VendorPins.lua", "Logic/LearnNext.lua", "Logic/Cooldowns.lua",
      "Logic/RoadPlan.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
  end
  ns.LevelUp = { GetReturns = function() return nil end }
  -- In game a recipe item's tooltip says it needs a standing; here the
  -- vendors who sell only for standing are named.
  local REP = { "Argent", "Shen'dralar", "Timbermaw", "Lokhtos", "Cenarion", "Zandalar", "Hydraxian",
    "Frostsaber", "Rilli", "Meilosh", "Vendor%-Tron", "Mishta", "Kelm", "Quartermaster", "Vargus",
    "Magnus Frostwake", "Plugger", "Felicia", "Jabbey", "Gnome" }
  ns.RoadPlan.NeedsStanding = function(itemID)
    local row = ns.RECIPE_BOOK.ITEMS[itemID]
    local v = row and row.v
    for i = 1, v and #v or 0, 3 do
      for _, pat in ipairs(REP) do
        if tostring(v[i]):find(pat) then return true end
      end
    end
    return false
  end
  return ns
end

time = function() return 1000 end
GetTime = time
GetRealZoneText = function() return "Stormwind City" end
GetLocale = function() return "enUS" end
UnitLevel = function() return 60 end
C_Timer = nil
C_Map = nil

local TAILORING, COARSE_STONE, CUFFS, CUFFS_PATTERN = 197, 3326, 1257487, 254124

local function Road(ns, line)
  local cands = ns.RoadPlan:Candidates(line)
  for _, c in ipairs(cands) do c.price = ns.RoadPlan.Price(c.record) end
  local plan = ns.RoadPlan:Plan({ line = line, skill = 1, max = 75, level = 60, candidates = cands,
    pickBy = "lowest" })
  return plan, cands
end

print("\nrecipe colours from the newer tables")
UnitFactionGroup = function() return "Alliance" end
local ns = Fresh()
local stone = ns.RecipeBook:Get(COARSE_STONE)
check("Coarse Grinding Stone turns yellow at 50", stone and stone.yellow, 50)
check("Coarse Grinding Stone turns grey at 90", stone and stone.grey, 90)

print("\nRunecloth Cuffs from Pexmit")
local cuffs = ns.RecipeBook:Get(CUFFS)
local place = cuffs and ns.LearnNext:Place(cuffs)
check("Runecloth Cuffs has a place to learn it", place ~= nil, true)
check("it is a vendor", place and place.kind, "vendor")
check("the vendor is Pexmit", place and place.name, "Pexmit")
check("he stands in Mount Hyjal", place and place.mapID, 2482)
check("the pattern costs 10 gold", place and place.price, 100000)

for _, side in ipairs({ "Alliance", "Horde" }) do
  print("\nthe Tailoring road, " .. side)
  UnitFactionGroup = function() return side end
  ns = Fresh()
  local plan = Road(ns, TAILORING)
  local top, cuffSteps = 0, 0
  for _, s in ipairs(plan.steps or {}) do
    if s.to and s.to > top then top = s.to end
    if s.kind == "craft" and s.name == "Runecloth Cuffs" then
      cuffSteps = cuffSteps + 1
    end
  end
  check("the road goes past 280", top > 280, true)
  check("it reaches 295", top, 295)
  check("Runecloth Cuffs is on it", cuffSteps > 0, true)
end

print("\nKor'gar and the game's own sellers")
UnitFactionGroup = function() return "Horde" end
ns = Fresh()
local known = ns.VendorPins:Known()
local korgar = known[260565]
check("Kor'gar is known", korgar and korgar.name, "Kor'gar")
check("he sells the Thorium Tube schematic", korgar and korgar.recipes and korgar.recipes[16047] ~= nil, true)
check("Pexmit sells the Runecloth Cuffs pattern",
  known[266901] and known[266901].recipes and known[266901].recipes[CUFFS_PATTERN] ~= nil, true)
-- Nyalah Brightfire was seen in game; the seen row stays as it was.
local nyalah = known[257006]
check("a seller the game showed keeps its spot", nyalah and nyalah.x, 60.7)
check("and its own wares", nyalah and nyalah.items and nyalah.items[159], true)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(failures == 0 and "\nroad data: all passed" or ("\nroad data: " .. failures .. " FAILED"))
if failures > 0 then error(failures .. " road data checks failed") end
