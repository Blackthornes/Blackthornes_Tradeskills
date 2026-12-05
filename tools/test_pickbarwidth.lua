-- A pick bar's choices each get room for their own words.
--
-- Seen in game 2026-11-29 on Settings (List At:, Stock From Sales:, Mail
-- Gear Up To:): every choice sat in a box a few pixels wide, so the words
-- piled on top of each other. The widgets asked Theme.TextWidth("small",
-- text), the sister addons' form; here Theme.TextWidth takes a label, so
-- each width came back 0. They now ask Theme.MeasureText(size, text). This
-- loads the real UI/Theme.lua so the call is checked against it.

local ns = { Config = { Get = function() return nil end } }

local CHAR = 6   -- how wide one letter draws in this fake game

local Frame
function Frame(kind)
    local frame = { scripts = {}, text = "", shown = true, points = {}, width = 0, height = 0, kind = kind }
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    frame.GetScript = function(self, name) return self.scripts[name] end
    frame.SetText = function(self, text) self.text = text or "" end
    frame.GetText = function(self) return self.text end
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetShown = function(self, on) self.shown = on and true or false end
    frame.IsShown = function(self) return self.shown end
    frame.SetWidth = function(self, w) self.width = w end
    frame.SetHeight = function(self, h) self.height = h end
    frame.SetSize = function(self, w, h) self.width, self.height = w, h end
    frame.GetWidth = function(self) return self.width end
    frame.GetHeight = function(self) return self.height end
    frame.ClearAllPoints = function(self) self.points = {} end
    frame.SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end
    frame.GetParent = function(self) return self.parent end
    frame.GetStringWidth = function(self) return #self.text * CHAR end
    frame.CreateTexture = function(self) local t = Frame("texture") t.parent = self return t end
    frame.CreateFontString = function(self) local f = Frame("label") f.parent = self return f end
    -- Only a method (a capital first letter) is a do-nothing stand-in.
    return setmetatable(frame, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
end

CreateFrame = function(kind, _, parent) local f = Frame(kind) f.parent = parent return f end
UIParent = Frame()

assert(loadfile(lfs_cwd .. "/UI/Theme.lua"))("Blackthornes_TS", ns)
ns.Theme.Fill = function() return Frame("texture") end
ns.Theme.Border = function() end
assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))("Blackthornes_TS", ns)
local Widgets = ns.Widgets

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-56s %-18s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function Left(segment) return segment.points[1][4] end

local function CheckBar(name, bar, words)
    check(name .. ": a pick bar", rawget(bar, "isPickBar"), true)
    local roomy, apart = true, true
    for index, text in ipairs(words) do
        local segment = bar.segments[index]
        if segment.width < #text * CHAR then roomy = false end
        local nextOne = bar.segments[index + 1]
        if nextOne and nextOne:IsShown() and Left(nextOne) < Left(segment) + segment.width then apart = false end
    end
    check(name .. ": each choice fits its words", roomy, true)
    check(name .. ": no choice sits on another", apart, true)
    local total = 2
    for index = 1, #words do total = total + bar.segments[index].width end
    check(name .. ": the bar holds them all", bar.naturalWidth, total)
end

print("")
print("pick bar widths")

local sizes = Widgets.CreatePickDropdown(Frame(), {
    { text = "Small", value = "small" },
    { text = "Medium", value = "medium" },
    { text = "Large", value = "large" },
}, function() end)
CheckBar("Small, Medium, Large", sizes, { "Small", "Medium", "Large" })

local lines = Widgets.CreatePickBar(Frame(), { min = 0, max = 2, value = 1,
    format = function(v) return ({ [0] = "Off", "Shift", "Always" })[v] end })
CheckBar("Off, Shift, Always", lines, { "Off", "Shift", "Always" })

-- Words wider together than a pick bar's room keep the drop-down, as the
-- sister addons do. With every width 0, these too were squeezed into a bar.
local listAt = Widgets.CreatePickDropdown(Frame(), {
    { text = "Cheapest Listing", value = "cheapest" },
    { text = "Average Price", value = "average" },
}, function() end)
check("Cheapest Listing, Average Price keep the drop-down", rawget(listAt, "isPickBar"), nil)

local fromSales = Widgets.CreatePickDropdown(Frame(), {
    { text = "Off", value = 1 }, { text = "Follow Sales", value = 2 },
    { text = "Raise When Sold Out", value = 3 }, { text = "Both", value = 4 },
}, function() end)
check("Stock From Sales keeps the drop-down", rawget(fromSales, "isPickBar"), nil)

local switch = Widgets.CreateSwitch(Frame(), "Show Descriptions")
check("a switch makes room for its words", switch.width >= #"Show Descriptions" * CHAR, true)

print("")
if failed > 0 then error(("%d check(s) failed"):format(failed), 0) end
print(("all %d pick bar width checks passed"):format(passed))
