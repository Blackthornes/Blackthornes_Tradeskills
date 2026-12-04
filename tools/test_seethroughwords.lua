-- Words over the world (the owner picked Brighter Words, Thin Outline,
-- 2026-12-04): while the Goblin Gold bar or the auction tracker is
-- see-through every word gets a thin black outline and the grey ones turn
-- light parchment. Once the glass comes back each word gets its own font
-- flags and color back, exactly. A redraw while see-through keeps the look.
-- UI/Theme.lua is loaded by itself; test_goldgoalclear.lua and
-- test_auctiontrackerui.lua check the panels turn it on and off.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
end
local suite = { check = check }

local ns = {}
assert(loadfile(lfs_cwd .. "/UI/Theme.lua"))("Blackthornes_TS", ns)
local Theme = ns.Theme

local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 0.001 end
local function Same(c, key)
    local want = Theme.colors[key]
    return c and Near(c[1], want[1]) and Near(c[2], want[2]) and Near(c[3], want[3])
end

-- A word as the game keeps one: its font, flags and color.
local function Word(colorKey, flags)
    local c = Theme.colors[colorKey]
    local word = {
        font = "Fonts\\FRIZQT__.TTF", size = 12, flags = flags or "",
        color = { c[1], c[2], c[3], 1 },
    }
    function word:GetObjectType() return "FontString" end
    function word:GetFont() return self.font, self.size, self.flags end
    function word:SetFont(font, size, f) self.font, self.size, self.flags = font, size, f end
    function word:GetTextColor() return self.color[1], self.color[2], self.color[3], self.color[4] end
    function word:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    return word
end

local function Holder(...)
    local words = { ... }
    return { GetRegions = function() return (table.unpack or unpack)(words) end }
end

-- One word, on and off.
local grey, gold, banner, dim = Word("muted"), Word("accent"), Word("muted", "THICKOUTLINE"), Word("dim")
local box = Holder(grey, gold, banner, dim)
Theme.WordsOverWorld(box, true)
suite.check("a grey word turns parchment", Same(grey.color, "mutedSeeThrough"))
suite.check("a dim word turns parchment too", Same(dim.color, "mutedSeeThrough"))
suite.check("every word gets a thin outline", grey.flags == "OUTLINE" and gold.flags == "OUTLINE")
suite.check("gold stays gold", Same(gold.color, "accent"))
suite.check("a word with its own outline is left alone", banner.flags == "THICKOUTLINE"
    and Same(banner.color, "muted"))

-- A redraw while see-through: the row sets its grey again.
grey:SetTextColor(unpack(Theme.colors.muted))
suite.check("a redraw keeps the parchment", Same(grey.color, "mutedSeeThrough"))
gold:SetTextColor(unpack(Theme.colors.profit))
suite.check("a redraw to green stays green", Same(gold.color, "profit"))
grey:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
suite.check("a new text size keeps the outline", grey.flags == "OUTLINE" and grey.size == 14)

Theme.WordsOverWorld(box, false)
suite.check("off, the grey word is grey again", Same(grey.color, "muted"))
suite.check("off, its flags come back", grey.flags == "" and grey.size == 14)
suite.check("off, a word recolored while on keeps that color", Same(gold.color, "profit")
    and gold.flags == "")
suite.check("off, the dim word is dim again", Same(dim.color, "dim") and dim.flags == "")
grey:SetTextColor(unpack(Theme.colors.muted))
suite.check("after, a redraw is plain grey", Same(grey.color, "muted"))


-- Nested frames are walked too.
local deep = Word("muted")
Theme.WordsOverWorld({ GetChildren = function() return Holder(deep) end }, true)
suite.check("a word inside a child frame gets the look", Same(deep.color, "mutedSeeThrough"))
Theme.WordsOverWorld({ GetChildren = function() return Holder(deep) end }, false)
suite.check("and loses it after", Same(deep.color, "muted") and deep.flags == "")

print(("%d checks passed"):format(checks))
