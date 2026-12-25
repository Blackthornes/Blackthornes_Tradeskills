-- The Sell tab's switches and Hidden button fit inside the drawer, outside WoW.
--
-- A player's report (2026-12-09): on its own, not in the one window, the
-- drawer's Sell tab showed "Hidden (N)" outside the window's left edge.
-- Hide Losses, Overcutting and Crafted Only took the whole width of the line,
-- and Hidden was chained to the left of them with no room left.
--
-- What must hold, in all six languages, with and without hidden items:
--   1. Every switch and the Hidden button sit inside the drawer's edges.
--   2. None of them lie over another.
--   3. The summary line has room for its words and lies over none of them.
--   4. In the one window, wide enough for all of it, they share one line as
--      before.

local saved = { CreateFrame = CreateFrame, UIParent = UIParent, GameTooltip = GameTooltip,
    C_Timer = C_Timer, GetTime = GetTime, GetLocale = GetLocale }

local function noop() end

-- Words are 6 pixels a letter, 11 for a Chinese character, about what the
-- game's small font draws.
local function Measure(text)
    text = tostring(text or "")
    local width = 0
    for char in text:gmatch("[%z\1-\127\192-\255][\128-\191]*") do
        width = width + ((char:byte() or 0) >= 0xE3 and 11 or 6)
    end
    return width
end

local function NewFrame()
    local f = { scripts = {}, shown = true, text = "", height = 0, width = 0, points = {} }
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
    f.SetShown = function(self, v) if v then self:Show() else self:Hide() end end
    f.IsShown = function(self) return self.shown end
    f.IsVisible = function(self) return self.shown end
    f.SetText = function(self, t) self.text = t end
    f.GetText = function(self) return self.text end
    f.SetHeight = function(self, h) self.height = h end
    f.GetHeight = function(self) return self.height end
    f.SetWidth = function(self, w) self.width = w end
    f.GetWidth = function(self) return self.width end
    f.SetSize = function(self, w, h) self.width, self.height = w, h end
    f.GetStringWidth = function(self) return Measure(self.text) end
    f.GetUnboundedStringWidth = function(self) return Measure(self.text) end
    f.GetStringHeight = function() return 12 end
    f.CreateTexture = function() return NewFrame() end
    f.CreateFontString = function() return NewFrame() end
    f.SetMinMaxValues = function(self, a, b) self.minv, self.maxv = a, b end
    f.GetMinMaxValues = function(self) return self.minv or 0, self.maxv or 0 end
    f.SetValue = function(self, v) self.value = v end
    f.GetValue = function(self) return self.value or 0 end
    f.IsMouseOver = function() return false end
    f.SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end
    f.SetAllPoints = function(self, other) self.points = { { "ALL", other } } end
    f.ClearAllPoints = function(self) self.points = {} end
    f.GetNumPoints = function(self) return #self.points end
    return f
end

CreateFrame = function() return NewFrame() end
UIParent = NewFrame()
GameTooltip = NewFrame()
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
GetTime = function() return 1000 end

local function Theme()
    return {
        FONT = "font",
        sizes = { tiny = 10, small = 11, normal = 12, large = 14, title = 16 },
        MeasureText = function(_, text) return Measure(text) end,
        FitText = function(label, texts) label:SetText(texts[1]); return texts[1] end,
        TextWidth = function(label) return Measure(label.text) end,
        Fill = function() return NewFrame() end,
        Unpack = function() return 1, 1, 1, 1 end,
        Border = noop, SetBorderColor = noop, TopSheen = noop, AddGameOutline = noop,
        Halo = noop, SetHalo = noop, HeaderGlow = noop, SetGradientAlpha = noop,
        GlowBand = function() return NewFrame() end,
        AccentStripe = function() return NewFrame() end,
        CreatePanel = function() return NewFrame() end,
        CreateLabel = function() return NewFrame() end,
        CreateDivider = function() return NewFrame() end,
        CreateItemIcon = function() return NewFrame() end,
        SetItemIcon = noop,
        SetMoneyText = function(label, copper) label:SetText(tostring(copper)) end,
        SetRowName = function(label, text) label:SetText(text) end,
        CreateHeading = function() local h = NewFrame(); h.rule = NewFrame(); return h end,
        ProfitColor = function() return 1, 1, 1, 1 end,
    }
end

local hidden = {}

local function NewNamespace()
    local ns = {}
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
    ns.RegisterCommand = noop
    ns.RegisterEvent = noop
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop
    ns.db = {}
    ns.Config = { Get = function(_, k) if k == "postDuration" then return 2 end end, Set = noop }
    ns.Scanner = { isAuctionHouseOpen = true, isScanning = false, IsCommodity = function() return true end }
    ns.Prices = { GetValue = function() return nil end }
    ns.Inventory = { GetCarriedBags = function() return {} end, GetBagCount = function() return 0 end }
    ns.Recipes = { GetAccountWide = function() return {} end }
    ns.Queue = { GetShoppingList = function() return {} end }
    ns.Cost = { FindRecipeForItem = function() return nil end }
    ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem
    ns.Profit = { OVERCUT_HELP = "" }
    ns.Collapse = {
        CONTENT_TOP = -46,
        CreateHeader = function() return NewFrame(), NewFrame() end,
        Attach = noop, Apply = noop,
        IsCollapsed = function() return false end,
        Height = function(_, full) return full end,
    }
    ns.UI = { ApplyWaitLabel = noop, FindAuctionFrame = function() return nil end,
        GetAuctionBar = function()
            local bar = CreateFrame("Frame")
            bar.title = CreateFrame("Frame")
            return bar
        end }
    ns.Titanforged = { Dress = noop }
    ns.Theme = Theme()
    return ns
end

local function Load(ns, path)
    assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns)
end

--------------------------------------------------------------------------------
-- Where a region lands: its points followed back to the drawer's frame, which
-- runs from x 0 to its width and from y 0 down.
--------------------------------------------------------------------------------

local function Box(frame, region, seen)
    if region == nil or region == frame then
        return { l = 0, r = frame.width, t = 0, b = -600 }
    end
    seen = seen or {}
    if seen[region] then error("anchor loop") end
    seen[region] = true
    local l, r, t, b, cx, cy
    for _, p in ipairs(region.points) do
        if p[1] == "ALL" then
            local o = Box(frame, p[2], seen)
            l, r, t, b = o.l, o.r, o.t, o.b
        else
            local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], p[5]
            if type(rel) == "number" or rel == nil then
                rel, relPoint, x, y = nil, point, rel, relPoint
            end
            relPoint = relPoint or point
            x, y = tonumber(x) or 0, tonumber(y) or 0
            local o = Box(frame, rel, seen)
            local ax = relPoint:find("LEFT") and o.l or relPoint:find("RIGHT") and o.r or (o.l + o.r) / 2
            local ay = relPoint:find("TOP") and o.t or relPoint:find("BOTTOM") and o.b or (o.t + o.b) / 2
            ax, ay = ax + x, ay + y
            if point:find("LEFT") then l = ax elseif point:find("RIGHT") then r = ax else cx = ax end
            if point:find("TOP") then t = ay elseif point:find("BOTTOM") then b = ay else cy = ay end
        end
    end
    seen[region] = nil
    local w, h = region.width or 0, region.height or 0
    if not l and not r and cx then l, r = cx - w / 2, cx + w / 2 end
    l = l or (r and r - w) or 0
    r = r or l + w
    if not t and not b and cy then t, b = cy + h / 2, cy - h / 2 end
    t = t or (b and b + h) or 0
    b = b or t - h
    return { l = l, r = r, t = t, b = b }
end

local function Overlap(a, b)
    return a.l < b.r - 0.5 and b.l < a.r - 0.5 and a.b < b.t - 0.5 and b.b < a.t - 0.5
end

local passed, failed = 0, 0

local function check(label, ok, detail)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %s", label, ok and "ok" or ("WRONG " .. (detail or ""))))
end

local function Look(lang, count, inOneWidth)
    local ns = NewNamespace()
    GetLocale = function() return lang end
    Load(ns, "/Locale/Locale.lua")
    if lang ~= "enUS" then Load(ns, "/Locale/" .. lang .. ".lua") end
    Load(ns, "/Core/Util.lua")
    Load(ns, "/Logic/Posting.lua")
    Load(ns, "/UI/Widgets.lua")
    Load(ns, "/UI/HouseKit.lua")
    Load(ns, "/UI/PostPanel.lua")

    hidden = {}
    for i = 1, count do hidden[i] = 5000 + i end
    ns.Posting.GetIgnored = function() return hidden end

    local Panel = ns.PostPanel
    local frame = Panel:Build()
    if inOneWidth then
        local container = NewFrame()
        container.width = inOneWidth
        Panel:IntoOne(container)
        frame.width = inOneWidth
    end
    frame:Show()
    Panel.view = "sell"
    pcall(Panel.Refresh, Panel)
    Panel:SetSummary("12 items ready to sell, worth 4g 50s")

    local where = ("%s, %d hidden%s"):format(lang, count, inOneWidth and ", one window" or "")
    local parts = { { "Hide Losses", Panel.hideLosses }, { "Overcutting", Panel.overcutBox },
        { "Crafted Only", Panel.craftedOnlyBox } }
    if count > 0 then parts[#parts + 1] = { "Hidden", Panel.hiddenButton } end
    check(where .. ": Hidden shows only with hidden items", Panel.hiddenButton:IsShown() == (count > 0))

    local boxes = {}
    for i, part in ipairs(parts) do
        local box = Box(frame, part[2])
        boxes[i] = box
        check(("%s: %s inside the drawer"):format(where, part[1]),
            box.l >= 14 - 0.5 and box.r <= frame.width - 14 + 0.5,
            ("(%d to %d of %d)"):format(box.l, box.r, frame.width))
    end
    local clear = true
    for i = 1, #boxes do
        for j = i + 1, #boxes do
            if Overlap(boxes[i], boxes[j]) then clear = false end
        end
    end
    check(where .. ": no two lie over each other", clear)

    local summary = Box(frame, Panel.summary)
    check(where .. ": the summary has room for words", summary.r - summary.l >= 100,
        ("(%d wide)"):format(summary.r - summary.l))
    local free = true
    for _, box in ipairs(boxes) do if Overlap(summary, box) then free = false end end
    check(where .. ": the summary lies over none of them", free)

    local top = boxes[1].t
    local oneLine = true
    for _, box in ipairs(boxes) do if math.abs(box.t - top) > 3 then oneLine = false end end
    return oneLine
end

print("")
print("The Sell tab's switches and Hidden button")

for _, lang in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    Look(lang, 0)
    Look(lang, 12)
end
check("one window, wide: all on one line as before", Look("enUS", 3, 760))

for key, value in pairs(saved) do _G[key] = value end

print("")
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "Sell row checks failed")
