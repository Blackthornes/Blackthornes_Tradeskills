-- What a full scan asks for every listing, made with less work.
--
-- What must hold:
--   1. A link's suffix and bonuses, read in place, are the ones splitting it
--      into fields gives, for any link.
--   2. A path to a game function is split once, and what it finds is asked
--      again every time: a function that comes, goes or changes is seen.
--   3. Kinds that never stack are told as before.

local GLOBALS = { "CreateFrame", "GetTime", "C_Item", "C_LinkFieldsTest" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

CreateFrame = function()
    return setmetatable({}, { __index = function() return function() end end })
end
GetTime = function() return 1000 end

local failures = 0
local function check(label, ok)
    if not ok then failures = failures + 1 end
    print(("  %s  %s"):format(ok and "ok   " or "FAIL ", label))
end

local ns = { COLORS = {}, NewModule = function() return {} end }
assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
local Util = ns.Util
Util.ResolveSuffix = nil

-- The plain way: every field in a table.
local function Fields(link)
    local fields = {}
    local body = type(link) == "string" and link:match("item:([%-%d:]+)")
    if not body then return fields end
    for field in (body .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = field end
    return fields
end
local function PlainSuffix(link)
    local suffix = tonumber(Fields(link)[7] or "")
    return suffix ~= 0 and suffix or nil
end
local function PlainBonuses(link)
    local fields, out = Fields(link), {}
    for i = 1, math.min(tonumber(fields[13] or "") or 0, 16) do
        local bonus = tonumber(fields[13 + i] or "")
        if bonus and bonus ~= 0 then out[#out + 1] = bonus end
    end
    return table.concat(out, ",")
end

local links = {
    "|cffffffff|Hitem:15012::::::::18:1485:::1:12722|h[x]|h|r",
    "|Hitem:15222::::::::14:1484::1:1:12719:1:28:5240:::::|h[x]|h",
    "|Hitem:2589|h[x]|h", "item:2589", "item:", "item:x", "", "nothing here",
    "item:x item:5:0:0:0:0:0:-14:0", "|Hitem:7:0:0:0:0:0:1005:0|h[item:9:1:1:1:1:1:3]|h",
    "|Hitem:7::::::::1:1:::99:1:2:3|h", "|Hitem:7::::::::1:1:::-2:1:2:3|h", "|Hitem:7::::::-:1:1:1:::2:-:4|h",
}
local seed = 5
local function Pick(most)
    seed = (seed * 16807) % 2147483647
    return seed % most
end
for _ = 1, 800 do
    local fields = {}
    for i = 1, 1 + Pick(34) do
        local kind = Pick(5)
        fields[i] = kind == 0 and tostring(Pick(15000)) or kind == 1 and "-" .. Pick(90) or kind == 2 and tostring(Pick(5)) or ""
    end
    links[#links + 1] = "|cff1eff00|Hitem:" .. table.concat(fields, ":") .. "|h[Some Belt]|h|r"
end

local suffixes, bonuses = true, true
for _, link in ipairs(links) do
    if Util.LinkSuffix(link) ~= PlainSuffix(link) then suffixes = false print("    " .. link) end
    if table.concat(Util.LinkBonuses(link), ",") ~= PlainBonuses(link) then bonuses = false print("    " .. link) end
end
check("the same suffix for every link", suffixes)
check("the same bonuses for every link", bonuses)
check("no link at all", Util.LinkSuffix(nil) == nil and #Util.LinkBonuses(nil) == 0 and #Util.LinkBonuses(5) == 0)

local path = "C_LinkFieldsTest.Ask.Me"
check("not there yet", Util.HasFunction(path) == false)
local first, second = function() end, function() end
C_LinkFieldsTest = { Ask = { Me = first } }
check("there once the game has it", Util.ResolvePath(path) == first and Util.HasFunction(path))
C_LinkFieldsTest.Ask.Me = second
check("a changed one is seen", Util.ResolvePath(path) == second)
local realGmatch, splits = string.gmatch, 0
string.gmatch = function(...) splits = splits + 1 return realGmatch(...) end
for _ = 1, 50 do Util.HasFunction(path) end
string.gmatch = realGmatch
check("asked fifty times more, never split again", splits == 0)
C_LinkFieldsTest = nil
check("gone again", select(2, Util.ResolvePath(path)) == false)

local kinds = { [1] = { 2, 1 }, [2] = { 2, 16 }, [3] = { 7, 5 }, [4] = { 9, 0 } }
C_Item = { GetItemInfoInstant = function(id)
    if id == 5 then error("not known") end
    return id, "", "", "", 0, kinds[id][1], kinds[id][2]
end }
check("a sword never stacks", Util.NeverStacks(1) == true)
check("a throwing knife does", Util.NeverStacks(2) == false)
check("cloth does", Util.NeverStacks(3) == false)
check("a recipe never stacks", Util.NeverStacks(4) == true)
check("one the game raises on is not said to", Util.NeverStacks(5) == false and Util.NeverStacks(nil) == false)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
if failures > 0 then error(("%d link field check(s) failed"):format(failures)) end
