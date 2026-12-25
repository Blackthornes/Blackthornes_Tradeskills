-- Logic/RecipeBook.lua with the shipped data outside WoW: the merged book
-- stays small and answers as it did.
--
--   1. Every shipped recipe reads the same through its record as its row in
--      the data says, also where the record leaves out the usual answer.
--   2. Nearly every record holds 16 fields or fewer (a 17th doubles its
--      memory; a handful hold 17).
--   3. Items made by the same professions share one set of professions, and
--      a recipe seen in a window that adds one leaves the shared set alone.
--   4. What windows showed shares its materials with the book, and the save
--      still says the same; materials with more on them are left alone.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
time = function() return 1000000 end
GetTime = time
UnitFactionGroup = function() return "Horde" end
ns.Config = { Get = function() return nil end, GetCharacterKey = function() return "me" end }
ns.Util = { FormatMoney = tostring, HasFunction = function() return false end }
ns.db = {}
for _, file in ipairs({ "Data/RecipeBook.lua", "Data/ForeverRecipes.lua", "Data/LearnSpots.lua",
    "Logic/RecipeBook.lua" }) do
  assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
end
local Book, Raw, Spots = ns.RecipeBook, ns.RECIPE_BOOK, ns.LEARN_SPOTS

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-56s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-56s %s", label, tostring(got)))
  end
end

local merged = Book:GetAll()
local recipes, wrong, over, first = 0, 0, 0, nil
for recipeID, row in pairs(Raw.RECIPES) do
  local r = merged[recipeID]
  recipes = recipes + 1
  local least = row[4] or 1
  local mats = Spots.MATERIALS[recipeID] or row[6]
  local same = r and r.recipeID == recipeID and r.bookID == recipeID
    and r.name == row[7] and r.bookName == row[7]
    and r.skillLineID == row[1] and r.profession == Raw.PROFESSIONS[row[1]]
    and r.classicSkill == row[2]
    and r.outputItemID == (Spots.MADE[recipeID] or (row[3] ~= 0 and row[3] or nil))
    and r.quantityMin == least and r.quantityMax == (row[5] or least)
    and (r.starter == false or (r.starter == true and row.s == 1))
    and r.forever == (row.f == 1 or nil)
    and r.station == Raw.STATIONS[recipeID] and r.rod == Raw.RODS[recipeID]
    and r.seenInGame == nil and #r.reagents == #mats / 2
  if not same then wrong = wrong + 1; first = first or recipeID end
  local fields = 0
  for _ in pairs(r or {}) do fields = fields + 1 end
  if fields > 16 then over = over + 1 end
end
check("the whole shipped book is read", recipes > 2000, true)
check("every record reads as its row (" .. tostring(first) .. ")", wrong, 0)
check("nearly every record holds 16 fields or fewer", over <= 20, true)

-- One set of professions for all the items that share it.
local made = Book:MadeIndex()
local items, sets, seen = 0, 0, {}
for _, lines in pairs(made) do
  items = items + 1
  if not seen[lines] then seen[lines] = true; sets = sets + 1 end
end
check("items made are listed", items > 1500, true)
check("they share a few sets", sets < 40, true)

local leather, other
for _, r in pairs(merged) do
  if r.skillLineID == 165 and r.forever and r.outputItemID and Book:IsMadeBy(r.outputItemID, 165)
    and not Book:IsMadeBy(r.outputItemID, 197) then
    if not leather then leather = r.outputItemID
    elseif r.outputItemID ~= leather then other = r.outputItemID end
  end
end
-- A tailor's window (its Forever line) makes the first one too.
Book:NoteSeen(999001, { name = "Made up", outputItemID = leather, skillLineID = 2948,
  reagents = { { itemID = 2318, quantity = 1 } } })
Book:NoteSeen(999002, { name = "No line", outputItemID = 999003, reagents = {} })
Book:Invalidate()
local fresh = Book:GetAll()
check("a recipe only a window showed makes one", fresh[999001].quantityMin, 1)
check("and at most one", fresh[999001].quantityMax, 1)
check("the item now has a tailor", Book:IsMadeBy(leather, 197), true)
check("and by the tailor's own line", Book:IsMadeBy(leather, 2948), true)
check("and still a leatherworker", Book:IsMadeBy(leather, 165), true)
check("the others have no tailor", Book:IsMadeBy(other, 197), false)
check("an item with no known profession is made", Book:IsCrafted(999003), true)
check("by none", Book:IsMadeBy(999003, 165), false)
check("an item no recipe makes is not", Book:IsCrafted(2318000), false)

-- Saved materials are shared, never changed.
local function Text(list)
  local parts = {}
  for i, reagent in ipairs(list) do
    local fields = {}
    for key, value in pairs(reagent) do fields[#fields + 1] = tostring(key) .. "=" .. tostring(value) end
    table.sort(fields)
    parts[i] = table.concat(fields, ",")
  end
  return table.concat(parts, ";")
end
local function Row(id, reagents)
  return { name = Raw.RECIPES[id][7], outputItemID = merged[id].outputItemID, skillLineID = 165, reagents = reagents }
end
local alike, unlike = 2149, 2153
ns.db.seenRecipes = {
  [alike] = Row(alike, { { itemID = 2318, quantity = 2 }, { itemID = 2320, quantity = 1 } }),
  [unlike] = Row(unlike, { { itemID = 2318, quantity = 2 }, { itemID = 2320, quantity = 9, optional = true } }),
}
local was = { [alike] = Text(merged[alike].reagents), [unlike] = Text(ns.db.seenRecipes[unlike].reagents) }
local bookList = merged[alike].reagents
Book:Invalidate()
Book:GetAll()
local seen = ns.db.seenRecipes
check("the save says the same", Text(seen[alike].reagents), was[alike])
check("also where it differs from the book", Text(seen[unlike].reagents), was[unlike])
check("the record reads the saved ones", Book:GetAll()[unlike].reagents == seen[unlike].reagents, true)
check("the same material is one table", seen[alike].reagents[1] == bookList[1]
  and seen[unlike].reagents[1] == bookList[1], true)

if failures > 0 then error(failures .. " check(s) failed") end
