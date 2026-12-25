-- The daily prices (`trend`) kept thirty days and saved packed (2026-12-10,
-- the owner said build it with Blackthornes UI's price graph, which has a
-- 30 Day view).
--
-- What must hold:
--   1. A packed trend reads back exactly as the table did. One that would
--      not read back the same stays a table.
--   2. A save from before (a plain table) still reads, and still gets new
--      days.
--   3. A new day on a packed record unpacks it first; a 31st day drops the
--      oldest.
--   4. Every reader sees the same numbers packed or not: the trend itself
--      (Prices:GetTrend), the graph's daily prices (PriceGraph.DailyBefore)
--      and the item card's week-ago price (ItemStats).
--   5. The logout pass packs every realm's trends, after the histories, and
--      the packed form is much shorter than the table the game would write.
--   6. PriceGraph:Window, the reader Blackthornes UI calls: thirty days of
--      daily prices for any item, hourly with the daily prices before them
--      for a kept item, the listed counts, and how many prices a short
--      span holds.

time = time or os.time
date = date or os.date

local DAY, HOUR = 86400, 3600
local now = 1790000000 - (1790000000 % DAY) + 20 * HOUR
local clock = now
local oldTime, oldTimer = time, C_Timer
time = function() return clock end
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

local realm, other = "Forever-Alliance", "Forever-Horde"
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
    -- Forever's links carry the suffix as a bonus ID; Util resolves it.
    LinkSuffix = function(link)
        local bonus = tonumber(tostring(link):match(":1:(%d+)|h"))
        local suffix = ({ [12731] = 1490 })[bonus]
        if suffix then return suffix, true end
        return nil
    end,
}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.commands = {}
ns.RegisterCommand = function(name, _, fn) ns.commands[name] = fn end
local events = {}
ns.RegisterEvent = function(_, event, fn) events[event] = fn end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.db = { prices = { [realm] = {}, [other] = {} }, favouritePrices = {}, myPrices = {}, characters = {} }
ns.Config = {
    Get = function() return nil end,
    GetRealmKey = function() return realm end,
    GetPriceTable = function() return ns.db.prices[realm] end,
}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/PriceHistory.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/ItemStats.lua"))("Blackthornes_TS", ns)
ns.Theme, ns.Widgets = {}, {}
assert(loadfile(lfs_cwd .. "/UI/PriceGraph.lua"))("Blackthornes_TS", ns)

local P, G, H = ns.Prices, ns.PriceGraph, ns.PriceHistory
local prices = ns.db.prices[realm]
local today = math.floor(now / DAY)

-- A flat day, copper list of `days` days ending yesterday.
local function Days(days, start)
    local list = {}
    for i = days, 1, -1 do
        list[#list + 1] = today - i
        list[#list + 1] = (start or 1000) + i * 7
    end
    return list
end
local function Copy(t) local c = {} for i, v in ipairs(t) do c[i] = v end return c end
local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

--------------------------------------------------------------------------------
print("\npacking keeps every number")
--------------------------------------------------------------------------------

local thirty = Days(30)
local text = P.PackTrend(thirty)
check("packs as one string", type(text), "string")
check("reads back the same", Same(P.UnpackTrend(text), thirty), true)
check("the first day is whole, the rest the days since", text:match("^(%d+),") == tostring(today - 30)
    and text:match(";(%d+),") == "1", true)
local odd = { today - 9, 12.5, today - 4, 2 ^ 31 - 1, today, 0 }
check("a fraction, a big price, a gap", Same(P.UnpackTrend(P.PackTrend(odd)), odd), true)
check("an empty trend packs empty", P.PackTrend({}), "")
check("a word in a trend is not packed", P.PackTrend({ today, "x" }), nil)
check("nor an odd count", P.PackTrend({ today, 5, today }), nil)
local strange = { market = 5, trend = { today, "x" } }
check("so the record keeps its table", P.PackTrendRecord(strange), false)
check("untouched", strange.trend[2], "x")

--------------------------------------------------------------------------------
print("\na save from before, and new days")
--------------------------------------------------------------------------------

-- Fourteen days, as every save from before 2026-12-10 holds.
local OLD = 2592
prices[OLD] = { market = 1100, seen = now - HOUR, trend = Days(14) }
local before = P:GetTrend(OLD, 14)
check("a table from before reads", before ~= nil, true)
P.NoteTrend(prices[OLD], now)
check("and takes today", #prices[OLD].trend, 30)

-- Packed, then a new day: unpacked first, nothing lost.
local PACKED = 2589
prices[PACKED] = { market = 1000, seen = now - HOUR, trend = Copy(thirty) }
check("packs in place", P.PackTrendRecord(prices[PACKED]), true)
check("saved as one string", type(prices[PACKED].trend), "string")
prices[PACKED].market = 1234
P.NoteTrend(prices[PACKED], now)
check("a new day leaves it packed", type(prices[PACKED].trend), "string")
P.Trend(prices[PACKED])
check("thirty days still", #prices[PACKED].trend, 60)
check("the 31st day dropped the oldest", prices[PACKED].trend[1], today - 29)
check("today last", prices[PACKED].trend[59] == today and prices[PACKED].trend[60] == 1234, true)

--------------------------------------------------------------------------------
print("\nevery reader, packed or not")
--------------------------------------------------------------------------------

local A, B = 3001, 3002
prices[A] = { market = 900, seen = now - HOUR, trend = Days(20, 800) }
prices[B] = { market = 900, seen = now - HOUR, trend = Days(20, 800) }
P.PackTrendRecord(prices[B])

local ta, ca = P:GetTrend(A, 14)
local tb, cb = P:GetTrend(B, 14)
check("the trend reads the same", ta == tb and ca == cb and ta ~= nil, true)
check("read where it lies, left packed", type(prices[B].trend), "string")

P.PackTrendRecord(prices[B])
local da = G.DailyBefore(prices[A], nil, now, 30 * DAY)
local db = G.DailyBefore(prices[B], nil, now, 30 * DAY)
local sameDaily = #da == #db and #da == 20
for i = 1, #da do
    if da[i].t ~= db[i].t or da[i].p ~= db[i].p then sameDaily = false end
end
check("the graph's daily prices read the same", sameDaily, true)

P.PackTrendRecord(prices[B])
local IS = ns.ItemStats
local okA, statsA = pcall(IS.Build, IS, A, now)
local okB, statsB = pcall(IS.Build, IS, B, now)
check("the week-ago price reads the same", okA and okB and statsA.worthBefore ~= nil
    and statsA.worthBefore == statsB.worthBefore, true)

--------------------------------------------------------------------------------
print("\nthe logout pass")
--------------------------------------------------------------------------------

ns.db.prices[other][774] = { market = 70, seen = now - HOUR, trend = Days(30, 60) }
prices[A].history = { now - HOUR, 900, 5 }
check("packs at logout", type(events.PLAYER_LOGOUT), "nil")
P:OnEnable()
check("listens for logout", type(events.PLAYER_LOGOUT), "function")
events.PLAYER_LOGOUT()
check("a trend packed", type(prices[A].trend), "string")
check("another realm's packed", type(ns.db.prices[other][774].trend), "string")
check("the history packed as before", type(prices[A].history), "string")
check("days kept", #P.Trend(ns.db.prices[other][774]), 60)
local histories, trends = P:PackAll()
check("PackAll says how many trends", type(trends), "number")

-- What the game would write for thirty days as a table, against the string.
local function Written(flat, depth)
    local tabs = string.rep("\t", depth)
    local out = { tabs .. '["trend"] = {\n' }
    for i, v in ipairs(flat) do
        out[#out + 1] = ("%s\t%s, -- [%d]\n"):format(tabs, tostring(v), i)
    end
    out[#out + 1] = tabs .. "},\n"
    return table.concat(out)
end
local long = #Written(thirty, 4)
local short = #('\t\t\t\t["trend"] = "' .. P.PackTrend(thirty) .. '",\n')
check("under a third of the size", short * 3 < long, true)

--------------------------------------------------------------------------------
print("\nthe reader Blackthornes UI calls")
--------------------------------------------------------------------------------

-- An item nobody crafts: thirty days of daily prices and a few scans.
local CLOTH = 4306
prices[CLOTH] = { market = 1500, seen = now - HOUR, trend = Days(30, 1300) }
P.AddReading(prices[CLOTH], now - 3 * HOUR, 1490, 20)
P.AddReading(prices[CLOTH], now - HOUR, 1500, 22)
P.PackTrendRecord(prices[CLOTH])

local month = G:Window(CLOTH, 30 * DAY, now)
check("30 days: a line", month and month.kind, "market")
check("from thirty days back", month and month.points[1].t < now - 29 * DAY, true)
check("the daily prices, then the scans", month and #month.points, 32)
check("daily ones marked", month and month.points[1].market, true)
check("scans are not", month and month.points[#month.points].market, nil)
check("no listed counts without hourly prices", month and #month.listed, 0)
local week = G:Window(CLOTH, 7 * DAY, now)
check("7 days: its last seven days, then the scans", week and #week.points, 9)
check("asked past thirty days, thirty", G:Window(CLOTH, 90 * DAY, now).seconds, 30 * DAY)
check("no item, nothing", G:Window(nil, 7 * DAY, now), nil)

-- A kept item: hourly prices for the last days, the daily ones before.
local ELIXIR = 3928
prices[ELIXIR] = { market = 2000, seen = now - HOUR, trend = Days(30, 1900) }
ns.db.characters.me = { recipes = { { outputItemID = ELIXIR, reagents = {} } } }
H:Retrack()
for hour = 48, 1, -4 do
    clock = now - hour * HOUR
    H:Note(ELIXIR, 2000 + hour, clock)
    H:NoteListed(ELIXIR, 100 + hour, clock)
end
clock = now
local kept = G:Window(ELIXIR, 30 * DAY, now)
check("a kept item draws hourly", kept and kept.kind, "hourly")
check("with the daily prices before", kept and kept.points[1].market, true)
check("from thirty days back", kept and kept.points[1].t < now - 27 * DAY, true)
local ordered = true
for i = 2, #kept.points do if kept.points[i].t <= kept.points[i - 1].t then ordered = false end end
check("oldest first", ordered, true)
check("the listed counts by hour", kept and #kept.listed, 12)
check("each with its count", kept and kept.listed[#kept.listed].q, 104)
check("tracked", kept and kept.tracked, true)
check("a copy: changing it leaves the graph's own", (function()
    kept.points[1].p = -1
    return G:Window(ELIXIR, 30 * DAY, now).points[1].p ~= -1
end)(), true)

-- One scan: nothing to draw, and it says one price.
local ONCE = 5000
prices[ONCE] = { market = 300, seen = now - HOUR }
P.AddReading(prices[ONCE], now - HOUR, 300, 4)
local once = G:Window(ONCE, 7 * DAY, now)
check("one scan: nothing drawn", once and once.kind, nil)
check("one price so far", once and once.prices, 1)
local never = G:Window(6000, 7 * DAY, now)
check("never scanned: no prices", never and never.prices, 0)

-- A random suffix in the link draws that suffix's own prices.
local BLADE = 15012
prices[BLADE] = { market = 5000, seen = now - HOUR, suffixes = { [1490] = { market = 7000, seen = now - HOUR } } }
P.AddReading(prices[BLADE].suffixes[1490], now - 5 * HOUR, 6900, 1)
P.AddReading(prices[BLADE].suffixes[1490], now - HOUR, 7000, 1)
local blade = G:Window(BLADE, 7 * DAY, now, "|cff1eff00|Hitem:15012::::::::18:1485:::1:12731|h[Boots of the Bear]|h|r")
check("the suffix's own prices", blade and blade.points[#blade.points] and blade.points[#blade.points].p, 7000)

time, C_Timer = oldTime, oldTimer

if failures > 0 then error(("%d trend pack check(s) failed"):format(failures)) end
print("\n  trend kept thirty days and packed: all checks passed")
