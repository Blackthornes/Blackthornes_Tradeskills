-- The bank window's Take Materials button (UI/TakeMaterials.lua), in the
-- whole addon.
--
-- What must hold:
--   1. At a bank that holds what the queue needs, the button comes up over
--      the bank window; a click takes whole stacks, smallest first, only of
--      what is needed, and the button goes once they are in the bags.
--   2. With Blackthornes Butler loaded it never shows and never reads.
--   3. Nothing the queue needs in the bank, or nothing queued: no button.
--      One queued or taken off at the bank brings it up or puts it away.
--   4. Full bags: the run stops, the button says so, and it offers again
--      once a slot is free.
--   5. A bank shut mid-run moves nothing more, and nothing is ever used
--      with the bank shut, where the same call eats or wears the item.
--   6. Hidden in a fight; back after it.
--   7. Items bag -1 answers with, which the bank never shows, are left out.
--   8. A bank addon that keeps the game's window hidden still gets it.

local fullgame = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    if got == want then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-10s %s", label, tostring(got),
        got == want and "ok" or ("WRONG, wanted " .. tostring(want))))
end

-- Craft 40 takes one of item 1040, Craft 41 one of item 1041; the made-up
-- save carries 1001 to 1030, so neither is in the bags.
local RECIPE, CLOTH, THREAD = 50040, 1040, 1041
local OTHER = 1100

--- A game with `bank` = { [bag] = { [slot] = { itemID, count } } } and
--- `room` free bag slots.
local function NewGame(bank, opts)
    opts = opts or {}
    local db, items, slots = fullgame.Save()
    local game = fullgame.New({ db = db, items = items, slots = slots })
    local env = game.env
    game.bank, game.open, game.room, game.used, game.usedShut = bank, false, opts.room or 20, {}, 0

    env.Enum.BagIndex = { ReagentBag = 5, AccountBankTab_1 = 15 }
    for tab = 1, 6 do env.Enum.BagIndex["CharacterBankTab_" .. tab] = 5 + tab end
    env.BankFrame = game.Stub({ _shown = false, _parent = env.UIParent })
    if opts.butler then env.BlackthornesButler, env.BlackthornesButlerDB = {}, {} end

    local bags = env.C_Container
    local bagSlots, bagInfo = bags.GetContainerNumSlots, bags.GetContainerItemInfo
    local function IsBank(bag) return bag == -1 or bag >= 6 end
    bags.GetContainerNumSlots = function(bag)
        if IsBank(bag) then return game.bank[bag] and 48 or 0 end
        return bagSlots(bag)
    end
    bags.GetContainerItemInfo = function(bag, slot)
        if not IsBank(bag) then return bagInfo(bag, slot) end
        local held = game.open and game.bank[bag] and game.bank[bag][slot]
        return held and { itemID = held[1], stackCount = held[2], isLocked = held.locked } or nil
    end
    bags.GetContainerItemID = function(bag, slot)
        local held = bags.GetContainerItemInfo(bag, slot)
        return held and held.itemID
    end
    bags.GetContainerNumFreeSlots = function(bag) return bag == 0 and game.room or 0, 0 end
    -- The move lands a moment later, the slot locked until then, as in game.
    bags.UseContainerItem = function(bag, slot)
        if not game.open then game.usedShut = game.usedShut + 1 return end
        local held = game.bank[bag] and game.bank[bag][slot]
        if not held then return end
        game.used[#game.used + 1] = held[1] .. "x" .. held[2]
        if bag == -1 or game.room <= 0 then return end
        held.locked = true
        env.C_Timer.After(game.lag or 0.1, function()
            game.bank[bag][slot] = nil
            game.room = game.room - 1
            for index = 60, 100 do
                if not game.slots[index] then
                    game.slots[index] = { itemID = held[1], stackCount = held[2] }
                    break
                end
            end
            game:Fire("BAG_UPDATE", bag)
            game:Fire("BAG_UPDATE", 0)
            game:Fire("BAG_UPDATE_DELAYED")
        end)
    end

    game:Login()
    if not opts.empty then
        game:Do(function() game.ns.Queue:Add(RECIPE, 12) end)
        game:Frames(20, 0.05)
    end

    function game:Pass(seconds) self:Frames(math.floor(seconds * 20), 0.05) end
    function game:Open()
        self.open = true
        self:Fire("BANKFRAME_OPENED")
        if not opts.hidden then env.BankFrame:Show() end
        self:Pass(1)
    end
    function game:Shut()
        self.open = false
        self:Fire("BANKFRAME_CLOSED")
        env.BankFrame:Hide()
    end
    function game:Button() return self.ns.TakeMaterials.button end
    function game:Shown() local b = self:Button() return b ~= nil and b:IsShown() end
    function game:Words() return self:Button().first:GetText(), self:Button().second:GetText() end
    function game:Click()
        local button = self:Button()
        self:Do(function() button:GetScript("OnClick")(button) end)
    end
    function game:Clean()
        check("nothing used with the bank shut", self.usedShut, 0)
        check("no error on the way", #self.errors, 0)
        if self.errors[1] then print("  " .. tostring(self.errors[1])) end
        for _, line in ipairs(self.loadFailed) do print("  " .. line) end
    end
    return game
end

print("== 1. What the queue needs is in the bank")
do
    local game = NewGame({
        [6] = { [1] = { CLOTH, 20 }, [2] = { OTHER, 5 }, [3] = { CLOTH, 4 } },
        [7] = { [9] = { CLOTH, 6 }, [10] = { CLOTH, 20 } },
    })
    check("no button away from the bank", game:Shown(), false)
    game:Open()
    check("the button comes up", game:Shown(), true)
    local first, second = game:Words()
    check("saying what a click does", first, "Take Materials")
    check("and how many materials", second, "1 item")
    local hover = tostring(game:Button().tooltipText)
    check("the hover says what will move: whole stacks", hover:find("30x", 1, true) ~= nil, true)
    check("and nothing the queue doesn't need", hover:find("Thing 100", 1, true), nil)

    game:Click()
    check("it says it is busy", (game:Words()), "Taking")
    check("and can't be pressed twice", game:Button().disabled, true)
    game:Click()
    game:Pass(4)
    check("the smallest stacks went first, no more than needed",
        table.concat(game.used, " "), CLOTH .. "x4 " .. CLOTH .. "x6 " .. CLOTH .. "x20")
    check("the last stack stayed", game.bank[7][10] ~= nil, true)
    check("what the queue doesn't need stayed", game.bank[6][2] ~= nil, true)
    check("the button goes, its job done", game:Shown(), false)
    game:Shut()
    game:Pass(1)
    game:Clean()
end

print("== 2. With Butler loaded")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 20 } } }, { butler = true })
    local reads = 0
    local plan = game.ns.TakeMaterials.Plan
    game.ns.TakeMaterials.Plan = function(...) reads = reads + 1 return plan(...) end
    game:Open()
    check("the queue does want the cloth", game.ns.Butler:FromBank()[CLOTH], 12)
    check("no button", game:Shown(), false)
    check("and no work done for one", reads, 0)
    game:Clean()
end

print("== 3. Nothing to take, and the queue changing at the bank")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 20 }, [2] = { THREAD, 20 } } }, { empty = true })
    game:Open()
    check("nothing queued: no button", game:Shown(), false)
    game:Do(function() game.ns.Queue:Add(RECIPE, 2) end)
    game:Pass(1)
    check("one queued at the bank brings it up", game:Shown(), true)
    game:Do(function() game.ns.Queue:Add(RECIPE + 1, 2) end)
    game:Pass(1)
    check("two materials", select(2, game:Words()), "2 items")
    game:Do(function() game.ns.Queue:Clear() end)
    game:Pass(1)
    check("the queue cleared puts it away", game:Shown(), false)
    game:Shut()

    game.bank = { [6] = { [1] = { OTHER, 20 } } }
    game:Do(function() game.ns.Queue:Add(RECIPE, 2) end)
    game:Open()
    check("a bank without the material: no button", game:Shown(), false)
    game:Clean()
end

print("== 4. Full bags")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 4 }, [2] = { CLOTH, 20 } } }, { room = 1 })
    game:Open()
    game:Click()
    game:Pass(4)
    check("the first stack fit, the second was tried once", table.concat(game.used, " "),
        CLOTH .. "x4 " .. CLOTH .. "x20")
    check("the button stays", game:Shown(), true)
    local first, second = game:Words()
    check("still offering", first, "Take Materials")
    check("and says why it stopped", second, "No room in your bags")

    -- Free slots the stack can't use (a reagent bag's) are no room for it.
    game.env.C_Container.GetContainerNumFreeSlots = function(bag) return bag == 0 and game.room + 7 or 0, 0 end
    game:Click()
    game:Pass(4)
    check("slots it can't use don't count as room", select(2, game:Words()), "No room in your bags")
    game.room = 3
    game:Fire("BAG_UPDATE", 0)
    game:Fire("BAG_UPDATE_DELAYED")
    game:Pass(3)
    check("a free slot brings the count back", select(2, game:Words()), "1 item")
    game:Click()
    game:Pass(4)
    check("and the rest comes out", game.bank[6][2], nil)
    check("the button goes", game:Shown(), false)
    game:Clean()
end

print("== 5. The bank shut mid-run")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 1 }, [2] = { CLOTH, 2 }, [3] = { CLOTH, 20 } } })
    game:Open()
    game:Click()
    game:Shut()
    check("the button goes with it", game:Shown(), false)
    game:Pass(3)
    check("only the stack already on its way was used", #game.used, 1)
    game:Click()
    game:Pass(1)
    check("a click left over does nothing", #game.used, 1)

    -- The close never heard: the bank window gone is enough.
    game:Open()
    check("open again, it offers the rest", game:Shown(), true)
    game.open = false
    game.env.BankFrame:Hide()
    game:Click()
    game:Pass(1)
    check("a bank window gone counts as shut", #game.used, 1)
    game:Clean()
end

print("== 6. In a fight")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 20 } } })
    game:Open()
    game.env.InCombatLockdown = function() return true end
    game:Fire("PLAYER_REGEN_DISABLED")
    check("hidden", game:Shown(), false)
    game:Click()
    check("nothing taken", #game.used, 0)
    game.env.InCombatLockdown = function() return false end
    game:Fire("PLAYER_REGEN_ENABLED")
    game:Pass(1)
    check("back after it", game:Shown(), true)
    game:Clean()
end

print("== 7. Items the bank never shows")
do
    local game = NewGame({ [-1] = { [1] = { CLOTH, 20 } }, [6] = {} })
    game:Open()
    check("bag -1 is not the bank: no button", game:Shown(), false)
    game:Clean()
end

print("== 8. The game's bank window kept hidden by a bank addon")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 20 } } }, { hidden = true })
    game:Open()
    check("the button still comes up", game:Shown(), true)
    game:Click()
    game:Pass(3)
    check("and takes the cloth", game.bank[6][1], nil)
    game:Shut()
    check("gone with the bank", game:Shown(), false)
    game:Clean()
end

print("== 9. Take Materials Button off")
do
    local game = NewGame({ [6] = { [1] = { CLOTH, 20 } } })
    game.ns.Config:Set("takeMaterialsButton", false)
    game:Open()
    check("no button", game:Shown(), false)
    game.ns.Config:Set("takeMaterialsButton", true)
    game.ns.TakeMaterials:Update()
    check("turned on at the bank, it comes up", game:Shown(), true)
    game.ns.Config:Set("takeMaterialsButton", false)
    game.ns.TakeMaterials:Update()
    check("turned off at the bank, it goes", game:Shown(), false)
    game:Clean()
end

print(string.format("%d passed, %d failed", passed, failed))
assert(failed == 0, failed .. " failed")
