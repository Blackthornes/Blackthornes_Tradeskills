-- Boat and zeppelin waits (Logic/Travel.lua and Data/Travel.lua, the same
-- in all five addons, and so is this test).
--
-- A player waiting in Orgrimmar was told the zeppelin to Grom'gol left in
-- about a minute when it was over three minutes off, and was sent that way
-- to Undercity though a zeppelin there leaves from the same tower. The
-- loop was guessed from one ride (270 seconds for a loop of 356), so an
-- hour later the wait was a random number, and the search believed it.
-- Now the loop comes from the client's tables, a ride only says where in
-- its loop the ship is, and that holds for some hours on that realm.
--
-- The file is loaded by itself with a small world of its own, so the test
-- runs the same in every addon.
--
-- The world: continent 0 holds dock "west" (north 0, west 0); continent 1
-- holds docks "east" (north 0, west 0) and "south" (north -3000, west 0)
-- and the goal by "south". Boat west>east: loop 400, 150 there, 130 back,
-- so 60 waiting at each end. Boat west>south: loop 600, 120 there, 200
-- back, 140 waiting. Walking east to south is 3000 yards (about 470 seconds).
--
-- What must hold:
--   1. Before any ride: the step says "Wait times show after your first
--      ride", and a trip counts half a loop of waiting.
--   2. A ride that took as long as the ship does is kept, for this realm.
--   3. Not a ride: too quick, too slow, a flight, or a Hearthstone between.
--   4. The step says when the one you can catch leaves, hours later too.
--   5. The far end leaves once the ship has sailed there and waited.
--   6. An old ride, another realm's or a guessed row from an older version
--      gives no time, and none is deleted.
--   7. The search counts the real wait: the boat that comes soonest wins.
--   8. Another copy's newer timetable is read; the arrow check counts them.
--   9. One dock ticker.
--  10. On board: the trip holds, and nothing says when the ship leaves.
--  11. The shipped docks and loops: Orgrimmar to Undercity never goes by
--      Grom'gol, and each ship has a dock of its own.
--  12. Out at sea, where the client names no zone, the trip goes on.
--  13. The newer boats and the skycutters, each for its own side, and the
--      boat with three stops.

local GLOBALS = { "GetTime", "GetServerTime", "UnitFactionGroup", "UnitOnTaxi", "InCombatLockdown", "UnitGUID",
    "C_Map", "GetBindLocation", "C_Timer", "UnitLevel", "UnitIsGhost", "C_DeathInfo", "GetCorpseMapPosition", "GetUnitSpeed", "IsFalling" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end
local savedShared = _G.BlackthornesTravel

local failures = 0
local function check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

local clock, server, taxi = 100, 1000000, false
GetTime = function() return clock end
GetServerTime = function() return server end
UnitFactionGroup = function() return "Alliance" end
UnitOnTaxi = function() return taxi end
InCombatLockdown = function() return false end
local realm = 1
UnitGUID = function() return realm and ("Player-" .. realm .. "-00000001") end
UnitLevel = function() return 20 end
UnitIsGhost = function() return false end
GetBindLocation, C_Timer, C_DeathInfo, GetCorpseMapPosition = nil, nil, nil, nil
C_Map = { GetMapInfo = function() return nil end }
_G.BlackthornesTravel = nil

local ns = {
    db = {},
    TRAVEL_DATA = {
        flights = {}, paths = {}, teleports = {},
        docks = {
            west = { "West Dock", 0, 0, 0, "West" },
            east = { "East Dock", 1, 0, 0, "East" },
            south = { "South Dock", 1, -3000, 0, "South" },
        },
        rides = {
            { "west", "east", "boat", "AH", 400, 150, 130, 210 },
            { "west", "south", "boat", "AH", 600, 120, 200, 260 },
        },
    },
    TRAVEL_ZONES = { maps = {}, borders = {}, inside = {}, aliases = {}, levels = {}, sides = {} },
}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local chunk = assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))
chunk("Blackthornes_Test", ns)
local Travel = ns.Travel

if not (Travel.WatchDocks and Travel.RideWait and Travel.NoteRide) then
    check("Travel learns boat rides (WatchDocks, RideWait, NoteRide)", false)
    print(("  travelboats: %d failed"):format(failures))
    for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
    _G.BlackthornesTravel = savedShared
    return
end

local goal = { continent = 1, north = -3000, west = 50, zone = "South", name = "Camp" }
local target = { name = "Camp", zone = "South" }
Travel.WorldOf = function() return goal end
Travel.Host.InInstance = function() return false end

local function At(continent, north, west) return { continent = continent, north = north, west = west, zone = "West" } end
local function Trip(here)
    Travel.plan, Travel.due = nil, true
    clock = clock + 100
    return Travel:Use(target, here, clock)
end

-- 1. Before any ride.
local farHere = At(0, 0, 400)      -- 400 yards from the west dock: 62.5 s walk
local trip = Trip(farHere)
check("a trip by boat", trip and trip.step and trip.step.kind == "boat", trip and trip.line)
check("the boat to South Dock", trip and trip.line == "Take the boat to South Dock", trip and trip.line)
check("before a ride, the step says times come later",
    trip and trip.small == "Wait times show after your first ride", trip and trip.small)
check("and nothing is kept", ns.db.travelBoats == nil)
trip = Trip(At(0, 10, 10))
check("at the dock before a ride: get on when it stops", trip and trip.small == "Get on when it stops",
    trip and trip.small)

-- 2. A ride west to east: last seen at the west dock 16 seconds after the
-- boat left, first seen at the east dock 16 seconds before it stopped.
local EDGE = Travel.DOCK_EDGE
Travel.seenDocks = nil
Travel:WatchDocks(At(0, 20, 0), server)
server = server + 2
Travel:WatchDocks(At(0, 200, 0), server)          -- the boat has left the dock
local left = server - 2
server = left + 150 - 2 * EDGE
local delay = Travel:WatchDocks(At(1, 30, 0), server)
local kept = ns.db.travelBoats and ns.db.travelBoats["west>east@1"]
check("the ride is kept, for this realm", kept ~= nil)
check("left before it was out of the dock's reach", kept and kept.leave == left - EDGE, kept and kept.leave)
check("the loop is the tables'", kept and kept.loop == 400, kept and kept.loop)
check("one ride seen", kept and kept.seen == 1, kept and kept.seen)
check("looks often near a dock", delay == Travel.DOCK_LOOK, delay)
server = server + 2
Travel:WatchDocks(At(1, 40, 0), server)
check("standing at the dock is not a second ride", kept and ns.db.travelBoats["west>east@1"].seen == 1)
check("far from docks, looks less often", Travel:WatchDocks(At(1, 1500, 0), server) == Travel.DOCK_FAR_LOOK)

-- 3. Not a ride. The boat takes 118 seconds from dock to dock as seen.
local function Ride(seconds, between)
    ns.db.travelBoats = nil
    Travel.seenDocks = nil
    Travel:WatchDocks(At(0, 0, 0), server)
    if between then between() end
    server = server + seconds
    if not taxi then Travel:WatchDocks(At(1, 0, 0), server) end
    taxi = false
    return ns.db.travelBoats and ns.db.travelBoats["west>east@1"]
end
check("a portal is not a ride", Ride(40) == nil)
check("by way of another harbor is not a ride", Ride(480) == nil)
check("a flight between is not a ride", Ride(118, function()
    taxi = true
    Travel:LookAtDocks()
end) == nil)
check("a Hearthstone between is not a ride", Ride(118, function() Travel:OnSpellCast(Travel.HEARTH_SPELL) end) == nil)
check("a plain ride still counts", Ride(118) ~= nil)
check("a few seconds late still counts", Ride(130) ~= nil)
realm = nil
check("with no realm to tell, nothing is kept", Ride(118) == nil)
realm = 1

-- 4. A known ride, on the trip's own boat (west>south).
local BASE = 2000000
local function Known(at) return { leave = BASE, ride = 120, loop = 600, seen = 1, at = at or BASE } end
ns.db.travelBoats = { ["west>south@1"] = Known() }
server = BASE + 600 * 10 + 100          -- 100 seconds after it left: next in 500
trip = Trip(At(0, 10, 10))
check("at the dock: leaves in about 8 minutes", trip and trip.small == "Leaves in about 8 minutes",
    trip and trip.small)
trip = Trip(farHere)
-- 62.5 s walk: you reach the dock at +162.5, the next leaves at +600.
check("away: counts the walk, the one you can catch", trip and trip.small == "Leaves in about 8 minutes",
    trip and trip.small)
server = BASE + 600 * 30 + 500          -- five hours on, still right
trip = Trip(farHere)
check("hours later, about 2 minutes", trip and trip.small == "Leaves in about 2 minutes", trip and trip.small)
server = BASE + 600 * 10 + 570          -- you'd miss it: the next one, 630 s off
trip = Trip(farHere)
check("missing it, the next one", trip and trip.small == "Leaves in about 11 minutes", trip and trip.small)
server = BASE + 600 * 10 + 580
trip = Trip(At(0, 0, 0))
check("one minute reads as one minute", trip and trip.small == "Leaves in about 1 minute", trip and trip.small)

-- 5. The far end: 120 there and 140 waiting, so it leaves south at +260,
-- and a ride seen that way says the same loop.
local wait, length = Travel:RideWait("south", "west", BASE + 600 * 10)
check("the far end leaves once it has sailed there and waited", wait == 260, wait)
check("and takes its own time back", length == 200, length)
wait = Travel:RideWait("west", "south", BASE + 600 * 10)
check("leaving at the very moment counts", wait == 0, wait)
check("an unknown ride has no wait", Travel:RideWait("west", "east", server) == nil)
ns.db.travelBoats = nil
Travel:NoteRide("south", "west", BASE + 260 + EDGE, BASE + 460 - EDGE)
wait = Travel:RideWait("west", "south", BASE + 600)
check("a ride back tells when it leaves here", wait == 0, wait)
Travel:NoteRide("west", "south", BASE + 600 + EDGE, BASE + 720 - EDGE)
check("a second ride counts two", ns.db.travelBoats["west>south@1"].seen == 2)
check("a pair with no ride is not kept", Travel:NoteRide("east", "south", 1, 151) == nil)

-- 6. No time is better than a wrong one.
server = BASE + Travel.RIDE_FRESH + 1
local guessed = { leave = BASE, ride = 85, loop = 270, seen = 11, at = server }
ns.db.travelBoats = { ["west>south@1"] = Known(), ["west>south"] = guessed, ["west>south@2"] = Known(server) }
check("an old ride gives no time", Travel:RideWait("west", "south", server) == nil)
trip = Trip(farHere)
check("and the step does not promise a first ride", trip and trip.small == "", trip and trip.small)
realm = 3
check("nor does another realm's ride or an older version's guess", Travel:RideWait("west", "south", server) == nil)
realm = 2
check("the realm's own ride does", Travel:RideWait("west", "south", server) ~= nil)
realm = 1
check("the old row is left alone", ns.db.travelBoats["west>south"] == guessed)

-- 7. The search counts the wait. From the west dock to the goal: boat to
-- south (120 s + wait) or boat to east (150 s + wait) and a 470 s walk.
local here = At(0, 0, 0)
local side = "A"
server = 4000000
ns.db.travelBoats = {
    ["west>south@1"] = { leave = 4000000, ride = 120, loop = 600, seen = 1, at = 4000000 },
    ["west>east@1"] = { leave = 4000000, ride = 150, loop = 400, seen = 1, at = 4000000 },
}
local legs, cost = Travel:Search(here, goal, side, {}, nil, { now = 4000000 + 10 })
local function Kinds(list)
    local out = {}
    for _, leg in ipairs(list or {}) do out[#out + 1] = leg.kind .. ":" .. tostring(leg.to.dock or leg.to.key) end
    return table.concat(out, " ")
end
-- South's boat just left (590 + 120, and a short walk); east's leaves in 390.
check("the boat that is there soonest wins", legs and Kinds(legs):find("boat:south") ~= nil, Kinds(legs))
check("with its real wait", cost and cost > 710 and cost < 730, cost)
-- A minute later the kept way costs a minute less.
local _, later = Travel.FromHere(legs, here, nil, 4000000 + 70)
check("a kept way counts the wait left", later and math.abs(cost - later - 60) < 0.01, later)
legs, cost = Travel:Search(here, goal, side, {}, nil, {})
check("without a clock, half a loop of waiting", cost and cost > 420 and cost < 440, cost)

-- 8. Another copy's newer timetable, and the arrow check.
local other = { Saved = function(_, key)
    if key == "travelBoats" then
        return { ["west>east@1"] = { leave = 4000100, ride = 150, loop = 400, seen = 3, at = 4000100 } }
    end
end }
_G.BlackthornesTravel.copies.Other = { version = 99, module = other }
local table1 = Travel:Timetable("west>east")
check("another copy's newer timetable is read", table1 and table1.leave == 4000100, table1 and table1.leave)
local line = Travel.RideCheck and Travel:RideCheck() or ""
check("the arrow check counts known rides", line == "  boat and zeppelin times known: 2 of 2", line)
_G.BlackthornesTravel.copies.Other = nil

-- 9. The dock ticker: one ticker, never a timer that sets itself again
-- (a test that runs every waiting timer would never end), looking each
-- beat near a dock and every few beats far from all of them.
local tickers, afters = 0, 0
C_Timer = { After = function() afters = afters + 1 end,
    NewTicker = function(_, fn) tickers = tickers + 1 return { fn = fn } end }
Travel.dockTicker = nil
Travel:OnEnable()
Travel:OnEnable()
check("one dock ticker", tickers == 1, tickers)
check("no timer that sets itself again", afters == 0, afters)
C_Timer = nil
local looks = 0
local realLook = Travel.LookAtDocks
local spot = At(0, 0, 0)
Travel.Host.Here = function() return spot end
Travel.LookAtDocks = function(self) looks = looks + 1 return realLook(self) end
Travel.nextDockLook = nil
for beat = 0, 9 do Travel:DockTick(5000 + beat * 2) end
check("near a dock, a look each beat", looks == 10, looks)
looks, spot = 0, At(0, 3000, 3000)
Travel.nextDockLook = nil
for beat = 0, 9 do Travel:DockTick(6000 + beat * 2) end
check("far from docks, a look every five beats", looks == 2, looks)
Travel.LookAtDocks = realLook

-- 10. On board. Stand at the dock, then be carried off with no speed of
-- your own: the trip holds and says where the ship goes.
local speed = 0
GetUnitSpeed = function() return speed end
IsFalling = function() return false end
Travel.seenDocks, Travel.riding, Travel.rideSpot, Travel.nextDockLook = nil, nil, nil, nil
spot = At(0, 0, 0)
trip = Trip(spot)
check("waiting at the dock", trip and trip.line == "Wait here for the boat to South Dock", trip and trip.line)
local beat = clock
local function Beat(continent, north, own)
    beat, server, speed = beat + 2, server + 2, own or 0
    clock = beat
    spot = At(continent, north, 0)
    Travel:DockTick(beat)
end
Beat(0, 0)
Beat(0, 14, 7)
Beat(0, 28, 7)
check("walking about the dock is not a ride", not Travel.riding)
Beat(0, 28)
Beat(0, 31)
Beat(0, 40)
Beat(0, 60)
check("carried off: on board", Travel.riding ~= nil)
trip = Travel:Use(target, spot, clock)
check("on board, the line is the ship's", trip and trip.line == "Take the boat to South Dock", trip and trip.line)
check("and nothing says when it leaves", trip and trip.small == "" and trip.riding == true, trip and trip.small)
check("the arrow does not point back at the dock", trip and trip.continent == nil)
Beat(0, 110, 7)
check("walking on deck is still on board", Travel.riding ~= nil)
Beat(1, -2800)
Beat(1, -2850)
check("across the sea, still on board", Travel.riding ~= nil)
check("a ride is not a walk to learn a path from", Travel.walk == nil)
Beat(1, -2990)
Beat(1, -3000)
Beat(1, -3000)
check("standing still at the far dock ends it", Travel.riding == nil)
check("and the trip is worked out afresh", Travel.due == true)
local realWorth = Travel.WorthATrip
Travel.WorthATrip = function() return true end
trip = Travel:Use(target, spot, clock)
check("the next step is the walk, step 2 of 2", trip and trip.step.kind == "walk" and trip.index == 2 and trip.count == 2,
    trip and (trip.line .. " " .. trip.index .. " of " .. trip.count))

-- 12. The goal is on this continent and the client names no zone here.
local before = Travel.plan
Travel.due = true
Travel.WorthATrip = function() return false end
local atSea = { continent = 1, north = -2000, west = 0 }
check("no zone out at sea keeps the trip", before and Travel:Plan(target, atSea, clock) == before)
Travel.due = true
check("but not for good", Travel:Plan(target, atSea, clock + Travel.NO_ZONE_KEEP + 1) == nil)
Travel.WorthATrip = realWorth

-- 11. The shipped tables, with a Horde player on the Orgrimmar tower on the
-- way to Tarren Mill.
C_Timer = nil
_G.BlackthornesTravel = nil
UnitFactionGroup = function() return "Horde" end
local real = { db = {} }
real.NewModule = function(name) local m = {} real[name] = m return m end
real.RegisterEvent = function() end
assert(loadfile(lfs_cwd .. "/Data/Travel.lua"))("Blackthornes_Test", real)
assert(loadfile(lfs_cwd .. "/Data/TravelZones.lua"))("Blackthornes_Test", real)
assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))("Blackthornes_Test", real)
local T, data = real.Travel, real.TRAVEL_DATA
local tower = { continent = 1, north = 1340, west = -4645, zone = "Durotar" }
local mill = { continent = 0, north = -20, west = -900, zone = T.Host.ZoneOf("Hillsbrad"), name = "Tarren Mill" }
local now = 6000000
server = now
local detours, seen = 0, {}
for wait = 0, 340, 20 do
    -- The one to Grom'gol leaves now, and the next from there is right behind.
    real.db.travelBoats = {
        ["orgrimmar>undercity@1"] = { leave = now + wait - 356.3, at = now },
        ["orgrimmargromgol>gromgol@1"] = { leave = now + 10, at = now },
        ["undercitygromgol>gromgolundercity@1"] = { leave = now + 105 - 96 - 60, at = now },
    }
    local way = T:Search(tower, mill, "H", { [11] = true, [13] = true, [20] = true }, nil, { now = now })
    seen[#seen + 1] = Kinds(way)
    if not way or not Kinds(way):find("zeppelin:undercity", 1, true) or Kinds(way):find("gromgol") then detours = detours + 1 end
end
check("Orgrimmar to Undercity is one zeppelin, never by way of Grom'gol", detours == 0, seen[#seen])
local way = T:Search(tower, { continent = 0, north = -12400, west = 150, zone = T.Host.ZoneOf("Stranglethorn"), name = "Camp" },
    "H", {}, nil, { now = now })
check("Grom'gol itself is one zeppelin too", way and Kinds(way):find("zeppelin:gromgol") ~= nil
    and not Kinds(way):find("undercity"), Kinds(way))
local used, shared, wrong = {}, nil, nil
for _, ride in ipairs(data.rides) do
    -- One ship calls at Menethil Harbor, Southshore and Auberdine, so its
    -- three rides share those docks: they have the same loop.
    for index = 1, 2 do
        check("a dock for " .. ride[index], data.docks[ride[index]] ~= nil)
        if used[ride[index]] and used[ride[index]] ~= ride[5] then shared = ride[index] end
        used[ride[index]] = ride[5]
    end
    -- It waits at b before it leaves b, and at a before the loop is over.
    local loop, there, back, turn = ride[5], ride[6], ride[7], ride[8]
    if not (turn - there >= 29.9 and loop - turn - back >= 29.9) then wrong = ride[1] .. " to " .. ride[2] end
end
check("every ship waits at both ends", wrong == nil, wrong)
check("each ship has a dock of its own", shared == nil, shared)

-- 13. The newer boats and the skycutters.
local function Way(side, from, to)
    return Kinds(T:Search(from, to, side, {}, nil, { now = now }))
end
local function Spot(continent, north, west, zone) return { continent = continent, north = north, west = west, zone = zone, name = zone } end
local stormwind, darkshore = Spot(0, -8833, 628, "Stormwind City"), Spot(1, 6400, 500, "Darkshore")
local isle, hills = Spot(2991, 2100, 740, "Zephras Isle"), Spot(0, -850, -570, "Hillsbrad Foothills")
local tanaris, glades = Spot(1, -7200, -3800, "Tanaris"), Spot(0, -8200, -5600, "Riverglades")
check("Stormwind to Darkshore is one boat", Way("A", stormwind, darkshore):find("boat:auberdinestormwind", 1, true) ~= nil,
    Way("A", stormwind, darkshore))
check("not for the Horde", not Way("H", stormwind, darkshore):find("stormwind", 1, true), Way("H", stormwind, darkshore))
local strait, island = Spot(1, -4400, 1500, "Feralas"), Spot(1, -4400, 3250, "Feralas")
check("the Forgotten Coast boat, not a swim", Way("A", strait, island):find("boat:feathermoon", 1, true) ~= nil,
    Way("A", strait, island))
check("and back", Way("A", island, strait):find("boat:forgottencoast", 1, true) ~= nil, Way("A", island, strait))
check("a walk on the island is a walk", Way("A", island, Spot(1, -4300, 3300, "Feralas")) == "walk:goal",
    Way("A", island, Spot(1, -4300, 3300, "Feralas")))
check("Southshore has its boat", Way("A", hills, darkshore):find("boat:auberdine", 1, true) ~= nil, Way("A", hills, darkshore))
for _, side in ipairs({ "A", "H" }) do
    check("Tanaris to Riverglades for side " .. side, Way(side, tanaris, glades):find("boat:powderfuse", 1, true) ~= nil,
        Way(side, tanaris, glades))
end
check("the Alliance skycutter to Zephras Isle", Way("A", hills, isle):find("skycutter:valanaardalaran", 1, true) ~= nil,
    Way("A", hills, isle))
check("and the Horde's", Way("H", Spot(1, -1200, 30, "Thunder Bluff"), isle):find("skycutter:valanaarmulgore", 1, true) ~= nil,
    Way("H", Spot(1, -1200, 30, "Thunder Bluff"), isle))

-- The three-stop boat, with Southshore between: a ride all the way counts,
-- though Southshore's dock was seen on the way, and tells both ends' times.
real.db.travelBoats = {}
T.seenDocks = nil
local gone = 7000000
local function Dock(key) local row = data.docks[key] return { continent = row[2], north = row[3], west = row[4] } end
T:WatchDocks(Dock("menethilauberdine"), gone + EDGE)
for at = 142 - EDGE, 202 + EDGE, 2 do T:WatchDocks(Dock("southshore"), gone + at) end
T:WatchDocks(Dock("auberdine"), gone + 287 - EDGE)
local whole = real.db.travelBoats["menethilauberdine>auberdine@1"]
check("a ride by way of Southshore is kept", whole ~= nil and math.abs(whole.leave - gone) <= 1, whole and whole.leave)
check("so is each part of it", real.db.travelBoats["menethilauberdine>southshore@1"] ~= nil
    and real.db.travelBoats["southshore>auberdine@1"] ~= nil)
local back = T:RideWait("auberdine", "menethilauberdine", gone + 300)
check("Auberdine's boat leaves after its minute there", back and math.abs(back - 46.7) <= 1, back)
check("no ride where the tables list none", T:RideWait("southshore", "stormwindharbor", gone) == nil)
back = T:RideWait("southshore", "menethilauberdine", gone + 150)
check("Southshore's boat back goes by Auberdine", back and math.abs(back - 52.1) <= 1, back)

-- On board from Menethil Harbor to Auberdine: the minute at Southshore is
-- not the end of the ride, and standing still at Auberdine is.
local tick, aboard = 0, nil
T.Host.Here = function() return aboard end
local function Look(key, off)
    tick, server, speed = tick + 2, server + 2, 0
    aboard = Dock(key)
    aboard.north = aboard.north + (off or 0)
    T:RideTick(tick)
end
local function Ends(to)
    T.plan = { steps = { { kind = "boat", from = { dock = "menethilauberdine" }, to = { dock = to } } } }
    T.riding, T.rideSpot = tick, nil
    Look("southshore", 30)
    Look("southshore")
    for _ = 1, 30 do Look("southshore") end
    return T.riding == nil
end
check("Southshore's stop is on the way to Auberdine", not Ends("auberdine"))
Look("auberdine", 30)
Look("auberdine")
Look("auberdine")
check("Auberdine is the end", T.riding == nil)
check("Southshore is the end when you go there", Ends("southshore"))
T.plan, T.riding = nil, nil

-- The skycutter's words.
local flight = { kind = "skycutter", from = { name = "Dalaran" }, to = { name = "Valanaar Skydocks" } }
local line, small = T.StepWords(flight, true)
check("a skycutter flies", line == "Fly to Valanaar Skydocks", line)
check("and you get on when it stops", small == "Get on when it stops", small)

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesTravel = savedShared
if failures == 0 then
    print("  travelboats: all checks passed")
else
    print(("  travelboats: %d failed"):format(failures))
    error("travelboats failed")
end
