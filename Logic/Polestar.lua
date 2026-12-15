-- Logic/Polestar.lua: the arrow's place, shown as a Blackthornes tab in
-- Polestar's guide panel (the owner said build it, 2026-12-05).
--
-- The same file in all five Blackthornes addons (Farmer, Tradeskills,
-- Equipment, Pets, Butler): a fix to one belongs in all. FILE_VERSION 2.
--
-- When the player picks Polestar under "Arrow:" (`arrowBy` = "polestar",
-- never by default), each addon's arrow hands its place to one shared
-- "Blackthornes" tab in Polestar instead of showing our pill or a TomTom
-- waypoint. Polestar plans the trip and draws its own arrow, and follows our
-- tab only while it is the open tab, as with its own guides. While the tab
-- holds the place our pill, step box, map line and trail stay away, so only
-- one route shows.
--
-- Every arrow can be put away (the owner, 2026-11-29): the player closing
-- our tab forgets the arrow, as our red X does; our arrow put away (the X,
-- arrival, a newer Blackthornes arrow, a dungeon) takes its step out, and the
-- tab closes once no step is left.
--
-- Polestar is GPL; nothing of it is copied here. At run time we call the
-- calls it keeps for other addons, inside a pcall, as with TomTom:
--   Polestar.Lookup.RegisterPlanner(kind, build)  our tab's steps
--   Polestar.Lookup.Guide(kind, id)                opens our tab
--   Polestar.API.ReplaceSteps(guideId, steps)      (API.version 1)
-- and reads Polestar.Engine.TabIds() to see that our tab is still open. A
-- Polestar without these is treated as not installed; a tab Polestar will
-- not open (six tabs open, logging in) leaves our own pill showing.
--
-- `arrowBy` = "ours" | "tomtom" | "polestar". Unset keeps the old rule:
-- TomTom when installed and `useTomTom` is not false, else ours. A pick
-- that is not installed falls back to the same rule. `useTomTom` stays (never
-- renamed) and in step.
--
-- The five copies share one board, `_G.BlackthornesPolestar`: each addon
-- offers its place there by its folder name, and the highest FILE_VERSION
-- (the first loaded on a tie) talks to Polestar for all of them.

local ADDON, ns = ...

local FILE_VERSION = 2

local KIND, ID = "blackthornes", "1"
local GUIDE = "lookup/" .. KIND .. "/" .. ID
-- A tab Polestar would not open is offered again after this many seconds.
local RETRY = 10

local board = rawget(_G, "BlackthornesPolestar")
if type(board) ~= "table" then
    board = {}
    _G.BlackthornesPolestar = board
end
if type(board.sources) ~= "table" then board.sources = {} end
if type(board.putAway) ~= "table" then board.putAway = {} end
board.count = board.count or 0

--------------------------------------------------------------------------------
-- The board: one tab for all five addons
--------------------------------------------------------------------------------

local Board = {}

local function Now()
    local ok, now = pcall(function() return GetTime() end)
    return ok and tonumber(now) or 0
end

local function Clock()
    local ok, now = pcall(function() return time() end)
    return ok and tonumber(now) or 0
end

--- Polestar's global, when it has every call used here at the version known.
function Board.Polestar()
    local polestar = rawget(_G, "Polestar")
    if type(polestar) ~= "table" then return nil end
    local ok, usable = pcall(function()
        local lookup, api = polestar.Lookup, polestar.API
        return type(lookup) == "table" and type(lookup.RegisterPlanner) == "function"
            and type(lookup.Guide) == "function"
            and type(api) == "table" and api.version == 1 and type(api.ReplaceSteps) == "function"
    end)
    return ok and usable and polestar or nil
end

--- Our tab's steps: one per place offered, the newest first.
function Board.Steps()
    local list = {}
    for _, source in pairs(board.sources) do list[#list + 1] = source end
    table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
    local steps = {}
    for _, source in ipairs(list) do
        local x = math.max(0, math.min(100, source.x * 100))
        local y = math.max(0, math.min(100, source.y * 100))
        -- Polestar knows a step by its verbs and ids, a goto's by its
        -- `location`, else its map. Two places in one zone would be one step
        -- to it, and a place reached would leave the next one there checked
        -- off at once (2026-12-15). So each place offered gets its own.
        local location = source.place or ("Blackthornes " .. tostring(source.key) .. " " .. tostring(source.at))
        steps[#steps + 1] = {
            title = source.title,
            goals = { { t = "goto", map = source.map, x = x, y = y, text = source.title, location = location } },
        }
    end
    return steps
end

--- What Polestar's planner asks for when it opens or rebuilds our tab.
function Board.Build()
    local steps = board.api.Steps()
    if #steps == 0 then return nil, "nothing" end
    return { title = "Blackthornes", steps = steps }
end

function Board.Plan(polestar)
    if board.planned then return end
    local ok = pcall(polestar.Lookup.RegisterPlanner, KIND, function(id)
        return board.api.Build(id)
    end)
    board.planned = ok or nil
end

--- True while our tab is open in Polestar, false once it is not, nil when
--- this Polestar does not say.
function Board.IsOpen(polestar)
    local ok, ids = pcall(function() return polestar.Engine.TabIds() end)
    if not (ok and type(ids) == "table") then return nil end
    return ids[GUIDE] ~= nil and ids[GUIDE] ~= false
end

--- Close our tab in Polestar, if this Polestar lets us.
function Board.CloseTab(polestar)
    pcall(function()
        local engine = polestar.Engine
        for index, tab in ipairs(engine.GetTabs()) do
            if tab.guideId == GUIDE then
                engine.CloseTab(index, true)
                return
            end
        end
    end)
end

--- Bring Polestar up to what the board holds. A new place may open our tab;
--- a place moved only changes its steps.
function Board.Sync()
    local polestar = board.api.Polestar()
    if not polestar then
        board.open = nil
        return
    end
    board.api.Plan(polestar)
    local steps = board.api.Steps()
    if #steps == 0 then
        if board.open then board.api.CloseTab(polestar) end
        board.open, board.fresh = nil, nil
        return
    end
    local open = board.api.IsOpen(polestar)
    if open == nil then open = board.open end
    if open then
        local ok, done = pcall(polestar.API.ReplaceSteps, GUIDE, steps)
        if ok and done then
            board.open, board.fresh, board.refusedAt = true, nil, nil
            return
        end
    end
    if not board.fresh then return end
    board.fresh = nil
    local ok, opened = pcall(polestar.Lookup.Guide, KIND, ID)
    if ok and opened then
        board.open, board.refusedAt = true, nil
    else
        board.open, board.refusedAt = nil, Now()
        if ns.Debug then ns.Debug("Polestar would not open the Blackthornes tab:", tostring(opened)) end
    end
end

--- The player closed our tab: every place in it is put away.
function Board.Watch()
    if not board.open then return end
    local polestar = board.api.Polestar()
    if not polestar or board.api.IsOpen(polestar) ~= false then return end
    for name, source in pairs(board.sources) do board.putAway[name] = source.key end
    board.sources, board.open = {}, nil
end

--- `name` offers `source` ({ key, title, map, x, y }), or nil to take its
--- place out.
function Board.Offer(name, source)
    local old = board.sources[name]
    if source == nil then
        if old then
            board.sources[name] = nil
            board.api.Sync()
        end
        return
    end
    if old and old.key == source.key then
        board.api.Watch()
        if board.refusedAt and Now() - board.refusedAt >= RETRY then
            board.fresh = true
            board.api.Sync()
        end
        return
    end
    board.count = board.count + 1
    source.at = board.count
    -- Polestar keeps a step's check mark in its save, so the name is new
    -- each time a place is offered, in this session and the next.
    source.place = ("Blackthornes %s %d.%d"):format(tostring(source.key), Clock(), board.count)
    board.sources[name] = source
    board.fresh = true
    board.api.Sync()
end

--- Is `name`'s place in our open tab ("open"), turned down ("refused"), or
--- put away by the player ("away")?
function Board.Status(name, key)
    if board.putAway[name] ~= nil then
        local away = board.putAway[name] == key
        board.putAway[name] = nil
        if away then return "away" end
    end
    local source = board.sources[name]
    if board.open and source and source.key == key then return "open" end
    return "refused"
end

if (tonumber(board.version) or 0) < FILE_VERSION then
    board.version = FILE_VERSION
    board.api = Board
end

--------------------------------------------------------------------------------
-- This addon's link
--------------------------------------------------------------------------------

local PolestarLink = ns.NewModule("Polestar")
PolestarLink.FILE_VERSION = FILE_VERSION
PolestarLink.GUIDE = GUIDE
PolestarLink.board = board

function PolestarLink.Installed()
    return board.api.Polestar() ~= nil
end

local function TomTomThere()
    local tomtom = ns.TomTom
    if not (tomtom and type(tomtom.Installed) == "function") then return false end
    local ok, there = pcall(tomtom.Installed)
    return ok and there == true
end

--- The arrow the player gets: "polestar", "tomtom" or "ours".
function PolestarLink.ArrowBy()
    local db = ns.db
    if type(db) ~= "table" then return "ours" end
    local by = db.arrowBy
    if by == "polestar" and PolestarLink.Installed() then return "polestar" end
    if by == "ours" then return "ours" end
    if by == "tomtom" then return TomTomThere() and "tomtom" or "ours" end
    if db.useTomTom ~= false and TomTomThere() then return "tomtom" end
    return "ours"
end

--- The player picked under "Arrow:" (here or in a sister).
function PolestarLink:SetBy(value)
    if not (value == "ours" or value == "tomtom" or value == "polestar") then return end
    if type(ns.db) ~= "table" then return end
    ns.db.arrowBy = value
    if value == "tomtom" then
        ns.db.useTomTom = true
    elseif value == "ours" then
        ns.db.useTomTom = false
    end
    self:Clear()
    for _, name in ipairs({ "Arrow", "QuestArrow", "BeastArrow", "WayArrow" }) do
        local arrow = rawget(ns, name)
        if type(arrow) == "table" and type(arrow.Changed) == "function" then pcall(arrow.Changed, arrow) end
    end
end

--- The place, as Polestar takes it: { map, x, y } with x and y 0 to 1.
function PolestarLink.Point(target)
    if type(target) ~= "table" or type(target.map) ~= "number" then return nil end
    local x = type(target.mx) == "number" and target.mx or target.x
    local y = type(target.my) == "number" and target.my or target.y
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    return target.map, x, y
end

--- True when Polestar should take `target`: Polestar picked and there, a
--- place it can point at, and not one it turned down a moment ago. Asked
--- before the trip is planned, so ours is skipped while Polestar has it.
function PolestarLink.Wants(target)
    if PolestarLink.ArrowBy() ~= "polestar" then return false end
    if not PolestarLink.Point(target) then return false end
    if board.refusedAt and Now() - board.refusedAt < RETRY and not board.open then return false end
    return true
end

local SKIP = { off = true, inside = true, none = true, blind = true, nowhere = true }

function PolestarLink.Fits(state)
    if type(state) ~= "table" or SKIP[state.mode or "off"] or type(state.trip) == "table" then return false end
    return PolestarLink.Wants(state.target)
end

local function Title(state)
    local tomtom = ns.TomTom
    if tomtom and type(tomtom.Title) == "function" then
        local ok, title = pcall(tomtom.Title, state)
        if ok and type(title) == "string" and title ~= "" then return title end
    end
    return "?"
end

--- Hand the place for `state` to the arrow the player picked. Returns as
--- TomTom's Take does: true while another arrow shows it (our pill hides);
--- a second true when the player put it away there (forget the arrow).
function PolestarLink:Take(state)
    if not PolestarLink.Fits(state) then
        board.api.Offer(ADDON, nil)
        return ns.TomTom:Take(state)
    end
    ns.TomTom:Clear()
    local map, x, y = PolestarLink.Point(state.target)
    local title = Title(state)
    local key = ("%d:%.4f:%.4f:%s"):format(map, x, y, title)
    if board.putAway[ADDON] ~= nil then
        if board.api.Status(ADDON, key) == "away" then return false, true end
    end
    board.api.Offer(ADDON, { key = key, title = title, map = map, x = x, y = y })
    local status = board.api.Status(ADDON, key)
    if status == "away" then return false, true end
    return status == "open"
end

--- Take our place out of Polestar and off TomTom.
function PolestarLink:Clear()
    if ns.TomTom then ns.TomTom:Clear() end
    board.api.Offer(ADDON, nil)
end

--- One line for the arrow check.
function PolestarLink.CheckLine()
    if not PolestarLink.Installed() then return "  Polestar: not installed" end
    if PolestarLink.ArrowBy() ~= "polestar" then return "  Polestar: installed, not picked" end
    return "  Polestar: picked, " .. (board.open and "our tab is open" or "no tab open")
end
