-- A client that crafts, for the suites about what a craft made.

local rig = {}
local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.Util = {}

time = time or os.time
rig.clock = 100
local savedGetTime = GetTime
GetTime = function() return rig.clock end

-- Lines wait for the batch to end (2026-12-04): timers run by settle().
rig.timers = {}
C_Timer = { After = function(_, fn) rig.timers[#rig.timers + 1] = fn end,
    NewTicker = function() return { Cancel = function() end } end }
ns.Util.HasFunction = function() return false end
UnitCastingInfo = function() return nil end
local function settle()
    for _ = 1, 20 do
        if #rig.timers == 0 then return end
        rig.clock = rig.clock + 5
        local run = rig.timers
        rig.timers = {}
        for _, fn in ipairs(run) do fn() end
    end
end

local bags = {}
ns.Cost = { GetCraftCost = function() return nil end, FindRecipeForItem = function() return nil end }

ns.db = { queue = {} }

assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Crafting.lua"))("Blackthornes_TS", ns)

local Queue, Crafting = ns.Queue, ns.Crafting

local function quantity(id)
    local _, entry = Queue:Find(id)
    return entry and entry.quantity
end

rig.ns, rig.printed, rig.savedGetTime, rig.settle = ns, printed, savedGetTime, settle
rig.bags, rig.Queue, rig.Crafting, rig.quantity = bags, Queue, Crafting, quantity
return rig
