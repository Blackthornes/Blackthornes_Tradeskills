-- A craft queued, changed or removed tells Butler (Discord, 2026-12-06):
-- Butler keeps each item's answer until told something moved, so an open
-- Butler bag window kept the queued craft's materials under Auction until
-- the player pressed Sort.
--
-- What must hold:
--   1. Queue:Add, SetQuantity and Remove call Butler Verdicts:Changed().
--   2. A burst of changes tells Butler once.
--   3. A Butler that raises never breaks the queue.

local GLOBALS = { "GetTime", "time", "C_Timer", "BlackthornesButler" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = rawget(_G, key) end

local function noop() end
GetTime = function() return 100 end
time = function() return 100000 end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end,
            NewTicker = function() return { Cancel = noop } end }
local function RunTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end

local told = 0
BlackthornesButler = { Verdicts = { Changed = function() told = told + 1 end } }

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = noop
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
ns.Util = { HasFunction = function() return false end }
local config = {}
ns.Config = { Get = function(_, key) return config[key] end, GetCharacterKey = function() return "me" end }
ns.BagsFull = { MaxStack = function() return 20 end }
local RECIPES = {
    [10] = { name = "Bolt", outputItemID = 2, reagents = { { itemID = 1, quantity = 1 } } },
    [20] = { name = "Shirt", outputItemID = 3, reagents = { { itemID = 1, quantity = 1 } } },
}
ns.Recipes = { GetAny = function(_, id) return RECIPES[id], "me" end }
ns.Inventory = { changes = 0, GetBagCount = function() return 0 end, GetOwnedCount = function() return 0 end }
ns.Profit = { GetCraftableCount = function() return 0 end, Analyse = function() return nil end }
ns.Cost = { GetCraftCost = function() return nil end, FindRecipeForItem = function() return nil end }
ns.db = { queue = {} }

assert(loadfile(lfs_cwd .. "/Logic/Queue.lua"))("Blackthornes_TS", ns)
local Queue = ns.Queue

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-60s %-12s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

-- 1. Each change tells Butler.
check("queued", Queue:Add(10, 2), true)
RunTimers()
check("a craft queued tells Butler", told, 1)
Queue:SetQuantity(10, 5)
RunTimers()
check("a count changed tells Butler", told, 2)
Queue:Remove(10)
RunTimers()
check("a craft removed tells Butler", told, 3)

-- 2. One burst, one call.
Queue:Add(10, 1)
Queue:Add(20, 1)
Queue:Add(10, 1)
RunTimers()
check("three adds in a row tell Butler once", told, 4)
RunTimers()
check("and nothing more after", told, 4)

-- 3. A broken Butler, or none, never breaks the queue.
BlackthornesButler = { Verdicts = { Changed = function() error("broken") end } }
check("a Butler that raises: still queued", Queue:Add(20, 1), true)
local ok = pcall(RunTimers)
check("and the call is caught", ok, true)
BlackthornesButler = nil
check("no Butler: still queued", Queue:Add(20, 1), true)
check("and nothing raises", (pcall(RunTimers)), true)

ns.db.queue = {}
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failed > 0 then
    error(string.format("FAIL -- %d of %d queue-tells-Butler checks wrong", failed, passed + failed))
end
print(string.format("PASS -- the queue tells Butler when it changes (%d checks)", passed))
