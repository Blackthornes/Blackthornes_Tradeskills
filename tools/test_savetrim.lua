-- Goblin and other realms' prices trimmed and packed like your own
-- (speed and save check, 2026-12-15, items 5 and 12).
--
-- What must hold:
--   1. Remove Old Prices (Prices:Prune, also run at login) drops items not
--      seen for 21 days from the goblin house's table and from every other
--      realm's table too, never a fresh one. What it drops on another realm
--      is exactly what that realm's own login would drop before anything
--      read it, so nothing a player could still see is lost.
--   2. A stranded "UnknownRealm-<side>" bucket not yet folded back in is
--      never touched.
--   3. Scrub clears prices nothing could pay from every table.
--   4. The logout pass packs goblin histories and trends.
--   5. Keep Price History For tidies goblin readings too, never your items.
--   6. Reading an item's trend (the Prices tab's Trend sort) leaves a packed
--      trend packed, with the same number as before.
--   7. A trend or history of whole numbers packs without being read back;
--      one with other numbers is still read back.

time = time or os.time

local DAY, HOUR = 86400, 3600
local now = 1790000000 - (1790000000 % DAY) + 20 * HOUR
local oldTime, oldTimer = time, C_Timer
time = function() return now end
C_Timer = nil

local failures = 0
local function check(label, got, want)
    if got ~= want then
        failures = failures + 1
        print(("  FAIL  %-60s got %s, want %s"):format(label, tostring(got), tostring(want)))
    else
        print(("  ok    %-60s %s"):format(label, tostring(got)))
    end
end

local realm, other, stranded = "Forever-Horde", "Elsewhere-Alliance", "UnknownRealm-Horde"
local current = realm
local atGoblins = false

local ns = {}
ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = {
    Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
    Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
    FormatMoney = function(c) return tostring(c) end,
    FormatAge = function() return "" end,
    HasFunction = function() return false end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
    Comma = function(n) return tostring(n) end,
}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local events = {}
ns.RegisterEvent = function(_, event, fn) events[event] = fn end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Config = {
    Get = function() return nil end,
    GetRealmKey = function() return current end,
    GetHomePriceTable = function()
        ns.db.prices[current] = ns.db.prices[current] or {}
        return ns.db.prices[current]
    end,
    GetPriceTable = function(self)
        if not atGoblins then return self:GetHomePriceTable() end
        ns.db.neutralPrices[current] = ns.db.neutralPrices[current] or {}
        return ns.db.neutralPrices[current]
    end,
}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/TidyUp.lua"))("Blackthornes_TS", ns)
local P, TidyUp = ns.Prices, ns.TidyUp

local OLD = now - 30 * DAY
local FRESH = now - HOUR

local function Fresh() return { market = 100, seen = FRESH } end
local function Old() return { market = 100, seen = OLD } end

local function Reset()
    ns.db = {
        prices = {
            [realm] = { [1] = Fresh(), [2] = Old() },
            [other] = { [11] = Fresh(), [12] = Old(), [13] = { market = 5 } },
            [stranded] = { [21] = Old() },
        },
        neutralPrices = {
            [realm] = { [31] = Fresh(), [32] = Old() },
            [other] = { [41] = Fresh(), [42] = Old() },
            [stranded] = { [51] = Old() },
        },
        myPrices = {}, favouritePrices = {}, lastPosted = {},
    }
end

--------------------------------------------------------------------------------
print("\nRemove Old Prices on every table")
--------------------------------------------------------------------------------

Reset()
local removed = P:Prune()
check("your realm's old item goes", ns.db.prices[realm][2], nil)
check("your realm's fresh item stays", ns.db.prices[realm][1] ~= nil, true)
check("goblin old item goes", ns.db.neutralPrices[realm][32], nil)
check("goblin fresh item stays", ns.db.neutralPrices[realm][31] ~= nil, true)
check("another realm's old item goes", ns.db.prices[other][12], nil)
check("another realm's fresh item stays", ns.db.prices[other][11] ~= nil, true)
check("another realm's goblin old item goes", ns.db.neutralPrices[other][42], nil)
check("another realm's goblin fresh item stays", ns.db.neutralPrices[other][41] ~= nil, true)
check("a stranded bucket is left alone", ns.db.prices[stranded][21] ~= nil, true)
check("its goblin bucket too", ns.db.neutralPrices[stranded][51] ~= nil, true)
check("the count is every item removed", removed, 5)

-- Once folded back in, a stranded bucket is just another realm's table.
Reset()
ns.db.blankRealmFolded = { [stranded] = { into = realm, at = now } }
P:Prune()
check("a folded stranded bucket is trimmed", ns.db.prices[stranded][21], nil)
ns.db.blankRealmFolded = nil

-- What goes on another realm is what that realm's own login drops first.
Reset()
local before = {}
for id in pairs(ns.db.prices[other]) do before[id] = true end
current = other
local function OnlyHere()
    -- the old rule, this realm's table alone
    local t, gone = ns.db.prices[other], {}
    for id, record in pairs(t) do
        if (record.seen or 0) < now - 21 * DAY then gone[id] = true end
    end
    return gone
end
local wouldGo = OnlyHere()
current = realm
P:Prune()
local same = true
for id in pairs(before) do
    local gone = ns.db.prices[other][id] == nil
    if gone ~= (wouldGo[id] == true) then same = false end
end
check("another realm loses only what its login would", same, true)

-- At the goblin house the home table is still trimmed.
Reset()
atGoblins = true
P:Prune()
atGoblins = false
check("at the goblins your side's old item still goes", ns.db.prices[realm][2], nil)
check("and the goblin one", ns.db.neutralPrices[realm][32], nil)

--------------------------------------------------------------------------------
print("\nScrub on every table")
--------------------------------------------------------------------------------

Reset()
local HUGE = P.MAX_CREDIBLE_COPPER * 4
ns.db.neutralPrices[realm][33] = { market = HUGE, seen = FRESH }
ns.db.neutralPrices[realm][34] = { market = 100, min = HUGE, seen = FRESH }
ns.db.prices[other][14] = { market = HUGE, seen = FRESH }
local dropped, cleared = P:Scrub()
check("goblin price nobody could pay goes", ns.db.neutralPrices[realm][33], nil)
check("goblin figure nobody could pay is cleared", ns.db.neutralPrices[realm][34].min, nil)
check("goblin item keeps its market", ns.db.neutralPrices[realm][34].market, 100)
check("another realm's price nobody could pay goes", ns.db.prices[other][14], nil)
check("dropped counted", dropped, 2)
check("cleared counted", cleared, 1)

--------------------------------------------------------------------------------
print("\nthe logout pass packs goblin prices")
--------------------------------------------------------------------------------

Reset()
local goblin = ns.db.neutralPrices[realm][31]
goblin.history = { now - 2 * HOUR, 900, 5, now - HOUR, 950, 6 }
goblin.trend = { 20000, 900, 20001, 950 }
local elsewhere = ns.db.neutralPrices[other][41]
elsewhere.history = { now - HOUR, 70, 1 }
P:PackAll()
check("goblin history packed", type(goblin.history), "string")
check("goblin trend packed", type(goblin.trend), "string")
check("another realm's goblin history packed", type(elsewhere.history), "string")
check("goblin history reads back", P.HistoryCount(goblin.history), 2)
check("goblin trend reads back", #P.Trend(goblin), 4)

--------------------------------------------------------------------------------
print("\nKeep Price History For tidies goblin readings")
--------------------------------------------------------------------------------

Reset()
local theirs = ns.db.neutralPrices[realm][31]
theirs.history = { now - 100 * DAY, 800, 3, now - HOUR, 900, 4 }
local mine = ns.db.neutralPrices[realm][35]
mine = { market = 50, seen = FRESH, history = { now - 100 * DAY, 40, 1, now - HOUR, 50, 2 } }
ns.db.neutralPrices[realm][35] = mine
ns.db.favouritePrices[35] = true
TidyUp:Apply(30, now)
check("an old goblin reading goes", P.HistoryCount(theirs.history), 1)
check("your item's goblin readings stay", P.HistoryCount(mine.history), 2)

--------------------------------------------------------------------------------
print("\nthe trend read without unpacking")
--------------------------------------------------------------------------------

Reset()
local today = math.floor(now / DAY)
local function Days(n, base)
    local list = {}
    for d = n - 1, 0, -1 do
        list[#list + 1] = today - d
        list[#list + 1] = base + d * 3
    end
    return list
end
local packed = { market = 160, seen = FRESH, trend = Days(30, 100) }
local plain = { market = 160, seen = FRESH, trend = Days(30, 100) }
ns.db.prices[realm][61], ns.db.prices[realm][62] = packed, plain
check("packs", P.PackTrendRecord(packed), true)
local a, ca = P:GetTrend(62, 7, now)
local b, cb = P:GetTrend(61, 7, now)
check("the same trend packed or not", a ~= nil and a == b, true)
check("the same days counted", ca == cb, true)
check("reading leaves it packed", type(packed.trend), "string")
local a14 = P:GetTrend(62, 14, now)
local b14 = P:GetTrend(61, 14, now)
check("the same over 14 days", a14 ~= nil and a14 == b14, true)
-- a list that is too short reads nil both ways
local short = { market = 160, seen = FRESH, trend = Days(2, 100) }
ns.db.prices[realm][63] = short
P.PackTrendRecord(short)
check("too few days reads nil packed", (P:GetTrend(63, 7, now)), nil)
check("and gives the days it found", select(2, P:GetTrend(63, 7, now)), 2)
-- a new day is put on the packed text
P.NoteTrend(packed, now + DAY)
check("a new day leaves it packed", type(packed.trend), "string")
check("and adds the day", #P.Trend(packed), 60)

--------------------------------------------------------------------------------
print("\nwhole numbers pack without the read-back")
--------------------------------------------------------------------------------

local unpackTrend, unpackHistory = P.UnpackTrend, P.UnpackHistory
local trendReads, historyReads = 0, 0
P.UnpackTrend = function(...) trendReads = trendReads + 1 return unpackTrend(...) end
P.UnpackHistory = function(...) historyReads = historyReads + 1 return unpackHistory(...) end

local whole = { trend = Days(30, 100), history = { now - HOUR, 900, 5, now, false, 2 } }
check("whole trend packs", P.PackTrendRecord(whole), true)
check("without reading it back", trendReads, 0)
check("and reads back the same", table.concat(unpackTrend(whole.trend), ","), table.concat(Days(30, 100), ","))
check("whole history packs", P.PackRecord(whole), true)
check("without reading it back", historyReads, 0)
local back = unpackHistory(whole.history)
check("a missing value reads back missing", back[5], false)
check("and the rest the same", back[4] == now and back[6] == 2, true)

local odd = { trend = { today, 100.5, today + 1, 101 }, history = { now, 1.25, 3 } }
check("a trend with a fraction packs", P.PackTrendRecord(odd), true)
check("and is read back first", trendReads, 1)
check("a history with a fraction packs", P.PackRecord(odd), true)
check("and is read back first", historyReads, 1)

P.UnpackTrend, P.UnpackHistory = unpackTrend, unpackHistory

time, C_Timer = oldTime, oldTimer
if failures > 0 then error(("%d check(s) failed"):format(failures)) end
print("\nsave trim: all checks passed")
