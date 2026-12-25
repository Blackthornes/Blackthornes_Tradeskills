-- Blackthornes Tradeskills -- UI/Main.lua
-- The single window everything lives in, plus the minimap button that opens it.
--
-- Tabs register themselves here rather than being hardcoded, so each tab file
-- owns its own layout and this file only routes between them.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local UI = ns.NewModule("UI")

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

-- Tradeskills' window inside the one Blackthornes window (below).
local TSTabs = {}
ns.TSTabs = TSTabs

--- Widen the header's scan button to its label when the words need more
--- than its usual width (German runs longer), never narrower than that.
local SCAN_BUTTON_WIDTH = 120
local function FitScanButton(button)
    local width = button and button.label and Theme.TextWidth and Theme.TextWidth(button.label)
    if width then button:SetWidth(math.max(SCAN_BUTTON_WIDTH, math.ceil(width) + 24)) end
end

-- 1120 since 2026-10-05 (was 1060): the room went to the Queue tab's
-- materials list, whose headings sat tight against each other.
local WINDOW_WIDTH = 1120

-- The tabs hang below the window now (Titanforged, 2026-10-04), so it is
-- shorter by their row: its contents keep the height they had, and with the
-- tabs the whole stands no taller than before.
local WINDOW_HEIGHT = 548

-- The metal rim sits on the window's edge and reaches this far inward, with
-- room to spare, so everything inside is padded by the same amount.
local EDGE_PAD = 11

-- The tabs hanging below the window: how tall, and how far in from each
-- corner gem.
local TAB_HANG = 28
local TAB_INSET = 34

-- The slim frame (the owner said build it, 2026-11-21): the name, the scan
-- button and the gems share one slim bar across the top, and what the scan
-- knows and the version sit in a footer along the bottom.
local TITLE_TOP = 5
local TITLE_BAR = 26
local FOOTER_HEIGHT = 16
local FOOTER_BOTTOM = 6
local SCAN_BUTTON_HEIGHT = 20

-- The strip of controls at the top of the sell list (UI/PostPanel.lua):
-- what is ready to sell, the scan's status, Post Crafted and Scan. As wide as
-- the inside of the sell list, which sets it in place.
local AUCTION_BAR_HEIGHT = 44
local AUCTION_BAR_PAD = 10
local AUCTION_BAR_WIDTH = 350

-- Where the words start: the sell list's fold gem sits on its rim, beside
-- the close gem, so they start just past the gold stripe.
local AUCTION_BAR_TEXT_LEFT = 10

-- The two buttons on the strip: quiet metal, one line high, as wide as
-- their words. The one solid gold button is List all, at the list's foot.
local AUCTION_BAR_BUTTON_HEIGHT = 22
local AUCTION_BAR_GAP = 6

UI.AUCTION_BAR_HEIGHT = AUCTION_BAR_HEIGHT
UI.AUCTION_BAR_WIDTH = AUCTION_BAR_WIDTH

--- A button as wide as the longest of its words, plus room for the bevel.
--- Measured at the Text Size in use now (Theme.MeasureNow).
local function FitButtonWidth(words, least)
    local width = least
    local measure = Theme and (Theme.MeasureNow or Theme.MeasureText)
    if type(measure) == "function" then
        for _, word in ipairs(words) do
            local ok, w = pcall(measure, "small", word)
            if ok and type(w) == "number" then width = math.max(width, w + 20) end
        end
    end
    return width
end

-- How big the window can be drawn, as a share of its normal size: dragged
-- by the grip below its bottom right corner, picked on the Settings tab or
-- typed with /bts size (a player's request, 2026-10-07: too big on a 4K
-- screen, and in the way of other windows on a 1080p one). Drawn smaller or
-- larger as a whole, so every tab keeps its layout and nothing is cut off.
local SCALE_MIN = 0.5
local SCALE_MAX = 1.5
UI.SIZES = {
    { key = "small", text = L["Small"], scale = 0.8 },
    { key = "normal", text = L["Normal"], scale = 1 },
    { key = "large", text = L["Large"], scale = 1.2 },
}

-- The grip hangs below the window's bottom right corner, right of the tabs
-- (which stop TAB_INSET short of the corner), so it covers nothing inside.
local GRIP_SIZE = 20

-- How long "Scan complete" stays on the bar before it goes back to idle.
local SCAN_DONE_HOLD = 5

-- How far the window sits off the screen corner while the auction house is
-- open. Small: the three panels together are wider than the screen, so every
-- unit of margin is a unit of overlap somewhere else.
local AUCTION_LAYOUT_INSET = 4

UI.tabs = {}
UI.tabOrder = {}

--------------------------------------------------------------------------------
-- Tab registration
--------------------------------------------------------------------------------

--- @param tab { key, text, order, build(container), refresh(), onShow() }
function UI:RegisterTab(tab)
    self.tabs[tab.key] = tab
    self.tabOrder[#self.tabOrder + 1] = tab

    table.sort(self.tabOrder, function(a, b)
        return (a.order or 99) < (b.order or 99)
    end)
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------

--- The window's layer, the craft queue's and the sell list's too, so a click
--- on any of them brings it forward.
UI.STRATA = "HIGH"

function UI:Build()
    if self.window then return self.window end

    local window = CreateFrame("Frame", "BlackthornesTSWindow", UIParent)
    window:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    window:SetScale(self:GetWindowScale())
    window:SetPoint("CENTER")
    window:SetFrameStrata(UI.STRATA)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)

    -- Clicking the window brings it to the front of its strata. The sell list
    -- docked beside the auction house shares that strata, and without this
    -- whichever was created last stays on top forever -- which is how the sell
    -- list ended up sitting across this window's tab row.
    if window.SetToplevel then window:SetToplevel(true) end
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:Hide()

    Theme.Fill(window, "window")

    -- The house frame: the game's own window shape, a gold rim with corner
    -- gems, the anvil in a round portrait, the name on a plate and a red
    -- close gem (UI/Titanforged.lua).
    if ns.Titanforged then
        local trim = ns.Titanforged:Dress(window, {
            title = "Blackthornes Tradeskills",
            portrait = true,
            -- In the glass look the name shows beside the emblem.
            nameBeside = true,
            slim = true,
            close = function() UI:Hide() end,
        })
        TITLE_TOP = ns.Titanforged.TITLE_TOP or TITLE_TOP
        TITLE_BAR = ns.Titanforged.TITLE_BAR or TITLE_BAR

        -- Kept on the screen whole: the portrait and gems reach a little
        -- past the top corners, and the tabs hang below.
        local left, right, top = ns.Titanforged.Reach(trim)
        if window.SetClampRectInsets then
            window:SetClampRectInsets(-left, right, top, -TAB_HANG)
        end
    end

    -- A soft gold glow round the outside, Farmer's neon edge: it flares as
    -- the window opens and settles to a faint light.
    Theme.Halo(window, 12, 0.14)

    -- The fold gem beside the close gem folds the window down to its plate
    -- (UI/FoldWindow.lua, a player asked, 2026-10-24).
    if ns.FoldWindow then
        ns.FoldWindow:Add(window, { key = "Main", onToggle = function(folded)
            if ns.PostPanel then ns.PostPanel:Reflow() end
            if not folded then UI:RefreshActiveTab() end
        end })
    end
    -- And left of it, the swap gem: it joins every Blackthornes addon into
    -- the one window (UI/SharedWindow.lua).
    if ns.SharedWindow and ns.SharedWindow.AddSwap then ns.SharedWindow.AddSwap(window, "tradeskills") end

    window:SetScript("OnDragStart", function(self)
        -- Still rising into place: land it first, or the opening would keep
        -- pulling the window back under the cursor.
        if ns.Motion then ns.Motion:Stop(self, "open", true) end
        self:StartMoving()
    end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        UI:SavePosition()

        -- The sell list gives way to this window rather than overlapping it,
        -- so it needs to know where the window came to rest.
        if ns.PostPanel then ns.PostPanel:Reflow() end
    end)

    -- Escape closes it, like every other panel in the game.
    tinsert(UISpecialFrames, "BlackthornesTSWindow")

    self.window = window
    -- Closed by itself inside the one window: the one window goes too.
    window:HookScript("OnHide", function(frame) TSTabs:Closed(frame) end)
    -- A tab picked while the window was out of sight is drawn now.
    window:HookScript("OnShow", function() TSTabs:DrawOnShow() end)

    self:BuildHeader()
    self:BuildFooter()
    self:BuildTabs()
    self:BuildSizeGrip()

    self:RestorePosition()

    return window
end

function UI:BuildHeader()
    local window = self.window

    -- The slim bar across the top (UI/Titanforged.lua, opts.slim) holds the
    -- portrait and the name on the left and the gems on the right corner;
    -- the scan button sits in it too, just left of the gems.
    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT", EDGE_PAD, -TITLE_TOP)
    header:SetPoint("TOPRIGHT", -EDGE_PAD, -TITLE_TOP)
    header:SetHeight(TITLE_BAR)

    -- Scan.
    --
    -- The button stays clickable even when a scan is not currently possible:
    -- a greyed-out control that cannot say why is worse than one that tells
    -- you to open the auction house. Its hover says why.
    local scanButton = Widgets.CreateButton(header, L["Scan Auctions"], function()
        UI:TriggerScan()
    end, { width = SCAN_BUTTON_WIDTH, height = SCAN_BUTTON_HEIGHT, primary = true })
    FitScanButton(scanButton)
    self.scanButton = scanButton
    self.header = header
    self:PlaceScanButton(false)

    -- Lists, left of Scan: the shopping lists away from the auction house
    -- (a player's report, 2026-11-28: they could only be changed there).
    local listsButton = Widgets.CreateButton(header, L["Lists"], function()
        if ns.ShoppingListsView and ns.ShoppingListsView.ToggleWindow then ns.ShoppingListsView:ToggleWindow() end
    end, { width = 64, height = SCAN_BUTTON_HEIGHT, tooltip = L["Make and change your shopping lists anywhere."] })
    -- Sized to its word, which runs longer in some languages.
    local listsWidth = listsButton.label and Theme.TextWidth and Theme.TextWidth(listsButton.label)
    if listsWidth then listsButton:SetWidth(math.max(64, math.ceil(listsWidth) + 24)) end
    listsButton:SetPoint("RIGHT", scanButton, "LEFT", -6, 0)
    self.listsButton = listsButton

    -- Per Day, left of Lists, while the Profit tab is up (moved from its
    -- filter row 2026-12-09, so Hide Camp Crafts could take its place).
    -- Still the profitShowsPerHour key.
    local perDay = Widgets.CreateSwitch(header, L["Per Day:"], function(checked)
        if ns.ProfitTab and ns.ProfitTab.SetPerDay then
            ns.ProfitTab.SetPerDay(checked)
        else
            ns.Config:Set("profitShowsPerHour", checked == true)
        end
    end, ns.Config:Get("profitShowsPerHour") == true)
    perDay:SetPoint("RIGHT", listsButton, "LEFT", -12, 0)
    perDay:Hide()
    self.perDaySwitch = perDay

    local progress = Widgets.CreateProgressBar(window)
    progress:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    progress:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    progress:Hide()
    self.progressBar = progress
end

--- How far in from the window's right edge the gems reach: the close gem on
--- the corner, then the fold gem, then the swap gem, each its own width.
function UI:GemRoom()
    local window = self.window
    local trim = window and rawget(window, "titan")
    if type(trim) ~= "table" then return 0 end
    local function Width(button)
        if type(button) ~= "table" then return 0 end
        local ok, width = pcall(button.GetWidth, button)
        return ok and type(width) == "number" and width or 0
    end
    local close = Width(rawget(trim, "closeButton"))
    local fold = rawget(window, "blackthornesFold")
    local room = 8 + close / 2
    for _, width in ipairs({ Width(type(fold) == "table" and fold.button or nil), Width(rawget(window, "blackthornesSwap")) }) do
        if width > 0 then room = room + width + 2 end
    end
    return room
end

--- Put the scan button in the title bar, just left of the gems; inside the
--- one window, where the gems are put away, at the right edge.
function UI:PlaceScanButton(bare)
    local button, header = self.scanButton, self.header
    if not (button and header) then return end
    local room = bare and EDGE_PAD or math.max(EDGE_PAD, self:GemRoom() + 8)
    local y = -(TITLE_TOP + TITLE_BAR / 2)
    -- The glass look (UI/GlassLook.lua) has its gems inside the corner, a
    -- size of their own: the button keeps its gap from them, in line.
    local Glass = ns.GlassLook
    local glass = (not bare and Glass and Glass.GemRoom) and Glass.GemRoom(self.window) or 0
    if glass > 0 then room, y = math.max(room, glass), Glass.GEM_Y end
    button:ClearAllPoints()
    button:SetPoint("RIGHT", self.window, "TOPRIGHT", -room, y)
end

--- The footer along the bottom: empty unless a scan runs (its progress) or
--- a click on Scan Auctions could not start one (why). The counts, the scan
--- age and the version used to live here; the owner cut them on 2026-12-04
--- (house rules pass). The scan age is on the Scan Auctions hover and the
--- version on the About page.
function UI:BuildFooter()
    local window = self.window

    local footer = CreateFrame("Frame", nil, window)
    footer:SetPoint("BOTTOMLEFT", EDGE_PAD + 4, FOOTER_BOTTOM)
    footer:SetPoint("BOTTOMRIGHT", -(EDGE_PAD + 4), FOOTER_BOTTOM)
    footer:SetHeight(FOOTER_HEIGHT)
    self.footer = footer

    local hint = Theme.CreateLabel(footer, "small", "warn", "RIGHT")
    hint:SetPoint("RIGHT", footer, "RIGHT", 0, 0)
    hint:SetWidth(380)
    pcall(hint.SetWordWrap, hint, false)
    self.scanHint = hint
end

--- Start or cancel a scan, explaining itself when it cannot.
function UI:TriggerScan()
    -- A scan still waiting its turn can be called off too.
    local scanner = ns.Scanner
    if scanner.isScanning or scanner.scanQueued or scanner.browseQueued then
        ns.Scanner:CancelScan()
        self:UpdateHeader()
        return
    end

    local allowed, reason = ns.Scanner:CanFullScan()
    if not allowed then
        if self.scanHint then
            self.scanHint:SetText(reason or L["cannot scan right now"])
        end
        ns.Print(reason or L["cannot scan right now"])
        return
    end

    ns.Scanner:StartFullScan()
    self:UpdateHeader()
end

function UI:BuildTabs()
    local window = self.window

    -- Each tab as wide as its own name, within the width of the window.
    -- Twelve tabs of one width were too narrow for "Disenchanting" and
    -- "Vendor Flips", whose names ran into their neighbours.
    local stripWidth = WINDOW_WIDTH - 2 * TAB_INSET

    local definitions = {}
    for _, tab in ipairs(self.tabOrder) do
        -- Settings is always last, flush right (the owner, 2026-10-27).
        definitions[#definitions + 1] = { key = tab.key, text = tab.text, right = tab.key == "settings" }
    end

    -- Hung below the window, as the game's own windows wear their tabs. The
    -- one showing reaches up over the rim and joins the window.
    local strip = Widgets.CreateTabStrip(window, definitions, function(key)
        UI:SelectTab(key)
    end, { width = stripWidth, hanging = true })
    strip:SetPoint("TOPLEFT", window, "BOTTOMLEFT", TAB_INSET, 0)
    self.tabStrip = strip
    -- In the glass look the tabs sit inside the window's glass.
    local Glass = ns.GlassLook
    local function Inside(row)
        if Glass and Glass.TabsInside then Glass.TabsInside(window, row, TAB_HANG) end
    end
    Inside(strip)

    local content = Theme.CreatePanel(window, "panel")
    content:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 0, -4)
    content:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -EDGE_PAD, FOOTER_BOTTOM + FOOTER_HEIGHT + 2)
    -- In the glass look the tabs sit on the window's own glass, with no
    -- sunk box round them.
    if Theme.Glass and Theme.Glass() == true then
        Theme.Bare(content)
    else
        Theme.Recess(content)
    end
    self.content = content

    for _, tab in ipairs(self.tabOrder) do
        local container = CreateFrame("Frame", nil, content)
        container:SetPoint("TOPLEFT", 1, -1)
        container:SetPoint("BOTTOMRIGHT", -1, 1)
        container:Hide()

        tab.container = container
    end

    -- At the auction house the one window wears its own row of tabs
    -- (the owner, 2026-10-30): Auction House first, holding the drawer,
    -- then what helps there, Settings last. TSTabs:Settle swaps the rows.
    local ahDefinitions = { { key = "auctionhouse", text = L["Auction House"] } }
    for _, key in ipairs(self:EveryTab(UI.AUCTION_TABS)) do
        local tab = self.tabs[key]
        if tab then
            ahDefinitions[#ahDefinitions + 1] = { key = key, text = tab.text, right = key == "settings" }
        end
    end
    local ahStrip = Widgets.CreateTabStrip(window, ahDefinitions, function(key)
        UI:SelectTab(key)
    end, { width = stripWidth, hanging = true })
    ahStrip:SetPoint("TOPLEFT", window, "BOTTOMLEFT", TAB_INSET, 0)
    ahStrip:Hide()
    self.ahTabStrip = ahStrip
    Inside(ahStrip)

    local ahContainer = CreateFrame("Frame", nil, content)
    ahContainer:SetPoint("TOPLEFT", 1, -1)
    ahContainer:SetPoint("BOTTOMRIGHT", -1, 1)
    ahContainer:Hide()
    self.ahContainer = ahContainer
    -- Not in tabOrder, so only the auction house row offers it.
    self.tabs.auctionhouse = { key = "auctionhouse", text = L["Auction House"], container = ahContainer }

    -- The same for the profession window and the mailbox (the owner said
    -- build it, 2026-11-16): docked there, the one window wears a row with
    -- the craft pane as its Crafting tab, or the mail list as its Mail tab.
    self.dockStrips, self.dockContainers = {}, {}
    for place, dock in pairs(UI.DOCK_TABS) do
        local defs = { { key = dock.key, text = dock.text } }
        for _, key in ipairs(self:EveryTab(dock.tabs)) do
            local tab = self.tabs[key]
            if tab then defs[#defs + 1] = { key = key, text = tab.text, right = key == "settings" } end
        end
        local dockStrip = Widgets.CreateTabStrip(window, defs, function(key)
            UI:SelectTab(key)
        end, { width = stripWidth, hanging = true })
        dockStrip:SetPoint("TOPLEFT", window, "BOTTOMLEFT", TAB_INSET, 0)
        dockStrip:Hide()
        self.dockStrips[place] = dockStrip
        Inside(dockStrip)
        local holder = CreateFrame("Frame", nil, content)
        holder:SetPoint("TOPLEFT", 1, -1)
        holder:SetPoint("BOTTOMRIGHT", -1, 1)
        holder:Hide()
        self.dockContainers[place] = holder
        self.tabs[dock.key] = { key = dock.key, text = dock.text, container = holder }
    end
end

-- Docked beside the profession window or the mailbox, Tradeskills' row:
-- the panel that used to hang beside the game's window first, then what
-- helps there, then every other tab, Settings last. `panel` names the module that moves in
-- (its IntoOne and OutOfOne). The tab names wait for the owner's yes.
UI.DOCK_TABS = {
    profession = { key = "crafting", text = L["Crafting"], panel = "CraftPanel",
        tabs = { "queue", "profit", "prices", "settings" } },
    mail = { key = "mail", text = L["Mail"], panel = "QueueMailPanel",
        tabs = { "queue", "prices", "settings" } },
}

--- A dock row's tabs: the ones that help there first, in their order, then
--- every other tab in the usual order, Settings last. Every tab stays a
--- click away wherever the window docks (a player's report, 2026-11-17:
--- with the auction house and the profession window both open, Favors and
--- Writs and Sales could not be reached).
function UI:EveryTab(first)
    local keys, seen = {}, { settings = true }
    for _, key in ipairs(first or {}) do
        if not seen[key] then
            seen[key] = true
            keys[#keys + 1] = key
        end
    end
    for _, tab in ipairs(self.tabOrder) do
        if not seen[tab.key] then
            seen[tab.key] = true
            keys[#keys + 1] = tab.key
        end
    end
    keys[#keys + 1] = "settings"
    return keys
end

--- The strip showing now: the auction house's, a dock place's, or the usual.
function UI:ActiveStrip()
    if TSTabs.atAuction and self.ahTabStrip then return self.ahTabStrip end
    local dock = TSTabs.atDock and self.dockStrips and self.dockStrips[TSTabs.atDock]
    return dock or self.tabStrip
end

-- The tabs beside Auction House while the one window sits at the auction
-- house, in this order. Every other tab follows them (UI:EveryTab).
UI.AUCTION_TABS = { "prices", "profit", "queue", "disenchanting", "deals", "settings" }

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

-- Tabs that were folded into others (a player's idea, 2026-10-07). A saved
-- last tab, or a call, naming one of them opens where it went.
UI.MOVED_TABS = {
    enchanting = "profit",
    vendorflips = "deals",
    -- Posting is the drawer's Sell list now; a window left on the old Post
    -- tab opens on Profit.
    post = "profit",
    -- Stats is the Prices tab's Stats view now (2026-10-29).
    stats = "prices",
}

--- Build what a tab holds, the first time it is picked. All of them built
--- at login made every login wait for tabs most players never open
--- (measured 2026-12-21: 205 ms, 48 without them).
function UI:NeedTab(key)
    local tab = self.tabs[key]
    if not tab or tab.built or not tab.container or not tab.build then return end
    tab.built = true
    tab.build(tab.container)
end

function UI:SelectTab(key)
    key = UI.MOVED_TABS[key] or key
    local tab = self.tabs[key]
    if not tab then return end
    self:NeedTab(key)
    -- A tab that opens a window of its own (Settings, the one Settings
    -- window): the tab showing stays up and lit.
    if tab.opensWindow then
        tab.opensWindow()
        local strip = self.ActiveStrip and self:ActiveStrip()
        if strip and self.activeTab then strip:Select(self.activeTab) end
        return
    end

    for _, other in ipairs(self.tabOrder) do
        if other.container then
            other.container:SetShown(other.key == key)
        end
    end
    if self.ahContainer then self.ahContainer:SetShown(key == "auctionhouse") end
    local docked = false
    for place, holder in pairs(self.dockContainers or {}) do
        local mine = UI.DOCK_TABS[place].key == key
        holder:SetShown(mine)
        docked = docked or mine
    end

    self.activeTab = key
    local strip = self:ActiveStrip()
    strip:Select(key)
    self:ShowPerDay(key == "profit")

    -- The Auction House, Crafting and Mail tabs are only there while docked
    -- at their place, so none is the tab the window opens on next time.
    if ns.db and key ~= "auctionhouse" and not docked then ns.db.lastTab = key end

    -- Opening for the profession window, the mailbox or the auction house,
    -- the tab that place brings in takes over a frame later: the tab picked
    -- now is drawn only if it is still up then (TSTabs:HoldDraw).
    if TSTabs:HoldDraw(key) then return end
    UI.drawHeld = nil
    UI:DrawTab(tab)
end

--- The top bar's Per Day switch shows on the Profit tab only, set from
--- the saved choice each time it shows.
function UI:ShowPerDay(shown)
    local switch = self.perDaySwitch
    if not switch then return end
    if shown and switch.SetChecked then
        switch:SetChecked(ns.Config:Get("profitShowsPerHour") == true)
    end
    switch:SetShown(shown and true or false)
end

--- Draw a tab that was just picked.
function UI:DrawTab(tab)
    if tab.onShow then tab.onShow() end

    -- A tab whose onShow is its refresh (Settings) drew itself twice here.
    -- refreshPicked is a tab's lighter redraw for this moment (Profit ranks
    -- across frames). And one build of the queue's costs and shopping list
    -- for the whole redraw, as every other redraw has (Queue:Keeping).
    local redraw = tab.refreshPicked or tab.refresh
    if redraw and redraw ~= tab.onShow then
        if ns.Queue and ns.Queue.Keeping then
            ns.Queue:Keeping(redraw)
        else
            redraw()
        end
    end
end

function UI:UpdateHeader()
    if not self.scanButton then return end

    -- A sweep stopped at the page limit counts as a scan here. On a big
    -- auction house every sweep stops there, and "never scanned" was wrong.
    local lastScan, capped = ns.Prices:GetLastScan()
    local scanText = L["Never scanned."]
    if lastScan then
        local ago = Util.FormatAgeAgo(time() - lastScan)
        scanText = capped and L.Format("Scanned %s. It stopped at the page limit.", ago)
            or L.Format("Scanned %s.", ago)
    end

    local scanner = ns.Scanner
    if scanner.isScanning or scanner.scanQueued or scanner.browseQueued then
        -- A scan waiting its turn is cancelled by this button too, so it
        -- says so rather than offering to start one.
        self.scanButton:SetText(L["Cancel Scan"])
        FitScanButton(self.scanButton)
        self.scanButton.tooltipText = L["Stop the running scan"]
        -- The progress ("Scanning 42%") lives here while a scan runs, and
        -- clearing it on this five-second tick made it blink out.
        if not scanner.isScanning then
            self.scanHint:SetText("|c" .. ns.COLORS.warn .. L["Waiting to start"] .. "|r")
        else
            -- The progress line starts with the same word ("Scanning 42%").
            local scanning = L["Scanning"]
            if (self.scanHint:GetText() or ""):sub(1, #scanning) ~= scanning then
                self.scanHint:SetText(scanning)
            end
        end
    else
        self.scanButton:SetText(L["Scan Auctions"])
        FitScanButton(self.scanButton)

        -- The button stays live and its hover says why it can't scan, and
        -- how old the last scan is. The reason shows in the footer only
        -- after a click (TriggerScan), and goes once a scan can run.
        local allowed, reason = ns.Scanner:CanFullScan()
        self.scanButton.tooltipText = allowed and scanText
            or ((reason or L["cannot scan right now"]) .. "\n" .. scanText)

        if allowed then self.scanHint:SetText("") end
    end
end

function UI:SetScanProgress(fraction)
    if self.progressBar then
        self.progressBar:Show()
        self.progressBar:SetProgress(fraction)
    end

    -- The auction house bar reads the scanner's own state for its progress,
    -- so it only needs telling that something moved.
    self:RefreshAuctionStatus()

    if self.scanHint then
        self.scanHint:SetText(L.Format("Scanning %d%%", math.floor((fraction or 0) * 100)))
    end
end

--- @param result nil when the scan was cancelled or gave up; on a finished
--- scan, { items = how many prices it recorded }.
function UI:OnScanComplete(result)
    -- Fresh prices: the drawer's Auctions view judges undercuts again.
    if ns.MyAuctions then ns.MyAuctions.version = (ns.MyAuctions.version or 0) + 1 end

    if self.progressBar then self.progressBar:Hide() end
    if self.scanHint then self.scanHint:SetText("") end

    if result then
        self:CelebrateScan(result)

        -- Other addons that asked to hear about it (Prices:WatchScans).
        if ns.Prices and ns.Prices.ScanFinished then ns.Prices:ScanFinished(result) end

        -- A moment later, so its chime does not land on the scan's own.
        if ns.Disenchant and C_Timer and C_Timer.After then
            C_Timer.After(1.5, function()
                -- A few items a frame, not every priced item in one.
                if ns.Disenchant.AnnounceDealsSoon then
                    ns.Disenchant:AnnounceDealsSoon()
                else
                    ns.Disenchant:AnnounceDeals()
                end
            end)
        end
        -- Not while the flips are put away (UI/Tab_Deals.lua).
        if UI.DEALS_SHOW_FLIPS and ns.VendorFlips and C_Timer and C_Timer.After then
            C_Timer.After(3, function() ns.VendorFlips:AnnounceDeals() end)
        end
    end

    self:UpdateAuctionButton()
    self:UpdateHeader()
    self:RefreshActiveTab()

    -- The new prices in the drawer, which plays the Sale Total's count-up.
    if result and ns.PostPanel and ns.PostPanel.Refresh then ns.PostPanel:Refresh() end
end

function UI:OnRecipesUpdated()
    ns.Cost:InvalidateIndex()
    self:UpdateHeader()
    self:RefreshActiveTab()

    -- The craft pane lists what the profession window is showing, and the
    -- cache it reads from fills in over several frames after that window opens.
    if ns.CraftPanel then ns.CraftPanel:RequestRefresh() end
end

--- What you have listed on the auction house has changed.
--
-- Kept apart from OnInventoryUpdated because nothing in the bags moved, and
-- because the craft pane needs telling. The pane ranks crafts by how many you
-- already hold and hides the ones at their limit, so a reading taken when the
-- auction house opened is no use to it if it is never told the number changed.
function UI:OnAuctionsUpdated()
    self:RefreshActiveTab()
    self:UpdateHeader()

    if ns.CraftPanel then ns.CraftPanel:RequestRefresh() end
end

function UI:OnInventoryUpdated()
    -- One build of the queue's costs and shopping list for the whole
    -- redraw (Queue:Keeping). The bags or coins moved by themselves, so
    -- the tab may build over frames (RefreshActiveTabOverFrames).
    if ns.Queue and ns.Queue.Keeping then
        ns.Queue:Keeping(self.RefreshActiveTabOverFrames, self)
    else
        self:RefreshActiveTabOverFrames()
    end

    -- Crafting something new changes what there is to list.
    if self.postButton and self.postButton:IsVisible() then
        self:UpdatePostButton()
    end

    -- And changes how many of each craft the materials still cover.
    if ns.CraftPanel then ns.CraftPanel:RequestRefresh() end

    -- And, at the bank, what the queue still needs from it.
    if ns.TakeMaterials then ns.TakeMaterials:Changed() end
end

function UI:RefreshActiveTab()
    if not self.window or not self.window:IsShown() then return end

    local tab = self.tabs[self.activeTab]
    if tab and tab.refresh then tab.refresh() end
end

--- Redraw the tab up for something the game did by itself: loot, coins, a
--- craft landing in the bags. Every loot with the Profit or Level Up tab
--- up worked the whole list out again in one frame (a hitch each time,
--- found 2026-12-04). A tab with a lighter redraw (refreshPicked) keeps
--- the rows it shows, works the list out a few rows a frame and then
--- draws, as it does when it is picked. A click or a setting still calls
--- RefreshActiveTab and answers at once.
function UI:RefreshActiveTabOverFrames()
    if not self.window or not self.window:IsShown() then return end

    local tab = self.tabs[self.activeTab]
    local redraw = tab and (tab.refreshPicked or tab.refresh)
    if redraw then redraw() end
end

--------------------------------------------------------------------------------
-- Position
--------------------------------------------------------------------------------

--- Which remembered position applies right now.
--
-- Centred is the right place for this window when it is the only thing on
-- screen, and the wrong place the moment the auction house is open: it lands
-- on top of Blizzard's window and the sell list docked beside it. So there are
-- two positions. Dragging the window while the auction house is open moves
-- only the auction-house one, and the everyday position is left alone.
function UI:PositionKey()
    if ns.Scanner and ns.Scanner.isAuctionHouseOpen then
        return "auctionWindowPosition"
    end

    return "windowPosition"
end

function UI:SavePosition()
    if not ns.db or not self.window or TSTabs.area then return end

    local point, _, relativePoint, x, y = self.window:GetPoint()

    -- The offsets are in the window's own units, which change with its
    -- size, so the size they were taken at goes with them.
    ns.db[self:PositionKey()] = { point = point, relativePoint = relativePoint,
        x = x, y = y, scale = self.window:GetScale() }
end

--- @param key string|nil which slot to restore; defaults to the current state.
-- The auction house close handler passes its slot explicitly: Scanner clears
-- isAuctionHouseOpen on the same event, and which handler runs first is not
-- ours to decide.
function UI:RestorePosition(key)
    if not self.window or TSTabs.area then return end

    key = key or self:PositionKey()

    local position = ns.db and ns.db[key]

    -- Still rising into place from opening: land that first, or its last
    -- steps would put the window back where it was before this move.
    if ns.Motion then ns.Motion:Stop(self.window, "open", true) end

    self.window:ClearAllPoints()

    if position then
        -- Saved at another size (or before there were sizes, at 1): the same
        -- spot on the screen, in the units of the size it is now.
        local factor = UI.PositionFactor(position.scale, self.window:GetScale())
        self.window:SetPoint(position.point or "CENTER", UIParent,
            position.relativePoint or "CENTER", (position.x or 0) * factor, (position.y or 0) * factor)
    elseif key == "auctionWindowPosition" then
        -- Never dragged at the auction house before: the bottom right corner.
        -- The auction window owns the left of the screen and the sell list the
        -- strip beside it, so this is the largest clear space there is.
        -- Raised by the tabs hanging below it, so they stay on the screen.
        self.window:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",
            -AUCTION_LAYOUT_INSET, AUCTION_LAYOUT_INSET + TAB_HANG)
    else
        self.window:SetPoint("CENTER")
    end
end

--- How much to multiply a saved offset by, taken at `saved` size and put
--- back at `now`.
function UI.PositionFactor(saved, now)
    saved = tonumber(saved) or 1
    now = tonumber(now) or 1
    if saved <= 0 or now <= 0 then return 1 end
    return saved / now
end

--- Every window Tradeskills keeps a place for goes back to where it starts
--- (a player's window slid off the screen, 2026-11-11): the main window's
--- everyday and auction house spots, the gold bar, My Auctions, the arrow
--- and Your Way There. Sizes are kept. The auction sell list keeps no place
--- of its own; left up away from the auction house it is put away, and at
--- the auction house it docks beside the game's window again.
function UI:ResetWindowPlaces()
    if not ns.db then return end
    ns.db.windowPosition, ns.db.auctionWindowPosition = nil, nil
    ns.db.postPanelSpot = nil
    if ns.PostPanel then ns.PostPanel.dockedTo = nil end
    if self.window and not TSTabs.area then pcall(self.RestorePosition, self) end

    if ns.GoldGoalUI and ns.GoldGoalUI.ResetPlace then pcall(ns.GoldGoalUI.ResetPlace, ns.GoldGoalUI) end
    if ns.AuctionTrackerUI and ns.AuctionTrackerUI.ResetPlace then
        pcall(ns.AuctionTrackerUI.ResetPlace, ns.AuctionTrackerUI)
    end

    ns.db.wayArrowX, ns.db.wayArrowY = nil, nil
    if ns.WayArrowUI and ns.WayArrowUI.frame then pcall(ns.WayArrowUI.RestorePosition, ns.WayArrowUI) end

    ns.db.travelCardX, ns.db.travelCardY = nil, nil
    if ns.TravelCard and ns.TravelCard.frame then pcall(ns.TravelCard.RestorePlace, ns.TravelCard) end

    local panel = ns.PostPanel
    if panel and panel.frame then
        if ns.Scanner and ns.Scanner.isAuctionHouseOpen then
            if panel.Attach then pcall(panel.Attach, panel) end
        elseif panel.Hide then
            pcall(panel.Hide, panel)
        end
    end
end

--- Window Spots: Set Default (a player asked, the owner said build it,
--- 2026-11-12): every Blackthornes window loaded goes back where it started,
--- through the shared window's ResetAllSpots, which runs each addon's own
--- reset. Without it, only Tradeskills' windows.
function UI:ResetAllWindows()
    local shared = ns.SharedWindow
    if shared and shared.ResetAllSpots then shared.ResetAllSpots()
    else self:ResetWindowPlaces() end
    ns.Print(L["Every window is back in its first spot."])
end
if ns.SharedWindow and ns.SharedWindow.AddSpotReset then
    ns.SharedWindow.AddSpotReset("Tradeskills", function() UI:ResetWindowPlaces() end)
end

--------------------------------------------------------------------------------
-- Window size
--------------------------------------------------------------------------------

--- A size kept within bounds and to a whole percent.
function UI.ClampScale(value)
    value = tonumber(value)
    if not value or value ~= value then return 1 end

    value = math.max(SCALE_MIN, math.min(SCALE_MAX, value))
    return math.floor(value * 100 + 0.5) / 100
end

--- The largest size at which the whole window, its portrait, plate and
--- hanging tabs, still fits on the screen. The smallest size if it cannot
--- be measured, never anything larger than SCALE_MAX.
function UI.FitScale()
    local ok, width, height = pcall(function()
        return UIParent:GetWidth(), UIParent:GetHeight()
    end)
    if not ok or type(width) ~= "number" or type(height) ~= "number"
        or width <= 0 or height <= 0 then
        return SCALE_MAX
    end

    -- The portrait reaches 20 past the top left, the tabs TAB_HANG below.
    local fit = math.min(width / (WINDOW_WIDTH + 30), height / (WINDOW_HEIGHT + 20 + TAB_HANG + 10))
    return math.max(SCALE_MIN, math.min(SCALE_MAX, math.floor(fit * 100) / 100))
end

--- The size the window is drawn at: the saved one, kept on the screen.
function UI:GetWindowScale()
    local saved = ns.Config and ns.Config:Get("windowScale")
    return math.min(UI.ClampScale(saved or 1), UI.FitScale())
end

--- The name of a size, "Small (80%)", or "87%" for one dragged to.
function UI.ScaleText(scale)
    local percent = math.floor((tonumber(scale) or 1) * 100 + 0.5)
    for _, size in ipairs(UI.SIZES) do
        if math.floor(size.scale * 100 + 0.5) == percent then
            return ("%s (%d%%)"):format(size.text, percent)
        end
    end
    return ("%d%%"):format(percent)
end

--- Draw the window at `scale` (from a stored or typed value) with its top
--- left corner where it was, so it grows and shrinks toward the bottom
--- right, as it does from the grip.
function UI:ApplyScale(scale)
    local window = self.window
    if not window or TSTabs.area then return end

    scale = math.min(UI.ClampScale(scale or self:GetWindowScale()), UI.FitScale())

    local old = window:GetScale()
    if type(old) ~= "number" or old <= 0 then old = 1 end
    if math.abs(old - scale) < 0.001 then return end

    -- Still rising into place from opening: land it, or the last steps of
    -- the opening would put back the point it had at the old size.
    if ns.Motion then ns.Motion:Stop(window, "open", true) end

    local left, top = window:GetLeft(), window:GetTop()
    window:SetScale(scale)

    if type(left) == "number" and type(top) == "number" then
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / scale, top * old / scale)
        self:SavePosition()
    end

    if ns.PostPanel then ns.PostPanel:Reflow() end
end

--- Save a size and draw the window at it. Returns the size it ended up at.
function UI:SetWindowScale(value)
    local scale = UI.ClampScale(value)
    if ns.Config then ns.Config:Set("windowScale", scale) end
    self:ApplyScale(scale)

    -- The Settings window shows the size; keep it in step when it is open.
    if self.RefreshSettings then self:RefreshSettings() end

    return math.min(scale, UI.FitScale())
end

--- The grip below the bottom right corner: drag it to make the window
--- bigger or smaller, right-click it for the normal size.
function UI:BuildSizeGrip()
    local window = self.window

    local grip = Theme.CreatePanel(window, "panel", "borderLit")
    grip:SetSize(GRIP_SIZE, GRIP_SIZE)
    grip:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -6, -3)
    grip:SetFrameLevel((window:GetFrameLevel() or 0) + 20)
    grip:EnableMouse(true)
    Theme.TopSheen(grip)
    -- In the glass look the grip is bare gold dots, with no box.
    if Theme.Glass and Theme.Glass() == true then Theme.Bare(grip) end
    self.sizeGrip = grip

    -- Six gold dots in a stair down to the bottom right corner, the shape
    -- every resizable window in the game wears, drawn from plain colour so
    -- it needs no texture file.
    local dots = {}
    for row = 0, 2 do
        for column = 2 - row, 2 do
            local dot = grip:CreateTexture(nil, "ARTWORK")
            dot:SetSize(3, 3)
            dot:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -3 - (2 - column) * 5, 3 + (2 - row) * 5)
            dot:SetColorTexture(Theme.Unpack("accent"))
            dots[#dots + 1] = dot
        end
    end

    local function Light(on)
        Theme.SetBorderColor(grip, on and "accent" or "borderLit")
        for _, dot in ipairs(dots) do
            dot:SetColorTexture(Theme.Unpack(on and "accentHi" or "accent"))
        end
    end

    local function Track(self)
        local cx, cy = GetCursorPosition()
        local uiScale = UIParent:GetEffectiveScale()
        if not cx or not uiScale or uiScale <= 0 then return end
        cx, cy = cx / uiScale, cy / uiScale

        -- Where the corner would be for the cursor to sit on the grip as it
        -- did when the drag began, then the size that puts it there: the
        -- width's and the height's answers averaged, so a drag in any
        -- direction off the diagonal still feels right.
        local width = cx - self.grabX - self.anchorLeft
        local height = self.anchorTop - (cy + self.grabY)
        local scale = UI.ClampScale((width / WINDOW_WIDTH + height / WINDOW_HEIGHT) / 2)
        scale = math.min(scale, self.fit)

        if math.abs(scale - (window:GetScale() or 1)) < 0.005 then return end

        window:SetScale(scale)
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", self.anchorLeft / scale, self.anchorTop / scale)

        if GameTooltip:IsOwned(self) then
            GameTooltip:SetText(UI.ScaleText(scale), Theme.Unpack("accentHi"))
            GameTooltip:Show()
        end
    end

    local function StopSizing(self)
        if not self.sizing then return end
        self.sizing = false
        self:SetScript("OnUpdate", nil)

        if ns.Config then ns.Config:Set("windowScale", UI.ClampScale(window:GetScale())) end
        UI:SavePosition()
        if ns.PostPanel then ns.PostPanel:Reflow() end
        if UI.RefreshSettings then UI:RefreshSettings() end
    end

    grip:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" then
            UI:SetWindowScale(1)
            return
        end
        if button ~= "LeftButton" then return end

        if ns.Motion then ns.Motion:Stop(window, "open", true) end

        local scale = window:GetScale() or 1
        local left, top = window:GetLeft(), window:GetTop()
        local cx, cy = GetCursorPosition()
        local uiScale = UIParent:GetEffectiveScale()
        if not (left and top and cx and uiScale and uiScale > 0) then return end

        -- All in the screen's units (UIParent's), which do not change as
        -- the window's own scale does.
        self.anchorLeft, self.anchorTop = left * scale, top * scale
        self.grabX = cx / uiScale - (self.anchorLeft + WINDOW_WIDTH * scale)
        self.grabY = (self.anchorTop - WINDOW_HEIGHT * scale) - cy / uiScale
        self.fit = UI.FitScale()

        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)

        self.sizing = true
        self:SetScript("OnUpdate", Track)
    end)
    grip:SetScript("OnMouseUp", StopSizing)
    grip:SetScript("OnHide", StopSizing)

    grip:SetScript("OnEnter", function(self)
        Light(true)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(UI.ScaleText(window:GetScale()), Theme.Unpack("accentHi"))
        GameTooltip:AddLine(L["Drag to make the window bigger or smaller."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Right-click to go back to the normal size."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function(self)
        Light(false)
        GameTooltip:Hide()
    end)

    return grip
end

--- "small", "normal", "large", "80", "80%" or "0.8" as a size, or nil.
function UI.ParseSize(text)
    text = (text or ""):lower():gsub("%s", ""):gsub("%%$", "")
    if text == "" then return nil end

    for _, size in ipairs(UI.SIZES) do
        if size.key == text then return size.scale end
    end

    local number = tonumber(text)
    if not number or number <= 0 then return nil end

    -- 80 means 80%; 0.8 means the same.
    if number > 5 then number = number / 100 end
    return number
end

if ns.RegisterCommand then
    ns.RegisterCommand("size", L["how big the window is: /bts size [small|normal|large|50-150%]"], function(args)
        local scale = UI.ParseSize(args)
        if not scale then
            ns.Print(L.Format("the window is at %s. Change it with /bts size small, normal, large or a percent from %d%% to %d%%, or drag the corner below its bottom right.",
                UI.ScaleText(UI:GetWindowScale()), math.floor(SCALE_MIN * 100 + 0.5), math.floor(SCALE_MAX * 100 + 0.5)))
            return
        end

        local now = UI:SetWindowScale(scale)
        ns.Print(L.Format("window size: %s.", UI.ScaleText(now)))
    end)

    ns.RegisterCommand("windows", L["put every Blackthornes window back where it started (reset)"], function(arg)
        arg = ((arg or ""):match("^%s*(.-)%s*$") or ""):lower()
        if arg == "reset" then UI:ResetAllWindows()
        else ns.Print(L["Type /bts windows reset to put every window back in its first spot."]) end
    end)
    -- The older word still works.
    ns.RegisterCommand("resetwindows", L["put every Blackthornes window back where it started (reset)"], function()
        UI:ResetAllWindows()
    end)
end

--------------------------------------------------------------------------------
-- Show / hide
--------------------------------------------------------------------------------

function UI:Show()
    self:Build()
    UI:AskedAtAuction()
    -- With "One Window:" ticked, it opens in the one window instead.
    if TSTabs:Route() then return end

    local opening = not self.window:IsShown()
    self.window:Show()
    -- Asked for again while folded: open it full.
    if ns.FoldWindow then ns.FoldWindow:Unfold(self.window) end

    -- In front of the craft queue pane and the sell list, which share its
    -- strata: the window just asked for is the one wanted on top (a
    -- screenshot, 2026-10-04: the craft queue drawn across it).
    if self.window.Raise then self.window:Raise() end

    local last = ns.db and ns.db.lastTab
    last = last and (UI.MOVED_TABS[last] or last)
    if last and not (self.tabs[last] and not self.tabs[last].opensWindow) then last = nil end
    self:SelectTab(self.activeTab or last or self.tabOrder[1].key)
    self:UpdateHeader()

    if ns.PostPanel then ns.PostPanel:Reflow() end

    -- Fades up into place with its glow flaring, as Farmer's windows open,
    -- and a light runs round the portrait. After the reflow, so it rises
    -- from wherever it is going to sit.
    if opening and not TSTabs.area and ns.Motion then ns.Motion:Open(self.window) end
    if opening and not TSTabs.area and ns.Titanforged then ns.Titanforged:Opened(self.window) end

    -- The Welcome card, the first time this character opens the window
    -- (UI/Welcome.lua, 2026-10-20).
    if opening and ns.WelcomeUI then pcall(ns.WelcomeUI.MaybeShow, ns.WelcomeUI) end
end

function UI:Hide()
    -- Closed mid-opening: drawn in full and back in its place for next time.
    if self.window and ns.Motion then ns.Motion:Settle(self.window) end
    if self.window then self.window:Hide() end

    -- Hidden, so the sell list can have its full height back.
    if ns.PostPanel then ns.PostPanel:Reflow() end
end

-- Names for Bindings.xml, shown under Options, Keybindings, AddOns (a player's
-- request, 2026-10-02). The Disenchant key clicks the same secure button the
-- Deals and Profit tabs put over their Disenchant buttons, so it
-- works while one of those tabs shows a picked item, as the button does.
_G.BINDING_HEADER_BLACKTHORNESTS = "Blackthornes Tradeskills"
_G.BINDING_CATEGORY_BLACKTHORNESTS = _G.BINDING_HEADER_BLACKTHORNESTS
_G.BINDING_NAME_BLACKTHORNESTS_TOGGLE = L["Open or close the window"]
_G["BINDING_NAME_CLICK BlackthornesTSDisenchant:LeftButton"] = L["Disenchant the picked item"]
-- The Snipe key buys the top find, as a click on its gold button does. A key
-- press counts as the player's own action, so the buy goes through.
_G.BINDING_NAME_BLACKTHORNESTS_SNIPEBUY = L["Snipe: Buy Top"]
-- Buy One on the Disenchanting tab, as a click on its button does.
_G.BINDING_NAME_BLACKTHORNESTS_DEBUYNEXT = L["Disenchanting: Buy Next"]

function UI:Toggle()
    self:Build()

    if self.window:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

--------------------------------------------------------------------------------
-- Auction house attachment
--------------------------------------------------------------------------------

-- Candidate globals for Blizzard's auction window. Forever is a retail client,
-- so AuctionHouseFrame is expected, but the name is not worth assuming.
local AUCTION_FRAME_NAMES = { "AuctionHouseFrame", "AuctionFrame" }

--- Locate Blizzard's auction window, whatever it is called on this client.
function UI:FindAuctionFrame()
    for _, name in ipairs(AUCTION_FRAME_NAMES) do
        local frame = _G[name]

        -- Guard against a global that exists but is not a frame.
        if type(frame) == "table" and frame.GetObjectType then
            local ok = pcall(frame.GetObjectType, frame)
            if ok then return frame, name end
        end
    end
end

--- The strip of addon controls at the top of the sell list.
--
-- Scan and Post Crafted used to sit on a bar of their own on the auction
-- window's top edge, a second loose piece beside the sell list. The owner's
-- mockup (2026-10-13) put them in the sell list's header instead, so the
-- auction house has one Tradeskills drawer beside it: this strip is that
-- header, with what is ready to sell and the scan's status on the left and
-- the two buttons on the right. The sell list places it (PostPanel:PlaceBar).
function UI:GetAuctionBar()
    if self.auctionBar then return self.auctionBar end

    -- Inside the sell list, so it shows, hides, folds and layers with it.
    local parent = UIParent
    local panel = ns.PostPanel
    if panel and type(panel.Build) == "function" then
        local ok, frame = pcall(panel.Build, panel)
        if ok and frame then parent = frame end
    end

    -- Building the sell list asks for this bar for its header, so the bar
    -- may have been made just now, inside that call. That one is the
    -- header: a second would carry Scan and Post Crafted where nothing
    -- shows them.
    if self.auctionBar then return self.auctionBar end

    local bar = CreateFrame("Frame", "BlackthornesTSAuctionBar", parent)
    bar:SetSize(AUCTION_BAR_WIDTH, AUCTION_BAR_HEIGHT)

    -- Mouse-catching: a click meant for a button should never fall through
    -- the gaps onto whatever is behind the bar.
    bar:EnableMouse(true)
    bar:Hide()

    -- Drawn as the house title strip (UI/Collapse.lua's), so the sell list
    -- reads as one window with one header.
    Theme.Fill(bar, "header")
    Theme.TopSheen(bar, 0.07)
    Theme.AccentStripe(bar, 3)
    local rule = Theme.CreateDivider(bar, "borderLit")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")

    local left = AUCTION_BAR_TEXT_LEFT

    -- What is ready to sell and what it is worth (PostPanel:Refresh).
    local title = Theme.CreateLabel(bar, "small", "accent")
    title:SetPoint("TOPLEFT", bar, "TOPLEFT", left, -8)
    title:SetWidth(AUCTION_BAR_WIDTH - left - AUCTION_BAR_PAD)
    title:SetWordWrap(false)
    title:SetText(L["Ready to sell"])
    bar.title = title

    -- One line under the name: when the last scan was, or what the running
    -- scan is doing. As wide as the bar until the buttons arrive and take
    -- their share (AttachPostButton), so it can be measured from the start.
    local status = Theme.CreateLabel(bar, "tiny", "muted")
    status:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    status:SetWidth(AUCTION_BAR_WIDTH - left - AUCTION_BAR_PAD)
    status:SetWordWrap(false)
    bar.status = status

    -- When the line had to be shortened to fit, the whole of it is a hover
    -- away.
    bar:SetScript("OnEnter", function(frame)
        if not frame.statusFull then return end
        GameTooltip:SetOwner(frame, "ANCHOR_BOTTOM")
        GameTooltip:SetText(frame.statusFull, 1, 1, 1, 1, true)
        GameTooltip:Show()
        frame.statusTip = true
    end)
    bar:SetScript("OnLeave", function(frame)
        if not frame.statusTip then return end
        frame.statusTip = nil
        GameTooltip:Hide()
    end)

    -- The scan's progress, along the bottom of the text column. Shown only
    -- while a scan runs, and for a moment after one finishes.
    local progress = Widgets.CreateProgressBar(bar)
    progress:SetHeight(4)
    progress:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", left, 7)
    progress:Hide()
    bar.progress = progress

    -- While there is nothing to measure yet (the scan is waiting its turn, or
    -- waiting for the quick scan to answer), a glint runs along the track so
    -- the bar still reads as busy.
    local glint = progress:CreateTexture(nil, "OVERLAY")
    glint:SetSize(28, 2)
    glint:SetColorTexture(1, 0.92, 0.65, 0.8)
    glint:Hide()
    bar.glint = glint

    -- A gold wash over the whole bar that fades out when a scan finishes.
    local flash = bar:CreateTexture(nil, "OVERLAY")
    flash:SetAllPoints()
    flash:SetColorTexture(Theme.Unpack("accent"))
    flash:SetBlendMode("ADD")
    flash:SetAlpha(0)
    bar.flash = flash

    local sinceRefresh, glintAt = 0, 0

    bar:SetScript("OnUpdate", function(frame, elapsed)
        if frame.flashLeft and frame.flashLeft > 0 then
            frame.flashLeft = math.max(0, frame.flashLeft - elapsed)
            flash:SetAlpha(0.35 * frame.flashLeft)
        end

        if glint:IsShown() then
            local span = math.max(1, progress:GetWidth() - glint:GetWidth() - 2)
            glintAt = (glintAt + elapsed * 90) % span
            glint:ClearAllPoints()
            glint:SetPoint("LEFT", progress, "LEFT", 1 + glintAt, 0)
        end

        -- The scanner is read a few times a second rather than every frame.
        -- The Scan button comes along too: a queued scan starts on its own
        -- turn, with no click to say the button should now read Cancel.
        sinceRefresh = sinceRefresh + elapsed
        if sinceRefresh >= 0.2 then
            sinceRefresh = 0
            UI:UpdateAuctionButton()
        end
    end)

    self.auctionBar = bar
    return bar
end

--- Put the first of `texts` that fits on the bar's status line, from the
--- full wording to the shortest, rather than running it into the buttons.
--- The full wording is kept for the bar's tooltip when a shorter one shows.
local function SetAuctionStatus(bar, texts)
    local shown = Theme.FitText(bar.status, texts)
    bar.statusFull = shown ~= texts[1] and texts[1] or nil
end

--- Bring the bar's status line and progress bar up to date with the scanner.
function UI:RefreshAuctionStatus()
    local bar = self.auctionBar
    if not (bar and bar.status) then return end

    local scan = ns.Scanner and ns.Scanner.GetScanStatus and ns.Scanner:GetScanStatus()

    if scan then
        bar.doneUntil = nil
        SetAuctionStatus(bar, { scan.text, scan.fraction and L["Scanning"] or L["Waiting to scan"] })
        bar.status:SetTextColor(Theme.Unpack("text"))
        bar.progress:Show()
        bar.progress:SetProgress(scan.fraction or 0)
        bar.glint:SetShown(scan.fraction == nil)
        return
    end

    bar.glint:Hide()

    -- A finished scan keeps its full bar and its line for a moment.
    if bar.doneUntil and GetTime() < bar.doneUntil then return end
    bar.doneUntil = nil

    bar.progress:Hide()
    bar.status:SetTextColor(Theme.Unpack("muted"))

    local lastScan, capped = ns.Prices:GetLastScan()
    if not lastScan then
        SetAuctionStatus(bar, { L["No scan yet. Click Scan to price everything."], L["No scan yet"] })
        return
    end

    local ago = Util.FormatAgeAgo(time() - lastScan)
    if capped then
        SetAuctionStatus(bar, { L.Format("Last scan %s, stopped at the page limit", ago),
            L.Format("Last scan %s (page limit)", ago), L.Format("Scanned %s", ago) })
    else
        SetAuctionStatus(bar, { L.Format("Last scan %s", ago), L.Format("Scanned %s", ago) })
    end
end

--- The finish of a scan: the bar fills, flashes gold, says what it found and
--- plays a short sound.
function UI:CelebrateScan(result)
    local bar = self.auctionBar
    if not (bar and bar.status and bar:IsShown()) then return end

    bar.doneUntil = GetTime() + SCAN_DONE_HOLD
    bar.glint:Hide()
    bar.progress:Show()
    bar.progress:SetProgress(1)

    local prices = Util.Comma(result.items or 0)
    local texts
    if (result.soldOut or 0) > 0 then
        local soldOut = Util.Comma(result.soldOut)
        texts = {
            L.Format("Scan complete: %s prices updated, %s sold out", prices, soldOut),
            L.Format("Scan complete: %s prices, %s sold out", prices, soldOut),
        }
    else
        texts = {
            L.Format("Scan complete: %s prices updated", prices),
        }
    end
    texts[#texts + 1] = L.Format("Scan complete: %s prices", prices)
    texts[#texts + 1] = L["Scan complete"]
    SetAuctionStatus(bar, texts)
    bar.status:SetTextColor(Theme.Unpack("profit"))
    bar.flashLeft = 1

    if (not ns.Config or ns.Config:Get("scanSounds") ~= false) and type(PlaySound) == "function" then
        local kits = type(_G.SOUNDKIT) == "table" and _G.SOUNDKIT or {}
        pcall(ns.PlaySound or PlaySound, kits.IG_QUEST_LIST_COMPLETE or 878, "Master")
    end
end

--- The auction house opened: the sell list docks beside it, with Scan and
--- Post Crafted in its header.
--
-- Scanning only works while the auction house is open, so the control belongs
-- where the player already is rather than only inside our own window.
function UI:AttachToAuctionHouse()
    -- "Open at AH:" unticked: nothing comes up until the player opens
    -- Tradeskills on this visit (UI:AskedAtAuction).
    if not UI.AuctionWanted() then return end

    local auctionFrame, frameName = self:FindAuctionFrame()
    local bar = self:GetAuctionBar()

    -- Placed in the sell list's header by the sell list itself
    -- (PostPanel:PlaceBar), which docks beside the auction window.
    if auctionFrame then
        ns.Debug("auction house found:", frameName)
    else
        ns.Debug("no auction frame found; the sell list uses its fallback position")
    end

    bar:Show()

    local button = self.auctionButton

    if not button then
        button = Widgets.CreateButton(bar, L["Scan"], function()
            UI:TriggerScan()
            UI:UpdateAuctionButton()
        end, {
            -- Wide enough for Cancel too, which it reads while a scan runs.
            width = FitButtonWidth({ L["Scan"], L["Cancel"] }, 56),
            height = AUCTION_BAR_BUTTON_HEIGHT,
        })

        self.auctionButton = button
    end

    button:ClearAllPoints()
    button:SetPoint("RIGHT", bar, "RIGHT", -AUCTION_BAR_PAD, 0)
    button:Show()

    self:UpdateAuctionButton()

    self:AttachPostButton()

    -- With the one window on, the drawer is its Auction House tab instead.
    if TSTabs:AtAuctionHouse() then return end
    -- Another addon picked in the one window at the auction house: the
    -- drawer waits there like a tab, never on top of that addon.
    if TSTabs.OneStaysHere and TSTabs.One and TSTabs.OneStaysHere(TSTabs.One()) then return end

    -- Before the sell list attaches: the list measures itself around this
    -- window, so it needs the window where it is going to sit. Built centred,
    -- or wherever it was last dragged with the auction house shut, it is in
    -- the wrong place now either way.
    self:RestorePosition("auctionWindowPosition")

    if ns.PostPanel then ns.PostPanel:Attach() end
end

--- A Post button beside the Scan button on the auction house window.
--
-- Left-click lists the most valuable stack; posting needs a hardware event per
-- listing anyway, so clicking repeatedly works through them. Right-click opens
-- the Post tab for the full table when you want to pick rather than take the
-- top of the list.
function UI:UpdateAuctionButton()
    self:RefreshAuctionStatus()

    local button = self.auctionButton
    if not button then return end

    if ns.Scanner.isScanning or ns.Scanner.scanQueued or ns.Scanner.browseQueued then
        button:SetText(L["Cancel"])
        button.tooltipText = L["Stop the running scan"]
        -- Cancelling is always allowed, even when the button was disabled a
        -- moment ago because a scan was waiting to start.
        button:SetEnabledState(true)
        return
    end

    button:SetText(L["Scan"])

    local allowed, reason = ns.Scanner:CanFullScan()
    button:SetEnabledState(allowed)

    -- The bulk snapshot is rate limited; browsing is not, so say which one a
    -- click will actually do rather than implying a wait.
    local cooldown = ns.Scanner:GetSnapshotCooldown()

    button.tooltipText = allowed
        and (cooldown
            and L.Format("Scans page by page for now. The quick scan is back in %s.",
                Util.FormatAge(cooldown))
            or L["Scan the whole auction house in one go"])
        or reason
end

--- Whether the Post Crafted button shows beside Scan. Taken off for now
--- (2026-10-16); the code stays, so true brings it back.
UI.POST_CRAFTED_BUTTON = false

--- The progress bar and status line run up to the buttons and no further.
-- Corner to corner, never a bare RIGHT or BOTTOM point: those also fix the
-- centre on the other axis, and the client drops one of two points that
-- disagree.
local function FitBarText(bar, buttons)
    if not bar.progress then return end

    local left = AUCTION_BAR_TEXT_LEFT

    bar.progress:ClearAllPoints()
    bar.progress:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", left, 7)
    bar.progress:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -(AUCTION_BAR_PAD + buttons), 7)

    local room = math.max(40, bar:GetWidth() - left - AUCTION_BAR_PAD - buttons)
    bar.status:SetWidth(room)
    if bar.title then bar.title:SetWidth(room) end
end

--- Fit the header's text to the buttons and the Sale Total counter
--- (UI/SaleTotal.lua), which sits left of them and grows with its number.
function UI:FitAuctionText()
    local bar = self.auctionBar
    if not bar then return end
    local counter = ns.SaleTotal and ns.SaleTotal:Width() or 0
    FitBarText(bar, (bar.buttonsWidth or 0) + counter)
end

--- The buttons on the header changed: the drawer takes the width its
--- words need beside them (PostPanel:FitWidth).
function UI:FitDrawerWidth()
    local panel = ns.PostPanel
    if panel and type(panel.FitWidth) == "function" then pcall(panel.FitWidth, panel) end
end

--- How wide the header must be for its words to show whole beside the
--- Sale Total and the buttons: the widest of `titles`, and the shortest
--- form of each scan status line (SetAuctionStatus falls back to it).
--- 0 before the bar is built.
function UI:AuctionBarNeed(titles)
    local bar = self.auctionBar
    if not bar then return 0 end
    local measure = Theme and (Theme.MeasureNow or Theme.MeasureText)
    if type(measure) ~= "function" then return 0 end
    local widest = 0
    local function Take(size, text)
        local ok, width = pcall(measure, size, text)
        if ok and type(width) == "number" and width > widest then widest = width end
    end
    for _, title in ipairs(titles or {}) do Take("small", title) end
    for _, text in ipairs({
        L.Format("Scanned %s", L.Format("%s ago", L.Format("%dm", 59))),
        L.Format("Scanned %s", L["just now"]),
        L["No scan yet"], L["Waiting to scan"], L["Scanning"], L["Scan complete"],
    }) do
        Take("tiny", text)
    end
    local counter = ns.SaleTotal and ns.SaleTotal.NeedWidth and ns.SaleTotal:NeedWidth() or 0
    return math.ceil(AUCTION_BAR_TEXT_LEFT + widest + 2 + AUCTION_BAR_PAD + (bar.buttonsWidth or 0) + counter)
end

--- The Full Window button left of Scan, while the drawer hangs on its own
--- beside the auction house (ts-improve-2, the owner said build it,
--- 2026-11-26), so nobody is stuck with the slim panel. Hidden while the
--- drawer is the one window's Auction House tab. The button when it shows.
function UI:PlaceFullWindowButton(bar)
    local full = self.fullWindowButton
    if not full then
        full = Widgets.CreateButton(bar, L["Full Window"], function()
            UI:OpenFullHere()
        end, {
            width = FitButtonWidth({ L["Full Window"] }, 70),
            height = AUCTION_BAR_BUTTON_HEIGHT,
        })
        self.fullWindowButton = full
    end
    local panel = ns.PostPanel
    if (panel and panel.inOne) or not self.auctionButton then
        full:Hide()
        return nil
    end
    full:ClearAllPoints()
    full:SetPoint("RIGHT", self.auctionButton, "LEFT", -AUCTION_BAR_GAP, 0)
    full:Show()
    return full
end

--- A Post button beside the Scan button on the auction house window.
--
-- Left-click lists the most valuable stack; posting needs a hardware event
-- per listing anyway, so clicking repeatedly works down the list.
-- Right-click opens the window.
function UI:AttachPostButton()
    local bar = self:GetAuctionBar()
    local button = self.postButton
    local gap = 10
    local scanWidth = self.auctionButton and self.auctionButton:GetWidth() or 0

    if not UI.POST_CRAFTED_BUTTON then
        if button then button:Hide() end
        bar.buttonsWidth = scanWidth + gap
        local full = self:PlaceFullWindowButton(bar)
        if full then bar.buttonsWidth = bar.buttonsWidth + full:GetWidth() + AUCTION_BAR_GAP end
        if ns.SaleTotal then ns.SaleTotal:Attach(bar, full or self.auctionButton) end
        self:FitAuctionText()
        self:FitDrawerWidth()
        return
    end

    if not button then
        button = Widgets.CreateButton(bar, L["Post Crafted"], function(_, mouseButton)
            if mouseButton == "RightButton" or ns.Posting:IsBlocked() then
                -- The Post tab is gone (a player asked; posting is the
                -- drawer's Sell list), so this opens the window.
                UI:Show()
                return
            end

            local line = ns.Posting:GetNextPostable()

            local allowed, reason = ns.Posting:CanPost(line and line.itemID)
            if not allowed then
                ns.Print(reason or L["cannot post right now"])
                return
            end

            if line then
                ns.Posting:Request(line.itemID, line.postQuantity, line.unitPrice)
            else
                ns.Print(L["nothing in your bags worth listing right now"])
            end

            UI:UpdatePostButton()
        end, {
            width = FitButtonWidth({ L["Post Crafted"] }, 84),
            height = AUCTION_BAR_BUTTON_HEIGHT,
        })

        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        self.postButton = button
    end

    button:ClearAllPoints()

    if self.auctionButton then
        button:SetPoint("RIGHT", self.auctionButton, "LEFT", -AUCTION_BAR_GAP, 0)
    else
        button:SetPoint("RIGHT", bar, "RIGHT", -AUCTION_BAR_PAD, 0)
    end

    button:Show()

    bar.buttonsWidth = (self.auctionButton and scanWidth + AUCTION_BAR_GAP or 0)
        + button:GetWidth() + gap
    if ns.SaleTotal then ns.SaleTotal:Attach(bar, button) end
    self:FitAuctionText()
    self:FitDrawerWidth()

    self:UpdatePostButton()
end

--- Show a button's wait on the button itself, rather than only in a tooltip.
--
-- Posting is paced on purpose, and with the label unchanged the only sign of
-- that was a button that did nothing when clicked. The countdown is the whole
-- point: a number going down reads as working, where a dead button reads as
-- broken.
--
-- The button stays enabled throughout. Disabling it would swallow the
-- right-click that opens the full list, and a left-click during the wait still
-- prints the reason.
--
-- @param name the label to go back to once the wait is over
--- Put words on a button only when it does not say them already. This
--- runs for every Sell row four times a second, and nearly every time the
--- words are the ones the button shows. Read from the button's own label,
--- never remembered, so words set some other way are seen. A button with
--- no label to read is set every time.
local function SetWords(button, text)
    local label = button.label
    if type(label) == "table" and type(label.GetText) == "function" then
        local ok, shown = pcall(label.GetText, label)
        if ok and shown == text then return end
    end
    button:SetText(text)
end

local function ApplyWaitLabel(button, name, seconds, reason)
    if not button then return end

    if seconds and seconds > 0.05 then
        -- Rounded up, so the last fraction of a second still shows "1s" rather
        -- than sitting on "0s" while the wait is genuinely still running.
        SetWords(button, ("%ds"):format(math.max(1, math.ceil(seconds))))
        button.waitingLabel = true
        button.waitTip = reason
    elseif reason then
        -- No number to give: the client's throttle and the player's own sell
        -- window both end when they end. Saying "wait" beats counting down to
        -- zero and then carrying on refusing.
        SetWords(button, L["wait"])
        button.waitingLabel = true
        button.waitTip = reason
    else
        SetWords(button, name)
        button.waitingLabel = false
        button.waitTip = nil
    end
end

-- Exposed as a plain function, not a method: the tests drive it directly.
UI.ApplyWaitLabel = ApplyWaitLabel

--- Relabel the posting buttons with the current wait, and nothing else.
--
-- Deliberately separate from UpdatePostButton, which rebuilds summaries and
-- walks the bags. This runs four times a second while the auction house is
-- open, so it may only touch labels.
function UI:UpdateWaitLabels()
    if not ns.Scanner.isAuctionHouseOpen then return end

    -- The button lists the item UpdatePostButton last found, and another copy
    -- of an item being confirmed does not wait for it.
    local buttonSeconds, buttonReason = ns.Posting:SecondsUntilPostable(self.postButtonItemID)
    ApplyWaitLabel(self.postButton, L["Post Crafted"], buttonSeconds, buttonReason)

    local seconds, reason = ns.Posting:SecondsUntilPostable()

    if ns.PostPanel then
        ns.PostPanel:UpdateWaitLabels(seconds, reason)
    end
end

--- Everything the sell lists at the auction house are made from, as one
--- string: the bags, prices, the queue (reagents it holds back), settings,
--- prices and amounts chosen this session, ignored items, item data the game
--- has just loaded, the owned auctions read, and whether listing is open
--- (blocked, a scan, the house busy, a listing still being confirmed). The
--- lists are rebuilt only when it changes.
--
-- Item data is counted in two parts. Data for an item in the bags counts at
-- once. Data for any other item (a reagent a cost reads, a shopping list's
-- item) counts too, but while it streams in, as it does all through a scan
-- or while the game's own list is paged, it moves the key at most once
-- every UI.ITEM_INFO_GAP seconds: the lists were built again every second
-- of a scan for items they do not show.
UI.ITEM_INFO_GAP = 5
local itemInfoSeen, itemInfoOther, itemInfoCounted, itemInfoAt = 0, 0, 0, nil
do
    local watcher = {}
    ns.RegisterEvent(watcher, "GET_ITEM_INFO_RECEIVED", function(_, _, itemID)
        local inventory = ns.Inventory
        local carried = true
        if itemID and inventory and inventory.GetBagCount then
            local ok, count = pcall(inventory.GetBagCount, inventory, itemID)
            carried = not ok or (tonumber(count) or 0) > 0
        end
        if carried then
            itemInfoSeen = itemInfoSeen + 1
        else
            itemInfoOther = itemInfoOther + 1
        end
    end)
end

--- Item data for items not in the bags, counted at most once a gap.
local function OtherItemInfo()
    if itemInfoOther ~= itemInfoCounted then
        local now = GetTime and GetTime() or nil
        if not (now and itemInfoAt) or now - itemInfoAt >= UI.ITEM_INFO_GAP or now < itemInfoAt then
            itemInfoCounted, itemInfoAt = itemInfoOther, now
        end
    end
    return itemInfoCounted
end

function UI.SellListKey()
    local queued, amount = 0, 0
    for _, entry in ipairs(ns.Queue:GetAll() or {}) do
        queued = queued + 1
        amount = amount + (tonumber(entry.quantity) or 0)
    end

    local Posting = ns.Posting
    local blocked = Posting.IsBlocked and Posting:IsBlocked()
    local throttled = Posting.IsThrottled and Posting:IsThrottled()
    local pending = Posting.pending and tostring(Posting.pending.itemID) or "-"

    -- And what is showing: a panel or tab that has just come into view is
    -- filled at once.
    local panel = ns.PostPanel
    local frame = panel and panel.frame
    local shown = frame and frame:IsShown() and (tostring(panel.view) .. tostring(panel:IsCollapsed())) or "hidden"
    -- The window's tab matters to the Post Crafted button alone. The drawer
    -- shows the same on every tab, and a click on one built it all again.
    local tab = not UI.postButton and "-"
        or UI.window and UI.window:IsShown() and tostring(UI.activeTab) or "closed"

    return table.concat({
        shown, tab,
        ns.Inventory.changes or 0, ns.Prices.changes or 0,
        queued, amount,
        ns.Config.changes or 0, Posting.changes or 0, itemInfoSeen, OtherItemInfo(),
        ns.Auctions.readCount or 0,
        tostring(blocked), tostring(ns.Scanner.isScanning), tostring(throttled), pending,
    }, ":")
end

--- One look at the sell lists: built again when what they are made from
--- changed (UI.SellListKey). True when they were.
function UI:SellListLook()
    if not ns.Scanner.isAuctionHouseOpen then return false end

    local key = UI.SellListKey()
    if key == UI.sellListKey then return false end
    UI.sellListKey = key
    -- The drawer was drawn from these very things already (a tab picked, a
    -- switch turned): the look after it has nothing to add. Not in a visit's
    -- first seconds, when the game may still be answering "not yet".
    local panel = ns.PostPanel
    if panel and key == panel.readKey and not UI.postButton
        and UI.visitAt and GetTime and GetTime() - UI.visitAt >= UI.VISIT_SETTLES then
        return false
    end
    UI.sellListAt = GetTime and GetTime() or nil

    UI:UpdatePostButton()
    if ns.PostPanel then ns.PostPanel:Refresh() end
    return true
end

-- How long after the auction house opens a look always builds, in seconds.
UI.VISIT_SETTLES = 3

-- The least time between two looks asked for by SellListSoon, so a burst of
-- changes is still one build.
UI.SELL_LIST_GAP = 0.2

--- Look at the sell lists on the next frame, not at the next tick of the
--- one-second ticker. After a listing went up, or a buy landed in the bags,
--- the list and its buttons stood as they were for up to a second. Called
--- when the bags settle, a listing starts or is settled, the owned auctions
--- are read and the auction house stops being busy. Many calls, one look.
function UI:SellListSoon()
    if self.sellListSoon or not ns.Scanner.isAuctionHouseOpen then return end
    if not (C_Timer and C_Timer.After) then return end
    self.sellListSoon = true

    local wait = 0
    local last, now = self.sellListAt, GetTime and GetTime()
    if last and now then wait = math.max(0, self.SELL_LIST_GAP - (now - last)) end

    C_Timer.After(wait, function()
        UI.sellListSoon = nil
        UI:SellListLook()
    end)
end

function UI:UpdatePostButton()
    local button = self.postButton
    if not button then return end

    -- One list for the button and its tooltip's summary: making it reads
    -- the bags and prices every craftable stack, once a second here.
    local lines = ns.Posting:GetPostable()
    local line = ns.Posting:GetNextPostable(nil, lines)
    self.postButtonItemID = line and line.itemID

    if not line then
        -- Inert rather than absent, so it never looks like it failed to load.
        button:SetText(L["Post Crafted"])
        button:SetEnabledState(true)
        button.tooltipText =
            L["Nothing in your bags that one of your recipes makes, at a price worth listing."]
        return
    end

    local count, total = ns.Posting:GetSummary(nil, lines)
    local allowed, reason = ns.Posting:CanPost(line.itemID)
    local waitSeconds, waitReason = ns.Posting:SecondsUntilPostable(line.itemID)

    ApplyWaitLabel(button, L["Post Crafted"], waitSeconds, waitReason)
    button:SetEnabledState(true)

    button.tooltipText = allowed
        and L.Format("Lists %d x %s at %s each.\n%d stack(s) to sell, worth about %s.\n\nRight-click for the full list.",
            line.postQuantity, line.label,
            Util.FormatMoney(line.unitPrice, { noColor = true }),
            count, Util.FormatMoney(total, { noColor = true, short = true }))
        or ((reason or L["cannot post right now"]) .. "\n\n" .. L["Right-click for the full list and prices."])
end

--------------------------------------------------------------------------------
-- Transfer dialog
--------------------------------------------------------------------------------

--- Shows one part of a prices export in the dialog.
function UI:ShowPricePart(index)
    local dialog = self.transferDialog
    local parts = dialog and dialog.parts
    if not parts then return end

    dialog.partIndex = index
    if #parts > 1 then
        dialog.hint:SetText(L.Format("%d price(s). Part %d of %d. Press Ctrl+C to copy it, then press Next Part for the next one. Import every part on the other computer.",
            dialog.count or 0, index, #parts))
        dialog.action:SetText(L["Next Part"])
        dialog.action:Show()
    else
        dialog.hint:SetText(L.Format("%d price(s). Press Ctrl+C to copy, then paste it into Import Prices on the other computer.",
            dialog.count or 0))
        dialog.action:Hide()
    end
    dialog.editBox:SetText(parts[index])
    dialog.editBox:HighlightText()
end

--- A selectable text box for copying an export code out, or pasting one in.
--
-- WoW chat cannot be selected, so a code has to live in an edit box for Ctrl+C
-- to reach it.
function UI:ShowTransferDialog(mode)
    local dialog = self.transferDialog

    if not dialog then
        dialog = CreateFrame("Frame", "BlackthornesTSTransferDialog", UIParent)
        dialog:SetSize(560, 260)
        dialog:SetPoint("CENTER")
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:EnableMouse(true)
        dialog:SetMovable(true)
        dialog:RegisterForDrag("LeftButton")
        dialog:SetScript("OnDragStart", dialog.StartMoving)
        dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)

        Theme.Fill(dialog, "window")
        -- The house frame (UI/Titanforged.lua): the gold rim and corner gems.
        if ns.Titanforged then
            -- The red close gem, as every house window has (2026-10-29).
            ns.Titanforged:Dress(dialog, { close = function() dialog:Hide() end })
        else
            Theme.AddGameOutline(dialog, { style = "dialog", color = "natural" })
        end
        Theme.Halo(dialog, 10, 0.10)

        tinsert(UISpecialFrames, "BlackthornesTSTransferDialog")

        dialog.title = Theme.CreateLabel(dialog, "large", "accent")
        dialog.title:SetPoint("TOPLEFT", 20, -20)

        dialog.hint = Theme.CreateLabel(dialog, "small", "muted")
        dialog.hint:SetPoint("TOPLEFT", dialog.title, "BOTTOMLEFT", 0, -6)
        dialog.hint:SetPoint("RIGHT", dialog, "RIGHT", -20, 0)
        dialog.hint:SetWordWrap(true)

        local box = Theme.CreatePanel(dialog, "row")
        box:SetPoint("TOPLEFT", 20, -80)
        box:SetPoint("BOTTOMRIGHT", -20, 56)
        dialog.box = box

        local scroll = CreateFrame("ScrollFrame", nil, box)
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -6, 6)

        local editBox = CreateFrame("EditBox", nil, scroll)
        editBox:SetMultiLine(true)
        editBox:SetAutoFocus(false)
        editBox:SetFont(Theme.FONT, Theme.sizes.small, "")
        editBox:SetTextColor(Theme.Unpack("text"))
        if ns.GlassLook and ns.GlassLook.ShadeWords then ns.GlassLook.ShadeWords(editBox) end
        editBox:SetWidth(500)
        editBox:SetScript("OnEscapePressed", function() dialog:Hide() end)

        scroll:SetScrollChild(editBox)
        dialog.editBox = editBox

        -- A long code runs past the bottom of the box. A slim bar down its
        -- right edge and the mouse wheel move through it; before, only the
        -- first lines could be seen.
        -- Drawn by hand: the game's Slider runs backwards on Forever.
        local bar = Widgets.CreateScrollbar(box, 6)
        bar:SetPoint("TOPRIGHT", -3, -6)
        bar:SetPoint("BOTTOMRIGHT", -3, 6)
        bar:SetThumbHeight(30)
        bar:Hide()

        local function ScrollTo(offset)
            local range = scroll:GetVerticalScrollRange() or 0
            offset = math.max(0, math.min(range, offset or 0))
            scroll:SetVerticalScroll(offset)
            if bar:GetValue() ~= offset then bar:SetValue(offset) end
        end

        bar.onValueChanged = function(value) scroll:SetVerticalScroll(value) end

        scroll:SetScript("OnScrollRangeChanged", function(_, _, range)
            range = tonumber(range) or 0
            bar:SetMinMaxValues(0, range)
            bar:SetShown(range > 0)
            if (scroll:GetVerticalScroll() or 0) > range then ScrollTo(range) end
        end)

        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(_, delta)
            ScrollTo((scroll:GetVerticalScroll() or 0) - (tonumber(delta) or 0) * 30)
        end)
        dialog.scrollTo = ScrollTo

        dialog.action = Widgets.CreateButton(dialog, L["Import"], function()
            if dialog.mode == "exportPrices" then
                -- Next Part: the next piece of a long prices code.
                local parts = dialog.parts or {}
                local index = (dialog.partIndex or 1) % math.max(1, #parts) + 1
                UI:ShowPricePart(index)
                return
            end

            local importer = dialog.mode == "importPrices" and ns.PriceTransfer or ns.Transfer
            local ok, message = importer:Import(dialog.editBox:GetText())

            ns.Print(message)
            if ok then dialog:Hide() end
        end, { width = 120, height = 26, primary = true })
        dialog.action:SetPoint("BOTTOMRIGHT", -20, 18)

        self.transferDialog = dialog
        if ns.SharedWindow and ns.SharedWindow.KeepSpot then ns.SharedWindow.KeepSpot(dialog, "ts.transfer") end
    end

    dialog.mode = mode
    dialog.action:SetText(L["Import"])
    dialog.parts = nil

    if mode == "exportPrices" then
        local parts, count = ns.PriceTransfer:Export()
        dialog.title:SetText(L["Export Prices"])
        if not parts then
            dialog.hint:SetText(count or "")
            dialog.editBox:SetText("")
            dialog.action:Hide()
        else
            dialog.parts = parts
            dialog.count = count
            UI:ShowPricePart(1)
        end
    elseif mode == "importPrices" then
        dialog.title:SetText(L["Import Prices"])
        dialog.hint:SetText(L["Paste a prices code with Ctrl+V, then press Import. Only prices newer than yours are used, and nothing of yours is replaced by an older one."])
        dialog.editBox:SetText("")
        dialog.action:Show()
    elseif mode == "export" then
        local code = ns.Transfer:Export()
        local queued, settings, limits = ns.Transfer:Describe()

        dialog.title:SetText(L["Export"])
        dialog.hint:SetText(L.Format("%d craft(s), %d changed setting(s), %d stock limit(s). Press Ctrl+C to copy, then keep it somewhere until you need it.",
            queued, settings, limits))

        dialog.editBox:SetText(code)
        dialog.editBox:HighlightText()
        dialog.action:Hide()
    else
        dialog.title:SetText(L["Import"])
        dialog.hint:SetText(L["Paste a code with Ctrl+V, then press Import. Crafts are added to your queue, and the code's settings and stock limits replace yours."])

        dialog.editBox:SetText("")
        dialog.action:Show()
    end

    -- A hint that wraps past two lines (German runs longer) moves the box
    -- down and the window grows, so it never lies over the box.
    local line = (Theme.sizes.small or 11) + 2
    local lines = math.max(1, math.ceil((Theme.TextWidth(dialog.hint) or 0) / 520))
    local okTall, tall = pcall(dialog.hint.GetStringHeight, dialog.hint)
    tall = math.max(lines * line, okTall and tonumber(tall) or 0)
    local down = math.max(0, math.ceil(tall) - 34)
    dialog.box:ClearAllPoints()
    dialog.box:SetPoint("TOPLEFT", 20, -80 - down)
    dialog.box:SetPoint("BOTTOMRIGHT", -20, 56)
    dialog:SetHeight(260 + down)

    -- A new code starts at its top, not wherever the last one was left.
    dialog.scrollTo(0)

    local opening = not dialog:IsShown()
    dialog:Show()
    dialog.editBox:SetFocus()
    if opening and ns.Motion then ns.Motion:Open(dialog) end
end

--------------------------------------------------------------------------------
-- Merchant attachment
--------------------------------------------------------------------------------

-- The button's width at rest, and the room kept each side of its label when
-- a long cost makes it wider.
local MERCHANT_BUTTON_WIDTH = 170
local MERCHANT_BUTTON_PAD = 12

--- Size the button to its label, never narrower than at rest. At 170 wide,
--- "Buy materials  1g 50s 50c" lost its last coins to "...", and the cost
--- is the one thing the button is there to say. It hangs from the vendor
--- window's top right corner, so it grows to the left.
local function FitMerchantButton(button)
    -- The unbounded width where the client has it, else the plain one.
    local width
    for _, method in ipairs({ "GetUnboundedStringWidth", "GetStringWidth" }) do
        if not width and type(button.label[method]) == "function" then
            local ok, value = pcall(button.label[method], button.label)
            width = ok and tonumber(value) or nil
        end
    end

    button:SetWidth(math.max(MERCHANT_BUTTON_WIDTH, math.ceil((width or 0) + MERCHANT_BUTTON_PAD * 2)))
end

--- True while Blackthornes Butler is loaded and its window comes up at a
--- vendor ("Open at a vendor", on unless unticked there). The Wishlist card
--- reads it: Butler shows those recipes itself then. The Buy materials
--- button no longer stands down for it (2026-11-21).
function UI.ButlerBuysHere()
    local ok, yes = pcall(function()
        if type(_G.BlackthornesButler) ~= "table" then return false end
        local db = _G.BlackthornesButlerDB
        return not (type(db) == "table" and db.openAtVendor == false)
    end)
    return ok and yes == true
end

--- True while Blackthornes Butler is loaded. Butler's bar at a vendor has its
--- own Sell button, so the Buy materials button hides there when nothing
--- here is needed, rather than reading "Nothing needed here".
function UI.ButlerLoaded()
    local ok, yes = pcall(function() return type(_G.BlackthornesButler) == "table" end)
    return ok and yes == true
end

--- Show or hide the vendor button. The Sell marked button hangs beside it,
--- so it is placed again when the Buy button comes or goes.
local function ShowMerchantButton(button, on)
    local was = button:IsShown() and true or false
    if on then button:Show() else button:Hide() end
    if was ~= on and ns.SellMarked and ns.SellMarked.Update then
        pcall(ns.SellMarked.Update, ns.SellMarked)
    end
end

--- The gold plaque the house's buttons out on the screen wear (UI/Plaque.lua,
--- 2026-10-29): what a click does, and under it how many and the cost. It
--- answers the plain button's SetEnabledState, tooltipText and onClick.
function UI.MerchantPlaque(onClick)
    local button = ns.Plaque.Create(UIParent, { minWidth = MERCHANT_BUTTON_WIDTH })
    button:SetFrameStrata("FULLSCREEN_DIALOG")
    button:SetFrameLevel(100)
    button:SetIcon("Interface\\Icons\\INV_Misc_Bag_10")
    button.label = button.first
    button.isPlaque = true
    button.onClick = onClick
    button:SetScript("OnClick", function(self)
        if not self.disabled and self.onClick then self.onClick() end
    end)
    local enter, leave = button:GetScript("OnEnter"), button:GetScript("OnLeave")
    button:SetScript("OnEnter", function(self)
        if enter then enter(self) end
        if self.tooltipText then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tooltipText, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        if leave then leave(self) end
        GameTooltip:Hide()
    end)
    button.SetEnabledState = function(plaque, on)
        plaque.disabled = not on
        plaque:SetAlpha(on and 1 or 0.65)
        plaque:SetGlowing(on)
    end
    return button
end

--- Words on the vendor button: a plaque's two lines, else the plain
--- button's one, sized to fit.
local function MerchantWords(button, first, second)
    if rawget(button, "isPlaque") then
        button:SetLines(first, second)
        return
    end
    button:SetText(second and ("%s  %s"):format(first, second) or first)
    FitMerchantButton(button)
end

--- A button on Blizzard's vendor window that buys the queue's shortfalls.
--
-- Spending your gold is never automatic: this is one deliberate click, and the
-- button states the exact cost before you press it.
function UI:AttachToMerchant()
    -- Only while a vendor is open. A call that lands after it closed showed
    -- the button over the game world, with no vendor to buy from.
    if not (ns.Vendor and ns.Vendor.isMerchantOpen) then
        if self.merchantButton then self.merchantButton:Hide() end
        return
    end

    -- With Blackthornes Butler loaded this button used to stand down
    -- (2026-10-18), trusting the Buy row in Butler's window. That row is out
    -- of sight when the window is shut, folded or on All Characters, so
    -- players lost Buy (2026-11-21). It stays now; with Butler loaded it only
    -- hides when this vendor has nothing the queue needs (UpdateMerchantButton).

    local button = self.merchantButton

    if not button and ns.Plaque then
        button = UI.MerchantPlaque(function()
            ns.Vendor:BuyNeeded()
            UI:UpdateMerchantButton()
        end)
        self.merchantButton = button
    end

    if not button then
        button = Widgets.CreateButton(UIParent, L["Buy Materials"], function()
            ns.Vendor:BuyNeeded()
            UI:UpdateMerchantButton()
        end, {
            width = MERCHANT_BUTTON_WIDTH,
            height = 30,
            primary = true,
        })

        button:SetFrameStrata("FULLSCREEN_DIALOG")
        button:SetFrameLevel(100)

        Theme.AddGameOutline(button, {
            style = "tooltip", color = "natural", edgeSize = 12, expand = 4,
        })
        button:ApplyBaseColor()

        self.merchantButton = button
    end

    local merchantFrame = _G.MerchantFrame

    button:ClearAllPoints()
    if merchantFrame then
        button:SetPoint("BOTTOMRIGHT", merchantFrame, "TOPRIGHT", -4, 4)
    else
        button:SetPoint("TOP", UIParent, "TOP", 0, -180)
    end

    self:UpdateMerchantButton()
end

function UI:UpdateMerchantButton()
    local button = self.merchantButton
    if not button then return end

    -- Never over the game world once the vendor has closed, whoever asks.
    if not (ns.Vendor and ns.Vendor.isMerchantOpen) then
        button:Hide()
        return
    end

    -- "Buy Button at Vendors:" in Settings.
    if ns.Config and ns.Config:Get("buyMaterialsButton") == false then
        ShowMerchantButton(button, false)
        return
    end

    if ns.Vendor:IsBuying() then
        ShowMerchantButton(button, true)
        MerchantWords(button, L["Buying"])
        button:SetEnabledState(false)
        button.tooltipText = L["Purchases in progress"]
        return
    end

    local lines, total, cheaperElsewhere = ns.Vendor:GetNeeded()
    cheaperElsewhere = cheaperElsewhere or 0

    -- Materials this vendor has but the auction house sells for less are
    -- left for the auction house, and the tooltip says so, or the button
    -- reads as though the vendor did not have them.
    local cheaperNote
    if cheaperElsewhere == 1 then
        cheaperNote = L["1 material is cheaper at the auction house."]
    elseif cheaperElsewhere > 1 then
        cheaperNote = L.Format("%d materials are cheaper at the auction house.",
            cheaperElsewhere)
    end

    if #lines == 0 and UI.ButlerLoaded() then
        -- Butler's bar sits at the vendor with its own buttons, so an inert
        -- one here is only in the way. A material that is cheaper at the
        -- auction house is still a line (Vendor:GetNeeded), so the button
        -- stays and buys it; hidden then, it looked broken (players'
        -- reports, 2026-12-04).
        ShowMerchantButton(button, false)
        return
    end

    ShowMerchantButton(button, true)

    if #lines == 0 then
        -- Present but inert, so it never looks like it failed to appear.
        MerchantWords(button, L["Nothing needed here"])
        button:SetEnabledState(false)
        button.tooltipText = ns.Queue:Count() == 0
            and L["Your craft queue is empty"]
            or cheaperNote
            or L["This vendor has nothing your queue needs."]
        return
    end

    if rawget(button, "isPlaque") then
        MerchantWords(button, L["Buy Materials"], L.Format(#lines == 1 and "%d item, %s" or "%d items, %s",
            #lines, Util.FormatMoney(total, { short = true })))
    else
        MerchantWords(button, L["Buy Materials"], Util.FormatMoney(total, { short = true }))
    end
    button:SetEnabledState(true)

    -- Spell out exactly what will be bought before any gold moves.
    local totalText = Util.FormatMoney(total, { noColor = true, short = true })
    local parts = { #lines == 1 and L.Format("Buy %d material for %s:", #lines, totalText)
        or L.Format("Buy %d materials for %s:", #lines, totalText) }

    for index = 1, math.min(#lines, 10) do
        local line = lines[index]
        parts[#parts + 1] = ("  %dx %s  (%s)%s"):format(
            line.amount, Util.GetItemLabel(line.itemID),
            Util.FormatMoney(line.cost, { noColor = true, short = true }),
            line.short and ("  " .. L["(limited stock)"]) or "")
    end

    if #lines > 10 then
        parts[#parts + 1] = "  " .. L.Format("and %d more", #lines - 10)
    end

    if cheaperNote then parts[#parts + 1] = cheaperNote end

    button.tooltipText = table.concat(parts, "\n")
end

--------------------------------------------------------------------------------
-- Minimap button
--------------------------------------------------------------------------------

-- Where the button sits until it is dragged. Farmer's sits at 200 degrees on
-- the same ring, and this one sat there too, hidden under it (or Farmer's
-- under this) for anyone running both. Equipment's is at 230 and Pets' at
-- 260. A saved angle is kept as it is.
local DEFAULT_ANGLE = math.rad(170)

function UI:BuildMinimapButton()
    if self.minimapButton or not Minimap then return end

    local button = CreateFrame("Button", "BlackthornesTSMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetPoint("CENTER")
    background:SetColorTexture(Theme.Unpack("window"))

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexture([[Interface\Icons\Trade_BlackSmithing]])
    icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture([[Interface\Minimap\MiniMap-TrackingBorder]])

    -- The game's own round glow under the mouse, as every minimap button
    -- has, Farmer's included.
    if button.SetHighlightTexture then
        pcall(button.SetHighlightTexture, button,
            [[Interface\Minimap\UI-Minimap-ZoomButton-Highlight]], "ADD")
    end

    -- The icon swells a little under the mouse and dips when pressed, as
    -- Farmer's does.
    local function IconSize(size)
        icon:SetSize(size, size)
    end
    button:SetScript("OnMouseDown", function() IconSize(16) end)
    button:SetScript("OnMouseUp", function()
        -- Back to its hover size if the mouse is still on it, else its own.
        local target = 18 + 2 * ns.Motion:Value(button, "hover")
        ns.Motion:Run(button, "press", 0.2, function(p) IconSize(16 + (target - 16) * p) end,
            { ease = ns.Motion.EaseOutBack })
    end)

    -- Derived from the minimap's real size rather than assumed. A fixed radius
    -- only clears the ring on a default 140px minimap; anyone running a larger
    -- one gets the button sitting on top of the map.
    local function GetOrbitRadius()
        local size = Minimap:GetWidth()
        if not size or size <= 0 then size = 140 end

        -- Centre the button on the ring, where other minimap buttons sit:
        -- 5 pixels past the map's edge. A saved minimapGap is kept but no
        -- longer read; its 16 pixels left the button floating off the ring.
        return (size / 2) + 5
    end

    local function UpdatePosition(angle)
        -- A button drawer moved it (UI/SharedMinimap.lua): leave it there.
        if ns.SharedMinimap and ns.SharedMinimap.TakenAway and ns.SharedMinimap.TakenAway(button) then return end
        local radius = GetOrbitRadius()

        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER",
            math.cos(angle) * radius, math.sin(angle) * radius)
    end

    button.UpdatePosition = UpdatePosition

    local angle = (ns.db and ns.db.minimapAngle) or DEFAULT_ANGLE
    UpdatePosition(angle)

    -- Dragging around the minimap edge is the expected behaviour for these.
    button:SetMovable(true)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        self.dragging = true
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            -- The minimap's own scale, since its centre is in its own
            -- coordinates: a minimap sized up or down (Edit Mode does it
            -- through scale) put the button at the wrong angle to the cursor.
            local scale = Minimap:GetEffectiveScale()

            local newAngle = math.atan2((cy / scale) - my, (cx / scale) - mx)
            UpdatePosition(newAngle)

            if ns.db then ns.db.minimapAngle = newAngle end
        end)
    end)

    button:SetScript("OnDragStop", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
    end)

    -- Left-click opens the window, right-click its Settings tab (the
    -- owner, 2026-10-28, the same in every addon).
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            UI:OpenSettings()
        else
            UI:Toggle()
        end
    end)

    button:SetScript("OnEnter", function(self)
        ns.Motion:Blend(self, "hover", 1, 0.12, function(v) IconSize(18 + 2 * v) end)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Blackthornes Tradeskills")
        -- Which version is installed, so a player can say when reporting.
        GameTooltip:AddLine(ns.VersionLabel(), 0.5, 0.5, 0.5)
        GameTooltip:AddLine(L["Click to open"], 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L["Right-click for settings"], 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L["Drag to move it round the minimap"], 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function(self)
        ns.Motion:Blend(self, "hover", 0, 0.18, function(v) IconSize(18 + 2 * v) end)
        GameTooltip:Hide()
    end)

    self.minimapButton = button
    self.lastMinimapWidth = Minimap:GetWidth()

    self:JoinSharedMinimap()
end

-- Old page names, and the page each one opens now. A page of its own
-- (pricing, queue, mail, auction, data) opens by its own key.
UI.OLD_SETTINGS_PAGES = {
    windows = "panels", general = "panels",
    tooltips = "all", sounds = "all", sharing = "all", all = "all", about = "all", look = "all",
}

--- Open the one Settings window on Tradeskills, on `pageKey` when given.
--- With no page, a second call while it is open on Tradeskills puts it away
--- (the minimap button's right-click).
function UI:OpenSettings(pageKey)
    local One = ns.OneSettings
    if not One then return end
    local key = pageKey and (UI.OLD_SETTINGS_PAGES[pageKey] or pageKey) or nil
    if not key and One:IsShown() and One.Window and One.Window.addon == "tradeskills" then
        One:Hide()
        return
    end
    if key == "all" then
        One:Open("all")
    else
        One:Open("tradeskills", key)
    end
end

--- True while the one Settings window is open.
function UI:SettingsShown()
    return ns.OneSettings ~= nil and ns.OneSettings:IsShown()
end

--- Read the rows showing again, after something changed a setting.
function UI:RefreshSettings()
    if ns.OneSettings and ns.OneSettings.Refresh then ns.OneSettings:Refresh() end
end

--- Sign up for the shared Blackthornes button (UI/SharedMinimap.lua). While
--- it is combined, this addon's own button stays out of sight.
function UI:JoinSharedMinimap()
    if not ns.SharedMinimap or not self.minimapButton then return end
    ns.SharedMinimap:Join({
        key = "tradeskills", order = 2, name = "Blackthornes Tradeskills",
        icon = [[Interface\Icons\Trade_BlackSmithing]],
        blurb = L["Crafting, prices and the auction house"],
        button = self.minimapButton,
        angle = function() return (ns.db and ns.db.minimapAngle) or DEFAULT_ANGLE end,
        open = function() UI:Toggle() end,
        settings = function() UI:OpenSettings() end,
        db = function() return ns.db end,
    })
    -- And the one Blackthornes window (UI/SharedWindow.lua), which lays
    -- this window into its area (TSTabs below).
    if ns.SharedWindow then
        ns.SharedWindow:Join({
            key = "tradeskills", order = 2, name = "Tradeskills", icon = [[Interface\Icons\Trade_BlackSmithing]],
            open = function() UI:Toggle() end,
            settings = function() UI:OpenSettings() end,
            -- The settings every Blackthornes addon shares (the rail's gear).
            allAddons = function() UI:OpenAllAddons() end,
            db = function() return ns.db end,
            host = TSTabs.host,
        })
    end
end

--- Point Blizzard's auction browse at one item.
--
-- Searching is unrestricted; buying is never automated. The addon puts the item
-- in front of you and gets out of the way.
--
-- quantity is how many the queue still needs, from the shopping lists: picking
-- the item in Blizzard's results then fills its quantity box with that
-- (UI/BuyQuantity.lua). Other searches leave it out and fill nothing.
function UI:SearchAuctionHouse(itemID, quantity)
    if not ns.Scanner.isAuctionHouseOpen then
        ns.Print(L["open the auction house first"])
        return false
    end

    -- A search sent mid-sweep takes over the sweep's shared results, which
    -- ends it early. Wait for it instead. The quiet quick scan is not one.
    if ns.Scanner:SearchWouldCutShort() then
        ns.Print(L["a scan is running; search again once it finishes"])
        return false
    end

    local name
    if Util.HasFunction("C_Item.GetItemInfo") then
        local ok, itemName = pcall(C_Item.GetItemInfo, itemID)
        if ok then name = itemName end
    end

    -- Deal rows are mostly items the player has never hovered, so the name
    -- the addon saved when it last saw the item will do.
    if not name and ns.Disenchant and ns.Disenchant.KnownName then
        local ok, known = pcall(ns.Disenchant.KnownName, ns.Disenchant, itemID)
        if ok and type(known) == "string" and known ~= "" then name = known end
    end

    if not name then
        ns.Print(L["the game has not loaded that item yet; hover over it once and try again"])
        return false
    end

    -- The player's newer click wins over a list's search still waiting for
    -- its answer, which would otherwise be sent again in this one's place
    -- (both queue as "ui-search"; a bug pass, 2026-12-14).
    if ns.ShoppingLists and ns.ShoppingLists.StopAwaiting then ns.ShoppingLists:StopAwaiting() end

    if ns.BuyQuantity then ns.BuyQuantity:Want(itemID, quantity) end

    -- A new click starts over; a search sent again keeps its count.
    local Lists = ns.ShoppingLists
    local tries = Lists and rawget(Lists, "sendingAgain") or 0

    -- Queued rather than sent directly. This shares one throttled channel with
    -- the player's own posting, and a search fired the instant a row is clicked
    -- is a search that can cost them a listing.
    ns.AHQueue:Request({
        name = ("search the auction house for %s"):format(name),
        key = "ui-search",
        -- The player clicked this and is watching the auction house for it, so
        -- it ranks with their other clicks. It waits as long as a list's
        -- Search All does (ShoppingLists.SEARCH_WAIT): 8 seconds was shorter
        -- than the pause after the game drops a request.
        priority = ns.AHQueue.PRIORITY.urgent,
        expires = ns.ShoppingLists and ns.ShoppingLists.SEARCH_WAIT or 30,

        send = function()
            -- An answer without the item then says nobody is selling one.
            if ns.Scanner.ExpectSearch then ns.Scanner:ExpectSearch(itemID, name) end
            -- Watched until its answer comes, as a list's Search All is: the
            -- game drops a request without a word (a bug pass, 2026-12-14).
            local watch = Lists and Lists.Await and Lists.WatchSearches
            if watch then
                Lists:WatchSearches()
                Lists:StopAwaiting()
            end
            local ok = pcall(C_AuctionHouse.SendBrowseQuery, {
                searchString = name,
                sorts = {},
                filters = {},
                itemClassFilters = {},
                minLevel = 0,
                maxLevel = 0,
            })

            if not ok then
                ns.Warn(L["the game refused that search"])
                return false
            end

            if watch then
                Lists:Await({ browse = name, tries = tries,
                    again = function() return UI:SearchAuctionHouse(itemID, quantity) end })
            end
            return true
        end,

        onGiveUp = function()
            if not (ns.AHQueue and ns.AHQueue.IsFlushing and ns.AHQueue:IsFlushing()) then
                ns.Warn(L["the auction house stayed busy; that search was not sent."])
            end
        end,
    })

    return true
end

--- With "Open with the auction house and vendors" ticked, the window opens
--- as either opens and closes again as it closes (a player's request,
--- 2026-10-02). Only a window opened this way is closed: one the player
--- already had open stays open.
--- "Open By Itself At:" Auction House on the Windows page (`openAtAuction`, on unless unticked;
--- a player's request, 2026-11-05). Unticked, Tradeskills stays shut at the
--- auction house until the player opens it there; then the sell list and
--- the one window's Auction House tab come up as usual for that visit.
function UI.OpensAtAuction()
    return UI.WindowAt("auction") ~= "closed"
end

-- How Tradeskills opens in each place (the owner said build it from a
-- mockup, 2026-11-26): "At The Auction House:", "At A Profession:" and "At
-- The Mailbox:" on the Windows page, each Full Window, Slim Panel, Round
-- Button or Stay Closed. Saved as windowAtAuction, windowAtProfession and
-- windowAtMail (never rename them); "auto", the default, keeps what the
-- older settings gave, so nothing changes for a player who never picks:
-- openAtAuction or openAtProfessions unticked reads as Stay Closed,
-- craftPaneBeside ticked as Slim Panel, the mailbox as Slim Panel (the
-- mail list beside it, as before), else Full Window with the one window
-- on and Slim Panel with it off. Those older keys are only read, never
-- written here. Tested in tools/test_onewindow.lua (parts 9 to 12).
UI.WINDOW_AT = { auction = "windowAtAuction", profession = "windowAtProfession", mail = "windowAtMail" }
UI.WINDOW_CHOICES = { "full", "slim", "button", "closed" }
local WINDOW_CHOICE = { full = true, slim = true, button = true, closed = true }

--- True while "One Window:" is on and Tradeskills has moved in.
function UI.OneWindowOn()
    local One = TSTabs.One()
    if not (One and One.Hosts) then return false end
    local ok, on = pcall(One.Hosts, "tradeskills")
    return ok and on == true
end

--- What opens at `place` ("auction", "profession" or "mail"): "full",
--- "slim", "button" or "closed".
function UI.WindowAt(place)
    local key = UI.WINDOW_AT[place]
    local picked = key and ns.Config:Get(key)
    if WINDOW_CHOICE[picked] then return picked end
    if place == "auction" then
        if ns.Config:Get("openAtAuction") == false then return "closed" end
    elseif place == "profession" then
        if ns.Config:Get("openAtProfessions") == false then return "closed" end
        if ns.Config:Get("craftPaneBeside") == true then return "slim" end
    elseif place == "mail" then
        return "slim"
    end
    return UI.OneWindowOn() and "full" or "slim"
end

--- Fold a window into its round button, a moment after it opened so it
--- folds where it settled. The one window folds through the copy that
--- draws it, whose fold it wears.
function UI.FoldSoon(frame, shared)
    local function fold()
        if not (frame and frame.IsShown and frame:IsShown()) then return end
        local fw = ns.FoldWindow
        local SharedWindow = ns.SharedWindow
        if shared and SharedWindow and SharedWindow.Drawer then
            local ok, drawer = pcall(SharedWindow.Drawer)
            local theirs = ok and type(drawer) == "table" and type(drawer.ns) == "table" and drawer.ns.FoldWindow
            if type(theirs) == "table" then fw = theirs end
        end
        if fw and fw.Fold then pcall(fw.Fold, fw, frame) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, fold) else fold() end
end

--- The one window's frame, else nil.
function TSTabs.OneFrame()
    local hub = rawget(_G, "BlackthornesWindow")
    return type(hub) == "table" and hub.frame or nil
end

--- A game window opened at `place`. With the one window on, the auction
--- house and the profession window are handled as they open
--- (TSTabs:AtAuctionHouse, TSTabs:AtDock); the mailbox opens the one window
--- here when Full Window or Round Button is picked. With it off, those two
--- open Tradeskills' own window beside the slim panel, and close it again
--- when the game's window closes, if it was opened for it.
function UI:ArrivedAt(place)
    local choice = UI.WindowAt(place)
    if choice ~= "full" and choice ~= "button" then return end
    if UI.OneWindowOn() then
        if place == "mail" then TSTabs:AtDock("mail") end
        return
    end
    self:Build()
    if not self.window or self.window:IsShown() then return end
    self.openedFor = place
    self:Show()
    if choice == "button" then UI.FoldSoon(self.window) end
end

--- The Full Window button on the slim panel: the full window, here.
function UI:OpenFullHere()
    self:Build()
    if UI.OneWindowOn() then
        local One = TSTabs.One()
        TSTabs.ahOpened = true
        local ok, opened = pcall(One.Open, "tradeskills")
        if ok and opened then
            TSTabs:Settle()
            return
        end
    end
    self:Show()
end

--- True while Tradeskills may come up at the auction house: ticked, or the
--- player opened it on this visit.
function UI.AuctionWanted()
    return UI.OpensAtAuction() or UI.ahAsked == true
end

--- The player opened Tradeskills (UI:Show, or its button in the one
--- window) while the auction house is open with "Open at AH:" unticked:
--- what it would have shown by itself comes up now, once a visit.
function UI:AskedAtAuction()
    if UI.ahAsked or UI.OpensAtAuction() then return end
    if not (ns.Scanner and ns.Scanner.isAuctionHouseOpen) then return end
    UI.ahAsked = true
    C_Timer.After(0, function()
        if ns.Scanner.isAuctionHouseOpen then UI:AttachToAuctionHouse() end
    end)
end

function UI:OpenWithShop(which)
    if ns.Config:Get("openWithShops") ~= true then return end
    -- The one window already up (Butler opened it at the vendor): leave it
    -- be. Turning it to Tradeskills and closing it on leaving brought
    -- Butler back after the vendor closed (a player's video, 2026-12-17).
    if UI.OneWindowOn() then
        local One = TSTabs.One()
        local ok, open = pcall(function() return One and One.IsOpen and One.IsOpen() end)
        if ok and open then return end
    end
    self:Build()
    if self.window:IsShown() then return end
    self.openedFor = which
    self:Show()
end

function UI:CloseWithShop(which)
    if self.openedFor ~= which then return end
    self.openedFor = nil
    if self.window and self.window:IsShown() then self:Hide() end
end

--- Alt-click any item, in the bags, a chat link or a loot window, with the
--- auction house open, and the house searches for it (kronosbest's request,
--- 2026-10-02: "a global action to search the auction house for that item").
--- The search is by name, so every suffix of "Lead Band" comes back.
---
--- Hooked after Blizzard's own handler, so its shift and ctrl clicks are
--- untouched; an Alt-click there does nothing of Blizzard's own.
function UI:HookAltClickSearch()
    if self.altClickHooked or type(hooksecurefunc) ~= "function" then return end
    if type(_G.HandleModifiedItemClick) ~= "function" then return end
    self.altClickHooked = true

    hooksecurefunc("HandleModifiedItemClick", function(link)
        if not ns.Scanner.isAuctionHouseOpen then return end
        if not (IsAltKeyDown and IsAltKeyDown()) then return end
        if (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown()) then return end

        local ok, itemID = pcall(function() return tonumber(link:match("item:(%d+)")) end)
        if ok and itemID then UI:SearchAuctionHouse(itemID) end
    end)
end

--- Re-seat the minimap button at its stored angle, using the current radius.
function UI:RepositionMinimapButton()
    local button = self.minimapButton
    if not button or not button.UpdatePosition then return end

    button.UpdatePosition((ns.db and ns.db.minimapAngle) or DEFAULT_ANGLE)
    self.lastMinimapWidth = Minimap and Minimap:GetWidth()
end

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- The game's own AddOns options list
--
-- As in the other four addons: a small line under Options > AddOns with a
-- button that opens this addon's Settings tab, rather than the Settings page
-- squeezed into Blizzard's frame. Every call is guarded, because a missing
-- options entry is no reason for the addon to fail to load.
--------------------------------------------------------------------------------

local OPTIONS_TITLE = "Blackthornes Tradeskills"

function UI:RegisterGameOptions()
    if self.optionsPanel then return end

    local panel = CreateFrame("Frame")
    panel.name = OPTIONS_TITLE

    local title = Theme.CreateLabel(panel, "title", "accent")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(OPTIONS_TITLE)

    local blurb = Theme.CreateLabel(panel, "normal", "text")
    blurb:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    blurb:SetText(L["Tradeskills' settings have a window of their own."])

    local open = Widgets.CreateButton(panel, L["Open Tradeskills settings"], function()
        -- The game's panel is left as it is: hiding a stock frame runs the
        -- game's own code as this addon and taints it. The window comes up
        -- over the panel. Already on Settings, the press leaves it open.
        if UI:SettingsShown() then return end
        UI:OpenSettings()
    end, { width = 210, height = 24 })
    open:SetPoint("TOPLEFT", blurb, "BOTTOMLEFT", 0, -14)

    local hint = Theme.CreateLabel(panel, "small", "muted")
    hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -10)
    hint:SetText(L["Or right-click the minimap button."])

    self.optionsPanel = panel
    -- It sits inside the game's own Settings window: kept off the gamepad's
    -- window cursor (see Compat.KeepOffGamepad). The mouse works as before.
    if ns.Compat and ns.Compat.KeepOffGamepad then ns.Compat.KeepOffGamepad(panel) end

    local registered = false

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        registered = pcall(function()
            local category = Settings.RegisterCanvasLayoutCategory(panel, OPTIONS_TITLE)
            Settings.RegisterAddOnCategory(category)
            UI.optionsCategory = category
        end)
    end

    -- The older options API, in case this client still has it instead.
    if not registered and type(InterfaceOptions_AddCategory) == "function" then
        registered = pcall(InterfaceOptions_AddCategory, panel)
    end

    return registered
end

function UI:OnEnable()
    self:Build()
    self:BuildMinimapButton()
    self:HookAltClickSearch()
    pcall(self.RegisterGameOptions, self)

    -- The minimap's final size is not always settled at login, and other addons
    -- resize it afterwards, so re-seat the button once things have calmed down.
    C_Timer.After(1, function() UI:RepositionMinimapButton() end)

    -- The header is the addon's status line; keep it honest while open.
    self.ticker = C_Timer.NewTicker(5, function()
        if UI.window and UI.window:IsShown() then
            UI:UpdateHeader()
        end

        -- Cheap enough to check, and catches a minimap resized at any point.
        if Minimap and UI.lastMinimapWidth ~= Minimap:GetWidth() then
            UI:RepositionMinimapButton()
        end
    end)

    ns.RegisterEvent(self, "AUCTION_HOUSE_SHOW", function()
        UI:UpdateHeader()
        -- A new visit opens the one window once more (TSTabs:AtAuctionHouse).
        TSTabs.ahOpened = false
        UI.ahAsked = false
        UI:AttachToAuctionHouse()

        -- Blizzard's auction UI is load-on-demand, so on the first open of a
        -- session the frame may not exist yet when this event arrives.
        -- Re-anchor shortly after in case it appeared late.
        C_Timer.After(0.5, function()
            if ns.Scanner.isAuctionHouseOpen then
                UI:AttachToAuctionHouse()
            end
        end)

        -- The auction house throttle clears on its own with no event to say
        -- so. Without this the Post button stays greyed out, explaining that
        -- the house is busy, long after it stopped being busy.
        if UI.postTicker then UI.postTicker:Cancel() end

        -- It used to rebuild the sell lists every second whatever happened,
        -- walking the bags and pricing every stack three times over. Now it
        -- rebuilds only when something they are made from has changed; a
        -- second with nothing new costs a handful of comparisons.
        UI.sellListKey = nil
        UI.visitAt = GetTime and GetTime() or nil
        UI.postTicker = C_Timer.NewTicker(1, function()
            if not ns.Scanner.isAuctionHouseOpen then return end

            if not UI:SellListLook() then
                -- Still each second, and cheap: the panel steps back in when
                -- the character window closes, and follows the main window
                -- when it is dragged, and neither has an event.
                if ns.PostPanel and ns.PostPanel.Place then ns.PostPanel:Place() end
                -- The Sell list held its order under the mouse; sorted
                -- again once the mouse has left it.
                if ns.PostPanel and ns.PostPanel.LetGoOfOrder then ns.PostPanel:LetGoOfOrder() end
            end
        end)

        -- A second, faster ticker purely for the countdown. One second is too
        -- coarse for a wait that is often only a second or two: the number
        -- would jump or sit still, which is what a broken button looks like.
        -- Kept apart from the ticker above because that one rebuilds the sell
        -- list and walks the bags, which is far too much to do four times a
        -- second.
        if UI.waitTicker then UI.waitTicker:Cancel() end

        UI.waitTicker = C_Timer.NewTicker(0.25, function()
            UI:UpdateWaitLabels()
        end)
    end)

    -- The sell lists follow the bags and the auction house at once
    -- (UI:SellListSoon), with the ticker above as the backstop.
    ns.RegisterEvent(self, "BAG_UPDATE_DELAYED", function() UI:SellListSoon() end)
    ns.RegisterEvent(self, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() UI:SellListSoon() end)

    -- "At The Auction House:" alone says what opens there (UI.WindowAt).
    -- "Open By Itself At:" Vendors is for vendors only: it used to open the
    -- window here too, past Stay Closed (a player's report, 2026-12-10;
    -- tools/test_stayclosed.lua).
    ns.RegisterEvent(self, "AUCTION_HOUSE_SHOW", function()
        pcall(UI.ArrivedAt, UI, "auction")
    end)
    -- "At The Mailbox:" Full Window or Round Button (UI.WindowAt). A moment
    -- later, so the one window knows it is at the mailbox.
    ns.RegisterEvent(self, "MAIL_SHOW", function()
        local function arrive()
            if ns.QueueMailPanel and ns.QueueMailPanel.MailboxOpen and not ns.QueueMailPanel.MailboxOpen() then return end
            pcall(UI.ArrivedAt, UI, "mail")
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, arrive) else arrive() end
    end)
    ns.RegisterEvent(self, "MAIL_CLOSED", function()
        TSTabs:DockClosed("mail")
        UI:CloseWithShop("mail")
    end)
    ns.RegisterEvent(self, "MERCHANT_SHOW", function() UI:OpenWithShop("merchant") end)
    ns.RegisterEvent(self, "MERCHANT_CLOSED", function() UI:CloseWithShop("merchant") end)

    ns.RegisterEvent(self, "AUCTION_HOUSE_CLOSED", function()
        UI:CloseWithShop("auction")
        UI:UpdateHeader()
        if UI.auctionBar then UI.auctionBar:Hide() end
        if ns.PostPanel then ns.PostPanel:Hide() end

        -- Back to wherever the window normally lives.
        UI:RestorePosition("windowPosition")

        if UI.postTicker then
            UI.postTicker:Cancel()
            UI.postTicker = nil
        end

        if UI.waitTicker then
            UI.waitTicker:Cancel()
            UI.waitTicker = nil
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Tradeskills in the one Blackthornes window (the owner said build it,
-- 2026-10-30). With "One Window:" ticked, the window and its tabs, Settings
-- among them, are laid into the one window's area, bare of their own rim
-- and grip, and handed back when it closes or another addon is picked.
-- At the auction house, while the one window docks there, the drawer is
-- its Auction House tab and only the tabs that help there show
-- (UI.AUCTION_TABS, TSTabs:Settle).
-- ---------------------------------------------------------------------------

TSTabs.area = nil
TSTabs.wanted = nil
TSTabs.leaving = false
TSTabs.switching = false
TSTabs.atAuction = false
TSTabs.ahOpened = false

local function TSShown(frame)
    if not frame then return false end
    local ok, shown = pcall(frame.IsShown, frame)
    return ok and shown == true
end

--- The copy of the one window that draws it, or nil.
function TSTabs.One()
    local SharedWindow = ns.SharedWindow
    if not (SharedWindow and SharedWindow.Drawer) then return nil end
    local ok, drawer = pcall(SharedWindow.Drawer)
    local api = ok and type(drawer) == "table" and drawer.api or nil
    return type(api) == "table" and api or nil
end

--- True while Tradeskills shows in the one window.
function TSTabs:Hosted()
    return self.area ~= nil
end

-- What the window wears, put out of sight inside the one window and back
-- after: the trim (plate, portrait, close and fold gems, corners), the size
-- grip and the rim drawn on the frame itself.
local function TSBare(bare)
    local frame = UI.window
    if not frame then return end
    local trim = rawget(frame, "titan")
    if trim and trim.SetShown then trim:SetShown(not bare) end
    local grip = UI.sizeGrip
    if grip and grip.SetShown then grip:SetShown(not bare) end
    -- The gems go with the trim, so the scan button moves up to the edge.
    UI:PlaceScanButton(bare)
    if bare then
        if TSTabs.bareRim then return end
        local kept = {}
        local ok, regions = pcall(function() return { frame:GetRegions() } end)
        for _, region in ipairs(ok and regions or {}) do
            local okLayer, layer = pcall(region.GetDrawLayer, region)
            if okLayer and layer == "BORDER" and region:IsShown() then
                region:Hide()
                kept[#kept + 1] = region
            end
        end
        TSTabs.bareRim = kept
        pcall(frame.RegisterForDrag, frame)
    else
        for _, region in ipairs(TSTabs.bareRim or {}) do region:Show() end
        TSTabs.bareRim = nil
        pcall(frame.RegisterForDrag, frame, "LeftButton")
    end
end

--- Lay the window into the area, filling it.
function TSTabs:LayIn()
    local frame, area = UI.window, self.area
    if not (frame and area) then return end
    if ns.Motion then pcall(ns.Motion.Settle, ns.Motion, frame) end
    if frame:GetParent() ~= area then frame:SetParent(area) end
    frame:ClearAllPoints()
    -- In the glass look the tabs sit inside the window's glass, which reaches
    -- TAB_HANG below it (Glass.TabsInside). Hung below the area they fell
    -- out past the one window's foot, its glass with them (a report,
    -- 2026-12-19), so the window stops short of the foot and the tabs fill
    -- the rest.
    local hang = TSTabs.GlassHang()
    if hang > 0 then
        frame:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 0)
        frame:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, hang)
    else
        frame:SetAllPoints(area)
    end
    frame:SetScale(1)
    TSBare(true)
    TSTabs:HangStrips()
end

--- Hang the tab rows from the one window's own bottom edge, not the area's,
--- and show the one for where it is: the auction house's row while docked
--- there, else the usual one. Again after each dock, since the area moves.
function TSTabs:HangStrips()
    local area = self.area
    if not area then return end
    if TSTabs.GlassHang() > 0 then
        -- Inside the glass: under the window, within the area, as on its own.
        local frame = UI.window
        local ok, width = pcall(area.GetWidth, area)
        for _, strip in ipairs(TSTabs.AllStrips()) do
            strip:ClearAllPoints()
            strip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", TAB_INSET, 0)
            if ok and type(width) == "number" and width > 0 and strip.SetRoom then
                strip:SetRoom(width - 2 * TAB_INSET)
            end
        end
        local showing = UI:ActiveStrip()
        for _, strip in ipairs(TSTabs.AllStrips()) do strip:SetShown(strip == showing) end
        return
    end
    local one = area:GetParent()
    local drop = 8
    if one then
        local okA, a = pcall(area.GetBottom, area)
        local okO, o = pcall(one.GetBottom, one)
        if okA and okO and type(a) == "number" and type(o) == "number" then drop = a - o end
    end
    local ok, width = pcall(area.GetWidth, area)
    for _, strip in ipairs(TSTabs.AllStrips()) do
        strip:ClearAllPoints()
        strip:SetPoint("TOPLEFT", area, "BOTTOMLEFT", TAB_INSET, -drop)
        if ok and type(width) == "number" and width > 0 and strip.SetRoom then
            strip:SetRoom(width - 2 * TAB_INSET)
        end
    end
    local showing = UI:ActiveStrip()
    for _, strip in ipairs(TSTabs.AllStrips()) do strip:SetShown(strip == showing) end
end

--- How far the window's glass reaches below it over its tabs: TAB_HANG in
--- the glass look, else 0 (the tabs hang below, out over the world).
function TSTabs.GlassHang()
    local frame = UI.window
    if type(frame) ~= "table" then return 0 end
    local hang = tonumber(rawget(frame, "glassTabsInside"))
    return hang and hang > 0 and hang or 0
end

--- Every row of tabs the window has: the usual, the auction house's and
--- each dock place's.
function TSTabs.AllStrips()
    local list = { UI.tabStrip, UI.ahTabStrip }
    for _, strip in pairs(UI.dockStrips or {}) do list[#list + 1] = strip end
    return list
end

--- Give the window back its own place, size and scale. After the area is
--- let go, since the place and scale calls wait while it is set.
function TSTabs:LayOut()
    local frame = UI.window
    if not frame then return end
    frame:SetParent(UIParent)
    -- The game hands a frame its new parent's layer: on UIParent's MEDIUM it
    -- sat under the craft queue, and a click could not bring it forward
    -- (Discord, 2026-12-05). Back on its own layer, raised on click.
    pcall(frame.SetFrameStrata, frame, UI.STRATA)
    if frame.SetToplevel then frame:SetToplevel(true) end
    TSBare(false)
    for _, strip in ipairs(TSTabs.AllStrips()) do
        strip:ClearAllPoints()
        strip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", TAB_INSET, 0)
        if strip.SetRoom then strip:SetRoom(WINDOW_WIDTH - 2 * TAB_INSET) end
        strip:SetShown(strip == UI.tabStrip)
    end
    frame:ClearAllPoints()
    frame:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    frame:SetScale(UI:GetWindowScale())
    UI:RestorePosition()
end

--- Grow the one window until its area holds the window's own size.
function TSTabs:Grow()
    local area = self.area
    local one = area and area:GetParent()
    if not one then return end
    local okW, areaW = pcall(area.GetWidth, area)
    local okH, areaH = pcall(area.GetHeight, area)
    if okW and type(areaW) == "number" and areaW > 0 and areaW < WINDOW_WIDTH then
        one:SetWidth(one:GetWidth() + (WINDOW_WIDTH - areaW))
    end
    -- In the glass look the tabs take room inside the area too.
    local need = WINDOW_HEIGHT + TSTabs.GlassHang()
    if okH and type(areaH) == "number" and areaH > 0 and areaH < need then
        one:SetHeight(one:GetHeight() + (need - areaH))
    end
    if ns.SharedWindow and ns.SharedWindow.Fit then ns.SharedWindow.Fit(one) end
end

--- Open the window, on a tab when one is asked for.
function TSTabs:Open(key)
    UI:Show()
    if key then UI:SelectTab(key) end
end

--- Hear the one window dock, move while docked and undock, once, so the
--- tabs follow. Also on the way in: joined at the auction house with the
--- swap gem, the one window docks after Tradeskills is in, and nothing else
--- had asked to hear it (2026-12-19).
function TSTabs:HearDocks(One)
    One = One or TSTabs.One()
    if self.watching or not (One and One.Watch) then return end
    self.watching = true
    pcall(One.Watch, function() TSTabs:Settle() end)
end

--- Tradeskills goes into the one window: called by it (host.enter).
function TSTabs:Enter(area)
    if not area then return end
    self.area = area
    TSTabs:HearDocks()
    UI:Build()
    UI:AskedAtAuction()
    TSTabs:LayIn()
    TSTabs:Grow()
    local key = self.wanted
    self.wanted = nil
    TSTabs:Open(key)
    TSTabs:Settle()
end

--- Tradeskills goes back: called by the one window (host.leave).
function TSTabs:Leave()
    if not self.area then return end
    self.leaving = true
    self.arriving, UI.drawHeld = nil, nil
    if TSShown(UI.window) then
        local ok, err = pcall(UI.window.Hide, UI.window)
        if not ok and ns.Debug then ns.Debug("one window leave:", tostring(err)) end
    end
    self.area = nil
    TSTabs:Settle()
    TSTabs:LayOut()
    if ns.PostPanel and ns.PostPanel.Reflow then pcall(ns.PostPanel.Reflow, ns.PostPanel) end
    self.leaving = false
end

-- How long a tab picked as the one window opens for a game window waits
-- for that window's own tab to take over, in seconds (TSTabs:HoldDraw).
TSTabs.ARRIVAL_WAIT = 1

local function Now()
    local ok, now = pcall(GetTime)
    return ok and type(now) == "number" and now or 0
end

--- The tab a game window's place brings into the one window, or nil.
function TSTabs.ArrivalTab(place)
    if place == "auction" then return "auctionhouse" end
    local dock = UI.DOCK_TABS[place]
    return dock and dock.key or nil
end

--- The one window is opening for the game window at `place`.
function TSTabs:Arriving(place)
    self.arriving, self.arrivingAt = place, Now()
end

--- Whether the one window now sits beside the game window it opened for.
function TSTabs:Arrived()
    local One = TSTabs.One()
    if not One then return true end
    local okDocked, docked = pcall(One.Docked)
    return okDocked and docked == true
end

--- True when the tab `key` is picked while the one window opens for a game
--- window whose own tab takes over a frame later, once the window docks
--- (TSTabs:Settle). The tab picked now is then drawn only if it is still up
--- after that. Opening a profession window built the remembered tab in
--- full (Disenchanting priced every deal), only to hide it under Crafting
--- the next frame: a hitch at every open (2026-12-03).
function TSTabs:HoldDraw(key)
    -- Out of sight (the one window just left, or folded away): drawn when
    -- the window shows again (TSTabs:DrawOnShow). Closing a profession
    -- window put the remembered tab back and built it in full for nobody.
    if not (UI.window and UI.window:IsShown()) then
        UI.drawHeld = key
        return true
    end
    local place = self.arriving
    if not place then return false end
    if key == TSTabs.ArrivalTab(place) or Now() - (self.arrivingAt or 0) > TSTabs.ARRIVAL_WAIT then
        self.arriving = nil
        return false
    end
    UI.drawHeld = key
    if not self.holdTimer then
        self.holdTimer, self.holdTries = true, 0
        C_Timer.After(0.05, function() TSTabs:DrawHeld() end)
    end
    return true
end

--- The window came back into sight: the tab picked while it was away is
--- drawn, a moment later, unless picking it again drew it (UI:Show) or a
--- game window's tab is about to take over (TSTabs:DrawHeld does that one).
function TSTabs:DrawOnShow()
    if not UI.drawHeld then return end
    C_Timer.After(0, function()
        local key = UI.drawHeld
        if not key or TSTabs.arriving or TSTabs.holdTimer then return end
        UI.drawHeld = nil
        local tab = UI.tabs and UI.tabs[key]
        if tab and key == UI.activeTab and UI.window and UI.window:IsShown() then UI:DrawTab(tab) end
    end)
end

--- Draw the held tab once the game window's tab had its chance: dropped
--- if another tab took over, drawn if it is still the one up.
function TSTabs:DrawHeld()
    self.holdTimer = nil
    local key = UI.drawHeld
    if not key then return end
    if UI.activeTab ~= key then
        UI.drawHeld = nil
        return
    end
    local waited = Now() - (self.arrivingAt or 0)
    self.holdTries = (self.holdTries or 0) + 1
    if self.arriving and not TSTabs:Arrived() and waited <= TSTabs.ARRIVAL_WAIT
        and self.holdTries <= TSTabs.ARRIVAL_WAIT / 0.05 then
        self.holdTimer = true
        C_Timer.After(0.05, function() TSTabs:DrawHeld() end)
        return
    end
    self.arriving, UI.drawHeld = nil, nil
    local tab = UI.tabs and UI.tabs[key]
    if tab and UI.window and UI.window:IsShown() then UI:DrawTab(tab) end
end

--- The auction house opened (UI:AttachToAuctionHouse). With the one window
--- on, it opens there once a visit, on Tradeskills, and the drawer becomes
--- its Auction House tab. True while that is so, so the drawer stays put.
function TSTabs:AtAuctionHouse()
    local One = TSTabs.One()
    if not (One and One.Hosts and One.Hosts("tradeskills")) then return false end
    TSTabs:HearDocks(One)
    -- "At The Auction House:" (UI.WindowAt): Slim Panel leaves the one
    -- window shut and the drawer hangs beside the auction house; Round
    -- Button opens it folded. Opened by the player on this visit, it opens.
    local choice = UI.WindowAt("auction")
    local fold = false
    if not self.ahOpened and UI.AuctionWanted() and (choice ~= "slim" or UI.ahAsked == true) then
        self.ahOpened = true
        local okOpen, isOpen = pcall(One.IsOpen)
        if not self.area and not (okOpen and isOpen) then
            UI.openedFor = "auction"
            fold = choice == "button" and UI.ahAsked ~= true
            TSTabs:Arriving("auction")
        end
        pcall(One.Open, "tradeskills")
    end
    local okPlace, place = pcall(One.Place)
    local okDocked, docked = pcall(One.Docked)
    if okPlace and place == "auction" and not (okDocked and docked) then pcall(One.Dock) end
    if fold then UI.FoldSoon(TSTabs.OneFrame(), true) end
    TSTabs:Settle()
    return self.atAuction
end

--- The profession window or the mailbox opened (CraftPanel:Attach,
--- QueueMailPanel). With the one window on, it opens there once a visit,
--- on Tradeskills, and the panel becomes that place's first tab. True while
--- that is so, so the panel stays in the one window. In a fight nothing
--- moves and the panel hangs beside the game's window as before.
function TSTabs:AtDock(place)
    local One = TSTabs.One()
    if not (One and One.Hosts and One.Hosts("tradeskills")) then return false end
    if InCombatLockdown and InCombatLockdown() then return self.atDock == place end
    TSTabs:HearDocks(One)
    self.dockOpened = self.dockOpened or {}
    -- Slim Panel or Stay Closed for this place (UI.WindowAt; "Small Craft
    -- Queue:" ticked reads as Slim Panel, a player's request, 2026-11-17):
    -- the small pane or list hangs beside the game's window, and the one
    -- window stays shut there. Opened already, the pane moves into it as
    -- always.
    local choice = UI.WindowAt(place)
    local fold = false
    if not self.dockOpened[place] and (choice == "slim" or choice == "closed") then
        local okOpenNow, openNow = pcall(One.IsOpen)
        if not (okOpenNow and openNow) then return false end
    end
    if not self.dockOpened[place] then
        self.dockOpened[place] = true
        -- No room beside the profession window for the one window at a
        -- size that can be read: it stays shut, and the slim strip inside
        -- the profession window shows (UI/CraftStrip.lua). Opened already,
        -- the one window docks as always.
        local Strip = ns.CraftStrip
        local okOpenNow, openNow = pcall(One.IsOpen)
        if place == "profession" and not (okOpenNow and openNow) and Strip and Strip.OneHasRoom then
            local okRoom, room = pcall(Strip.OneHasRoom, Strip, One)
            if okRoom and room == false then
                self.noRoomAt = place
                return false
            end
        end
        self.noRoomAt = nil
        local okOpen, isOpen = pcall(One.IsOpen)
        if not self.area and not (okOpen and isOpen) then
            UI.openedFor = place
            fold = choice == "button"
            TSTabs:Arriving(place)
        end
        pcall(One.Open, "tradeskills")
    end
    local okPlace, now = pcall(One.Place)
    local okDocked, docked = pcall(One.Docked)
    if okPlace and now == place and not (okDocked and docked) then pcall(One.Dock) end
    TSTabs:Settle()
    if fold then UI.FoldSoon(TSTabs.OneFrame(), true) end
    return self.atDock == place
end

--- The game's window closed: the next visit opens the one window again.
function TSTabs:DockClosed(place)
    if self.dockOpened then self.dockOpened[place] = nil end
end

--- True while the one window is up and docked beside the auction house.
function TSTabs.OneStaysHere(One)
    if not One then return false end
    local okOpen, isOpen = pcall(One.IsOpen or function() return false end)
    local okDocked, docked = pcall(One.Docked or function() return false end)
    return okOpen and isOpen == true and okDocked and docked == true
end

--- Swap between the usual tabs and the auction house's as the one window
--- docks at the auction house or leaves it. Called after every dock and
--- undock (One.Watch), and as Tradeskills goes in or out.
function TSTabs:Settle()
    TSTabs:SettleDock()
    local One = TSTabs.One()
    local on = false
    if self.area and One then
        local okPlace, place = pcall(One.Place)
        local okDocked, docked = pcall(One.Docked)
        on = okPlace and place == "auction" and okDocked and docked == true
    end
    if on == self.atAuction then
        if on then TSTabs:HangStrips() end
        return
    end
    local PostPanel = ns.PostPanel
    if on then
        self.beforeAH = UI.activeTab ~= "auctionhouse" and UI.activeTab or nil
        self.atAuction = true
        TSTabs:HangStrips()
        if PostPanel and PostPanel.IntoOne then pcall(PostPanel.IntoOne, PostPanel, UI.ahContainer) end
        UI:SelectTab("auctionhouse")
    else
        self.atAuction = false
        if PostPanel and PostPanel.OutOfOne then pcall(PostPanel.OutOfOne, PostPanel) end
        TSTabs:HangStrips()
        -- Another addon picked on the rail while the one window still sits
        -- beside the auction house: the drawer stays in the one window like
        -- a tab, out of sight until Tradeskills is picked again. Out on its
        -- own it was laid beside the auction house, on top of that addon.
        local okPlace, place = pcall(One and One.Place or function() end)
        if okPlace and place == "auction" and PostPanel and PostPanel.Attach
            and UI.AuctionWanted() and not TSTabs.OneStaysHere(One) then
            pcall(PostPanel.Attach, PostPanel)
        end
        -- Lit again on the usual row too, which missed any pick made here.
        local key = UI.activeTab
        if key == "auctionhouse" then
            key = self.beforeAH
            if not (key and UI.tabs and UI.tabs[key]) then key = "profit" end
        end
        if key and UI.tabs and UI.tabs[key] then UI:SelectTab(key) end
        self.beforeAH = nil
    end
end

--- The same swap for the profession window and the mailbox (UI.DOCK_TABS):
--- docked there with Tradeskills in the one window, the panel that hung
--- beside the game's window moves in as the first tab; leaving, it goes
--- back and the tab open before comes back.
function TSTabs:SettleDock()
    local One = TSTabs.One()
    local want = nil
    if self.area and One then
        local okPlace, place = pcall(One.Place)
        local okDocked, docked = pcall(One.Docked)
        if okPlace and okDocked and docked == true and UI.DOCK_TABS[place] then want = place end
    end
    -- The Mail tab only while the list has something on it.
    if want then
        local panel = ns[UI.DOCK_TABS[want].panel]
        if panel and panel.HasWork then
            local ok, work = pcall(panel.HasWork, panel)
            if not (ok and work) then want = nil end
        end
    end
    if want == self.atDock then
        if want then TSTabs:HangStrips() end
        return
    end
    local was = self.atDock
    if was then
        local panel = ns[UI.DOCK_TABS[was].panel]
        if panel and panel.OutOfOne then pcall(panel.OutOfOne, panel) end
    end
    self.atDock = want
    TSTabs:HangStrips()
    if want then
        local dock = UI.DOCK_TABS[want]
        local key = UI.activeTab
        local wasDockTab = false
        for _, other in pairs(UI.DOCK_TABS) do
            if other.key == key then wasDockTab = true end
        end
        if not wasDockTab and key ~= "auctionhouse" then self.beforeDock = key end
        local panel = ns[dock.panel]
        local holder = UI.dockContainers and UI.dockContainers[want]
        if panel and panel.IntoOne and holder then pcall(panel.IntoOne, panel, holder) end
        UI:SelectTab(dock.key)
    else
        local key = self.beforeDock
        self.beforeDock = nil
        if not (key and UI.tabs and UI.tabs[key]) then key = (ns.db and ns.db.lastTab) or "profit" end
        key = UI.MOVED_TABS[key] or key
        if not (UI.tabs and UI.tabs[key]) or UI.tabs[key].opensWindow then key = "profit" end
        if not self.atAuction then UI:SelectTab(key) end
        -- The game's window may still be open (another addon picked on the
        -- rail): the panel goes back beside it, as before.
        if was then
            local panel = ns[UI.DOCK_TABS[was].panel]
            if panel and panel.BackBeside then pcall(panel.BackBeside, panel) end
        end
    end
end

--- What Tradeskills gives the one window when it joins.
TSTabs.host = {
    enter = function(area) TSTabs:Enter(area) end,
    leave = function() TSTabs:Leave() end,
    -- For the swap gem (SharedWindow.AddSwap): the tab up now, open on a
    -- tab wherever Tradeskills now belongs, and close its own window.
    tab = function() return TSTabs:SwapTab() end,
    show = function(key) TSTabs:SwapShow(key) end,
    hide = function() TSTabs:SwapHide() end,
}

--- The window is asked to open. With "One Window:" ticked and Tradeskills
--- not in it yet, the one window opens on Tradeskills instead, on that tab.
--- True when it did, so the caller stops there.
function TSTabs:Route(key)
    if self.area then return false end
    local One = TSTabs.One()
    if not (One and One.Hosts and One.Hosts("tradeskills")) then return false end
    self.wanted = key
    local ok, opened = pcall(One.Open, "tradeskills")
    if ok and opened then return true end
    self.wanted = nil
    return false
end

--- The window closed by itself (Escape, a click on its tab button): inside
--- the one window, the one window closes with it.
function TSTabs:Closed(frame)
    if not self.area or self.leaving or self.switching then return end
    -- A window built for the first time hides itself before it is laid
    -- in, and that is no close: only one inside the area counts.
    if frame and frame.GetParent and frame:GetParent() ~= self.area then return end
    local One = TSTabs.One()
    if One and One.Close then pcall(One.Close) end
end

--- "All Addons in One Window:": written to every loaded addon's save.
function TSTabs:SetOneWindow(on)
    local SharedWindow = ns.SharedWindow
    if not SharedWindow then return end
    SharedWindow.SetOn(on and true or false)
    if not on and self.area then
        local One = TSTabs.One()
        if One and One.Close then pcall(One.Close) end
    end
end

--- True for the tabs that are only there while docked beside a game
--- window (the Auction House, Crafting and Mail tabs).
function TSTabs.DockTab(key)
    if key == "auctionhouse" then return true end
    for _, dock in pairs(UI.DOCK_TABS) do
        if dock.key == key then return true end
    end
    return false
end

--- The tab up now, or nil when the window is shut.
function TSTabs:SwapTab()
    if not TSShown(UI.window) then return nil end
    return UI.activeTab
end

--- Open on `key` (nil: the tab it would open on anyway), in the one window
--- when it is on, else in Tradeskills' own window. A docked tab (the
--- auction house's, the profession window's, the mailbox's) is left where
--- it goes by itself: its drawer or pane hangs beside the game's window
--- again, as before the one window, and the own window stays shut.
function TSTabs:SwapShow(key)
    UI:Build()
    if key and TSTabs.DockTab(key) then
        if self.area or not TSTabs.One() or not TSTabs.One().On() then return end
        key = nil
    end
    if key and not UI.tabs[UI.MOVED_TABS[key] or key] then key = nil end
    if TSTabs:Route(key) then return end
    if key == "settings" then
        UI:OpenSettings()
        return
    end
    UI:Show()
    if key then UI:SelectTab(key) end
end

--- Close Tradeskills' own window.
function TSTabs:SwapHide()
    if self.area then return end
    if TSShown(UI.window) then UI:Hide() end
end

-- Kept folded through a /reload, its round button opens it (UI/FoldWindow.lua).
if ns.FoldWindow and ns.FoldWindow.Opener then
    ns.FoldWindow:Opener("Main", { open = function() UI:Show() end })
end
