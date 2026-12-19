-- Made For is what you paid (a player's report, 2026-12-19): the tooltip's
-- Made For line valued every material at its market price when the craft
-- was cast, so Linen bought at 1g and worth 3g by the time it was sewn
-- showed a 3g craft.
--
--   1. A material bought on the auction house is costed at what was paid.
--   2. A material never bought there keeps its market value.
--   3. A material made after its last buy is valued as before (the buy is
--      not the stock you hold).
--   4. A material nobody lists, but that you bought, still gives a cost.
--   5. Several per craft and a recipe that makes more than one divide right.
--
-- Drives the real Logic/Cost.lua, Logic/CraftedCost.lua and
-- Logic/MethodProfit.lua together.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() return true end
ns.RegisterCommand = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local now = 50000000
time = function() return now end
local DAY = 86400

local settings = { auctionCut = 0.05 }
ns.Config = {
  Get = function(_, key) return settings[key] end,
  GetRealmKey = function() return "Realm-A" end,
  GetCharacterKey = function() return "Player-ME" end,
}
ns.Util = {
  FormatMoney = function(c) return tostring(c) .. "c" end,
  FormatAgeAgo = function(s) return tostring(s) .. "s ago" end,
  GetItemLabel = function(id) return "item" .. tostring(id) end,
  IsBoundOnPickup = function() return false end,
}
ns.BagsFull = { MaxStack = function() return 20 end }

local G = 10000
local LINEN, THREAD, BOLT, SHIRT, RARE, CLOAK, PAIR, ROBE =
  2589, 2320, 2996, 4000, 4100, 4200, 4300, 4400

local recipes = {
  -- One Linen and a thread make a shirt.
  [1] = { recipeID = 1, outputItemID = SHIRT, quantityMin = 1, quantityMax = 1,
          reagents = { { itemID = LINEN, quantity = 1 }, { itemID = THREAD, quantity = 1 } } },
  -- Two Linen make a bolt.
  [2] = { recipeID = 2, outputItemID = BOLT, quantityMin = 1, quantityMax = 1,
          reagents = { { itemID = LINEN, quantity = 2 } } },
  -- A cloak from a material nobody lists.
  [3] = { recipeID = 3, outputItemID = CLOAK, quantityMin = 1, quantityMax = 1,
          reagents = { { itemID = RARE, quantity = 1 }, { itemID = THREAD, quantity = 1 } } },
  -- Four Linen make two.
  [4] = { recipeID = 4, outputItemID = PAIR, quantityMin = 2, quantityMax = 2,
          reagents = { { itemID = LINEN, quantity = 4 } } },
  -- A robe from bolts, which this character also makes.
  [5] = { recipeID = 5, outputItemID = ROBE, quantityMin = 1, quantityMax = 1,
          reagents = { { itemID = BOLT, quantity = 1 } } },
}
ns.db = { characters = { ["Player-ME"] = { name = "Me", recipes = recipes } } }
ns.Recipes = {
  GetAll = function() return recipes end,
  Get = function(_, id) return recipes[id] end,
  GetAny = function(_, id) return recipes[id], "Player-ME" end,
  GetAccountWide = function() return {} end,
  GetCharacterName = function() return "Me" end,
}
ns.Inventory = {
  GetBagCount = function() return 0 end,
  GetBankCount = function() return 0 end,
  GetOwnedCount = function() return 0 end,
}

local auction = { [LINEN] = 3 * G, [BOLT] = 9 * G }
ns.Prices = { GetValue = function(_, id) return auction[id] end }
ns.Vendor = {
  GetUnitPrice = function(_, id) return id == THREAD and 100 or nil end,
  IsLimited = function() return false end,
}

assert(loadfile(lfs_cwd .. "/Logic/Cost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/CraftedCost.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/MethodProfit.lua"))("Blackthornes_TS", ns)
local CC, MP = ns.CraftedCost, ns.MethodProfit
local failures = 0

local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-58s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-58s %s", label, tostring(got)))
  end
end

local function MadeFor(itemID)
  local record = CC:Get(itemID)
  return record and record.cost
end

print("never bought: market value, as before")
check("a shirt from Linen at 3g", CC:NoteCraft(1), 3 * G + 100)

print("bought at 1g, worth 3g when made")
auction[LINEN] = 1 * G
MP:NoteBought(LINEN, 20, 20 * G)              -- 20 Linen at 1g each
now = now + DAY
auction[LINEN] = 3 * G                         -- the market went up
CC:NoteCraft(1)
check("Made For takes the 1g paid", MadeFor(SHIRT), 1 * G + 100)
check("thread, never bought, at its worth", MadeFor(SHIRT) - 1 * G, 100)
CC:NoteCraft(2)
check("two per craft at what was paid", MadeFor(BOLT), 2 * G)
CC:NoteCraft(4)
check("four make two: 2g each", MadeFor(PAIR), 2 * G)

print("an average over the buys still counted")
MP:NoteBought(LINEN, 20, 20 * 2 * G)          -- 20 more at 2g
CC:NoteCraft(1)
check("40 at 1g 50s on average", MadeFor(SHIRT), 15000 + 100)

print("a material made after its last buy")
now = now + 60
MP:NoteBought(BOLT, 1, 5 * G)                 -- one bolt bought at 5g
now = now + 60
CC:NoteCraft(5)
check("the robe takes the 5g bolt", MadeFor(ROBE), 5 * G)
now = now + 60
CC:NoteCraft(2)                                -- then a bolt made, from Linen
now = now + 60
CC:NoteCraft(5)
check("the made bolt is valued as before", MadeFor(ROBE), 2 * 3 * G)

print("a material nobody lists, but you bought")
check("not priced before a buy", CC:NoteCraft(3), nil)
MP:NoteBought(RARE, 1, 7 * G)
check("priced at what was paid", CC:NoteCraft(3), 7 * G + 100)

if failures > 0 then
  print(string.format("\n%d FAILED", failures))
  os.exit(1)
end
print("\nall passed")
