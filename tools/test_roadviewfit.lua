-- Road to 300's buttons grow to fit their words (UI/RoadView.lua).
--
-- "Show the Way" ended in "..." in game (2026-10-23): the fit looked for
-- the button's GetFontString, which the house button does not have, so it
-- never grew. What must hold:
--   1. A button with its words in `label` grows to the words plus room.
--   2. A button already wide enough keeps its width.

local check = Suite.Same

local ns = {}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
local PER_LETTER = 7
ns.Theme = {
  -- A fixed-width label reports only what it draws, as the game's does.
  TextWidth = function(label) return math.min(#label.text * PER_LETTER, label.room or 1e9) end,
  MeasureText = function(_, text) return #text * PER_LETTER end,
}
ns.Widgets = {}
ns.Util = { FormatMoney = function(c) return c .. "c" end }
assert(loadfile(lfs_cwd .. "/UI/RoadView.lua"))("Blackthornes_TS", ns)

local function Button(text, width)
  local button = { width = width }
  button.label = { text = text, room = width - 8 }
  function button.label:GetText() return self.text end
  function button:GetWidth() return self.width end
  function button:SetWidth(w) self.width = w end
  return button
end

print("\nroad to 300 buttons fit their words")
local way = Button("Take Me There", 80)
ns.RoadView.Fit(way)
check("Show the Way grows to its words", way.width, #"Take Me There" * PER_LETTER + 20)
local queue = Button("Queue", 80)
ns.RoadView.Fit(queue)
check("a wide enough button keeps its width", queue.width, 80)

print("\nskip a recipe from its menu")
local skippedIDs, place = {}, nil
ns.RoadPlan = {
  Professions = function() return { { line = 333, name = "Enchanting" } } end,
  PlaceFor = function() return place end,
  Skip = function(_, id) skippedIDs[#skippedIDs + 1] = id return true end,
}
local RV = ns.RoadView
check("no menu for a done step", RV.StepMenu({ kind = "craft", recipeID = 7, done = true }), nil)
check("no menu for a trainer step", RV.StepMenu({ kind = "trainer", cap = 150 }), nil)
local menu = RV.StepMenu({ kind = "craft", recipeID = 7, name = "Enchant Chest" })
check("Queue Step and Skip This Recipe", #menu, 2)
check("queue first", menu[1].text, "Queue Step")
check("skip last", menu[2].text, "Skip This Recipe")
menu[2].run()
check("a click skips that recipe", skippedIDs[1], 7)
place = { name = "Orgrimmar" }
menu = RV.StepMenu({ kind = "craft", recipeID = 8 })
check("Show the Way when it has a place", menu[2].text, "Take Me There")
check("skip still last", menu[3].text, "Skip This Recipe")
check("nothing skipped, no line", RV.SkippedText({}), nil)
check("one skipped", RV.SkippedText({ "Copper Chain Belt" }), "Skipped: Copper Chain Belt.")
check("more skipped", RV.SkippedText({ "A", "B" }), "Skipped: A, B.")
check("the foot says it", RV.FootText({ saved = 0 }, { "A" }), "Skipped: A.")
check("under what you own", RV.FootText({ saved = 50 }, { "A" }), "What you own already takes off 50c.\nSkipped: A.")
check("no line with none skipped", RV.FootText({ saved = 0 }, {}), "")
-- Where the road stops shows even when what you own took something off
-- (the owner said build it, 2026-12-01: it hid behind that line).
check("the stop under what you own", RV.FootText({ saved = 50, stuck = 260 }, {}),
  "What you own already takes off 50c.\nNothing found to level past 260 yet.")
local hadRoad = ns.RoadPlan
ns.RoadPlan = { StuckText = function(plan) return "The road stops at " .. plan.stuck .. "." end }
check("the road's own words for the stop", RV.FootText({ saved = 0, stuck = 260 }, {}), "The road stops at 260.")
ns.RoadPlan = hadRoad

print("\nthe foot names the stop")
check("crafts and gold to the stop", RV.TotalText({ stop = 225, crafts = 14, total = 42100 }),
  "To 225: 14 crafts, about 42100c")
check("300 when the plan has no stop", RV.TotalText({ crafts = 1, total = 5 }), "To 300: 1 craft, about 5c")

print("\nSkip sits left of the row's buttons")
local function Shown(on)
  local b = { shown = on, points = {} }
  function b:IsShown() return self.shown end
  function b:SetShown(v) self.shown = v end
  function b:ClearAllPoints() self.points = {} end
  function b:SetPoint(...) self.points[#self.points + 1] = { ... } end
  return b
end
local row = { skip = Shown(false), way = Shown(true), queue = Shown(true) }
RV.PlaceSkip(row, true)
check("shown on a craft step", row.skip.shown, true)
check("left of Show the Way", row.skip.points[1][2], row.way)
row.way.shown = false
RV.PlaceSkip(row, true)
check("left of Queue Step without a way", row.skip.points[1][2], row.queue)
RV.PlaceSkip(row, false)
check("hidden on a done step", row.skip.shown, false)

print("\nthe cooldown's stop")
local function Stop()
  local b = Shown(false)
  function b:SetText(v) self.text = v end
  function b:SetEnabledState(v) self.enabled = v end
  return b
end
local function Pair() return { on = Stop(), off = Stop() } end
local cool, before, last = Pair(), Pair(), Pair()
ns.RoadPlan.CooldownStop = function(line) if line == 197 then return 230, 14342 end end
ns.RoadPlan.ItemName = function() return "Mooncloth" end
RV.PlaceCooldownStop(cool, before, last, 300, 100, 197)
check("shown on Tailoring", cool.off.shown, true)
check("with its skill", cool.off.text, "230")
check("its hover names the craft", cool.off.tooltipText, "Stop at the skill Mooncloth needs.")
check("open below it", cool.off.enabled, true)
check("225 moves left of it", before.off.points[1][2], cool.off)
check("the gold 225 too", before.on.points[1][2], cool.off)
RV.PlaceCooldownStop(cool, before, last, 230, 100, 197)
check("gold when picked", cool.on.shown, true)
check("the plain one away", cool.off.shown, false)
RV.PlaceCooldownStop(cool, before, last, 300, 230, 197)
check("grey once reached", cool.off.enabled, false)
RV.PlaceCooldownStop(cool, before, last, 300, 100, 164)
check("hidden without a cooldown", cool.off.shown or cool.on.shown, false)
check("225 back beside 300", before.off.points[1][2], last.off)
check("one place each", #before.off.points, 1)
RV.PlaceCooldownStop(cool, before, last, nil, nil, nil)
check("hidden on Fishing", cool.off.shown or cool.on.shown, false)
local set = {}
ns.Config = { Set = function(_, key, value) set[key] = value end }
RV:SetStopAt("cooldown")
check("a click picks it", set.roadStopCooldown, true)
check("and leaves the number alone", set.roadStopAt, nil)
RV:SetStopAt(225)
check("another stop turns it off", set.roadStopCooldown, false)
check("and saves its number", set.roadStopAt, 225)

print("\nthe skipped names")
ns.RoadPlan.SkippedOn = function() return { 3, 4 } end
ns.RoadPlan.SkippedName = function(_, id) return id == 4 and "Old Name" or nil end
ns.RecipeBook = { Get = function(_, id) if id == 3 then return { name = "Belt" } end end }
local names = RV.SkippedNames(164)
check("by the book's name", names[1], "Belt")
check("else the name kept", names[2], "Old Name")
