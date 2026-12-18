-- The auction house drawer (UI/PostPanel.lua), laid out as the game would
-- and checked at each Text Size, in every language.
--
-- A player's screenshot, 2026-12-18 (glass look, Larger text): the header's
-- words ended in "...", item names were cut ("[Cindercl...") or wrapped onto
-- four lines, the price boxes ran over the names, and the Sell line's counts
-- crowded the switches above them. The drawer's widths and row lines were
-- worked out when the file loaded, before the save said which Text Size to
-- draw at, so they were Normal's at every size.
--
-- What must hold, in all six languages at Normal and Larger text:
--   1. Words are measured at the Text Size in use, even after the shared
--      measuring label was made before the save was read.
--   2. A row's price box sits under its name, never over it, and inside the
--      row, for a name on one line and a name wrapped onto two. A name whole
--      on one line at the smaller size stays one line tall.
--   3. The drawer grows with the words, so the names keep their room at
--      Larger text; the List button holds each of its words; List Next
--      holds its words.
--   4. The Sell line's switches stay inside the drawer and apart, and the
--      counts beside or under them show whole, clear of the switches.
--   5. The drawer's files never measure with the label made before the
--      save was read.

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
-- little over half. Colour codes take no room; a picture is about a size.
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
    frame.SetText = function(self, text) self.text = text end
    frame.GetText = function(self) return self.text end
    frame.SetFont = function(self, _, size) self.size = tonumber(size) or self.size end
    frame.GetFont = function(self) return "font", self.size, "" end
    frame.SetWordWrap = function(self, wrap) self.wrap = wrap and true or false end
    frame.SetJustifyH = function(self, justify) self.justify = justify end
    frame.GetParent = function(self) return self.parent end
    frame.SetParent = function(self, parent) self.parent = parent end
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
    frame.SetWidth = function(self, w) self.width = w end
    frame.SetHeight = function(self, h) self.height = h end
    frame.SetSize = function(self, w, h) self.width, self.height = w, h end
    frame.GetWidth = function(self) local l, r = Rect(self); return r - l end
    frame.GetHeight = function(self) local _, _, t, b = Rect(self); return t - b end
    frame.Room = function(self)
        local l, r = Rect(self)
        return r - l
    end
    frame.GetStringWidth = function(self)
        local w = TextWidth(self.text, self.size)
        if self.width and self.width > 0 and w > self.width then return self.width end
        return w
    end
    frame.GetUnboundedStringWidth = function(self) return TextWidth(self.text, self.size) end
    frame.GetStringHeight = function(self)
        local w = TextWidth(self.text, self.size)
        local room = self:Room()
        local lines = 1
        if self.wrap and room > 0 and w > room then lines = math.ceil(w / room) end
        return lines * (self.size + 2)
    end
    frame.GetNumLines = function(self) return math.floor(self:GetStringHeight() / (self.size + 2) + 0.5) end
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    frame.GetScript = function(self, name) return self.scripts[name] end
    frame.HookScript = noop
    frame.CreateTexture = function(self) return Frame("texture", self) end
    frame.CreateFontString = function(self) return Frame("text", self) end
    frame.HasFocus = function() return false end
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

-- left, right, top, bottom; up is plus, as in the game. One edge and the
-- other axis's side point: the edge and the frame's own size win.
function Rect(frame)
    if frame.fixed then return unpack(frame.fixed) end
    local left, right, cx, top, bottom, cy
    for point, a in pairs(frame.points) do
        local rel = { Rect(a.rel) }
        local x, y = X(rel, a.relPoint) + a.x, Y(rel, a.relPoint) + a.y
        if point:find("LEFT") then left = x elseif point:find("RIGHT") then right = x
        elseif point == "TOP" or point == "BOTTOM" or point == "CENTER" then cx = x end
        if point:find("TOP") then top = y elseif point:find("BOTTOM") then bottom = y
        elseif point == "LEFT" or point == "RIGHT" or point == "CENTER" then cy = y end
    end
    local w = frame.width
    if (not w or w == 0) and frame.kind == "text" and not (left and right) then w = TextWidth(frame.text, frame.size) end
    local h = frame.height
    w = w or 0
    if left and not right then right = left + w
    elseif right and not left then left = right - w
    elseif not left then left, right = (cx or 0) - w / 2, (cx or 0) + w / 2 end
    if (not h or h == 0) and frame.kind == "text" then
        local lines, room = 1, right - left
        local full = TextWidth(frame.text, frame.size)
        if frame.wrap and room > 0 and full > room then lines = math.ceil(full / room) end
        h = lines * (frame.size + 2)
    end
    h = h or 0
    if top and not bottom then bottom = top - h
    elseif bottom and not top then top = bottom + h
    elseif not top then top, bottom = (cy or 0) + h / 2, (cy or 0) - h / 2 end
    return left, right, top, bottom
end

--- Where a label's words draw: as wide as they are (never wider than the
--- label), as many lines as they wrap to, placed in the label's box by its
--- justify; a label set to the middle has its lines in the box's middle.
local function Words(label)
    local l, r, t, b = Rect(label)
    local full = TextWidth(label.text, label.size)
    local room = r - l
    local lines = 1
    if label.wrap and room > 0 and full > room then lines = math.ceil(full / room) end
    local w = math.min(full, room)
    local h = lines * (label.size + 2)
    if label.justifyV == "MIDDLE" then t = (t + b + h) / 2 end
    return { l, l + w, t, t - h }
end

--- Are a label's words cut short ("...")? Wrapped words are whole when
--- their lines fit the height they are given.
local function CutShort(label)
    local full = TextWidth(label.text, label.size)
    local l, r, t, b = Rect(label)
    local room = r - l
    if full <= room + 0.5 then return false end
    if not label.wrap then return true end
    return (t - b) < math.ceil(full / room) * (label.size + 2) - 0.5
end

local function Overlap(a, b)
    return a[1] < b[2] - 0.5 and b[1] < a[2] - 0.5 and a[4] < b[3] - 0.5 and b[4] < a[3] - 0.5
end

local function Grow(box, dx, dy) return { box[1] - dx, box[2] + dx, box[3] + dy, box[4] - dy } end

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
    return setmetatable(words, { __index = function(_, key) return (key:gsub("##.*$", "")) end })
end

local function Load(ns, path) assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns) end

--- A fresh game with Theme and the drawer loaded in one language, the files
--- loaded before the save says which Text Size to draw at (as in the game),
--- then the save read and the drawer built. Returns ns and the drawer.
local function Game(code, textSize)
    UIParent = Frame("frame")
    UIParent.fixed = { 0, 2000, 1200, 0 }
    CreateFrame = function(_, _, parent) return Frame("frame", parent) end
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
    local settings = { textSize = textSize }
    ns.Config = { Get = function(_, key) return settings[key] end, Set = function(_, key, value) settings[key] = value end }

    Load(ns, "/Core/Util.lua")
    Load(ns, "/UI/Theme.lua")

    -- Buttons and boxes as wide as they are asked to be.
    ns.Widgets = setmetatable({
        CreateButton = function(parent, text, _, opts)
            local button = Frame("frame", parent)
            button.text = text
            button.width, button.height = (opts and opts.width) or 60, (opts and opts.height) or 22
            return button
        end,
        CreateNumberBox = function(parent, opts)
            local box = Frame("frame", parent)
            box.width, box.height = (opts and opts.width) or 40, (opts and opts.height) or 18
            box.editBox = Frame("frame", box)
            return box
        end,
    }, { __index = function() return function() return Frame() end end })

    -- What another file asks at load is measured before the save is in.
    ns.Theme.MeasureText("small", "List")
    ns.Theme.MeasureText("tiny", "Deposit")

    Load(ns, "/UI/PostPanel.lua")

    -- The save is read; the drawer is built.
    ns.db = { characters = {}, settings = settings }
    if ns.PostPanel._LayMetrics then ns.PostPanel._LayMetrics() end
    return ns, ns.PostPanel
end

local CODES = { "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }
local SIZES = { "normal", "larger" }

--------------------------------------------------------------------------------
-- 1. Words measured at the Text Size in use
--------------------------------------------------------------------------------

print("")
print("words measured at the Text Size in use")
do
    local ns = Game("enUS", "larger")
    local small = ns.Theme.sizes.small
    check("Larger text draws the small size bigger", small > ns.Theme.BASE_SIZES.small)
    local measure = ns.Theme.MeasureNow
    check("there is a way to measure at the size in use", type(measure) == "function")
    if type(measure) == "function" then
        local word = "Ready to Sell: 999"
        local width = measure("small", word)
        check("words are measured at Larger, not at Normal",
            width and math.abs(width - TextWidth(word, small)) <= 1,
            ("%s, drawn %s"):format(tostring(width), tostring(TextWidth(word, small))))
    end
end

-- A name too long for its room at the small size but whole at the smaller
-- one stays on one line, and its row keeps its height: made two lines tall,
-- the one line sat in their middle, half a line below the row's other words.
do
    local ns = Game("deDE", "larger")
    local Theme = ns.Theme
    local text = "[Cindercloth Gloves]"
    local label = Theme.CreateLabel(UIParent, "small", "text")
    label:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
    label:SetWidth(math.ceil(TextWidth(text, Theme.sizes.tiny)) + 2)
    check("the name is too long for its room at the small size",
        TextWidth(text, Theme.sizes.small) > label.width)
    Theme.SetRowName(label, text)
    check("a name whole at the smaller size stays one line", not label.wrap and label.size == Theme.sizes.tiny,
        ("wrap %s, size %s"):format(tostring(label.wrap), tostring(label.size)))
    check("and its row keeps its height", rawget(label, "rowNeed") == nil, tostring(rawget(label, "rowNeed")))
    check("and it shows whole", not CutShort(label))
end

--------------------------------------------------------------------------------
-- 2 and 3. The rows and the drawer's width
--------------------------------------------------------------------------------

print("")
print("rows and widths")
local room = {}
for _, code in ipairs(CODES) do
    room[code] = {}
    for _, size in ipairs(SIZES) do
        local where = code .. " " .. size
        local ns, PostPanel = Game(code, size)
        local L, Theme = ns.L, ns.Theme
        local metrics = PostPanel._Metrics and PostPanel._Metrics()
        check(where .. ": the drawer's numbers can be read", metrics ~= nil)
        local panelWidth = (metrics and metrics.panelWidth) or PostPanel._PANEL_WIDTH or 372
        local rowHeight = (metrics and metrics.rowHeight) or PostPanel.ROW_HEIGHT or 32

        -- A row as the list makes it: the drawer's width less its edges, the
        -- list's inset and the scrollbar.
        for _, name in ipairs({ "[Arcane Salvager]", "[Praetorian Girdle of the Sorcerer]" }) do
            local row = Frame("frame", UIParent)
            row:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
            row.width = panelWidth - 2 * 11 - 30
            row.height = rowHeight
            PostPanel._CreateRow(row)
            Theme.SetRowName(row.name, name)
            local need = row.name.rowNeed
            PostPanel._PlaceDetail(row, need)
            row.detail:SetText("1 @ 2g 09s 80c")
            row.height = math.max(rowHeight, (row.name.rowNeed or 0) + 4)
            local field = row.detail:GetParent()
            local nameBox, fieldBox = Words(row.name), { Rect(field) }
            local _, _, rowTop, rowBottom = Rect(row)
            check(where .. ": the price box sits under the name " .. name,
                not Overlap(nameBox, fieldBox),
                ("name ends %.1f down, box starts %.1f down"):format(rowTop - nameBox[4], rowTop - fieldBox[3]))
            check(where .. ": the price box stays inside its row " .. name,
                fieldBox[4] >= rowBottom - 0.5,
                ("box ends %.1f down, row %.1f"):format(rowTop - fieldBox[4], rowTop - rowBottom))
            check(where .. ": the name is whole " .. name, not CutShort(row.name))
        end

        if metrics then
            room[code][size] = metrics.panelWidth - metrics.textInset
            for _, word in ipairs({ L["List"], L["Check Price"], L["Sell Anyway"], L["wait"], L["Checking"],
                    L["Listing##row"], L["Listed##row"], L["List It"] }) do
                check(where .. ": the List button holds " .. word,
                    TextWidth(word, Theme.sizes.small) + 8 <= metrics.postWidth,
                    ("%s for %.1f"):format(metrics.postWidth, TextWidth(word, Theme.sizes.small)))
            end
        end
        if PostPanel.ListNextWidth then
            local word = L.Format(L["List Next (%d left)"], 999)
            check(where .. ": List Next holds its words",
                PostPanel.ListNextWidth(word) >= TextWidth(word, Theme.sizes.small) + 16)
        else
            check(where .. ": List Next is as wide as its words", false)
        end
    end
    local normal, larger = room[code].normal, room[code].larger
    if normal and larger then
        check(code .. ": the names keep their room at Larger text", larger >= normal * 13 / 11 - 1,
            ("%.1f at Larger, %.1f at Normal"):format(larger, normal))
    end
end

--------------------------------------------------------------------------------
-- 4. The Sell line
--------------------------------------------------------------------------------

print("")
print("the Sell line")
for _, code in ipairs(CODES) do
    for _, size in ipairs(SIZES) do
        local where = code .. " " .. size
        local ns, PostPanel = Game(code, size)
        local L, Theme = ns.L, ns.Theme
        local metrics = PostPanel._Metrics and PostPanel._Metrics()
        local width = (metrics and metrics.panelWidth) or PostPanel._PANEL_WIDTH or 372

        local frame = Frame("frame", UIParent)
        frame.fixed = { 0, width, 1000, 200 }
        -- A switch as drawn in the glass look: its track and words, and the
        -- knob four thirds of the track's 18.
        local function Switch(text)
            local switch = Frame("frame", frame)
            switch.width = 36 + 6 + math.ceil(TextWidth(text, Theme.sizes.small)) + 2
            switch.height = 24
            switch.text = text
            return switch
        end
        local hidden = Frame("frame", frame)
        hidden.width = math.ceil(TextWidth(L.Format(L["Hidden (%d)"], 120), Theme.sizes.small)) + 20
        hidden.height = 22
        local tabs = Frame("frame", frame)
        tabs:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -69)
        tabs.width, tabs.height = width - 28, 28

        local summary = Theme.CreateLabel(frame, "tiny", "muted")
        summary:SetWordWrap(true)
        summary.SetJustifyV = function(self, how) self.justifyV = how end
        local pair = "|cff999999%s|r |cffffffff%d|r"
        summary:SetText(pair:format(L["Kept for Other Addons:"], 11) .. "   " .. pair:format(L["Not for Now:"], 1))

        local panel = setmetatable({
            frame = frame, view = "sell", switch = tabs, summary = summary,
            hideLosses = Switch(L["Hide Losses:"]), overcutBox = Switch(L["Overcutting:"]),
            craftedOnlyBox = Switch(L["Crafted Only:"]), hiddenButton = hidden,
            empty = Frame("text", frame), waitStrip = Frame("frame", frame),
        }, { __index = PostPanel })
        panel:LaySellRow(120)

        local parts = { panel.hideLosses, panel.overcutBox, panel.craftedOnlyBox, hidden }
        for i, part in ipairs(parts) do
            local box = { Rect(part) }
            check(where .. ": inside the drawer: " .. tostring(part.text or "Hidden"),
                box[1] >= 14 - 0.5 and box[2] <= width - 14 + 0.5,
                ("%.1f to %.1f of %d"):format(box[1], box[2], width))
            for j = i + 1, #parts do
                check(where .. ": apart: " .. tostring(part.text or "Hidden") .. " and " .. tostring(parts[j].text or "Hidden"),
                    not Overlap(box, { Rect(parts[j]) }))
            end
        end
        local words = Words(summary)
        check(where .. ": the counts show whole", not CutShort(summary))
        for _, part in ipairs(parts) do
            check(where .. ": the counts stay clear of " .. tostring(part.text or "Hidden"),
                not Overlap(Grow(words, 8, 6), { Rect(part) }))
        end
    end
end

-- Butler's wait strip coming or going changes how wide the drawer needs to
-- be, so the drawer is fitted again then, not one refresh later.
do
    local ns, PostPanel = Game("deDE", "larger")
    local fitted = 0
    local panel = setmetatable({
        view = "sell", waitingLines = { {} }, frame = Frame("frame", UIParent),
        waitStrip = Frame("frame", UIParent), waitCount = Frame("text", UIParent),
        showWaitingBox = Frame("frame", UIParent), summary = Frame("text", UIParent),
        ShowWaiting = function() return true end,
        FitWidth = function() fitted = fitted + 1 end,
    }, { __index = PostPanel })
    panel:UpdateWaitStrip()
    check("the drawer is fitted again when the wait strip shows", panel.waitShown and fitted == 1, tostring(fitted))
    panel:UpdateWaitStrip()
    check("and not again while nothing changed", fitted == 1, tostring(fitted))
    panel.waitingLines = {}
    panel:UpdateWaitStrip()
    check("and again when it goes", not panel.waitShown and fitted == 2, tostring(fitted))
end

--------------------------------------------------------------------------------
-- 5. The drawer's files measure at the size in use
--------------------------------------------------------------------------------

-- Theme.MeasureText keeps one label for each size, made the first time it
-- is asked, often before the save is read: at Larger text it goes on
-- measuring Normal's words. Every measure in the drawer and its tabs asks
-- Theme.MeasureNow first.
print("")
print("the drawer's files measure at the size in use")
for _, path in ipairs({ "/UI/PostPanel.lua", "/UI/SnipeView.lua", "/UI/AuctionsView.lua",
        "/UI/FavorsView.lua", "/UI/ShoppingListsView.lua", "/UI/SaleTotal.lua", "/UI/Main.lua" }) do
    local file = assert(io.open(lfs_cwd .. path))
    local number, stale = 0, {}
    for line in file:lines() do
        number = number + 1
        local code = line:gsub("%-%-.*$", "")
        if code:find("Theme.MeasureText", 1, true)
            and not code:find("Theme.MeasureNow or Theme.MeasureText", 1, true)
            and not code:find("if Theme.MeasureText then", 1, true)
            and not code:find("(Theme.MeasureText and ", 1, true) then
            stale[#stale + 1] = tostring(number)
        end
    end
    file:close()
    check(path .. " measures at the size in use", #stale == 0, "lines " .. table.concat(stale, ", "))
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print(("\n%d check(s) passed, %d wrong\n"):format(passed, failed))
if failed > 0 then error(("%d check(s) wrong"):format(failed)) end
