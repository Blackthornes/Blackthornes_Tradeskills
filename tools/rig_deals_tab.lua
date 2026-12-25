-- The parts the Deals tab is drawn with.

local rig = {}
Suite.Keep({ "GetTime", "C_Timer" })
local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = handlers[event] or {}; table.insert(handlers[event], fn) end
local function Fire(event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(nil, event, ...) end
end

rig.printed = {}
ns.Print = function(text) rig.printed[#rig.printed + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end

rig.clock = 100
GetTime = function() return rig.clock end

rig.later = {}
C_Timer = { After = function(_, fn) rig.later[#rig.later + 1] = fn end }
local function Flush()
    local run = rig.later
    rig.later = {}
    for _, fn in ipairs(run) do fn() end
end

local asked = {}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)

local config = {}
-- Items whose record says none are listed now.
local noneListed = {}

rig.bags = {}
ns.Inventory = {
    GetBagCounts = function() return rig.bags end,
    GetBagCount = function(_, itemID) return rig.bags[itemID] or 0 end,
}

ns.db = {}

local function Row(rows, key)
    for _, row in ipairs(rows) do
        if row.key == key then return row end
    end
end

rig.ns, rig.Fire, rig.Flush, rig.asked, rig.config = ns, Fire, Flush, asked, config
rig.noneListed, rig.Row = noneListed, Row
return rig
