-- The shared house pieces (UI/HouseKit.lua, UI/RowMenu.lua, UI/Notice.lua,
-- UI/SharedChoices.lua), outside WoW. The same test in all five Blackthornes
-- addons.
--
-- What must hold:
--   1. View tabs are as wide as their words, sit side by side, light the one
--      picked, call back only on a change, and can hide one.
--   2. A chip lights when selected and is as wide as its words.
--   3. The empty block shows its line, and a button only when given one.
--   4. The row menu opens with a line each, runs the one clicked and goes;
--      a disabled line does nothing; nothing to offer opens nothing.
--   5. Notes from two addons stack one under the next, never on top, and a
--      second note with the same key replaces the first.
--   6. A shared choice reaches every other addon, never comes back, and an
--      addon that raises does not stop the rest.
--   7. Panel gems fold and close, and say which by a bar or a plus.

local NAMES = { "CreateFrame", "UIParent", "GetTime", "C_Timer", "GetCursorPosition",
    "BlackthornesNotice", "BlackthornesSharedChoices", "GameTooltip" }
local saved = {}
for _, name in ipairs(NAMES) do saved[name] = _G[name] end
BlackthornesNotice, BlackthornesSharedChoices = nil, nil

local now = 100
GetTime = function() return now end
local timers = {}
C_Timer = { After = function(delay, fn) timers[#timers + 1] = fn end }
GetCursorPosition = function() return 300, 400 end

local function Object(parent)
    local o = { shown = true, parent = parent, scripts = {}, points = {}, w = 0, h = 0, alpha = 1 }
    function o:Show() self.shown = true end
    function o:Hide() self.shown = false end
    function o:SetShown(on) self.shown = on and true or false end
    function o:IsShown() return self.shown end
    function o:SetScript(name, fn) self.scripts[name] = fn end
    function o:GetScript(name) return self.scripts[name] end
    function o:SetSize(w, h) self.w, self.h = w, h end
    function o:SetWidth(w) self.w = w end
    function o:SetHeight(h) self.h = h end
    function o:GetWidth() return self.w end
    function o:GetHeight() return self.h end
    function o:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function o:ClearAllPoints() self.points = {} end
    function o:SetAllPoints() end
    function o:SetAlpha(a) self.alpha = a end
    function o:GetAlpha() return self.alpha end
    function o:EnableMouse() end
    function o:SetFrameStrata() end
    function o:SetToplevel() end
    function o:SetClampedToScreen() end
    function o:RegisterForClicks() end
    function o:IsMouseOver() return false end
    function o:GetEffectiveScale() return 1 end
    function o:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
    function o:SetTexture(path) self.texture = path end
    function o:SetTexCoord() end
    function o:SetText(text) self.text = text end
    function o:GetText() return self.text end
    function o:SetTextColor(r, g, b) self.textColor = { r, g, b } end
    function o:SetJustifyH() end
    function o:SetWordWrap() end
    function o:GetStringWidth() return #(self.text or "") * 6 end
    function o:CreateTexture() return Object(self) end
    function o:CreateFontString() return Object(self) end
    return o
end
CreateFrame = function(_, _, parent) return Object(parent) end
UIParent = Object(nil)

local function MakeNs(name)
    local theme = {
        Unpack = function(key, alpha) return 0.5, 0.5, 0.5, alpha or 1 end,
        CreateLabel = function(parent) return Object(parent) end,
        Border = function() end,
    }
    local ns = { Theme = theme, L = setmetatable({}, { __index = function(_, k) return k end }) }
    ns.Widgets = {
        CreateButton = function(parent, text, onClick)
            local b = Object(parent)
            b.text, b.onClick = text, onClick
            return b
        end,
    }
    for _, file in ipairs({ "UI/HouseKit.lua", "UI/RowMenu.lua", "UI/Notice.lua", "UI/SharedChoices.lua" }) do
        assert(loadfile(lfs_cwd .. "/" .. file))(name, ns)
    end
    return ns
end

local ns = MakeNs("Blackthornes_One")
local other = MakeNs("Blackthornes_Two")

-- 1. View tabs.
local picked = {}
local strip = ns.Widgets.CreateViewTabs(UIParent, {
    { key = "mine", text = "My Crafts" },
    { key = "time", text = "Your Time" },
    { key = "learn", text = "Recipes to Learn" },
}, function(key) picked[#picked + 1] = key end, { selected = "mine" })
assert(strip.selected == "mine", "the first view is picked")
assert(#picked == 0, "picking at build time calls nothing")
local mine, learn = strip.byKey.mine, strip.byKey.learn
assert(learn.wide > mine.wide, "a longer name makes a wider tab")
assert(mine.wide == #"My Crafts" * 6 + 24, "as wide as its words and padding")
assert(mine.top.shown and not learn.top.shown, "only the picked tab has its gold top")
learn:GetScript("OnClick")(learn)
assert(strip.selected == "learn" and picked[1] == "learn", "a click picks and calls back")
strip:Select("learn")
assert(#picked == 1, "picking the one already picked calls nothing")
strip:SetTabShown("time", false)
assert(not strip.byKey.time.shown, "a hidden view's tab goes")
assert(strip.used == mine.wide + learn.wide + 3, "the others close up")

-- 2. A chip.
local clicked = 0
local chip = ns.Widgets.CreateChip(UIParent, "Vendor", function() clicked = clicked + 1 end)
assert(chip:GetWidth() == math.max(34, #"Vendor" * 6 + 16), "a chip is as wide as its words")
assert(not chip:IsSelected() and not chip.under.shown, "unpicked at first")
chip:SetSelected(true)
assert(chip:IsSelected() and chip.under.shown, "selected lights it")
chip:GetScript("OnClick")(chip)
assert(clicked == 1, "a click calls back")

-- 3. The empty block.
local empty = ns.Widgets.CreateEmpty(UIParent)
empty:Set("Nothing matches your search.")
assert(empty.text.text == "Nothing matches your search.", "it shows its line")
assert(empty.button == nil, "no button without a next step")
local cleared = false
empty:Set("Nothing matches your search.", "Clear Search", function() cleared = true end)
assert(empty.button and empty.button.shown and empty.button.text == "Clear Search", "the button shows")
empty.button.onClick()
assert(cleared, "the button does the next step")
empty:SetText("Pick a row.")
assert(not empty.button.shown, "a line alone hides the button")

-- 4. The row menu.
local ran = {}
assert(ns.RowMenu:Open({}) == nil, "nothing to offer opens nothing")
local menu = ns.RowMenu:Open({
    { text = "Queue One", run = function() ran[#ran + 1] = "queue" end },
    { text = "Search the Auction House", run = function() ran[#ran + 1] = "search" end },
    { text = "Off", run = function() ran[#ran + 1] = "off" end, disabled = true },
}, { title = "Copper Bar" })
assert(menu.shown and menu.title.text == "Copper Bar", "it opens with the row's name")
assert(menu.lines[1].shown and menu.lines[3].shown, "a line for each")
menu.lines[3]:GetScript("OnClick")(menu.lines[3])
assert(#ran == 0 and menu.shown, "a disabled line does nothing")
menu.lines[2]:GetScript("OnClick")(menu.lines[2])
assert(ran[1] == "search" and not menu.shown, "a click runs its line and closes")
ns.RowMenu:Open({ { text = "Track", run = function() end } })
assert(not menu.lines[2].shown, "lines from before go")

-- 5. Notes stack across addons. A note floats over the world, so its back is
-- the window's dark: the glass look draws the "glass" key clear and the
-- words could not be read.
local noteKeys, realUnpack = {}, ns.Theme.Unpack
ns.Theme.Unpack = function(key, alpha) noteKeys[key] = alpha or 1 return realUnpack(key, alpha) end
local first = ns.Notice:Show("Your bags are full.", { key = "bags" })
ns.Theme.Unpack = realUnpack
assert((noteKeys.window or 0) >= 0.9, "a note has a dark back")
assert(noteKeys.glass == nil, "never the see-through one")
local second = other.Notice:Show("You have no Healthstone.")
assert(ns.Notice:Count() == 2 and other.Notice:Count() == 2, "both addons see both notes")
local y1, y2 = first.points[1][5], second.points[1][5]
assert(y1 ~= y2, "two notes never land on the same spot")
assert(y2 == ns.Notice.TOP, "the newest is on top")
ns.Notice:Show("Your bags are full.", { key = "bags" })
assert(ns.Notice:Count() == 2, "the same key replaces its note")
now = now + 100
first:GetScript("OnUpdate")(first)
assert(ns.Notice:Count() == 1 and not first.shown, "a note goes once it has faded")
assert(second.points[1][5] == ns.Notice.TOP, "the rest move up")

-- 6. Shared choices.
local heard = {}
ns.SharedChoices:Join("One", function(choice, value)
    heard[#heard + 1] = "one:" .. choice
    ns.SharedChoices:Changed(choice, value)
end)
other.SharedChoices:Join("Two", function(choice, value)
    heard[#heard + 1] = "two:" .. choice .. "=" .. tostring(value)
    other.SharedChoices:Changed(choice, value)
end)
BlackthornesSharedChoices.members.Three = function() error("broken") end
local took = ns.SharedChoices:Changed("textSize", "large")
assert(took == 1, "one other addon took it, the broken one skipped")
assert(#heard == 1 and heard[1] == "two:textSize=large", "it never comes back")
assert(ns.SharedChoices:Changed("nothing", 1) == 0, "only the shared choices go")

-- 6b. Mute All Sounds: one switch on the shared board for every addon.
assert(not ns.Muted() and not other.Muted(), "sounds play until the box is ticked")
local twoSave = nil
BlackthornesSharedChoices.muteReaders.Two = function() return twoSave end
assert(not ns.Muted(), "a save not loaded yet says nothing")
twoSave = false
assert(not ns.Muted(), "a save that never ticked it keeps sounds on")
assert(BlackthornesSharedChoices.muteReaders.Two == nil, "each save is read once")
heard = {}
ns.SharedChoices:SetMute(true, 200)
assert(ns.Muted() and other.Muted(), "ticked in one, every addon goes quiet")
assert(heard[1] == "two:muteSounds=true", "and the others are told so they save it")
BlackthornesSharedChoices.muteReaders.Old = function() return false, 150 end
assert(ns.Muted(), "an older save never turns it back on")
BlackthornesSharedChoices.muteReaders.Newer = function() return false, 300 end
assert(not ns.Muted(), "a newer save wins")
BlackthornesSharedChoices.muteReaders.Late = function() return true, 400 end
assert(other.Muted(), "an addon off when it was ticked still goes quiet once its save loads")
BlackthornesSharedChoices.muteReaders.Bad = function() error("broken") end
assert(ns.Muted() and BlackthornesSharedChoices.muteReaders.Bad == nil, "a broken reader is let go")
other.SharedChoices:SetMute(false, 500)
assert(not ns.Muted(), "unticked anywhere, sounds come back")

-- 6c. Look choices: Font, Colors and Fold Gem, in every addon's save.
local Look = ns.SharedChoices
assert(Look:Look("font") == "house" and Look:Look("colors") == "warm" and Look:Look("fold") == "round",
    "nothing changes until someone picks")
assert(Look:Drawn("colors") == "warm" and Look.drawn.colors == nil, "before the save is in, nothing is kept")
assert(Look:FontPath("HOUSE") == "HOUSE", "the house font until someone picks")
ns.db, other.db = {}, {}
local oldTime = time
time = function() return 100 end
heard = {}
assert(not Look:SetLook("font", "comic"), "only the fonts on the list")
assert(Look:SetLook("colors", "darker"), "Darker is taken")
assert(ns.db.lookChoices.colors == "darker" and other.db.lookChoices.colors == "darker",
    "written to every addon's save")
assert(ns.db.lookChoices ~= other.db.lookChoices, "each save keeps its own copy")
assert(heard[1] == "two:look=colors", "the others are told so their Settings show it")
assert(other.SharedChoices:Look("colors") == "darker", "every addon reads the pick")
ns.db.lookChoices = { font = "clear", colors = "warm", fold = "round", at = 1 }
assert(Look:Look("colors") == "darker", "the newest save wins")
assert(Look:Drawn("colors") == "darker" and Look:Drawn("font") == "house", "read once the save is in")
local palette = { glass = { 0.09, 0.075, 0.055 }, accent = { 0.78, 0.64, 0.30 } }
local kept = palette.glass
assert(Look:Recolor(palette) and kept[1] == Look.DARKER.glass[1], "Darker goes into the palette in place")
assert(palette.accent[1] == 0.78, "the gold stays")
assert(not Look:Recolor(palette), "only once")
Look:SetLook("font", "clear")
assert(Look:NeedsReload("font") and Look:FontPath("HOUSE") == "HOUSE", "a font change waits for /reload")
other.SharedChoices:SetLook("fold", "bar")
assert(Look:Look("fold") == "bar" and Look:Look("font") == "clear", "a pick keeps the others")
local fresh = MakeNs("Blackthornes_Three")
fresh.db = {}
assert(fresh.SharedChoices:Drawn("font") == "clear", "an addon loaded later reads the pick")
assert(fresh.SharedChoices:FontPath("HOUSE"):find("Blackthornes_Three\\Media\\Fonts\\") ~= nil,
    "Clear is the addon's own font file")
local oldLocale = GetLocale
GetLocale = function() return "zhCN" end
assert(fresh.SharedChoices:FontPath("HOUSE") == "HOUSE", "Clear has no Chinese letters: the house font")
GetLocale = oldLocale
-- Blue: the cool blue grey from before the warm look, lines and hints too.
assert(Look:SetLook("colors", "blue"), "Blue is taken")
local blueNs = MakeNs("Blackthornes_Four")
blueNs.db = {}
assert(blueNs.SharedChoices:Drawn("colors") == "blue", "an addon loaded later draws Blue")
local cool = { glass = { 0.09, 0.075, 0.055 }, border = { 0.29, 0.235, 0.141 },
    muted = { 0.608, 0.573, 0.486 }, text = { 1, 1, 1 }, heading = { 1, 0.82, 0 }, accent = { 0.78, 0.64, 0.30 } }
assert(blueNs.SharedChoices:Recolor(cool), "Blue goes into the palette")
assert(cool.glass[1] == 0.067 and cool.glass[3] == 0.094, "the glass is the old blue grey")
assert(cool.border[3] == 0.263 and cool.muted[1] == 0.545, "lines and grey hints turn blue too")
assert(cool.text[1] == 1 and cool.heading[2] == 0.82 and cool.accent[1] == 0.78, "white text, yellow headings and gold stay")
assert(Look:NeedsReload("colors"), "this addon drew Darker: Blue waits for /reload")
time = oldTime

-- 7. Panel gems.
local header = Object(UIParent)
local folds, closes = {}, 0
local gems = ns.Widgets.CreatePanelGems(header, {
    onFold = function(on) folds[#folds + 1] = on end,
    onClose = function() closes = closes + 1 end,
})
assert(gems.fold and gems.close, "a fold gem and a close gem")
assert(not gems.fold.down.shown, "open, the fold gem shows a bar")
gems.fold:GetScript("OnClick")(gems.fold)
assert(folds[1] == true and gems.folded and gems.fold.down.shown, "a click folds and shows a plus")
gems.fold:GetScript("OnClick")(gems.fold)
assert(folds[2] == false and not gems.fold.down.shown, "again opens")
gems.close:GetScript("OnClick")(gems.close)
assert(closes == 1, "the close gem closes")
gems:SetFolded(true)
assert(gems.folded and #folds == 2, "SetFolded calls nothing back")

-- 8. The gold plaque has no red gems on its ends (the owner, 2026-11-22:
-- never again, in any addon).
do
    local paths = {}
    local function Loose(parent)
        local o = Object(parent)
        function o:SetTexture(path) self.texture = path; paths[#paths + 1] = tostring(path) end
        function o:CreateTexture() return Loose(self) end
        function o:CreateFontString() return Loose(self) end
        return setmetatable(o, { __index = function() return function() end end })
    end
    local keep, keepLabel = CreateFrame, ns.Theme.CreateLabel
    CreateFrame = function(_, _, parent) return Loose(parent) end
    ns.Theme.CreateLabel = function(parent) return Loose(parent) end
    assert(loadfile(lfs_cwd .. "/UI/Plaque.lua"))("Blackthornes_One", ns)
    local ok, plaque = pcall(ns.Plaque.Create, Loose(nil), {})
    CreateFrame, ns.Theme.CreateLabel = keep, keepLabel
    assert(ok and plaque, "a plaque is made: " .. tostring(plaque))
    for _, path in ipairs(paths) do
        assert(not path:find("Gem"), "no red gem on the plaque: " .. path)
    end
    assert(#(plaque.gems or {}) == 0, "the plaque keeps no end gems")
end

-- 9. With a round button, the fold gem's tip says Collapse even when the
-- gems were set folded (it read `round` before the line that made it,
-- found 2026-11-28).
do
    local tips = {}
    local keepTip, keepFold = GameTooltip, ns.FoldWindow
    GameTooltip = {
        SetOwner = function() end,
        SetText = function(_, text) tips[#tips + 1] = text end,
        Show = function() end,
        Hide = function() end,
    }
    local joined
    ns.FoldWindow = { Join = function(_, frame) joined = frame end, Fold = function() end }
    local window = Object(UIParent)
    local roundGems = ns.Widgets.CreatePanelGems(Object(UIParent), { round = { frame = window } })
    assert(joined == window, "the window joins the round button")
    roundGems:SetFolded(true)
    roundGems.fold:GetScript("OnEnter")(roundGems.fold)
    GameTooltip, ns.FoldWindow = keepTip, keepFold
    assert(tips[#tips] == "Collapse this window",
        "a round button's gem always says Collapse: " .. tostring(tips[#tips]))
end

-- 10. A note pushed out past Notice.MOST goes back to be used again, so
-- a long run of notes never makes new frames (found 2026-11-28).
do
    local function FadeAll()
        now = now + 100
        local cards = {}
        for _, card in ipairs(BlackthornesNotice.cards) do cards[#cards + 1] = card end
        for _, card in ipairs(cards) do card:GetScript("OnUpdate")(card) end
    end
    FadeAll()
    assert(ns.Notice:Count() == 0, "every note has gone")
    local made = 0
    local keep = CreateFrame
    CreateFrame = function(...) made = made + 1; return keep(...) end
    local burst = ns.Notice.MOST + 2
    for i = 1, burst do ns.Notice:Show("Note " .. i) end
    assert(ns.Notice:Count() == ns.Notice.MOST, "no more than MOST show")
    FadeAll()
    local before = made
    for i = 1, burst do ns.Notice:Show("Again " .. i) end
    CreateFrame = keep
    assert(made == before, "a pushed out note is used again: " .. (made - before) .. " new")
    FadeAll()
end

for _, name in ipairs(NAMES) do _G[name] = saved[name] end
print("test_housekit: ok")
