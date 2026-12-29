-- The tools a queued craft needs come out of the bank with its materials
-- (a player's request, 2026-12-29: the blacksmith hammer stayed behind).
--
-- What must hold:
--   1. The tool is in the bank and nowhere else: FromBank wants one, and
--      Take Materials takes it. Then it wants none, and Advise needs it.
--   2. The tool is in the bags already: none is taken, though the bank has
--      another.
--   3. Worn: none is taken.
--   4. Another item that does the same job, in the bags or worn: none is
--      taken. One that does a lower job doesn't count.
--   5. Two tools for one craft: only the one that is missing. One item in
--      the bank that does both jobs comes alone.
--   6. Another character's craft, or no craft, takes and keeps nothing.
--   7. A tool the queue uses is not spared for another character's mail.
--   8. The shipped data names real tools for real recipes.

local fullgame = dofile(lfs_cwd .. "/tools/fullgame.lua")
local check = Suite.Same

local RECIPE, CLOTH = 50040, 1040
local HAMMER, MITHRIL, KNIFE, SPANNER, ADJUSTOR = 5956, 285280, 260811, 6219, 10498
local COPPER, SILVER, GOLDEN, FLINT = 6218, 6339, 11130, 4471

--- A game with one craft queued. `opts`: bank and bags { itemID, ... }, worn
--- (an item ID), tools (the needs of the queued recipe), rod (its mask).
local function NewGame(opts)
    local db, items, slots = fullgame.Save()
    local game = fullgame.New({ db = db, items = items, slots = slots })
    local env = game.env
    game.bank, game.open = {}, false
    for index, itemID in ipairs(opts.bank or {}) do game.bank[index] = { itemID, 1 } end
    for index, itemID in ipairs(opts.bags or {}) do game.slots[50 + index] = { itemID = itemID, stackCount = 1 } end
    game.worn = opts.worn
    env.GetInventoryItemID = function(_, slot) return slot == 16 and game.worn or nil end

    env.Enum.BagIndex = { ReagentBag = 5, AccountBankTab_1 = 15 }
    for tab = 1, 6 do env.Enum.BagIndex["CharacterBankTab_" .. tab] = 5 + tab end
    env.BankFrame = game.Stub({ _shown = false, _parent = env.UIParent })

    local bags = env.C_Container
    local bagSlots, bagInfo = bags.GetContainerNumSlots, bags.GetContainerItemInfo
    bags.GetContainerNumSlots = function(bag)
        if bag < 6 then return bagSlots(bag) end
        return bag == 6 and 48 or 0
    end
    bags.GetContainerItemInfo = function(bag, slot)
        if bag < 6 then return bagInfo(bag, slot) end
        local held = game.open and bag == 6 and game.bank[slot]
        return held and { itemID = held[1], stackCount = held[2] } or nil
    end
    bags.GetContainerNumFreeSlots = function(bag) return bag == 0 and 20 or 0, 0 end
    game.used = {}
    bags.UseContainerItem = function(bag, slot)
        local held = game.open and bag == 6 and game.bank[slot]
        if not held then return end
        game.used[#game.used + 1] = held[1]
        game.bank[slot] = nil
        for index = 60, 100 do
            if not game.slots[index] then
                game.slots[index] = { itemID = held[1], stackCount = held[2] }
                break
            end
        end
        game:Fire("BAG_UPDATE", 6)
        game:Fire("BAG_UPDATE", 0)
        game:Fire("BAG_UPDATE_DELAYED")
    end

    game:Login()
    local ns = game.ns
    local book = ns.RECIPE_BOOK
    if opts.tools then
        book.TOOL_NEEDS[#book.TOOL_NEEDS + 1] = opts.tools
        book.TOOLS[RECIPE] = #book.TOOL_NEEDS
    end
    book.RODS[RECIPE] = opts.rod
    if not opts.empty then game:Do(function() ns.Queue:Add(RECIPE, 1) end) end
    game:Frames(20, 0.05)
    game.open = true
    game:Fire("BANKFRAME_OPENED")
    env.BankFrame:Show()
    game:Frames(20, 0.05)

    --- What the bank should give, as "5956x1 6219x1".
    function game:Wants()
        local list = {}
        for itemID, count in pairs(ns.Butler:FromBank() or { [0] = 0 }) do
            list[#list + 1] = itemID .. "x" .. count
        end
        table.sort(list)
        return table.concat(list, " ")
    end
    function game:Need(itemID)
        ns.Butler:Forget()
        return (ns.Butler:Advise(itemID) or {}).need
    end
    function game:Clean()
        check("no error on the way", #self.errors, 0)
        if self.errors[1] then print("  " .. tostring(self.errors[1])) end
    end
    return game
end

local SMITH = { { 24, 4 } }
local ENGINEER = { { 24, 1 }, { 24, 2 } }

print("== 1. The hammer is in the bank")
do
    local game = NewGame({ bank = { HAMMER, HAMMER, CLOTH }, tools = SMITH })
    check("one hammer and the material", game:Wants(), CLOTH .. "x1 " .. HAMMER .. "x1")
    local button = game.ns.TakeMaterials.button
    check("Take Materials shows", button ~= nil and button:IsShown(), true)
    game:Do(function() button:GetScript("OnClick")(button) end)
    game:Frames(80, 0.05)
    table.sort(game.used)
    check("it took one of each", table.concat(game.used, " "), CLOTH .. " " .. HAMMER)
    check("nothing more is wanted", game:Wants(), "")
    check("the hammer is needed here", game:Need(HAMMER), 1)
    check("the button is gone", button:IsShown(), false)
    game:Do(function() game.ns.Queue:Clear() end)
    game:Frames(20, 0.05)
    check("the queue done: not needed any more", game:Need(HAMMER), nil)
    game:Clean()
end

print("== 2. A hammer in the bags already")
do
    local game = NewGame({ bank = { HAMMER }, bags = { HAMMER }, tools = SMITH })
    check("none is taken", game:Wants(), "")
    check("the one in the bags is needed", game:Need(HAMMER), 1)
    game:Clean()
end

print("== 3. The hammer is worn")
do
    local game = NewGame({ bank = { HAMMER }, worn = HAMMER, tools = SMITH })
    check("none is taken", game:Wants(), "")
    game:Clean()
end

print("== 4. A different tool that does the same job")
do
    local game = NewGame({ bank = { HAMMER }, bags = { MITHRIL }, tools = SMITH })
    check("a better hammer in the bags", game:Wants(), "")
    check("it is the one needed", game:Need(MITHRIL), 1)
    game:Clean()
    game = NewGame({ bank = { HAMMER }, worn = MITHRIL, tools = SMITH })
    check("a better hammer worn", game:Wants(), "")
    game = NewGame({ bank = { HAMMER, SPANNER, ADJUSTOR }, bags = { KNIFE }, tools = ENGINEER })
    check("an army knife does it all", game:Wants(), "")
    game = NewGame({ bank = { COPPER }, bags = { GOLDEN }, rod = 1 })
    check("a better rod in the bags", game:Wants(), "")
    game = NewGame({ bank = { GOLDEN }, bags = { COPPER }, rod = 3 })
    check("a lower rod doesn't do", game:Wants(), GOLDEN .. "x1")
    game = NewGame({ bank = { COPPER, SILVER }, rod = 3 })
    check("the rod that does comes, not the lower one", game:Wants(), SILVER .. "x1")
    game = NewGame({ bank = { FLINT }, bags = { KNIFE }, tools = { { 0, FLINT } } })
    check("a craft that asks for one item takes that item", game:Wants(), FLINT .. "x1")
    game:Clean()
end

print("== 4b. Two in the bags that do the same job: the better one is kept")
do
    local game = NewGame({ bags = { COPPER, GOLDEN }, rod = 1 })
    check("the better rod is the one needed", game:Need(GOLDEN), 1)
    check("the copper one is free to go", game:Need(COPPER), nil)
    game:Clean()
    game = NewGame({ bank = { HAMMER, MITHRIL }, tools = SMITH })
    check("out of the bank, the plain one will do", game:Wants(), HAMMER .. "x1")
end

print("== 5. Two tools for one craft")
do
    local game = NewGame({ bank = { SPANNER, ADJUSTOR }, tools = ENGINEER })
    check("both come", game:Wants(), ADJUSTOR .. "x1 " .. SPANNER .. "x1")
    game = NewGame({ bank = { SPANNER, ADJUSTOR }, bags = { SPANNER }, tools = ENGINEER })
    check("only the missing one", game:Wants(), ADJUSTOR .. "x1")
    game = NewGame({ bank = { SPANNER, ADJUSTOR, KNIFE }, tools = ENGINEER })
    check("one that does both comes alone", game:Wants(), KNIFE .. "x1")
    game:Clean()
end

print("== 6. No craft of this character's")
do
    local game = NewGame({ bank = { HAMMER }, bags = { SPANNER }, tools = SMITH, empty = true })
    check("nothing queued takes nothing", game:Wants(), "")
    game:Do(function() game.ns.Queue:Add(RECIPE, 1) end)
    game.ns.Queue.GetCrafter = function() return "Player-1-ANOTHER" end
    check("another character's craft takes nothing", game:Wants(), "")
    check("and keeps nothing", game:Need(SPANNER), nil)
    game:Clean()
end

print("== 7. Never spared for another character's mail")
do
    local game = NewGame({ bags = { COPPER }, rod = 1 })
    local ns, ALT = game.ns, "Player-1-ALT"
    local me = ns.Config:GetCharacterKey()
    ns.QueueMail.GetPlan = function() return { [me] = {}, [ALT] = { [COPPER] = 1 } }, {} end
    ns.Queue.CanMail = function() return true end
    ns.Queue.HeldBy = function() return 0 end
    check("the only rod stays", #ns.QueueMail:GetDeliveries(), 0)
    ns.RECIPE_BOOK.RODS[RECIPE] = nil
    check("with no craft that uses it, it goes", #ns.QueueMail:GetDeliveries(), 1)
    game:Clean()
end

print("== 8. The shipped data")
do
    local book = NewGame({ empty = true }).ns.RECIPE_BOOK
    local function Needs(recipeID)
        local parts = {}
        for _, need in ipairs(book.TOOL_NEEDS[book.TOOLS[recipeID]] or {}) do
            parts[#parts + 1] = need[1] .. ":" .. need[2]
        end
        return table.concat(parts, " ")
    end
    check("Copper Bracers: a hammer", Needs(2663), "24:4")
    check("Bloodvine Lens: spanner and micro-adjustor", Needs(24357), "24:1 24:2")
    check("a tailor's bolt: none", Needs(2963), "")
    check("the hammer does a hammer's job", book.TOOL_ITEMS[HAMMER][2], 4)
end

