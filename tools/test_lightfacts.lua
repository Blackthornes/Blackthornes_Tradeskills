-- Item facts kept light while playing (2026-12-25, less memory).
--
-- What must hold:
--   1. Every question about an item is answered as before, with the facts
--      light or whole, and what is read or renamed while they are light
--      stays that item's own.
--   2. Facts with a field this doesn't know are left as they are.
--   3. Logout gives the save every field back, as the client would write it.
--   4. A save with no facts gets no table for them.

local kept = {}
for _, key in ipairs({ "C_Item", "C_Timer", "C_TooltipInfo", "GetBuildInfo", "GetLocale", "GetTime" }) do
    kept[key] = _G[key]
end

local failures = 0
local function check(label, got, want)
    if got ~= want then
        failures = failures + 1
        print(("  FAIL  %-60s got %s, want %s"):format(label, tostring(got), tostring(want)))
    else
        print(("  ok    %-60s %s"):format(label, tostring(got):sub(1, 40)))
    end
end

local clock, timers = 1000, {}
GetTime = function() return clock end
GetLocale = function() return "enUS" end
GetBuildInfo = function() return "1.60.1", "71619" end
C_TooltipInfo = nil
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
C_Item = {
    GetItemInfo = function(itemID)
        return "New " .. itemID, nil, 2, 20, 1, "", "", 1, "INVTYPE_HEAD", 1, 70 + itemID, 4
    end,
    IsItemDataCachedByID = function() return true end,
}

local ITEMS = 60
local function Facts()
    local facts = {}
    for id = 1, ITEMS do
        facts[id] = { n = "Item " .. id, q = id % 5, l = id % 40, c = id % 3 == 0 and 2 or 4,
            e = id % 2 == 0 and "INVTYPE_HEAD" or "", v = id * 3, vt = id % 4 ~= 0 and 2 or nil,
            b = id % 6 == 0 and "71346" or "71619", lc = id % 7 ~= 0 and "enUS" or "frFR",
            ch = id % 10 == 0 and 5 or nil }
    end
    facts[7].odd = "kept"
    return facts
end

-- What the client would write: a table's own fields, no more.
local function Text(value)
    if type(value) ~= "table" then return type(value) .. ":" .. tostring(value) end
    local parts = {}
    for key, child in next, value do parts[#parts + 1] = Text(key) .. "=" .. Text(child) end
    table.sort(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

local function Game(facts)
    local ns = { events = {} }
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return key end })
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand = function() end
    ns.RegisterEvent = function(_, event, fn) ns.events[event] = fn end
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
    ns.Util = {
        HasFunction = function(path) return path:find("^C_Item%.") ~= nil and _G.C_Item[path:sub(8)] ~= nil end,
        GetTooltipSellPrice = function() return nil, true end,
        NewWorker = function(opts)
            return { Start = function(_, items) for _, item in ipairs(items) do opts.onItem(item) end end }
        end,
    }
    ns.db = { itemFacts = facts }
    assert(loadfile(lfs_cwd .. "/Logic/Disenchant.lua"))("Blackthornes_TS", ns)
    return ns
end

local function Answers(ns)
    local D, out = ns.Disenchant, {}
    for id = 1, ITEMS + 2 do
        clock = clock + 1
        out[#out + 1] = Text({ D:GetItemFacts(id) }) .. Text({ D:IsDisenchantable(id) }) .. Text({ D:SellPriceUnsure(id) })
            .. Text({ D:GetSellPrice(id) }) .. Text({ D:SellPriceUnsure(id) }) .. Text({ D:KnownName(id) })
            .. Text({ D:ItemName(id) })
    end
    return table.concat(out, "\n")
end

local function Light(ns)
    local light = 0
    for _, facts in pairs(ns.db.itemFacts) do if rawget(facts, "q") == nil then light = light + 1 end end
    return light
end

print("\nlight facts answer as whole ones")
local whole, light = Game(Facts()), Game(Facts())
light.Disenchant:OnEnable()
check("not at login itself", Light(light), 0)
for _, fn in ipairs(timers) do fn() end
check("all but the odd one are light", Light(light), ITEMS - 1)
check("the odd one is as it was", Text(light.db.itemFacts[7]), Text(Facts()[7]))
check("no field lost before anything is read", (function()
    local first = Facts()
    for id, facts in pairs(light.db.itemFacts) do
        if Text(light.Disenchant.WholeFacts(facts)) ~= Text(first[id]) then return id end
    end
end)(), nil)
clock = 5000
local a = Answers(whole)
clock = 5000
check("every answer is the same", Answers(light) == a, true)
light.db.itemFacts[2].lc = "deDE"
check("a change to one is its own", light.db.itemFacts[4].lc, "enUS")
whole.db.itemFacts[2].lc = "deDE"

print("\nthe save")
whole.events.PLAYER_LOGOUT()
light.events.PLAYER_LOGOUT()
check("none left light", Light(light), 0)
check("the save is the same", Text(light.db) == Text(whole.db), true)
local none = Game(nil)
none.Disenchant:LightenFacts()
none.events.PLAYER_LOGOUT()
check("no facts, no table", none.db.itemFacts, nil)

for key in pairs({ C_Item = 1, C_Timer = 1, C_TooltipInfo = 1, GetBuildInfo = 1, GetLocale = 1, GetTime = 1 }) do
    _G[key] = kept[key]
end
if failures > 0 then error(("%d light facts check(s) failed"):format(failures)) end
print("\n  light facts: all checks passed")
