-- Learning disenchant results from your own disenchants.
--
-- Asked 2026-09-27: record what the player's own disenchants
-- give and use that over the built-in table. What this pins down:
--   * each of the three ways of telling which item went in: the loot
--     window's source, the bag slot clicked, the name sent with the cast;
--   * a click aimed at some other spell is not taken for a disenchant;
--   * loot that is not enchanting materials, or an item nobody can name,
--     is counted as a miss rather than recorded wrong;
--   * after LEARN_AFTER disenchants of a kind of item, its chances and
--     counts are yours, and the value follows them;
--   * an item that breaks into something other than its row says (a
--     player's Dire Wands, 2026-10-07) uses its own results after
--     ITEM_LEARN_AFTER of it, while the rest of its row does not.

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end

local saved = {
    C_Item = C_Item, C_Container = C_Container, GetTime = GetTime, CreateFrame = CreateFrame,
    SpellIsTargeting = SpellIsTargeting, GetNumLootItems = GetNumLootItems,
    GetLootSlotLink = GetLootSlotLink, GetLootSlotInfo = GetLootSlotInfo,
    GetLootSourceInfo = GetLootSourceInfo,
    UIErrorsFrame = UIErrorsFrame, PlaySound = PlaySound, SOUNDKIT = SOUNDKIT,
}

-- What was said on screen and which sounds played.
local flashed, sounds = {}, {}
UIErrorsFrame = { AddMessage = function(_, text) flashed[#flashed + 1] = text end }
SOUNDKIT = { LEVELUPSOUND = 888, UI_EPICLOOT_TOAST = 31578 }
PlaySound = function(kit) sounds[#sounds + 1] = kit end

local function Said(pattern, from)
    for index = from or 1, #printed do
        if printed[index]:find(pattern) then return printed[index] end
    end
    return nil
end

CreateFrame = function()
    local frame = {}
    for _, name in ipairs({ "SetScript", "Show", "Hide", "SetPoint", "SetSize" }) do
        frame[name] = function() end
    end
    return frame
end

local clock = 100
GetTime = function() return clock end
time = time or os.time

local STRANGE_DUST, LESSER_ASTRAL, SMALL_GLIMMERING = 10940, 10998, 10978
local GREATER_MAGIC = 10939
local LINEN = 2589

-- itemID -> quality, itemLevel, equipLoc, classID
local items = {
    [1001] = { 2, 22, "INVTYPE_CHEST", 4 },
    [1002] = { 2, 23, "INVTYPE_LEGS", 4 },
    [1003] = { 2, 24, "INVTYPE_WEAPON", 2 },
    [1004] = { 2, 23, "INVTYPE_RANGEDRIGHT", 2 },
    [1005] = { 2, 25, "INVTYPE_RANGEDRIGHT", 2 },
}

C_Item = {
    GetItemInfo = function(itemID)
        local item = items[itemID]
        if not item then return nil end
        return "item" .. itemID, nil, item[1], item[2], 1, "Armor", "Cloth", 1,
            item[3], 1, 10, item[4], 1, 2
    end,
    GetItemIDByGUID = function(guid) return tonumber(guid:match("Item%-(%d+)")) end,
}

-- Bag 0: slot 1 the chest, slot 2 the legs, slot 3 the sword, slots 4 and
-- 5 two wands.
local slots = { 1001, 1002, 1003, 1004, 1005 }
C_Container = {
    GetContainerItemID = function(_, slot) return slots[slot] end,
}

local targeting = false
SpellIsTargeting = function() return targeting end

local loot, lootSource = {}, nil
GetNumLootItems = function() return #loot end
GetLootSlotLink = function(slot) return ("|Hitem:%d::|h[x]|h"):format(loot[slot][1]) end
GetLootSlotInfo = function(slot) return "icon", "name", loot[slot][2] end
GetLootSourceInfo = function() return lootSource end

local prices = { [STRANGE_DUST] = 100, [LESSER_ASTRAL] = 1000, [SMALL_GLIMMERING] = 2000,
                 [GREATER_MAGIC] = 400 }

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

ns.db = {}
ns.Prices = { GetValue = function(_, itemID) return prices[itemID] end }
ns.Inventory = { GetBagCounts = function()
    return { [1001] = 1, [1002] = 1, [1003] = 1, [1004] = 1, [1005] = 1 }
end }

assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/DisenchantLedger.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/DisenchantLog.lua"))("Blackthornes_TS", ns)

local Disenchant, Log = ns.Disenchant, ns.DisenchantLog

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local SPELL = 13262

--- One disenchant, the way the game plays it out.
local function Disenchantment(opts)
    clock = clock + 60

    if opts.click then
        targeting = true
        Log:OnBagClick(0, opts.click)
        targeting = false
    end

    Log:OnCastSent("UNIT_SPELLCAST_SENT", "player", opts.name or "", "cast", opts.spell or SPELL)
    clock = clock + 1.5
    Log:OnCastSucceeded("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", opts.spell or SPELL)

    loot, lootSource = opts.loot or {}, opts.source
    clock = clock + 0.3
    Log:OnLootReady()
    Log:OnLootReady()   -- LOOT_OPENED follows LOOT_READY; it must not count twice
end

local function Casts(key)
    local band = Log:GetBand(key)
    return band and band.casts or 0
end

local CHEST_KEY = "2:armor:25"

print("\ntelling which item went in")

Disenchantment({ click = 1, loot = { { STRANGE_DUST, 5 } } })
check("a bag click names the item", Casts(CHEST_KEY) == 1)
check("found by the click, and counted once across both loot events", Log:GetTable().recent[1].from == "click")
check("chat says what it gave", Said("Disenchanted.-5 Strange Dust") ~= nil)
check("and how far along learning that kind of item is",
    Said("learning green armor, item level 21 to 25: 1 of 10") ~= nil)
check("a first disenchant is not a new find", Said("New find") == nil and #sounds == 0)

Disenchantment({ loot = { { STRANGE_DUST, 4 } }, source = "Item-1002-0-ABC" })
check("the loot window's source names the item", Casts(CHEST_KEY) == 2
    and Log:GetTable().recent[1].itemID == 1002 and Log:GetTable().recent[1].from == "loot")

Disenchantment({ name = "item1001", loot = { { STRANGE_DUST, 6 } } })
check("the cast's item name finds it in the bags", Casts(CHEST_KEY) == 3
    and Log:GetTable().recent[1].from == "name")

Disenchantment({ name = "item1001 of the Bear", loot = { { STRANGE_DUST, 6 } } })
check("a random-suffix name still finds it", Casts(CHEST_KEY) == 4)

-- The Disenchanting tab's running total for this session.
local sessionCount, sessionWorth = Log:GetSession()
check("the session tally counts each disenchant", sessionCount == 4)
check("and adds up what the materials are worth", sessionWorth == Disenchant:GetMaterialPrice(STRANGE_DUST) * 21)

-- A click aimed at an enchant, then a Disenchant with nothing to go on.
clock = clock + 60
targeting = true
Log:OnBagClick(0, 3)
targeting = false
Log:OnCastSent("UNIT_SPELLCAST_SENT", "player", "item1003", "cast", 7418)
Disenchantment({ loot = { { STRANGE_DUST, 5 } } })
check("a click for some other spell is not taken as the target", Casts("2:weapon:25") == 0)
check("the disenchant is counted as missed instead", Log:GetTable().missed == 1)
check("and says why", Log:GetTable().lastMiss == "the game did not say which item was disenchanted")

Disenchantment({ click = 1, loot = { { LINEN, 2 } } })
check("loot that is not enchanting materials is not recorded", Casts(CHEST_KEY) == 4)
check("but counted as missed", Log:GetTable().missed == 2)

-- Any other spell's loot is none of this module's business.
Disenchantment({ click = 1, spell = 2575, loot = { { STRANGE_DUST, 5 } } })
check("loot after some other spell is ignored", Casts(CHEST_KEY) == 4 and Log:GetTable().missed == 2)
check("a missed disenchant is not added to the session tally", (Log:GetSession()) == 4)

-- A value the game will not let us compare, as inside an instance.
local secret = setmetatable({}, { __eq = function() error("secret") end,
    __concat = function() error("secret") end })
local ok = pcall(Log.OnCastSent, Log, "UNIT_SPELLCAST_SENT", secret, secret, "cast", SPELL)
check("a secret unit is ignored, not an error", ok)

-- A loot link the game will not let us read: matching it raises.
local SECRET_LINK = "|Hitem:10940::|h[secret]|h"
local realMatch, realLink = string.match, GetLootSlotLink
string.match = function(text, ...)
    if text == SECRET_LINK then error("secret value") end
    return realMatch(text, ...)
end
GetLootSlotLink = function() return SECRET_LINK end
local missedBefore = Log:GetTable().missed
ok = pcall(Disenchantment, { click = 1, loot = { { STRANGE_DUST, 5 } } })
string.match, GetLootSlotLink = realMatch, realLink
check("a secret loot link is missed, not an error", ok and Log:GetTable().missed == missedBefore + 1
    and Casts(CHEST_KEY) == 4)

print("\nusing your results")

local outcomes, facts = Disenchant:GetOutcomes(1001)
check("with 4 recorded, the table is still used", facts.source == "table" and facts.casts == 4)
check("and says how many of yours there are", facts.key == CHEST_KEY)

-- Six more, one of which also gave a shard, to reach ten.
local before = #printed
for index = 1, 6 do
    local got = { { STRANGE_DUST, 5 } }
    if index == 1 then got[2] = { SMALL_GLIMMERING, 1 } end
    Disenchantment({ click = 2, loot = got })
end

check("a material not seen before from that kind of item is a new find",
    Said("New find:.-Small Glimmering Shard can come from green armor", before) ~= nil)
check("a disenchant worth well over the usual is lucky", Said("Lucky:", before) ~= nil)
check("reaching ten says it was learnt, with the odds",
    Said("Learned:.-green armor, item level 21 to 25 now uses your own results: Strange Dust 100%%, Small Glimmering Shard 10%%", before) ~= nil)
check("each of those shows on screen too", #flashed == 2
    and flashed[1]:find("New find") and flashed[2]:find("Learned"))
check("with a soft sound for the find and the fanfare for learning",
    #sounds == 2 and sounds[1] == 31578 and sounds[2] == 888)
check("after ten the count goes on without 'of 10'",
    Said("green armor, item level 21 to 25: 10 recorded", before) ~= nil)

print("\nnaming kinds of item")
check("the lowest band", Disenchant:DescribeKey("2:weapon:15") == "green weapon, item level 15 and below")
check("the highest band", Disenchant:DescribeKey("3:any:top") == "blue items, item level 56 and up")
check("a middle band", Disenchant:DescribeKey("4:any:50") == "purple items, item level 46 to 50")

outcomes, facts = Disenchant:GetOutcomes(1002)
check("at ten, your results are used", facts.source == "yours" and facts.casts == 10)
check("dust came every time", outcomes[1].itemID == STRANGE_DUST and outcomes[1].chance == 1)
check("with the counts you saw", outcomes[1].min == 4 and outcomes[1].max == 6)
check("the shard once in ten", outcomes[2].itemID == SMALL_GLIMMERING and outcomes[2].chance == 0.1)
check("essence never, so it is not listed", #outcomes == 2)

-- Dust every time, 5.1 on average at 100: 510. The shard turned up once in
-- ten beside the dust: 200 more on average.
check("the value follows your results", Disenchant:GetValue(1002) == 710)

check("a weapon of the same level is still on the table",
    select(2, Disenchant:GetOutcomes(1003)).source == "table")

print("\nan item that breaks differently from its row")

-- The table says a green weapon of item level 21 to 25 mostly gives Greater
-- Magic Essence (Forever's own); this wand gives Lesser Astral every time.
local wand = select(1, Disenchant:GetOutcomes(1004))
check("before any, the wand is on the table", wand[1].itemID == GREATER_MAGIC)

before = #printed
Disenchantment({ click = 4, loot = { { LESSER_ASTRAL, 1 } } })
Disenchantment({ click = 4, loot = { { LESSER_ASTRAL, 2 } } })
outcomes, facts = Disenchant:GetOutcomes(1004)
check("two of it are not yet enough", facts.source == "table" and not facts.byItem)

Disenchantment({ click = 4, loot = { { LESSER_ASTRAL, 1 } } })
outcomes, facts = Disenchant:GetOutcomes(1004)
check("at three, the wand uses what it gave", facts.source == "yours" and facts.byItem
    and facts.casts == 3)
check("Lesser Astral Essence every time", outcomes[1].itemID == LESSER_ASTRAL
    and outcomes[1].chance == 1 and #outcomes == 1)
check("with the counts it gave", outcomes[1].min == 1 and outcomes[1].max == 2)
check("the value follows it", Disenchant:GetValue(1004) == math.floor(1000 * 4 / 3 + 0.5)
    or math.abs(Disenchant:GetValue(1004) - 1000 * 4 / 3) < 1)
check("chat says it was learnt and why", Said("Learned:.-item1004 does not break the way the table says", before) ~= nil)
local learnedLines = 0
for index = before, #printed do
    if printed[index]:find("Learned:.-item1004") then learnedLines = learnedLines + 1 end
end
check("and says it once", learnedLines == 1)
check("the notes name this item", Disenchant:YoursPhrase(facts) == "your own 3 disenchants of this item")

local _, other = Disenchant:GetOutcomes(1005)
check("another wand of its row keeps the table", other.source == "table" and not other.byItem)

-- An item whose own results agree with its row keeps the bigger pool.
outcomes, facts = Disenchant:GetOutcomes(1002)
check("an item that agrees with its row keeps the row's results", facts.casts == 10 and not facts.byItem)

print("\nper item results from before they were kept")

ns.db = { disenchantLog = { bands = {}, missed = 0, recent = {
    { itemID = 1005, results = { [LESSER_ASTRAL] = 1 } },
    { itemID = 1005, results = { [LESSER_ASTRAL] = 2 } },
    { itemID = 1005, results = { [LESSER_ASTRAL] = 1 } },
} } }
check("the recent list fills them in", Log:GetItem(1005) and Log:GetItem(1005).casts == 3)
check("so that item learns from them at once", select(2, Disenchant:GetOutcomes(1005)).byItem == true)
check("the bands are left as they were", next(Log:GetTable().bands) == nil)

print("\nthree casts that only by luck lead with something else")

-- The sword's row mostly gives Greater Magic Essence. Two dust and one
-- essence in three is luck, not a different item: it stays on the table.
local function Casts(itemID, list)
    local recent = {}
    for _, results in ipairs(list) do
        recent[#recent + 1] = { itemID = itemID, results = results }
    end
    ns.db = { disenchantLog = { bands = {}, missed = 0, recent = recent } }
end

Casts(1003, { { [STRANGE_DUST] = 1 }, { [STRANGE_DUST] = 2 }, { [GREATER_MAGIC] = 1 } })
check("the table's likeliest came out once: still the table",
    select(2, Disenchant:GetOutcomes(1003)).source == "table")

local ten = {}
for i = 1, 8 do ten[i] = { [STRANGE_DUST] = 1 } end
ten[9], ten[10] = { [GREATER_MAGIC] = 1 }, { [GREATER_MAGIC] = 1 }
Casts(1003, ten)
check("ten that mostly give something else: its own results",
    select(2, Disenchant:GetOutcomes(1003)).byItem == true)

Casts(1003, { { [LESSER_ASTRAL] = 1 }, { [LESSER_ASTRAL] = 1 }, { [STRANGE_DUST] = 1 } })
check("three where the table's likeliest never came: its own results",
    select(2, Disenchant:GetOutcomes(1003)).byItem == true)

print("\nquiet in chat")

local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end }
check("results show in chat by default", Log:ChatOn() == true)
Log:SetChat(false)
check("the box unticked keeps them out", settings.disenchantChat == false and Log:ChatOn() == false)

local learnedBand = { casts = Disenchant.LEARN_AFTER, got = { [STRANGE_DUST] = { times = 10 } } }
local p0, f0, s0 = #printed, #flashed, #sounds
Log:Announce(1002, { [STRANGE_DUST] = 5 }, CHEST_KEY, learnedBand, 100, { SMALL_GLIMMERING }, nil)
Log:Miss("test")
check("with the box unticked nothing is said in chat", #printed == p0)
check("the screen notes still show", #flashed > f0)
check("and the sound still plays", #sounds > s0)
settings.disenchantNotes = false
f0, s0 = #flashed, #sounds
Log:Announce(1002, { [STRANGE_DUST] = 5 }, CHEST_KEY, learnedBand, 100, { SMALL_GLIMMERING }, nil)
check("Disenchants on Screen off: no note on screen", #flashed == f0)
check("the sound still plays without the note", #sounds > s0)
settings.disenchantNotes = nil

Log:SetChat(true)
p0 = #printed
Log:Announce(1002, { [STRANGE_DUST] = 5 }, CHEST_KEY, learnedBand, 100, nil, nil)
check("ticked again, the result is said in chat", Said("Disenchanted", p0 + 1) ~= nil)

print("\nat an Arcane Salvager")

-- The owner said build it, 2026-11-24: Salvager disenchants in their own
-- record, the plain one left alone.
local SALVAGER = 1263056
local function Place()
    Log:OnCastSucceeded("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", SALVAGER)
end
local function PlainSnapshot()
    local log = Log:GetTable()
    local band = log.bands["2:weapon:25"]
    local item = log.items[1004]
    return (band and band.casts or 0), (item and item.casts or 0), log.recent[1]
end

settings.salvagerApart = nil
Place()
check("with the box off, placing one changes nothing", (Log:SalvagerUp()) == false)
local bandBefore, itemBefore = PlainSnapshot()
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 } } })
local bandAfter, itemAfter = PlainSnapshot()
check("and the disenchant goes in the plain record as always",
    bandAfter == bandBefore + 1 and itemAfter == itemBefore + 1 and ns.db.salvagerLog == nil)

settings.salvagerApart = true
check("ticked, nothing is on until a Salvager is placed", (Log:SalvagerUp()) == false)
Place()
local up, byBuff = Log:SalvagerUp()
check("placing one yourself turns Salvager mode on", up == true and byBuff == false)

bandBefore, itemBefore = PlainSnapshot()
local recentBefore = select(3, PlainSnapshot())
local p1 = #printed
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 }, { SMALL_GLIMMERING, 1 } } })
bandAfter, itemAfter = PlainSnapshot()
check("a disenchant then goes in the Salvager record",
    Log:GetSalvagerItem(1004) and Log:GetSalvagerItem(1004).casts == 1
        and Log:GetSalvagerBand("2:weapon:25").casts == 1)
check("and the plain record is not touched", bandAfter == bandBefore and itemAfter == itemBefore
    and Log:GetTable().recent[1] == recentBefore)
check("chat starts with Salvager:", Said("Salvager:.-gave .-x2", p1 + 1) ~= nil
    and Said("Disenchanted", p1 + 1) == nil)
check("it still counts toward this session", (Log:GetSession()) > 0)

-- A Discord report, 2026-11-26: at a Salvager the lucky line and its sound
-- had stopped. One worth well over the usual is still lucky there, on the
-- plain value until there are enough Salvager disenchants to judge by.
local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end
local salvagerSaved = Copy(ns.db.salvagerLog)
local soundsBefore, flashedBefore = #sounds, #flashed
p1 = #printed
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 }, { SMALL_GLIMMERING, 4 } } })
check("a lucky Salvager disenchant says so in chat", Said("Lucky:", p1 + 1) ~= nil)
check("and on screen", #flashed == flashedBefore + 1 and flashed[#flashed]:find("Lucky disenchant") ~= nil)
check("with the soft sound", #sounds == soundsBefore + 1 and sounds[#sounds] == 31578)
p1 = #printed
soundsBefore = #sounds
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 1 } } })
check("an ordinary Salvager disenchant is not lucky", Said("Lucky:", p1 + 1) == nil
    and #sounds == soundsBefore)
-- A Discord report, 2026-12-01: at a Salvager the chat line gave the worth
-- only on a lucky one. Every Salvager line says it, like the plain line.
local ordinary = Said("Salvager:", p1 + 1)
check("an ordinary Salvager line says what it was worth",
    ordinary ~= nil and ordinary:find(", worth ") ~= nil)
ns.db.salvagerLog = salvagerSaved -- the counts below start from one

local plainValue = Disenchant:GetValue(1004)
local outcomes, sFacts = Disenchant:GetSalvagerOutcomes(1004)
check("with one, there are too few to show chances", outcomes == nil and sFacts.need == 4
    and sFacts.seen.got[GREATER_MAGIC].times == 1)

p1 = #printed
for n = 1, 4 do
    if n == 4 then
        -- A player asked, 2026-12-02: the Salvager line never said when its
        -- chances were learned, so nothing ever looked different.
        check("before the fifth, no Learned line", Said("Learned:", p1 + 1) == nil)
        p1 = #printed
    end
    Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 3 } } })
end
local learnedLine = Said("Learned:", p1 + 1)
check("the fifth Salvager disenchant says its chances are learned",
    learnedLine ~= nil and learnedLine:find("Greater Magic", 1, true) ~= nil
        and learnedLine:find("100%", 1, true) ~= nil)
check("with a note on screen", flashed[#flashed]:find("Learned:", 1, true) ~= nil)
local atFive = Copy(ns.db.salvagerLog)
p1 = #printed
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 3 } } })
check("the sixth says nothing more", Said("Learned:", p1 + 1) == nil)
ns.db.salvagerLog = atFive -- the checks below count from five
outcomes, sFacts = Disenchant:GetSalvagerOutcomes(1004)
check("after five, the item's own Salvager chances show", outcomes ~= nil and sFacts.byItem == true
    and sFacts.casts == 5 and outcomes[1].itemID == GREATER_MAGIC and outcomes[1].chance == 1)
local salvagerValue = Disenchant:GetSalvagerValue(1004)
check("its value comes from them", salvagerValue and salvagerValue > plainValue)
check("prices elsewhere stay on plain chances", Disenchant:GetValue(1004) == plainValue)

clock = clock + Log.SALVAGER_IDLE + 1
check("ten minutes with no disenchant ends it", (Log:SalvagerUp()) == false)
bandBefore = PlainSnapshot()
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 1 } } })
check("and the next one is plain again", PlainSnapshot() == bandBefore + 1
    and Log:GetSalvagerItem(1004).casts == 5)

-- Forever may number the placing cast differently: its name still counts.
local savedSpellName = C_Spell
C_Spell = { GetSpellName = function(id) return id == 4242 and "Place Arcane Salvager" or nil end }
Log:OnCastSucceeded("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 4242)
check("a spell named for the Salvager turns it on too", (Log:SalvagerUp()) == true)
check("and /bts delog can name it", Log.lastSpell and Log.lastSpell.id == 4242)
Log:StopSalvager()
Log:OnCastSucceeded("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 7418)
check("some other spell does not", (Log:SalvagerUp()) == false)
C_Spell = savedSpellName

Place()
Log:OnZoneChanged()
check("a new zone ends it", (Log:SalvagerUp()) == false)

Place()
Log:StopSalvager()
check("so does Stop", (Log:SalvagerUp()) == false)

-- If the game gives a buff near a Salvager, it is read at each disenchant.
local savedAuras = C_UnitAuras
local buffs = {}
C_UnitAuras = { GetAuraDataByIndex = function(_, index) return buffs[index] end }
buffs = { { name = "Well Fed", spellId = 1 }, { name = "Arcane Salvager", spellId = 99 } }
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 } } })
check("a Salvager buff counts with no cast", Log:GetSalvagerItem(1004).casts == 6)
up, byBuff = Log:SalvagerUp()
check("and says it came from the buff", up == true and byBuff == true)
check("the buffs are kept for /bts delog", Log.lastAuras and Log.lastAuras[2].name == "Arcane Salvager")

-- The buff the game really gives (seen in game 2026-11-24).
Log:StopSalvager()
buffs = { { name = "Campfire Nearby", spellId = 1283391 }, { name = "Boosted Disenchanting", spellId = 1283701 } }
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 } } })
check("Boosted Disenchanting counts as the Salvager's buff", Log:GetSalvagerItem(1004).casts == 7
    and select(2, Log:SalvagerUp()) == true)
buffs = { { name = "Campfire Nearby", spellId = 1283391 } }
check("a campfire alone does not", Log._SalvagerBuff(buffs) == false)

buffs = { { name = "Well Fed", spellId = 1 } }
bandBefore = PlainSnapshot()
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 1 } } })
check("walking away from it makes the next one plain", PlainSnapshot() == bandBefore + 1
    and Log:GetSalvagerItem(1004).casts == 7 and (Log:SalvagerUp()) == false)

-- Walking away with no disenchant after (seen in game 2026-11-24: the
-- purple line stayed on in Orgrimmar, the buff long gone).
buffs = { { name = "Boosted Disenchanting", spellId = 1283701 } }
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 } } })
check("the buff turns Salvager mode on again", (Log:SalvagerUp()) == true)
buffs = { { name = "Well Fed", spellId = 1 } }
check("once the buff is gone the purple line goes, with no disenchant", (Log:SalvagerUp()) == false)

buffs = { { name = "Boosted Disenchanting", spellId = 1283701 } }
Disenchantment({ click = 4, loot = { { GREATER_MAGIC, 2 } } })
buffs = { { name = "Well Fed", spellId = 1 } }
local savedUI, refreshed = ns.UI, 0
ns.UI = { RefreshActiveTab = function() refreshed = refreshed + 1 end }
Log:OnAurasChanged(nil, "player")
check("losing the buff redraws the tab by itself", refreshed > 0)
ns.UI = savedUI

buffs = { { name = secret, spellId = secret } }
local okSecret = pcall(Log.CheckSalvager, Log)
check("a secret buff is skipped, not an error", okSecret)
C_UnitAuras = savedAuras

local p2 = #printed
Log._Report("")
check("/bts delog prints the buffs at the last disenchant", Said("buffs at the last disenchant", p2 + 1) ~= nil)
check("and the Salvager count", Said("Salvager: 9 recorded apart", p2 + 1) ~= nil)


print("\nold plain results (Settings: Plain Disenchant Results)")
do
    local db = ns.db
    local keepPlain, keepSalv = db.disenchantLog, db.salvagerLog
    db.disenchantLog = {
        bands = { ["2:weapon:25"] = { casts = 3, got = { [10940] = { times = 3, total = 7, min = 1, max = 4 } } } },
        items = { [777] = { casts = 3, got = { [10940] = { times = 3, total = 7, min = 1, max = 4 } } } },
        recent = { { itemID = 777, results = { [10940] = 2 }, at = 50 } },
        missed = 1,
    }
    db.salvagerLog = {
        bands = { ["2:weapon:25"] = { casts = 2, got = { [10940] = { times = 2, total = 6, min = 2, max = 5 },
            [10938] = { times = 1, total = 1, min = 1, max = 1 } } } },
        items = {},
        recent = { { itemID = 778, results = { [10940] = 3 }, at = 60 } },
    }
    check("the plain count is every recorded cast", Log:PlainCount() == 3)
    local v = Log.version or 0
    check("move says how many it moved", Log:MovePlainToSalvager() == 3)
    local band = db.salvagerLog.bands["2:weapon:25"]
    check("casts add up in the Salvager record", band.casts == 5)
    check("times and totals add up", band.got[10940].times == 5 and band.got[10940].total == 13)
    check("lowest and highest counts join", band.got[10940].min == 1 and band.got[10940].max == 5)
    check("a material only Salvager had stays", band.got[10938].times == 1)
    check("per item results move too", db.salvagerLog.items[777].casts == 3)
    check("recent lists join, newest first", db.salvagerLog.recent[1].at == 60 and db.salvagerLog.recent[2].at == 50)
    check("the plain record is empty after", db.disenchantLog == nil and Log:PlainCount() == 0)
    check("prices are worked out again", (Log.version or 0) > v)
    check("with nothing left, a second move does nothing", Log:MovePlainToSalvager() == 0
        and db.salvagerLog.bands["2:weapon:25"].casts == 5)

    db.disenchantLog = { bands = { a = { casts = 4, got = {} } }, items = {}, recent = {} }
    check("clear says how many it cleared", Log:ClearPlain() == 4)
    check("clear empties the plain record", db.disenchantLog == nil)
    check("and leaves Salvager results alone", db.salvagerLog.bands["2:weapon:25"].casts == 5)
    check("clear with nothing there does nothing", Log:ClearPlain() == 0)

    db.disenchantLog, db.salvagerLog = keepPlain, keepSalv
end

settings.salvagerApart = nil
ns.Config = nil

C_Item, C_Container, GetTime, CreateFrame = saved.C_Item, saved.C_Container, saved.GetTime, saved.CreateFrame
SpellIsTargeting, GetNumLootItems = saved.SpellIsTargeting, saved.GetNumLootItems
GetLootSlotLink, GetLootSlotInfo, GetLootSourceInfo =
    saved.GetLootSlotLink, saved.GetLootSlotInfo, saved.GetLootSourceInfo
UIErrorsFrame, PlaySound, SOUNDKIT = saved.UIErrorsFrame, saved.PlaySound, saved.SOUNDKIT

print(("\n%d check(s) passed\n"):format(checks))
