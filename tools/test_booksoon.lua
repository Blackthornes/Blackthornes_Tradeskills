-- The merged recipe book laid out over frames after login (2026-12-25): the
-- queue asked for it a few seconds in and the whole of it was made in that
-- frame. Walked in the whole addon (tools/fullgame.lua), made-up save.
--
--   1. Laid out over frames, asked for halfway, or made at once, the book
--      says the same, also when a window shows a recipe in between.
--   2. Login lays it out by itself, a few recipes a frame, before the queue
--      asks for it.
--   3. A book thrown away halfway does not come back.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-8s %s", label, tostring(got):sub(1, 60), ok and "ok" or
        ("WRONG, wanted " .. tostring(want):sub(1, 60))))
end

local db, items, slots = Full.Save({ recipes = 40, items = 100 })
local game = Full.New({ db = db, items = items, slots = slots })
local ns = game.ns
local Book = ns.RecipeBook
check("every file loads", #game.loadFailed, 0)

local FIELDS = { "recipeID", "bookID", "name", "bookName", "skillLineID", "profession", "skill", "classicSkill",
    "outputItemID", "quantityMin", "quantityMax", "yellow", "grey", "trainerCost", "starter", "forever",
    "station", "rod", "seenInGame", "trainerSeen" }
local function Text(merged, aliases)
    local lines = {}
    for id, record in pairs(merged) do
        local parts = { tostring(id) }
        for _, field in ipairs(FIELDS) do parts[#parts + 1] = tostring(record[field]) end
        for _, reagent in ipairs(record.reagents or {}) do
            parts[#parts + 1] = reagent.itemID .. "x" .. reagent.quantity
        end
        parts[#parts + 1] = table.concat(record.recipeItems or {}, ",")
        lines[#lines + 1] = table.concat(parts, "|")
    end
    for id, to in pairs(aliases) do lines[#lines + 1] = "alias " .. id .. " " .. to end
    table.sort(lines)
    return table.concat(lines, "\n")
end
local function AtOnce()
    Book:Invalidate()
    return Text(Book:GetAll())
end

print("1. login lays it out over frames")
local step = Book.BUILD_STEP
Book.BUILD_MS = 0   -- one step a frame, however fast the machine
Book.BUILD_AFTER = 0.5
game:Login(0)
check("not made in the login frame", Book.merged, nil)
local frames, asked = 0, 0
local GetAll = Book.GetAll
Book.GetAll = function(self)
    if not self.merged then asked = asked + 1 end
    return GetAll(self)
end
while not Book.merged and frames < 600 do
    game:Frames(1)
    if Book.base then frames = frames + 1 end
end
local count = 0
for _ in pairs(ns.RECIPE_BOOK.RECIPES) do count = count + 1 end
check("a few recipes in each frame", frames >= count / step and frames <= count / step + 4, true)
check("asked for only once it was laid out", asked, 1)
Book.GetAll = GetAll
local laid = Text(Book:GetAll())

print("2. the same book every way")
-- Saved things laid over the shipped book: a recipe a window showed under an
-- ID of its own, one the book lacks, a skill by the recipe's name.
local first
for id, row in pairs(ns.RECIPE_BOOK.RECIPES) do
    if row.f ~= 1 and (row[3] or 0) ~= 0 and row[7] and (not first or id < first) then first = id end
end
local row = ns.RECIPE_BOOK.RECIPES[first]
check("over frames as at once", laid, AtOnce())
ns.db.recipeSkills = {
    [990001] = { skill = 77, teaches = "a brand new thing", at = 1 },
    [990002] = { skill = 78, teaches = "zwirn", at = 1 },
}
local function Half()
    Book:Invalidate()
    Book:BuildSoon()
    game:Frames(5)
    check("  halfway, nothing kept yet", Book.merged == nil and Book.base ~= nil, true)
end
local function Shown()
    Book:NoteSeen(800001, { name = "Zwirn", outputItemID = row[3], skillLineID = row[1],
        reagents = { { itemID = 1, quantity = 2 } } })
    Book:NoteSeen(800002, { name = "A Brand New Thing", outputItemID = 700002, skillLineID = 197,
        reagents = { { itemID = 1, quantity = 2 } } })
end
Half()
Shown()
local half = Text(Book:GetAll())
check("asked for halfway, after a window showed two recipes", half, AtOnce())
check("and they are in it", Book:Get(800001).bookID == first or Book:Get(800001).name == "Zwirn", true)
check("with the skills kept by name", tostring(Book:Get(800002).skill) .. " " .. tostring(Book:Get(800001).skill), "77 78")
local kept = Book.merged
game:Frames(80)
check("the frames still to come leave it alone", Book.merged, kept)
Half()
game:Frames(80)
check("left to run, the same", Text(Book.merged or {}, Book.aliases), half)

print("3. thrown away halfway")
Half()
Book:Invalidate()
game:Frames(80)
check("it does not come back by itself", Book.merged, nil)
check("asked for, it is whole", Text(Book:GetAll()), half)
check("no errors along the way", #game.errors, 0)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then error("recipe book over frames checks failed") end
