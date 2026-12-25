-- Suffix rows, histories and trends packed while playing (2026-12-25, less
-- memory).
--
-- What must hold:
--   1. Packed rows answer every question as the tables did, stay packed
--      while only read, and one row's reading makes no other rows.
--   2. A new reading, a tidy and a price nobody can pay change the rows as
--      they changed the tables, and the rows are packed again after a wait.
--   3. Rows holding anything the string can't carry are left alone.
--   4. The logout pass gives the save exactly the tables it had; a string
--      that reached a save reads at the next login.
--   5. A reading put on a packed history or trend leaves the text the table
--      would pack to.
--   6. Ladders and the seven days are packed too, and every reader answers
--      the same from the text; what the text can't carry is left alone.
--   7. Packing waits well after login, runs a few items a frame, and never
--      beside a scan or in a fight.

local now = 1790000000
local kept = { time = time, C_Timer = C_Timer, InCombatLockdown = InCombatLockdown,
    C_Item = C_Item }
local clock, timers, fighting = 0, {}, false
time = function() return now end
InCombatLockdown = function() return fighting end
C_Item = nil
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = clock + delay, fn = fn } end }

local failures = 0
local function check(label, got, want)
    if got ~= want then
        failures = failures + 1
        print(("  FAIL  %-60s got %s, want %s"):format(label, tostring(got), tostring(want)))
    else
        print(("  ok    %-60s %s"):format(label, tostring(got):sub(1, 40)))
    end
end

local HOUR, DAY = 3600, 86400
local KEY = "Forever-Alliance"
local ITEMS = 30

-- Everything in a value as text, so two can be compared.
local function Text(value)
    if type(value) ~= "table" then return type(value) .. ":" .. tostring(value) end
    local parts = {}
    for key, child in pairs(value) do parts[#parts + 1] = Text(key) .. "=" .. Text(child) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

local function Readings(count, at)
    local flat = {}
    for index = 1, count do
        flat[#flat + 1] = at - (count - index) * HOUR
        flat[#flat + 1] = index % 3 ~= 0 and 900 + index or false
        flat[#flat + 1] = index % 4 ~= 0 and index or false
    end
    return flat
end

local function Records()
    local records = {}
    for index = 1, ITEMS do
        local suffixes = {}
        for row = 1, 1 + index % 7 do
            local seen = now - row * 3 * DAY
            suffixes[1480 + row] = { market = 1000 * row + index, seen = seen, min = row % 3 ~= 0 and 900 * row or nil,
                rival = row % 2 == 0 and 950 * row or nil, quantity = row % 5 ~= 0 and row or nil,
                odd = row % 3 == 1 and { up = row == 1, n = row } or nil,
                history = row ~= 4 and Readings(row + 2, seen) or nil }
        end
        records[8000 + index] = { market = 500 + index, min = 480, rivalMin = 480, seen = now - HOUR, quantity = 3,
            scans = 4, history = Readings(5, now - HOUR), suffixes = suffixes }
    end
    records[7000] = { market = 5, seen = now, quantity = 1 }
    return records
end

local function Game(records)
    local ns, workers = {}, {}
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.L = setmetatable({ Format = function(text, ...) return text:format(...) end },
        { __index = function(_, key) return key end })
    ns.Util = {
        Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
        Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
        FormatMoney = function(c) return tostring(c) end,
        FormatAge = function() return "" end,
        HasFunction = function() return false end,
        GetItemLabel = function(i) return "item" .. tostring(i) end,
        LinkSuffix = function(link) return tonumber(link:match("suffix(%-?%d+)")) end,
        LinkBonuses = function() return { 77 } end,
        NewWorker = function(opts)
            local worker = { budgetMs = opts.budgetMs, onItem = opts.onItem }
            function worker:Start(items) self.items, self.index, self.running = items, 0, true end
            function worker:IsRunning() return self.running == true end
            function worker:Cancel() self.running = false; opts.onCancel(self) end
            function worker:Step(count)
                for _ = 1, count do
                    if not self.running then return end
                    self.index = self.index + 1
                    if self.items[self.index] == nil then self.running = false; opts.onDone(self) return end
                    opts.onItem(self.items[self.index], self.index, self)
                end
            end
            workers[#workers + 1] = worker
            return worker
        end,
    }
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand = function() end
    ns.events = {}
    ns.RegisterEvent = function(_, event, fn) ns.events[event] = fn end
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
    ns.Scanner = {}
    ns.db = { prices = { [KEY] = records }, favouritePrices = {}, myPrices = {}, characters = {},
        scansByRealm = {}, suffixWords = { bonuses = { [9001] = 1481, [9002] = 1482 }, tails = {} } }
    ns.Config = {
        Get = function() return nil end,
        GetRealmKey = function() return KEY end,
        GetPriceTable = function() return ns.db.prices[KEY] end,
    }
    assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
    assert(loadfile(lfs_cwd .. "/Logic/TidyUp.lua"))("Blackthornes_TS", ns)
    ns.Prices.GetLastScan = function() return now - HOUR end
    return ns, workers
end

local function PackEvery(ns)
    local packed = 0
    for _, record in pairs(ns.db.prices[KEY]) do
        if ns.Prices.PackSuffixes(record) then packed = packed + 1 end
    end
    return packed
end
local function CountPacked(ns)
    local packed = 0
    for _, record in pairs(ns.db.prices[KEY]) do
        if type(record.suffixes) == "string" then packed = packed + 1 end
    end
    return packed
end

-- What the save would be, histories in their packed form as at logout.
local function Saved(ns)
    ns.Prices:PackAll()
    return Text(ns.db.prices)
end

local function Answers(ns)
    local P, out = ns.Prices, {}
    for itemID in pairs(ns.db.prices[KEY]) do
        local record = ns.db.prices[KEY][itemID]
        local line = { itemID, Text({ P:SuffixCount(itemID) }), Text(P:SuffixRows(itemID)) }
        local names = {}
        if record.suffixes then
            for suffix in P.EachSuffix(record.suffixes) do names[suffix] = true end
        end
        line[#line + 1] = Text(names)
        line[#line + 1] = Text(P.SuffixTable(record) and true)
        for _, suffix in ipairs({ 148, 1481, 1482, 1483, 1484, 1485, 1486, 1487, 1488, -1481 }) do
            for _, which in ipairs({ "market", "min", "lowest", "rival" }) do
                line[#line + 1] = tostring(P:GetSuffixValue(itemID, suffix, which))
            end
            local entry = P:GetSuffixEntry(itemID, suffix)
            line[#line + 1] = Text(entry and { entry, entry.history })
            local link = "item:" .. itemID .. ":suffix" .. suffix
            line[#line + 1] = Text({ P:GetLinkValue(link, "rival") })
            line[#line + 1] = Text({ P:GetSuffixRival(link) })
        end
        line[#line + 1] = Text({ P:GetSuffixRival("item:" .. itemID) })
        out[#out + 1] = table.concat(line, " ")
    end
    table.sort(out)
    local sale = P:OnSale()
    for _, entry in pairs(sale) do
        if entry.rolls then table.sort(entry.rolls, function(a, b) return a.link < b.link end) end
    end
    out[#out + 1] = Text(sale)
    return table.concat(out, "\n")
end

print("\npacked rows answer as the tables did")
local plain, packed = Game(Records()), Game(Records())
-- Histories packed in both, so entries can be compared as they are.
plain.Prices:PackAll()
packed.Prices:PackAll()
check("every item packs", PackEvery(packed), ITEMS)
check("every answer is the same", Answers(packed) == Answers(plain), true)
check("reading leaves them packed", CountPacked(packed), ITEMS)
local function SaveSize(ns)
    local size
    ns.TidyUp:Measure(function(bytes) size = bytes end)
    while not size and #timers > 0 do table.remove(timers, 1).fn() end
    return size
end
check("the save's size reads the same", SaveSize(packed), SaveSize(plain))

print("\nnew readings")
local function Record(ns)
    ns.Prices:RecordSuffix(8003, 1482, 2500, 2400, nil, 7, now)
    ns.Prices:RecordSuffix(8003, 1481, 90000, 90000, 90000, 1, now)
    ns.Prices:RecordSuffix(8004, 1999, 60, 55, 56, 2, now)
    ns.Prices:RecordSuffix(7000, 1481, 60, 55, 56, 2, now)
end
Record(plain); Record(packed)
check("the item written to is a table again", type(packed.db.prices[KEY][8003].suffixes), "table")
check("the others stay packed", CountPacked(packed), ITEMS - 2)
check("the same rows after", Answers(packed) == Answers(plain), true)

print("\ntidying")
local found, foundPlain = nil, nil
C_Timer.After = nil
packed.TidyUp.Yours = function() return {} end
plain.TidyUp.Yours = packed.TidyUp.Yours
PackEvery(packed)
plain.Prices:PackAll()
packed.TidyUp:Find(30, now + 20 * DAY, function(tally) found = Text(tally) end)
plain.TidyUp:Find(30, now + 20 * DAY, function(tally) foundPlain = Text(tally) end)
check("finds the same", found ~= nil and found == foundPlain, true)
check("finding changes nothing", CountPacked(packed), ITEMS + 1)
packed.TidyUp:Apply(30, now + 20 * DAY)
plain.TidyUp:Apply(30, now + 20 * DAY)
check("leaves the same rows", Answers(packed) == Answers(plain), true)

print("\nthe save keeps its shape")
PackEvery(packed)
check("packed before logout", CountPacked(packed) > 0, true)
check("the save is the same", Saved(packed) == Saved(plain), true)
check("nothing is left packed", CountPacked(packed), 0)

print("\na string that reached a save")
local first = Game(Records())
first.db.prices[KEY][8005].suffixes[1481].market = 2 ^ 40
PackEvery(first)
local again = Game(first.db.prices[KEY])
again.Prices:Scrub()
check("a price nobody can pay still goes", again.Prices:GetSuffixEntry(8005, 1481), nil)
check("the rest stay", again.Prices:GetSuffixEntry(8005, 1482).market, 2005)

print("\nrows left as they are")
local odd = {
    ["a field it doesn't know"] = { market = 5, seen = now, note = "kept" },
    ["a fraction"] = { market = 5.5, seen = now },
    ["no price"] = { seen = now, min = 4 },
    ["never seen"] = { market = 5 },
    ["a word for a number"] = { market = "5", seen = now },
    ["an odd with more in it"] = { market = 5, seen = now, odd = { up = true, n = 1, x = 2 } },
    ["a history it can't read"] = { market = 5, seen = now, history = "1:2|3" },
    ["a history that is no list"] = { market = 5, seen = now, history = { 1, 2 } },
}
for label, row in pairs(odd) do
    local record = { suffixes = { [1481] = row, [1482] = { market = 5, seen = now } } }
    local was = Text(record)
    packed.Prices.PackSuffixes(record)
    check(label, Text(record), was)
end
local record = { suffixes = { [1481] = 5 } }
check("a row that is no table", packed.Prices.PackSuffixes(record), false)
check("no rows", packed.Prices.PackSuffixes({ suffixes = {} }), false)
record = { suffixes = { [-9] = { market = 5, seen = now, history = "" } } }
local was = Text(record)
check("a stand-in suffix with an empty history", packed.Prices.PackSuffixes(record), true)
packed.Prices.LooseSuffixes(record)
check("comes back the same", Text(record), was)

print("\na reading put on the packed text")
do
    -- The same readings by the text and by the table must leave one text.
    local P = packed.Prices
    math.randomseed(11)
    local texts, wrong, tables = 0, 0, 0
    for round = 1, 400 do
        local at = now - math.random(0, 40) * DAY
        local text, list = {}, {}
        for step = 1, math.random(1, 20) do
            at = at + math.random(0, 3) * (round % 3 == 0 and HOUR or DAY)
            local when = round % 50 == 0 and step % 5 == 0 and at - 9 * DAY or at
            local price = math.random(1, 9) > 1 and math.random(1, 90000) or nil
            if round % 40 == 0 then price = (price or 1) + 0.5 end
            local count = math.random(1, 9) > 1 and math.random(0, 90) or nil
            local most = round % 2 == 0 and 8 or nil
            P.AddReading(text, when, price, count, most)
            P.AddReading(list, when, price, count, most)
            if type(text.history) == "string" then texts = texts + 1 else tables = tables + 1 end
            text.market, list.market = price, price
            P.NoteTrend(text, when)
            P.NoteTrend(list, when)
            P.PackRecord(text); P.PackTrendRecord(text)
            P.History(list); P.Trend(list)
            local same = { history = list.history, trend = list.trend }
            P.PackRecord(same); P.PackTrendRecord(same)
            if Text(text.history) ~= Text(same.history) or Text(text.trend) ~= Text(same.trend) then
                wrong = wrong + 1
            end
        end
    end
    check("every text is the one the table packs to", wrong, 0)
    check("most never became a table", texts > 3 * tables, true)
    local record = { trend = "20000,5;1,7", market = 9 }
    P.NoteTrend(record, 20001 * DAY)
    check("today's value takes the place of today's", record.trend, "20000,5;1,9")
    P.NoteTrend(record, 19990 * DAY)
    check("an earlier day changes nothing", record.trend, "20000,5;1,9")
    P.NoteTrend(record, 20030 * DAY)
    check("days past the thirty go", record.trend, "20001,9;29,9")
end

print("\nwhen it packs")
clock, timers = 0, {}
C_Timer.After = function(delay, fn) timers[#timers + 1] = { at = clock + delay, fn = fn } end
local function Wait(seconds)
    clock = clock + seconds
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do
        if timer.at <= clock then timer.fn() else timers[#timers + 1] = timer end
    end
end
local game, workers = Game(Records())
game.Prices:OnEnable()
Wait(60)
check("nothing in the first minute", #workers, 0)
game.Scanner.isScanning = true
Wait(60)
check("not beside a scan", #workers, 0)
game.Scanner.isScanning = false
Wait(200)
check("then a list for the frame worker", #workers == 1 and #workers[1].items, ITEMS)
check("a small share of a frame", workers[1].budgetMs <= 1, true)
workers[1]:Step(4)
check("a few items a step", CountPacked(game), 4)
fighting = true
workers[1]:Step(4)
check("a fight stops it", workers[1].running, false)
check("and nothing more is packed", CountPacked(game), 4)
fighting = false
Wait(200)
check("the rest go on after", #workers[1].items, ITEMS - 4)
workers[1]:Step(ITEMS)
check("all packed", CountPacked(game), ITEMS)
Wait(1000)
check("then it rests", #timers == 0 and not workers[1].running, true)
game.Prices:RecordSuffix(8003, 1482, 2500, 2400, nil, 7, now)
check("one written to is loose", CountPacked(game), ITEMS - 1)
Wait(200)
check("and is the only one packed again", #workers[1].items, 1)
workers[1]:Step(2)
check("packed again", CountPacked(game), ITEMS)

print("\na scan's readings are packed again too")
local record8 = game.db.prices[KEY][8006]
local before = { game.Prices.HistoryCount(record8.history), game.Prices:GetSalesPerDay(8006) }
game.Prices.History(record8)
check("a history read is a table", type(record8.history), "table")
check("the other was never read", type(game.db.prices[KEY][8007].history), "string")
game.Prices:Record(8006, 520, 510, 3, now, 510)
game.Prices:RecordEmpty(8007, now)
check("the reading is there", game.Prices.HistoryCount(record8.history), before[1] + 1)
Wait(200)
check("both wait to be packed", #workers[1].items, 2)
workers[1]:Step(3)
check("history packed again", type(record8.history), "string")
check("trend packed again", type(record8.trend), "string")
check("the sold out one's too", type(game.db.prices[KEY][8007].history), "string")
check("the readings are all there", game.Prices.HistoryCount(record8.history), before[1] + 1)
check("the trend is there", #game.Prices.Trend(record8), 2)
game.events.PLAYER_LOGOUT()
check("logout leaves none packed", CountPacked(game), 0)

print("\nevery saved table, and a logout half way")
do
    -- An alt's realm and a goblin house beside the one in use, and an old
    -- save whose histories were never packed.
    clock, timers = 0, {}
    local function Many()
        local many, made = Game(Records())
        many.db.prices["Other-Horde"] = Records()
        many.db.neutralPrices = { ["Other-Neutral"] = Records() }
        return many, made
    end
    local function Loose(many)
        local left = 0
        for _, tbl in many.Prices.EachPriceTable(true) do
            for _, record in pairs(tbl) do
                if type(record.suffixes) == "table" then left = left + 1 end
                if record.suffixes and type(record.history) == "table" then left = left + 1 end
            end
        end
        return left
    end
    local function Whole(many)
        many.events.PLAYER_LOGOUT()
        return Text({ many.db.prices, many.db.neutralPrices })
    end

    local plainly = Many()
    plainly.Prices:OnEnable()
    local want = Whole(plainly)

    local half, halfWorkers = Many()
    half.Prices:OnEnable()
    Wait(100)
    check("every table is on the list", #halfWorkers[1].items, 3 * ITEMS)
    halfWorkers[1]:Step(ITEMS)
    -- A fight stops it, a reading comes in the fight, and it goes on after.
    fighting = true
    halfWorkers[1]:Step(1)
    for _ = 1, 5 do Wait(200) end
    check("nothing is packed in a long fight", Loose(half), 2 * 2 * ITEMS)
    check("and it still waits its turn", #timers > 0, true)
    fighting = false
    Wait(200)
    halfWorkers[1]:Step(ITEMS)
    check("half way", Loose(half), 2 * ITEMS)
    check("a logout then saves what it would have", Whole(half) == want, true)

    halfWorkers[1]:Cancel()
    Wait(200)
    -- Scan after scan: it waits each out, then packs all of it.
    clock, timers = 0, {}
    local often, oftenWorkers = Many()
    often.Prices:OnEnable()
    for _ = 1, 6 do
        often.Scanner.isReading = true
        Wait(200)
        often.Scanner.isReading = false
        Wait(60)
        if oftenWorkers[1] then oftenWorkers[1]:Step(5) end
        for itemID = 8001, 8003 do often.Prices:Record(itemID, 520, 510, 3, now, 510) end
    end
    for _ = 1, 3 do
        Wait(200)
        if oftenWorkers[1] then oftenWorkers[1]:Step(4 * ITEMS) end
    end
    check("many scans leave nothing loose", Loose(often), 0)
    check("and nothing waiting", #timers, 0)

    -- The first login: no price saved yet.
    local empty, emptyWorkers = Game({})
    empty.Prices:OnEnable()
    Wait(200)
    check("an empty save starts nothing", #emptyWorkers == 0 and #timers == 0, true)
    empty.Prices:Record(8001, 500, 480, 3, now, 480)
    empty.Prices:RecordSuffix(8001, 1481, 2500, 2400, nil, 7, now)
    Wait(200)
    emptyWorkers[1]:Step(2)
    check("its first prices are packed", CountPacked(empty), 1)
    empty.events.PLAYER_LOGOUT()
    check("and saved as tables", CountPacked(empty), 0)
end

print("\nladders and the seven days")
do
    local P = Game({}).Prices
    local TODAY = math.floor(now / DAY)
    -- What the client would write: the tables, whatever packed them.
    local function AsTables(record)
        local copy = {}
        for key, value in pairs(record) do copy[key] = P.AsSaved(key, value) end
        return Text(copy)
    end

    math.randomseed(5)
    local wrong, strings, tables = 0, 0, 0
    for round = 1, 300 do
        local text, list = {}, {}
        local at = now - math.random(0, 20) * DAY
        for step = 1, math.random(1, 25) do
            at = at + math.random(0, 40) * (round % 3 == 0 and 600 or HOUR)
            local when = round % 40 == 0 and step % 4 == 0 and at - 3 * DAY or at
            local count = math.random(1, 9) > 1 and math.random(0, 90) or nil
            if round % 50 == 0 and count then count = count + 0.5 end
            P.NoteDaily(text, when, count)
            P.NoteDaily(list, when, count)
            local day = math.floor(when / DAY)
            if P.SoldOn(text, day) ~= P.SoldOn(list, day) or P.SoldOn(text, day - 1) ~= P.SoldOn(list, day - 1)
                or AsTables(text) ~= Text(list) then wrong = wrong + 1 end
            P.PackDaily(text)
            if type(text.daily) == "string" then strings = strings + 1 else tables = tables + 1 end
            if AsTables(text) ~= Text(list) then wrong = wrong + 1 end
        end
        P.GetTable = function() return { [1] = text, [2] = list } end
        if Text(P:GetDailySales(1, at)) ~= Text(P:GetDailySales(2, at)) then wrong = wrong + 1 end
    end
    check("the days read and grow as the table did", wrong, 0)
    check("nearly all as text", strings > 10 * tables, true)

    for label, record in pairs({
        ["days with a word in them"] = { daily = { days = { TODAY, "3" }, t = 1, q = 1 } },
        ["days with more kept"] = { daily = { days = { TODAY, 3 }, t = 1, q = 1, x = 2 } },
        ["days with a hole"] = { daily = { days = { TODAY, 3, nil, 4 } } },
        ["days with half a pair"] = { daily = { days = { TODAY, 3, 4 } } },
        ["no days yet"] = { daily = { days = {} } },
        ["a ladder of fractions"] = { ladder = { 10.5, 2, 11, 2, 12, 2, 13, 2 } },
        ["a ladder out of order"] = { ladder = { 10, 2, 5, 1, 11, 1, 12, 1 } },
        ["a ladder with more kept"] = { ladder = { 10, 2, 11, 2, 12, 2, 13, 2, note = 3 } },
        ["neither"] = { market = 5 },
    }) do
        local before = Text(record)
        P.PackDaily(record); P.PackLadder(record)
        check(label .. " is left as it is", Text(record), before)
    end

    local steps = { 100, 3, 140, 5, 170, 1, 200, 2 }
    for pairsOf = 4, 11 do
        local ladder = {}
        for i = 1, pairsOf do ladder[2 * i - 1], ladder[2 * i] = i * (pairsOf == 10 and 1 or 9999), i end
        local record, before = { ladder = ladder }, Text({ ladder = ladder })
        check(pairsOf .. " steps come back", P.PackLadder(record) and AsTables(record), before)
    end
    check("a short one stays a table", P.PackLadder({ ladder = { 1, 2 } }), false)
    local function Record()
        return { market = 150, min = 100, rivalMin = 100, seen = now, ladderAt = now, quantity = 10,
            ladder = { unpack(steps) } }
    end
    local loose, tight = Record(), Record()
    check("a ladder packs", P.PackLadder(tight) and type(tight.ladder), "string")
    check("and reads back", AsTables(tight), Text(loose))
    check("its first price", P.LadderFirst(tight.ladder), 100)
    check("it can be walked", P.ValidLadder(tight.ladder), true)
    local same = true
    for price = 90, 210, 10 do
        same = same and P.CountAtOrBelow(tight, price) == P.CountAtOrBelow(loose, price)
        same = same and P.BrowseLow(tight, price / 5) == P.BrowseLow(loose, price / 5)
    end
    check("the same counts and odd prices", same, true)
    check("still packed after being asked", type(tight.ladder), "string")

    local game = Game({ [1] = loose, [2] = tight })
    P = game.Prices
    check("a browse row at the same price keeps it",
        P:Record(2, 150, 100, 10, now, 100) == tight and type(tight.ladder), "string")
    P:Record(1, 150, 100, 10, now, 100)
    P.PackLadder(tight)
    P:NoteBought(1, 100, 4); P:NoteBought(2, 100, 4)
    check("a buy takes the same from both", Text(P.Ladder(tight)), Text(loose.ladder))
    check("and leaves the same price", tight.rivalMin, loose.rivalMin)
    P.PackLadder(tight)
    P.OthersStandIn = function() return false end
    same = true
    for count = 1, 12 do same = same and P:GetCostFor(1, count) == P:GetCostFor(2, count) end
    check("costs the same", same, true)
    check("a ladder costed with stays a table", type(tight.ladder), "table")
    P.PackLadder(tight)
    P:Record(2, 150, 90, 10, now, 90)
    check("a new cheapest drops it", tight.ladder, nil)
    P.PackLadder(loose)
    P:PackAll()
    check("logout makes tables of them", type(loose.ladder) == "table" and type(loose.daily) == "table", true)
end

time, C_Timer, InCombatLockdown = kept.time, kept.C_Timer, kept.InCombatLockdown
C_Item = kept.C_Item

if failures > 0 then error(("%d packed suffix check(s) failed"):format(failures)) end
print("\n  packed suffix rows: all checks passed")
