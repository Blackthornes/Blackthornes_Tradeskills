-- The lesser transmutes wait an hour each (a Discord report, 2026-12-03).
-- On Forever, Transmute: Iron to Gold and Transmute: Mithril to Truesilver
-- each have their own 1 hour wait. The addon put them in the "Transmute"
-- group with Arcanite, so after an Arcanite cast they showed its 2 day
-- wait, and a fresh Iron to Gold cast was counted as 2 days too.
--
-- What must hold:
--   * an Arcanite cast does not put Iron to Gold or Truesilver on hold;
--   * an Iron to Gold cast does not put Arcanite or Truesilver on hold;
--   * each lesser transmute shows as its own line, by its whole name;
--   * with no wait seen from the game yet, each is an hour long;
--   * an old save that filed them under "Transmute" reads the same.
--
-- Drives the real Logic/Cooldowns.lua.

local now, clock = 1000000, 500
time = function() return now end
GetTime = function() return clock end
C_Timer = { After = function() end }
InCombatLockdown = function() return false end
C_Spell = {
  GetSpellCooldown = function() return { startTime = 0, duration = 0 } end,
  GetSpellName = function(spellID) return "Spell " .. spellID end,
}
C_TradeSkillUI = nil
C_Container, C_Item = nil, nil

local ns = { commands = {} }
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterCommand = function() end
ns.Print = function() end
ns.RegisterEvent = function() return true end
ns.RegisterPlayerEvent = ns.RegisterEvent

local ANA = "Player-1"
local IRON_GOLD, TRUESILVER, ARCANITE = 11479, 11480, 17187
ns.db = { characters = { [ANA] = { name = "Ana", surname = "Blackthorne", realm = "R",
  faction = "Alliance", recipes = {
    [ARCANITE] = { name = "Transmute: Arcanite" },
    [IRON_GOLD] = { name = "Transmute: Iron to Gold" },
    [TRUESILVER] = { name = "Transmute: Mithril to Truesilver" } } } } }
ns.Config = { GetCharacterKey = function() return ANA end, Get = function() return nil end }
ns.Recipes = { GetCharacterName = function() return "Ana Blackthorne" end }

assert(loadfile(lfs_cwd .. "/Logic/Cooldowns.lua"))("Blackthornes_TS", ns)
local Cooldowns = ns.Cooldowns

local failures = 0
local function check(label, got, want)
  if got ~= want then
    failures = failures + 1
    print(string.format("  FAIL  %-52s got %s, wanted %s", label, tostring(got), tostring(want)))
  else
    print(string.format("  ok    %-52s %s", label, tostring(got)))
  end
end

local function Saved(entries) ns.db.professionCooldowns = { [ANA] = entries } end
local function ByGroup()
  local out = {}
  for _, group in ipairs(Cooldowns:Groups(ANA)) do out[group.group] = group end
  return out
end

print("\nwaits with no cast seen")
check("Iron to Gold is an hour", Cooldowns:WaitFor(IRON_GOLD), 3600)
check("Truesilver is an hour", Cooldowns:WaitFor(TRUESILVER), 3600)
check("Arcanite is still 2 days", Cooldowns:WaitFor(ARCANITE), 2 * 86400)
check("Iron to Gold has its own group", Cooldowns.Group("Transmute: Iron to Gold", IRON_GOLD),
  "Transmute: Iron to Gold")
check("Arcanite stays a Transmute", Cooldowns.Group("Transmute: Arcanite", ARCANITE), "Transmute")

print("\nArcanite cast a minute ago (an old save, all filed under Transmute)")
Saved({
  ["spell:" .. ARCANITE] = { name = "Transmute: Arcanite", group = "Transmute", recipeID = ARCANITE,
    readyAt = now + 2 * 86400 - 60 },
  ["spell:" .. IRON_GOLD] = { name = "Transmute: Iron to Gold", group = "Transmute",
    recipeID = IRON_GOLD, readyAt = now - 600 },
  ["spell:" .. TRUESILVER] = { name = "Transmute: Mithril to Truesilver", group = "Transmute",
    recipeID = TRUESILVER, readyAt = now - 600 },
})
check("Iron to Gold is ready", Cooldowns:ReadyAtFor(ANA, IRON_GOLD, "Transmute: Iron to Gold") <= now, true)
check("Truesilver is ready",
  Cooldowns:ReadyAtFor(ANA, TRUESILVER, "Transmute: Mithril to Truesilver") <= now, true)
check("Arcanite waits", Cooldowns:ReadyAtFor(ANA, ARCANITE, "Transmute: Arcanite"), now + 2 * 86400 - 60)
local groups = ByGroup()
check("three lines", #Cooldowns:Groups(ANA), 3)
check("Iron to Gold line is ready", groups["Transmute: Iron to Gold"] and groups["Transmute: Iron to Gold"].ready, true)
check("Transmute line waits", groups["Transmute"] and groups["Transmute"].ready, false)
check("Transmute line names Arcanite", groups["Transmute"] and groups["Transmute"].recipeID, ARCANITE)

print("\nIron to Gold cast a minute ago")
Saved({
  ["spell:" .. ARCANITE] = { name = "Transmute: Arcanite", group = "Transmute", recipeID = ARCANITE,
    readyAt = now - 600 },
  ["spell:" .. IRON_GOLD] = { name = "Transmute: Iron to Gold", group = "Transmute",
    recipeID = IRON_GOLD, readyAt = now + 3540 },
})
check("Arcanite is ready", Cooldowns:ReadyAtFor(ANA, ARCANITE, "Transmute: Arcanite") <= now, true)
check("Truesilver never cast, so ready",
  Cooldowns:ReadyAtFor(ANA, TRUESILVER, "Transmute: Mithril to Truesilver"), nil)
check("Iron to Gold waits 59 minutes", Cooldowns:ReadyAtFor(ANA, IRON_GOLD, "Transmute: Iron to Gold"), now + 3540)

if failures > 0 then error(failures .. " lesser transmute check(s) failed") end
print("\nall lesser transmute checks passed")
