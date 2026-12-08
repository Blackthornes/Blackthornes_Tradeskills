-- Ignore an item in Snipe (the owner said build it, 2026-12-08).
--
-- A player's report: white gear listed far over its price kept showing as a
-- deal in Snipe, with no way to put it away.
--
-- What must hold:
--   1. Priced Items leaves out white weapons and armor. Greens still show,
--      white materials still show, and Below Vendor keeps white gear.
--   2. The row's x lets a readied buy for that item go first, takes the
--      find off at once, says so in chat and keeps the item's name in the
--      account save (snipeIgnoredItems, apart from ignoredSellItems).
--   3. An ignored item is never searched again, and an answer already on
--      its way does not bring it back.
--   4. It stays out of Priced Items, To Disenchant and Below Vendor after a
--      restart. My Lists still shows it, and its row has no x.
--   5. Settings lists the ignored items A to Z; Restore brings one back.
--   6. Each row's x sits past Buy, and the drawer grows by its room on
--      the Snipe tab only.

local failures = 0
local function check(name, ok)
    if ok then print("  ok   " .. name) else failures = failures + 1; print("  FAIL " .. name) end
end

local savedTimer, savedTime, savedFrame, savedItem, savedAH =
    C_Timer, GetTime, AuctionHouseFrame, C_Item, C_AuctionHouse

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.Util = {
    HasFunction = function() return true end,
    FormatMoney = function(c) return tostring(c) .. "c" end,
    GetItemLabel = function(id) return "[item " .. id .. "]" end,
}
local printed = {}
ns.Print = function(text) printed[#printed + 1] = text end
ns.Notice = { Show = function() end }
ns.RegisterEvent = function() return true end
ns.db = { ignoredSellItems = {} }
local settings = { snipeCap = 100000000, snipePct = 70, snipeWatch = "priced", snipeSound = false }
ns.Config = { Get = function(_, k) return settings[k] end }

local timers, clock = {}, 1000
GetTime = function() return clock end
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end }
AuctionHouseFrame = nil
local function Pass(seconds)
    local stop = clock + seconds
    while true do
        local soonest, idx
        for i, t in ipairs(timers) do
            if t.at <= stop and (not soonest or t.at < soonest) then soonest, idx = t.at, i end
        end
        if not idx then break end
        local t = table.remove(timers, idx)
        clock = math.max(clock, t.at)
        t.fn()
    end
    clock = stop
end

assert(loadfile(lfs_cwd .. "/Logic/Snipe.lua"))("Blackthornes_TS", ns)
local Snipe = ns.Snipe
Snipe.noReady = true

local G = 10000
local SCAN = 5000000
-- 1 white sword, 2 white cloth (a material), 3 green ring, 4 white chest,
-- 5 to 8 greens.
local NAMES = { [1] = "Worn Shortsword", [2] = "Linen Cloth", [3] = "Jade Ring", [4] = "Tattered Vest" }
local quality = { [1] = 1, [2] = 1, [3] = 2, [4] = 1, [5] = 2, [6] = 2, [7] = 2, [8] = 2 }
local class = { [1] = 2, [2] = 7, [3] = 4, [4] = 4, [5] = 4, [6] = 4, [7] = 4, [8] = 4 }
local worth, records = {}, {}
for id = 1, 8 do
    worth[id] = 100 * G
    records[id] = { rivalMin = 99 * G, quantity = 2, seen = SCAN }
end
records[3] = { rivalMin = 40 * G, quantity = 1, seen = SCAN }
ns.Prices = {
    GetTable = function() return worth end,
    GetValue = function(_, id) return worth[id] end,
    Get = function(_, id) return records[id] end,
    GetLastScan = function() return SCAN end,
}
C_Item = {
    GetItemQualityByID = function(id) return quality[id] end,
    GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, class[id] end,
    GetItemNameByID = function(id) return NAMES[id] end,
}
local sell = { [1] = 300 * G, [3] = 500 * G, [4] = 200 * G }
ns.Disenchant = {
    GetSellPrice = function(_, id) return sell[id] end,
    IsDisenchantable = function() return true end,
    GetValue = function() return 150 * G end,
}
ns.Disenchanter = { Knows = function() return true end }

local requests = {}
ns.AHQueue = {
    BUDGET_MAX = 8, PRIORITY = { urgent = 10, scan = 90 },
    RecentSendCount = function() return 0 end,
    Request = function(_, r) requests[r.key] = r; return true end,
    Cancel = function(_, key) requests[key] = nil; return true end,
}
local asked, rows = {}, {}
local cancelled = 0
C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id } end,
    SearchForItemKeys = function(keys)
        asked = {}
        for _, k in ipairs(keys) do asked[#asked + 1] = k.itemID end
    end,
    GetBrowseResults = function() return rows end,
    HasFullBrowseResults = function() return true end,
    CancelCommoditiesPurchase = function() cancelled = cancelled + 1 end,
}
local function Has(list, id)
    for _, v in ipairs(list) do if v == id then return true end end
    return false
end
local function FindOf(id)
    for _, f in ipairs(Snipe:Finds()) do if f.itemID == id then return f end end
end

print("")
print("snipe: ignore an item")

-- 1. White gear is no deal in Priced Items.
check("a white sword is not watched in Priced Items", Snipe:WorthOf(1, "priced") == nil)
check("a white chest is not either", Snipe:WorthOf(4, "priced") == nil)
check("white cloth (a material) still is", Snipe:WorthOf(2, "priced") == 100 * G)
check("a green ring still is", Snipe:WorthOf(3, "priced") == 100 * G)
check("Below Vendor keeps the white sword", Snipe:WorthOf(1, "vendor") == 300 * G)

-- 2. The x. Item 3 is a deal from the last scan, readied in the background.
Snipe:Start()
check("Snipe runs", Snipe:IsRunning())
local ring = FindOf(3)
check("the green ring is a find", ring ~= nil)
check("the white sword never shows", FindOf(1) == nil and FindOf(4) == nil)
Snipe.pending = { find = ring, auto = true, phase = "quoted", total = 40 * G }
local versionBefore = Snipe.version
check("the x works", Snipe:Ignore(ring) == true)
check("the readied buy goes first", Snipe.pending == nil and cancelled == 1)
check("the find leaves at once", FindOf(3) == nil)
check("the list is told to redraw", Snipe.version > versionBefore)
check("the item's name is kept in the save", ns.db.snipeIgnoredItems[3] == "Jade Ring")
check("Ready to sell's list is left alone", next(ns.db.ignoredSellItems) == nil)
check("a chat line says so", printed[#printed] ==
    "ignored [item 3]: it no longer shows in Snipe. Restore it under Ignored in Snipe in Settings.")

-- 3. Never searched again, and an answer already on its way leaves it out.
-- The first search was laid out before the x: its answer leaves it out.
check("a search is waiting", requests.snipe ~= nil)
requests.snipe.send()
check("that search held the ring", Has(asked, 3))
rows = {}
for _, id in ipairs(asked) do
    rows[#rows + 1] = { itemKey = { itemID = id }, minPrice = id == 3 and 10 * G or 99 * G, totalQuantity = 2 }
end
Snipe:OnBrowseResults()
check("an answer already on its way does not bring it back", FindOf(3) == nil)

local searched = 0
for _ = 1, 6 do
    Pass(Snipe.REST * 3 + 0.1)
    if requests.snipe and requests.snipe.send() then
        rows = {}
        for _, id in ipairs(asked) do rows[#rows + 1] = { itemKey = { itemID = id }, minPrice = 99 * G, totalQuantity = 2 } end
        Snipe:OnBrowseResults()
        searched = searched + 1
        check("no later search asks for it", not Has(asked, 3))
    end
end
check("later searches ran", searched > 0)
Snipe:Stop()

-- 4. Out of every kind but My Lists.
check("still out of Priced Items", Snipe:WorthOf(3, "priced") == nil)
check("out of To Disenchant", Snipe:WorthOf(3, "disenchant") == nil)
check("out of Below Vendor", Snipe:WorthOf(3, "vendor") == nil)
check("My Lists still shows it", Snipe:Hides(3, "lists") == false)
check("a My Lists find has no x to click", Snipe:Ignore({ itemID = 5, kind = "lists" }) == false)
check("so nothing new is ignored", ns.db.snipeIgnoredItems[5] == nil)
Snipe:Start()
check("a restart leaves it out", FindOf(3) == nil)
Snipe:Stop()

-- 5. Settings' list, A to Z, and Restore.
Snipe:Ignore({ itemID = 1, kind = "vendor" })
local list = Snipe:GetIgnored()
check("two ignored, A to Z", #list == 2 and list[1].name == "Jade Ring" and list[2].name == "Worn Shortsword")
Snipe:SetIgnored(3, false)
check("Restore takes it off the list", ns.db.snipeIgnoredItems[3] == nil and #Snipe:GetIgnored() == 1)
check("and it is watched again", Snipe:WorthOf(3, "priced") == 100 * G)
ns.db.snipeIgnoredItems = nil
check("an old save with no list reads as none", #Snipe:GetIgnored() == 0 and not Snipe:IsIgnored(1))

-- The save's key is a fresh account default, not a setting Reset clears.
do
    local text = io.open(lfs_cwd .. "/Core/Config.lua"):read("*a")
    check("snipeIgnoredItems is an account default", text:find("\n    snipeIgnoredItems = {},", 1, true) ~= nil)
    local pages = io.open(lfs_cwd .. "/UI/SettingsOnePages.lua"):read("*a")
    local items = pages:find('Add("items"', 1, true)
    local snipe = pages:find('Add("snipe"', 1, true)
    local keep = pages:find('Add("keep"', 1, true)
    check("Settings lists it right after Ignored Items", items and snipe and keep and items < snipe and snipe < keep)
end

-- 6. The row: an x past Buy, hidden for My Lists.
local function noop() end
local function Fake(kind)
    local f = { kind = kind, points = {}, shown = true, scripts = {} }
    return setmetatable(f, { __index = function(t, k)
        if k == "SetPoint" then return function(self, ...) self.points[#self.points + 1] = { ... } end end
        if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "CreateTexture" or k == "CreateFontString" then return function() return Fake("texture") end end
        if k == "GetStringHeight" or k == "GetWidth" then return function() return 0 end end
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end
ns.Theme = {
    CreateItemIcon = function() return Fake("icon") end,
    CreateLabel = function() return Fake("label") end,
    AccentStripe = function() return Fake("edge") end,
    Unpack = function() return 1, 1, 1, 1 end,
    SetItemIcon = noop,
}
local buttons = {}
ns.Widgets = {
    CreateButton = function(_, text, onClick, opts)
        local b = Fake("button")
        b.text, b.onClick, b.opts, b.label = text, onClick, opts or {}, Fake("label")
        buttons[#buttons + 1] = b
        return b
    end,
}
ns.L = setmetatable({ Format = string.format }, { __index = function(_, k) return k end })
GameTooltip = GameTooltip or setmetatable({}, { __index = function() return noop end })
assert(loadfile(lfs_cwd .. "/UI/SnipeView.lua"))("Blackthornes_TS", ns)
local View = ns.SnipeView
View.Changed = function() end

local row = Fake("row")
View._CreateRow(row)
check("each row has an x", row.ignore ~= nil and row.ignore.text == "x")
check("its hover is the approved line", row.ignore and row.ignore.opts.tooltip == "Hides this from Snipe. Restore it in Settings.")
local xRight = row.ignore and row.ignore.points[1] and row.ignore.points[1][4]
local buyRight = row.buy and row.buy.points[1] and row.buy.points[1][4]
check("the x sits at the row's right end", xRight == -8)
check("Buy sits left of the x", buyRight and buyRight == -(8 + View.EXTRA_WIDTH))
check("the cells move left with Buy", View._CellRight(1) == -(8 + View.EXTRA_WIDTH + 76 + 6))

Snipe.finds = { { itemID = 6, price = 10 * G, worth = 100 * G, deal = 90, kind = "priced" } }
local find = Snipe.finds[1]
row.data = find
View._UpdateRow(row, find)
check("the x shows on a Priced Items find", row.ignore.shown == true)
row.ignore.onClick()
check("a click ignores the item", ns.db.snipeIgnoredItems and ns.db.snipeIgnoredItems[6] ~= nil)
check("and its find leaves", FindOf(6) == nil)
local listFind = { itemID = 7, price = 10 * G, worth = 100 * G, deal = 90, kind = "lists" }
View._UpdateRow(row, listFind)
check("no x on a My Lists find", row.ignore.shown == false)

-- The drawer grows by the x's room on the Snipe tab only.
do
    local text = io.open(lfs_cwd .. "/UI/PostPanel.lua"):read("*a")
    local body = text:match("function PostPanel:Width%(%)(.-)\nend")
    check("the drawer has a width for each tab", body ~= nil)
    if body then
        local width = assert(loadstring("local PANEL_WIDTH, ns = ...; return function(self)" .. body .. "\nend"))(372, ns)
        View.parts = {}
        check("Snipe tab: wider by the x's room", width({ view = "snipe" }) == 372 + View.EXTRA_WIDTH)
        check("other tabs: as before", width({ view = "sell" }) == 372)
        View.parts = nil
        check("a Snipe tab that failed to build keeps the old width", width({ view = "snipe" }) == 372)
    end
end

C_Timer, GetTime, AuctionHouseFrame, C_Item, C_AuctionHouse = savedTimer, savedTime, savedFrame, savedItem, savedAH
assert(failures == 0, failures .. " snipe ignore check(s) failed")
print("test_snipeignore: all passed")
