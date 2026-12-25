-- A trainer's window, for the suites about who teaches what.

local rig = {}
local function Fresh()
  local ns = {}
  ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
  ns.NewModule = function(name) local m = {} ns[name] = m return m end
  ns.Print = function() end
  ns.Debug = function() end
  ns.Config = { Get = function(_, k) return ({ auctionCut = 0.05, valueOwnedMaterials = true })[k] end,
    GetCharacterKey = function() return "me" end }
  ns.Util = { FormatMoney = tostring, HasFunction = function() return false end,
    GetItemLabel = function(id) return "item " .. id end, Uncolored = function(t) return t end,
    GetVendorSellPrice = function() return nil end }
  for _, f in ipairs({ "Data/RecipeBook.lua", "Data/ForeverRecipes.lua", "Data/LearnSpots.lua",
      "Data/ForeverTrainerRecipes.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
  end
  ns.Prices = { GetValue = function() return 5 end, scanCount = 1 }
  ns.Vendor = { GetUnitPrice = function() return nil end, IsLimited = function() return false end,
    GetTable = function() return {} end }
  ns.Inventory = { changes = 1, GetBagCount = function() return 0 end, GetBankCount = function() return 0 end,
    GetCharacterBagCount = function() return 0 end }
  ns.Recipes = { GetAny = function() return nil end, GetAll = function() return {} end,
    GetAccountWide = function() return { [3275] = { knownBy = { "me" } } } end,
    GetShortCharacterName = function(_, k) return k end, GetLearnedProfessions = function() return {} end }
  ns.db = { characters = { me = { recipesCachedAt = 5 } } }
  ns.charDb = {}
  for _, f in ipairs({ "Logic/Cost.lua", "Logic/RecipeBook.lua", "Logic/TrainerRecipes.lua",
      "Logic/Waypoints.lua", "Logic/LearnNext.lua", "Logic/RoadPlan.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. f))("Blackthornes_TS", ns)
  end
  ns.LevelUp = { GetReturns = function() return nil end }
  return ns
end

time = function() return 1000 end
GetTime = time
GetLocale = function() return "enUS" end
C_Timer = nil
C_Map = nil

rig.Fresh = Fresh
return rig
