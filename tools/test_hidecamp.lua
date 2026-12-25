-- Hide Camp Crafts on the Profit tab (a player's ask, 2026-12-09; the owner
-- said build it with the switch on the filter row and Per Day moved up to
-- the window's top bar).
--
--   1. Off by default: every craft shows, camp crafts too.
--   2. On: a craft that needs a camp station (Book.STATIONS) leaves the
--      ranking, so the rows, the count and Crafts That Pay lose it. A craft
--      made at a town's Anvil or Cooking Fire is never in that table.
--   3. My Crafts has the switch on its filter row in Per Day's old spot;
--      Per Day is no longer on that row, and its top bar switch still
--      keeps profitShowsPerHour.
--   4. The filter row gives the search box up first when a longer language
--      needs the room.
--   5. Recipes to Learn on the Profit tab follows the same switch.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
local GLOBALS = { "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

-- Frames whose methods do nothing unless named here; fields read as nil.
local function NewFrame(kind)
    local f = { kind = kind, scripts = {}, shown = true, text = "", points = {} }

    setmetatable(f, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })

    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    f.GetScript = function(self, n) return self.scripts[n] end
    f.HookScript = function(self, n, fn)
        local old = self.scripts[n]
        self.scripts[n] = function(...) if old then old(...) end fn(...) end
    end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.SetShown = function(self, v) self.shown = v and true or false end
    f.IsShown = function(self) return self.shown end
    f.IsVisible = function(self) return self.shown end
    f.SetText = function(self, t) self.text = t end
    f.GetText = function(self) return self.text end
    f.SetTextColor = function(self, color) self.color = color end
    f.SetWordWrap = function(self, wrap) self.wrap = wrap end
    f.GetStringWidth = function(self) return #tostring(self.text or "") * 6 end
    f.CreateTexture = function() return NewFrame() end
    f.CreateFontString = function() return NewFrame() end
    -- Each anchor point remembers where it was last put.
    f.SetPoint = function(self, point, ...) self.points[point] = { ... } end
    f.ClearAllPoints = function(self) self.points = {} end
    f.GetParent = function() return NewFrame() end
    f.HasFocus = function() return false end
    return f
end

CreateFrame = function(kind) return NewFrame(kind) end
UIParent = NewFrame()
GameTooltip = NewFrame()
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
GetTime = function() return 1000 end

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-14s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
local said = {}
ns.Print = function(text) said[#said + 1] = text end
ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop

-- Every label, with the frame it was made on; the detail pane is the one
-- panel made as a "window".
local labels, detail = {}, nil
ns.Theme = setmetatable({
    Hex = function() return "ffffffff" end,
    FONT = "font",
    sizes = { tiny = 10, small = 11, normal = 12, large = 14, title = 16 },
    CreateLabel = function(parent)
        local label = NewFrame("FontString")
        label.parent = parent
        labels[#labels + 1] = label
        return label
    end,
    CreatePanel = function(_, background)
        local panel = NewFrame("Frame")
        if background == "window" then detail = panel end
        return panel
    end,
    Unpack = function() return 1, 1, 1, 1 end,
    ProfitColor = function(value) return (value or 0) >= 0 and "profit" or "loss" end,
    CreateHeading = function() local h = NewFrame(); h.rule = NewFrame(); return h end,
    -- Dropdown faces set their words through FitText; nothing is measured.
    FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
    TextWidth = function() return nil end,
}, { __index = function(_, k)
    if type(k) == "string" and k:match("^%u") then return function() return NewFrame() end end
end })

local settings = { profitBy = "best" }
ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, key, value) settings[key] = value end }
ns.Util = {
    GetItemQualityColor = noop,
    FormatMoney = function(copper) return tostring(copper or 0) end,
    FormatAge = function() return "1h" end,
    GetItemLabel = function(itemID) return "item" .. tostring(itemID) end,
    HasFunction = function() return false end,
}

assert(loadfile(lfs_cwd .. "/UI/Widgets.lua"))("Blackthornes_TS", ns)
-- The real Profit module, for MaxCrafts; the list and the analyses are
-- this test's own.
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)


-- The real ranking, with this test's own analyses.
local STATIONS = { [202] = 2248 }      -- 202 needs a Loom; 201 and 203 don't
ns.RECIPE_BOOK = { STATIONS = STATIONS, PROFESSIONS = {}, RECIPES = {}, ITEMS = {} }
local recipes = {
    [201] = { recipeID = 201, name = "Linen Bag" },
    [202] = { recipeID = 202, name = "Bolt of Woven Linen" },
    [203] = { recipeID = 203, name = "Heavy Linen Bandage" },
}
ns.Recipes = { Count = function() return 3 end, GetAll = function() return recipes end,
    GetAccountWide = function() return recipes end, IsDropped = function() return false end }
ns.Profit.Analyse = function(_, recipeID)
    return { recipeID = recipeID, name = recipes[recipeID].name, outputItemID = recipeID, priceable = true,
        totalCost = 90, revenue = 700, unitRevenue = 700, cut = 35, profit = 575, margin = 0.8,
        craftableNow = 10, cost = { reagents = {} }, stock = 0, posted = 0, onHand = 0, inMail = 0,
        queuedElsewhere = 0, postLimit = 5, postRoom = 5, roomInCrafts = 5, atPostLimit = false,
        priceBasis = "market", depositKnown = true, deposit = 6 }
end
settings.minProfit, settings.minMarginPercent = 0, 0

local function Names(list)
    local names = {}
    for _, analysis in ipairs(list or {}) do names[#names + 1] = analysis.recipeID end
    table.sort(names)
    return table.concat(names, ",")
end

print("")
print("the ranking")
check("a Loom craft needs a camp", ns.Profit.NeedsCamp(202), true)
check("a plain craft does not", ns.Profit.NeedsCamp(201), false)
check("starts off", ns.Profit.HidesCamp(), false)
check("off: every craft is ranked", Names(ns.Profit:GetRanked({})), "201,202,203")
check("on: the camp craft leaves", Names(ns.Profit:GetRanked({ hideCamp = true })), "201,203")

-- The Profit tab, drawn on stand-in frames.
local switches, searches, list = {}, {}, nil
local realSwitch, realSearch = ns.Widgets.CreateSwitch, ns.Widgets.CreateSearchBox
ns.Widgets.CreateSwitch = function(parent, text, onToggle, initial)
    local switch = realSwitch(parent, text, onToggle, initial)
    switch.parentFrame = parent
    switches[text] = switch
    return switch
end
ns.Widgets.CreateSearchBox = function(...)
    local box = realSearch(...)
    searches[#searches + 1] = box
    return box
end
ns.Widgets.CreateScrollList = function(_, opts)
    list = NewFrame()
    list.opts = opts
    list.SetData = function(self, data) self.data = data end
    return list
end
local tabs = {}
ns.UI = setmetatable({ RegisterTab = function(_, tab) tabs[tab.key] = tab end },
    { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return noop end end })
ns.Prices = { Count = function() return 1 end }
ns.Auctions = { SetLimit = noop }
ns.db = { characters = {} }

-- What the tab asks the ranking for, then the real ranking.
local asked
local realRanked = ns.Profit.GetRanked
ns.Profit.GetRanked = function(self, opts)
    asked = opts
    return realRanked(self, opts)
end

assert(loadfile(lfs_cwd .. "/UI/Columns.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/Tab_Profit.lua"))("Blackthornes_TS", ns)
tabs.profit.build(NewFrame())
tabs.profit.onShow()
tabs.profit.refresh()

print("")
print("My Crafts")
local camp = switches["Hide Camp Crafts:"]
check("the switch is on the filter row", camp ~= nil and camp.parentFrame == switches["Show Maxed:"].parentFrame, true)
check("in Per Day's old spot, after Show Maxed", camp and camp.points.LEFT and camp.points.LEFT[1] == switches["Show Maxed:"], true)
check("Per Day is off the filter row", switches["Per Day:"] == nil, true)
check("the switch starts off", camp.checked, false)
check("off: every craft is listed", Names(list.data), "201,202,203")
camp.scripts.OnClick(camp)
check("on: saved for the account", settings.profitHideCamp, true)
check("the ranking is asked to hide them", asked and asked.hideCamp, true)
check("on: the camp craft leaves the list", Names(list.data), "201,203")
camp.scripts.OnClick(camp)
check("off again: it comes back", Names(list.data), "201,202,203")

print("")
print("Per Day in the top bar")
ns.ProfitTab.SetPerDay(true)
check("still keeps profitShowsPerHour", settings.profitShowsPerHour, true)
ns.ProfitTab.SetPerDay(false)
check("and turns it off", settings.profitShowsPerHour, false)

print("")
print("the filter row in a longer language")
local toolbar = camp.parentFrame
local search = searches[1]
local room = 2000
toolbar.GetWidth = function() return room end
local width
search.SetWidth = function(_, w) width = w end
toolbar.scripts.OnSizeChanged()
check("wide: the search keeps its width", width, ns.Widgets.SEARCH_WIDTH)
local need = 150 + 8 + 170 + 8 + ns.Widgets.SEARCH_WIDTH
for _, part in ipairs({ switches["Craftable Now:"], switches["Show Unpriced:"], switches["All Characters:"],
    switches["Show Maxed:"], camp }) do
    need = need + 12 + (part:GetWidth() or 0)
end
room = need - 40
toolbar.scripts.OnSizeChanged()
check("40 short: the search gives up 40", width, ns.Widgets.SEARCH_WIDTH - 40)

print("")
print("Recipes to Learn")
local ok, err = pcall(function()
    assert(loadfile(lfs_cwd .. "/UI/RecipeBookView.lua"))("Blackthornes_TS", ns)
end)
check("Recipes to Learn loads", ok, true)
if not ok then print(err) end
if ok then
    local rows = { { recipeID = 201 }, { recipeID = 202 }, { recipeID = 203, record = { station = 2249 } } }
    settings.profitHideCamp = false
    check("off: every recipe stays", Names(ns.RecipeBookView.WithoutCamp(rows)), "201,202,203")
    settings.profitHideCamp = true
    check("on: recipes needing a camp station leave", Names(ns.RecipeBookView.WithoutCamp(rows)), "201")
    settings.profitHideCamp = nil
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then error(failed .. " check(s) failed") end
