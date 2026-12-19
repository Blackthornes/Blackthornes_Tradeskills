-- The Disenchanting tab's Side by Side chances.
--
-- A player's report, 2026-12-19: blue items of item level 56 and up showed
-- a Nexus Crystal chance of "1%", but the value is worked out at 0.5%
-- (Logic/Disenchant.lua). The chance was rounded to a whole percent.
-- A chance under 10% now keeps one decimal.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Print, ns.Debug, ns.Warn = function() end, function() end, function() end
ns.RegisterEvent = function() return true end
ns.Util = {
    Round = function(value, decimals)
        local mult = 10 ^ (decimals or 0)
        return math.floor(value * mult + 0.5) / mult
    end,
}
ns.Columns = { Register = function() end }
ns.UI = setmetatable({ RegisterTab = function() end }, { __index = function() return function() end end })

assert(loadfile(lfs_cwd .. "/UI/Tab_Disenchanting.lua"))("Blackthornes_TS", ns)

local ChanceText = rawget(ns.UI, "DisenchantChanceText")

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

check("the tab hands its chance words to the tests", type(ChanceText) == "function")
check("a 0.5% Nexus Crystal does not read 1%", ChanceText({ chance = 0.005 }) ~= "1%")
check("a 0.5% Nexus Crystal reads 0.5%", ChanceText({ chance = 0.005 }) == "0.5%")
check("a 2.5% chance keeps its decimal", ChanceText({ chance = 0.025 }) == "2.5%")
check("a 58% chance stays whole", ChanceText({ chance = 0.58 }) == "58%")
check("a 75% chance of 1.5 on average", ChanceText({ chance = 0.75, min = 1, max = 2 }) == "75% (1.5)")
check("no outcome, no words", ChanceText(nil) == "")

print(("disenchant chance: %d checks passed"):format(checks))
