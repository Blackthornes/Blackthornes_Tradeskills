-- The one Settings window (UI/OneSettings.lua, 2026-12-04) with
-- Tradeskills joined: its rows on the All Addons pages Tooltips, Sounds and
-- Sharing write the saved keys they always have, and every row of the old
-- pages has a place on the new ones. The fake game is test_uifit.lua's.

_G.BlackthornesOneSettings = nil
_G.BlackthornesWindow = nil
--      keeps the place. "now" for an age under a minute.
--  10. Characters: each side under its heading, the side playing first;
--      two professions and how many more, the tooltip lists them all; a
--      click opens the best crafts, leaving out a dropped profession's.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
local GLOBALS = { "CreateFrame", "UIParent", "CreateColor", "GameTooltip", "Minimap", "GetTime",
    "time", "C_Timer", "UISpecialFrames", "tinsert" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

--- The words a label draws, without colour codes.
local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

--- Characters, not bytes: the dot between professions is two bytes.
local function Length(text)
    return #(Plain(text):gsub("[\128-\191]", ""))
end

-- Frames, textures and font strings in one. Words are half their font size
-- wide per character. GetStringWidth stops at a fixed-width label's width,
-- as a retail client's can; GetUnboundedStringWidth measures all of it.
local function Region(parent, frameType)
    local level = type(parent) == "table" and rawget(parent, "frameLevel") or 0
    local region = { frameType = frameType, parent = parent, shown = true, alpha = 1,
        width = 0, height = 0, points = {}, scripts = {}, events = {}, children = {},
        textures = {}, strings = {}, fontSize = 12, wrap = false, frameLevel = level + 1 }

    region.Show = function(self)
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    region.Hide = function(self)
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
        -- As the game does: a box hidden, or inside something hidden, lets
        -- go of the keyboard, and that runs its OnEditFocusLost.
        if was then
            local function Drop(frame)
                if rawget(frame, "focus") then frame:ClearFocus() end
                for _, child in ipairs(rawget(frame, "children") or {}) do Drop(child) end
            end
            Drop(self)
        end
    end
    region.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
    region.IsShown = function(self) return self.shown end
    region.IsVisible = function(self) return self.shown end
    region.SetAlpha = function(self, a) self.alpha = a end
    region.GetAlpha = function(self) return self.alpha end
    region.SetWidth = function(self, w) self.width = w end
    region.SetHeight = function(self, h) self.height = h end
    region.GetWidth = function(self) return self.width end
    region.GetHeight = function(self) return self.height end
    region.SetSize = function(self, w, h) self.width, self.height = w, h end
    region.SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a or 1 } end
    region.SetGradient = function(self, orientation, from, to) self.gradient = { orientation, from, to } end
    region.SetTexture = function(self, path) self.texture = path end
    region.SetTextColor = function(self, r, g, b, a) self.textColor = { r, g, b, a } end
    region.SetFont = function(self, _, size) self.fontSize = size end
    region.SetText = function(self, text) self.text = text end
    region.GetText = function(self) return self.text end
    region.SetWordWrap = function(self, on) self.wrap = on and true or false end
    region.GetUnboundedStringWidth = function(self) return Length(self.text) * self.fontSize / 2 end
    region.GetStringWidth = function(self)
        local width = self:GetUnboundedStringWidth()
        if self.width > 0 and width > self.width then return self.width end
        return width
    end
    region.GetStringHeight = function(self)
        local width = self:GetUnboundedStringWidth()
        if width == 0 then return 0 end
        local lines = (self.wrap and self.width > 0) and math.ceil(width / self.width) or 1
        return lines * (self.fontSize + 2)
    end
    region.SetScript = function(self, name, fn) self.scripts[name] = fn end
    region.GetScript = function(self, name) return self.scripts[name] end
    region.HookScript = function(self, name, fn)
        local old = self.scripts[name]
        self.scripts[name] = function(...)
            if old then old(...) end
            fn(...)
        end
    end

    -- As the game does: the short forms fill in the parent and the same
    -- point, and setting a point the region already has moves that one.
    region.SetPoint = function(self, point, a, b, c, d)
        local relativeTo, relativePoint, x, y
        if a == nil or type(a) == "number" then
            relativeTo, relativePoint, x, y = self.parent, point, a or 0, b or 0
        elseif type(b) == "string" then
            relativeTo, relativePoint, x, y = a, b, c or 0, d or 0
        else
            relativeTo, relativePoint, x, y = a, point, b or 0, c or 0
        end

        local anchor = { point, relativeTo, relativePoint, x, y }
        for index, existing in ipairs(self.points) do
            if existing[1] == point then
                self.points[index] = anchor
                return
            end
        end
        self.points[#self.points + 1] = anchor
    end
    region.ClearAllPoints = function(self) self.points = {} end
    region.GetNumPoints = function(self) return #self.points end
    region.GetPoint = function(self, index)
        local p = self.points[index or 1]
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end

    region.IsMouseOver = function(self) return self.mouseOver == true end
    region.RegisterEvent = function(self, event) self.events[event] = true end
    region.UnregisterEvent = function(self, event) self.events[event] = nil end
    region.CreateTexture = function(self)
        local texture = Region(self, "Texture")
        self.textures[#self.textures + 1] = texture
        return texture
    end
    region.CreateFontString = function(self)
        local label = Region(self, "FontString")
        self.strings[#self.strings + 1] = label
        return label
    end
    region.GetParent = function(self) return self.parent end
    region.GetFrameLevel = function(self) return self.frameLevel end
    region.SetFrameLevel = function(self, value) self.frameLevel = value end
    region.GetEffectiveScale = function() return 1 end
    region.GetTop = function(self) return rawget(self, "top") end
    region.GetBottom = function(self) return rawget(self, "bottom") end
    region.GetChildren = function(self) return unpack(self.children) end

    -- Sliders: a value kept inside its range, and a change reported.
    region.GetMinMaxValues = function(self) return self.min or 0, self.max or 0 end
    region.SetMinMaxValues = function(self, lo, hi)
        self.min, self.max = lo, hi
        if self.value then self:SetValue(self.value) end
    end
    region.GetValue = function(self) return self.value or 0 end
    region.SetValue = function(self, v)
        if type(self.min) == "number" and v < self.min then v = self.min end
        if type(self.max) == "number" and v > self.max then v = self.max end
        local changed = v ~= self.value
        self.value = v
        if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end
    region.SetThumbTexture = function(self, thumb) self.thumb = thumb end

    -- Scroll frames.
    region.GetVerticalScroll = function(self) return self.verticalScroll or 0 end
    region.SetVerticalScroll = function(self, value) self.verticalScroll = value end
    region.GetVerticalScrollRange = function(self) return self.scrollRange or 0 end

    -- Edit boxes keep the keyboard the game's way: only SetFocus and
    -- ClearFocus change it, and losing it runs OnEditFocusLost.
    region.SetFocus = function(self) self.focus = true end
    region.HasFocus = function(self) return self.focus == true end
    region.ClearFocus = function(self)
        if not self.focus then return end
        self.focus = false
        if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end

    -- Any other method does nothing. Fields read as nil, as on a real frame.
    return setmetatable(region, { __index = function(_, key)
        if type(key) == "string" and key:match("^%u") then return noop end
    end })
end

CreateFrame = function(frameType, _, parent)
    local frame = Region(parent, frameType)
    if type(parent) == "table" and rawget(parent, "children") then
        parent.children[#parent.children + 1] = frame
    end
    return frame
end
UIParent = Region()
UIParent.top = 768
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end

GameTooltip = Region()
GameTooltip.shown = false
GameTooltip.lines = {}
GameTooltip.SetOwner = function(self, owner) self.owner, self.lines = owner, {} end
GameTooltip.IsOwned = function(self, frame) return self.owner == frame end
GameTooltip.SetText = function(self, text) self.text, self.lines = text, { text } end
GameTooltip.AddLine = function(self, text) self.lines[#self.lines + 1] = text end
GameTooltip.AddDoubleLine = function(self, left, right) self.lines[#self.lines + 1] = left .. " " .. right end
GameTooltip.NumLines = function(self) return #self.lines end
GameTooltip.Show = function(self) self.shown = true end
GameTooltip.Hide = function(self) self.shown, self.owner = false, nil end

Minimap = Region()
Minimap.width = 140

local NOW = 1000000
local clock = 5000
time = function() return NOW end
GetTime = function() return clock end
C_Timer = { After = noop, NewTicker = function() return { Cancel = noop } end }
UISpecialFrames = {}
tinsert = table.insert

--------------------------------------------------------------------------------
-- The addon around the files under test
--------------------------------------------------------------------------------

local settings = {}
local records = {}
local lastScan, capped, scanStatus
local characters = {}
local analysed = {}
local calls = {}

local function Count(name) calls[name] = (calls[name] or 0) + 1 end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = ns[name] or {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

ns.db = { global = {}, characters = {}, prices = {}, postLimits = {} }
ns.Config = {
    DEFAULTS = { settings = { undercutCopper = 1, postPanelCollapsed = false, craftPaneCollapsed = false,
        textSize = "normal", windowEffects = "full", goldTrackerX = 0, disenchanterName = "" } },
    Get = function(_, key) return settings[key] end,
    Set = function(_, key, value) settings[key] = value end,
    GetRealmKey = function() return "Forever" end,
    GetLoadDiagnostics = function() return { globalType = "table" } end,
    IsFirstRun = function() return false end,
}

ns.Prices = {
    GetTable = function() return records end,
    Get = function(_, itemID) return records[itemID] end,
    GetAge = function(_, itemID)
        local record = records[itemID]
        return record and record.seen and (NOW - record.seen)
    end,
    GetSalesPerDay = function() return nil end,
    IsStale = function() return false end,
    Count = function()
        local count = 0
        for _ in pairs(records) do count = count + 1 end
        return count
    end,
    GetLastScan = function() return lastScan, capped end,
    GetConfidence = function() return 1, nil end,
    HoldsLowest = function() return true end,
    Prune = function() return 0 end,
}

-- One recipe made from every priced item, so "Only what I craft with" keeps
-- them all.
local everyItem = {}
for index = 1, 40 do everyItem[index] = { itemID = 1000 + index } end

ns.Recipes = {
    GetAll = function() return { { reagents = everyItem } } end,
    Count = function() return 0 end,
    GetCharacters = function() return characters end,
    IsDropped = function(_, recipe, key) return key == "A" and recipe.skillLineID == 197 end,
    ForgetCharacter = noop,
}

ns.Profit = {
    Analyse = function(_, recipeID)
        analysed[#analysed + 1] = recipeID
        return { priceable = true, profit = 4123, name = "Craft " .. recipeID, craftableNow = 1,
            recipeID = recipeID }
    end,
}

ns.VersionLabel = function() return "v0.42.0" end
ns.Scanner = {
    isAuctionHouseOpen = false,
    GetScanStatus = function() return scanStatus end,
    CanFullScan = function() return true end,
    GetSnapshotCooldown = function() return nil end,
}
ns.Auctions = { GetAge = function() return nil end }
ns.Inventory = { GetBankAge = function() return nil end }
ns.Queue = { RebuildDependencies = function() Count("rebuild") end, Notify = function() Count("notify") end }
ns.RecipeValue = { Refresh = function() Count("recipeValue") end }
ns.SisterNote = { IsOn = function() return true end, SetOn = noop }
ns.Transfer = {
    Export = function() return "CODE" end,
    Describe = function() return 1, 2, 3 end,
    Import = function() return true, "imported" end,
}

local function Load(path)
    assert(loadfile(lfs_cwd .. path))("Blackthornes_TS", ns)
end

Load("/Core/Util.lua")
Load("/UI/TooltipShift.lua")
Load("/UI/Theme.lua")
Load("/UI/Widgets.lua")
Load("/UI/HouseKit.lua")
Load("/UI/SharedChoices.lua")
Load("/UI/Columns.lua")
Load("/UI/Collapse.lua")
Load("/UI/PriceGraph.lua")
Load("/UI/Main.lua")
Load("/UI/Tab_Prices.lua")
Load("/UI/Tab_Characters.lua")
Load("/UI/SharedWindow.lua")
Load("/UI/OneSettings.lua")
Load("/UI/SettingsOnePages.lua")
Load("/UI/Tab_Settings.lua")

local passed, failed = 0, 0
local function check(label, ok, detail)
    if ok then passed = passed + 1 else failed = failed + 1 end
    if not ok then print("  WRONG: " .. label .. "  " .. tostring(detail)) end
end

local One = ns.OneSettings
check("Tradeskills joined", One and One.hub.entries.tradeskills ~= nil)
local Window = One.Window
One:Open()
check("it opens on All Addons", Window.addon == "all")

local function Labels(page)
    local list = {}
    for _, row in ipairs(Window:Content("all", page).kit.rows) do list[#list + 1] = row.label end
    return list
end
local function Has(list, label)
    for _, each in ipairs(list) do if each == label then return true end end
    return false
end
local function Control(page, label, nth)
    local seen = 0
    for _, row in ipairs(Window:Content("all", page).kit.rows) do
        if row.label == label then
            seen = seen + 1
            if seen == (nth or 1) then return row.frame.control, row.frame end
        end
    end
end

local tips = Labels("tooltips")
for _, label in ipairs({ "All Lines:", "Value:", "Sales Details:", "Price Trend:", "Recipe Value:", "Enchant Costs:",
        "Disenchant Results:", "Crate Costs:", "Bought For:", "Used In Recipes:", "Worth More As:",
        "Craft Cost and Profit:", "Enchant Window:" }) do
    check("Tooltips has " .. label, Has(tips, label), table.concat(tips, ","))
end
local sounds = Labels("sounds")
check("Mute All Sounds is first", sounds[1] == "Mute All Sounds:", sounds[1])
for _, label in ipairs({ "An Auction Sells:", "A Scan Finishes:", "Mail Report:", "Crafting Finishes:", "Queue Done Sound:",
        "Bags Are Full:", "Disenchant Finds:", "Cheaper on an Alt:", "Farmer Goal Set:", "Goblin Gold:",
        "Best Week of Sales:" }) do
    check("Sounds has " .. label, Has(sounds, label), table.concat(sounds, ","))
end
local sharing = Labels("sharing")
for _, label in ipairs({ "Your Other Account:", "Share Recipes:", "Share Bags, Bank and Mail:", "Share Gold:",
        "Share Auctions:", "Share Craft Queue:", "Share Sales:", "Share Shopping Lists:", "Sync Now:",
        "Guild Prices:", "Guild Crafters:", "Realm Prices:", "New Prices in Chat:" }) do
    check("Sharing has " .. label, Has(sharing, label), table.concat(sharing, ","))
end
local panels = Labels("panels")
check("Panels has Tradeskills Settings", Has(panels, "Tradeskills Settings:"), table.concat(panels, ","))

-- Nothing lost: the old pages' rows, by their words, each have a place.
local page = assert(io.open(lfs_cwd .. "/UI/Tab_Settings.lua")):read("*a")
local moved = {
    ["Value on Tooltips:"] = "Value:", ["Price Trend on Tooltips:"] = "Price Trend:",
    ["Recipe Value on Tooltips:"] = "Recipe Value:", ["Enchant Costs on Tooltips:"] = "Enchant Costs:",
    ["Disenchant Results on Tooltips:"] = "Disenchant Results:", ["Bought For on Tooltips:"] = "Bought For:",
    ["Worth More As on Tooltips:"] = "Worth More As:", ["Value in Profession Window:"] = "Value:",
    ["Chat Notice:"] = "New Prices in Chat:", ["Guild Status:"] = true,
}
local everyNew = {}
for _, list in ipairs({ tips, sounds, sharing }) do for _, label in ipairs(list) do everyNew[label] = true end end
local first = page:find("CreateSection%(pages.tooltips, 1")
local stop = page:find("CreateSection%(pages.tooltips, 2, L%[\"SHOWN IN THE GAME\"%]")
local function Walk(from, to, what, only)
    local chunk = page:sub(from, to)
    for name, label in chunk:gmatch("CreateRow%(pages%.(%a+), %d, L%[\"(.-)\"%]") do
      if not only or name == only then
        local goes = moved[label]
        local ok = goes == true or (type(goes) == "string" and everyNew[goes]) or everyNew[label]
        check("the old " .. what .. " row " .. label .. " has a place", ok)
      end
    end
end
Walk(first, stop, "tooltips")
local soundFrom = page:find("CreateSection%(pages.sounds, 1")
Walk(soundFrom, page:find("CreateSection%(pages.sharing, 1"), "sounds", "sounds")
for label in page:sub(soundFrom):gmatch("SoundRow%(\"%a+\", L%[\"(.-)\"%]") do
    check("the old sound row " .. label .. " has a place", everyNew[label])
end
Walk(page:find("CreateSection%(pages.sharing, 1"), page:find("CreateSection%(pages.pricing, 2"), "sharing", "sharing")
for label in page:gmatch("ShareRow%(\"%a+\", L%[\"(.-)\"%]") do
    check("the old share row " .. label .. " has a place", everyNew[label])
end

-- Rows write the keys they always have.
Window:ShowPage("all", "sounds")
local scan = Control("sounds", "A Scan Finishes:")
local before = ns.Config:Get("scanSounds") ~= false
scan:GetScript("OnClick")(scan)
check("A Scan Finishes writes scanSounds", (ns.Config:Get("scanSounds") ~= false) == not before)
local sale = Control("sounds", "An Auction Sells:")
sale.choose("off")
check("An Auction Sells Off writes saleAlarm", ns.Config:Get("saleAlarm") == false)

Window:ShowPage("all", "tooltips")
local all = Control("tooltips", "All Lines:")
all.choose(ns.TooltipShift.OFF)
check("All Lines Off turns every line off", ns.Config:Get("tooltipTrend") == false
    and ns.Config:Get("showValueOnItemTooltips") == false)
all.choose(ns.TooltipShift.ALWAYS)
check("All Lines Always turns them on", ns.Config:Get("tooltipTrend") ~= false
    and ns.Config:Get("showRecipeValueOnTooltips") ~= false)

Window:ShowPage("all", "sharing")
local notice = Control("sharing", "New Prices in Chat:")
notice:GetScript("OnClick")(notice)
check("New Prices in Chat writes sharedChatNotice", ns.Config:Get("sharedChatNotice") == true)

-- The gear opens the one Settings window.
Window:Hide()
ns.UI:OpenAllAddons()
check("the gear opens the one Settings window", One:IsShown() and Window.addon == "all")


-- Step 3: Tradeskills' own pages. A page is built inside a pcall, so a
-- page that stops part way would only show as missing rows.
local TS_PAGES = { "pricing", "queue", "mail", "auction", "chat", "data", "panels" }
local function TSRows(pageKey)
    local list = {}
    for _, row in ipairs(Window:Content("tradeskills", pageKey).kit.rows) do list[#list + 1] = row.label end
    return list
end
local function TSControl(pageKey, label, nth)
    local seen = 0
    for _, row in ipairs(Window:Content("tradeskills", pageKey).kit.rows) do
        if row.label == label then
            seen = seen + 1
            if seen == (nth or 1) then return row.frame.control, row.frame end
        end
    end
end
local entryPages = One.hub.entries.tradeskills.pages or {}
check("Tradeskills lists its seven pages", #entryPages == 7, #entryPages)
for index, key in ipairs(TS_PAGES) do
    check("page " .. index .. " is " .. key, entryPages[index] and entryPages[index].key == key)
end
local last = {
    pricing = "TSM Sold a Day:", queue = "Show:", mail = "Use Merchant's Favor:",
    auction = "Learn From Searches:", chat = "Crafts in Chat:", data = "Prices:", panels = "Hidden Columns:",
}
local onPage = {}
for _, key in ipairs(TS_PAGES) do
    Window:ShowPage("tradeskills", key)
    local rows = TSRows(key)
    check("the " .. key .. " page builds to its last row", rows[#rows] == last[key], tostring(rows[#rows]))
    for _, label in ipairs(rows) do onPage[key .. ":" .. label] = true end
end

-- Nothing lost: every row of the old pages, by its words, has a place.
local oldPage = { pricing = "pricing", queue = "queue", mail = "mail", auction = "auction",
    data = "data", windows = "panels" }
local tsMoved = {
    ["Overcutting:"] = "pricing:Post Under the Big Stack:", ["Ignore Deposit:"] = "pricing:Leave Out Deposit:",
    ["Use That Markup:"] = "pricing:Markup With No Rivals:", ["Charge for Own Materials:"] = "pricing:Count Materials You Have:",
    ["Use Merchant's Favor:"] = "mail:Use Merchant's Favor:", ["Sell at a Loss:"] = "pricing:Below What It Cost:",
    ["Never Below What I Paid:"] = "pricing:Below What It Cost:", ["Craft First:"] = "pricing:Craft Instead of Selling:",
    ["Gold an Hour:"] = "pricing:Buy or Make:", ["TSM Prices:"] = "pricing:Other Price Addons:",
    ["Auctionator Prices:"] = "pricing:Other Price Addons:", ["Price Order:"] = "pricing:Other Price Addons:",
    ["Keep Kept Items Out of Crafts:"] = "queue:Don't Craft With Kept Items:", ["Queue Mail:"] = "mail:Mail for Alts:",
    ["Pick One for Me:"] = "mail:Disenchanter:", ["Bag Slots Kept Free:"] = "mail:Free Slots to Keep:",
    ["Sell Marked Items:"] = "mail:Sell Button at Vendors:", ["Sample Mail Report:"] = "mail:See a Sample:",
    ["Disenchant Next Button:"] = "queue:Disenchant Next Button:",
    ["AH for Vendor Items:"] = "auction:Vendor Items at Auction:", ["Vendor Price For:"] = "auction:Sell to a Vendor:",
    ["Warn When Price Is Higher:"] = "auction:Price Warning At:", ["Fast Listing:"] = "auction:Before Each Listing:",
    ["Ask Before Listing:"] = "auction:Before Each Listing:", ["Bypass Disallowed Postings:"] = "auction:List Held Items Anyway:",
    ["Mouse Wheel:"] = "auction:Mouse Wheel on Sell:", ["Wheel Buys:"] = "auction:Mouse Wheel on Snipe:",
    ["Mail Report:"] = "mail:Mail Report:", ["Hide Sale Messages:"] = "mail:Hide Sale Messages:",
    ["Minimum Profit:"] = "pricing:Minimum Profit:", ["Minimum Margin:"] = "pricing:Minimum Margin:",
    ["Prices Go Stale After:"] = "pricing:Prices Go Stale After:", ["Show:"] = "queue:Show:",
    ["Remove Old Prices:"] = "data:Remove Old Prices:", ["Saved Data:"] = "data:Saved Data:",
    ["Keep Price History For:"] = "data:Keep Price History For:",
    ["Scan Speed:"] = "auction:Scan Speed:", ["Auto Scan:"] = "auction:Auto Scan:",
    ["Potential Sale Total:"] = "auction:Potential Sale Total:", ["Learn From Searches:"] = "auction:Learn From Searches:",
    ["Window Size:"] = "all", ["Transparent:"] = "panels:See-Through:",
    ["Use TomTom:"] = "all", ["Guide Me:"] = "all", ["Use Teleports:"] = "all", ["Walk Around Danger:"] = "all",
    ["Trail on Minimap:"] = "all", ["Lead Me to My Body:"] = "all", ["Arrow Size:"] = "all",
    ["Upgrade Arrows:"] = "panels:Upgrade Arrows:", ["Profession Cooldowns:"] = "chat:Cooldowns in Chat:",
    ["Trade Requests:"] = "chat:Trade Requests in Chat:", ["Disenchant Results:"] = "chat:Disenchants in Chat:",
    ["Keep Salvager Results Apart:"] = "data:Salvager Results Apart:",
    ["Plain Disenchant Results:"] = "data:Old Disenchants:", ["Craft Messages:"] = "chat:Crafts in Chat:",
}
local function Placed(page, label)
    local goes = tsMoved[label]
    if goes == "all" then return true end
    if goes then return onPage[goes] == true end
    return onPage[page .. ":" .. label] == true
end
local oldCount = 0
for name, label in page:gmatch("CreateRow%(pages%.(%a+), %d, L%[\"(.-)\"%]") do
    if oldPage[name] then
        oldCount = oldCount + 1
        check("the old " .. name .. " row " .. label .. " has a place", Placed(oldPage[name], label))
    end
end
check("the old pages had their rows", oldCount > 60, oldCount)
local shown = page:sub(page:find("CreateSection%(pages.tooltips, 2, L%[\"SHOWN IN THE GAME\"%]"),
    page:find("CreateSection%(pages.all, 1"))
for label in shown:gmatch("CreateRow%(pages%.tooltips, 2, L%[\"(.-)\"%]") do
    check("the old Shown in the Game row " .. label .. " has a place", Placed("panels", label))
end
for place, label in pairs({ ["At The Auction House:"] = 1, ["At A Profession:"] = 1, ["At The Mailbox:"] = 1 }) do
    check("Panels has " .. place, onPage["panels:" .. place])
end
for _, label in ipairs({ "Export", "Import", "Export Prices", "Import Prices" }) do
    check("the old " .. label .. " button has a place", onPage["data:Queue and Settings:"] and onPage["data:Prices:"])
end

-- Two old switches became one choice: each old pair reads back as one
-- choice, and a choice writes only the key that changes.
local function Pair(a, b) settings.allowPostingAtALoss, settings.neverBelowCraftedCost = a, b end
local belowGet
for _, row in ipairs(Window:Content("tradeskills", "pricing").kit.rows) do
    if row.label == "Below What It Cost:" then belowGet = row.frame.control end
end
local below = TSControl("pricing", "Below What It Cost:")
for _, case in ipairs({ { nil, nil, "skip" }, { false, true, "skip" }, { true, true, "cost" }, { true, nil, "anyway" } }) do
    Pair(case[1], case[2])
    Window:ShowPage("tradeskills", "pricing")
    check("Sell at a Loss " .. tostring(case[1]) .. " with Never Below " .. tostring(case[2]) .. " reads " .. case[3],
        below:GetValue() == case[3], below:GetValue())
end
Pair(false, true)
below.choose("skip")
check("Skip leaves Never Below What I Paid as it was", settings.neverBelowCraftedCost == true and settings.allowPostingAtALoss == false)
below.choose("cost")
check("List at Cost turns Sell at a Loss on and keeps the floor", settings.allowPostingAtALoss == true and settings.neverBelowCraftedCost == true)
below.choose("anyway")
check("List Anyway drops the floor", settings.allowPostingAtALoss == true and settings.neverBelowCraftedCost == false)

local ask = TSControl("auction", "Before Each Listing:")
settings.fastListing, settings.askBeforeListing = false, nil
Window:ShowPage("tradeskills", "auction")
check("Fast Listing off reads Ask", ask:GetValue() == "ask", ask:GetValue())
ask.choose("go")
check("Don't Ask turns Fast Listing on and asking off", settings.fastListing == true and settings.askBeforeListing ~= true)
ask.choose("ask")
check("Ask turns Ask Before Listing on", settings.askBeforeListing == true and settings.fastListing == true)

local others = TSControl("pricing", "Other Price Addons:")
settings.tsmPrices, settings.auctionatorPrices, settings.priceOrder = nil, false, nil
Window:ShowPage("tradeskills", "pricing")
check("TSM on, Auctionator off reads TSM First", others:GetValue() == "tsm", others:GetValue())
others.choose("off")
check("Off turns both off", settings.tsmPrices == false and settings.auctionatorPrices == false)
others.choose("auctionator")
check("Auctionator First from Off turns both back on", settings.tsmPrices == true and settings.auctionatorPrices == true
    and settings.priceOrder == "auctionator")

-- Markup With No Rivals: empty is the old Use That Markup switch off.
local markup = TSControl("pricing", "Markup With No Rivals:")
local markupBox
for _, child in ipairs(markup.children or {}) do if child.GetValue then markupBox = child end end
check("the markup row has its number box", markupBox ~= nil)
if markupBox then
    markupBox:SetValue(nil)
    check("an empty markup turns Use That Markup off", settings.priceUnscannedCrafts == false)
    markupBox:SetValue(30)
    check("a markup turns it back on with the number", settings.priceUnscannedCrafts == true
        and settings.unscannedMarkupPercent == 30)
end

-- Rows write the keys they always have.
local chatRow = TSControl("chat", "Trade Requests in Chat:")
chatRow:GetScript("OnClick")(chatRow)
check("Trade Requests in Chat writes tradeRequests", settings.tradeRequests == true)
local maxed = TSControl("queue", "Hide Maxed Crafts:")
maxed:GetScript("OnClick")(maxed)
check("Hide Maxed Crafts writes hideAtPostLimit", settings.hideAtPostLimit == false)
local stock = TSControl("queue", "Stock From Sales:")
settings.learnStockFromSales, settings.raiseStockOnSellOut = nil, nil
stock.choose("sellout")
check("Raise When Sold Out writes both keys", settings.learnStockFromSales == false and settings.raiseStockOnSellOut == true)

-- Your Lists: the list picked draws under the box, and its button works.
local restored
ns.Profit.GetIgnored = function() return restored and {} or { { recipeID = 77, name = "Runed Copper Rod" } } end
ns.Profit.SetIgnored = function(_, recipeID, on) if recipeID == 77 and on == false then restored = true end end
settings.settingsQueueList = "ignored"
Window:ShowPage("tradeskills", "queue")
local queueKit = Window:Content("tradeskills", "queue").kit
local listRow
local function FindListRow(frame)
    for _, child in ipairs(frame.children or {}) do
        if child.entry and child.entry.key == 77 and child.button then listRow = child end
        FindListRow(child)
    end
end
FindListRow(queueKit.content)
check("Ignored Crafts shows its craft under the box", listRow ~= nil and listRow.shown)
local before = queueKit.y
if listRow then listRow.button:GetScript("OnClick")(listRow.button) end
check("Restore puts the craft back", restored == true)
check("the row goes once the list is empty", listRow and not listRow.shown)
check("the page is sized to the empty list's words", queueKit.y == before + 4, tostring(before) .. " " .. tostring(queueKit.y))
ns.Profit.GetIgnored, ns.Profit.SetIgnored = nil, nil

-- A box saves what was typed on Enter. The Tradeskills search box took no
-- Enter callback, so the window's typing rows never saved (found in step 3).
local function Type(control, text)
    local edit = control.editBox
    edit:SetText(text)
    edit:GetScript("OnEnterPressed")(edit)
end
local disenchanter = TSControl("mail", "Disenchanter:")
settings.disenchanterGuess = false
Type(disenchanter, "  Mira  ")
check("Disenchanter saves the name typed", settings.disenchanterName == "Mira", settings.disenchanterName)
Type(disenchanter, "")
check("an empty Disenchanter picks your best enchanter", settings.disenchanterName == ""
    and settings.disenchanterGuess == true)
local linked
ns.AccountLink = { SetNames = function(_, text) linked = text end, Check = noop,
    Describe = function() return "" end, LastSyncedText = function() return "" end }
Window:ShowPage("all", "sharing")
Type(Control("sharing", "Your Other Account:"), "Mira, Tobin")
check("Your Other Account saves the names typed", linked == "Mira, Tobin", linked)
ns.AccountLink = nil

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end
_G.BlackthornesOneSettings = nil
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "one settings checks failed")
