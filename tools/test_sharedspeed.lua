-- The savings in the shared files (Logic/Travel.lua FILE_VERSION 12 and
-- UI/GlassLook.lua FILE_VERSION 21), outside WoW. The same file in all five
-- addons.
--
--   1. Two addons that ship the same travel tables keep one between them; an
--      addon with other values keeps its own.
--   2. Coloring a label again and again in the glass look makes nothing to
--      throw away, and gives the same colors and words as before.

local savedShared = _G.BlackthornesTravel
local savedQuality, savedFind = rawget(_G, "ITEM_QUALITY_COLORS"), string.find

local checks = 0
local function check(label, ok, detail)
    checks = checks + 1
    if not ok then
        _G.BlackthornesTravel, _G.ITEM_QUALITY_COLORS, string.find = savedShared, savedQuality, savedFind
        error(("sharedspeed: %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""), 0)
    end
end

--------------------------------------------------------------------------------
-- 1. One copy of the travel tables
--------------------------------------------------------------------------------

_G.BlackthornesTravel = nil

local function Addon(name, change)
    local ns = { db = {}, RegisterEvent = function() return true end }
    ns.NewModule = function(key)
        ns[key] = {}
        return ns[key]
    end
    for _, file in ipairs({ "Travel", "TravelZones", "TravelPaths" }) do
        assert(loadfile(lfs_cwd .. "/Data/" .. file .. ".lua"))(name, ns)
    end
    if change then change(ns) end
    assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))(name, ns)
    return ns
end

local one, two = Addon("One"), Addon("Two")
check("the tables are there", next(one.TRAVEL_DATA.flights) and next(one.TRAVEL_ZONES.maps) and next(one.TRAVEL_PATHS))
for _, key in ipairs({ "TRAVEL_DATA", "TRAVEL_ZONES", "TRAVEL_PATHS" }) do
    check("the second addon keeps the first one's " .. key, one[key] == two[key])
end
check("and reads that one", two.Travel.DATA == one.Travel.DATA and two.Travel.ZONES == one.Travel.ZONES
    and two.Travel.PATHS == one.Travel.PATHS)

local newer = Addon("Newer", function(ns) ns.TRAVEL_DATA.flights[2][4] = ns.TRAVEL_DATA.flights[2][4] + 1 end)
check("other values keep their own table", newer.TRAVEL_DATA ~= one.TRAVEL_DATA
    and newer.TRAVEL_DATA.flights[2][4] == one.TRAVEL_DATA.flights[2][4] + 1)
check("while the tables that match are still one", newer.TRAVEL_ZONES == one.TRAVEL_ZONES)
local less = Addon("Less", function(ns) ns.TRAVEL_ZONES.maps["Durotar"] = nil end)
check("a value missing is a difference too", less.TRAVEL_ZONES ~= one.TRAVEL_ZONES
    and less.TRAVEL_ZONES.maps["Durotar"] == nil and one.TRAVEL_ZONES.maps["Durotar"] ~= nil)
local more = Addon("More", function(ns) ns.TRAVEL_ZONES.maps["Nowhere"] = 1 end)
check("and a value added", more.TRAVEL_ZONES ~= one.TRAVEL_ZONES and one.TRAVEL_ZONES.maps["Nowhere"] == nil)
_G.BlackthornesTravel = savedShared

--------------------------------------------------------------------------------
-- 2. Labels in glass
--------------------------------------------------------------------------------

_G.ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.44, b = 0.87 }, [4] = { r = 0.64, g = 0.21, b = 0.93 } }
local ns = {}
assert(loadfile(lfs_cwd .. "/UI/GlassLook.lua"))("Blackthornes_Test", ns)
local Glass = ns.GlassLook
Glass.On = function() return true end

local shownText, sr, sg, sb
local label = {
    SetText = function(_, text) shownText = text end,
    GetText = function() return shownText end,
    SetTextColor = function(_, r, g, b) sr, sg, sb = r, g, b end,
    GetTextColor = function() return sr, sg, sb, 1 end,
}
Glass.LiftLabel(label)

local function Garbage(fn)
    fn()
    collectgarbage()
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 200 do fn() end
    local made = collectgarbage("count") - before
    collectgarbage("restart")
    return made
end

local made = Garbage(function()
    label:SetTextColor(0.9, 0.8, 0.5)
    label:SetText("Plain words")
    label:GetText()
    label:GetTextColor()
end)
check("coloring a label 200 times leaves nothing behind", made < 1, made .. " KB")
check("plain words and colors are as given", shownText == "Plain words" and sr == 0.9 and sg == 0.8 and sb == 0.5)

label:SetTextColor(0, 0.44, 0.87)
local rare = Glass.QUALITY[3]
check("the game's rare blue is still lifted", sr == rare[1] and sg == rare[2] and sb == rare[3])
local r, g, b = label:GetTextColor()
check("and reads back as given", r == 0 and g == 0.44 and b == 0.87)
label:SetText("|cff0070ddSword|r")
check("a rare link's code is still lifted", shownText == "|cff" .. Glass.QUALITY_CODE["0070dd"] .. "Sword|r", shownText)
check("and reads back as given", label:GetText() == "|cff0070ddSword|r")

-- Words the client won't let us search (a secret value) come back as they were.
string.find = function() error("secret") end
label:SetText("Kept back")
string.find = savedFind
check("words that can't be searched are shown as they are", shownText == "Kept back")

_G.ITEM_QUALITY_COLORS = savedQuality
print(("  sharedspeed: %d checks passed"):format(checks))
