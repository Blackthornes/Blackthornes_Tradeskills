-- My Crafts on the Profit tab, laid out as the game would and checked for
-- overlap at each Text Size, in every language (UI/Tab_Profit.lua).
--
-- A player's screenshot, 2026-12-18 (glass look, Larger text): the search
-- box's words ran into "Craftable Now:", each switch's knob sat on its own
-- colon, "Hide Camp Crafts:" ran past the window's edge, and words ended in
-- "..." ("Mechanical D..." on Best Right Now, a roll craft's "+24s to ...").
--
-- What must hold, in all six languages at Normal and Larger text, at the
-- window's width and narrower:
--   1. A switch is as wide as its track and its words drawn at the Text
--      Size picked, even when words were measured before the save was read.
--   2. Nothing on the filter row covers anything else, and all of it stays
--      inside the tab. The search box is never narrower than its words. A
--      row too long for one line puts its switches on lines under it, over
--      the list and clear of the craft pane.
--   3. The three cards show their words whole: a value and its note side
--      by side when both fit, else the note under the value. The cards grow
--      to hold them and stay in their room.
--   4. A roll craft's "by roll" and profit range show whole: on one line
--      when they fit, else wrapped, and the row grows to hold them. A row
--      used again for a plain craft goes back to one line.
--   5. "Keep in Stock:" never runs under its box.
--   6. The craft pane's words before a craft is picked stay in the pane.
--   7. SELLS is the price of one, with "x1.5" after it when a craft makes
--      more (players took the whole craft's sale for an old price,
--      2026-12-22). The column is wider only while such a craft is listed.

local function noop() end

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
local GLOBALS = { "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime", "time",
    "CreateColor", "GetLocale", "STANDARD_TEXT_FONT" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

--------------------------------------------------------------------------------
-- A small layout engine: frames keep their anchors and sizes, and Rect works
-- out where they land the way the game does.
--------------------------------------------------------------------------------

-- How wide words draw: Chinese about a full size a character, the rest a
-- little over half. Colour codes take no room; a picture in the words (a
-- coin) is about a size wide.
local function TextWidth(text, size)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local pictures = 0
    text = text:gsub("|T.-|t", function() pictures = pictures + 1 return "" end)
    local width = pictures * size
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        width = width + ((#char >= 3) and size or size * 0.56)
    end
    return width
end

local Rect
local function Frame(kind, parent)
    local frame = { kind = kind or "frame", parent = parent, points = {}, shown = true,
        scripts = {}, size = 11 }
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetShown = function(self, on) self.shown = on and true or false end
    frame.IsShown = function(self) return self.shown end
    frame.IsVisible = function(self) return self.shown end
    frame.SetText = function(self, text) self.text = text end
    frame.GetText = function(self) return self.text end
    frame.SetFont = function(self, _, size) self.size = tonumber(size) or self.size end
    frame.GetFont = function(self) return "font", self.size, "" end
    frame.SetWordWrap = function(self, wrap) self.wrap = wrap and true or false end
    frame.SetJustifyH = function(self, justify) self.justify = justify end
    frame.GetParent = function(self) return self.parent end
    frame.SetPoint = function(self, point, rel, relPoint, x, y)
        if type(rel) == "number" or rel == nil then rel, relPoint, x, y = nil, nil, rel, relPoint end
        if type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
        self.points[point] = { rel = rel or self.parent, relPoint = relPoint or point, x = x or 0, y = y or 0 }
    end
    frame.SetAllPoints = function(self, rel)
        self.points = {}
        self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
        self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
    end
    frame.ClearAllPoints = function(self) self.points = {} end
    frame.GetPoint = function() return nil end
    frame.GetNumPoints = function(self) local n = 0 for _ in pairs(self.points) do n = n + 1 end return n end
    frame.SetWidth = function(self, w) self.width = w end
    frame.SetHeight = function(self, h)
        local old = self.height
        self.height = h
        if old ~= h and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self) end
    end
    frame.SetSize = function(self, w, h) self.width, self.height = w, h end
    frame.GetWidth = function(self) local l, r = Rect(self); return r - l end
    frame.GetHeight = function(self) local _, _, t, b = Rect(self); return t - b end
    frame.GetStringWidth = function(self)
        local w = TextWidth(self.text, self.size)
        -- A label of fixed width reports no more than it draws.
        if self.width and self.width > 0 and w > self.width then return self.width end
        return w
    end
    frame.GetUnboundedStringWidth = function(self) return TextWidth(self.text, self.size) end
    frame.GetStringHeight = function(self)
        local w = TextWidth(self.text, self.size)
        local lines = 1
        if self.wrap and self.width and self.width > 0 and w > self.width then
            lines = math.ceil(w / self.width)
        end
        return lines * (self.size + 2)
    end
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    frame.GetScript = function(self, name) return self.scripts[name] end
    frame.HookScript = function(self, name, fn)
        local old = self.scripts[name]
        self.scripts[name] = function(...) if old then old(...) end fn(...) end
    end
    frame.CreateTexture = function(self) return Frame("texture", self) end
    frame.CreateFontString = function(self) return Frame("text", self) end
    frame.HasFocus = function() return false end
    frame.IsMouseOver = function() return false end
    frame.GetFrameLevel = function() return 1 end
    frame.GetEffectiveScale = function() return 1 end
    -- Any other method does nothing; fields not set are nil.
    return setmetatable(frame, { __index = function(self, key)
        if type(key) ~= "string" or not key:match("^%u") then return nil end
        rawset(self, key, noop)
        return noop
    end })
end

local function X(rect, point)
    if point:find("LEFT") then return rect[1] elseif point:find("RIGHT") then return rect[2] end
    return (rect[1] + rect[2]) / 2
end
local function Y(rect, point)
    if point:find("TOP") then return rect[3] elseif point:find("BOTTOM") then return rect[4] end
    return (rect[3] + rect[4]) / 2
end

-- left, right, top, bottom; up is plus, as in the game. A frame with no
-- anchors sits at 0, 0 with its own size.
function Rect(frame)
    if frame.fixed then return unpack(frame.fixed) end
    local left, right, cx, top, bottom, cy
    for point, a in pairs(frame.points) do
        local rel = { Rect(a.rel) }
        local x, y = X(rel, a.relPoint) + a.x, Y(rel, a.relPoint) + a.y
        if point:find("LEFT") then left = x elseif point:find("RIGHT") then right = x else cx = x end
        if point:find("TOP") then top = y elseif point:find("BOTTOM") then bottom = y else cy = y end
    end
    local w = frame.width
    if (not w or w == 0) and frame.kind == "text" then w = TextWidth(frame.text, frame.size) end
    local h = frame.height
    if (not h or h == 0) and frame.kind == "text" then h = frame:GetStringHeight() end
    w, h = w or 0, h or 0
    if left and not right then right = left + w
    elseif right and not left then left = right - w
    elseif not left then left, right = (cx or 0) - w / 2, (cx or 0) + w / 2 end
    if top and not bottom then bottom = top - h
    elseif bottom and not top then top = bottom + h
    elseif not top then top, bottom = (cy or 0) + h / 2, (cy or 0) - h / 2 end
    return left, right, top, bottom
end

--- Where a label's words draw: as wide as they are, inside the label's own
--- box by its justify, never wider than the box (the game cuts them short).
local function Words(label)
    local l, r, t, b = Rect(label)
    local w = math.min(TextWidth(label.text, label.size), r - l)
    local justify = label.justify or "LEFT"
    if justify == "RIGHT" then l = r - w elseif justify == "CENTER" then l = (l + r - w) / 2 end
    return { l, l + w, t, b }
end

--- Are a label's words cut short ("...")? Wrapped words are whole when
--- their lines fit the height they are given.
local function CutShort(label)
    local full = TextWidth(label.text, label.size)
    local l, r = Rect(label)
    local room = r - l
    if full <= room + 0.5 then return false end
    if not label.wrap then return true end
    local lines = math.ceil(full / room)
    return label:GetStringHeight() < lines * (label.size + 2) - 0.5
end

local function Overlap(a, b)
    return a[1] < b[2] - 0.5 and b[1] < a[2] - 0.5 and a[4] < b[3] - 0.5 and b[4] < a[3] - 0.5
end

--------------------------------------------------------------------------------
-- Checks
--------------------------------------------------------------------------------

local passed, failed = 0, 0
local function check(label, ok, detail)
    if ok then passed = passed + 1 else
        failed = failed + 1
        print("  WRONG  " .. label .. (detail and ("  (" .. detail .. ")") or ""))
    end
end

-- Each language's words, read from its locale file.
local function LocaleWords(code)
    local words = {}
    if code ~= "enUS" then
        local file = assert(io.open(lfs_cwd .. "/Locale/" .. code .. ".lua"))
        for line in file:lines() do
            local key, value = line:match('^L%["(.-)"%]%s*=%s*"(.*)"%s*$')
            if key then words[key] = value:gsub('\\"', '"') end
        end
        file:close()
    end
    return setmetatable(words, { __index = function(_, key) return key end })
end

local function Load(ns, path) assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns) end

--- A fresh game with the addon's Theme, Widgets and Profit tab loaded in one
--- language at one Text Size. Returns ns and what the tab made.
local function Game(code, textSize, beforeSave, glass)
    UIParent = Frame("frame")
    UIParent.fixed = { 0, 2000, 1200, 0 }
    CreateFrame = function(kind, _, parent) return Frame(kind == "EditBox" and "box" or "frame", parent) end
    GameTooltip = Frame()
    C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
    GetTime = function() return 1000 end
    time = function() return 1000000 end
    CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    GetLocale = function() return code end
    STANDARD_TEXT_FONT = "font"

    local words = LocaleWords(code)
    local ns = {}
    ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return words[key] end })
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand, ns.RegisterEvent = noop, noop
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

    local settings = { profitBy = "best", textSize = textSize }
    ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, key, value) settings[key] = value end }

    -- The glass look: only whether it is on, which Theme.Glass reads.
    if glass then ns.GlassLook = { On = function() return true end } end
    Load(ns, "/Core/Util.lua")
    Load(ns, "/UI/Theme.lua")
    local made = { switches = {}, searches = {}, labels = {} }
    local realLabel = ns.Theme.CreateLabel
    ns.Theme.CreateLabel = function(parent, size, ...)
        local label = realLabel(parent, size, ...)
        label.justify = select(2, ...)
        made.labels[#made.labels + 1] = label
        return label
    end
    -- What a file asks before the save is in measures then.
    if beforeSave then beforeSave(ns) end
    ns.db = { characters = {}, settings = settings }

    Load(ns, "/UI/Widgets.lua")
    Load(ns, "/Logic/Profit.lua")

    ns.RECIPE_BOOK = { STATIONS = {}, PROFESSIONS = {}, RECIPES = {}, ITEMS = {} }
    ns.Recipes = { Count = function() return 0 end, GetAll = function() return {} end,
        GetAccountWide = function() return {} end, IsDropped = function() return false end }
    ns.Prices = { Count = function() return 1 end, GetLastScan = function() return 1000000 - 780 end }
    ns.Auctions = { SetLimit = noop, LearnsFromSales = function() return false end }
    ns.ProfitCard = { RangeText = function(low, high, parts)
        local function Signed(c) return "+" .. ns.Util.FormatMoney(c, { parts = parts }) end
        return ns.L.Format(ns.L["%s to %s"], Signed(low), Signed(high))
    end }

    local realSwitch, realSearch = ns.Widgets.CreateSwitch, ns.Widgets.CreateSearchBox
    ns.Widgets.CreateSwitch = function(...)
        local switch = realSwitch(...)
        made.switches[#made.switches + 1] = switch
        return switch
    end
    ns.Widgets.CreateSearchBox = function(...)
        local box = realSearch(...)
        made.searches[#made.searches + 1] = box
        return box
    end
    ns.Widgets.CreateScrollList = function(parent, opts)
        local list = Frame("frame", parent)
        list.opts = opts
        list.SetData = function(self, data) self.data = data end
        made.list = list
        return list
    end
    local tabs = {}
    ns.UI = setmetatable({ RegisterTab = function(_, tab) tabs[tab.key] = tab end },
        { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return noop end end })

    Load(ns, "/UI/Columns.lua")
    Load(ns, "/UI/Tab_Profit.lua")
    made.tab = tabs.profit
    return ns, made
end

--- Every frame made on `parent`'s family that is shown, with its words.
local function ShownText(frames)
    local out = {}
    for _, f in ipairs(frames) do
        if f.shown and (f.text or "") ~= "" then out[#out + 1] = f end
    end
    return out
end

--------------------------------------------------------------------------------
-- 1. Switches as wide as their words at Larger text
--------------------------------------------------------------------------------

print("")
print("switches at Larger text")
do
    -- Words measured before the save was read keep the shared measuring
    -- label at Normal's size (UI/PostPanel.lua does this at load).
    local ns, made = Game("enUS", "larger", function(ns) ns.Theme.MeasureText("small", "Show Maxed:") end)
    made.tab.build(Frame("frame", UIParent))
    check("the tab has switches", #made.switches > 0)
    for _, switch in ipairs(made.switches) do
        local need = TextWidth(switch.label.text, switch.label.size) + ns.Widgets.SWITCH_WIDTH + 6
        check("a switch is as wide as its words and its track: " .. tostring(switch.label.text),
            switch.width >= need, ("%s, needs %s"):format(tostring(switch.width), tostring(need)))
    end
end

--------------------------------------------------------------------------------
-- 2 to 5. The tab laid out
--------------------------------------------------------------------------------

local DETAIL_WIDTH = 300

local function Analyses()
    local rows = {
        { "Delicate Arcanite Converter", 240200, 273300 },
        { "Mechanical Dragonling", 30900, 85000 },
        { "Green Lens", 11400, 40000, true },
        { "Masterwork Target Dummy", 23900, 42400 },
    }
    local out = {}
    for i, r in ipairs(rows) do
        out[i] = { name = r[1], recipeID = 300 + i, outputItemID = 300 + i, priceable = true,
            totalCost = r[2], revenue = r[3], profit = r[3] - r[2], profitPerUnit = r[3] - r[2],
            margin = (r[3] - r[2]) / r[2], isMine = true, age = 780, via = "ah", craftableNow = 1,
            roll = r[4], cost = { reagents = {} } }
    end
    return out
end

local function LayOut(code, textSize, room, glass)
    local ns, made = Game(code, textSize, nil, glass)
    local list = Analyses()
    ns.Profit.BeginRanked = nil
    ns.Profit.Analyse = function(_, recipeID)
        for _, analysis in ipairs(list) do if analysis.recipeID == recipeID then return analysis end end
    end
    ns.Profit.GetRanked = function() return list end
    ns.Profit.RollRange = function(_, analysis)
        if analysis and analysis.roll then return 2400, 15000 end
    end
    local Theme = ns.Theme

    -- The tab inside the window, as wide as the window gives it.
    local container = Frame("frame", UIParent)
    container.fixed = { 0, room + 16, 900, 0 }
    made.tab.build(container)
    made.tab.onShow()
    made.tab.refresh()

    local toolbar = made.switches[1].parent
    if toolbar.scripts.OnSizeChanged then toolbar.scripts.OnSizeChanged(toolbar) end
    return ns, made, Theme, container, toolbar, list
end

print("")
print("My Crafts laid out")
local tried = 0
for _, glass in ipairs({ false, true }) do
for _, code in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    for _, textSize in ipairs({ "normal", "larger" }) do
        for _, room in ipairs({ 1080, 960 }) do
            tried = tried + 1
            local where = ("%s %s %s %d"):format(glass and "glass" or "house", code, textSize, room)
            local ns, made, Theme, container, toolbar, analyses = LayOut(code, textSize, room, glass)
            local L = ns.L

            -- 2. The filter row.
            local tl, tr, tt = Rect(toolbar)
            local parts = {}
            local function Add(name, frame) parts[#parts + 1] = { name, frame } end
            for _, child in ipairs({ "professionDropdown", "methodDropdown", "search" }) do end
            local search = made.searches[1]
            Add("search", search)
            for _, switch in ipairs(made.switches) do
                if switch.parent == toolbar then
                    Add(switch.label.text, switch)
                    -- The knob's track and the words, each where it draws.
                    parts[#parts + 1] = { switch.label.text .. " words", switch.label, true }
                end
            end
            local boxes = {}
            for _, part in ipairs(parts) do
                local frame = part[2]
                local box = part[3] and Words(frame) or { Rect(frame) }
                boxes[#boxes + 1] = { part[1], box, frame }
                check(where .. ": " .. part[1] .. " stays in the tab",
                    box[1] >= tl - 0.5 and box[2] <= tr + 0.5,
                    ("%.0f to %.0f in %.0f to %.0f"):format(box[1], box[2], tl, tr))
            end
            -- Each switch's words and its track side by side.
            for _, switch in ipairs(made.switches) do
                if switch.parent == toolbar then
                    local words = Words(switch.label)
                    local track = { Rect(switch.box) }
                    -- The glass knob reaches a little past the track's end.
                    track[1], track[2] = track[1] - 3, track[2] + 3
                    check(where .. ": " .. switch.label.text .. " clear of its knob",
                        not Overlap(words, track))
                end
            end
            -- No two pieces on the row cover each other.
            for i = 1, #boxes do
                for j = i + 1, #boxes do
                    local a, b = boxes[i], boxes[j]
                    if a[3] ~= b[3] and a[3] ~= b[3].parent and b[3] ~= a[3].parent then
                        check(where .. ": " .. a[1] .. " clear of " .. b[1], not Overlap(a[2], b[2]))
                    end
                end
            end
            -- The search box's words fit inside it.
            local sl, sr = Rect(search)
            local hint = search.hint
            local hl = Rect(hint)
            check(where .. ": the search box holds its words",
                hl + TextWidth(hint.text, hint.size) <= sr - 4,
                ("words end %.0f, box ends %.0f"):format(hl + TextWidth(hint.text, hint.size), sr))
            -- Lines under the first sit over the list, clear of the craft pane.
            local _, _, _, firstBottom = Rect(made.searches[1])
            for _, switch in ipairs(made.switches) do
                if switch.parent == toolbar then
                    local l, r, t = Rect(switch)
                    if t < firstBottom then
                        check(where .. ": " .. switch.label.text .. " under the first line stays over the list",
                            r <= tr - DETAIL_WIDTH - 8 + 0.5)
                    end
                end
            end

            -- 3. The cards: words whole, side by side or one under the
            -- other, inside their card.
            for _, title in ipairs({ L["Best Right Now"], L["Crafts That Pay"], L["Prices Read"] }) do
                local panel
                for _, label in ipairs(made.labels) do
                    if label.text == title and label.parent and rawget(label.parent, "value") then panel = label.parent end
                end
                check(where .. ": the card " .. title .. " is there", panel ~= nil)
                if panel then
                    local box = { Rect(panel) }
                    local shown = {}
                    for _, key in ipairs({ "title", "value", "note" }) do
                        local label = panel[key]
                        if label.shown and (label.text or "") ~= "" then
                            shown[#shown + 1] = label
                            check(where .. ": " .. title .. " " .. key .. " whole", not CutShort(label),
                                tostring(label.text))
                            local words = Words(label)
                            check(where .. ": " .. title .. " " .. key .. " inside its card",
                                words[1] >= box[1] - 0.5 and words[2] <= box[2] + 0.5
                                and words[4] >= box[4] - 0.5 and words[3] <= box[3] + 0.5,
                                ("%.0f %.0f %.0f %.0f in %.0f %.0f %.0f %.0f"):format(
                                    words[1], words[2], words[3], words[4], box[1], box[2], box[3], box[4]))
                        end
                    end
                    for i = 1, #shown do
                        for j = i + 1, #shown do
                            check(where .. ": " .. title .. " words clear of each other",
                                not Overlap(Words(shown[i]), Words(shown[j])))
                        end
                    end
                end
            end

            -- 4. A roll craft's row, then the same row used for a plain one.
            local opts = made.list.opts
            local listLeft, listRight = 8, room + 16 - DETAIL_WIDTH - 16
            local row = Frame("frame", made.list)
            row.fixed = { listLeft, listRight, 20, 0 }
            opts.createRow(row)
            local roll, plain
            for _, a in ipairs(analyses) do
                if a.roll then roll = a elseif not plain then plain = a end
            end
            opts.updateRow(row, roll)
            for _, key in ipairs({ "sells", "profit" }) do
                local cell = row.cells[key]
                check(where .. ": a roll craft's " .. key .. " whole", not CutShort(cell), tostring(cell.text))
                if cell.wrap and TextWidth(cell.text, cell.size) > cell.width then
                    check(where .. ": the row grows to hold the " .. key .. " lines",
                        (rawget(cell, "rowNeed") or 0) >= cell:GetStringHeight() - 0.5)
                elseif TextWidth(cell.text, cell.size) <= cell.width then
                    check(where .. ": a roll craft's " .. key .. " on one line keeps the row's height",
                        rawget(cell, "rowNeed") == nil)
                end
            end
            check(where .. ": by roll clear of the profit",
                not Overlap(Words(row.cells.sells), Words(row.cells.profit)))
            -- A roll craft whose Sells and Profit columns are out of sight
            -- (turned off, or scrolled aside) keeps the row's height.
            opts.updateRow(row, plain)
            row.cells.sells:Hide()
            row.cells.profit:Hide()
            opts.updateRow(row, roll)
            for _, key in ipairs({ "sells", "profit" }) do
                check(where .. ": a hidden " .. key .. " cell keeps the row's height",
                    rawget(row.cells[key], "rowNeed") == nil)
            end
            row.cells.sells:Show()
            row.cells.profit:Show()
            opts.updateRow(row, plain)
            local cell = row.cells.profit
            check(where .. ": a plain craft's profit is one line again",
                cell.size == Theme.sizes.small and not cell.wrap and rawget(cell, "rowNeed") == nil)

            -- 7. A craft that makes 1.5: the price of one, then x1.5.
            local plainWidth = row.cells.sells.width
            local dish = { name = "Dragonbreath Chili", recipeID = 350, outputItemID = 350, priceable = true,
                yield = 1.5, unitRevenue = 98325, totalCost = 111304, revenue = 147488, profit = 28810,
                profitPerUnit = 19207, margin = 0.26, isMine = true, age = 780, via = "ah", craftableNow = 1,
                cost = { reagents = {} } }
            analyses[#analyses + 1] = dish
            made.tab.refresh()
            opts.updateRow(row, dish)
            local sells = row.cells.sells
            local bare = tostring(sells.text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            check(where .. ": SELLS is the price of one, every coin, then x1.5",
                bare == (ns.Util.FormatMoney(98325, { short = true }):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) .. " x1.5",
                bare)
            check(where .. ": and shows whole", not CutShort(sells))
            check(where .. ": clear of the profit", not Overlap(Words(sells), Words(row.cells.profit)))
            check(where .. ": and of the cost", not row.cells.cost.shown
                or not Overlap(Words(sells), Words(row.cells.cost)))
            opts.updateRow(row, plain)
            check(where .. ": a craft that makes one has no x", not tostring(sells.text):find(" x%d"), tostring(sells.text))
            analyses[#analyses] = nil
            made.tab.refresh()
            opts.updateRow(row, plain)
            check(where .. ": with none listed the column is as narrow as before", sells.width == plainWidth,
                ("%s, was %s"):format(tostring(sells.width), tostring(plainWidth)))

            -- 5. Keep in Stock: and its box.
            local limit
            for _, label in ipairs(made.labels) do
                if label.text == L["Keep in Stock:"] then limit = label end
            end
            check(where .. ": Keep in Stock: is there", limit ~= nil)
            if limit then
                local detail = limit.parent
                local box = rawget(detail, "limitBox")
                check(where .. ": Keep in Stock: clear of its box", box and not Overlap(Words(limit), { Rect(box) }))
                local _, dr = Rect(detail)
                local _, br = Rect(rawget(detail, "limitClear") or box)
                check(where .. ": the box stays in the craft pane", br <= dr + 0.5)

                -- 6. The pane's words before a craft is picked.
                local empty = rawget(detail, "empty")
                local el, er = Rect(empty)
                local dl = Rect(detail)
                check(where .. ": the empty pane's words stay in the pane", el >= dl - 0.5 and er <= dr + 0.5,
                    ("%.0f..%.0f in %.0f..%.0f"):format(el, er, dl, dr))
                check(where .. ": the empty pane's words wrap, never cut",
                    empty.wrap or TextWidth(empty.text, empty.size) <= er - el + 0.5)
            end
        end
    end
end
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(string.format("%d passed, %d failed (%d layouts)", passed, failed, tried))
if failed > 0 then error(failed .. " check(s) failed") end
