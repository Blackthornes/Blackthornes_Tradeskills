-- The Blackthornes tab in Polestar (Logic/Polestar.lua, the owner said
-- build it, 2026-12-05). The same test in all five addons.
--
-- What matters: nobody's arrow changes after the update (unset `arrowBy`
-- keeps the old Use TomTom rule, Polestar is never picked by default); with
-- Polestar picked, the place opens one Blackthornes tab, a moved place only
-- changes its steps, and our pill hides; a tab Polestar will not open leaves
-- our pill and our trip; the player closing the tab puts the arrow away
-- (never brought back); our arrow put away takes its step out and closes the
-- tab once it is empty; two addons share the one tab; a Polestar without the
-- calls, or at another version, counts as not installed.

local ns = {}
ns.L = setmetatable({}, { __index = function(_, key) return key end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.Debug = function() end
ns.db = {}

local clock = 100
_G.GetTime = function() return clock end
_G.TomTom, _G.Polestar, _G.BlackthornesPolestar = nil, nil, nil

assert(loadfile(lfs_cwd .. "/Logic/TomTom.lua"))("Blackthornes_Test", ns)
assert(loadfile(lfs_cwd .. "/Logic/Polestar.lua"))("Blackthornes_Test", ns)
local Link, TomTom = ns.Polestar, ns.TomTom
local board = Link.board
local GUIDE = Link.GUIDE

local failures, checks = 0, 0
local function check(label, ok)
    checks = checks + 1
    if not ok then
        failures = failures + 1
        print("  FAIL polestar: " .. label)
    end
end

-- Polestar's own key for a step: its goals' verbs and ids, the first of
-- quest, npc, item, spell, object, faction, achievement, level, location
-- or map. Two steps with one key are one step to it: a place reached keeps
-- its check mark on the next place with the same key (found 2026-12-15:
-- Take Me There to a place in the zone already reached showed done at once).
local function Key(step)
    local ids = {}
    for i, goal in ipairs(step.goals) do
        ids[i] = goal.t .. ":" .. tostring(goal.quest or goal.npc or goal.item or goal.spell or goal.object
            or goal.faction or goal.achievement or goal.level or goal.location or goal.map or "")
    end
    return table.concat(ids, ",")
end

local function State(x, y)
    return {
        mode = "point", name = "Copper Ore", goal = { item = "Copper Ore" },
        target = { map = 37, x = x, y = y, mx = x, my = y, zone = "Elwynn Forest" },
    }
end

-- A Polestar keeping tabs and steps, as its kept calls take them.
local tabs, steps, opened, replaced, refuse, planner = {}, nil, 0, 0, nil, nil
local registered = {}
local Engine = {}
function Engine.TabIds() return tabs end
function Engine.GetTabs()
    local out = {}
    for id in pairs(tabs) do out[#out + 1] = { guideId = id } end
    return out
end
function Engine.CloseTab(index)
    local tab = Engine.GetTabs()[index]
    if tab then tabs[tab.guideId] = nil end
end
local Polestar = {
    API = { version = 1 },
    Lookup = {},
    Engine = Engine,
}
function Polestar.API.ReplaceSteps(id, list)
    if not registered[id] then return false, "unknown guide" end
    if #list == 0 then return false, "no steps" end
    steps, replaced = list, replaced + 1
    return true
end
function Polestar.Lookup.RegisterPlanner(kind, fn) planner = { kind = kind, fn = fn } end
function Polestar.Lookup.Guide(kind, id)
    if refuse then return nil, refuse end
    if not (planner and planner.kind == kind) then return nil, "unknown" end
    local def = planner.fn(id)
    if not def then return nil, "nothing" end
    local gid = "lookup/" .. kind .. "/" .. tostring(id)
    registered[gid], tabs[gid] = true, true
    steps, opened = def.steps, opened + 1
    return gid
end

-- No Polestar: nothing changes.
check("not installed without Polestar", not Link.Installed())
check("without TomTom or Polestar our own arrow", Link.ArrowBy() == "ours")
check("our pill shows", Link:Take(State(0.55, 0.5)) == false)

-- An old save with TomTom keeps TomTom.
_G.TomTom = { AddWaypoint = function() return {} end, RemoveWaypoint = function() end }
check("old save with TomTom: TomTom", Link.ArrowBy() == "tomtom" and TomTom.IsOn())
ns.db.useTomTom = false
check("old save, Use TomTom unticked: ours", Link.ArrowBy() == "ours" and not TomTom.IsOn())
ns.db.useTomTom = nil
_G.TomTom = nil

-- Installed but not picked: never by default.
_G.Polestar = Polestar
check("installed with its kept calls", Link.Installed())
check("not picked by default", Link.ArrowBy() == "ours" and not Link.Wants(State(0.55, 0.5).target))
check("not picked: no tab", Link:Take(State(0.55, 0.5)) == false and opened == 0)

-- Picked: the place opens our tab, and our pill hides.
Link:SetBy("polestar")
check("picked", ns.db.arrowBy == "polestar" and Link.ArrowBy() == "polestar" and not TomTom.IsOn())
check("it wants the place, so our trip is skipped", Link.Wants(State(0.55, 0.5).target))
local taken, forgot = Link:Take(State(0.55, 0.5))
check("Polestar shows it: our pill hides", taken == true and not forgot)
check("one tab opened", opened == 1 and tabs[GUIDE] == true)
local goal = steps and steps[1] and steps[1].goals[1]
check("one goto step at the place, in Polestar's 0 to 100",
    #steps == 1 and goal.t == "goto" and goal.map == 37 and math.abs(goal.x - 55) < 0.01 and goal.y == 50)
check("the step is named", type(steps[1].title) == "string" and steps[1].title ~= "")
local firstKey = Key(steps[1])

-- The same place again changes nothing; a moved place swaps the steps only.
check("same place: still shown", Link:Take(State(0.55, 0.5)) == true and opened == 1 and replaced == 0)
check("moved place: still shown", Link:Take(State(0.6, 0.5)) == true)
check("its steps swapped, no new tab", opened == 1 and replaced == 1 and math.abs(steps[1].goals[1].x - 60) < 0.01)
local movedKey = Key(steps[1])
check("a new place in the same zone is a new step to Polestar", movedKey ~= firstKey)

-- A trip state, a dungeon or no place: Polestar takes nothing.
local trip = State(0.6, 0.5)
trip.trip = { point = trip.target }
check("a trip of ours is never handed over", not Link.Fits(trip))
check("in a dungeon nothing is handed over", not Link.Fits({ mode = "inside" }))
check("no map, no hand-over", not Link.Wants({ zone = "Elwynn Forest" }))

-- Two addons share the one tab, the newest first.
board.api.Offer("Blackthornes_Other", { key = "other", title = "Other", map = 52, x = 0.3, y = 0.4 })
check("two places, one tab", opened == 1 and #steps == 2 and steps[1].title == "Other")
check("our place keeps its key while it stays", Key(steps[2]) == movedKey)
check("the two places are two steps to Polestar", Key(steps[1]) ~= Key(steps[2]))

-- Our arrow put away (the X, arrival, a newer arrow): its step goes out.
Link:Clear()
check("ours taken out, the other stays", #steps == 1 and steps[1].title == "Other" and tabs[GUIDE] == true)
board.api.Offer("Blackthornes_Other", nil)
check("the last step out closes the tab", tabs[GUIDE] == nil)

-- A new place opens the tab again.
check("a new place opens it again", Link:Take(State(0.7, 0.5)) == true and opened == 2)
local spot = { key = "spot", title = "Spot", map = 52, x = 0.3, y = 0.4 }
board.api.Offer("Blackthornes_Other", spot)
local spotKey = Key(steps[1])
board.api.Offer("Blackthornes_Other", nil)
board.api.Offer("Blackthornes_Other", { key = "spot", title = "Spot", map = 52, x = 0.3, y = 0.4 })
check("the same place offered again later is a new step", Key(steps[1]) ~= spotKey)
board.api.Offer("Blackthornes_Other", nil)

-- The player closes our tab in Polestar: the arrow is put away.
tabs[GUIDE] = nil
taken, forgot = Link:Take(State(0.7, 0.5))
check("closed in Polestar: put away", taken == false and forgot == true)
check("and nothing is offered any more", next(board.sources) == nil)
Link:Clear()
check("the forgotten arrow does not open the tab again", opened == 2 and tabs[GUIDE] == nil)

-- Polestar will not open the tab (six tabs open): our pill and trip show.
refuse = "tabs"
taken = Link:Take(State(0.8, 0.5))
check("turned down: our pill shows", taken == false)
check("and our own trip is planned", not Link.Wants(State(0.8, 0.5).target))
clock = clock + 11
check("asked again a little later", Link.Wants(State(0.8, 0.5).target))
refuse = nil
check("and shown once Polestar takes it", Link:Take(State(0.8, 0.5)) == true and opened == 3)
Link:Clear()

-- A Polestar at another version counts as not installed.
Polestar.API.version = 2
check("another version: not installed", not Link.Installed() and Link.ArrowBy() == "ours")
check("and our pill shows", Link:Take(State(0.55, 0.5)) == false)
Polestar.API.version = 1

-- The pick keeps the old switch in step.
Link:SetBy("tomtom")
check("TomTom picked ticks useTomTom", ns.db.useTomTom == true and TomTom.IsOn())
Link:SetBy("ours")
check("Blackthornes picked unticks it", ns.db.useTomTom == false and not TomTom.IsOn())
Link:SetBy("nonsense")
check("a pick not offered is ignored", ns.db.arrowBy == "ours")
TomTom:SetOn(true)
check("the TomTom slash command moves the pick too", ns.db.arrowBy == "tomtom")

-- Polestar picked, then turned off or taken out: the old rule again, so
-- TomTom really gets the place the Arrow pick says it has.
do
    local added = 0
    _G.TomTom = { AddWaypoint = function() added = added + 1 return {} end, RemoveWaypoint = function() end }
    TomTom:Clear()
    ns.db.arrowBy, ns.db.useTomTom = "polestar", true
    check("Polestar picked and there: TomTom is not used", Link.ArrowBy() == "polestar" and not TomTom.IsOn())
    _G.Polestar = nil
    check("Polestar gone: the pick reads TomTom", Link.ArrowBy() == "tomtom")
    check("and TomTom is used", TomTom.IsOn())
    check("so TomTom takes the place", Link:Take(State(0.55, 0.5)) == true and added == 1)
    check("the pick itself is kept", ns.db.arrowBy == "polestar")
    ns.db.useTomTom = false
    TomTom:Clear()
    check("Use TomTom unticked: our pill", Link.ArrowBy() == "ours" and not TomTom.IsOn()
        and Link:Take(State(0.55, 0.5)) == false)
    TomTom:Clear()
    _G.Polestar = Polestar
end

_G.TomTom, _G.Polestar, _G.BlackthornesPolestar = nil, nil, nil

if failures > 0 then error(string.format("%d Polestar check(s) failed", failures)) end
print(("  all %d Polestar checks passed"):format(checks))
