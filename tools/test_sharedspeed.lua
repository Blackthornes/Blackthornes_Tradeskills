-- The savings in the shared files (Logic/Travel.lua FILE_VERSION 13,
-- UI/TravelTrail.lua and UI/GlassLook.lua FILE_VERSION 21), outside WoW. The
-- same file in all five addons.
--
--   1. Two addons that ship the same travel tables keep one between them; an
--      addon with other values keeps its own.
--   2. Coloring a label again and again in the glass look makes nothing to
--      throw away, and gives the same colors and words as before.
--   3. The minimap trail looks ten times a second. With no arrow up a look
--      leaves the clock alone and makes nothing to throw away, and an arrow
--      that starts after a long rest gets its dots on the next look.
--   4. A read of the client gives every answer, gaps too, and nil for one
--      that breaks.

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

--------------------------------------------------------------------------------
-- 3. The minimap trail at rest
--------------------------------------------------------------------------------

local GLOBALS = { "GetTime", "CreateFrame", "Minimap", "GetCVar", "GetMinimapShape", "IsIndoors", "GetPlayerFacing",
    "C_Map", "UnitOnTaxi", "IsInInstance" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = rawget(_G, key) end
local plainCheck = check
check = function(label, ok, detail)
    if not ok then
        for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
    end
    plainCheck(label, ok, detail)
end

local shown, onUpdate = 0, nil
local function Region()
    local region = { on = true }
    for _, name in ipairs({ "SetTexture", "SetSize", "SetVertexColor", "SetAlpha", "SetPoint", "ClearAllPoints",
        "SetAllPoints", "SetFrameLevel" }) do
        region[name] = function() end
    end
    function region:Show() if not self.on then self.on, shown = true, shown + 1 end end
    function region:Hide() if self.on then self.on, shown = false, shown - 1 end end
    function region:IsShown() return self.on end
    function region:SetScript(_, fn) onUpdate = fn end
    function region:CreateTexture() shown = shown + 1 return Region() end
    return region
end
local now, asked = 100, 0
GetTime = function() asked = asked + 1 return now end
CreateFrame = function() return Region() end
Minimap = { GetWidth = function() return 140 end, GetFrameLevel = function() return 1 end,
    GetZoom = function() return 0 end }
GetCVar = function() return "0" end
GetMinimapShape, IsIndoors, GetPlayerFacing = nil, nil, nil

_G.BlackthornesTravel = nil
local trailNS = Addon("Blackthornes_Test")
assert(loadfile(lfs_cwd .. "/UI/TravelTrail.lua"))("Blackthornes_Test", trailNS)
local Trail = trailNS.TravelTrail
local pill = Region()
pill.on = false
local state = { mode = "point", trip = { continent = 0, north = 300, west = 0 } }
local here = { continent = 0, north = 0, west = 0, map = 1 }
local db, dial = {}, { frame = pill }
trailNS.TravelHost = {
    DB = function() return db end,
    Dial = function() return dial end,
    State = function() return state end,
    Here = function() return here end,
    InInstance = function() return false end,
}
Trail:OnEnable()
asked = 0
local rest = Garbage(function() onUpdate(nil, 0.1) end)
check("200 looks with no arrow up leave nothing behind", rest < 1, rest .. " KB")
check("and never ask the clock", asked == 0, asked)

now = now + 7200
pill.on = true
onUpdate(nil, 0.1)
check("an arrow after a long rest has its dots on the next look", shown == 16, shown)
local trail = _G.BlackthornesTravel.trail
check("and says so to the other copies, by the clock now", trail and trail.by == "Blackthornes_Test" and trail.at == now)
pill.on = false
onUpdate(nil, 0.1)
check("the dots go with the arrow", shown == 0, shown)
_G.BlackthornesTravel.trail = { by = "Another", at = now }
pill.on = true
now = now + 0.4
onUpdate(nil, 0.1)
check("another copy that drew just now keeps the trail", shown == 0, shown)
now = now + 0.2
onUpdate(nil, 0.1)
check("and gives it up once it stops", shown == 16, shown)

--------------------------------------------------------------------------------
-- 4. Reading the client
--------------------------------------------------------------------------------

local Host = trailNS.Travel.Host
trailNS.TravelHost = nil
C_Map = { GetBestMapForUnit = function() return 7 end,
    GetPlayerMapPosition = function() return { GetXY = function() return 0.25, 0.75 end } end }
local spot = Host.Here()
check("where you stand reads the same", spot and spot.map == 7 and spot.x == 0.25 and spot.y == 0.75)
C_Map.GetPlayerMapPosition = function() error("secret") end
check("a read that breaks gives nothing", Host.Here() == nil)
IsInInstance = function() return nil, "none" end
check("a nil first answer stays nil", Host.InInstance() == false)

local Number, Readable = trailNS.Travel.Number, trailNS.Travel.Readable
local secret = setmetatable({}, { __add = function() error("secret") end, __concat = function() error("secret") end })
check("numbers read as before", Number(5) == 5 and Number(0) == 0 and Number(0 / 0) == nil and Number("5") == nil
    and Number(true) == nil and Number(nil) == nil and Number(secret) == nil)
check("words read as before", Readable("Durotar") == "Durotar" and Readable("") == nil and Readable(5) == nil
    and Readable(nil) == nil and Readable(secret) == nil)
local reads = Garbage(function() Number(5) Readable("Durotar") Host.InInstance() end)
check("200 reads leave nothing behind", reads < 1, reads .. " KB")

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared
print(("  sharedspeed: %d checks passed"):format(checks))
