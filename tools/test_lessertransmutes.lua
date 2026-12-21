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
--   * an old save that filed them under "Transmute" reads the same;
--   * a craft that is ready is said once, not again after every craft (a
--     Discord report, 2026-12-21: with Arcanite waiting, Iron to Gold was
--     called ready over and over). For a second or two after each craft the
--     profession window says every recipe is cooling down.
--
-- Drives the real Logic/Cooldowns.lua.

local now, clock = 1000000, 500
time = function() return now end
GetTime = function() return clock end
local timers = {}
C_Timer = { After = function(seconds, fn) timers[#timers + 1] = { at = clock + seconds, fn = fn } end }
-- Let the clock run a second at a time, firing each timer when it is due.
local function Wait(seconds)
  for _ = 1, seconds do
    now, clock = now + 1, clock + 1
    local due, later = {}, {}
    for _, timer in ipairs(timers) do
      if timer.at <= clock then due[#due + 1] = timer else later[#later + 1] = timer end
    end
    timers = later
    for _, timer in ipairs(due) do timer.fn() end
  end
end
InCombatLockdown = function() return false end
local cooling = {}      -- spellID -> { start, duration }
C_Spell = {
  GetSpellCooldown = function(spellID)
    local cd = cooling[spellID]
    return { startTime = cd and cd[1] or 0, duration = cd and cd[2] or 0 }
  end,
  GetSpellName = function(spellID) return "Spell " .. spellID end,
}
C_TradeSkillUI = nil
C_Container, C_Item = nil, nil

local ns = { commands = {} }
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterCommand = function() end
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
local handlers = {}
ns.RegisterEvent = function(_, event, fn) handlers[event] = fn return true end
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

print("\nArcanite waiting, Iron to Gold ready, other crafts made with the window open")
local LINEN = 2963
ns.db.characters[ANA].recipes[LINEN] = { name = "Bolt of Linen Cloth" }
local windowLeft = {}
C_TradeSkillUI = { GetRecipeCooldown = function(recipeID) return windowLeft[recipeID] end }
local function Harvest()
  for recipeID, recipe in pairs(ns.db.characters[ANA].recipes) do
    Cooldowns:NoteRecipe(recipeID, { name = recipe.name })
  end
end
cooling[ARCANITE] = { clock, 169200 }
Saved({
  ["spell:" .. ARCANITE] = { name = "Transmute: Arcanite", group = "Transmute", recipeID = ARCANITE,
    readyAt = now + 169200, told = now - 600 },
  ["spell:" .. IRON_GOLD] = { name = "Transmute: Iron to Gold", group = "Transmute: Iron to Gold",
    recipeID = IRON_GOLD, readyAt = now - 600, told = now - 600 },
  ["spell:" .. TRUESILVER] = { name = "Transmute: Mithril to Truesilver",
    group = "Transmute: Mithril to Truesilver", recipeID = TRUESILVER, readyAt = now - 600, told = now - 600 },
})
local goldReady = now - 600
Cooldowns:OnEnable()
Wait(20)
check("nothing said at login", #printed, 0)
for _ = 1, 3 do
  handlers.UNIT_SPELLCAST_SUCCEEDED(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", LINEN)
  windowLeft = { [ARCANITE] = cooling[ARCANITE][1] + 169200 - clock, [IRON_GOLD] = 1.5, [TRUESILVER] = 1.5,
    [LINEN] = 1.5 }
  Harvest()
  Wait(5)
end
check("nothing said after three crafts", #printed, 0)
check("Iron to Gold keeps when it came ready",
  ns.db.professionCooldowns[ANA]["spell:" .. IRON_GOLD].readyAt, goldReady)
Cooldowns:OnEnable()
Wait(20)
check("nothing said at the next login", #printed, 0)
check("Arcanite still waits", Cooldowns:ReadyHere(ARCANITE), false)

print("\nIron to Gold cast, then ready an hour later")
cooling[IRON_GOLD] = { clock, 3600 }
windowLeft[IRON_GOLD] = 3600
handlers.UNIT_SPELLCAST_SUCCEEDED(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", IRON_GOLD)
Harvest()
Wait(3570)
-- Another craft with half a minute left: the window's short read is the
-- craft's own second or two, and the saved time stands.
windowLeft[IRON_GOLD] = 1.5
Harvest()
Wait(10)
check("still waiting 20 seconds before", #printed, 0)
Wait(60)
check("said once when it is ready", #printed, 1)
check("by its own name", printed[1], "cooldown ready: Transmute: Iron to Gold here.")

print("\nfirst read of a lesser transmute, right after another craft")
Saved({})
windowLeft = { [IRON_GOLD] = 1.5 }
Cooldowns:NoteRecipe(IRON_GOLD, { name = "Transmute: Iron to Gold" })
check("kept as ready", Cooldowns:ReadyHere(IRON_GOLD), true)

if failures > 0 then error(failures .. " lesser transmute check(s) failed") end
print("\nall lesser transmute checks passed")
