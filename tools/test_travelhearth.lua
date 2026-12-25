-- Where your Hearthstone lands (Logic/Travel.lua, the same file in all five
-- addons, and so is this test).
--
-- What must hold:
--   1. A Hearthstone into another zone keeps the spot it lands on.
--   2. A Hearthstone into the zone it was cast in, then a ride into the
--      next zone 40 seconds later: the inn's spot is not that zone line,
--      and the ride counts as a crossing on foot.
--   3. A Hearthstone across the sea with a 30 second loading screen keeps
--      the spot it lands on.
--   4. A loading screen two minutes after a Hearthstone (a boat across the
--      sea) keeps nothing for it.

local kit = dofile(lfs_cwd .. "/tools/sharedkit.lua")
local check = kit.check
kit.Keep("GetTime", "GetBindLocation", "UnitOnTaxi", "C_Timer", "GetInstanceInfo", "UnitGUID", "C_Map")

local clock = 100
local bind = "Goldshire"
GetTime = function() return clock end
GetBindLocation = function() return bind end
UnitOnTaxi = function() return false end
UnitGUID = function() return "Player-1-00000001" end
C_Timer, GetInstanceInfo, C_Map = nil, nil, nil

local where
local ns = {
    db = {},
    TravelHost = {
        Here = function() return where end,
        InInstance = function() return false end,
    },
    TRAVEL_DATA = { flights = {}, paths = {}, docks = {}, rides = {}, teleports = {} },
    TRAVEL_ZONES = {
        maps = {}, inside = {}, aliases = {}, levels = {}, sides = {},
        borders = {
            ["Elwynn Forest"] = { "Westfall" },
            ["Westfall"] = { "Elwynn Forest" },
            ["Durotar"] = {},
        },
    },
}
local Travel = kit.Travel(ns)

local function Kept(name)
    local spot = ns.db.travelHearth and ns.db.travelHearth[name]
    return spot, spot and table.concat({ spot[1], spot[2], spot[3] }, ",") or "nothing"
end

-- 1. In Westfall, the Hearthstone takes you to Goldshire in Elwynn.
where = { continent = 0, north = -10500, west = 1000, zone = "Westfall" }
Travel:OnZoneChanged()
Travel:OnSpellCast(Travel.HEARTH_SPELL)
clock = clock + 1
where = { continent = 0, north = -9460, west = 60, zone = "Elwynn Forest" }
Travel:OnZoneChanged()
local spot, words = Kept("Goldshire")
check("a Hearthstone into another zone keeps where it lands", spot and spot[2] == -9460 and spot[3] == 60, words)
check("and the landing is no crossing on foot", next(ns.db.travelCrossings or {}) == nil)

-- 2. East in Elwynn, the Hearthstone takes you to the inn: the same zone,
-- no zone change. 40 seconds later you ride into Westfall.
ns.db.travelHearth = nil
where = { continent = 0, north = -9300, west = -900, zone = "Elwynn Forest" }
Travel:OnSpellCast(Travel.HEARTH_SPELL)
clock = clock + 40
where = { continent = 0, north = -9600, west = 1200, zone = "Westfall" }
Travel:OnZoneChanged()
spot, words = Kept("Goldshire")
check("a ride after a Hearthstone into the same zone is not where it lands", spot == nil, words)
local crossing = ns.db.travelCrossings and ns.db.travelCrossings["Elwynn Forest|Westfall"]
check("the ride counts as a crossing on foot", crossing and crossing[2] == -9600 and crossing[3] == 1200)

-- 3. Across the sea: the Hearthstone brings a 30 second loading screen.
bind = "Razor Hill"
where = { continent = 0, north = -9600, west = 1200, zone = "Westfall" }
Travel:OnSpellCast(Travel.HEARTH_SPELL)
clock = clock + 30
where = { continent = 1, north = 320, west = -4700, zone = "Durotar" }
Travel:LoadingDone()
clock = clock + 2
Travel:OnZoneChanged()
spot, words = Kept("Razor Hill")
check("after a long loading screen it keeps where it lands", spot and spot[1] == 1 and spot[2] == 320, words)

-- 4. A Hearthstone into the zone it was cast in, then two minutes later a
-- boat across the sea, with its loading screen.
ns.db.travelHearth = nil
Travel:OnSpellCast(Travel.HEARTH_SPELL)
clock = clock + 120
where = { continent = 0, north = -3800, west = -600, zone = "Wetlands" }
Travel:LoadingDone()
clock = clock + 2
Travel:OnZoneChanged()
spot, words = Kept("Razor Hill")
check("a loading screen long after keeps nothing", spot == nil, words)

kit.Done("travelhearth")
