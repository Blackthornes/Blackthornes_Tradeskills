-- The work behind an item hover and Butler's questions, done once and with
-- the same answers as doing it afresh each time.
--
--   1. Demand's own-sales fold (Mail:SoldAndExpired) counts what the Sales
--      tab's rows (Mail:GetItems) count, and runs once per ledger change.
--   2. Who knows each recipe (Recipes:GetAccountKnown) is GetAccountWide
--      without the copies, in the same order.
--   3. What makes what (Cost:RebuildOutputIndex) asks once about each
--      craft's cooldown.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = function() end, function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
GetTime = function() return 0 end
time = os.time

local settings = {}
ns.db = { characters = {}, mailLedger = {}, sellThrough = {}, sellThroughRolledAt = {} }
ns.Config = {
  Get = function(_, key) return settings[key] end,
  GetRealmKey = function() return "R" end,
  GetCharacterKey = function() return "me" end,
}

-- Item names, so a random suffix copy is told from the plain item.
local named = { [11] = "Royal Cape", [12] = "Silk Cloth", [13] = "Lead Band" }
_G.C_Item = { GetItemInfo = function(id) return named[id] end }

for _, file in ipairs({ "Core/Util.lua", "Data/Mail.lua", "Data/Recipes.lua",
    "Logic/Demand.lua", "Logic/RecipeBook.lua", "Logic/Cost.lua" }) do
  assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
end
local Mail, Demand, Recipes = ns.Mail, ns.Demand, ns.Recipes

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-60s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-60s %s", label, tostring(got)))
  end
end

math.randomseed(7)
local random = math.random

--------------------------------------------------------------------------------
print("\nyour own sales")

local ledger = Mail:GetLedger()
local NAMES = { "Royal Cape of the Monkey", "Royal Cape", "Silk Cloth", "Lead Band of the Owl", "Lead Band", "Old Boot" }
local IDS = { 11, 11, 12, 13, 13, false }
local KINDS = { "sold", "sold", "expired", "removed" }
local function AddEntry(t)
  local i = random(#NAMES)
  ledger.entries[#ledger.entries + 1] = { t = t, kind = KINDS[random(#KINDS)], name = NAMES[i],
    itemID = random(4) > 1 and IDS[i] or nil, linked = random(9) == 1 or nil, quantity = 2, net = 10 }
end

local function FromRows()
  local byItem = {}
  for _, row in ipairs(Mail:GetItems()) do
    if row.itemID then byItem[row.itemID] = row end
  end
  return byItem
end
local function SameFold()
  local rows, fold = FromRows(), Mail:SoldAndExpired()
  for itemID, row in pairs(rows) do
    local mine = fold[itemID]
    if not mine or mine.sold ~= row.sold or mine.expired ~= row.expired then return false end
  end
  for itemID in pairs(fold) do if not rows[itemID] then return false end end
  return true
end

check("an empty ledger", SameFold(), true)
local bad = 0
for i = 1, 200 do
  AddEntry(1000 + i)
  if not SameFold() then bad = bad + 1 end
end
check("the same as the Sales tab's rows, entry by entry", bad, 0)
ns.db.sellThroughRolledAt.R = 1080
ns.db.sellThrough.R = { [12] = { sold = 40, expired = 3 }, [99] = { sold = 1 } }
check("with the carried-over history", SameFold(), true)
check("which counts", Mail:SoldAndExpired()[99].sold, 1)

local folds, plainFold = 0, Mail.SoldAndExpired
Mail.SoldAndExpired = function(...) folds = folds + 1 return plainFold(...) end
Demand:Forget()
for _ = 1, 50 do Demand:Get(12) Demand:Get(11) end
check("a hundred questions fold the ledger once", folds, 1)
local ended = Demand:Get(12).ended
ledger.entries[#ledger.entries + 1] = { t = 2000, kind = "expired", itemID = 12, name = "Silk Cloth" }
check("a new entry counts at once", Demand:Get(12).ended, ended + 1)
ledger.entries[#ledger.entries].t = 2001
Demand:Get(12)
check("a trimmed and refilled ledger folds again", folds, 3)
ns.db.sellThroughRolledAt.R = 1
check("so does moving the carried-over day", Demand:Get(12).ended > ended + 1, true)
do
  -- Your other account's sales come in after login (2026-12-25).
  local get, link = ns.Config.Get, ns.AccountLink
  ns.Config.Get = function(self, key) if key == "linkShareSales" then return true end return get(self, key) end
  ns.AccountLink = { salesVersion = 1 }
  Demand:Get(12)
  local before = folds
  Demand:Get(12)
  check("shared sales that stand fold nothing", folds, before)
  ns.AccountLink.salesVersion = 2
  Demand:Get(12)
  check("new shared sales fold again", folds, before + 1)
  ns.Config.Get, ns.AccountLink = get, link
  Demand:Get(12)
  check("so does sharing switched off", folds, before + 2)
end
Mail.SoldAndExpired = plainFold

--------------------------------------------------------------------------------
print("\nwho knows a recipe")

local characters = ns.db.characters
for c = 1, 4 do
  local recipes = {}
  for _ = 1, 60 do
    local id = random(1, 90)
    recipes[id] = { outputItemID = random(1, 30), skillLineID = ({ 164, 165, 333, 185 })[random(4)],
      reagents = { { itemID = 1, quantity = 2 } } }
  end
  characters["c" .. c] = { recipes = recipes, professionLines = c > 1 and { [164] = c == 2, [165] = false, [333] = c ~= 3 } or nil }
end
characters.empty = {}

local function InOrder(tbl)
  local out = {}
  for id, entry in pairs(tbl) do
    local recipe = entry.recipe or entry
    out[#out + 1] = id .. "=" .. recipe.outputItemID .. ":" .. table.concat(entry.knownBy, "+")
  end
  return table.concat(out, " ")
end
check("the same recipes, knowers and order", InOrder(Recipes:GetAccountKnown(true)), InOrder(Recipes:GetAccountWide(true)))
check("dropped crafts and all", InOrder(Recipes:GetAccountKnown()), InOrder(Recipes:GetAccountWide()))
local saved = characters.c1.recipes
local id = next(saved)
check("the saved recipe itself, not a copy", Recipes:GetAccountKnown()[id].recipe.reagents ~= nil, true)
check("and nothing written on it", saved[id].knownBy, nil)

local asks, plainDropped = 0, Recipes.IsDropped
Recipes.IsDropped = function(...) asks = asks + 1 return plainDropped(...) end
Recipes:GetAccountKnown(true)
check("a dropped line is asked once a character", asks <= 4 * 4, true)
Recipes.IsDropped = plainDropped

local Book, wide = ns.RecipeBook, Recipes:GetAccountWide(true)
local copies, plainWide = 0, Recipes.GetAccountWide
Recipes.GetAccountWide = function(...) copies = copies + 1 return plainWide(...) end
Book.known = nil
local off = 0
for recipeID, recipe in pairs(wide) do
  if table.concat(Book:WhoKnows({ recipeID = recipeID }), "+") ~= table.concat(recipe.knownBy, "+") then off = off + 1 end
end
check("a recipe's hover names the same characters", off, 0)
check("and copies no recipe", copies, 0)

--------------------------------------------------------------------------------
print("\nwhat makes what")

local Cost = ns.Cost
Recipes.GetAccountWide = plainWide
ns.db.characters = {
  me = { recipes = { [1] = { outputItemID = 101, name = "Bolt" }, [2] = { outputItemID = 102, name = "Transmute: Gold" } } },
  alt = { recipes = { [1] = { outputItemID = 101, name = "Bolt" }, [3] = { outputItemID = 103, name = "Mooncloth" },
    [4] = { outputItemID = 104, name = "Belt" }, [5] = { outputItemID = 105, name = "Transmute: Bar" } } },
  third = { recipes = { [4] = { outputItemID = 104, name = "Belt" }, [5] = { outputItemID = 105, name = "Bar" } } },
}
Recipes.GetAll = function() return ns.db.characters.me.recipes end
Recipes.IsDropped = function() return false end
ns.Queue = { CanMail = function() return true end }
local held = {}
ns.Cooldowns = { HasCooldown = function(_, recipeID) held[#held + 1] = recipeID return recipeID == 3 end }
ns.RecipeBook.Get = function() return nil end
Cost:RebuildOutputIndex()

local function Made(tbl)
  local ids = {}
  for itemID, to in pairs(tbl) do ids[#ids + 1] = itemID .. "=" .. (type(to) == "table" and to.recipeID .. "@" .. to.characterKey or to) end
  table.sort(ids)
  return table.concat(ids, " ")
end
check("your own, no transmute", Made(Cost.recipeByOutput), "101=1")
check("anyone's", Made(Cost.anyRecipeByOutput), "101=1 102=2 103=3 104=4 105=5")
check("to make, by the name each saved it under", Made(Cost.altRecipeByOutput), "101=1@alt 104=4@alt 105=5@third")
local times = {}
for _, recipeID in ipairs(held) do times[recipeID] = (times[recipeID] or 0) + 1 end
check("a craft three lists hold is asked about once", (times[1] or 0) + (times[4] or 0) + (times[3] or 0), 3)
ns.Cooldowns.HasCooldown = function(_, recipeID) return recipeID == 4 end
Cost:RebuildOutputIndex()
check("the next pass asks afresh", Made(Cost.altRecipeByOutput), "101=1@alt 103=3@alt 105=5@third")

print("")
if failures > 0 then error(string.format("%d kept hover check(s) failed", failures)) end
print("  all kept hover checks passed")
print("")
