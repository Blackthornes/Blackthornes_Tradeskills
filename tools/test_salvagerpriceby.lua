-- Price By: Plain or Salvager on the Disenchanting tab (the owner said
-- build it from a mockup, 2026-11-29). A player at an Arcane Salvager saw
-- -32s on a deal their Salvager results put at +81s: the lists were priced by
-- plain disenchants only.
--
-- What this pins down:
--   * Plain is the default, and the lists price as before;
--   * Price By: Salvager prices and sorts the auction and bag lists by the
--     Salvager's value, and keeps the plain figures beside it;
--   * an item with too few Salvager disenchants keeps its plain price;
--   * with Keep Salvager Results Apart off, Salvager does nothing;
local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
local commands = {}
ns.RegisterCommand = function(name, _, fn) commands[name] = fn end
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event], fn) end

local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end

-- Put back at the end: every suite shares one Lua runtime.
local saved = { C_Item = C_Item, GetTime = GetTime, CreateFrame = CreateFrame,
                PlaySound = PlaySound, SOUNDKIT = SOUNDKIT, GameTooltip = GameTooltip,
                C_Timer = C_Timer }

CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

GetTime = function() return 1 end
time = time or os.time

local STRANGE_DUST, LESSER_ASTRAL, SMALL_GLIMMERING = 10940, 10998, 10978

-- itemID -> quality, itemLevel, equipLoc, classID
local items = {
    [2001] = { 2, 22, "INVTYPE_CHEST", 4 },   -- green armour, needs Enchanting 25
    [2002] = { 2, 22, "INVTYPE_LEGS", 4 },    -- only his own listing
    [2003] = { 2, 22, "INVTYPE_HAND", 4 },    -- a lone low listing
    [2004] = { 2, 22, "", 7 },                -- trade goods
    [2005] = { 3, 33, "INVTYPE_FEET", 4 },    -- blue, its shard has no price
    [2006] = { 2, 22, "INVTYPE_WAIST", 4 },   -- costs more than it gives
    [2007] = { 2, 12, "INVTYPE_WRIST", 4 },   -- low level, needs Enchanting 1
}

local instantAsked = {}

C_Item = {
    GetItemInfo = function(itemID)
        local item = items[itemID]
        if not item then return nil end
        return "item" .. itemID, nil, item[1], item[2], 1, "Armor", "Cloth", 1,
            item[3], 1, 50, item[4], 1, 2
    end,
    GetItemInfoInstant = function(itemID)
        instantAsked[itemID] = true
        local item = items[itemID]
        if not item then return nil end
        return itemID, "Armor", "Cloth", item[3], 1, item[4], 1
    end,
}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

local materialPrices = { [STRANGE_DUST] = 160, [LESSER_ASTRAL] = 1000, [SMALL_GLIMMERING] = 2000 }

local records = {
    [2001] = { rivalMin = 500, quantity = 3 },
    [2002] = { ownMin = 100, quantity = 1 },
    [2003] = { rivalMin = 900, ignoredLow = 300, quantity = 2 },
    [2004] = { rivalMin = 1 },
    [2005] = { rivalMin = 1 },
    [2006] = { rivalMin = 5000 },
    [2007] = { rivalMin = 10 },
}

local config = { auctionCut = 0.05, minProfit = 0, minMarginPercent = 0 }

ns.Config = {
    Get = function(_, key) return config[key] end,
    GetCharacterKey = function() return "Tester-Realm" end,
}
ns.Prices = {
    GetTable = function() return records end,
    GetValue = function(_, itemID) return materialPrices[itemID] end,
    GetAge = function() return 600 end,
    IsStale = function(_, itemID) return itemID == 2003 end,
    Count = function() return 7 end,
}
ns.Recipes = {
    GetCharacterName = function(_, key) return (key:match("^([^-]+)")) end,
}

ns.db = { characters = {} }

local function Enchanter(level)
    ns.db.characters = {
        ["Alt-Realm"] = { professions = { { name = "Enchanting", skillLevel = level, learned = true } } },
        ["Main-Realm"] = { professions = { { name = "Tailoring", skillLevel = 150, learned = true } } },
    }
end

assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)

local Disenchant = ns.Disenchant

local checks = 0


local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local function Find(rows, itemID)
    for _, row in ipairs(rows) do
        if row.itemID == itemID then return row end
    end
end

-- Keep Salvager Results Apart, and the Salvager's record.
local apart = true
local salvagerItems, salvagerBands = {}, {}
ns.DisenchantLog = {
    SalvagerApart = function() return apart end,
    GetSalvagerItem = function(_, itemID) return salvagerItems[itemID] end,
    GetSalvagerBand = function(_, key) return salvagerBands[key] end,
    GetBand = function() return nil end,
    GetItem = function() return nil end,
}

-- The belt (2006): five Salvager disenchants, each a Small Glimmering
-- Shard and three of them two. 1.6 shards at 2000 = 3200 a disenchant.
salvagerItems[2006] = { casts = 5, got = { [SMALL_GLIMMERING] = { times = 5, total = 8, min = 1, max = 2 } } }
records[2006].rivalMin = 2000

Enchanter(50)

print("\nPlain, as before")

check("Plain is the default", config.disenchantPriceBy == nil or config.disenchantPriceBy == "plain")
check("so the lists are not priced by the Salvager", Disenchant:PricedBySalvager() == false)
local rows = Disenchant:GetAuctionRows()
local belt = Find(rows, 2006)
check("the belt is priced plain: 1025", belt and belt.value == 1025)
check("and shows a loss, as the player saw", belt.gain == 974 - 2000)
check("no row is marked as the Salvager's", not belt.bySalvager and not belt.plain)

print("\nPrice By: Salvager")

config.disenchantPriceBy = "salvager"
check("the lists are priced by the Salvager", Disenchant:PricedBySalvager() == true)
rows = Disenchant:GetAuctionRows()
belt = Find(rows, 2006)
check("the belt is priced at its Salvager value: 3200", belt.value == 3200)
check("the cut comes off that: 3040", belt.net == 3040)
check("so it is a deal: 3040 - 2000 = 1040", belt.gain == 1040 and belt.beatsSale)
check("and marked as the Salvager's", belt.bySalvager == true)
check("its plain figures stay beside it", belt.plain and belt.plain.value == 1025
    and belt.plain.net == 974 and belt.plain.gain == 974 - 2000 and belt.plain.beatsSale == false)
check("it sorts to the top by its Salvager profit", rows[1].itemID == 2006)

local chest = Find(rows, 2001)
check("an item with too few Salvager disenchants keeps its plain price", chest.value == 1025
    and not chest.bySalvager and not chest.plain)

local deals = Disenchant:GetAuctionRows({ profitableOnly = true })
check("Only deals now keeps the belt", Find(deals, 2006) ~= nil)

print("\nfour Salvager disenchants are not enough")

salvagerItems[2006].casts = 4
salvagerItems[2006].got[SMALL_GLIMMERING].times = 4
rows = Disenchant:GetAuctionRows()
check("the belt goes back to plain", Find(rows, 2006).value == 1025 and not Find(rows, 2006).bySalvager)
salvagerItems[2006].casts = 5
salvagerItems[2006].got[SMALL_GLIMMERING].times = 5

print("\nthe kind of item's Salvager results count too")

local _, plainFacts = Disenchant:GetOutcomes(2001)
salvagerBands[plainFacts.key] = { casts = Disenchant.LEARN_AFTER,
    got = { [LESSER_ASTRAL] = { times = Disenchant.LEARN_AFTER, total = Disenchant.LEARN_AFTER * 2, min = 2, max = 2 } } }
rows = Disenchant:GetAuctionRows()
chest = Find(rows, 2001)
check("the chest takes its kind's Salvager value: 2000", chest.value == 2000 and chest.bySalvager)
salvagerBands[plainFacts.key] = nil

print("\nKeep Salvager Results Apart off")

apart = false
check("Salvager does nothing", Disenchant:PricedBySalvager() == false)
rows = Disenchant:GetAuctionRows()
check("the belt is plain again", Find(rows, 2006).value == 1025)
apart = true

print("\nthe bags list")

local counts = { [2006] = 1, [2001] = 1 }
ns.Inventory = { GetBagCounts = function() return counts end }
ns.Prices.GetValue = function(_, itemID) return materialPrices[itemID] end
local bags = Disenchant:GetBagRows({})
local bagBelt, bagChest
for _, row in ipairs(bags) do
    if row.itemID == 2006 then bagBelt = row end
    if row.itemID == 2001 then bagChest = row end
end
check("the belt in the bags is priced by the Salvager", bagBelt and bagBelt.value == 3200 and bagBelt.bySalvager)
check("with its plain value beside it", bagBelt.plain and bagBelt.plain.value == 1025)
check("the chest in the bags stays plain", bagChest and bagChest.value == 1025 and not bagChest.bySalvager)
check("the Salvager's belt comes first", bags[1].itemID == 2006)

config.disenchantPriceBy = "plain"
bags = Disenchant:GetBagRows({})
for _, row in ipairs(bags) do
    if row.itemID == 2006 then bagBelt = row end
end
check("Plain puts the bags back on plain", bagBelt.value == 1025 and not bagBelt.bySalvager)

ns.Inventory = nil
for name, value in pairs(saved) do _G[name] = value end
print(("\n%d checks passed"):format(checks))
