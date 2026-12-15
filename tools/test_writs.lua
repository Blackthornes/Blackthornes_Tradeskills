-- Craftsman's Writs on the Deals tab: writs by what a point of reputation
-- costs, and what a reputation goal still costs (a player's idea, 2026-10-09).
--
-- What this pins down:
--   * a writ's name finds its entry, whatever the case;
--   * a turn-in costs the writ + the item it asks for, bought or made,
--     whichever is cheaper, times how many it asks for;
--   * the reported reputation stands in until a turn-in is seen, and a
--     learned one belongs to the character that saw it;
--   * the standing is read from the game, and a goal says how many writs of
--     each level it takes, the cheapest way (one order a day) and the
--     quickest (every priced order each day);
--   * the item a writ asks for leaving the bags while the standing rises is
--     what that level of writ paid;
--   * the coin bag a turn-in gives is learned, and what opening it pays
--     comes off that level's turn-ins as money back;
--   * the Deals tab's Show menu swaps in the view, and its goal menu is kept
--     in Settings.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event], fn) end
local function Fire(event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(nil, event, ...) end
end

local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end

-- Put back at the end: every suite shares one Lua runtime.
local saved = { C_Item = C_Item, GetTime = GetTime, CreateFrame = CreateFrame, GameTooltip = GameTooltip,
                C_Timer = C_Timer, C_Reputation = C_Reputation, UnitFactionGroup = UnitFactionGroup,
                GetFactionInfoByID = GetFactionInfoByID, GetMoney = GetMoney, UnitLevel = UnitLevel }
UnitLevel = nil

local clock = 100
GetTime = function() return clock end
time = os.time

local later = {}
C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
local function Flush()
    local run = later
    later = {}
    for _, fn in ipairs(run) do fn() end
end

local WISDOM, ROD, SHOT, MANA = 3383, 11128, 8069, 3827
local WISDOM_WRIT, ROD_WRIT, MANA_WRIT = 264001, 264021, 264060

local items = {
    [WISDOM_WRIT] = "Craftsman's Writ: Elixir of Wisdom",
    [MANA_WRIT] = "CRAFTSMAN'S WRIT: mana potion",
    [264100] = "Some Other Forever Item",
}

local asked = {}
C_Item = {
    GetItemInfo = function(itemID) return items[itemID] end,
    RequestLoadItemDataByID = function(itemID) asked[itemID] = true end,
}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

-- Copper, the cheapest listing.
local prices = {
    [WISDOM_WRIT] = 500,
    [ROD_WRIT] = 300,
    [MANA_WRIT] = 2000,
    [WISDOM] = 400,
    [ROD] = 900,
    [SHOT] = 2,
    [MANA] = 1000,
}

local config = {}
ns.Config = {
    Get = function(_, key) return config[key] end,
    Set = function(_, key, value) config[key] = value end,
    GetCharacterKey = function() return "Player-1-0001" end,
}
-- Items whose record says none are listed now.
local noneListed = {}
ns.Prices = {
    GetValue = function(_, itemID) return prices[itemID] end,
    ListedNow = function(_, itemID)
        if noneListed[itemID] then return nil, true end
        return prices[itemID], false
    end,
    ListedCounts = function(_, itemID)
        if noneListed[itemID] then return nil, nil end
        return 4, 9
    end,
    Count = function() return 7 end,
}

-- The Golden Rod is cheaper made than bought.
local ROD_RECIPE = 14379
ns.Cost = {
    GetReagentUnitCost = function(_, itemID) return prices[itemID], "auction" end,
    FindAnyRecipeForItem = function(_, itemID) return itemID == ROD and ROD_RECIPE or nil end,
    GetMaterialValue = function(_, recipeID) return recipeID == ROD_RECIPE and 250 or nil end,
}

local bags = {}
ns.Inventory = {
    GetBagCounts = function() return bags end,
    GetBagCount = function(_, itemID) return bags[itemID] or 0 end,
}
-- The bank and mail, on top of the bags, for the HAVE column.
local banked = {}
ns.Inventory.GetOwnedCount = function(_, itemID) return (bags[itemID] or 0) + (banked[itemID] or 0) end

local side, standing = "Alliance", 4500
UnitFactionGroup = function() return side end
C_Reputation = {
    GetFactionDataByID = function(id)
        if id == 2586 then return { name = "Azeroth Commerce Authority", currentStanding = standing } end
        return nil
    end,
}

ns.db = {}

assert(loadfile(lfs_cwd .. "/Data/CraftsmansWrits.lua"))("Blackthornes_TS", ns)
-- The typed writ IDs and hand-in spots are checked on their own below. The
-- rest of this file finds writs by name, as the game hands them out, so all
-- but the Golden Rod's ID are put aside, and the spots with them.
local typedIDs, typedQuests, handIns = {}, {}, ns.WRIT_HAND_INS
for _, writ in ipairs(ns.CRAFTSMANS_WRITS) do
    typedIDs[writ.item], typedQuests[writ.item] = writ.writ, writ.quest
    if writ.item ~= 11128 then writ.writ = nil end
end
ns.WRIT_HAND_INS = nil
assert(loadfile(lfs_cwd .. "/Logic/Writs.lua"))("Blackthornes_TS", ns)

local Writs = ns.Writs

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function Row(rows, key)
    for _, row in ipairs(rows) do
        if row.key == key then return row end
    end
end

--------------------------------------------------------------------------------
print("\nthe writ list")

check("150 writs, 30 for each of five professions", #ns.CRAFTSMANS_WRITS == 150)
local seenItems, counts = {}, {}
for _, writ in ipairs(ns.CRAFTSMANS_WRITS) do
    seenItems[writ.item] = (seenItems[writ.item] or 0) + 1
    counts[writ.prof .. writ.tier] = (counts[writ.prof .. writ.tier] or 0) + 1
end
local once = true
for _, n in pairs(seenItems) do once = once and n == 1 end
check("no item is asked for by two writs", once)
check("9 Journeyman, 12 Expert and 9 Artisan in each", counts.Alchemy1 == 9 and counts.Alchemy2 == 12
    and counts.Alchemy3 == 9 and counts.Tailoring2 == 12)

local idsOk, questsOk, usedIDs, usedQuests = true, true, {}, {}
for item, id in pairs(seenItems) do
    local writID, quest = typedIDs[item], typedQuests[item]
    idsOk = idsOk and type(writID) == "number" and writID >= ns.WRIT_ID_RANGE[1]
        and writID <= ns.WRIT_ID_RANGE[2] and not usedIDs[writID]
    questsOk = questsOk and type(quest) == "number" and not usedQuests[quest]
    if writID then usedIDs[writID] = true end
    if quest then usedQuests[quest] = true end
end
check("every writ has its own item ID, inside Forever's range", idsOk)
check("and its own quest", questsOk)
local spots, spotsOk = 0, type(handIns) == "table"
for item, spot in pairs(handIns or {}) do
    spots = spots + 1
    spotsOk = spotsOk and seenItems[item] == 1 and type(spot.name) == "string" and type(spot.zone) == "string"
        and type(spot.mapID) == "number" and ((spot.x == nil and spot.y == nil)
        or (spot.x > 0 and spot.x < 100 and spot.y > 0 and spot.y < 100))
end
check("101 typed hand-in spots, each for a writ, with a zone and map", spots == 101 and spotsOk)

--------------------------------------------------------------------------------
print("\nreading writ names")

local function Item(name)
    local writ = Writs.WritForName(name)
    return writ and writ.item
end

check("a writ's name finds it", Item("Craftsman's Writ: Elixir of Wisdom") == WISDOM)
check("whatever the case", Item("CRAFTSMAN'S WRIT: golden rod") == ROD)
check("other items are not writs", Item("Elixir of Wisdom") == nil and Item(nil) == nil
    and Item("Craftsman's Writ: Something New") == nil)

--------------------------------------------------------------------------------
print("\nwhat a point of reputation costs")

local rows = Writs:GetRows()
check("every writ is a row", #rows == #ns.CRAFTSMANS_WRITS)

local rod = Row(rows, ROD)
check("the writ is priced from the auction house by its typed item ID", rod.writID == ROD_WRIT and rod.writPrice == 300)
check("the item is made when that is cheaper", rod.how == "make" and rod.itemCost == 250 and rod.buy == 900)
check("with the reported 175 reputation", rod.rep == 175 and rod.source == "reported")
check("total is writ + item", rod.total == 550)
check("and a point is a 175th of that", math.abs(rod.perRep - 550 / 175) < 1e-9)

-- A craft with a cooldown is never Make (Discord, 2026-11-27: 10 Gold Bars
-- by transmute, one an hour at most). Cost:FindRecipeToMake leaves it out.
ns.Cost.FindRecipeToMake = function() return nil end
local bought = Row(Writs:GetRows(), ROD)
check("a cooldown craft is not made for a writ", bought.how ~= "make" and bought.itemCost == 900)
ns.Cost.FindRecipeToMake = nil

-- None on the auction house: no writ to buy, so no price (a player asked,
-- 2026-10-11, for the column to go blank rather than show the average).
noneListed[ROD_WRIT] = true
local gone = Row(Writs:GetRows(), ROD)
check("with none listed the writ column is blank", gone.writPrice == nil and gone.noneListed == true
    and gone.total == nil and gone.perRep == nil)
check("but the item is still worked out", gone.itemCost == 250)
noneListed[ROD_WRIT] = nil

local shot = Row(rows, SHOT)
check("an order for 200 counts all 200", shot.count == 200 and shot.itemCost == 400)
check("a writ the game has not shown yet has no price", shot.writID == nil and shot.total == nil)

local wisdom = Row(rows, WISDOM)
check("a writ not found yet is unpriced", wisdom.writID == nil and wisdom.perRep == nil)
check("priced writs sort first", rows[1].key == ROD)

--------------------------------------------------------------------------------
print("\nfinding writs in the game")

Writs:FindWrits()
check("a writ in Forever's item IDs is found by name", ns.db.merchantsFavor.writIDs[WISDOM] == WISDOM_WRIT
    and ns.db.merchantsFavor.writIDs[MANA] == MANA_WRIT)
check("unknown item IDs are asked for", asked[264002] == true)

items[264002] = "Craftsman's Writ: Practice Lock"
Writs:OnItemInfo(264002)
check("and read when they arrive", ns.db.merchantsFavor.writIDs[6712] == 264002)

rows = Writs:GetRows()
wisdom = Row(rows, WISDOM)
check("found, it is priced", wisdom.writPrice == 500 and wisdom.total == 900)
local mana = Row(rows, MANA)
check("an Expert writ pays the reported 225", mana.rep == 225 and mana.total == 3000
    and math.abs(mana.perRep - 3000 / 225) < 1e-9)

--------------------------------------------------------------------------------
print("\nthe goal")

local plan = Writs:GetPlan("honored", rows)
check("the standing is read from the game", plan.standing == 4500
    and plan.faction.name == "Azeroth Commerce Authority")
check("Friendly now", Writs.StandingText(plan.standing) == "Friendly")
check("Honored is 4500 away", plan.need == 4500)
check("the camp's two one-time quests count first", #plan.quests == 2 and plan.questRep == 7000
    and plan.quests[1].name == "You're Hired!" and plan.quests[2].rep == 4000)
check("and cover Honored alone, so no writ is needed", plan.cheapest == nil
    and plan.perTier[1].writs == 0)

local mine = { hired = 1, deliveries = 1 }
ns.db.merchantsFavor.writQuestsDone = { ["Player-1-0001"] = mine }
plan = Writs:GetPlan("honored", rows)
check("done, they no longer count", #plan.quests == 0 and plan.questRep == 0)
local left = {}
for _, writ in ipairs(ns.CRAFTSMANS_WRITS) do left[writ.tier] = (left[writ.tier] or 0) + 1 end
check("26 Journeyman, 20 Expert or 15 Artisan writs", plan.perTier[1].writs == math.min(26, left[1])
    and plan.perTier[2].writs == math.min(20, left[2]) and plan.perTier[3].writs == math.min(15, left[3])
    and plan.perTier[1].left == left[1])

-- Three priced orders, each once: 175 + 175 + 225 = 575 of the 4500.
check("each priced order once, and the rep still short", plan.cheapest.writs == 3
    and plan.cheapest.cost == 550 + 900 + 3000 and plan.cheapest.short == 4500 - 575)
standing = 8700
plan = Writs:GetPlan("honored", rows)
check("the cheapest orders until the goal, one of each", plan.cheapest.writs == 2
    and plan.cheapest.cost == 550 + 900 and plan.cheapest.short == nil)

standing = 9500
plan = Writs:GetPlan("honored", rows)
check("a goal already reached needs nothing", plan.need == 0 and plan.cheapest == nil)
check("a goal key it does not know is Honored", Writs.GoalFor("nonsense").key == "honored")

side = "Horde"
plan = Writs:GetPlan("revered", rows)
check("the Horde's camp is asked for by its own ID", plan.faction.name == "Durotar Supply and Logistics"
    and plan.standing == nil and plan.need == 21000)
side = "Alliance"

--------------------------------------------------------------------------------
print("\nlearning what a turn-in pays")

standing = 4500
bags = { [ROD] = 2 }
Writs:OnEnable()
check("the bags and standing are looked at once to start", Writs.held[ROD] == 2 and Writs.standing == 4500)

-- Handing in: the item goes, the standing rises, the quest pays nothing.
clock = 200
bags = { [ROD] = 1 }
Fire("BAG_UPDATE_DELAYED")
Fire("QUEST_TURNED_IN", 94221, 0, 0)
standing = 4580
Fire("UPDATE_FACTION")
Flush()

local learned = ns.db.merchantsFavor.writRewards["Player-1-0001"]
check("the turn-in's reputation is kept for this character", learned and learned[1]
    and learned[1].rep == 80 and learned[1].turnIns == 1)

rod = Row(Writs:GetRows(), ROD)
check("Journeyman writs now say they were seen paid", rod.rep == 80 and rod.source == "learned")
mana = Row(Writs:GetRows(), MANA)
check("Expert writs are still as reported", mana.rep == 225 and mana.source == "reported")

ns.Config.GetCharacterKey = function() return "Player-1-0002" end
check("another character still sees the reported figure", Row(Writs:GetRows(), ROD).source == "reported")
ns.Config.GetCharacterKey = function() return "Player-1-0001" end

-- Learned before writs became one-time quests (2026-12-08): the old 200
-- was kept as the smallest seen, so it pinned the old figure for good.
learned[3] = { rep = 200, money = 0, turnIns = 12, at = ns.WRIT_ONE_TIME_SINCE - 86400 }
local reward, _, source = Writs:GetReward(3)
check("a reward learned before the hotfix gives way to the reported one", reward == 300 and source == "reported")
Writs:Learn(3, 330, 0)
check("and the next turn-in takes its place", learned[3].rep == 330 and learned[3].turnIns == 1
    and select(3, Writs:GetReward(3)) == "learned")
Writs:Learn(3, 300, 0)
check("after that the smallest is kept as before", learned[3].rep == 300 and learned[3].turnIns == 2)
learned[3] = nil

-- An item sold, with no standing coming in.
clock = 300
bags = {}
Fire("BAG_UPDATE_DELAYED")
clock = 320
Flush()
standing = 4600
Fire("UPDATE_FACTION")
Flush()
check("reputation long after an item went is not put down to it", learned[1].turnIns == 1)

-- Raising client values in an instance are no error.
local raising = C_Reputation.GetFactionDataByID
C_Reputation.GetFactionDataByID = function() error("secret") end
local ok = pcall(Fire, "UPDATE_FACTION")
check("a secret standing is ignored, not an error", ok)
C_Reputation.GetFactionDataByID = raising

--------------------------------------------------------------------------------
print("\nlearning what a sealed writ opens into")

local SEALED = 264150
items[SEALED] = "Sealed Journeyman's Writ"
check("a sealed writ is told by its name", Writs:IsSealed(SEALED) == true
    and Writs:IsSealed(WISDOM_WRIT) == false and Writs.IsSealedName("Sealed Apprentice Crate") == false)

clock = 400
bags = { [SEALED] = 3 }
Fire("BAG_UPDATE_DELAYED")
check("looted ones are not openings", Writs:SealedInfo(SEALED) == nil)

-- Torn open: the sealed writ goes and a Craftsman's Writ comes in.
clock = 410
bags = { [SEALED] = 2, [WISDOM_WRIT] = 1 }
Fire("BAG_UPDATE_DELAYED")
clock = 420
bags = { [SEALED] = 1, [WISDOM_WRIT] = 1, [MANA_WRIT] = 1 }
Fire("BAG_UPDATE_DELAYED")

local info = Writs:SealedInfo(SEALED)
check("each opening is counted with the writ it gave", info and info.opens == 2 and #info.rows == 2)
check("the writ inside is worth the average of what came out", info.worth == 1250)

-- A writ bought long after an opening is not one.
clock = 500
bags = { [SEALED] = 1, [WISDOM_WRIT] = 2, [MANA_WRIT] = 1 }
Fire("BAG_UPDATE_DELAYED")
check("a writ bought later is not counted", Writs:SealedInfo(SEALED).opens == 2)

local sources = Writs:SealedSources(Writs.WritForItem(WISDOM))
check("a writ says which sealed writ it came from", #sources == 1
    and sources[1].name == "Sealed Journeyman's Writ" and sources[1].count == 1 and sources[1].opens == 2)

-- A writ with no price yet leaves the worth out.
prices[MANA_WRIT] = nil
check("no worth until every writ it gave has a price", Writs:SealedInfo(SEALED).worth == nil)
prices[MANA_WRIT] = 2000
bags = {}
Fire("BAG_UPDATE_DELAYED")

--------------------------------------------------------------------------------
print("\nlearning what a coin bag is worth")

local COIN_BAG, JUNK = 264170, 2589
local money = 10000
GetMoney = function() return money end
Fire("PLAYER_MONEY")

clock = 600
bags = { [MANA] = 1 }
Fire("BAG_UPDATE_DELAYED")

-- An Expert turn-in: the potion goes, a coin bag comes in, the standing rises.
clock = 610
bags = { [COIN_BAG] = 1 }
Fire("BAG_UPDATE_DELAYED")
Fire("QUEST_TURNED_IN", 94300, 0, 0)
standing = 4725
Fire("UPDATE_FACTION")
Flush()
check("the bag that came with the turn-in is that level's coin bag",
    ns.db.merchantsFavor.writBags[2] and ns.db.merchantsFavor.writBags[2][COIN_BAG] ~= nil)
check("a bag never opened adds no money back", Row(Writs:GetRows(), MANA).money == 0)

-- Opened: the bag goes and money comes in.
clock = 700
bags = {}
Fire("BAG_UPDATE_DELAYED")
money = money + 5000
Fire("PLAYER_MONEY")
check("an opening is counted with the money it gave", ns.db.merchantsFavor.coinBags[COIN_BAG].opens == 1
    and ns.db.merchantsFavor.coinBags[COIN_BAG].copper == 5000)
check("its worth comes off the turn-in as money back", Row(Writs:GetRows(), MANA).money == 5000
    and Row(Writs:GetRows(), WISDOM).money == 0)

-- Money first, the bag a moment later, is an opening too.
clock = 800
bags = { [COIN_BAG] = 1 }
Fire("BAG_UPDATE_DELAYED")
clock = 900
money = money + 3000
Fire("PLAYER_MONEY")
bags = {}
Fire("BAG_UPDATE_DELAYED")
check("the worth is the average of every opening", Writs:BagWorth(2) == 4000)

-- Sold at a vendor: no opening.
clock = 1000
bags = { [COIN_BAG] = 1 }
Fire("BAG_UPDATE_DELAYED")
Fire("MERCHANT_SHOW")
bags = {}
Fire("BAG_UPDATE_DELAYED")
money = money + 100
Fire("PLAYER_MONEY")
Fire("MERCHANT_CLOSED")
check("a bag sold at a vendor is not an opening", ns.db.merchantsFavor.coinBags[COIN_BAG].opens == 2)

-- Something else going while money comes in is no coin bag.
clock = 1100
bags = { [JUNK] = 1 }
Fire("BAG_UPDATE_DELAYED")
clock = 1200
bags = {}
Fire("BAG_UPDATE_DELAYED")
money = money + 700
Fire("PLAYER_MONEY")
check("an item that never came with a turn-in is no coin bag", ns.db.merchantsFavor.coinBags[JUNK] == nil)

-- A secret purse is no error.
GetMoney = function() error("secret") end
check("a secret purse is ignored, not an error", pcall(Fire, "PLAYER_MONEY"))
GetMoney = saved.GetMoney
-- The view below is priced without them.
ns.db.merchantsFavor.writBags, ns.db.merchantsFavor.coinBags = {}, {}
ns.db.merchantsFavor.writRewards["Player-1-0001"][2] = nil

--------------------------------------------------------------------------------
print("\nthe view on the Deals tab")

standing = 4500
bags = { [ROD_WRIT] = 2 }
banked = { [ROD_WRIT] = 1 }

local function Stub(fields)
    local frame = fields or {}
    frame.IsVisible = frame.IsVisible or function() return true end
    frame.SetShown = frame.SetShown or function(self, value) rawset(self, "shown", value) end
    frame.Hide = frame.Hide or function(self) rawset(self, "shown", false) end
    return setmetatable(frame, { __index = function(self, key)
        local noop = function() end
        rawset(self, key, noop)
        return noop
    end })
end

local labels = {}
local function Label()
    local label = Stub({
        text = "",
        SetText = function(self, value) self.text = tostring(value) end,
        GetText = function(self) return self.text end,
        SetTextColor = function(self, a) self.color = a end,
        SetPoint = function(self, point, a, b, c)
            if point == "TOPLEFT" then self.top = type(a) == "number" and b or c end
        end,
    })
    labels[#labels + 1] = label
    return label
end

CreateFrame = function() return Stub({ CreateTexture = function() return Stub() end }) end
GameTooltip = Stub({ lines = {}, AddLine = function(self, text) self.lines[#self.lines + 1] = text end })

ns.Theme = {
    -- A long name wraps onto two lines in the game.
    SetRowName = function(label, text) label:SetText(text); label.rowNeed = #text > 40 and 28 or nil end,
    CreateLabel = function() return Label() end,
    CreatePanel = function() return Stub() end,
    CreateDivider = function() return Stub() end,
    Unpack = function(key) return key end,
    ProfitColor = function(value) return (value or 0) >= 0 and "profit" or "loss" end,
    AccentStripe = function() return Stub() end,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = function() end,
    CreateHeading = function(_, text) local label = Label(); label.text = text; return label end,
    CreateBar = function() return Stub({ track = Stub() }) end,
    FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
}

local lists, dropdowns, buttons, numberBoxes, scrolls = {}, {}, {}, {}, {}
local searched
local pages = {}
ns.Widgets = {
    CreateTabStrip = function(_, tabs, onSelect)
        local options = {}
        for index, tab in ipairs(tabs) do options[index] = { text = tab.text, value = tab.key } end
        local strip = Stub({ options = options, onSelect = onSelect,
            Select = function(self, key) self.value = key end })
        pages[#pages + 1] = strip
        return strip
    end,
    CreateDropdown = function(_, options, onSelect, opts)
        local dropdown = Stub({ options = options, onSelect = onSelect, opts = opts,
            SetValue = function(self, value) self.value = value end })
        dropdowns[#dropdowns + 1] = dropdown
        return dropdown
    end,
    CreateSearchBox = function(_, _, onChange) searched = onChange; return Stub() end,
    CreateCheckbox = function(_, _, onToggle, initial) return Stub({ onToggle = onToggle, initial = initial }) end,
    CreateButton = function(_, text, onClick) local button = Stub({ onClick = onClick }); buttons[text] = button; return button end,
    CreateNumberBox = function(_, opts)
        local box = Stub({ opts = opts, editBox = Stub(), SetValue = function(self, value) self.value = value end })
        numberBoxes[#numberBoxes + 1] = box
        return box
    end,
    ShowItemTooltip = function() return true end,
    CreateScrollFrame = function()
        local scroll = Stub({ content = Stub(), fitted = 0 })
        scroll.FitContent = function(self) self.fitted = self.fitted + 1 end
        scrolls[#scrolls + 1] = scroll
        return scroll
    end,
    CreateScrollList = function(_, opts)
        local list = Stub({ opts = opts, SetData = function(self, data) self.data = data end })
        lists[#lists + 1] = list
        return list
    end,
}
-- Toolbars use switches since 2026-12-04; the fake answers both.
ns.Widgets.CreateSwitch = rawget(ns.Widgets, "CreateSwitch") or ns.Widgets.CreateCheckbox

local sent = {}
ns.Scanner = { isAuctionHouseOpen = true }
local tabs = {}
ns.UI = Stub({
    RegisterTab = function(_, tab) tabs[tab.key] = tab end,
    SearchAuctionHouse = function(_, itemID) sent[#sent + 1] = itemID; return true end,
})
ns.Disenchant = { factsVersion = 0, WasRequested = function() return false end }
ns.VendorFlips = {
    GetAuctionRows = function() return {}, 0, 0 end,
    GetResaleRows = function() return {}, 0, 0 end,
    MIN_RESALE_SCANS = 3,
}
ns.Demand = { TooltipText = function() return nil end }

-- The Golden Rod's recipe: one rod a craft from two bars.
local BAR = 3576
ns.Recipes = {
    GetAny = function(_, recipeID)
        if recipeID == ROD_RECIPE then
            return { quantityMin = 1, quantityMax = 1, reagents = { { itemID = BAR, quantity = 2 } } }
        end
    end,
}
local many
ns.ShoppingLists = { SearchMany = function(_, ids, counts) many = { ids = ids, counts = counts }; return true end }
local queued = {}
ns.Queue = {
    Find = function(_, recipeID) if queued[recipeID] then return 1, { quantity = queued[recipeID] } end end,
    Ensure = function(_, recipeID, quantity) queued[recipeID] = quantity; return true end,
}
assert(loadfile(lfs_cwd .. "/Logic/MerchantsFavor.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)

assert(loadfile(lfs_cwd .. "/UI/DealsWrits.lua"))("Blackthornes_TS", ns)
ns.DEALS_FLIPS = true  -- the flips, put away for now, are still tested
assert(loadfile(lfs_cwd .. "/UI/Tab_Deals.lua"))("Blackthornes_TS", ns)

-- "You're Hired!" done, "Special Deliveries" still to do.
ns.db.merchantsFavor.writQuestsDone = { ["Player-1-0001"] = { hired = 1 } }
local tab = tabs.deals
tab.build(Stub())

local show, goal = pages[1], dropdowns[2]
check("the pages offer the writs", show.options[3].value == "writs")
check("the goal menu has four goals, Honored picked", #goal.options == 4 and goal.value == "honored"
    and goal.options[2].text == "Goal: Honored")
check("and is hidden on the flips", goal.shown == false)

show.onSelect("writs")
check("the goal menu shows with the writs", goal.shown == true)
local list = lists[#lists]
check("Craftsman's Writs builds its own list", #lists == 2 and #list.data == #ns.CRAFTSMANS_WRITS)
check("cheapest reputation first", list.data[1].key == ROD)

local function Showing(pattern)
    for _, label in ipairs(labels) do
        if label.text:find(pattern) then return label.text end
    end
end

check("the panel names the goal and the camp", Showing("^Honored with Azeroth Commerce Authority$") ~= nil)
check("and says how far it is", Showing("^Now %(Friendly%)$") ~= nil and Showing("^Still to go$") ~= nil)
check("and marks reported figures", Showing("^Expert writs %(225 each%*%)$") ~= nil
    and Showing("^Journeyman writs %(80 each%)$") ~= nil)
check("and the cheapest way, each priced writ once", Showing("^All %d+ writs left, %d+ rep short$") ~= nil)
check("and the camp quest still to do", Showing("^Special Deliveries$") ~= nil
    and Showing("^You're Hired!$") == nil)

local function LabelOf(pattern)
    for _, label in ipairs(labels) do
        if label.text:find(pattern) then return label end
    end
end
local cheapest, quest = LabelOf("^All "), LabelOf("^Special Deliveries$")
check("a line sits under the one before it", cheapest.top == 0 and quest.top == -17)
local plainName = ns.Theme.SetRowName
ns.Theme.SetRowName = function(label, text)
    plainName(label, text)
    if text:find("^All ") then label.rowNeed = 28 end
end
ns.DealsWrits:Refresh()
check("a line that wraps pushes the next one down", LabelOf("^Special Deliveries$").top <= -31)
ns.Theme.SetRowName = plainName
ns.DealsWrits:Refresh()
check("the panel scrolls what it holds", #scrolls == 1 and scrolls[1].fitted > 0)

local row = Stub()
list.opts.createRow(row)
list.opts.updateRow(row, Row(list.data, ROD))
-- Right to left: PER REP, TOTAL, ITEM, WRIT, REP.
check("PER REP shows a price", row.cells[1].text ~= "" and row.cells[1].color == "accent")
check("REP shows the learned figure", row.cells[5].text == "80" and row.cells[5].color == "text")
check("the name is the item alone", row.name.text == "Golden Rod")
check("ON AH counts the writs listed at this price", row.cells[6].text == "4" and row.cells[6].color == "text")
check("an item cheaper made says Make, pinned at the column's left", row.make and row.make.text == "Make"
    and row.make.shown == true and row.cells[3].text:find("Make") == nil)

list.opts.updateRow(row, Row(list.data, SHOT))
check("an order for many says how many", row.name.text == "200 Crafted Solid Shot")

list.opts.onClick(Row(list.data, ROD), 1, "LeftButton")
check("the detail shows the item made", Showing("^Golden Rod %(made%)$") ~= nil)
buttons["Search Item"].onClick()
check("the item button searches for the item", sent[#sent] == ROD)
list.opts.onClick(Row(list.data, ROD), 1, "RightButton")
check("right-click searches for the writ and what makes the item", many and many.ids[1] == ROD_WRIT
    and many.ids[2] == BAR and many.counts[ROD_WRIT] == 1 and many.counts[BAR] == 2)
check("and says so in chat", printed[#printed]:find("^Searching the auction house for") ~= nil)
check("the detail says making is cheaper", Showing("^Cheaper to make:") ~= nil)

local buyBox = numberBoxes[#numberBoxes]
buyBox.opts.onChange(3)
many = nil
buttons["Search Both"].onClick()
check("Search Both buys as many as the Buy box says", many and many.counts[ROD_WRIT] == 3
    and many.counts[BAR] == 6)
buttons["Queue Craft"].onClick()
check("Queue Craft queues the crafts for the Buy box", queued[ROD_RECIPE] == 3)
buttons["Queue Craft"].onClick()
check("and a second click adds to them", queued[ROD_RECIPE] == 6
    and printed[#printed] == "Added 3 Golden Rod to your craft queue.")
buyBox.opts.onChange(1)

local wisdom = Row(list.data, WISDOM)
list.opts.onClick(wisdom, 1, "LeftButton")
many = nil
buttons["Search Both"].onClick()
check("a bought item is searched with its writ, as many as it asks for", many and many.ids[1] == WISDOM_WRIT
    and many.counts[WISDOM] == wisdom.count)

list.opts.onClick(Row(list.data, SHOT), 1, "LeftButton")
printed = {}
buttons["Search Writ"].onClick()
check("a writ never seen says to type its name", #printed == 1 and printed[1]:find("type its name") ~= nil)

goal.onSelect("exalted")
check("a new goal is kept in Settings", config.writGoal == "exalted")
check("and the panel follows it", Showing("^Exalted with Azeroth Commerce Authority$") ~= nil)

searched("blacksmith")
check("search finds a profession's writs", #list.data == 30)
searched("")

-- Group By: Zone, by where each writ is handed in (learned in play).
local groupBy = dropdowns[3]
check("the Group By menu starts as it always was", groupBy.value == "none" and groupBy.shown == true
    and groupBy.options[2].text == "Group By: Zone")
local writOf = {}
for _, entry in ipairs(ns.CRAFTSMANS_WRITS) do writOf[entry.item] = entry end
ns.Writs:NoteCustomer(writOf[ROD], { name = "Tilda Hand", zone = "Ashenvale", mapID = 1440, x = 34.56, y = 48.12 })
ns.Writs:NoteCustomer(writOf[WISDOM], { zone = "Duskwood", mapID = 1431, x = 70, y = 40, fromLog = true })
check("a spot is kept to a tenth", ns.Writs:GetCustomer(writOf[ROD]).x == 34.6)
check("a quest log spot never replaces one read at the customer",
    ns.Writs:NoteCustomer(writOf[ROD], { zone = "Darkshore", x = 1, y = 1, fromLog = true }) == false
    and ns.Writs:GetCustomer(writOf[ROD]).zone == "Ashenvale")
local other
for _, entry in ipairs(ns.CRAFTSMANS_WRITS) do
    if entry.item ~= ROD and entry.item ~= WISDOM then other = entry break end
end
ns.WRIT_CUSTOMERS = {
    [ROD] = { name = "Shipped Name", zone = "Barrens", x = 1, y = 1 },
    [other.item] = { name = "Shipped Customer", zone = "Westfall", mapID = 1436, x = 56.3, y = 47.5 },
}
check("a shipped spot stands in until one is learned",
    ns.Writs:GetCustomer(other).name == "Shipped Customer")
check("a spot learned in play beats the shipped one",
    ns.Writs:GetCustomer(writOf[ROD]).name == "Tilda Hand")
ns.WRIT_HAND_INS = {
    [ROD] = { name = "Typed Name", zone = "Duskwood", mapID = 1431, x = 2, y = 2 },
    [other.item] = { name = "Typed Customer", zone = "Duskwood", mapID = 1431, x = 2, y = 2 },
    [WISDOM] = { name = "Typed Wisdom", zone = "Duskwood", mapID = 1431, x = 2, y = 2 },
}
check("a shipped spot beats a typed one", ns.Writs:GetCustomer(other).name == "Shipped Customer")
ns.WRIT_CUSTOMERS = nil
check("a typed spot stands in when nothing else is known",
    ns.Writs:GetCustomer(other).name == "Typed Customer")
check("a spot learned in play beats a typed one", ns.Writs:GetCustomer(writOf[ROD]).name == "Tilda Hand"
    and ns.Writs:GetCustomer(writOf[WISDOM]).zone == "Duskwood" and ns.Writs:GetCustomer(writOf[WISDOM]).x == 70)
ns.WRIT_HAND_INS = nil
groupBy.onSelect("zone")
check("Group By is kept in Settings", config.writGroupBy == "zone")
local function Header(title)
    for index, entry in ipairs(list.data) do
        if entry.header and entry.title == title then return entry, index end
    end
end
local ash, ashAt = Header("Ashenvale")
check("a zone heading counts its writs and rep", ash and ash.count == 1 and ash.place
    and ash.place.name == "Tilda Hand" and list.data[ashAt + 1].key == ROD)
local unseen, unseenAt = Header("Not Seen Yet")
check("writs not learned yet go last", unseen and unseen.count == #ns.CRAFTSMANS_WRITS - 2
    and unseenAt > ashAt)
local headRow = Stub({ CreateTexture = function() return Stub() end })
list.opts.createRow(headRow)
list.opts.updateRow(headRow, ash)
check("a heading shows its name and Show the Way", headRow.zoneName.text == "Ashenvale"
    and headRow.zoneInfo.text:find("1 writ") ~= nil and headRow.showWay.shown == true)
local menu
ns.RowMenu = { Open = function(_, lines, opts) menu = { lines = lines, title = opts.title } end }
list.opts.onClick(ash, 1, "RightButton")
check("right-click a heading opens its menu", menu and menu.title == "ASHENVALE"
    and menu.lines[1].text == "Take Me There" and menu.lines[2].text == "Skip This Zone")
local shown
ns.LearnNext = { ShowTheWay = function(_, row) shown = row; return true end }
menu.lines[1].run()
check("Show the Way goes to the customer", shown and shown.place.x == 34.6 and shown.place.zone == "Ashenvale")
menu.lines[2].run()
ash, ashAt = Header("Ashenvale")
check("a skipped zone keeps only its heading, after the others", ash.skipped and not list.data[ashAt + 1].key
    or (list.data[ashAt + 1] and list.data[ashAt + 1].header))
list.opts.updateRow(headRow, ash)
check("and offers Show Again", headRow.showAgain.shown == true and headRow.showWay.shown == false
    and headRow.zoneInfo.text:find("Skipped") ~= nil)
ns.DealsWrits:SkipZone("Ashenvale", false)
check("Show Again brings it back", not Header("Ashenvale").skipped)
-- Another language's client: a shipped spot names the zone in English, one
-- learned in play by the client's name. One heading, in the client's words.
do
    local savedMap, savedShipped = C_Map, ns.WRIT_CUSTOMERS
    C_Map = { GetMapInfo = function(mapID) if mapID == 1431 then return { name = "D\195\164mmerwald" } end end }
    local one, two
    for _, entry in ipairs(ns.CRAFTSMANS_WRITS) do
        if entry.item ~= ROD and entry.item ~= WISDOM and not ns.Writs:GetCustomer(entry) then
            if not one then one = entry elseif not two then two = entry break end
        end
    end
    ns.WRIT_CUSTOMERS = { [one.item] = { name = "Shipped", zone = "Duskwood", mapID = 1431, x = 1, y = 1 } }
    ns.Writs:NoteCustomer(two, { name = "Learned", zone = ns.Writs.MapName(1431), mapID = 1431, x = 2, y = 2 })
    local rows = ns.DealsWrits.GroupByZone({ { writ = one, rep = 1 }, { writ = two, rep = 1 } })
    local heads = {}
    for _, row in ipairs(rows) do if row.header and row.zone ~= nil then heads[#heads + 1] = row end end
    check("one heading for one map, in the client's words", #heads == 1
        and heads[1].title == "D\195\164mmerwald" and heads[1].count == 2)
    ns.Writs:SetZoneSkipped("Duskwood", true)
    rows = ns.DealsWrits.GroupByZone({ { writ = one, rep = 1 }, { writ = two, rep = 1 } })
    check("a zone skipped by its English name stays skipped", rows[1].header and rows[1].skipped == true)
    ns.DealsWrits:SkipZone(rows[1].zone, false, rows[1].zones)
    rows = ns.DealsWrits.GroupByZone({ { writ = one, rep = 1 }, { writ = two, rep = 1 } })
    check("Show Again brings it back under either name", rows[1].header and not rows[1].skipped)
    C_Map, ns.WRIT_CUSTOMERS = savedMap, savedShipped
    ns.db.merchantsFavor.writCustomers[two.item] = nil
end
-- A spot learned while the list shows (a writ taken, a hand-in window)
-- redraws it after the burst settles, with no other event.
local fresh
for _, entry in ipairs(ns.CRAFTSMANS_WRITS) do
    if entry.item ~= ROD and entry.item ~= WISDOM then fresh = entry break end
end
Flush()
ns.Writs:NoteCustomer(fresh, { name = "New Customer", zone = "Stranglethorn Vale", mapID = 1434, x = 28, y = 76 })
check("a new spot waits for the burst", not Header("Stranglethorn Vale"))
Flush()
local stv = Header("Stranglethorn Vale")
check("a spot learned while the list shows moves its writ out of Not Seen Yet",
    stv and stv.count == 1 and Header("Not Seen Yet").count == #ns.CRAFTSMANS_WRITS - 3)
groupBy.onSelect("none")
check("back to no grouping", not list.data[1].header)
local plainRow = Stub()
list.opts.createRow(plainRow)
list.opts.updateRow(plainRow, list.data[1])

--------------------------------------------------------------------------------
print("\nwrits done")

-- A player asked to see which orders were turned in (from a mockup the
-- owner said build, 2026-11-17). Writs were daily then; the game's
-- 2026-12-08 hotfix made each one a one-time quest.
local savedDone = { time = time, UnitGUID = UnitGUID, C_DateAndTime = C_DateAndTime,
    C_QuestLog = C_QuestLog, GetQuestResetTime = GetQuestResetTime }
local now = 1800000000
time = function() return now end
C_DateAndTime = { GetSecondsUntilDailyReset = function() return 6 * 3600 end }
UnitGUID = nil
local rodQuest = writOf[ROD].quest
local rewardsBefore = ns.db.merchantsFavor.writRewards
local function Bare(text) return (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
local function Find(pattern)
    for _, label in ipairs(labels) do
        if Bare(label.text):find(pattern) then return label end
    end
end
local function Mine() return (ns.db.merchantsFavor.writsDone or {})["Player-1-0001"] end

-- A daily mark from before the hotfix: its reset is long gone.
ns.db.merchantsFavor.writsDone = { ["Player-1-0001"] = { [rodQuest] = ns.WRIT_ONE_TIME_SINCE - 3600 } }
check("a daily mark from before writs were one-time is not done", not Row(ns.Writs:GetRows(), ROD).done)
ns.db.merchantsFavor.writsDone = {}

Fire("QUEST_TURNED_IN", rodQuest, 0, 0)
check("no GUID to read, nothing is written", Mine() == nil)
UnitGUID = function() error("secret value") end
Fire("QUEST_TURNED_IN", rodQuest, 0, 0)
check("a GUID that raises (a dungeon) writes nothing", Mine() == nil)

UnitGUID = function() return "Player-1-0001" end
Fire("QUEST_TURNED_IN", 12345, 0, 0)
check("a quest that is no writ is not marked", Mine() == nil)
Fire("QUEST_TURNED_IN", rodQuest, 0, 0)
check("a writ turned in is marked with when", Mine() and Mine()[rodQuest] == now)
check("the rewards learned are left alone", ns.db.merchantsFavor.writRewards == rewardsBefore)
Flush()
local rod = Row(list.data, ROD)
check("its row says done", rod.done == true)
check("the list keeps its order", list.data[1].key == ROD)
now = now + 3 * 86400
check("and it stays done for good", Row(ns.Writs:GetRows(), ROD).done == true)
ns.DealsWrits:Refresh()
rod = Row(list.data, ROD)

local doneRow = Stub()
list.opts.createRow(doneRow)
doneRow.name.SetAlpha = function(self, value) self.alpha = value end
list.opts.updateRow(doneRow, rod)
check("the row gets the Done tag", doneRow.tag and doneRow.tag.shown == true
    and doneRow.tag.label.text == "Done")
check("and fades in place", doneRow.name.alpha == 0.5 and doneRow.name.text == "Golden Rod")
list.opts.updateRow(doneRow, Row(list.data, WISDOM))
check("an open writ has no tag and no fade", doneRow.tag.shown == false and doneRow.name.alpha == 1)

check("the line over the list counts the priced writs done", Find("^Done: 1 of %d+$") ~= nil)
check("and no clock", Find("New Orders In") == nil)

GameTooltip.lines = {}
list.opts.onEnter(doneRow, rod)
local said = false
for _, line in ipairs(GameTooltip.lines) do
    said = said or line == "You turned this one in."
end
check("the tooltip says it was turned in", said)

list.opts.onClick(rod, 1, "LeftButton")
check("the picked writ's note says it was turned in", Find("You turned this one in%.$") ~= nil)
list.opts.onClick(Row(list.data, WISDOM), 1, "LeftButton")
check("an open writ's note says each can be done once", Find("Each order can be done once%.$") ~= nil)

local plan = ns.Writs:GetPlan("honored")
local counted = false
for _, row in ipairs(ns.Writs:GetRows()) do
    if row.done and plan.perTier[row.tier] then counted = true end
end
check("a done writ is left out of the cheapest plan and the count left",
    counted and plan.cheapest and plan.cheapest.writs >= 1
    and plan.perTier[1].left == #(function()
        local t = {}
        for _, writ in ipairs(ns.CRAFTSMANS_WRITS) do if writ.tier == 1 then t[#t + 1] = writ end end
        return t
    end)() - 1)

groupBy.onSelect("zone")
local ashDone = Header("Ashenvale")
check("a zone heading counts its writs done", ashDone.done == 1)
list.opts.updateRow(headRow, ashDone)
check("and says so after its counts", Bare(headRow.zoneInfo.text):find("1 done%.$") ~= nil)
groupBy.onSelect("none")

ns.Config.GetCharacterKey = function() return "Player-1-0002" end
ns.DealsWrits:Refresh()
check("another character's writs are its own", not Row(list.data, ROD).done)
ns.Config.GetCharacterKey = function() return "Player-1-0001" end
ns.DealsWrits:Refresh()

-- Turned in with the addon off: the game's own done flag.
local flagged = { [writOf[WISDOM].quest] = true, [rodQuest] = true }
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return flagged[id] == true end }
ns.Writs:ReadFlagged()
check("a writ the game says is done is marked", Mine()[writOf[WISDOM].quest] == now)
Flush()
check("and its row says done", Row(list.data, WISDOM).done == true)
flagged = { [writOf[WISDOM].quest] = true }
ns.Writs:ReadFlagged()
check("a mark from this session is not cleared by the flag", Row(ns.Writs:GetRows(), ROD).done == true)
check("the reset call still answers for the probe", ns.Writs.SecondsToReset() == 6 * 3600)

-- The camp's one-time quests, learned by title.
local titles = { [90001] = "You\226\128\153re Hired!", [90002] = "Special Deliveries", [90003] = "Something Else" }
C_QuestLog.GetTitleForQuestID = function(id) return titles[id] end
ns.db.merchantsFavor.writQuestsDone = {}
ns.db.merchantsFavor.writQuestIDs = {}
check("both camp quests count at first", #ns.Writs:QuestsLeft() == 2)
Fire("QUEST_ACCEPTED", 90001)
check("taking one learns its quest ID", ns.db.merchantsFavor.writQuestIDs.hired == 90001)
Fire("QUEST_TURNED_IN", 90003, 0, 0)
check("another quest is not one of them", ns.db.merchantsFavor.writQuestsDone["Player-1-0001"] == nil)
Fire("QUEST_TURNED_IN", 90001, 0, 0)
check("turning one in marks it for this character",
    ns.db.merchantsFavor.writQuestsDone["Player-1-0001"].hired == now)
local left = ns.Writs:QuestsLeft()
check("and it stops counting", #left == 1 and left[1].key == "deliveries" and left[1].rep == 4000)
ns.db.merchantsFavor.writQuestIDs.deliveries = 90002
flagged[90002] = true
check("one the game says is done stops counting too", #ns.Writs:QuestsLeft() == 0)
ns.Config.GetCharacterKey = function() return "Player-1-0002" end
flagged[90002] = nil
check("another character still has its own to do", #ns.Writs:QuestsLeft() == 2)
ns.Config.GetCharacterKey = function() return "Player-1-0001" end

-- Expert writs need level 20 and Artisan 35.
UnitLevel = function() return 19 end
local low = ns.Writs:GetRows()
local tiers = {}
for _, row in ipairs(low) do tiers[row.tier] = true end
check("under 20 only Journeyman writs show", tiers[1] and not tiers[2] and not tiers[3])
UnitLevel = function() return 35 end
tiers = {}
for _, row in ipairs(ns.Writs:GetRows()) do tiers[row.tier] = true end
check("at 35 every level shows", tiers[1] and tiers[2] and tiers[3])
UnitLevel = function() error("secret value") end
check("a level the game won't give shows them all", #ns.Writs:GetRows() == #ns.CRAFTSMANS_WRITS)
UnitLevel = nil

for key, value in pairs(savedDone) do _G[key] = value end

show.onSelect("flips")
check("back to the flips, the goal menu hides", goal.shown == false and #lists == 2)

for _, key in ipairs({ "C_Item", "GetTime", "CreateFrame", "GameTooltip", "C_Timer", "C_Reputation",
        "UnitFactionGroup", "GetFactionInfoByID", "GetMoney", "UnitLevel" }) do
    _G[key] = saved[key]
end

print(("\n%d checks passed"):format(checks))
