-- Sharing's encoder and checksum, and building a big table a slice at a
-- time (Core/Serialize.lua, Core/Comm.lua, Logic/Contribute.lua), outside
-- WoW. The same file in Farmer, Tradeskills and Equipment.
--
--   1. Text and checksum are what a plain, slow version makes, since other
--      players' copies compare them.
--   2. InSteps gives the same answer over many frames, an error once, and
--      leaves other encoding alone in between.
--   3. A big table to send is built over frames from a copy taken at the
--      start, goes out once built, and is dropped if sharing was turned off.

local names = { "C_Timer", "time", "GetTime", "GetCurrentRegion", "InCombatLockdown" }
local saved = {}
for _, name in ipairs(names) do saved[name] = rawget(_G, name) end
local function Restore()
    for _, name in ipairs(names) do _G[name] = saved[name] end
end
local checks = 0
local function check(label, ok, detail)
    checks = checks + 1
    if not ok then
        Restore()
        error(("shareslices: %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""), 0)
    end
end

local clock, timers = 1790000000, {}
time = function() return clock end
GetTime = function() return 1000 end
GetCurrentRegion = function() return 1 end
InCombatLockdown = function() return false end
C_Timer = {
    After = function(_, fn) timers[#timers + 1] = fn end,
    NewTicker = function() return { Cancel = function() end } end,
}
local function Frame()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end

local ns = { db = {} }
ns.NewModule = function(name) ns[name] = {} return ns[name] end
ns.RegisterCommand, ns.RegisterEvent, ns.UnregisterEvent = function() end, function() end, function() end
-- Tradeskills keeps its switches here.
ns.Config = {
    Get = function(_, key) return ns.db[key] end,
    Set = function(_, key, value) ns.db[key] = value end,
    ReadSurname = function() return "Smith" end,
}
ns.Print, ns.PrintRaw, ns.Debug = function() end, function() end, function() end
for _, file in ipairs({ "Core/Serialize.lua", "Core/Comm.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes", ns)
end
local Serialize, Comm = ns.Serialize, ns.Comm

--------------------------------------------------------------------------------
-- 1. The same text and checksum
--------------------------------------------------------------------------------

local function PlainText(value)
    local kind = type(value)
    if kind == "boolean" then return value and "b1;" or "b0;" end
    if kind == "string" then return "s" .. #value .. ":" .. value end
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return "~" end
        if value == math.floor(value) and math.abs(value) < 2 ^ 31 then return ("n%d;"):format(value) end
        if value == math.floor(value) and math.abs(value) < 2 ^ 53 then return ("n%.0f;"):format(value) end
        return ("n%.17g;"):format(value)
    end
    local keys, out = {}, "t"
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if type(a) ~= type(b) then return type(a) == "number" end
        return a < b
    end)
    for _, key in ipairs(keys) do
        if type(value[key]) ~= "function" then out = out .. PlainText(key) .. PlainText(value[key]) end
    end
    return out .. "e"
end

local function PlainHash(text)
    local hash = 5381
    for i = 1, #text do hash = (hash * 33 + text:byte(i)) % 4294967296 end
    return Comm.ToBase36(hash)
end

for _, number in ipairs({ 0, 1, -1, 2 ^ 31 - 1, 2 ^ 31, -(2 ^ 31), 2 ^ 31 + 1, 9999990200, 2 ^ 53, 1e300,
    0.1, 1 / 3, -5.5, 1 / 0, -1 / 0, 0 / 0 }) do
    check("a number reads the same", Serialize.Encode(number) == PlainText(number), number)
end
local mixed = { 5, 2.5, [9] = "nine", b = true, a = { z = 1, y = { "x|\n" } }, skip = function() end, none = {} }
check("so does a table", Serialize.EncodeCanonical(mixed) == PlainText(mixed), Serialize.EncodeCanonical(mixed))
for size = 0, 70 do
    local bytes = {}
    for i = 1, size do bytes[i] = string.char((i * 97 + size * 31) % 256) end
    local text = table.concat(bytes)
    check("the checksum is the same at any length", Comm.Hash(text) == PlainHash(text), size)
end
local high = ("\255"):rep(9001)
check("and at its largest sums", Comm.Hash(high) == PlainHash(high))

--------------------------------------------------------------------------------
-- 2. A slice at a time
--------------------------------------------------------------------------------

local big = {}
for i = 1, 900 do big[i * 3] = { title = "Row " .. i, x = i / 7, list = { i, i + 1 } } end
local want = PlainHash(PlainText(big))
local calls, got, right = 0
Serialize.InSteps(function() return Comm.Hash(Serialize.EncodeCanonical(big)) end, 200, nil, function(ok, value)
    calls, got, right = calls + 1, value, ok
end)
check("a big one is not done at once", calls == 0 and #timers == 1)
check("other encoding runs straight through meanwhile", Serialize.EncodeCanonical(big) == PlainText(big))
local frames = 0
while #timers > 0 and frames < 1000 do
    Frame()
    frames = frames + 1
end
check("it is done once, over many frames, the same", calls == 1 and right and got == want and frames > 10, frames)

calls = 0
Serialize.InSteps(function() return Serialize.Encode({ 1 }) end, 200, nil, function(ok) calls = ok and calls + 1 end)
check("a small one is done at once", calls == 1 and #timers == 0)
local loop = {}
loop.me = loop
local failed = 0
Serialize.InSteps(function() return Serialize.Encode(loop) end, 200, nil, function(ok) if not ok then failed = failed + 1 end end)
check("an error is told once", failed == 1 and #timers == 0)
check("and leaves nothing stopped", Comm.Hash("abcd") == PlainHash("abcd"))

--------------------------------------------------------------------------------
-- 3. The table to send
--------------------------------------------------------------------------------

assert(loadfile(lfs_cwd .. "/Logic/Contribute.lua"))("Blackthornes", ns)
local Contribute = ns.Contribute
if Contribute.WithBuilt then
    local db = ns.db
    db.shareData = true
    db.learnedQuests, db.disenchantLog = {}, { items = {} }
    for i = 1, 600 do
        db.learnedQuests[90000 + i] = { title = "Quest " .. i, level = 10, rewards = { { 20000 + i, 10, 18, false } } }
        db.disenchantLog.items[i] = { casts = 9, got = { [10940] = { times = 5, total = 8 } } }
    end
    Comm.PlayerName = function() return "Ana Smith" end
    local sent, tables = {}, {}
    Comm.Send = function(_, kind, body) sent[#sent + 1] = kind .. body end
    Comm.SendTable = function(_, kind, value, _, to) tables[#tables + 1] = { kind = kind, value = value, to = to } end
    local ready = PlainHash(PlainText(Contribute:Payload()))

    Contribute:Hello()
    check("a big table is not built in one frame", #sent == 0 and #timers == 1, #timers)
    db.learnedQuests[90001] = nil
    db.disenchantLog.items[1] = nil
    db.learnedQuests[95000] = { title = "Later", rewards = {} }
    Contribute:Hello()
    check("a second hello waits for the same build", #timers == 1, #timers)
    frames = 0
    while #timers > 0 and frames < 1000 do
        Frame()
        frames = frames + 1
    end
    local hello = "Q" .. Contribute:Id() .. ":" .. ready
    check("then the hello goes, with the data as it was at the start",
        #sent > 0 and sent[1] == hello and sent[#sent] == hello and frames > 3, sent[1])

    local asker = Contribute.RECIPIENTS[1]
    Contribute:OnAsk(asker, Contribute:Id(), "WHISPER")
    local one = tables[1] and tables[1].value
    check("the table sent is that build", #tables == 1 and one.h == ready and one.i == Contribute:Id())
    one.h, one.i = nil, nil
    check("and matches its checksum", PlainHash(PlainText(one)) == ready)

    clock = clock + Contribute.PAYLOAD_KEEP + 1
    Contribute:OnAsk(asker, Contribute:Id(), "WHISPER")
    Contribute:OnAsk(asker, Contribute:Id(), "WHISPER")
    while #timers > 0 do Frame() end
    check("asked twice while it is built, it goes once", #tables == 2, #tables)

    clock = clock + Contribute.PAYLOAD_KEEP + 1
    sent = {}
    Contribute:Hello()
    db.shareData = false
    while #timers > 0 do Frame() end
    check("sharing turned off meanwhile sends nothing", #sent == 0)
end

Restore()
print(("shareslices: %d checks passed"):format(checks))
