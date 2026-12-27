-- The one Settings window (UI/OneSettings.lua, 2026-12-04) with
-- Tradeskills joined: its rows on the All Addons pages Tooltips, Sounds and
-- Sharing write the saved keys they always have, and every row of the old
-- pages has a place on the new ones. The fake game is tools/fitgame.lua.

_G.BlackthornesOneSettings = nil
_G.BlackthornesWindow = nil

local game = dofile(lfs_cwd .. "/tools/fitgame.lua")
local noop, NOW = game.noop, game.NOW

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
ns.Queue = { Keeping = function(_, draw, ...) return draw(...) end, RebuildDependencies = function() Count("rebuild") end, Notify = function() Count("notify") end }
ns.RecipeValue = { Refresh = function() Count("recipeValue") end }
ns.SisterNote = { IsOn = function() return true end, SetOn = noop }
-- Sending data to Blackthornes (Logic/Contribute.lua): offered in North
-- America only, on the Sharing page since the old About page went.
local contributeOn, inRegion = nil, true
ns.Contribute = { InRegion = function() return inRegion end, SetOn = function(_, on) contributeOn = on end }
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

local check = Suite.Check

local One = ns.OneSettings
check("Tradeskills joined", One and One.hub.entries.tradeskills ~= nil)
check("the shared file is version 10", One and One.FILE_VERSION == 10)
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
        "On Every Character:", "Use My Minimums:", "Craft Cost and Profit:", "Enchant Window:" }) do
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
local salesRow = Control("tooltips", "Sales Details:")
salesRow.choose(ns.TooltipShift.OFF)
check("Sales Details Off writes tooltipSalesDetails", ns.Config:Get("tooltipSalesDetails") == false)
salesRow.choose(ns.TooltipShift.SHIFT)
check("Sales Details Shift turns it back on, on Shift", ns.Config:Get("tooltipSalesDetails") ~= false
    and ns.TooltipShift.Read("sales") == true)
salesRow.choose(ns.TooltipShift.ALWAYS)
check("Sales Details Always", ns.Config:Get("tooltipSalesDetails") ~= false
    and not ns.TooltipShift.Read("sales"))
all.choose(ns.TooltipShift.ALWAYS)
check("All Lines Always turns them on", ns.Config:Get("tooltipTrend") ~= false
    and ns.Config:Get("showRecipeValueOnTooltips") ~= false)

Window:ShowPage("all", "sharing")
local notice = Control("sharing", "New Prices in Chat:")
notice:GetScript("OnClick")(notice)
check("New Prices in Chat writes sharedChatNotice", ns.Config:Get("sharedChatNotice") == true)

-- The share switch came back after the old pages went (it was left out).
local SHARE = "Share your data with Blackthornes to improve the Tradeskills AddOn."
check("Sharing has the share switch", Has(sharing, SHARE), table.concat(sharing, ","))
local share = Control("sharing", SHARE)
check("the share switch reads shareData off", share and share.GetChecked and share:GetChecked() ~= true)
if share then share:GetScript("OnClick")(share) end
check("the share switch turns sharing on through Contribute", contributeOn == true, tostring(contributeOn))
inRegion = false
local outside = {}
ns.UI.OneSettingsParts.sharing(setmetatable({
    Switch = function(_, label) outside[#outside + 1] = label end,
}, { __index = function() return noop end }))
check("outside North America there is no share switch", not Has(outside, SHARE), table.concat(outside, ","))
inRegion = true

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

-- Step 5: the old Settings tab's pages are gone. The old ways in open the
-- one window on the right page.
One:Hide()
ns.UI:OpenSettings()
check("Settings opens Tradeskills' pages", One:IsShown() and Window.addon == "tradeskills", tostring(Window.addon))
ns.UI:OpenSettings()
check("a second right-click puts it away", not One:IsShown())
ns.UI:OpenSettings("mail")
check("the mail panel's Settings opens Mail & Vendors", Window.addon == "tradeskills" and Window.page == "mail", tostring(Window.page))
ns.UI:OpenSettings("windows")
check("the old Windows page opens Panels", Window.addon == "tradeskills" and Window.page == "panels", tostring(Window.page))
ns.UI:OpenSettings("tooltips")
check("the old Tooltips page opens All Addons", Window.addon == "all", tostring(Window.addon))
check("the Settings tab opens the window", ns.UI.tabs.settings and ns.UI.tabs.settings.opensWindow ~= nil)
One:Hide()

for place in pairs({ ["At The Auction House:"] = 1, ["At A Profession:"] = 1, ["At The Mailbox:"] = 1 }) do
    check("Panels has " .. place, onPage["panels:" .. place])
end
for _, label in ipairs({ "Export", "Import", "Export Prices", "Import Prices" }) do
    check("the old " .. label .. " button has a place", onPage["data:Queue and Settings:"] and onPage["data:Prices:"])
end

-- Two old switches became one choice: each old pair reads back as one
-- choice, and a choice writes only the key that changes.
local function Pair(a, b) settings.allowPostingAtALoss, settings.neverBelowCraftedCost = a, b end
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

-- A number being typed is left alone by a redraw, and saved on Enter
-- (moved here from the old Settings tab's checks, 2026-12-04).
local undercutHolder = TSControl("pricing", "Undercut By:")
local undercutBox
for _, child in ipairs(undercutHolder and undercutHolder.children or {}) do
    if child.editBox then undercutBox = child end
end
check("Undercut By has its number box", undercutBox ~= nil)
if undercutBox then
    settings.undercutCopper = 3
    Window:ShowPage("tradeskills", "pricing")
    One:Refresh()
    check("the box shows the saved value", undercutBox.editBox:GetText() == "3", undercutBox.editBox:GetText())
    undercutBox.editBox:SetFocus()
    undercutBox.editBox:SetText("25")
    One:Refresh()
    check("a redraw leaves a number being typed alone", undercutBox.editBox:GetText() == "25")
    local enter = undercutBox.editBox:GetScript("OnEnterPressed")
    if enter then enter(undercutBox.editBox) end
    check("Enter saves it", settings.undercutCopper == 25, tostring(settings.undercutCopper))
end

-- List This Many: empty is all of them, and so is 0.
local amountHolder = TSControl("auction", "List This Many:")
local amountBox
for _, child in ipairs(amountHolder and amountHolder.children or {}) do
    if child.editBox then amountBox = child end
end
check("List This Many has its number box", amountBox ~= nil)
if amountBox then
    settings.listAmount = 0
    One:Refresh()
    check("it starts empty, showing All", amountBox.editBox:GetText() == "", amountBox.editBox:GetText())
    amountBox:SetValue(2)
    check("a number is saved", settings.listAmount == 2, tostring(settings.listAmount))
    amountBox.editBox:SetFocus()
    amountBox:SetValue(0)
    check("0 is all of them", settings.listAmount == 0 and amountBox.editBox:GetText() == "", amountBox.editBox:GetText())
    amountBox:SetValue(3)
    amountBox:SetValue(nil)
    check("so is an empty box", settings.listAmount == 0, tostring(settings.listAmount))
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

-- Ignored in Snipe (2026-12-08): its own list, with Restore.
do
    local back
    local oldSnipe = ns.Snipe
    ns.Snipe = {
        GetIgnored = function() return back and {} or { { itemID = 4242, name = "Worn Shortsword" } } end,
        SetIgnored = function(_, itemID, on) if itemID == 4242 and on == false then back = true end end,
    }
    settings.settingsQueueList = "snipe"
    Window:ShowPage("tradeskills", "queue")
    local kit = Window:Content("tradeskills", "queue").kit
    kit:Sync()
    local row
    local function Find(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.entry and child.entry.key == 4242 and child.button then row = child end
            Find(child)
        end
    end
    Find(kit.content)
    check("Ignored in Snipe shows its item under the box", row ~= nil and row.shown)
    if row then row.button:GetScript("OnClick")(row.button) end
    check("Restore brings it back to Snipe", back == true)
    check("the row goes once the list is empty", row and not row.shown)
    ns.Snipe = oldSnipe
end

-- Your Lists drawn by another addon's copy of the window (Butler loads
-- first). Picking a longer list grew the page but not the scroll, so its
-- last rows could not be reached (Discord, 2026-12-05). The scroll follows
-- the list and stays where it was.
do
    local hub = _G.BlackthornesOneSettings
    local own = ns.OneSettings.Window
    local other = { version = 999, api = { Window = own } }
    table.insert(hub.copies, 1, other)
    ns.OneSettings.Window = {}
    local many = {}
    ns.Profit.GetIgnored = function() return many end
    settings.settingsQueueList = "ignored"
    own:ShowPage("tradeskills", "queue")
    local kit = own:Content("tradeskills", "queue").kit
    for index = 1, 30 do many[index] = { recipeID = 1000 + index, name = "Craft " .. index } end
    own.scroll:To(40)
    kit:Sync()
    check("the scroll grows with a longer list", own.scroll.height == kit.y,
        tostring(own.scroll.height) .. " " .. tostring(kit.y))
    check("the scroll stays where it was", own.scroll.offset == 40, tostring(own.scroll.offset))
    table.remove(hub.copies, 1)
    ns.OneSettings.Window = own
end

-- Keep on Hand (2026-12-05): its list sits after Restocking. Item, Keep
-- and Have, Have in amber when short; the box saves; the rows under it
-- move when the list grows, and the page grows with it.
do
    local kept, typed = {}, {}
    ns.KeepOnHand = { MOST = 999,
        List = function() return kept end,
        Set = function(_, itemID, value) typed[itemID] = value or "off" end }
    Window:ShowPage("tradeskills", "queue")
    local kit = Window:Content("tradeskills", "queue").kit
    kit:Sync()
    local function RowY(label)
        for _, row in ipairs(kit.rows) do
            if row.label == label then return select(5, row.frame:GetPoint(1)), row end
        end
    end
    local function Find(itemID)
        local found
        local function Walk(frame)
            for _, child in ipairs(frame.children or {}) do
                if child.entry and child.entry.itemID == itemID and child.shown and child.box then found = child end
                Walk(child)
            end
        end
        Walk(kit.content)
        return found
    end
    local emptyY, emptyRow = RowY("Queue Sub-Crafts:")
    local emptyHeight, emptyTop = kit.y, emptyRow.top
    local restockY = RowY("Extra for Fast Sellers:")
    check("Keep on Hand comes after Restocking", emptyY < restockY, tostring(emptyY))
    kept = { { itemID = 1000, keep = 3, have = 1, name = "Spinning Wheel" },
        { itemID = 2000, keep = 2, have = 2, name = "Red Mageweave Bag" } }
    kit:Sync()
    local grownY, subRow = RowY("Queue Sub-Crafts:")
    check("rows under the list move down as it grows", grownY == emptyY - 22, tostring(grownY) .. " " .. tostring(emptyY))
    check("the page grows with it", kit.y == emptyHeight + 22, tostring(kit.y) .. " " .. tostring(emptyHeight))
    check("a search finds the moved row where it is", subRow.top == emptyTop + 22)
    local short, full = Find(1000), Find(2000)
    check("each kept item has its row", short ~= nil and full ~= nil)
    if short and full then
        local amber, white = { ns.Theme.Unpack("warn") }, { ns.Theme.Unpack("text") }
        check("Have is amber when short", short.have.textColor and short.have.textColor[1] == amber[1]
            and short.have.textColor[2] == amber[2])
        check("Have is white when met", full.have.textColor and full.have.textColor[2] == white[2])
        local edit = short.box.editBox
        edit:SetText("5")
        edit:GetScript("OnEnterPressed")(edit)
        check("the Keep box saves the number", typed[1000] == 5, tostring(typed[1000]))
        edit:SetText("")
        edit:GetScript("OnEnterPressed")(edit)
        check("an empty box takes the item off", typed[1000] == "off", tostring(typed[1000]))
    end
    kept = {}
    kit:Sync()
    check("emptied, the rows move back", RowY("Queue Sub-Crafts:") == emptyY and kit.y == emptyHeight)
    ns.KeepOnHand = nil
end

-- Keep in Stock by Profession lists Cooking when its recipes came from
-- Forever's Cooking window (skill line 2939). A player found no Cooking
-- there (Discord, 2026-12-05). The real Recipes and Auctions decide.
do
    local real = { RegisterCommand = noop, RegisterEvent = noop, Print = noop, PrintRaw = noop, Debug = noop, Warn = noop,
        Util = { Count = function(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end },
        Config = { Get = function() return 0 end, Set = noop, GetRealmKey = function() return "R" end },
        L = ns.L }
    real.NewModule = function(name) local m = {}; real[name] = m; return m end
    real.db = { postLimits = {}, characters = { cook = { recipesCachedAt = 1, recipes = {
        [5] = { recipeID = 5, outputItemID = 500, skillLineID = 2939 } } } } }
    assert(loadfile(lfs_cwd .. "/Data/Recipes.lua"))("Blackthornes_TS", real)
    assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", real)
    local saved = ns.Auctions
    ns.Auctions = setmetatable({}, { __index = function(_, key)
        local fn = real.Auctions[key]
        if type(fn) == "function" then return function(_, ...) return fn(real.Auctions, ...) end end
        return saved[key]
    end })
    settings.settingsQueueList = "stock"
    Window:ShowPage("tradeskills", "queue")
    local kit = Window:Content("tradeskills", "queue").kit
    kit:Sync()
    local cooking
    local function FindCooking(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.entry and child.entry.profession == "Cooking" and child.shown then cooking = child end
            FindCooking(child)
        end
    end
    FindCooking(kit.content)
    check("Cooking shows under Keep in Stock by Profession", cooking ~= nil)
    ns.Auctions = saved
end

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

-- The glass look (FILE_VERSION 7, the approved glass mockups): each column
-- is a well of its own, a picked row has a warm gold fill, and a small B
-- sits before the window's name.
do
    local oldGlass, oldTitan = ns.GlassLook, ns.Titanforged
    ns.GlassLook = { On = function() return true end, NAME_X = 14, NAME_Y = -11, GEM_Y = -16 }
    ns.Titanforged = { Dress = function(_, frame)
        local trim = CreateFrame("Frame", nil, frame)
        trim.plate = CreateFrame("Frame", nil, trim)
        trim.plate:SetPoint("TOPLEFT", trim, "TOPLEFT", 14, -11)
        return trim
    end }
    Window:Hide()
    Window.frame = nil
    Window:Build()
    local wells = { Window.addonsWell, Window.pagesWell, Window.rowsWell }
    local filled, edged = 0, 0
    for _, well in ipairs(wells) do
        local count = 0
        for _, tex in ipairs(well.textures or {}) do if tex.color then count = count + 1 end end
        if count == 1 then filled = filled + 1 end
        if count > 1 then edged = edged + 1 end
    end
    check("in glass each column is a filled well", filled == 3, filled)
    check("with no edge lines round it", edged == 0, edged)
    local mark = Window.mark
    check("a small B sits before the name", mark ~= nil and tostring(mark.texture or ""):find("OneSettings\\Center") ~= nil)
    local _, _, _, x = Window.trim.plate:GetPoint(1)
    check("and the name moves right of it", type(x) == "number" and x > 14 + 16)
    Window:FillAddons()
    local item = Window.addonItems[1]
    item.picked = true
    item:Paint()
    local active = item.activeFill
    check("a picked row has a warm fill", active.shown and active.color and (active.color[4] or 0) > 0)
    item.picked = false
    item:Paint()
    check("not picked, the fill goes", not active.shown)
    Window.frame = nil
    ns.GlassLook, ns.Titanforged = oldGlass, oldTitan
end

-- What's New: Open only opens; a second click leaves the window up. This
-- fake client has no What's New window, so a stand-in counts the calls.
Window:ShowPage("all", "whatsnew")
local newsButton
for _, row in ipairs(Window:Content("all", "whatsnew").kit.rows) do
    if row.label == "What's New:" and row.frame then newsButton = row.frame.control end
end
local newsOwner = { frame = { shown = false } }
function newsOwner.frame:IsShown() return self.shown end
local toggles = 0
local realNews = rawget(ns, "WhatsNew")
ns.WhatsNew = {
    Owner = function() return newsOwner end,
    Toggle = function() toggles = toggles + 1; newsOwner.frame.shown = not newsOwner.frame.shown end,
}
if newsButton then
    newsButton:GetScript("OnClick")(newsButton)
    check("What's New: Open opens the window", newsOwner.frame.shown == true)
    newsButton:GetScript("OnClick")(newsButton)
    check("a second click leaves it open", newsOwner.frame.shown == true and toggles == 1)
else
    check("the What's New Open button was found", false)
end
-- Find a Setting: rows used again, and no row its page hides.
dofile(lfs_cwd .. "/tools/findsetting.lua")(ns, check)

ns.WhatsNew = realNews

_G.BlackthornesOneSettings = nil
