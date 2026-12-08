-- Keep on Hand (a player asked on Discord, the owner said build it,
-- 2026-12-05), outside WoW, with the real Queue, Characters, QueueActions
-- and KeepOnHand.
--
-- What must hold:
--   1. Held is bags, bank and mail on every character on this realm and
--      side, plus crafts already queued; short, the rest is queued once.
--   2. A character on another realm or the other side never counts.
--   3. A craft that makes 2 queues enough crafts to cover the shortfall.
--   4. No number, or a GUID the client won't read, queues nothing.
--   5. It never takes a queue row off.
--   6. Queued rows show Keep, and the Sell list holds back what the keep
--      still needs from this character's bags, and no more.
--   7. The chat line follows "Crafts in Chat:".
--   8. Nothing is queued when no character in reach can make the item.
--   9. Butler (KeepOnHand:Here) and mail to another character
--      (KeepHere:Kept) hold the same copies.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end
ns.Util = { HasFunction = function() return false end,
    GetItemName = function(id) return ({ [1000] = "Spinning Wheel", [2000] = "Bolt" })[id] or ("item " .. id) end,
    GetVendorSellPrice = function() return 0 end }

time = time or os.time
local saved = { GetTime = GetTime, C_Timer = C_Timer, UnitGUID = UnitGUID, UnitCastingInfo = UnitCastingInfo,
    GetItemInfo = GetItemInfo, C_Item = C_Item }
GetTime = function() return 100 end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end,
    NewTicker = function() return { Cancel = function() end } end }
local guid = "Player-1-0000AAAA"
UnitGUID = function() return guid end
UnitCastingInfo = function() return nil end
C_Item = nil
GetItemInfo = function(id) return "x", "[" .. ns.Util.GetItemName(id) .. "]" end
local function settle()
    for _ = 1, 10 do
        if #timers == 0 then return end
        local run = timers
        timers = {}
        for _, fn in ipairs(run) do fn() end
    end
end

local settings = {}
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetCharacterKey = function() return "Player-1-0000AAAA" end,
}

local recipes = {
    [100] = { recipeID = 100, outputItemID = 1000, quantityMin = 1, name = "Spinning Wheel" },
    [200] = { recipeID = 200, outputItemID = 2000, quantityMin = 2, name = "Bolt" },
}
ns.Recipes = {
    GetAny = function(_, id) return recipes[id] end,
    GetAll = function() return recipes end,
    GetAccountWideOutputs = function() return {} end,
    GetDisplayLink = function(_, id) return "recipe" .. tostring(id) end,
}

local bags, bank, mail = {}, {}, {}
ns.Inventory = {
    GetBagCount = function(_, id) return bags[id] or 0 end,
    GetBankCount = function(_, id) return bank[id] or 0 end,
    GetMailCount = function(_, id) return mail[id] or 0 end,
    GetOwnedCount = function(_, id) return (bags[id] or 0) + (bank[id] or 0) + (mail[id] or 0) end,
}
ns.Cost = { GetCraftCost = function() return nil end, FindRecipeForItem = function() return nil end }
ns.Profit = { Analyse = function() return nil end }

ns.db = {
    queue = {},
    keepOnHand = {},
    characters = {
        ["Player-1-0000AAAA"] = { realm = "Realm 7", faction = "Horde" },
        ["Player-1-0000BBBB"] = { realm = "Realm 7", faction = "Horde",
            inventory = { [1000] = 1 }, bank = {}, mail = {} },
        ["Player-1-0000CCCC"] = { realm = "Realm 7", faction = "Alliance",
            inventory = { [1000] = 5 }, bank = {}, mail = {} },
        ["Player-2-0000DDDD"] = { realm = "Other Realm", faction = "Horde",
            inventory = { [1000] = 5 }, bank = {}, mail = {} },
    },
}

assert(loadfile(lfs_cwd .. "/Core/Characters.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/QueueActions.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepOnHand.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/KeepHere.lua"))("Blackthornes_TS", ns)

local Queue, Keep, Actions = ns.Queue, ns.KeepOnHand, ns.QueueActions

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function quantity(id)
    local _, entry = Queue:Find(id)
    return entry and entry.quantity or 0
end

print("\nkeep on hand")

-- 4. No number: nothing.
bags[1000] = 0
check("no number: nothing queued", Keep:Check(nil) == 0 and #ns.db.queue == 0)

-- 1, 2. Keep 3: 1 here in mail, 1 on an alt on this realm and side. The
-- Alliance alt and the other realm's alt hold 5 each and never count.
mail[1000] = 1
Keep:Set(1000, 3)
check("have counts bags, bank, mail and alts in reach", Keep:Have(1000) == 2)
check("short by one", Keep:Short(1000) == 1)
settle()
check("the shortfall is queued", quantity(100) == 1)
check("chat line names the item and the keep",
    printed[#printed] == "queued 1 [Spinning Wheel] to keep 3 on hand.")
local _, entry = Queue:Find(100)
check("the row is marked Keep on Hand", entry.keepOnHand == true and entry.action == "keep")

-- Already queued counts: a second look queues nothing more.
local lines = #printed
Keep:HoldingsChanged({ [1000] = true })
settle()
check("queued counts as held: nothing more", quantity(100) == 1 and #printed == lines)

-- One used up: one more.
mail[1000] = 0
Keep:HoldingsChanged({ [1000] = true })
settle()
check("one used up: one more queued", quantity(100) == 2)

-- An item that did not move is not looked at.
mail[1000] = nil
bags[1000] = 0
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 0
Keep:HoldingsChanged({ [9999] = true })
settle()
check("other items moving looks at nothing", quantity(100) == 2)

-- 5. Never takes a row off: holding more than kept leaves the row.
bags[1000] = 10
Keep:Check(nil)
check("holding more never takes the row off", quantity(100) == 2)
bags[1000] = 0
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 1

-- 3. A craft that makes 2: short 5 needs 3 crafts.
Keep:Set(2000, 5)
settle()
check("makes 2: short 5 queues 3 crafts", quantity(200) == 3)
check("chat counts items", printed[#printed] == "queued 6 [Bolt] to keep 5 on hand.")

-- 4. A GUID the client won't read: nothing.
ns.db.queue = {}
guid = nil
check("unreadable GUID: nothing queued", Keep:Check(nil) == 0 and #ns.db.queue == 0)
guid = "Player-1-0000AAAA"

-- 7. Crafts in Chat off: queued without a line.
settings.craftChat = false
lines = #printed
Keep:Check({ [1000] = true })
check("chat off: queued, no line", quantity(100) == 2 and #printed == lines)
settings.craftChat = nil

-- Taking the number off.
Keep:Set(1000, 0)
check("0 takes the item off", Keep:Get(1000) == nil and #Keep:List() == 1)
Keep:Set(2000, nil)
check("empty takes the item off", Keep:Get(2000) == nil and #Keep:List() == 0)

-- 6. The queue button, and the Sell list.
ns.db.queue = {}
Keep:Set(1000, 3)
settle()
_, entry = Queue:Find(100)
check("a Keep on Hand row shows Keep", (Actions:Get(entry)) == "keep" and Actions.SHORT.keep == "Keep")
local choices = select(3, Actions:Get(entry))
check("Keep comes first, the sale ways after", choices[1] == "keep" and choices[2] == "auction")
Queue:Add(100, 1)
check("more queued by hand joins the Keep row", quantity(100) == 3 and (Actions:Get(entry)) == "keep")
local other = { recipeID = 200, quantity = 1 }
check("a row queued by hand stays AH", (Actions:Get(other)) == "auction")

-- Keep 3; this character carries 4, an alt holds 1: hold 2 of the 4.
bags[1000] = 4
check("sell list holds what the keep needs from here", (Keep:HoldHere(1000, 4)) == 2)
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 3
check("alts hold enough: nothing held", (Keep:HoldHere(1000, 4)) == 0)
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 0
check("never holds more than it would list", (Keep:HoldHere(1000, 2)) == 2)
check("no number: nothing held", (Keep:HoldHere(2000, 4)) == 0)

-- 9. Butler and mail to another character hold the same copies
-- (2026-12-08: a player's kept items were mailed off by Butler). Keep 3,
-- 3 carried, none elsewhere: all 3 held; 1 in the bank counts.
bags[1000] = 3
check("Butler's number: every bag copy the keep needs", (Keep:Here(1000)) == 3, Keep:Here(1000))
bank[1000] = 1
check("a copy in the bank counts toward the keep", (Keep:Here(1000)) == 2)
check("kept here in all: bags and bank", Keep:KeptHere(1000) == 3)
check("mail for a craft leaves the kept copies", select(2, ns.KeepHere:Spare(1000, 3, 1, 0)) == 0
    and (ns.KeepHere:Spare(1000, 3, 1, 0)) == 1)
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 3
check("alts hold enough: Butler holds nothing", (Keep:Here(1000)) == 0 and Keep:KeptHere(1000) == 0)
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 0
check("no number: nil for Butler", Keep:Here(2000) == nil and Keep:KeptHere(2000) == 0)
guid = nil
check("who is playing unknown: the whole keep", (Keep:Here(1000)) == 3 and Keep:KeptHere(1000) == 3)
guid = "Player-1-0000AAAA"
bags[1000], bank[1000] = 4, 0

-- 8. Only a maker in reach (2026-12-06). The one playing knows no recipe
-- for it. A crafter on the other side, or on another realm, queues nothing;
-- one on this realm and side does.
ns.db.queue = {}
bags[1000] = 0
ns.db.characters["Player-1-0000BBBB"].inventory[1000] = 0
ns.Recipes.GetAll = function() return {} end
ns.Recipes.GetAccountWideOutputs = function()
    local all = {}
    for _, record in pairs(ns.db.characters) do
        for _, recipe in pairs(record.recipes or {}) do all[#all + 1] = recipe end
    end
    return all
end
ns.db.characters["Player-1-0000CCCC"].recipes = { [100] = recipes[100] }
ns.db.characters["Player-2-0000DDDD"].recipes = { [100] = recipes[100] }
lines = #printed
Keep:Set(1000, 3)
settle()
check("crafter on the other side or realm: nothing queued", #ns.db.queue == 0 and Keep:Check(nil) == 0)
check("and no chat line", #printed == lines)
ns.db.characters["Player-1-0000BBBB"].recipes = { [100] = recipes[100] }
check("a crafter in reach: queued", Keep:Check(nil) == 3 and quantity(100) == 3)
ns.Recipes.GetAll = function() return recipes end

-- The Settings switch (2026-12-06): off queues nothing and holds nothing.
check("on unless set", Keep:Enabled() == true)
settings.keepOnHandOn = false
check("switched off", Keep:Enabled() == false)
Queue:Clear()
check("off: Check queues nothing", Keep:Check(nil) == 0 and #ns.db.queue == 0)
check("off: Sell list holds nothing", Keep:HoldHere(1000, 5) == 0)
check("off: Butler holds nothing", Keep:Here(1000) == nil and Keep:KeptHere(1000) == 0)
settings.keepOnHandOn = true
check("on again: queues again", Keep:Check(nil) > 0)

-- 10. A new number tells an open Butler window to judge again (Butler's
-- bank-aware hold, 2026-12-08): before, it caught up only on the next bag
-- change or when opened again.
settle()
local told = 0
_G.BlackthornesButler = { Verdicts = { Changed = function() told = told + 1 end } }
-- Held and queued already cover it, so nothing new is queued.
Keep:Set(1000, 1)
settle()
check("covered: nothing queued for it", Keep:Short(1000) == 0)
told = 0
Keep:Set(1000, 2)
settle()
check("a new number tells Butler", told == 1)
Keep:Set(1000, 2)
settle()
check("the same number again tells nothing", told == 1)
Keep:Set(1000, 0)
settle()
check("taking it off tells Butler", told == 2)
Keep:Set(1000, 0)
settle()
check("nothing to take off tells nothing", told == 2)
_G.BlackthornesButler = nil

for _, key in ipairs({ "GetTime", "C_Timer", "UnitGUID", "UnitCastingInfo", "GetItemInfo", "C_Item" }) do
    _G[key] = saved[key]
end
print(("keeponhand: %d checks passed"):format(checks))
