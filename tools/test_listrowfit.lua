-- An item row in the Shopping lists window, laid out as the game would and
-- checked for overlap, in every language (UI/ShoppingListsView.lua).
--
-- The owner's screenshot, 2026-12-08: on a list of your own, the red "0/1"
-- and the green "Got all you need" sat on the Most I'll Pay boxes, and the
-- copper box's "c" ran under the amount box.
--
-- What must hold, at the window's own width, for each language:
--   1. Nothing on an item row covers anything else: name, count, amount box,
--      Search, x, Most I'll Pay: and its three boxes with their g, s and c.
--   2. Everything stays inside the row.
--   3. A "Got all you need" too long to sit beside the name shows as a count,
--      and the words lead the name's hover instead.
--   4. The Add Item: and List Name: rows fit too, with room left to type
--      (Russian and German run long).

local function noop() end

-- A small layout engine: frames keep their anchors and sizes, and Rect works
-- out where they land the way the game does.
local Rect
local function Frame(kind, fields)
    local frame = fields or {}
    frame.kind = kind or "frame"
    frame.points = {}
    frame.shown = frame.shown ~= false
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetShown = function(self, on) self.shown = on and true or false end
    frame.IsShown = function(self) return self.shown end
    frame.SetText = function(self, text) self.text = text end
    frame.GetText = function(self) return self.text end
    frame.SetPoint = function(self, point, rel, relPoint, x, y)
        if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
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
    frame.scripts = {}
    frame.SetScript = function(self, name, fn) self.scripts[name] = fn end
    frame.HasFocus = function() return false end
    -- Any other method does nothing; fields not set are nil.
    return setmetatable(frame, { __index = function(self, key)
        if type(key) ~= "string" or not key:match("^%u") then return nil end
        rawset(self, key, noop)
        return noop
    end })
end

-- How wide text draws: Chinese about a full size a character, the rest a
-- little over half. Colour codes take no room.
local SIZES = { small = 11, tiny = 10 }
local function TextWidth(text, size)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local width = 0
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        width = width + ((#char >= 3) and size or size * 0.56)
    end
    return width
end

local function X(rect, point)
    if point:find("LEFT") then return rect[1] elseif point:find("RIGHT") then return rect[2] end
    return (rect[1] + rect[2]) / 2
end
local function Y(rect, point)
    if point:find("TOP") then return rect[3] elseif point:find("BOTTOM") then return rect[4] end
    return (rect[3] + rect[4]) / 2
end

-- left, right, top, bottom; up is plus, as in the game.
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
    if not w and frame.kind == "text" then w = TextWidth(frame.text, frame.size) end
    local h = frame.height or (frame.kind == "text" and frame.size + 2) or 0
    w = w or 0
    if left and not right then right = left + w
    elseif right and not left then left = right - w
    elseif not left then left, right = (cx or 0) - w / 2, (cx or 0) + w / 2 end
    if top and not bottom then bottom = top - h
    elseif bottom and not top then top = bottom + h
    elseif not top then top, bottom = (cy or 0) + h / 2, (cy or 0) - h / 2 end
    -- A text laid out by both ends draws no wider than its text.
    if frame.kind == "text" and frame.width == nil then
        local tw = TextWidth(frame.text, frame.size)
        if right - left > tw then right = left + tw end
    end
    return left, right, top, bottom
end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Debug, ns.Warn, ns.Print = noop, noop, noop
ns.COLORS = { accent = "ffc8a44d", muted = "ff7a8089", profit = "ff4fd18b" }

GetTime = function() return 100 end
GameTooltip = Frame()
CreateFrame = function(_, _, parent) return Frame("frame", { parent = parent }) end

local functions = {}
ns.Util = {
    HasFunction = function(path) return functions[path] == true end,
    GetItemLabel = function(id) return "[item " .. id .. "]" end,
    FormatMoney = function(c) return tostring(c) .. "c" end,
    SplitMoney = function(c) return math.floor(c / 10000), math.floor(c / 100) % 100, c % 100 end,
    Sentences = function(...) return table.concat({ ... }, ". ") end,
}
local names = {}
ns.Util.GetItemName = function(id) return names[id] or ("Item " .. id) end
ns.Util.GetItemQualityColor = function() return 1, 1, 1 end

local function Label(parent, size)
    return Frame("text", { parent = parent, size = SIZES[size] or 11 })
end
ns.Theme = {
    FONT = "font", sizes = SIZES,
    CreateLabel = Label,
    CreatePanel = function(parent) return Frame("frame", { parent = parent }) end,
    CreateItemIcon = function(parent, size) return Frame("frame", { parent = parent, width = size, height = size }) end,
    SetItemIcon = noop,
    Unpack = function() return 1, 1, 1, 1 end,
    TextWidth = function(label) return TextWidth(label.text, label.size) end,
    MeasureText = function(size, text) return math.ceil(TextWidth(text, SIZES[size] or 11)) end,
}
-- Theme.FitText as the game has it.
local themeChunk = assert(io.open(lfs_cwd .. "/UI/Theme.lua")):read("*a")
local fitSource = themeChunk:match("(function Theme%.FitText.-\nend)\n")
assert(fitSource, "Theme.FitText not found")
assert(loadstring("local Theme = ...; " .. fitSource))(ns.Theme)

ns.Widgets = {
    CreateButton = function(parent, text, onClick, opts)
        opts = opts or {}
        return Frame("button", { parent = parent, text = text, click = onClick,
            width = opts.width or 60, height = opts.height or 20 })
    end,
    CreateNumberBox = function(parent, opts)
        opts = opts or {}
        local box = Frame("box", { parent = parent, width = opts.width or 40, height = opts.height or 20 })
        box.editBox = Frame()
        box.SetValue = function(self, v) self.value = v end
        box.GetValue = function(self) return self.value end
        return box
    end,
    CreateScrollList = function(_, opts)
        local list = Frame("frame", { opts = opts, rows = {} })
        list.SetData = function(self, data) self.data = data end
        return list
    end,
    ShowItemTooltip = noop,
}

local LINEN, WOOL = 2589, 2592
names[LINEN], names[WOOL] = "Linen Cloth", "Wool Cloth"
local owned = { [WOOL] = 1 }
ns.Inventory = { GetOwnedCount = function(_, id) return owned[id] or 0 end }
ns.Prices = { GetValue = function() return 30 end }
ns.Vendor = { GetUnitPrice = noop, IsLimited = noop, KeepsInStock = function() return false end }
ns.Queue = { GetShoppingList = function() return {} end }
ns.Scanner = { isAuctionHouseOpen = true }
ns.UI = { SearchAuctionHouse = noop }
ns.db = {}

-- Each language's words, read from its locale file.
local function Words(code)
    local words = {}
    if code ~= "enUS" then
        local file = assert(io.open(lfs_cwd .. "/Locale/" .. code .. ".lua"))
        for line in file:lines() do
            local key, value = line:match('^L%["(.-)"%]%s*=%s*"(.*)"%s*$')
            if key then words[key] = value end
        end
        file:close()
    end
    return setmetatable(words, { __index = function(_, key) return key end })
end

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

print("\nshopping list rows fit")

-- The row's width in the Lists window: 400 wide, 14 in at each side.
local ROW_WIDTH = 400 - 28

local function Parts(row)
    local parts = {
        { "name", row.name }, { "count", row.count }, { "amount box", row.want },
        { "Search", row.itemSearch }, { "x", row.remove }, { "Most I'll Pay:", row.payLabel },
    }
    for i, box in ipairs(row.maxPay.boxes) do parts[#parts + 1] = { "money box " .. i, box } end
    -- The g, s and c each box has: the labels on the pay line after the first.
    for _, child in ipairs(row.payMarks or {}) do parts[#parts + 1] = { "coin mark", child } end
    local shown = {}
    for _, part in ipairs(parts) do
        local frame = part[2]
        local visible = frame.shown and (not frame.parent or frame.parent == row or frame.parent.shown)
        if visible and (frame.kind ~= "text" or (frame.text or "") ~= "") then shown[#shown + 1] = part end
    end
    return shown
end

local function Overlaps(a, b)
    local al, ar, at, ab = Rect(a)
    local bl, br, bt, bb = Rect(b)
    return al < br - 0.5 and bl < ar - 0.5 and ab < bt - 0.5 and bb < at - 0.5
end

for _, code in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    local L = Words(code)
    ns.L = setmetatable({ Format = string.format }, { __index = function(_, key) return L[key] end })
    for _, name in ipairs({ "ShoppingLists", "ShoppingListsView", "PriceEditor" }) do ns[name] = nil end
    assert(loadfile(lfs_cwd .. "/Logic/ShoppingLists.lua"))("Blackthornes_TS", ns)
    assert(loadfile(lfs_cwd .. "/UI/PriceEditor.lua"))("Blackthornes_TS", ns)
    -- The coin marks are labels on the pay line: note them as they are made.
    local marks = {}
    local plainLabel = ns.Theme.CreateLabel
    ns.Theme.CreateLabel = function(parent, size, ...)
        local label = plainLabel(parent, size, ...)
        marks[#marks + 1] = label
        return label
    end
    assert(loadfile(lfs_cwd .. "/UI/ShoppingListsView.lua"))("Blackthornes_TS", ns)
    local Lists, View = ns.ShoppingLists, ns.ShoppingListsView
    ns.db = {}
    Lists:Make("Cloth")
    Lists:Add(1, LINEN, 1)
    Lists:Add(1, WOOL, 1)
    View:Build(Frame(), Frame(), Frame(), {})
    View:SetShown(true)
    View.open = 1
    View:Refresh(true)

    for _, itemID in ipairs({ LINEN, WOOL }) do
        local entry
        for _, e in ipairs(View.list.data) do
            if e.kind == "item" and e.itemID == itemID then entry = e end
        end
        assert(entry, "item row for " .. itemID)
        local row = Frame("frame", { fixed = { 0, ROW_WIDTH, 0, -40 }, tools = {} })
        marks = {}
        View.list.opts.createRow(row)
        row.payMarks = {}
        for _, label in ipairs(marks) do
            if label.parent == row.payHolder and label ~= row.payLabel and label ~= rawget(row, "payRule") then
                row.payMarks[#row.payMarks + 1] = label
            end
        end
        View.list.opts.updateRow(row, entry)
        local what = ("%s, %s"):format(code, names[itemID])

        local parts = Parts(row)
        local clash
        for i = 1, #parts do
            for j = i + 1, #parts do
                if Overlaps(parts[i][2], parts[j][2]) then
                    clash = clash or (parts[i][1] .. " covers " .. parts[j][1])
                end
            end
        end
        check(what .. ": nothing covers anything else" .. (clash and (" (" .. clash .. ")") or ""), clash == nil)

        local outside
        for _, part in ipairs(parts) do
            local l, r, t, b = Rect(part[2])
            if l < -0.5 or r > ROW_WIDTH + 0.5 or t > 0.5 or b < -40.5 then outside = outside or part[1] end
        end
        check(what .. ": everything stays in the row" .. (outside and (" (" .. outside .. ")") or ""), outside == nil)

        if itemID == WOOL then
            local words = L["Got all you need"]
            local fits = row.count.text == words
            check(what .. ": all got shows the words or a count, and the words are never lost",
                fits or (row.count.text == "1/1" and tostring(rawget(row, "nameNote")):find(words, 1, true)))
        end
    end

    -- 4. The Add Item: and List Name: rows: label, box and buttons side by
    -- side, inside the row, and the box still wide enough to type in.
    -- At the Lists window's width, and the auction house drawer's (372 wide,
    -- 14 in at each side, less a scroll bar), where the box may be narrower.
    local function Fits(what, parts, box, width, least)
        local clash, outside
        for i = 1, #parts do
            local l, r, t, b = Rect(parts[i][2])
            if l < -0.5 or r > width + 0.5 or t > 0.5 or b < -30.5 then outside = outside or parts[i][1] end
            for j = i + 1, #parts do
                if Overlaps(parts[i][2], parts[j][2]) then
                    clash = clash or (parts[i][1] .. " covers " .. parts[j][1])
                end
            end
        end
        check(what .. ": nothing covers anything else" .. (clash and (" (" .. clash .. ")") or ""), clash == nil)
        check(what .. ": everything stays in the row" .. (outside and (" (" .. outside .. ")") or ""), outside == nil)
        local l, r = Rect(box)
        check(what .. ": the box has room to type in (" .. math.floor(r - l) .. ")", r - l >= least)
    end
    for _, size in ipairs({ { ROW_WIDTH, 60, "window" }, { 372 - 28 - 10, 45, "drawer" } }) do
        local width, least, where = size[1], size[2], size[3]
        local addRow = Frame("frame", { fixed = { 0, width, 0, -30 } })
        View:Attach("add", addRow)
        Fits(("%s, %s, Add Item:"):format(code, where), { { "label", View.addLabel }, { "box", View.addBox },
            { "Add", View.addButton } }, View.addBox, width, least)
        for _, mode in ipairs({ "new", "rename", "paste" }) do
            local nameRow = Frame("frame", { fixed = { 0, width, 0, -30 } })
            View.mode, View.modeKey = mode, 1
            View:Attach("name", nameRow)
            View:LayName()
            local parts = { { "box", View.nameBox }, { "Cancel", View.cancel }, { "Make List", View.make } }
            if View.nameLabel.shown then table.insert(parts, 1, { "label", View.nameLabel }) end
            Fits(("%s, %s, List Name: (%s)"):format(code, where, mode), parts, View.nameBox, width, least)
        end
    end
    View.mode = nil
    ns.Theme.CreateLabel = plainLabel
end

print(("\n%d check(s) passed\n"):format(checks))
