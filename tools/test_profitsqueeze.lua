-- The Profit tab with every column on (Per hour ticked) at a narrow width:
-- the columns ran over the craft names and each other (a player's
-- screenshot, 2026-10-15). The least needed are set aside until there is
-- room, and COST, SELLS, PROFIT, TIME and A DAY always stay.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime" })

local rig = dofile(lfs_cwd .. "/tools/rig_profit_tab.lua")
local NewFrame, ns, tabs = rig.NewFrame, rig.ns, rig.tabs

local check = Suite.Same

local settings = { profitBy = "best", profitShowsPerHour = true }
ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, key, value) settings[key] = value end }

tabs.profit.build(NewFrame())
tabs.profit.onShow()
tabs.profit.refresh()

local function Label(text)
    for _, label in ipairs(rig.labels) do
        if label.text == text then return label end
    end
end

local headings = Label("CRAFT").parent
local width = 0
headings.GetWidth = function() return width end
local function Resize(to)
    width = to
    headings.scripts.OnSizeChanged()
end

local function Shown(text) return Label(text).shown end

print("")
print("columns at the list's width")

Resize(2000)
check("wide: AGE shows", Shown("AGE"), true)
check("wide: VIA shows", Shown("VIA"), true)
check("wide: A DAY shows", Shown("A DAY"), true)

Resize(800)
check("narrow: AGE is set aside", Shown("AGE"), false)
check("narrow: VIA is set aside", Shown("VIA"), false)
check("narrow: MAKE stays, it fits now", Shown("MAKE"), true)
check("narrow: TIME stays", Shown("TIME"), true)
check("narrow: A DAY stays", Shown("A DAY"), true)
check("narrow: COST stays", Shown("COST"), true)
check("narrow: PROFIT stays", Shown("PROFIT"), true)

Resize(300)
check("very narrow: COST still stays", Shown("COST"), true)
check("very narrow: A DAY still stays", Shown("A DAY"), true)
check("very narrow: MARGIN goes", Shown("MARGIN"), false)

settings.profitShowsPerHour = false
Resize(800)
check("Per hour off at the same width: AGE comes back", Shown("AGE"), true)
check("and VIA", Shown("VIA"), true)
check("and TIME is gone", Shown("TIME"), false)

Resize(0)
check("a width not known yet sets nothing aside", Shown("AGE"), true)

print("")
print("the cards over the list")

-- A RIGHT point beside TOPLEFT also set the title's middle to the card's,
-- so the title ran the card's full height and the value under it fell
-- past the card's foot.
local cardTitle = Label("Best Right Now")
check("a card title is held at its top right", cardTitle.points.TOPRIGHT ~= nil, true)
check("and not by its middle", cardTitle.points.RIGHT, nil)
local cardNote = Label("Crafts That Pay").parent.note
-- In every look a card note follows its value, or goes under it when the
-- two don't fit side by side (tools/test_mycraftsfit.lua): held to the
-- card's right edge, it was cut short.
check("outside glass a card note is held only beside its value", cardNote.points.RIGHT, nil)

-- The glass look: the same tab, with the headings in Title Case, the count
-- beside Queue All and the cards with no box. Every other look as before.
print("")
print("the glass look")
rig.labels = {}
ns.Theme.Glass = function() return true end
ns.GlassLook = { On = function() return true end }
rig.titled = function(text) return text == "CRAFT" and "Craft" or text end
local bared = 0
ns.Theme.Bare = function(panel) bared = bared + 1; return panel end
tabs.profit.build(NewFrame())
check("glass: the name heading in Title Case", Label("Craft") ~= nil, true)
check("glass: the cards and the side pane lose their boxes", bared >= 4, true)
local count
for _, label in ipairs(rig.labels) do
    if label.points.RIGHT and label.points.RIGHT[2] == "LEFT" then count = label end
end
check("glass: the count moves up beside Queue All", count ~= nil, true)
local glassNote = Label("Crafts That Pay").parent.note
check("glass: a card note is held only beside its value", glassNote.points.RIGHT, nil)
ns.Theme.Glass, ns.GlassLook, ns.Theme.Bare = nil, nil, nil
