-- Queue row actions, marks, Disenchant next and Sell marked, outside WoW
-- (a player's request, 2026-10-07).
--
-- What must hold:
--   1. A row starts on whichever way pays most (the Profit tab's Best), a
--      click steps through what is open to the item, and a right-click goes
--      back to the best. Disenchant is offered only for an item that can be
--      disenchanted by one of your characters.
--   2. Only what the queue makes on DE or Vendor is marked, and a mark never
--      grows past what is carried: an item that leaves the bags takes its
--      mark with it, and a copy picked up later is not marked.
--   3. Nothing blue or better is offered, nor a locked slot, nor a stack
--      bigger than what the queue made of that item.
--   4. Sell marked sells through "/use bag slot", never the template's
--      "item" type (which equips gear), only with the vendor open, and no
--      more than 12 a visit.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local events = {}
ns.RegisterEvent = function(_, event, fn) events[event] = fn end

local saved = {
    CreateFrame = CreateFrame, C_Container = C_Container, C_Item = C_Item,
    InCombatLockdown = InCombatLockdown, UIParent = UIParent, GetTime = GetTime,
    C_Timer = C_Timer, MerchantFrame = MerchantFrame, GameTooltip = GameTooltip,
    GetMoney = GetMoney,
}

local function Frame()
    local frame = { attributes = {}, scripts = {}, shown = false }
    function frame:SetAttribute(key, value) self.attributes[key] = value end
    function frame:GetAttribute(key) return self.attributes[key] end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:SetText(text) self.text = text end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

CreateFrame = function() return Frame() end
UIParent = Frame()
GameTooltip = Frame()
MerchantFrame = Frame()
MerchantFrame:Show()
GetTime = function() return 100 end
C_Timer = { After = function(_, fn) fn() end }

-- Bags: bag 0. Each slot { id, count, locked }.
local bags = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
    GetContainerItemID = function(bag, slot)
        local item = bag == 0 and bags[slot]
        return item and item.id or nil
    end,
    GetContainerItemInfo = function(bag, slot)
        local item = bag == 0 and bags[slot]
        if not item then return nil end
        return { itemID = item.id, stackCount = item.count or 1, isLocked = item.locked == true,
            quality = item.quality }
    end,
}

-- 2001 bracers (green), 2002 cloak (blue), 2003 potion (white, stacks).
local qualities = { [2001] = 2, [2002] = 3, [2003] = 1 }
C_Item = { GetItemQualityByID = function(itemID) return qualities[itemID] end }

local combat = false
InCombatLockdown = function() return combat end

local function Held(itemID)
    local total = 0
    for _, item in pairs(bags) do
        if item.id == itemID then total = total + (item.count or 1) end
    end
    return total
end

ns.Util = {
    HasFunction = function(path)
        local value = _G
        for part in path:gmatch("[^.]+") do
            value = type(value) == "table" and value[part] or nil
        end
        return type(value) == "function"
    end,
    GetItemLabel = function(itemID) return "[item" .. itemID .. "]" end,
    Uncolored = function(text) return text end,
    GetVendorSellPrice = function() return 10 end,
    FormatMoney = function(value) return tostring(value) end,
}
ns.Inventory = {
    GetCarriedBags = function() return { 0 } end,
    GetBagCount = function(_, itemID) return Held(itemID) end,
}
ns.Config = {
    GetCharacterKey = function() return "Ana-Realm" end,
    Get = function(_, key) return ns.settings[key] end,
}
ns.settings = {}
ns.db = {}

-- Recipes 1 (bracers), 2 (cloak), 3 (potion), 4 (an enchant).
local recipes = {
    [1] = { outputItemID = 2001 }, [2] = { outputItemID = 2002 },
    [3] = { outputItemID = 2003 }, [4] = {},
}
ns.Recipes = { GetAny = function(_, recipeID) return recipes[recipeID] end }

local analyses = {}
ns.Profit = { Analyse = function(_, recipeID) return analyses[recipeID] end }
ns.Disenchant = { IsDisenchantable = function(_, itemID) return itemID == 2001 or itemID == 2002 end }

local notified = 0
ns.Queue = { Notify = function() notified = notified + 1 end }

ns.Theme = {
    Fill = function() return Frame() end, Border = function() end,
    CreateLabel = function() return Frame() end, Unpack = function() return 1, 1, 1 end,
    TextWidth = function() return 100 end, SetBorderColor = function() end,
}
ns.Plaque = { Create = function()
    local plaque = Frame()
    plaque.SetIcon, plaque.SetLines, plaque.SetGlowing = function() end, function() end, function() end
    return plaque
end }
ns.Vendor = { isMerchantOpen = true }

assert(loadfile(lfs_cwd .. "/Logic/QueueActions.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/SellMarked.lua"))("Blackthornes_TS", ns)
local QA, SellMarked = ns.QueueActions, ns.SellMarked
QA:OnEnable()
SellMarked:OnEnable()

local check = Suite.Check

print("\nthe row's action")

analyses[1] = { via = "disenchant", ways = {
    auction = { profit = 50 }, vendor = { profit = 5 }, disenchant = { profit = 80, canDisenchant = true } } }
local bracers = { recipeID = 1, quantity = 3 }

local action, chosen, choices = QA:Get(bracers)
check("starts on whichever pays most", action == "disenchant" and chosen == false)
check("offers all three for a disenchantable item a vendor buys", #choices == 3)

check("a click steps to the next way", QA:Cycle(bracers) == "vendor" and bracers.action == "vendor")
check("and round to the first", QA:Cycle(bracers) == "auction")
QA:Set(bracers, nil)
check("a right-click goes back to the best", QA:Get(bracers) == "disenchant" and bracers.action == nil)

analyses[1].ways.disenchant.canDisenchant = false
analyses[1].via = "auction"
local _, _, noDE = QA:Get(bracers)
check("no disenchant when none of your characters can", #noDE == 2 and noDE[2] == "vendor")
analyses[1].ways.disenchant.canDisenchant = true
analyses[1].via = "disenchant"

bracers.action = "disenchant"
analyses[1].ways.disenchant.canDisenchant = false
check("a picked way that is no longer open falls back", QA:Get(bracers) ~= "disenchant")
analyses[1].ways.disenchant.canDisenchant = true

check("a sub-craft gets no action", QA:Get({ recipeID = 1, quantity = 1, isDependency = true }) == nil)
check("an enchant gets no action", QA:Get({ recipeID = 4, quantity = 1 }) == nil)

print("\nmarks")

bags[1] = { id = 2001 }
bags[2] = { id = 2001 }
QA:NoteMade(bracers, 2001, 2)
local marks = ns.db.queueMarks["Ana-Realm"]
check("made items are marked with the row's action", marks[2001].action == "disenchant" and marks[2001].count == 2)

analyses[3] = { via = "auction", ways = { auction = { profit = 9 }, vendor = { profit = 1 } } }
QA:NoteMade({ recipeID = 3, quantity = 5 }, 2003, 5)
check("an auction house craft is not marked", marks[2003] == nil)

-- At the first login the bags have not been reported yet and read as
-- empty; settling then dropped every mark. A reload settles as before.
do
    local before = {}
    for id, mark in pairs(marks) do before[id] = mark.count end
    local carried = bags
    bags = {}
    events.PLAYER_ENTERING_WORLD(nil, "PLAYER_ENTERING_WORLD", true, false)
    check("the first login's empty bags take no mark", marks[2001] ~= nil and marks[2001].count == before[2001])
    bags = carried
    events.PLAYER_ENTERING_WORLD(nil, "PLAYER_ENTERING_WORLD", false, true)
    check("a reload settles against the bags", marks[2001].count == 2)
end

-- A looted bracer joins the two crafted ones: still only two marked.
bags[3] = { id = 2001 }
QA:Settle()
check("a mark never grows with the bags", marks[2001].count == 2)

bags[1] = nil
QA:Settle()
check("an item leaving the bags takes its mark", marks[2001].count == 2)
bags[2] = nil
QA:Settle()
check("down to what is carried", marks[2001].count == 1)
bags[3] = nil
QA:Settle()
check("and gone when none are left", marks[2001] == nil)

print("\nwhat the buttons may touch")

bags[1] = { id = 2001 }
bags[2] = { id = 2001, locked = true }
bags[3] = { id = 2001 }
QA:NoteMade(bracers, 2001, 2)

local itemID, bag, slot, total = QA:Next("disenchant")
check("the next disenchant is the first slot", itemID == 2001 and bag == 0 and slot == 1 and total == 2)

local slots = QA:Slots("disenchant")
check("a locked slot is skipped, and no more than are marked",
    #slots == 2 and slots[1].slot == 1 and slots[2].slot == 3)

bags[4] = { id = 2002 }
analyses[2] = { via = "disenchant", ways = { disenchant = { profit = 90, canDisenchant = true } } }
QA:NoteMade({ recipeID = 2, quantity = 1 }, 2002, 1)
local list = QA:List("disenchant")
check("a blue item is never offered", #list == 1 and list[1].itemID == 2001)

qualities[2001] = nil
check("nor one whose quality the client has not said", QA:Next("disenchant") == nil)
qualities[2001] = 2

-- A stack of 20 potions, 3 of them made on Vendor.
analyses[3].via = "vendor"
bags[5] = { id = 2003, count = 20 }
QA:NoteMade({ recipeID = 3, quantity = 3 }, 2003, 3)
check("a stack bigger than what the queue made is left alone", QA:Next("vendor") == nil)
bags[5] = { id = 2003, count = 3 }
check("a stack of what it made is offered", (QA:Next("vendor")) == 2003)

QA:NoteDisenchantClick(2001)
events.UNIT_SPELLCAST_SUCCEEDED(QA, "UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 13262)
check("a finished Disenchant next cast uses one mark", marks[2001].count == 1)
events.UNIT_SPELLCAST_SUCCEEDED(QA, "UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 13262)
check("and only the one it was clicked for", marks[2001].count == 1)

print("\nSell marked")

events.MERCHANT_SHOW(SellMarked, "MERCHANT_SHOW")
local button = SellMarked.button
check("shows at a vendor with something marked", button ~= nil and button:IsShown())

button.scripts.PreClick(button)
check("sells through /use on the bag slot, never the item type that equips gear",
    button:GetAttribute("type") == "macro" and button:GetAttribute("macrotext") == "/use 0 5")
button.scripts.PostClick(button)
check("nothing is left aimed after the click", button:GetAttribute("type") == nil
    and button:GetAttribute("macrotext") == nil)
check("the sale uses the mark", marks[2003] == nil and SellMarked.soldThisVisit == 1)

QA:NoteMade({ recipeID = 3, quantity = 3 }, 2003, 3)
ns.Vendor.isMerchantOpen = false
button.scripts.PreClick(button)
check("with the vendor gone, the click does nothing", button:GetAttribute("type") == nil)
ns.Vendor.isMerchantOpen = true

SellMarked.soldThisVisit = 12
button.scripts.PreClick(button)
check("no more than 12 a visit, so buyback can undo every sale", button:GetAttribute("type") == nil)
events.MERCHANT_SHOW(SellMarked, "MERCHANT_SHOW")
check("a new visit starts again", SellMarked.soldThisVisit == 0)

-- No Test button (the owner, 2026-10-23): untested, the click's own sale
-- is followed by one from addon code, which says whether one click may
-- sell them all.
do
    for slot = 1, 16 do if bags[slot] and bags[slot].id == 2003 then bags[slot] = nil end end
    bags[7] = { id = 2003, count = 1 }
    bags[8] = { id = 2003, count = 1 }
    for id in pairs(marks) do marks[id] = nil end
    QA:NoteMade({ recipeID = 3, quantity = 2 }, 2003, 2)
    local money = 0
    GetMoney = function() return money end
    C_Container.UseContainerItem = function(_, slot) bags[slot] = nil; money = money + 10 end
    ns.db.sellTest = nil
    button.scripts.PreClick(button)
    local aimed = button:GetAttribute("macrotext")
    -- The game locks the slot the click sold from.
    local clicked = tonumber(aimed and aimed:match("(%d+)$") or "")
    if clicked and bags[clicked] then bags[clicked].locked = true end
    button.scripts.PostClick(button)
    check("untested, the next stack is sold from addon code to check",
        clicked ~= nil and bags[clicked] ~= nil and bags[clicked == 7 and 8 or 7] == nil)
    check("and what it found is kept", ns.db.sellTest and ns.db.sellTest.result == "works"
        and ns.db.sellTest.quiet == true)
    check("so one click sells them all now", SellMarked:CanSellAll())
    C_Container.UseContainerItem = nil
end

-- Butler's Always keep, bank or mail (to another character) list: never
-- offered, to sell or to disenchant (Discord, 2026-12-06: a Philosopher's
-- Stone marked Always Keep was still offered by Sell Marked).
for slot in pairs(bags) do bags[slot] = nil end
bags[5] = { id = 2003, count = 2 }
QA:NoteMade({ recipeID = 3, quantity = 2 }, 2003, 2)
local offered = (QA:Next("vendor"))
check("something marked is offered to sell", offered == 2003)
local butlerSays = { [offered] = "keep" }
local savedButler = rawget(_G, "BlackthornesButler")
_G.BlackthornesButler = { Verdicts = {
    Choice = function(_, id) return butlerSays[id], "Alt Name" end,
    IsMe = function(_, name) return name == "Me" end,
} }
check("on Butler's Always keep list: not offered", (QA:Next("vendor")) ~= offered)
local listed = false
for _, item in ipairs((QA:List("vendor"))) do listed = listed or item.itemID == offered end
check("and not on the button's list", not listed)
butlerSays[offered] = "bank"
check("on Butler's Always bank list: not offered", (QA:Next("vendor")) ~= offered)
butlerSays[offered] = "mail"
check("on Butler's Always mail list: not offered", (QA:Next("vendor")) ~= offered)
_G.BlackthornesButler.Verdicts.Choice = function(_, id) return butlerSays[id], "Me" end
check("mailed to the one playing: offered", (QA:Next("vendor")) == offered)
butlerSays[offered] = "sell"
check("on Butler's Always sell list: offered", (QA:Next("vendor")) == offered)
_G.BlackthornesButler.Verdicts.Choice = function() error("boom") end
check("Butler raising: offered as before", (QA:Next("vendor")) == offered)
_G.BlackthornesButler = savedButler
check("no Butler: offered as before", (QA:Next("vendor")) == offered)

-- Keep on This Character: Butler kept 20 bandages, 11 were in the bags, and
-- Sell Marked offered all 11 (2026-12-29). Only what is past the number may
-- go, and the plaque counts stacks, not items ("11 stacks" for one of 11).
print("\nkept numbers, and stacks")
do
    assert(loadfile(lfs_cwd .. "/Logic/KeepHere.lua"))("Blackthornes_TS", ns)
    assert(loadfile(lfs_cwd .. "/Logic/SisterKeeps.lua"))("Blackthornes_TS", ns)
    local words
    button.SetLines = function(_, first, second) words = { first, second } end
    ns.db.sellTest = nil

    local function Fill(...)
        for slot in pairs(bags) do bags[slot] = nil end
        local all = QA:GetMarks(true)
        for id in pairs(all) do all[id] = nil end
        local made = 0
        for slot, count in ipairs({ ... }) do
            bags[slot] = { id = 2003, count = count }
            made = made + count
        end
        QA:NoteMade({ recipeID = 3, quantity = made, action = "vendor" }, 2003, made)
        SellMarked.soldThisVisit = 0
        words = nil
        SellMarked:Update()
    end
    local function Sold(limit)
        local n = 0
        for _, item in ipairs((QA:Slots("vendor", limit))) do n = n + item.count end
        return n
    end

    -- Without Butler, and with one that keeps none.
    Fill(11)
    check("one stack of 11 reads as one stack", words and words[2] == "1 stack to sell")
    Fill(20, 20, 4)
    check("three stacks read as three", words and words[2] == "3 stacks to sell")
    SellMarked.soldThisVisit = 10
    SellMarked:Update()
    check("no more stacks than the visit has room for", words[2] == "2 stacks to sell")

    -- With the numbers: Butler's, then Tradeskills' own without Butler.
    local number
    local function Suite(who)
        number(20)
        Fill(11)
        check(who .. "keeps 20, 11 held: nothing offered", Sold() == 0 and QA:Next("vendor") == nil
            and not button:IsShown())
        button.scripts.PreClick(button)
        check(who .. "and a click sells nothing", button:GetAttribute("type") == nil)
        Fill(20, 20, 5)
        check(who .. "keeps 20 of 45: only the 25 past it", Sold() == 25 and words[2] == "2 stacks to sell")
        Fill(20, 11)
        check(who .. "keeps 20 of 31: only the stack of 11", Sold() == 11 and words[2] == "1 stack to sell")
        Fill(20, 20)
        number(30)
        SellMarked:Update()
        check(who .. "only part of a stack is past the number: left alone, no button",
            Sold() == 0 and not button:IsShown())
        number(20)
        Fill(20, 20)
        bags[1].locked = true
        check(who .. "a stack on its way out no longer counts as held", Sold() == 0)
        number(9999)
        Fill(20, 20)
        check(who .. "Keep All: nothing offered", Sold() == 0 and not button:IsShown())
        number(0)
        Fill(20, 20)
        check(who .. "no number: all of it", Sold() == 40 and button:IsShown())
    end

    local keep = 0
    _G.BlackthornesButler = { KeepHere = {
        Count = function() return keep > 0 and keep or nil end,
        Effective = function() return keep > 0 and keep or nil end,
        InBag = function() return keep end,
        IsAll = function(n) return type(n) == "number" and n >= 9999 end,
    } }
    number = function(n) keep = n end
    Suite("Butler: ")

    -- Two bag copies Butler answers differently about: the bigger holds.
    _G.BlackthornesButler.KeepHere.InBag = function(_, _, _, slot) return slot == 2 and 20 or 0 end
    Fill(10, 10)
    check("the biggest answer for any copy is the one kept by", Sold() == 0)

    _G.BlackthornesButler.KeepHere = { Count = function() error("boom") end,
        Effective = function() error("boom") end, InBag = function() error("boom") end }
    Fill(20)
    check("Butler raising: offered as before", Sold() == 20)
    _G.BlackthornesButler = savedButler

    ns.Config.GetCharacterKey = function() return "Player-1-0000000A" end
    number = function(n) ns.KeepHere:Set(2003, n) end
    Suite("no Butler: ")
    ns.Config.GetCharacterKey = function() return "Ana-Realm" end

    -- Keep on Hand, which Butler reads through its own number.
    ns.KeepOnHand = { HoldHere = function(_, _, count) return math.min(count, 20), 20 end }
    Fill(20, 11)
    check("Keep on Hand holds without Butler too", Sold() == 11)
    ns.KeepOnHand = nil
    ns.ListRules = { Rule = function(_, _, field) if field == "bags" then return 20, "Bandages" end end }
    Fill(20, 11)
    check("a list's Keep in Bags holds too", Sold() == 11)
    ns.ListRules = nil

    -- Away from a vendor the bags are not walked for a hidden button.
    Fill(20)
    ns.Vendor.isMerchantOpen = false
    local realList, asked = QA.List, 0
    QA.List = function(...) asked = asked + 1; return realList(...) end
    SellMarked:Update()
    check("no vendor: hidden, and nothing looked up", asked == 0 and not button:IsShown())
    QA.List = realList
    ns.Vendor.isMerchantOpen = true
end

-- What Butler keeps in other ways: Keep For Now, an equipment set, bought
-- back. The buttons asked only its Always lists and numbers, so all three
-- were still offered (2026-12-29). A newer Butler answers for each bag slot
-- (Verdicts:KeepsCopy); an older one is asked about the three.
print("\nwhat Butler keeps, slot by slot")
do
    local function Bag(id, action, ...)
        for slot in pairs(bags) do bags[slot] = nil end
        local all = QA:GetMarks(true)
        for old in pairs(all) do all[old] = nil end
        local made = 0
        for slot, count in ipairs({ ... }) do
            bags[slot] = { id = id, count = count }
            made = made + count
        end
        QA:NoteMade({ recipeID = id == 2001 and 1 or 3, quantity = made, action = action }, id, made)
    end
    local function Slots(action)
        local at = {}
        for _, item in ipairs((QA:Slots(action))) do at[#at + 1] = item.slot end
        return table.concat(at, ",")
    end

    for _, case in ipairs({ { 2003, "vendor" }, { 2001, "disenchant" } }) do
        local id, action = case[1], case[2]
        local kept, answer = {}, nil
        local verdicts = {
            Choice = function() end,
            KeepsCopy = function(_, _, _, slot)
                if answer then return answer() end
                return kept[slot] == true
            end,
        }
        _G.BlackthornesButler = { Verdicts = verdicts }

        Bag(id, action, 1, 1, 1)
        check(action .. ": nothing kept, all offered", Slots(action) == "1,2,3")
        kept = { true }
        check(action .. ": the copy Butler keeps is left, the others go", Slots(action) == "2,3")
        check(action .. ": Next passes it over", select(3, QA:Next(action)) == 2)
        check(action .. ": the total is what may go", select(2, QA:List(action)) == 2)
        kept = { true, true, true }
        check(action .. ": all kept, nothing offered", Slots(action) == "" and #QA:List(action) == 0)
        answer = function() error("boom") end
        check(action .. ": Butler raising: offered as before", Slots(action) == "1,2,3")

        -- An older Butler has no KeepsCopy.
        verdicts.KeepsCopy = nil
        local now, learned, set, ruleOn = false, nil, nil, true
        verdicts.KeptForNow = function() return now end
        verdicts.InSet = function() return set end
        verdicts.RuleOn = function(_, rule) return rule ~= "buyback" or ruleOn end
        _G.BlackthornesButler.Learning = { Get = function() return learned end }
        check(action .. ": older Butler, nothing kept", Slots(action) == "1,2,3")
        now = true
        check(action .. ": older Butler, Keep For Now", Slots(action) == "")
        now, learned = false, "keep"
        check(action .. ": older Butler, bought back", Slots(action) == "")
        ruleOn = false
        check(action .. ": bought back, with that rule off", Slots(action) == "1,2,3")
        ruleOn, learned = true, "sell"
        check(action .. ": older Butler, a habit of selling it", Slots(action) == "1,2,3")
        learned, set = nil, "Tank"
        check(action .. ": older Butler, in an equipment set", Slots(action) == "")
        local savedSets, savedWorn = rawget(_G, "C_EquipmentSet"), rawget(_G, "GetInventoryItemID")
        _G.C_EquipmentSet = { GetEquipmentSetIDs = function() return { 1 } end,
            GetItemIDs = function() return { id } end }
        _G.GetInventoryItemID = function(_, at) return at == 5 and id or nil end
        check(action .. ": the set's own copy is worn, so new ones go", Slots(action) == "1,2,3")
        _G.C_EquipmentSet, _G.GetInventoryItemID = savedSets, savedWorn
    end

    -- Butler keeps by slot and a number keeps too: whichever leaves less.
    _G.BlackthornesButler = {
        Verdicts = { Choice = function() end, KeepsCopy = function(_, _, _, slot) return slot == 1 end },
        KeepHere = { Count = function() return 20 end, Effective = function() return 20 end,
            InBag = function() return 20 end, IsAll = function() return false end },
    }
    Bag(2003, "vendor", 20, 20, 5)
    check("a kept stack and a kept number are the same copies", Slots("vendor") == "2,3")
    Bag(2003, "vendor", 5, 20)
    check("a number past what Butler's slots hold still holds", Slots("vendor") == "")

    -- Kept for now with the button already up: the click sells nothing, not
    -- even the next marked item, whose name the button doesn't show.
    local keepID
    _G.BlackthornesButler = { Verdicts = { Choice = function() end,
        KeepsCopy = function(_, id) return id == keepID end } }
    Bag(2001, "vendor", 1)
    bags[2] = { id = 2003, count = 1 }
    QA:NoteMade({ recipeID = 3, quantity = 1, action = "vendor" }, 2003, 1)
    ns.db.sellTest = nil
    SellMarked.soldThisVisit = 0
    SellMarked:Update()
    keepID = 2001
    button.scripts.PreClick(button)
    check("kept since the button was named: the click sells nothing", button:GetAttribute("type") == nil)
    button.scripts.PostClick(button)
    button.scripts.PreClick(button)
    check("and the next click sells what the button now names",
        button:GetAttribute("macrotext") == "/use 0 2")
    keepID = 2003
    button.scripts.PreClick(button)
    check("nothing left to sell: nothing aimed", button:GetAttribute("type") == nil)
    for _, field in ipairs({ "sellAll", "pending" }) do button[field] = nil end
    _G.BlackthornesButler = savedButler
end

-- Runed enchanting rods are tools an enchanter keeps for good. One made from
-- the queue was marked Vendor, as nothing else pays for a bound rod, and Sell
-- Marked then offered it at every vendor.
print("\nprofession tools")
do
    -- The rods, then Arclight Spanner, Gyromatic Micro-Adjustor,
    -- Philosophers' Stone and Salt Shaker.
    local tools = { 6218, 6339, 11130, 11145, 16207, 6219, 10498, 9149, 15846 }
    analyses[5] = { via = "vendor", ways = { vendor = { profit = 1 } } }
    for _, tool in ipairs(tools) do
        for slot in pairs(bags) do bags[slot] = nil end
        qualities[tool] = 1
        recipes[5] = { outputItemID = tool }
        bags[1] = { id = tool, count = 1 }
        local all = QA:GetMarks(true)
        for id in pairs(all) do all[id] = nil end

        check(tool .. ": the queue row has no way to sell it", QA:Get({ recipeID = 5, quantity = 1 }) == nil)
        QA:NoteMade({ recipeID = 5, quantity = 1, action = "vendor" }, tool, 1)
        check(tool .. ": making one marks nothing", all[tool] == nil)

        for _, action in ipairs({ "keep", "vendor" }) do
            local kept = { recipeID = 5, quantity = 1, keepOnHand = true, action = action }
            local way, picked, open = QA:Get(kept)
            check(tool .. ": queued by Keep on Hand it says Keep, whatever was picked (" .. action .. ")",
                way == "keep" and picked == true and #open == 1)
            QA:NoteMade(kept, tool, 1)
            check(tool .. ": and marks nothing", all[tool] == nil)
        end

        -- A mark an older version saved.
        all[tool] = { action = "vendor", count = 1 }
        SellMarked:Update()
        check(tool .. ": an old mark is not offered", QA:Next("vendor") == nil and not button:IsShown())
        QA:Settle()
        check(tool .. ": and the old mark goes", all[tool] == nil)
    end
end

ns.settings.sellMarkedButton = false
SellMarked:Update()
check("Settings can hide it", not button:IsShown())
ns.settings.sellMarkedButton = nil

events.MERCHANT_CLOSED(SellMarked, "MERCHANT_CLOSED")
check("closing the vendor hides it", not button:IsShown())

for key, value in pairs(saved) do _G[key] = value end
