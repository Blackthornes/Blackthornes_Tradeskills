-- A full scan adds a reading and a day's price to thousands of packed
-- records. It writes them into the string: unpacked, every table stayed in
-- memory for the rest of the session.
--
-- What must hold:
--   1. The string is letter for letter what unpacking, adding and packing
--      again gives, for histories and trends, full or not.
--   2. Anything not all whole numbers, or damaged, goes the old way and
--      reads the same as before.
--   3. A whole number reading on a packed record makes no table.

local now = 1790000000
local oldTime = time
time = function() return now end

local failures = 0
local function check(label, ok)
    if not ok then failures = failures + 1 end
    print(("  %s  %s"):format(ok and "ok   " or "FAIL ", label))
end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.Util = { HasFunction = function() return false end }
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.db = { prices = {} }
ns.Config = { Get = function() return nil end }
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
local P = ns.Prices

local unpacked = 0
local realHistory, realTrend = P.UnpackHistory, P.UnpackTrend
P.UnpackHistory = function(...) unpacked = unpacked + 1 return realHistory(...) end
P.UnpackTrend = function(...) unpacked = unpacked + 1 return realTrend(...) end

local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

local seed = 11
local function Pick(low, high)
    seed = (seed * 16807) % 2147483647
    return low + seed % (high - low + 1)
end

-- Both ways to add one reading; true when they hold the same after.
local function AddBoth(text, t, m, q, most)
    local record = { history = text }
    local plain = { history = realHistory(text) }
    P.AddReading(record, t, m, q, most)
    P.AddReading(plain, t, m, q, most)
    local kept = record.history
    if type(kept) == "string" and kept ~= P.PackHistory(plain.history) then return false, kept end
    return Same(type(kept) == "string" and realHistory(kept) or kept, plain.history), kept
end

local function NoteBoth(text, market, at)
    local record = { trend = text, market = market }
    local plain = { trend = realTrend(text), market = market }
    P.NoteTrend(record, at)
    P.NoteTrend(plain, at)
    local kept = record.trend
    if type(kept) == "string" and kept ~= P.PackTrend(plain.trend) then return false, kept end
    return Same(type(kept) == "string" and realTrend(kept) or kept, plain.trend), kept
end

print("\nreadings")
local good, strings = true, true
for _ = 1, 1500 do
    local flat, t = {}, now - Pick(100000, 900000)
    for _ = 1, Pick(0, 14) do
        t = t + Pick(-50, 90000)
        flat[#flat + 1] = t
        flat[#flat + 1] = Pick(1, 9) > 1 and Pick(0, 5000000) or false
        flat[#flat + 1] = Pick(1, 9) > 1 and Pick(0, 900) or false
    end
    local same, kept = AddBoth(P.PackHistory(flat), t + Pick(-10, 90000), Pick(1, 90000),
        Pick(1, 4) > 1 and Pick(0, 500) or nil, ({ 12, 8 })[Pick(1, 2)])
    good = good and same
    strings = strings and type(kept) == "string"
end
check("1,500 made-up histories come out as the table does", good)
check("and every one stays a string", strings)
check("an empty one", (AddBoth("", now, 5, 6)))
check("room for one only", (AddBoth("100,5,6;10,7,8", now, 5, 6, 1)))

for label, text in pairs({
    ["a fraction kept"] = "100,5.5,6;10,7,8",
    ["a reading with no time"] = ",5,6;10,7,8",
    ["a letter in it"] = "100,5,6;x,7,8",
    ["a tail cut short"] = "100,5,6;10,7",
    ["a mark left at the end"] = "100,5,6;",
    ["two marks"] = "100,5,6;;10,7,8",
}) do
    local record, plain = { history = text }, { history = realHistory(text) }
    P.AddReading(record, now, 9, 9)
    P.AddReading(plain, now, 9, 9)
    check(label .. ": read as before", Same(P.History(record), plain.history))
end
check("a price that is a fraction", (AddBoth("100,5,6", now, 5.25, 6)))

print("\ntrends")
local today = math.floor(now / 86400)
good, strings = true, true
for _ = 1, 1500 do
    local list, day = {}, today - Pick(0, 45)
    for _ = 1, Pick(1, 34) do
        list[#list + 1] = day
        list[#list + 1] = Pick(1, 5000000)
        day = day + Pick(1, 3)
        if day > today + 1 then break end
    end
    local same, kept = NoteBoth(P.PackTrend(list), Pick(1, 90000), now)
    good = good and same
    strings = strings and type(kept) == "string"
end
check("1,500 made-up trends come out as the table does", good)
check("and every one stays a string", strings)
check("an empty one", (NoteBoth("", 7, now)))
check("a price that is a fraction", (NoteBoth((today - 1) .. ",5", 7.5, now)))
check("a fraction kept", (NoteBoth((today - 1) .. ",5.5", 7, now)))
check("damaged", (NoteBoth((today - 3) .. ",5;x,7;1,8", 7, now)))
check("a mark left at the end", (NoteBoth((today - 3) .. ",5;", 7, now)))

print("\nno table made")
unpacked = 0
local record = { market = 50, history = "100,5,6;10,7,8", trend = (today - 1) .. ",5" }
for i = 1, 20 do
    P.AddReading(record, now + i, 5, 6)
    P.NoteTrend(record, now)
end
check("twenty readings unpack nothing", unpacked == 0)
check("the newest twelve are kept", P.HistoryCount(realHistory(record.history)) == 12)

print("\nhow stock moves")
ns.Util.Clamp = function(v, low, high) return math.max(low, math.min(high, v)) end
local prices = {}
P.GetTable = function() return prices end
local same, answers = true, 0
unpacked = 0
for i = 1, 1500 do
    local flat, t = {}, now - Pick(100000, 900000)
    for _ = 1, Pick(0, 12) do
        t = t + Pick(1, 9) * Pick(-20, 4000)
        flat[#flat + 1] = t
        flat[#flat + 1] = Pick(0, 5000)
        flat[#flat + 1] = Pick(1, 6) > 1 and Pick(0, 60) or false
    end
    prices[1] = { history = P.PackHistory(flat) }
    prices[2] = { history = flat }
    for _, ask in ipairs({ "GetSalesPerDay", "GetListingsGone", "GetUnitsSoldPerDay" }) do
        local a, b = P[ask](P, 1), P[ask](P, 2)
        same = same and a == b
        if a then answers = answers + 1 end
    end
    if #flat > 0 then same = same and type(prices[1].history) == "string" end
end
check("the same packed or not", same)
check("with plenty of answers", answers > 1000)
check("and no item with a reading unpacked", unpacked <= 1500 * 3 / 10)
prices[1] = { history = "100,5,6.5;9000,5,3" }
prices[2] = { history = realHistory(prices[1].history) }
check("a fraction is read the old way", P:GetSalesPerDay(1) ~= nil and P:GetSalesPerDay(1) == P:GetSalesPerDay(2))

time = oldTime
if failures > 0 then error(("%d packed add check(s) failed"):format(failures)) end
