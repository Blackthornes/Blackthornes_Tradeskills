-- Blackthornes Tradeskills -- Logic/RecipeBook.lua
-- Every recipe, learned or not, and what each is worth making.
--
-- Asked 2026-10-05 by a player: "is there a way to see make costs and
-- disenchants for a recipe you haven't learnt yet? Would love to know if
-- it's worth it to get a recipe or not at a glance", at the auction house
-- and as a list of every recipe a profession has.
--
-- The rest of the addon only knows recipes a character has learned, read
-- from the profession window (Data/Recipes.lua). A recipe item at the auction
-- house is just an item to the game: nothing says what it teaches. So three
-- sources are laid together here:
--
--   * Data/RecipeBook.lua, generated from Classic 1.12 data: every recipe of
--     every crafting profession, what it makes and from what, and which
--     recipe item teaches it, with who sells or drops that item.
--   * Data/ForeverRecipes.lua, generated from the Forever client's game
--     tables: the recipes Forever added, laid into that book (f = 1), so
--     they show before anyone has opened a profession window.
--   * What profession windows have shown on this account, learned or not
--     (`seenRecipes`, written by Recipes:Harvest). Where Forever differs
--     from Classic, the game wins, and recipes Forever added are listed from
--     here alone.
--
-- Values follow the house rules: materials at what they cost to buy (a
-- vendor's price for what a vendor sells), what one craft gets back the way
-- the Level Up tab works it out (LevelUp:GetReturns: a grey item at vendor
-- only, a disenchant at its average result), and nothing is ever priced
-- from a missing number.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local RecipeBook = ns.NewModule("RecipeBook")

local Util = ns.Util

-- Forever lists each profession under a second, modern skill line as well
-- (docs/FOREVER_API_FINDINGS.md). Recipes the game shows may carry either.
-- Cooking (2939) and First Aid (2942) too: a recipe their windows showed
-- kept the second line, so no trainer was found to teach it and Road to 300
-- stopped (a player's report, 2026-11-20: First Aid stuck at 82).
local MODERN_SKILL_LINES = {
    [2937] = 171, [2938] = 164, [2939] = 185, [2940] = 333, [2941] = 202,
    [2942] = 129, [2945] = 165, [2946] = 186, [2948] = 197,
}

-- The game's item class for recipes.
local CLASS_RECIPE = 9

-- How long a read of who knows what is reused. Hovering down a column of
-- recipe items at the auction house asks once, not once per row.
local KNOWN_TTL = 5

local function Book()
    return ns.RECIPE_BOOK or { PROFESSIONS = {}, RECIPES = {}, ITEMS = {} }
end

local function SeenTable(create)
    if not ns.db then return nil end
    if create and type(ns.db.seenRecipes) ~= "table" then ns.db.seenRecipes = {} end
    return ns.db.seenRecipes
end

local function SkillTable(create)
    if not ns.db then return nil end
    if create and type(ns.db.recipeSkills) ~= "table" then ns.db.recipeSkills = {} end
    return type(ns.db.recipeSkills) == "table" and ns.db.recipeSkills or nil
end

--- A plain, non-empty string from a client call, or nil. Copied inside the
--- pcall: in a dungeon the client can hand back one that raises when used.
local function PlainString(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(function(...)
        local v = fn(...)
        if type(v) == "string" and v ~= "" then return v .. "" end
    end, ...)
    if ok then return value end
    return nil
end

local function Now()
    return (type(GetTime) == "function" and GetTime()) or time()
end

-- Skill levels Forever changed from Classic, as players reported them
-- before a recipe item's tooltip had been read on this account (a player
-- on Discord, 2026-10-09: "Seems levels have changed a bit?"). Keyed by
-- the recipe's name in lower case. What the game's own tooltip says wins
-- over these (RecipeBook:LearnSkill).
local FOREVER_SKILLS = {
    ["hillman's leather boots"] = 110,
    ["herbalist's gloves"] = 110,
    ["raptor hide belt"] = 140,
    ["raptor hide harness"] = 140,
    ["green whelp armor"] = 150,
    -- A trainer recipe, so no tooltip ever corrects it: a player saw the
    -- trainer ask for 175 (2026-11-12), where the estimate said 155.
    ["cured thick hide"] = 175,
    -- The same leather step: a player saw Thick Leather ask for 175 too
    -- (2026-11-14), where the estimate said 155 and Road to 300 offered it.
    ["thick leather"] = 175,
    -- The next leather step, read the same way, so
    -- Road to 300 never offers it before the trainer would let you make it.
    ["rugged leather"] = 225,
    ["cured rugged hide"] = 225,
    -- A player saw its trainer ask for 225 (2026-11-21), where the
    -- estimate said 205.
    ["rugged armor kit"] = 225,
    -- Elixir of Minor Strength in game: Forever's trainer teaches it at
    -- 15 for 50 copper (a player's report, 2026-12-04), where Classic gave
    -- it with the profession.
    ["elixir of lion's strength"] = 15,
}

-- What Forever's trainer asks for a recipe the book has no price for, by
-- English name, until a trainer's own window is read.
local FOREVER_TRAINER_COSTS = {
    ["elixir of lion's strength"] = 50,
}

-- Recipes Classic's trainers taught but Forever teaches only from a recipe
-- item, by English name (a player's report, 2026-11-28: Road to 300 sent
-- an alchemist to the trainer for Troll's Blood Elixir, a drop on Forever).
-- A trainer's own window that shows one still wins.
local FOREVER_ITEM_ONLY = {
    ["mighty troll's blood potion"] = true, -- Troll's Blood Elixir on Forever
    ["elixir of fortitude"] = true,
}

-- Required skills read from recipe items' tooltips, one read per item a
-- session (a skill can change again on a patch, so it is read again on
-- the next login).
local skillReadThisSession = {}

--------------------------------------------------------------------------------
-- Professions
--------------------------------------------------------------------------------

--- The Classic skill line for either of Forever's two.
function RecipeBook.ClassicLine(skillLineID)
    return MODERN_SKILL_LINES[skillLineID] or skillLineID
end

--- A profession's name from a skill line, either of Forever's two.
function RecipeBook:ProfessionName(skillLineID)
    if type(skillLineID) ~= "number" then return nil end

    local professions = Book().PROFESSIONS
    local name = professions[MODERN_SKILL_LINES[skillLineID] or skillLineID]
    if name then return name end

    local get = C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
    if type(get) == "function" then
        local ok, info = pcall(get, skillLineID)
        if ok and type(info) == "table" then
            return PlainString(function() return info.professionName end)
        end
    end

    return nil
end

--------------------------------------------------------------------------------
-- What the profession window shows
--------------------------------------------------------------------------------

-- One { itemID, quantity } table for each pair the shipped book uses, kept
-- for the session: thousands of recipes share a few hundred pairs, and no
-- reader changes them, so every build reuses the same ones.
local sharedReagents = {}
local function SharedReagent(itemID, quantity)
    if itemID == nil or quantity == nil then return { itemID = itemID, quantity = quantity } end
    local byQuantity = sharedReagents[itemID]
    if not byQuantity then byQuantity = {}; sharedReagents[itemID] = byQuantity end
    local reagent = byQuantity[quantity]
    if not reagent then
        reagent = { itemID = itemID, quantity = quantity }
        byQuantity[quantity] = reagent
    end
    return reagent
end

-- The materials a window showed, sharing those tables too: a saved recipe's
-- were half of what `seenRecipes` takes in memory. A list that says what
-- the book's own does is that list. The save writes each out in full, as
-- before.
local function ShareReagents(entry, listed)
    local own = entry.reagents
    local same = type(listed) == "table" and #listed == #own
    for index = 1, #own do
        local reagent = own[index]
        local itemID, quantity, fields = nil, nil, 0
        if type(reagent) == "table" then
            itemID, quantity = reagent.itemID, reagent.quantity
            for _ in pairs(reagent) do fields = fields + 1 end
        end
        if fields == 2 and itemID ~= nil and quantity ~= nil then
            own[index] = SharedReagent(itemID, quantity)
            same = same and own[index] == listed[index]
        else
            same = false
        end
    end
    if same then
        for key in pairs(own) do
            if listed[key] == nil then return end
        end
        entry.reagents = listed
    end
end

--- Remember a recipe a profession window showed, learned or not.
--- Called by Recipes:Harvest. Nothing about who was looking is kept.
function RecipeBook:NoteSeen(recipeID, data)
    if type(recipeID) ~= "number" or type(data) ~= "table" then return end

    local seen = SeenTable(true)
    if not seen then return end

    local reagents = {}
    for _, reagent in ipairs(data.reagents or {}) do
        reagents[#reagents + 1] = SharedReagent(reagent.itemID, reagent.quantity)
    end

    local old = seen[recipeID]
    seen[recipeID] = {
        name = data.name or (old and old.name),
        outputItemID = data.outputItemID,
        quantityMin = data.quantityMin or 1,
        quantityMax = data.quantityMax or data.quantityMin or 1,
        skillLineID = data.skillLineID,
        profession = self:ProfessionName(data.skillLineID) or (old and old.profession),
        reagents = reagents,
        seenAt = time(),
    }

    -- The book is kept and only this recipe's record is mended when what
    -- the window showed matches it in everything that places it (name,
    -- item made, profession). Throwing the whole book away for each
    -- recipe a window lists left megabytes behind for the game to clear.
    if not self:PatchSeen(recipeID, seen[recipeID]) then
        self.merged = nil
    end
end

--- Mend one record of the kept book from a fresh window read, as GetAll
--- would lay it. False when GetAll has to build the book again instead.
function RecipeBook:PatchSeen(recipeID, entry)
    local merged = self.merged
    local record = merged and merged[recipeID]
    if not record or type(entry) ~= "table" then return false end
    if entry.name == nil or entry.name ~= record.name then return false end
    if entry.outputItemID == nil or entry.outputItemID ~= record.outputItemID then return false end
    if entry.skillLineID == nil or entry.skillLineID ~= record.skillLineID then return false end
    if record.profession == nil then return false end
    if type(entry.reagents) ~= "table" or #entry.reagents == 0 then return false end

    local least = entry.quantityMin or record.quantityMin or 1
    local most = entry.quantityMax or record.quantityMax or least
    if least ~= record.quantityMin then record.quantityMin = least end
    if most ~= record.quantityMax then record.quantityMax = most end
    record.reagents = entry.reagents
    record.seenInGame = true
    return true
end

--------------------------------------------------------------------------------
-- The merged book
--------------------------------------------------------------------------------

-- What nearly every record says, kept once. A record holds only what differs
-- and the fields it has, which keeps nearly all at 16 slots, half the memory
-- of 32 (a table's size doubles). Read a record by field, never with pairs.
local RECORD = { __index = { starter = false, quantityMin = 1, quantityMax = 1 } }

-- The skill a recipe needs on Forever: the Forever client's own yellow and
-- grey (Data/LearnSpots.lua, the skill to learn moved by as much as the
-- yellow moved), then players' reports. What a trainer's window and the
-- game's own recipe item tooltips say is laid over these (GetAll) and beats
-- them. Classic's skill is kept as classicSkill: which trainer teaches it
-- goes by that.
local function ForeverSkill(record)
    local forever = ns.LEARN_SPOTS and ns.LEARN_SPOTS.SKILLS
        and ns.LEARN_SPOTS.SKILLS[record.bookID or record.recipeID]
    if type(forever) == "table" then
        record.skill = forever[1] or record.skill
        record.yellow, record.grey = forever[2], forever[3]
    end
    -- By the English name: a window in another language renames the
    -- recipe, and the fix missed it (a player's report, 2026-11-26:
    -- Cured Thick Hide from 155 to 175).
    local name = record.bookName or record.name
    if not name then return end
    name = name:lower()
    if FOREVER_SKILLS[name] then record.skill = FOREVER_SKILLS[name] end
    if FOREVER_ITEM_ONLY[name] then record.trainerCost = nil end
    local cost = FOREVER_TRAINER_COSTS[name]
    if cost and not record.trainerCost then
        record.trainerCost = cost
        record.starter = false
    end
end

--- The shipped part of the book, begun: nothing saved or learned in play goes
--- into it, so it can be laid out ahead of time (BuildSoon).
local function BeginShipped()
    local book = Book()
    local itemsFor = {}
    for itemID, row in pairs(book.ITEMS) do
        local list = itemsFor[row[1]]
        if not list then list = {}; itemsFor[row[1]] = list end
        list[#list + 1] = itemID
    end
    for _, list in pairs(itemsFor) do table.sort(list) end

    -- Forever's own materials and item made, where its client differs from
    -- Classic (Data/LearnSpots.lua); a profession window's still win.
    local spots = ns.LEARN_SPOTS or {}
    return { book = book, itemsFor = itemsFor, materials = spots.MATERIALS or {}, made = spots.MADE or {},
        merged = {}, byOutput = {}, byName = {} }
end

--- Lay out up to `left` more of the shipped recipes.
-- @return true once every one is in
local function StepShipped(base, left)
    local book = base.book
    for recipeID, row in next, book.RECIPES, base.at do
        local reagents = {}
        local materials = base.materials[recipeID] or row[6] or {}
        for i = 1, #materials - 1, 2 do
            reagents[#reagents + 1] = SharedReagent(materials[i], materials[i + 1])
        end

        -- No more than 16 names in here, and the ones a recipe may not have
        -- are set below only when it does: a nil in the braces takes a slot.
        local record = setmetatable({
            recipeID = recipeID,
            bookID = recipeID,
            name = row[7],
            -- The English name, kept when a window in another language
            -- renames the recipe: fixes below go by it.
            bookName = row[7],
            skillLineID = row[1],
            profession = book.PROFESSIONS[row[1]],
            skill = row[2],
            classicSkill = row[2],
            outputItemID = base.made[recipeID] or ((row[3] or 0) ~= 0 and row[3] or nil),
            reagents = reagents,
            yellow = row.y,
            grey = row.g,
        }, RECORD)
        local least = row[4] or 1
        local most = row[5] or least
        if least ~= 1 then record.quantityMin = least end
        if most ~= 1 then record.quantityMax = most end
        if row.t then record.trainerCost = row.t end
        if row.s == 1 then record.starter = true end
        if base.itemsFor[recipeID] then record.recipeItems = base.itemsFor[recipeID] end
        if row.f == 1 then record.forever = true end
        -- The camp station it needs, and the Runed Rod (as its mask),
        -- from Data/ForeverRecipes.lua; Road to 300 reads them.
        local station = book.STATIONS and book.STATIONS[recipeID]
        if station then record.station = station end
        local rod = book.RODS and book.RODS[recipeID]
        if rod then record.rod = rod end

        ForeverSkill(record)

        base.merged[recipeID] = record
        -- A recipe Forever added (Data/ForeverRecipes.lua) is kept under the
        -- game's own ID, so a window's recipe never has to be matched to it
        -- by what it makes or its name (Forever's First Aid Minor Healing
        -- Potion makes the same potion as Alchemy's).
        if not record.forever then
            if record.outputItemID then base.byOutput[record.outputItemID] = record end
            if record.name then base.byName[record.name:lower()] = record end
        end

        base.at = recipeID
        left = left - 1
        if left <= 0 then return false end
    end
    return true
end

-- How many recipes go in between two looks at the clock, what a frame may
-- spend on them (ms), and how long after login it starts (seconds).
RecipeBook.BUILD_STEP = 40
RecipeBook.BUILD_MS = 2
RecipeBook.BUILD_AFTER = 1

--- Lay the book out over frames, for whatever asks for it later: the queue
--- does a few seconds after login, and so does the first item hovered.
--- GetAll finishes it at once when something asks sooner.
function RecipeBook:BuildSoon()
    if self.merged or self.base or not (Util and Util.NewWorker) then return end
    local base = BeginShipped()
    self.base = base
    local count = 0
    for _ in pairs(base.book.RECIPES) do count = count + 1 end
    local steps = {}
    for i = 1, math.ceil(count / RecipeBook.BUILD_STEP) + 1 do steps[i] = i end
    local worker = Util.NewWorker({
        budgetMs = RecipeBook.BUILD_MS,
        doneAlone = true,
        onItem = function(_, _, worker)
            -- Asked for meanwhile, so already finished.
            if self.base ~= base then worker:Cancel() return end
            if not base.done then base.done = StepShipped(base, RecipeBook.BUILD_STEP) end
        end,
        onDone = function() if self.base == base then self:GetAll() end end,
    })
    worker:Start(steps)
    return worker
end

--- Every recipe, the shipped book with what the game showed laid over it.
--
-- @return merged  { [recipeID] = record } in Data/Recipes.lua's shape plus
--   profession, skill, trainerCost, starter, recipeItems, seenInGame
-- @return aliases { [book recipe ID] = game recipe ID } where the game listed
--   a Classic recipe under an ID of its own
function RecipeBook:GetAll()
    if self.merged then return self.merged, self.aliases end

    local base = self.base or BeginShipped()
    self.base = nil
    if not base.done then StepShipped(base, math.huge) end
    local book, merged, aliases = base.book, base.merged, {}
    local byOutput, byName = base.byOutput, base.byName

    for recipeID, seen in pairs(SeenTable(false) or {}) do
        if type(seen) == "table" then
            local target = merged[recipeID]
                or (seen.outputItemID and byOutput[seen.outputItemID])
                or (not seen.outputItemID and seen.name and byName[seen.name:lower()])

            if target and target.recipeID ~= recipeID then
                -- The same Classic recipe under the game's own ID: kept under
                -- the game's, which is what characters' recipes use.
                merged[target.recipeID] = nil
                aliases[target.recipeID] = recipeID
                target.recipeID = recipeID
                merged[recipeID] = target
            end

            local record = target or { recipeID = recipeID }
            merged[recipeID] = record

            record.name = seen.name or record.name
            record.outputItemID = seen.outputItemID or record.outputItemID
            local least = seen.quantityMin or record.quantityMin or 1
            local most = seen.quantityMax or record.quantityMax or least
            if least ~= record.quantityMin then record.quantityMin = least end
            if most ~= record.quantityMax then record.quantityMax = most end
            record.skillLineID = seen.skillLineID or record.skillLineID
            record.profession = record.profession or seen.profession
                or self:ProfessionName(seen.skillLineID)
            if type(seen.reagents) == "table" and #seen.reagents > 0 then
                ShareReagents(seen, record.reagents)
                record.reagents = seen.reagents
            end
            record.seenInGame = true
            -- The book's own have theirs already (StepShipped).
            if not record.bookName then ForeverSkill(record) end
        end
    end

    -- What a trainer's own window showed (Logic/TrainerRecipes.lua, then
    -- the shipped Data/ForeverTrainerRecipes.lua): its price, and the skill
    -- it asks for, which is the game's own. A recipe Forever added has no
    -- trainer price in the book until then (2026-11-19).
    local trainers = ns.TrainerRecipes
    if trainers and trainers.All then
        for recipeID in pairs(trainers:All()) do
            local record = merged[recipeID] or (aliases[recipeID] and merged[aliases[recipeID]])
            local row = record and trainers:Get(recipeID)
            if row then
                if type(row.cost) == "number" then record.trainerCost = row.cost end
                -- A trainer sells it, so it never came with the profession.
                if type(row.cost) == "number" and row.cost > 0 then record.starter = false end
                if type(row.skill) == "number" and row.skill > 0 then record.skill = row.skill end
                record.trainerSeen = true
            end
        end
    end
    local shownAs
    for itemID, learned in pairs(SkillTable(false) or {}) do
        if type(learned) == "table" and type(learned.skill) == "number" then
            local row = book.ITEMS[itemID]
            local record = row and (merged[row[1]] or merged[aliases[row[1]] or false])
            if not record and type(learned.teaches) == "string" then
                record = byName[learned.teaches]
                if not record then
                    -- By the names shown now, the first of each, read once
                    -- however many items ask.
                    if not shownAs then
                        shownAs = {}
                        for _, candidate in pairs(merged) do
                            local name = candidate.name and candidate.name:lower()
                            if name and not shownAs[name] then shownAs[name] = candidate end
                        end
                    end
                    record = shownAs[learned.teaches]
                end
            end
            if record and (not learned.profession or not record.profession
                    or learned.profession == record.profession) then
                record.skill = learned.skill
            end
        end
    end

    self.merged, self.aliases = merged, aliases
    return merged, aliases
end

function RecipeBook:Invalidate()
    self.merged = nil
    self.base = nil
    self.known = nil
    self.madeBy = nil
end

--- Throw the kept book away and lay it out again over frames.
function RecipeBook:RebuildSoon()
    self.merged = nil
    self:BuildSoon()
end

-- Sets of professions, one table for each set: nearly every item is made by
-- one, so thousands of items share a dozen. Never written once made.
local NO_LINES = {}
local setsWith = {}
local function WithLine(set, line)
    if set[line] then return set end
    local bySet = setsWith[set]
    if not bySet then bySet = {}; setsWith[set] = bySet end
    local more = bySet[line]
    if not more then
        more = { [line] = true }
        for other in pairs(set) do more[other] = true end
        bySet[line] = more
    end
    return more
end

--- Is this item made by a profession? Any recipe in the book or seen in a
--- profession window, learned or not. The disenchanter's mail leaves these
--- out (the owner, 2026-10-11: "disenchantable, non-crafted items").
function RecipeBook:IsCrafted(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    return self:MadeIndex()[itemID] ~= nil
end

--- Every item a recipe makes, with the set of professions that make it,
--- read once.
function RecipeBook:MadeIndex()
    if not self.madeBy then
        local madeBy = {}
        for _, record in pairs((self:GetAll())) do
            local out = record.outputItemID
            if out then
                local lines = madeBy[out] or NO_LINES
                if record.skillLineID then
                    -- Under the Classic line: a recipe an enchanter's own
                    -- window showed carries 2940, not 333 (a player's
                    -- report, 2026-12-05: Dreambough Wand back on the
                    -- Disenchanting tab).
                    lines = WithLine(lines, RecipeBook.ClassicLine(record.skillLineID))
                end
                madeBy[out] = lines
            end
        end
        self.madeBy = madeBy
    end
    return self.madeBy
end

--- Is this item made by this profession (its skill line, 333 or 2940 for
--- Enchanting)? Any recipe in the book or seen in a window.
function RecipeBook:IsMadeBy(itemID, skillLineID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    local lines = self:MadeIndex()[itemID]
    return lines ~= nil and lines[RecipeBook.ClassicLine(skillLineID)] == true
end

--- One recipe by ID, or nil.
function RecipeBook:Get(recipeID)
    local merged, aliases = self:GetAll()
    return merged[recipeID] or merged[aliases[recipeID] or false]
end

--- The skill a recipe needs, Forever's where it is known, else Classic's;
--- nil when nothing says. Equipment reads this (inside a pcall) for its
--- crafted upgrades, so keep it stable.
function RecipeBook:GetSkill(recipeID)
    local record = self:Get(recipeID)
    return record and record.skill or nil
end

--- Every profession the book has recipes for, sorted.
function RecipeBook:GetProfessions()
    local seen, names = {}, {}
    for _, record in pairs((self:GetAll())) do
        local name = record.profession
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    table.sort(names)
    return names
end

--------------------------------------------------------------------------------
-- Recipe items
--------------------------------------------------------------------------------

local function ItemInfo(itemID)
    if not (C_Item and type(C_Item.GetItemInfo) == "function") then return nil end
    local ok, name, classID = pcall(function()
        local n, _, _, _, _, _, _, _, _, _, _, c = C_Item.GetItemInfo(itemID)
        if type(n) == "string" then n = n .. "" else n = nil end
        if type(c) == "number" then c = c + 0 else c = nil end
        return n, c
    end)
    if not ok then return nil end
    return name, classID
end

--- The recipe a recipe item teaches.
--
-- By the shipped table first. A recipe item it does not list (one Forever
-- added) is matched by name: "Pattern: Fine Leather Boots" teaches the recipe
-- called Fine Leather Boots, among those a profession window has shown.
--
-- @return recipe record or nil
function RecipeBook:ForItem(itemID)
    if type(itemID) ~= "number" then return nil end

    local row = Book().ITEMS[itemID]
    if row then return self:Get(row[1]) end

    local name, classID = ItemInfo(itemID)
    if not name or classID ~= CLASS_RECIPE then return nil end

    local taught = name:match("^[^:]+:%s*(.+)$")
    if not taught then return nil end
    taught = taught:lower()

    for _, record in pairs((self:GetAll())) do
        if record.name and record.name:lower() == taught then return record end
    end

    return nil
end

--- The recipe items that teach a recipe: the shipped ones, and the item a
--- tooltip was showing when it is one the table does not list.
function RecipeBook:RecipeItemsFor(record, extraItemID)
    local items = {}
    for _, itemID in ipairs(record and record.recipeItems or {}) do items[#items + 1] = itemID end
    if extraItemID then
        local listed = false
        for _, itemID in ipairs(items) do if itemID == extraItemID then listed = true end end
        if not listed then items[#items + 1] = extraItemID end
    end
    return items
end

--------------------------------------------------------------------------------
-- The skill a recipe needs, read from the game
--------------------------------------------------------------------------------

-- Forever moved some recipes to other skill levels (Raptor Hide Belt needs
-- Leatherworking 140 there, 165 in Classic). A recipe item's own tooltip
-- says what it needs ("Requires Leatherworking (140)"), so that is read
-- whenever one is hovered, and for every recipe item the client already
-- holds after the auction house closes and soon after logging in.

-- How many recipe items one step of the sweep reads, and how often.
local SWEEP_BATCH = 20
local SWEEP_STEP = 0.2

--- "Requires %s (%d)" as a Lua pattern catching the name and the number.
local function RequiresPattern()
    local format = type(_G.ITEM_MIN_SKILL) == "string" and _G.ITEM_MIN_SKILL or "Requires %s (%d)"
    format = format:gsub("%%%d%$", "%%")
    format = format:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    format = format:gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")
    return "^" .. format .. "$"
end

local function LineText(line)
    if type(line) ~= "table" then return nil end
    local text = line.leftText
    if text == nil and type(line.args) == "table" then
        for _, arg in ipairs(line.args) do
            if type(arg) == "table" and arg.field == "leftText" then text = arg.stringVal end
        end
    end
    if type(text) ~= "string" then return nil end
    return (text .. ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

--- The book's (English) name for a profession the tooltip names, or nil.
--- The tooltip is in the client's language ("Benötigt Lederverarbeitung
--- (140)" on a German client), so its name goes through Recipes.
local function BookProfession(name)
    for _, profession in pairs(Book().PROFESSIONS) do
        if profession == name then return profession end
    end

    local recipes = ns.Recipes
    if recipes and type(recipes.EnglishProfessionName) == "function" then
        local ok, english = pcall(recipes.EnglishProfessionName, name)
        if ok and english then
            for _, profession in pairs(Book().PROFESSIONS) do
                if profession == english then return profession end
            end
        end
    end
    return nil
end

--- What a recipe item's tooltip says it needs.
--
-- The tooltip also shows the item the recipe makes, which can need a skill
-- of its own (engineering goggles), and the recipe's line comes after it,
-- so the last matching line wins, and one naming the recipe's own
-- profession beats the rest.
--
-- @return skill, profession, or nil when the client has no lines for it
function RecipeBook:ReadSkill(itemID, profession)
    if not Util.HasFunction("C_TooltipInfo.GetItemByID") then return nil end

    local found, foundProfession
    local ok = pcall(function()
        local data = C_TooltipInfo.GetItemByID(itemID)
        if type(data) ~= "table" or type(data.lines) ~= "table" then return end

        local pattern = RequiresPattern()
        for _, line in ipairs(data.lines) do
            local text = LineText(line)
            local name, number = nil, nil
            if text then name, number = text:match(pattern) end
            number = tonumber(number)
            name = name and BookProfession(name)
            if name and number then
                if not profession or name == profession or foundProfession ~= profession then
                    found, foundProfession = number, name
                end
            end
        end
    end)
    if not ok then return nil end
    return found, foundProfession
end

--- Read and keep the skill one recipe item needs, once a session.
--
-- @return true when it changed what was kept
function RecipeBook:LearnSkill(itemID)
    if type(itemID) ~= "number" or skillReadThisSession[itemID] then return false end

    local name, classID = ItemInfo(itemID)
    if not name or classID ~= CLASS_RECIPE then return false end

    local record = self:ForItem(itemID)
    local skill, profession = self:ReadSkill(itemID, record and record.profession)
    if not skill then return false end
    skillReadThisSession[itemID] = true

    local taught = name:match("^[^:]+:%s*(.+)$")
    local skills = SkillTable(true)
    if not skills then return false end

    local old = skills[itemID]
    if type(old) == "table" and old.skill == skill and old.profession == profession then return false end

    -- Game IDs and numbers only; nothing about who looked.
    skills[itemID] = {
        skill = skill,
        profession = profession,
        teaches = taught and taught:lower() or nil,
        at = time(),
    }
    -- The kept book is mended in place when the item names its recipe
    -- straight out; otherwise it is built again, once at a sweep's end.
    if not self:PatchSkill(itemID, skills[itemID]) then
        if self.sweeping then self.rebuildAfterSweep = true else self.merged = nil end
    end
    return true
end

--- Lay one kept skill on the kept book, as GetAll's last pass would.
--- False when GetAll has to build the book again instead.
function RecipeBook:PatchSkill(itemID, learned)
    local merged = self.merged
    if not merged then return true end
    if type(learned) ~= "table" or type(learned.skill) ~= "number" then return false end
    local row = Book().ITEMS[itemID]
    if not row then return false end
    local aliases = self.aliases or {}
    local record = merged[row[1]] or merged[aliases[row[1]] or false]
    if not record then return false end
    if learned.profession and record.profession and learned.profession ~= record.profession then
        return false
    end
    record.skill = learned.skill
    return true
end

local function AuctionHouseOpen()
    return ns.Scanner ~= nil and ns.Scanner.isAuctionHouseOpen == true
end

--- Is the item already in the client's cache? Only those are read in a
--- sweep: reading any other would fetch it and push bag items out.
local function Cached(itemID)
    if not Util.HasFunction("C_Item.IsItemDataCachedByID") then return false end
    local ok, answer = pcall(C_Item.IsItemDataCachedByID, itemID)
    return ok and answer == true
end

--- Read every recipe item the client holds, a few at a time. Nothing
--- happens while the auction house is open.
function RecipeBook:SweepSkills()
    if self.sweeping or not Util.HasFunction("C_TooltipInfo.GetItemByID") then return end

    local queue = {}
    for itemID in pairs(Book().ITEMS) do
        if not skillReadThisSession[itemID] then queue[#queue + 1] = itemID end
    end
    for itemID in pairs(SkillTable(false) or {}) do
        if type(itemID) == "number" and not skillReadThisSession[itemID] and not Book().ITEMS[itemID] then
            queue[#queue + 1] = itemID
        end
    end
    if #queue == 0 then return end
    table.sort(queue)

    self.sweeping = true
    self.rebuildAfterSweep = false
    local index, changed = 1, false
    local function Step()
        if AuctionHouseOpen() then
            self.sweeping = false
            if self.rebuildAfterSweep then self:RebuildSoon() end
            return
        end
        local last = math.min(index + SWEEP_BATCH - 1, #queue)
        for i = index, last do
            local itemID = queue[i]
            if Cached(itemID) and self:LearnSkill(itemID) then changed = true end
        end
        index = last + 1
        if index <= #queue and C_Timer and C_Timer.After then
            C_Timer.After(SWEEP_STEP, Step)
            return
        end
        self.sweeping = false
        if self.rebuildAfterSweep then self:RebuildSoon() end
        if changed and ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
    end
    Step()
end

--- Sweep a little later, out of the way of whatever is loading now.
function RecipeBook:SweepSoon(delay)
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(delay or 2, function() self:SweepSkills() end)
end

--------------------------------------------------------------------------------
-- Who knows it
--------------------------------------------------------------------------------

--- { byRecipe = { [recipeID] = keys }, byOutput = { [itemID] = keys } },
--- read from every character's recipes and reused for a few seconds.
local function KnownIndex()
    local self = RecipeBook
    local known = self.known
    if known and Now() - known.at < KNOWN_TTL then return known end

    known = { at = Now(), byRecipe = {}, byOutput = {} }

    local recipes = ns.Recipes
    if recipes and recipes.GetAccountKnown then
        for recipeID, entry in pairs(recipes:GetAccountKnown(true)) do
            local made = entry.recipe.outputItemID
            known.byRecipe[recipeID] = entry.knownBy
            if made then known.byOutput[made] = entry.knownBy end
        end
    elseif recipes and recipes.GetAccountWide then
        for recipeID, recipe in pairs(recipes:GetAccountWide(true)) do
            known.byRecipe[recipeID] = recipe.knownBy
            if recipe.outputItemID then known.byOutput[recipe.outputItemID] = recipe.knownBy end
        end
    end

    self.known = known
    return known
end

--- The characters on the account who know a recipe; an empty list for none.
function RecipeBook:WhoKnows(record)
    if not record then return {} end
    local known = KnownIndex()
    return known.byRecipe[record.recipeID]
        or (record.outputItemID and known.byOutput[record.outputItemID])
        or {}
end

--- Does the character playing know it?
function RecipeBook:KnowsIt(record, knownBy)
    local me = ns.Config and ns.Config:GetCharacterKey()
    for _, key in ipairs(knownBy or self:WhoKnows(record)) do
        if key == me then return true end
    end
    return false
end

--- "you", "Ana", "Ana, Bob" or "you and Ana"; nil when nobody does. The
--- second value is true when the character playing is among them.
function RecipeBook:KnownByText(record)
    local knownBy = self:WhoKnows(record)
    if #knownBy == 0 then return nil end

    local me = ns.Config and ns.Config:GetCharacterKey()
    local mine, others = false, {}
    for _, key in ipairs(knownBy) do
        if key == me then
            mine = true
        else
            others[#others + 1] = ns.Recipes:GetShortCharacterName(key)
        end
    end
    table.sort(others)

    if mine and #others == 0 then return L["you"], true end
    if mine then return L.Format("you and %s", table.concat(others, ", ")), true end
    return table.concat(others, ", ")
end

--------------------------------------------------------------------------------
-- Where it is learned
--------------------------------------------------------------------------------

local function PlayerFaction()
    local faction = PlainString(UnitFactionGroup, "player")
    if faction == "Alliance" then return "A" end
    if faction == "Horde" then return "H" end
    return nil
end

--- Vendors of a recipe item on the player's side: { { name, zone }, ... }.
local function VendorsOf(itemID)
    local row = Book().ITEMS[itemID]
    local list = row and row.v
    if not list then return {} end

    local side = PlayerFaction()
    local vendors = {}
    for i = 1, #list - 2, 3 do
        local fac = list[i + 2] or ""
        if not side or fac == "" or fac:find(side, 1, true) then
            vendors[#vendors + 1] = { name = list[i], zone = list[i + 1] }
        end
    end
    return vendors
end

--- Vendors seen in game selling a recipe item on the player's side, from
--- VendorPins (the player's own and the shipped spots). Each keeps what it
--- costs (gold or a currency) and the standing it needs.
local function SellersOf(itemID)
    local pins = ns.VendorPins
    if not (pins and pins.RecipeSellers) then return {} end
    local ok, sellers = pcall(pins.RecipeSellers, pins, itemID)
    return ok and type(sellers) == "table" and sellers or {}
end

--- How a recipe is learned.
--
-- @return short, lines  short is one word for a list cell ("Trainer",
--   "Vendor", "Drop", "Quest or other", "Starter" or "Unknown"); lines are
--   the whole story for a tooltip or the detail pane, most useful first.
function RecipeBook:LearnFrom(record)
    local short, lines = nil, {}
    if not record then return L["Unknown"], lines end

    if record.starter then
        short = L["Starter"]
        lines[#lines + 1] = L["Comes with the profession"]
    end

    if record.trainerCost then
        short = short or L["Trainer"]
        lines[#lines + 1] = record.trainerCost > 0
            and L.Format("Trainer, %s", Util.FormatMoney(record.trainerCost, { noColor = true }))
            or L["Trainer"]
    end

    local drops, named, otherItem = 0, nil, false
    for _, itemID in ipairs(record.recipeItems or {}) do
        local row = Book().ITEMS[itemID]
        local vendors = VendorsOf(itemID)
        local listed = {}
        for _, vendor in ipairs(vendors) do
            short = short or L["Vendor"]
            listed[vendor.name] = true
            lines[#lines + 1] = vendor.zone ~= "" and L.Format("Vendor: %s, %s", vendor.name, vendor.zone)
                or L.Format("Vendor: %s", vendor.name)
        end
        local seen = 0
        for _, seller in ipairs(SellersOf(itemID)) do
            if seller.name and not listed[seller.name] then
                listed[seller.name] = true
                seen = seen + 1
                short = short or L["Vendor"]
                local zone = ns.VendorPins.ZoneName and ns.VendorPins.ZoneName(seller) or ""
                lines[#lines + 1] = zone ~= "" and L.Format("Vendor: %s, %s", seller.name, zone)
                    or L.Format("Vendor: %s", seller.name)
                local cost = ns.VendorPins.CostText and ns.VendorPins.CostText(seller)
                if cost and cost ~= "" then lines[#lines + 1] = cost end
                if seller.faction and seller.standing then
                    lines[#lines + 1] = L.Format("Needs %s with %s", seller.standing, seller.faction)
                end
            end
        end
        if row and (row.d or 0) > drops then drops, named = row.d, row.n end
        if #vendors == 0 and seen == 0 and not (row and row.d) then otherItem = true end
    end

    if drops > 0 then
        short = short or L["Drop"]
        if named then
            lines[#lines + 1] = L.Format("Drops from %s", table.concat(named, ", "))
        else
            lines[#lines + 1] = L.Format("World drop (%d kinds of creature)", drops)
        end
    end

    if otherItem and record.forever then
        lines[#lines + 1] = L["Where to get it isn't known yet."]
    elseif otherItem then
        short = short or L["Quest or other"]
        lines[#lines + 1] = L["Recipe item from a quest, reputation or the other faction"]
    end

    if not short and record.seenInGame and not record.recipeItems then
        lines[#lines + 1] = L["Seen in a profession window, but where it's learned isn't known yet"]
    elseif not short and record.forever and not record.recipeItems then
        lines[#lines + 1] = L["Where to learn it isn't known yet."]
    end

    return short or L["Unknown"], lines
end

--- The ways a recipe item is got besides a trainer or vendor, for Learn
--- next's "Learn From:" (2026-11-17): the same reading as LearnFrom's.
--
-- @return { drop = true when a creature drops it, quest = true when it
--   comes from a quest, reputation or the other faction }
function RecipeBook:LearnWays(record)
    local ways = {}
    if not record then return ways end
    for _, itemID in ipairs(record.recipeItems or {}) do
        local row = Book().ITEMS[itemID]
        if row and (row.d or 0) > 0 then ways.drop = true end
        if #VendorsOf(itemID) == 0 and #SellersOf(itemID) == 0 and not (row and row.d)
            and not record.forever then
            ways.quest = true
        end
    end
    return ways
end

--- Every way a recipe is learned, for the Learn Next view's "Learn From:"
--- (LearnNext.Matches reads it as `place.ways`): LearnWays plus a trainer
--- (or the profession itself) and a vendor, as LearnFrom reads them.
function RecipeBook:AllWays(record)
    local ways = self:LearnWays(record)
    if not record then return ways end
    if record.trainerCost or record.starter then ways.trainer = true end
    for _, itemID in ipairs(record.recipeItems or {}) do
        if #VendorsOf(itemID) > 0 or #SellersOf(itemID) > 0 then
            ways.vendor = true
            break
        end
    end
    return ways
end

--------------------------------------------------------------------------------
-- What it is worth
--------------------------------------------------------------------------------

--- The cheapest way to get a recipe: a trainer, a vendor or the auction
--- house. Prices for recipe items come from scans and vendors seen in game,
--- then the shipped vendor price.
--
-- @return price, how ("trainer", "vendor" or "auction"), itemID
function RecipeBook:GetRecipePrice(record, extraItemID)
    local best, how, which

    -- Shipped vendor prices are full price; Bartering takes its share off.
    local function Barter(price)
        if ns.Vendor and ns.Vendor.Discounted then return ns.Vendor:Discounted(price) end
        return price
    end

    local function Offer(price, way, itemID)
        if price and price > 0 and (not best or price < best) then
            best, how, which = price, way, itemID
        end
    end

    if record and record.trainerCost and record.trainerCost > 0 then
        Offer(record.trainerCost, "trainer")
    end

    for _, itemID in ipairs(self:RecipeItemsFor(record, extraItemID)) do
        local row = Book().ITEMS[itemID]
        local seenAtVendor = ns.Vendor and ns.Vendor.GetTable and ns.Vendor:GetTable()[itemID]
        if seenAtVendor then
            Offer(ns.Vendor:GetUnitPrice(itemID), "vendor", itemID)
        elseif row and row.v and #VendorsOf(itemID) > 0 then
            Offer(Barter(row[2]), "vendor", itemID)
        end
        for _, seller in ipairs(SellersOf(itemID)) do
            Offer(Barter(seller.gold), "vendor", itemID)
        end
        Offer(ns.Prices and ns.Prices:GetValue(itemID, "lowest"), "auction", itemID)
    end

    return best, how, which
end

--- Everything a recipe is worth, for one craft.
--
-- @return {
--   cost        materials for one craft, or nil when one has no price
--   costDetail  Cost:GetCraftCost's breakdown
--   returns     LevelUp:GetReturns: vendor, auction, disenchant, best, bestWay
--   back, backWay  the most one craft gets back, and how
--   profit      back less cost, nil when either is unknown
--   price, priceHow  the cheapest way to get the recipe
--   payback     crafts until the profit has paid for the recipe
-- }
--- The words for Cost to make. A craft whose only unpriced reagents bind on
--- pickup shows what the rest cost, plus those reagents by name and count,
--- since they can never be bought (a player's report, 2026-11-14).
function RecipeBook:CostText(value)
    local function Money(c) return ns.Util.FormatMoney(c, { short = true }) end
    if value.cost then return Money(value.cost) end
    local detail = value.costDetail
    if not (detail and detail.onlyBound and detail.partial) then
        return L["materials not scanned"]
    end
    local parts = {}
    for _, itemID in ipairs(detail.bound) do
        local quantity = 0
        for _, entry in ipairs(detail.reagents or {}) do
            if entry.itemID == itemID then quantity = quantity + (entry.quantity or 0) end
        end
        local name = ItemInfo(itemID) or ("item:" .. itemID)
        parts[#parts + 1] = quantity > 1 and (quantity .. " " .. name) or name
    end
    return L.Format("%s, plus %s", Money(detail.partial), table.concat(parts, ", "))
end

function RecipeBook:Value(record, extraItemID)
    if not record then return nil end

    local costDetail = ns.Cost:GetCraftCost(record.recipeID, nil, nil,
        { valueOwned = true, recipe = record })
    local cost = costDetail and costDetail.priceable and costDetail.total or nil

    local returns
    if record.outputItemID and ns.LevelUp and ns.LevelUp.GetReturns then
        local ok, result = pcall(ns.LevelUp.GetReturns, ns.LevelUp, record, costDetail)
        if ok then returns = result end
    end

    local back = returns and returns.best or nil
    local profit = (cost and back) and (back - cost) or nil

    local price, priceHow = self:GetRecipePrice(record, extraItemID)
    local payback
    if price and profit and profit > 0 then
        payback = math.max(1, math.ceil(price / profit))
    end

    return {
        cost = cost,
        costDetail = costDetail,
        returns = returns,
        back = back,
        backWay = returns and returns.bestWay or nil,
        profit = profit,
        price = price,
        priceHow = priceHow,
        payback = payback,
    }
end

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------

--- The specialty a recipe needs that the character playing lacks: its
--- key while the character has picked none of that line yet, false when
--- it picked another (the recipe can never be learned here), nil when it
--- needs none or the right one. The same test as Road to 300's (a Discord
--- report, 2026-12-03: a Goblin Engineer saw Gnomish recipes here).
local function SpecialtyNeeded(record)
    local learn = ns.LearnNext
    if not (learn and learn.NeedsSpecialty and learn.HasSpecialty) then return nil end
    local key = learn.NeedsSpecialty(record)
    if not key or learn.HasSpecialty(key) then return nil end
    local row = learn.SPECIALTIES and learn.SPECIALTIES[key]
    -- One built on another (Master Swordsmith on Weaponsmith) is still open
    -- to a character with that one and none of the others built on it: a
    -- Weaponsmith with no master pick lost every master recipe here
    -- (found 2026-12-04).
    if row and row[4] and learn.HasSpecialty(row[4]) then
        for other, more in pairs(learn.SPECIALTIES) do
            if other ~= key and more[4] == row[4] and learn.HasSpecialty(other) then return false end
        end
        return key
    end
    if row and learn.HasAnySpecialty and learn.HasAnySpecialty(row[1]) then return false end
    return key
end
RecipeBook.SpecialtyNeeded = SpecialtyNeeded

--- Recipes of one profession (or all), valued, for the Profit tab's
--- Recipes to learn view.
--
-- @param opts.profession  a profession's name, or nil for every one
-- @param opts.includeKnown  keep recipes the character playing knows
-- @param opts.search  part of the recipe's name
-- @param opts.order  "skill" for the skill each needs, lowest first (the
--   Level Up tab's order); otherwise the most profit first
-- @return rows { recipeID, record, name, profession, skill, outputItemID,
--   value fields..., learn, known, knownBy, needs (the specialty key it
--   needs while none is picked) }
function RecipeBook:List(opts)
    local job = self:BeginList(opts)
    for _, recipeID in ipairs(job.items) do self:ListOne(job, recipeID) end
    return self:FinishList(job)
end

--- The list in three steps, so a view can value its recipes over several
--- frames (Util.NewWorker): every row is one recipe valued, about 2,350
--- for All professions. The first show of Learn Next after a /reload did
--- all of it in one frame and stalled (a Discord report, 2026-12-04).
--
-- @return job, its `items` the recipe IDs to hand to ListOne in turn
function RecipeBook:BeginList(opts)
    opts = opts or {}
    local job = {
        opts = opts,
        needle = opts.search and opts.search ~= "" and opts.search:lower() or nil,
        items = {},
        rows = {},
        all = (self:GetAll()),
    }
    for recipeID, record in pairs(job.all) do
        if not opts.profession or record.profession == opts.profession then
            job.items[#job.items + 1] = recipeID
        end
    end
    return job
end

--- One recipe of a BeginList job: valued and kept when it belongs.
function RecipeBook:ListOne(job, recipeID)
    local record = job.all[recipeID]
    if not record then return end
    local opts, needle = job.opts, job.needle
    if needle and not (record.name or ""):lower():find(needle, 1, true) then return end

    local knownBy = self:WhoKnows(record)
    local known = self:KnowsIt(record, knownBy)

    local needs
    if not known then needs = SpecialtyNeeded(record) end
    if needs == false then return end
    -- Another specialty of this line: never learnable here.
    if not (opts.includeKnown or not known) then return end

    local value = self:Value(record)
    local learn = self:LearnFrom(record)

    local rows = job.rows
    rows[#rows + 1] = {
        recipeID = recipeID,
        record = record,
        name = record.name or L.Format("recipe %s", recipeID),
        profession = record.profession,
        skill = record.skill,
        outputItemID = record.outputItemID,
        cost = value.cost,
        back = value.back,
        backWay = value.backWay,
        returns = value.returns,
        auction = value.returns and value.returns.auction or nil,
        disenchant = value.returns and value.returns.disenchant or nil,
        profit = value.profit,
        price = value.price,
        priceHow = value.priceHow,
        payback = value.payback,
        learn = learn,
        known = known,
        knownBy = knownBy,
        needs = needs,
    }
end

--- The rows of a BeginList job, in the order asked.
function RecipeBook:FinishList(job)
    local rows = job.rows
    if job.opts.order == "skill" then
        -- A recipe whose skill is not known (one only a profession window
        -- has shown) goes after the rest.
        table.sort(rows, function(a, b)
            local sa, sb = a.skill or math.huge, b.skill or math.huge
            if sa ~= sb then return sa < sb end
            if (a.profit or -math.huge) ~= (b.profit or -math.huge) then
                return (a.profit or -math.huge) > (b.profit or -math.huge)
            end
            return a.name < b.name
        end)
        return rows
    end

    -- Most profit first; recipes that cannot be valued go last, by skill.
    table.sort(rows, function(a, b)
        if (a.profit ~= nil) ~= (b.profit ~= nil) then return a.profit ~= nil end
        if a.profit and b.profit and a.profit ~= b.profit then return a.profit > b.profit end
        if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) < (b.skill or 0) end
        return a.name < b.name
    end)

    return rows
end

--------------------------------------------------------------------------------
-- The tooltip
--------------------------------------------------------------------------------

function RecipeBook:TooltipEnabled()
    if not ns.Config then return true end
    return ns.Config:Get("showRecipeValueOnTooltips") ~= false
end

local function Money(copper)
    return Util.FormatMoney(copper, { short = true })
end

local WAY_NAMES = { vendor = L["vendor"], auction = L["auction"], disenchant = L["disenchant"] }

--- "Mira Ashvale (Tailoring 162)" for the alt who can learn a recipe now,
--- "Mira Ashvale at Tailoring 115 (has 98)" when none can yet; nil when no
--- alt the character playing can mail has the profession and lacks it.
function RecipeBook:CanLearnText(record)
    local alts = ns.AltLevelUp
    if not (alts and alts.CanLearn) then return nil end
    local best = alts:CanLearn(record)[1]
    if not best then return nil end
    if best.short then
        return L.Format("%s at %s %d (has %d)", best.name, best.profession, tonumber(record.skill) or 0, best.skill)
    end
    return L.Format("%s (%s %d)", best.name, best.profession, best.skill)
end

--- Lines for a recipe item's tooltip, in ItemTooltip's `{ label, value }`
--- shape. Nothing for an item that teaches no recipe the book knows.
function RecipeBook:TooltipLines(itemID)
    local lines = {}
    if not self:TooltipEnabled() then return lines end

    -- The tooltip on screen says what skill the recipe needs on Forever.
    self:LearnSkill(itemID)

    local record = self:ForItem(itemID)
    if not record then return lines end

    -- An unlearned recipe's item has usually never been in the bags, so the
    -- client has not loaded it. Asking now means the next hover can say
    -- what it sells and disenchants for.
    if record.outputItemID and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
        if not ItemInfo(record.outputItemID) then
            pcall(C_Item.RequestLoadItemDataByID, record.outputItemID)
        end
    end

    local needs = record.profession and record.skill and record.skill > 0
        and ("%s %d"):format(record.profession, record.skill) or record.profession
    -- What it makes, in that item's rarity colour.
    local taught = record.name or "?"
    if record.outputItemID and ns.Util and ns.Util.ColorItemName then
        taught = ns.Util.ColorItemName(record.outputItemID, taught)
    end
    lines[#lines + 1] = { L["Teaches"], taught .. (needs and ("  (" .. needs .. ")") or "") }

    local knownBy, mine = self:KnownByText(record)
    if knownBy then
        lines[#lines + 1] = { L["Known by"], knownBy, color = mine and "profit" or "text" }
    else
        lines[#lines + 1] = { L["Known by"], L["nobody on this account"], color = "warn" }
    end

    -- The alt who could learn it (2026-11-27): the one Butler's "Mail
    -- Recipes to Who Can Learn Them:" would mail it to.
    local canLearn = self:CanLearnText(record)
    if canLearn then lines[#lines + 1] = { L["Can Learn"], canLearn } end

    local value = self:Value(record, itemID)

    lines[#lines + 1] = { L["Cost to make"], self:CostText(value), not value.cost }

    if not record.outputItemID then
        lines[#lines + 1] = { L["Makes"], L["no item to sell"], true }
        return lines
    end

    if not ItemInfo(record.outputItemID) then
        lines[#lines + 1] = { L["Sells for"], L["loading, hover again"], true }
        return lines
    end

    local returns = value.returns or {}
    lines[#lines + 1] = { L["Sells for"], returns.auction and L.Format("%s after the cut", Money(returns.auction))
        or L["not scanned yet"], not returns.auction }
    if returns.disenchant then
        lines[#lines + 1] = { L["Disenchants for"], Money(returns.disenchant) }
    end
    if returns.vendor and value.backWay == "vendor" then
        lines[#lines + 1] = { L["Vendors for"], Money(returns.vendor) }
    end

    -- How well the item it makes sells (Logic/Demand.lua), so a player can
    -- tell before buying the recipe (asked 2026-11-12).
    if ns.Demand and ns.Demand.Get then
        local ok, reading = pcall(ns.Demand.Get, ns.Demand, record.outputItemID)
        if ok and reading then
            lines[#lines + 1] = { L["Demand"], ns.Demand:Label(reading), color = ns.Demand:Color(reading) }
        end
    end

    if value.profit then
        local text = Money(value.profit)
        -- Always name the way that won, the AH too, in its colour (asked
        -- 2026-11-12, so a player can see where the money comes from).
        local Profit = ns.Profit
        local word = value.backWay and Profit and Profit.WAY_LABELS and Profit.WAY_LABELS[value.backWay]
        if word then
            text = L.Format("%s  (by %s)", text, Profit.WayColored(value.backWay, word))
        elseif value.backWay then
            text = L.Format("%s  (by %s)", text, WAY_NAMES[value.backWay] or value.backWay)
        end
        lines[#lines + 1] = { L["Profit per craft"], text, color = value.profit >= 0 and "profit" or "loss" }

        if value.payback then
            lines[#lines + 1] = { L["Pays for itself"], value.payback == 1 and L["after 1 craft"]
                or L.Format("after %d crafts", value.payback), color = "profit" }
        elseif value.profit <= 0 then
            lines[#lines + 1] = { L["Pays for itself"], L["not at today's prices"], color = "warn" }
        end
    end

    return lines
end

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------

function RecipeBook:OnEnable()
    if C_Timer and C_Timer.After then
        C_Timer.After(RecipeBook.BUILD_AFTER, function() RecipeBook:BuildSoon() end)
    end
    ns.RegisterEvent(self, "PLAYER_ENTERING_WORLD", function() self:SweepSoon(15) end)
    ns.RegisterEvent(self, "AUCTION_HOUSE_CLOSED", function() self:SweepSoon(2) end)

    ns.RegisterCommand("recipes", L["list recipes you have not learned, with what each is worth"],
        function(input)
            input = (input or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if ns.ProfitTab and ns.ProfitTab.ShowRecipesToLearn then
                ns.ProfitTab.ShowRecipesToLearn(input ~= "" and input or nil)
            end
        end)
end
