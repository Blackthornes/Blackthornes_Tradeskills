-- An item name saved in another language is read again (2026-12-21).
--
-- A player's report: the Disenchanting tab showed item names in French in
-- an English game. The save is account wide and kept each item's name
-- (itemFacts[id].n) from the first read, and ItemName gave that saved name
-- before asking the client, so a name read once in a French game stayed.
--
-- What this pins down:
--   * a name saved with no language, or another one, gives way to the
--     client's name, and the save is put right;
--   * a name read in this game's language is never read again;
--   * while the client can't give the name, the saved one stands;
--   * KnownName never makes the client fetch an item;
--   * a new read keeps its language; nothing else in the facts changes.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local GLOBALS = { "C_Item", "GetTime", "C_TooltipInfo", "GetBuildInfo", "GetLocale" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

GetTime = function() return 1 end
time = time or os.time

local BRACERS, CLOAK, BOOTS = 9101, 9102, 9103
local english = { [BRACERS] = "Feral Bracers", [CLOAK] = "Forest Cloak", [BOOTS] = "Wolf Boots" }

local held = { [BRACERS] = true, [CLOAK] = false, [BOOTS] = true }
local infoReads = {}

C_Item = {
    GetItemInfo = function(itemID)
        infoReads[itemID] = (infoReads[itemID] or 0) + 1
        if not held[itemID] then return nil end
        return english[itemID], nil, 2, 20, 1, "Type", "Sub", 1, "INVTYPE_WRIST", 1, 100, 4, 1, 0
    end,
    GetItemInfoInstant = function(itemID) return itemID end,
    IsItemDataCachedByID = function(itemID) return held[itemID] == true end,
    RequestLoadItemDataByID = function() end,
}
C_TooltipInfo = { GetItemByID = function() return nil end }
GetBuildInfo = function() return "1.60.1", "71346", "Dec 9 2026", 16001 end
GetLocale = function() return "enUS" end

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
ns.Config = { Get = function() return 0 end, GetCharacterKey = function() return "Tester-Realm" end }

-- Read once in a French game. The oldest saves keep no language at all.
ns.db = { characters = {}, itemFacts = {
    [BRACERS] = { n = "Brassards farouches", q = 2, l = 20, c = 4, e = "INVTYPE_WRIST", v = 100, vt = 2, b = "71346" },
    [CLOAK] = { n = "Cape de la forêt", q = 2, l = 20, c = 4, e = "INVTYPE_BACK", v = 100, vt = 2, b = "71346", lc = "frFR" },
} }

assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)
local Disenchant = ns.Disenchant
local facts = ns.db.itemFacts

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

print("\na name saved in French gives way to the game's English")

check("the row name is English", Disenchant:ItemName(BRACERS) == "Feral Bracers")
check("the save now holds the English name", facts[BRACERS].n == "Feral Bracers" and facts[BRACERS].lc == "enUS")
check("lists built from the old name are built again", (Disenchant.factsVersion or 0) > 0)
check("its other facts are kept", facts[BRACERS].q == 2 and facts[BRACERS].v == 100 and facts[BRACERS].b == "71346")

local before = infoReads[BRACERS]
Disenchant:ItemName(BRACERS)
Disenchant:KnownName(BRACERS)
check("a name in this language is not read again", infoReads[BRACERS] == before)

print("\nwhile the client can't give the name, the saved one stands")

local loads = {}
C_Item.RequestLoadItemDataByID = function(itemID) loads[itemID] = (loads[itemID] or 0) + 1 end
check("ItemName keeps the saved name", Disenchant:ItemName(CLOAK) == "Cape de la forêt")
check("and asks the client for the item", loads[CLOAK] == 1)
Disenchant:ItemName(CLOAK)
check("only once a session", loads[CLOAK] == 1)
check("which never counts against reading its price", not Disenchant:GaveUp(CLOAK))
local asked = infoReads[CLOAK] or 0
check("KnownName keeps it too", Disenchant:KnownName(CLOAK) == "Cape de la forêt")
check("and KnownName never asks the client for it", (infoReads[CLOAK] or 0) == asked)

held[CLOAK] = true
local version = Disenchant.factsVersion
Disenchant:OnItemInfoReceived(CLOAK, true)
check("when it arrives the save is put right", facts[CLOAK].n == "Forest Cloak" and facts[CLOAK].lc == "enUS")
check("and the lists are built again", Disenchant.factsVersion > version and Disenchant:WasRequested(CLOAK))
check("KnownName gives English", Disenchant:KnownName(CLOAK) == "Forest Cloak")

print("\nKnownName puts a name right when the client holds it")

facts[BRACERS].n, facts[BRACERS].lc = "Brassards farouches", "frFR"
check("KnownName gives English", Disenchant:KnownName(BRACERS) == "Feral Bracers")

print("\na name already right is stamped quietly")

local SWORD = 9104
english[SWORD], held[SWORD] = "Rusty Sword", true
facts[SWORD] = { n = "Rusty Sword", q = 1, l = 5, c = 2, e = "INVTYPE_WEAPON", v = 10, vt = 2, b = "71346" }
version = Disenchant.factsVersion
check("the name stays", Disenchant:ItemName(SWORD) == "Rusty Sword" and facts[SWORD].lc == "enUS")
check("and no list is built again for it", Disenchant.factsVersion == version)

print("\nnothing is looked at with the auction house open")

ns.Scanner = { isAuctionHouseOpen = true }
facts[SWORD].n, facts[SWORD].lc = "Épée rouillée", "frFR"
local reads = infoReads[SWORD] or 0
check("the saved name stands", Disenchant:ItemName(SWORD) == "Épée rouillée")
check("and the client is not read", (infoReads[SWORD] or 0) == reads)
ns.Scanner = nil
check("once it closes, the name is put right", Disenchant:ItemName(SWORD) == "Rusty Sword")

print("\na new read keeps its language")

Disenchant:GetItemFacts(BOOTS)
check("saved with enUS", facts[BOOTS] and facts[BOOTS].n == "Wolf Boots" and facts[BOOTS].lc == "enUS")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
print(("\n%d checks passed"):format(checks))
