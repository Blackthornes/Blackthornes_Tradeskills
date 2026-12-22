-- Items sold in a trade with another player count as sales
-- (Logic/TradeSales.lua), acted out event by event:
--
--   1. A fair trade counts by itself and lands in Profit by Method.
--   2. An odd one waits, with its reason, until the player marks it.
--   3. A cancelled trade, one of your own characters, gold with no item and
--      an item with no gold are never written down.
--   4. The switch counts the fair ones that wait; off changes nothing.
--   5. Nothing is written when the character's GUID can't be read.

local failures, checks = 0, 0
local function check(label, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(("  FAIL  %-60s got %s, wanted %s"):format(label, tostring(got), tostring(want)))
    end
end

local globals = { "time", "UnitName", "UnitGUID", "GetMoney", "GetTradePlayerItemInfo", "GetTradePlayerItemLink",
    "GetTradeTargetItemInfo", "GetTradeTargetItemLink", "GetPlayerTradeMoney", "GetTargetTradeMoney",
    "GetUnitName", "ERR_TRADE_COMPLETE", "ERR_TRADE_CANCELLED", "issecretvalue", "C_Timer" }
local before = {}
for _, name in ipairs(globals) do before[name] = _G[name] end

local DAY = 86400
local now = 10000000
time = function() return now end

local ME, ALT, BUYER, OTHER = "Player-1-AAAA", "Player-1-BBBB", "Player-1-CCCC", "Player-1-DDDD"
local BAG, POTION, CLOAK, LINEN, THREAD, HERB, MYSTERY, SWORD = 1, 2, 3, 4, 5, 6, 7, 8

local ns = {}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
local events = {}
ns.RegisterEvent = function(owner, event, fn)
    events[event] = events[event] or {}
    table.insert(events[event], { owner, fn })
    return true
end
local function Fire(event, ...)
    for _, handler in ipairs(events[event] or {}) do handler[2](handler[1], event, ...) end
end

local settings, me = { countFairTrades = true }, ME
ns.Config = {
    GetRealmKey = function() return "Realm-Horde" end,
    GetCharacterKey = function() return me end,
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
}
ns.Util = {}
ns.GoldLog = { IsOwnCharacter = function(_, name) return name == "Alty Mcalt" end }
ns.db = {
    characters = {
        [ME] = { recipes = { [100] = { recipeID = 100, outputItemID = BAG } } },
        [ALT] = { name = "Alty" },
    },
    craftedCosts = { ["Realm-Horde"] = {
        [BAG] = { cost = 1000, at = now - 500 }, [POTION] = { cost = 400, at = now - 500 },
    } },
}
ns.Mail = { GetLedger = function() return { entries = {} } end, NameIndex = function() return {} end,
    SuffixName = function(_, name) return name:find(" of the ") and name or nil end }
local prices = { [BAG] = 2000, [POTION] = 760, [CLOAK] = 10000, [LINEN] = 100, [THREAD] = 200, [HERB] = 50, [SWORD] = 6000 }
ns.Prices = { GetLinkValue = function(_, link)
    return prices[tonumber(tostring(link):match("item:(%d+)"))]
end }
-- Red Linen Bag: 8 linen at 1s and a 2s thread.
ns.Cost = { GetCraftCost = function() return {
    priceable = true, total = 1000, perUnit = 1000,
    reagents = { { itemID = LINEN, quantity = 8, lineCost = 800 }, { itemID = THREAD, quantity = 1, lineCost = 200 } },
} end }
ns.Recipes = { GetAny = function() end }

for _, file in ipairs({ "Logic/CraftedCost.lua", "Logic/MethodProfit.lua", "Logic/TradeSales.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
end
local TS, MP = ns.TradeSales, ns.MethodProfit
TS:OnEnable()

-- The trade window.
local mine, theirs, theirGold, myGold, purse, who, whoGUID = {}, {}, 0, 0, 50000, "Maren Duskhollow", BUYER
UnitName = function(unit) if unit == "NPC" then return who end return "Me" end
UnitGUID = function(unit) if unit == "NPC" then return whoGUID end return ME end
GetMoney = function() return purse end
GetPlayerTradeMoney = function() return myGold end
GetTargetTradeMoney = function() return theirGold end
local function Info(side) return function(slot) local i = side()[slot] if i then return i[3] or "Item", 1, i[2] end end end
local function Link(side) return function(slot) local i = side()[slot]
    if i then return ("|cffffffff|Hitem:%d::::|h[%s]|h|r"):format(i[1], i[3] or "Item") end end end
GetTradePlayerItemInfo, GetTradePlayerItemLink = Info(function() return mine end), Link(function() return mine end)
GetTradeTargetItemInfo, GetTradeTargetItemLink = Info(function() return theirs end), Link(function() return theirs end)
ERR_TRADE_COMPLETE, ERR_TRADE_CANCELLED = "Trade complete.", "Trade cancelled."
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function RunTimers() local due = timers timers = {} for _, fn in ipairs(due) do fn() end end

local function List() return TS:List() end
local function Last() return List()[#List()] end

--- One trade, start to end. opts: cancel, late (the gold comes after the
--- window has closed), quiet (no message), guid = false, name.
local function Trade(items, gold, got, opts)
    opts = opts or {}
    who, whoGUID = opts.name or "Maren Duskhollow", opts.guid
    if opts.guid == nil then whoGUID = BUYER elseif opts.guid == false then whoGUID = nil end
    mine, theirs, theirGold, myGold = {}, {}, 0, 0
    Fire("TRADE_SHOW")
    mine, theirs, theirGold, myGold = items, got or {}, gold, opts.paid or 0
    Fire("TRADE_ACCEPT_UPDATE", 1, 0)
    if opts.cancel then
        Fire("TRADE_ACCEPT_UPDATE", 0, 0)
        Fire("TRADE_CLOSED")
        Fire("UI_INFO_MESSAGE", 225, ERR_TRADE_CANCELLED)
    else
        Fire("TRADE_ACCEPT_UPDATE", 1, 1)
        if opts.reread then
            -- The gold is in and the window empty when it is read once more.
            purse = purse + gold
            mine, theirs, theirGold, myGold = {}, {}, 0, 0
            Fire("TRADE_ACCEPT_UPDATE", 1, 1)
            purse = purse - gold
        end
        if opts.released then Fire("TRADE_ACCEPT_UPDATE", 0, 0) end
        if opts.slow then
            purse = purse + gold
            Fire("PLAYER_MONEY")
            opts.slow()
            gold = 0
        end
        if not opts.quiet then Fire("UI_INFO_MESSAGE", 226, ERR_TRADE_COMPLETE) end
        -- The window empties as it closes.
        mine, theirs, theirGold, myGold = {}, {}, 0, 0
        if not opts.late and not opts.slow then purse = purse + gold - (opts.paid or 0) Fire("PLAYER_MONEY") end
        Fire("TRADE_CLOSED")
        Fire("TRADE_CLOSED")
        if opts.late then purse = purse + gold - (opts.paid or 0) Fire("PLAYER_MONEY") end
    end
    RunTimers()
end

-- 1. Fair.
Trade({ { BAG, 2 } }, 3000)
check("a fair trade is written down once", #List(), 1)
local entry = Last()
check("and counts", entry.s, "counted")
check("with no reason", entry.why, nil)
check("the gold", entry.g, 3000)
check("who bought it", entry.nm, "Maren Duskhollow")
check("your character's GUID", entry.w, ME)
check("what they cost to make", entry.items[1].c, 2000)
check("and what they sell for", entry.items[1].v, 4000)
local s = MP:Summary(0, now + 1)
check("Profit by Method: under Crafted", s.methods.crafted.income, 3000)
check("no cut and no deposit off it", s.methods.crafted.profit, 1000)
check("how many were traded", s.methods.crafted.traded, 2)
check("on the item", s.methods.crafted.list[1].traded, 2)
check("and what trades brought in", s.total.tradedIn, 3000)
check("a period without it is empty", MP:Summary(now + 1, now + 2).total.income, 0)
check("another character sold nothing", MP:Summary(0, now + 1, { who = ALT }).total.income, 0)
check("the one who did", MP:Summary(0, now + 1, { who = ME }).total.income, 3000)

Trade({ { BAG, 1 } }, 1500, nil, { late = true })
check("gold that lands after the window closes", #List(), 2)

-- 3. Never written down.
Trade({ { BAG, 1 } }, 1500, nil, { cancel = true })
check("a cancelled trade", #List(), 2)
Trade({ { BAG, 1 } }, 1500, nil, { quiet = true })
check("no word that it went through", #List(), 2)
purse = purse + 1500
Fire("PLAYER_MONEY")
check("and gold from elsewhere later doesn't make it one", #List(), 2)
Trade({ { BAG, 1 } }, 1500, nil, { guid = ALT, name = "Alty Mcalt" })
check("your own character, by GUID", #List(), 2)
Trade({ { BAG, 1 } }, 1500, nil, { guid = false, name = "Alty Mcalt" })
check("your own character, by name when the GUID can't be read", #List(), 2)
Trade({}, 5000)
check("gold with no item", #List(), 2)
Trade({ { BAG, 1 } }, 0)
check("an item with no gold", #List(), 2)
Trade({ { BAG, 1 } }, 1500, nil, { paid = 100 })
check("you paid too", #List(), 2)
me = "Bob-Realm"
Trade({ { BAG, 1 } }, 1500)
check("a character with no GUID read", #List(), 2)
me = ME
issecretvalue = function(value) return value == 1500 end
Trade({ { BAG, 1 } }, 1500)
issecretvalue = nil
check("an amount the client keeps secret", #List(), 2)

-- A change after the first accept: what was there at the last accept counts.
mine, theirs, theirGold, myGold, who, whoGUID = { { BAG, 1 } }, {}, 1500, 0, "Maren Duskhollow", BUYER
Fire("TRADE_SHOW")
Fire("TRADE_ACCEPT_UPDATE", 1, 0)
theirGold = 1800
Fire("TRADE_ACCEPT_UPDATE", 0, 0)
Fire("TRADE_ACCEPT_UPDATE", 0, 1)
Fire("TRADE_ACCEPT_UPDATE", 1, 1)
purse = purse + 1800
Fire("PLAYER_MONEY")
Fire("UI_INFO_MESSAGE", 226, ERR_TRADE_COMPLETE)
Fire("TRADE_CLOSED")
check("gold changed before the last accept", Last().g, 1800)

-- 2. Odd ones.
local function Why(label, want, items, gold, got, opts)
    local count = #List()
    Trade(items, gold, got, opts)
    check(label .. ": written down", #List(), count + 1)
    check(label .. ": the reason", Last().why, want)
    check(label .. ": waits or counts", Last().s, want == nil and "counted" or nil)
end
Why("under what it cost to make", "cost", { { POTION, 5 } }, 1000)
check("its words", TS:ReasonText(Last()), "Maren Duskhollow paid less than it cost to make")
Why("at what it cost to make", nil, { { POTION, 5 } }, 2000)
Why("over 3 times the auction price", "more", { { POTION, 5 } }, 11401)
Why("at 3 times", nil, { { POTION, 5 } }, 11400)
Why("no cost known, under half the auction price", "less", { { CLOAK, 1 } }, 4999)
Why("no cost known, at half", nil, { { CLOAK, 1 } }, 5000)
Why("no cost and no price", "unknown", { { MYSTERY, 1 } }, 5000)
Why("they gave an item too", "gave", { { BAG, 1 } }, 1500, { { HERB, 3 } })
check("and which item", Last().got[1].id .. "x" .. Last().got[1].n, HERB .. "x3")
prices[BAG] = nil
Why("a cost but no price skips the 3 times line", nil, { { BAG, 1 } }, 90000)
prices[BAG] = 2000

-- Bought at auction and sold on: flipped, not judged by what it cost to make.
MP:NoteBought(SWORD, 1, 5000)
Why("bought at auction, sold at a small loss", nil, { { SWORD, 1 } }, 4000)
check("goes under Flipped", MP:Summary(0, now + 1).methods.flipped.cost, 5000)

-- Several items share the gold by what each is worth.
Why("several items", nil, { { CLOAK, 1 }, { BAG, 1 }, { BAG, 1 } }, 10001)
check("the same item twice is one line", #Last().items, 2)
local shares = TS:Shares(Last())
check("the cloak's part", shares[1], 7144)
check("the rest", shares[2], 10001 - 7144)

-- Spare materials handed back with the goods are not sold to them.
Trade({}, 0, { { LINEN, 20 } }, { guid = OTHER, name = "Orsin Galebrook" })
Why("the bag and the spare linen", nil, { { BAG, 1 }, { LINEN, 12 } }, 2000, nil,
    { guid = OTHER, name = "Orsin Galebrook" })
check("only the bag is sold", #Last().items, 1)
check("for all of the gold", TS:Shares(Last())[1], 2000)
check("and the linen used came off its cost", Last().items[1].c, 200)
do
    local kept = #List()
    Trade({}, 0, { { LINEN, 5 } }, { guid = OTHER, name = "Orsin Galebrook" })
    Trade({ { LINEN, 5 } }, 100, nil, { guid = OTHER, name = "Orsin Galebrook" })
    check("all of it handed back is no sale", #List(), kept)
end

-- Bought, and no price known now: next to nothing for it is not fair.
prices[SWORD] = nil
Why("a sword worth 50s for a copper", "unknown", { { SWORD, 1 } }, 1)
Why("and for a fair sum", nil, { { SWORD, 1 } }, 4500)
prices[SWORD] = 6000

-- The last name, when only the longer call gives it.
GetUnitName = function() return "Maren Duskhollow" end
Trade({ { BAG, 1 } }, 1500, nil, { name = "Maren" })
check("the buyer's first and last name", Last().nm, "Maren Duskhollow")
GetUnitName = function() return "Марен Закатная" end
Trade({ { BAG, 1 } }, 1500, nil, { name = "Марен" })
check("in any alphabet", Last().nm, "Марен Закатная")
GetUnitName = nil

-- The buyer handed over the linen first, thread was yours.
Trade({}, 0, { { LINEN, 8 } }, { guid = OTHER, name = "Orsin Galebrook" })
Why("a tip for work on their materials", nil, { { BAG, 1 } }, 500, nil, { guid = OTHER, name = "Orsin Galebrook" })
check("only the thread is left of the cost", Last().items[1].c, 200)
Why("the same linen isn't taken off twice", "cost", { { BAG, 1 } }, 500, nil,
    { guid = OTHER, name = "Orsin Galebrook" })
Trade({}, 0, { { LINEN, 8 } }, { guid = OTHER, name = "Orsin Galebrook" })
now = now + 3601
Why("materials from over an hour ago", "cost", { { BAG, 1 } }, 500, nil, { guid = OTHER, name = "Orsin Galebrook" })
Trade({}, 0, { { LINEN, 8 } }, { guid = OTHER, name = "Orsin Galebrook" })
Why("another player's materials", "cost", { { BAG, 1 } }, 500)

-- Marks.
local waiting = TS:Waiting()
entry = Last()
local income = MP:Summary(0, now + 1).total.income
TS:Mark(entry, "counted")
check("Count as Sale: one fewer waits", TS:Waiting(), waiting - 1)
check("and its gold counts", MP:Summary(0, now + 1).total.income, income + 500)
TS:Mark(entry, "out")
check("Leave Out: its gold doesn't", MP:Summary(0, now + 1).total.income, income)
local groups = TS:Groups(0, now + 1)
check("it is in the left out group", groups.out[1], entry)
check("newest first", groups.counted[1].t >= groups.counted[#groups.counted].t, true)
check("a period keeps the others out", #TS:Groups(now + 1, now + 2).counted, 0)

-- 4. The switch.
TS:SetCountsFair(false)
check("off changes nothing counted", MP:Summary(0, now + 1).total.income, income)
Trade({ { BAG, 1 } }, 1500)
check("off: a fair trade waits", Last().s, nil)
check("with no reason shown", TS:ReasonText(Last()), nil)
local fair, odd = Last(), TS:Waiting()
TS:SetCountsFair(true)
check("on counts it", fair.s, "counted")
check("and leaves the odd ones waiting", TS:Waiting(), odd - 1)
check("and what the player left out", entry.s, "out")

check("the Character menu lists who sold in a trade", (function()
    ns.Util.CharacterName = function() return "Me" end
    local sellers = MP:Sellers()
    return #sellers == 1 and sellers[1].key
end)(), ME)

-- Two copies of one item with other random suffixes are two items.
Trade({ { SWORD, 1, "Item of the Bear" }, { SWORD, 1, "Item of the Owl" }, { SWORD, 1, "Item of the Owl" } }, 18000)
check("two suffixes are two items", #Last().items, 2)
check("the second by its whole name", Last().items[2].nm, "Item of the Owl")
check("the same one twice is one", Last().items[2].n, 2)
Trade({ { SWORD, 1 } }, 6000)
check("a plain item keeps no name", Last().items[1].nm, nil)

-- The game may take both presses back as the trade goes through.
local count = #List()
Trade({ { SWORD, 1 } }, 6000, nil, { released = true })
check("presses let go at the end still count", #List(), count + 1)

count = #List()
Trade({ { SWORD, 1 } }, 6000, nil, { reread = true })
check("a last look at an empty window loses nothing", #List(), count + 1)

-- Other gold that comes in between two presses is not the trade's.
count = #List()
who, whoGUID, mine, theirs, theirGold, myGold = "Maren Duskhollow", BUYER, { { SWORD, 1 } }, {}, 6000, 0
Fire("TRADE_SHOW")
Fire("TRADE_ACCEPT_UPDATE", 1, 0)
purse = purse + 7000
Fire("TRADE_ACCEPT_UPDATE", 1, 1)
Fire("UI_INFO_MESSAGE", 226, ERR_TRADE_COMPLETE)
check("the trade waits for its own gold", #List(), count)
purse = purse + 6000
Fire("PLAYER_MONEY")
check("and is kept when that comes", #List(), count + 1)
Fire("TRADE_CLOSED")
RunTimers()

-- A side the client could not read is no place to keep a trade.
local realmKey = ns.Config.GetRealmKey
ns.Config.GetRealmKey = function() return "Realm-Neutral" end
Trade({ { SWORD, 1 } }, 6000)
check("nothing is kept under an unread side", #List(), 0)
ns.Config.GetRealmKey = realmKey

-- A trade made while a vendor's window is open, its buyback list full: the
-- item gone and the gold in are the trade's, not one more sale to the vendor.
do
    local inBags = { [SWORD] = 3, [HERB] = 2 }
    ns.Inventory = { InvalidateBagCounts = function() end, GetBagCounts = function()
        local copy = {}
        for id, n in pairs(inBags) do copy[id] = n end
        return copy
    end }
    ns.Util.GetVendorSellPrice = function() return 500 end
    local full = {}
    for i = 1, MP.BUYBACK_SIZE do full[i] = { itemID = 1000 + i, quantity = 1, price = 10 } end
    MP:OnEnable()
    MP.leftVendor, MP.buybackSeen = nil, nil
    MP:NoteBuyback(full, true)

    local function Vendored() return MP:Summary(0, now + 1).methods.vendored.n end
    local vendored, trades = Vendored(), #List()
    inBags[SWORD] = 2
    Trade({ { SWORD, 1 } }, 6000)
    RunTimers()
    check("at a vendor, the trade is kept", #List(), trades + 1)
    check("and is no sale to the vendor", Vendored(), vendored)

    inBags[HERB], purse = 1, purse + 500
    Fire("PLAYER_MONEY")
    RunTimers()
    check("a real sale to the vendor after it still counts", Vendored(), vendored + 1)

    -- The message late: the gold was looked at first. The next sale to the
    -- vendor must still be seen.
    inBags[SWORD] = 2
    Trade({ { SWORD, 1 } }, 6000, nil, { slow = function() inBags[SWORD] = 1 RunTimers() end })
    local sofar = Vendored()
    inBags[HERB], purse = 0, purse + 500
    Fire("PLAYER_MONEY")
    RunTimers()
    check("a late message hides no sale to the vendor", Vendored(), sofar + 1)
    inBags[SWORD], vendored = 2, Vendored() - 1
    MP.buybackSeen = nil
    MP:NoteBuyback(full, true)

    -- One of your own characters: no sale at all.
    trades, inBags[SWORD] = #List(), 1
    Trade({ { SWORD, 1 } }, 6000, nil, { guid = ALT })
    RunTimers()
    check("your own character's trade is no vendor sale", Vendored() == vendored + 1 and #List() == trades, true)
    MP.buybackSeen, ns.Inventory = nil, nil
end

-- Kept 400 days.
now = now + 401 * DAY
TS:Prune()
check("old trades go", #List(), 0)

for _, name in ipairs(globals) do _G[name] = before[name] end
if failures > 0 then error(("tradesales: %d of %d failed"):format(failures, checks), 0) end
print(("  tradesales: all %d checks passed"):format(checks))
