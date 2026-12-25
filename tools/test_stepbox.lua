-- The step box (UI/TravelCard.lua, the same file in all five addons, and so
-- is this test): Your Way There as one small see-through row (the owner
-- said build it, 2026-11-24).
--
-- What must hold:
--   1. It shows only the step you are on, how far, "Step 2 of 4" and about
--      how long.
--   2. It hangs under the addon's panel when one shows, as wide as it and
--      with no close gem; else under the big arrow; else where it was put.
--      The close gem shows whenever it is not under a panel.
--   3. Its small dial points while the arrow does, and shows a dot when
--      there is no way to point.
--   4. The glass is thin until the mouse comes; the buttons wait for it.
--   5. The big arrow keeps only its name while the box shows.
--   6. The close gem puts it away for this place only.
--   8. It keeps room on the right shelf only while it stands there.

local kit = dofile(lfs_cwd .. "/tools/sharedkit.lua")
local check = kit.check
kit.Keep("CreateFrame", "UIParent", "InCombatLockdown")

-- A frame, texture or label that takes any call and remembers a few.
local function Piece()
    local piece = { shown = true, text = "", width = 250 }
    function piece:Show() self.shown = true end
    function piece:Hide() self.shown = false end
    function piece:SetShown(on) self.shown = on and true or false end
    function piece:IsShown() return self.shown end
    function piece:SetText(text) self.text = tostring(text or "") end
    function piece:GetText() return self.text end
    function piece:GetStringWidth() return #self.text * 6 end
    function piece:GetStringHeight() return 12 end
    function piece:SetWidth(width) self.width = width end
    function piece:GetWidth() return self.width end
    function piece:SetHeight(height) self.height = height end
    function piece:SetAlpha(alpha) self.alpha = alpha end
    function piece:GetScale() return 1 end
    function piece:GetFrameLevel() return 1 end
    function piece:IsMouseOver() return false end
    function piece:SetPoint(...) self.point = { ... } end
    function piece:CreateTexture() return Piece() end
    function piece:CreateFontString() return Piece() end
    function piece:SetScript(name, fn) self[name] = fn end
    function piece:HookScript(name, fn) self[name] = fn end
    return setmetatable(piece, { __index = function() return function() end end })
end

CreateFrame = function() local frame = Piece() frame.shown = true return frame end
UIParent = Piece()
InCombatLockdown = function() return false end

local hang, dial
local db = {}
local stopped = false
local ns = {}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.Theme = {
    Fill = function() return Piece() end,
    Border = function() return {} end,
    colors = { muted = { 0.608, 0.573, 0.486 }, dim = { 0.478, 0.443, 0.369 },
        accentHi = { 0.945, 0.831, 0.533 }, text = { 1, 1, 1 } },
    -- A label keeps its color, as the game's does.
    CreateLabel = function(_, _, key)
        local label = Piece()
        local c = ns.Theme.colors[key or "text"]
        label.color = { c[1], c[2], c[3], 1 }
        function label:GetTextColor() return self.color[1], self.color[2], self.color[3], self.color[4] end
        function label:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
        return label
    end,
    Unpack = function() return 1, 1, 1, 1 end,
    sizes = { normal = 13, small = 11 },
}
ns.Widgets = { CreateButton = function() return Piece() end }
ns.Titanforged = { CloseGem = function() return Piece() end }
ns.Travel = {
    Host = {
        DB = function() return db end,
        Show = function(zone) return zone end,
        State = function() return nil end,
        Here = function() return nil end,
        Hang = function() return hang end,
        Dial = function() return dial end,
    },
    ShortName = function(name) return name end,
    StepWords = function(step) return "Go to " .. tostring(step.to and step.to.name) end,
    Minutes = function(plan) return math.max(1, math.floor((plan.cost or 0) / 60 + 0.5)) end,
    StopTrip = function() stopped = true end,
}

local chunk = assert(loadfile(lfs_cwd .. "/UI/TravelCard.lua"))
chunk("Blackthornes_Test", ns)
local TravelCard = ns.TravelCard

local function Step(kind, name, zone) return { kind = kind, to = { name = name, zone = zone } } end
local plan = { key = "outhouse", done = 1, cost = 600,
    steps = { Step("zeppelin", "Grom'gol"), Step("fly", "Kargath"), Step("walk", "Wooden Outhouse", "Searing Gorge") } }
local trip = { plan = plan, index = 2, count = 4, step = plan.steps[1],
    line = "Take the zeppelin to Grom'gol", small = "" }

-- 1. One step, with the arrow's words. Nothing to hang from: free.
TravelCard:Update({ trip = trip, mode = "point", turn = 0, place = trip.line, note = "120 yd" })
local frame = TravelCard.frame
check("it shows on a trip", frame and frame:IsShown())
check("the step you are on", TravelCard.title:GetText() == "Take the zeppelin to Grom'gol", TravelCard.title:GetText())
check("how far, from the arrow", TravelCard.sub:GetText() == "120 yd", TravelCard.sub:GetText())
-- Grey words read on the thin glass: light parchment (2026-12-04).
local function Parchment(label)
    local c = label and label.color
    return c and math.abs(c[1] - 0.937) < 0.001 and math.abs(c[2] - 0.902) < 0.001
        and math.abs(c[3] - 0.812) < 0.001
end
check("the grey line is light parchment", Parchment(TravelCard.around))
check("the step count is light parchment", Parchment(TravelCard.count))
check("the gold title stays gold", TravelCard.title and math.abs(TravelCard.title.color[1] - 0.945) < 0.001)

local count = TravelCard.count:GetText()
check("which step and about how long", count:find("Step 2 of 4", 1, true) and count:find("10", 1, true), count)
check("free, with the close gem", TravelCard.where == "free" and TravelCard.close:IsShown(), TravelCard.where)

-- 3. The small dial.
check("the small dial points", TravelCard.blade:IsShown() and not TravelCard.dot:IsShown())
TravelCard:Update({ trip = trip, mode = "trip" })
trip.riding = true
TravelCard:Update({ trip = trip, mode = "trip" })
check("on board, not told to get on", (TravelCard.sub:GetText() or "") == "", TravelCard.sub:GetText())
trip.riding = nil
TravelCard:Update({ trip = trip, mode = "trip" })
check("no way to point: a dot", TravelCard.dot:IsShown() and not TravelCard.blade:IsShown())
check("no arrow words: the step's own small line", TravelCard.sub:GetText() == "Get on when it stops",
    TravelCard.sub:GetText())

-- 2. Under the big arrow, then under the panel, then back.
local dialFrame = Piece()
dial = { frame = dialFrame, dial = Piece() }
TravelCard:Update({ trip = trip, mode = "trip" })
check("under the big arrow", TravelCard.where == "dial" and TravelCard.anchor == dial.dial, TravelCard.where)
check("with its close gem", TravelCard.close:IsShown())
hang = Piece()
hang.width = 270
TravelCard:Update({ trip = trip, mode = "trip" })
check("under the panel", TravelCard.where == "panel" and TravelCard.anchor == hang, TravelCard.where)
check("as wide as the panel", TravelCard.width == 270, TravelCard.width)
check("no close gem under the panel", not TravelCard.close:IsShown())
hang:Hide()
TravelCard:Update({ trip = trip, mode = "trip" })
check("panel put away: back under the arrow", TravelCard.where == "dial", TravelCard.where)
dialFrame:Hide()
TravelCard:Update({ trip = trip, mode = "trip" })
check("arrow hidden too: free again", TravelCard.where == "free", TravelCard.where)

-- 8. On the right shelf it keeps room only while it stands there, and the
-- pieces under it are laid again when it leaves or comes back.
do
    local joined, laid = nil, 0
    ns.SharedWindow = {
        ShelfPlace = function(_, _, piece) joined = piece return true end,
        ShelfChanged = function(key) if key == "travel.shared" then laid = laid + 1 end end,
    }
    TravelCard:RestorePlace()
    check("on the shelf it keeps its room", joined and joined.free() == true)
    dialFrame:Show()
    TravelCard:Update({ trip = trip, mode = "trip" })
    check("under the arrow it gives its room back", TravelCard.where == "dial" and joined.free() == false)
    check("and the pieces under it move up", laid == 1, laid)
    hang:Show()
    TravelCard:Update({ trip = trip, mode = "trip" })
    check("from the arrow to the panel nothing on the shelf moves", TravelCard.where == "panel" and laid == 1, laid)
    hang:Hide()
    dialFrame:Hide()
    TravelCard:Update({ trip = trip, mode = "trip" })
    check("back on the shelf it takes its room again", TravelCard.where == "free" and joined.free() == true)
    check("and the pieces under it move down", laid == 2, laid)
    db.travelCardX, db.travelCardY = 10, 20
    check("dragged away it keeps none", joined.free() == false)
    db.travelCardX, db.travelCardY = nil, nil
    ns.SharedWindow = nil
end

-- 4. See-through.
check("thin glass while the mouse is away", not TravelCard.solid and TravelCard.glass == TravelCard.GLASS_CLEAR
    and TravelCard.GLASS_CLEAR < 0.5, TravelCard.glass)
check("buttons wait for the mouse", not TravelCard.stop:IsShown() and not TravelCard.show:IsShown())
TravelCard:SetSolid(true)
check("solid glass and the buttons on the mouse", TravelCard.glass == TravelCard.GLASS_SOLID
    and TravelCard.stop:IsShown() and TravelCard.show:IsShown())
TravelCard:Left()
check("mouse gone: thin again", not TravelCard.solid and not TravelCard.stop:IsShown())

-- 5. The big arrow's words.
local d, p, n = TravelCard:Words({ trip = trip })
check("the arrow's words step aside", d == "" and p == "" and n == "")
check("no trip: the arrow speaks", TravelCard:Words({}) == nil)

-- 7. The grey line of what the walk goes round (Walk Around Danger:).
local walkPlan = { key = "round", done = 0, cost = 300, steps = { Step("walk", "Sentinel Hill", "Westfall") } }
local walkTrip = { plan = walkPlan, index = 1, count = 1, step = walkPlan.steps[1], line = "Walk to Westfall",
    small = "toward Westfall" }
TravelCard:Update({ trip = walkTrip, mode = "trip" })
local plainTall = TravelCard.frame.height
check("no grey line on a plain walk", TravelCard.around and not TravelCard.around:IsShown())
walkTrip.around = "Goes around Duskwood (level 18 to 30)"
TravelCard:Update({ trip = walkTrip, mode = "trip" })
check("the grey line shows", TravelCard.around and TravelCard.around:IsShown()
    and TravelCard.around:GetText() == walkTrip.around, TravelCard.around and TravelCard.around:GetText())
check("the step count sits under it", TravelCard.count.point and TravelCard.count.point[2] == TravelCard.around)
check("the box grows for it", TravelCard.frame.height and plainTall and TravelCard.frame.height > plainTall,
    tostring(plainTall) .. " / " .. tostring(TravelCard.frame.height))
walkTrip.around = nil
TravelCard:Update({ trip = walkTrip, mode = "trip" })
check("and goes when the way is clear", not TravelCard.around:IsShown())
check("the step count back under the small line", TravelCard.count.point and TravelCard.count.point[2] == TravelCard.sub)
TravelCard:Update({ trip = trip, mode = "trip" })

-- 6. The close gem, then Stop.
TravelCard:Close()
TravelCard:Update({ trip = trip, mode = "trip" })
check("closed for this place", not frame:IsShown())
check("the arrow speaks again", TravelCard:Words({ trip = trip }) == nil)
check("closing keeps the trip", not stopped)
TravelCard:Update({ trip = { plan = { key = "elsewhere", steps = plan.steps, done = 0 } }, mode = "trip" })
check("a new place brings it back", frame:IsShown())
TravelCard:Stop()
check("Stop ends the trip", stopped and not frame:IsShown())
TravelCard:Update({})
check("no trip: hidden", not frame:IsShown())

kit.Done("stepbox")
