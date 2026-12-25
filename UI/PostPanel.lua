-- Blackthornes Tradeskills -- UI/PostPanel.lua
-- The sell list, docked beside Blizzard's auction house: the one Tradeskills
-- drawer there (the owner's mockup, 2026-10-13), the full height of the
-- auction window, with Scan and Post Crafted in its header and List all at
-- its foot.
--
-- Listing can work through a whole bag, so what is about to be sold needs to
-- be visible before the first click rather than discovered one confirmation
-- dialog at a time. This is that list: everything postable, its price, and a
-- button per row for selling just the one.
--
-- Deliberately beside the auction house rather than inside our own window:
-- the decision to sell is made while looking at the auction house, and a list
-- behind another frame may as well not exist.

local _, ns = ...

local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- Headings and tab words in Title Case under the glass look (Core/Util.lua).
local function Titled(text)
    local fn = ns.Util and ns.Util.Titled
    if fn then return fn(text) end
    return text
end

local PostPanel = ns.NewModule("PostPanel")

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util
local unpack = unpack or table.unpack

-- Wider than it needs to be for the text alone: the amount to list sits beside
-- the button, and squeezing it in would have cost the item names their width.
-- At Normal text; Large and Larger make it wider by as much as the words grow
-- (LayMetrics), so a row keeps the room it has at Normal.
local PANEL_BASE = 372
local PANEL_WIDTH = PANEL_BASE
local ROW_HEIGHT = 34

-- Inside the gold rim: the header strip starts below the plate across the
-- top edge, and everything else below the header (UI/Main.lua's auction bar,
-- which carries the fold button, the scan's status and the two buttons).
local EDGE_PAD = 11
local HEADER_TOP = 18
local HEADER_HEIGHT = (ns.UI and ns.UI.AUCTION_BAR_HEIGHT) or 44
local CONTENT_TOP = -(HEADER_TOP + HEADER_HEIGHT + 7)

-- Folded, the drawer is its header, so Scan stays in reach.
PostPanel.FOLDED_HEIGHT = HEADER_TOP + HEADER_HEIGHT + EDGE_PAD
PostPanel.SUMMARY_LEAST = 18

-- The band at the foot with List all, the drawer's one gold button.
local FOOT_HEIGHT = 34
local LIST_BOTTOM = EDGE_PAD + FOOT_HEIGHT + 4

-- The row's post button reads List, Check Price, or Sell Anyway while Butler says wait,
-- Checking, Listing, Listed or List It (Quick List, 2026-11-29),
-- or a short wait label, so it is as wide as the longest of those. Every
-- row keeps the same width, so the rows stay lined up.
-- "Listing" and "Listed" already name columns, nouns in other languages, so
-- the button's words have keys of their own.
local LISTING_WORD = L["Listing##row"]
if LISTING_WORD == "Listing##row" then LISTING_WORD = "Listing" end
local LISTED_WORD = L["Listed##row"]
if LISTED_WORD == "Listed##row" then LISTED_WORD = "Listed" end
local QUANTITY_WIDTH = 42

-- The red x that ignores an item, at the row's right end past List. A
-- symbol rather than the word: "Ignore" would have cost the item names their
-- room. Beside the amount box it read as "x 8", so it sits apart from it.
local IGNORE_WIDTH = 20

-- Queue From Sell List (the owner said build it, 2026-11-23): a row Craft
-- First keeps back shows a gold Queue button where the amount box sits (it
-- lists the whole stack anyway), "Queued" with a check once the queue has
-- the crafts. "Queue" alone already names the Queue tab, a noun in other
-- languages, so the button's word has a key of its own.
local CHECK = "|TInterface\\AddOns\\Blackthornes_TS\\Media\\Arrow\\Check:12:12|t"
local QUEUE_WORD = L["Queue##sell"]
if QUEUE_WORD == "Queue##sell" then QUEUE_WORD = "Queue" end
local QUEUED_WORD = CHECK .. " " .. L["Queued"]

-- Skip, beside List It, while "Ask Before Listing" asks on the row (Quick
-- List, 2026-11-29). As wide as its word. It stands where the amount box
-- and the x are; past their room, the row's text gives way.
PostPanel.LISTING_WORD, PostPanel.LISTED_WORD = LISTING_WORD, LISTED_WORD

-- Measured by LayMetrics, once at load and again as the drawer is built,
-- when the save has said which Text Size to draw at.
local BUTTON_WIDTH, POST_WIDTH, TEXT_INSET = 46, 46, 0
local QUEUE_WIDTH, QUEUE_INSET, SKIP_WIDTH, SKIP_EXTRA = QUANTITY_WIDTH, 0, 34, 0

-- A row's lines, from the top: the name, then the price line under it.
-- Set by LayMetrics from the Text Size (at Normal: 4, 19, 15, 12 and 34).
local NAME_TOP = 4
local DETAIL_Y = 19      -- the price line's top
local DETAIL_LINE = 15   -- from the price line's top to a tall note's
local NOTE_LINE = 12     -- a line of a row's note, at the "tiny" size
local FIELD_HEIGHT = 14  -- the box round the price line
local DETAIL_SIZE = 10   -- the price line's words, "tiny"
local SELL_LINE = 28     -- one line of the Sell tab's switches

--- A size table of the theme's, when it holds numbers.
local function SizeTable(key)
    local sizes = Theme and rawget(Theme, key)
    if type(sizes) == "table" and type(sizes.small) == "number" and type(sizes.tiny) == "number" then
        return sizes
    end
end

--- How wide `word` draws at a label size, at the Text Size picked when it
--- can be read. Before a font can be asked, about 8 units a letter at
--- "small", more at a bigger size.
local function WordWidth(size, word)
    if type(word) ~= "string" then return nil end
    local measure = Theme and (Theme.MeasureNow or Theme.MeasureText)
    if type(measure) == "function" then
        local ok, width = pcall(measure, size, word)
        if ok and type(width) == "number" then return width end
    end
    local letters = select(2, word:gsub("[^\128-\191]", ""))
    local sizes = SizeTable("sizes")
    local scale = sizes and type(sizes[size]) == "number" and (sizes[size] / 11) or 1
    return letters * 8 * scale
end

--- The widths and heights that follow the words: the buttons as wide as
--- their words, the text's room beside them, the drawer as much wider as
--- the words grow at Large and Larger text, and the row's lines as tall as
--- their size. Run at load and again when the drawer is built: the files load
--- before the save says which Text Size to draw at, and words measured then
--- came up short at Larger text (a player's screenshot, 2026-12-18).
local function LayMetrics()
    -- Wider when the List or Search word needs it (German runs longer).
    BUTTON_WIDTH = 46
    for _, word in ipairs({ L["List"], L["Search"] }) do
        local width = WordWidth("small", word)
        if width then BUTTON_WIDTH = math.max(BUTTON_WIDTH, width + 10) end
    end

    POST_WIDTH = BUTTON_WIDTH
    for _, word in ipairs({ L["List"], L["Check Price"], L["Sell Anyway"], L["wait"],
            L["Checking"], LISTING_WORD, LISTED_WORD, L["List It"] }) do
        local width = WordWidth("small", word)
        if width then POST_WIDTH = math.max(POST_WIDTH, width + 14) end
    end

    -- The words' size against Normal's: the drawer grows by as much, so the
    -- item names keep the room they have at Normal text.
    local sizes = SizeTable("sizes")
    local base = SizeTable("BASE_SIZES")
    local grow = 1
    if sizes and base and base.small > 0 then grow = sizes.small / base.small end

    -- The drawer grows by what the post button gained, so names keep their room.
    PANEL_WIDTH = math.floor(PANEL_BASE * grow + 0.5) + (POST_WIDTH - BUTTON_WIDTH)

    -- Right margin, ignore, gap, button, gap, quantity box, gap before the text.
    TEXT_INSET = 6 + IGNORE_WIDTH + 6 + POST_WIDTH + 6 + QUANTITY_WIDTH + 10

    QUEUE_WIDTH = QUANTITY_WIDTH
    for _, word in ipairs({ QUEUE_WORD, L["Queued"] }) do
        local width = WordWidth("small", word)
        -- The check before "Queued" takes 12 more and a space.
        if width then QUEUE_WIDTH = math.max(QUEUE_WIDTH, width + 14 + 16) end
    end
    -- The text gives way by what the Queue button needs past the amount box.
    QUEUE_INSET = TEXT_INSET + math.max(0, QUEUE_WIDTH - QUANTITY_WIDTH)
    PostPanel.QUEUE_WIDTH = QUEUE_WIDTH

    SKIP_WIDTH = 34
    local skip = WordWidth("small", L["Skip"])
    if skip then SKIP_WIDTH = math.max(SKIP_WIDTH, skip + 14) end
    SKIP_EXTRA = math.max(0, SKIP_WIDTH - (IGNORE_WIDTH + 6 + QUANTITY_WIDTH))
    PostPanel.SKIP_WIDTH = SKIP_WIDTH

    -- The lines: a name at "small", the price line under it at "tiny".
    local small = (sizes and sizes.small) or 11
    local tiny = (sizes and sizes.tiny) or 10
    NAME_TOP = 4
    -- The price box starts under the name's line, never on its last letters.
    DETAIL_Y = NAME_TOP + small + 4
    DETAIL_LINE = tiny + 5
    NOTE_LINE = tiny + 2
    FIELD_HEIGHT = tiny + 4
    DETAIL_SIZE = tiny
    ROW_HEIGHT = DETAIL_Y + tiny + 5
    -- The switch's knob is drawn a third taller than its track; a line of
    -- them leaves room under the knobs for the words beside the last one.
    SELL_LINE = 28
    PostPanel.ROW_HEIGHT, PostPanel._PANEL_WIDTH = ROW_HEIGHT, PANEL_WIDTH
end
LayMetrics()
PostPanel._LayMetrics = LayMetrics

--- The numbers LayMetrics worked out, for the tests.
function PostPanel._Metrics()
    return { panelWidth = PANEL_WIDTH, textInset = TEXT_INSET, postWidth = POST_WIDTH,
        buttonWidth = BUTTON_WIDTH, nameTop = NAME_TOP, detailY = DETAIL_Y,
        fieldHeight = FIELD_HEIGHT, rowHeight = ROW_HEIGHT, sellLine = SELL_LINE }
end

-- Clear of the auction window's bevelled edge without opening a gap you could
-- see the world through.
local PANEL_GAP = 6

-- Only used when Blizzard's auction window cannot be found at all.
local PANEL_FALLBACK_HEIGHT = 420

-- Short enough to still show a few rows. Below this the panel stops giving
-- way to the main window: at that point there is no arrangement that fits,
-- and a panel squeezed to nothing is worse than one that overlaps.
local PANEL_MIN_HEIGHT = 200

-- Remembers whether the panel is folded down to its title (UI/Collapse.lua).
local COLLAPSE_KEY = "postPanelCollapsed"

-- The Sell and Buy switch under the title. Buy is the craft queue's shopping
-- list, the one beside the profession window (2026-10-01: "could we
-- have a shopping list also appear on the actual AH UI somewhere that's not
-- in the way?"). Sharing this panel puts it at the auction house without
-- taking any more of the screen.
local SWITCH_HEIGHT = 28
local SHOPPING_ROW_HEIGHT = 28

-- The shopping list walks the queue, the bags and every character's saved
-- counts, too much for the one-second ticker; at most this often instead.
local SHOPPING_REFRESH_SECONDS = 2

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

-- Declared early because typing in a row's quantity box redraws that one row.
-- Rebuilding the list instead would scroll it back to the top, and losing your
-- place every time you change a number is worse than the problem being solved.
local UpdateRow

--- Is the player part-way through typing a number into this box?
--
-- Guarded rather than called outright: this client has gaps in the frame API,
-- and a missing HasFocus would turn a redraw into an error.
local function BeingTyped(box)
    return box.editBox.HasFocus and box.editBox:HasFocus()
end

--- Is a LIST box anywhere in this list being typed into?
--
-- The list is redrawn every second at the auction house, sorted by value,
-- and rows are reused. Redrawn mid-number, the box being typed in could end
-- up on a different item, and the number went to that one when it was
-- entered. So the redraw waits until the typing is done.
local function TypingInList(list)
    for _, row in ipairs((list and list.rows) or {}) do
        if row.quantity and row:IsShown() and BeingTyped(row.quantity) then
            return true
        end
    end
    return false
end

--- Enter whatever is half-typed in a LIST box of this list, as Enter would.
--
-- Clicking a button does not take the keyboard from a box, so a number typed
-- and not yet entered was still waiting when List was clicked: the old
-- amount was listed, often the whole stack, with the new one on screen.
local function CommitTyping(list)
    for _, row in ipairs((list and list.rows) or {}) do
        if row.quantity and BeingTyped(row.quantity) then
            row.quantity.editBox:ClearFocus()
        end
    end
end

local function CreateRow(row)
    -- The item's icon at the start of the name line, as the bags draw it.
    row.icon = Theme.CreateItemIcon(row, 13)
    row.icon:SetPoint("TOPLEFT", 8, -3)

    -- Right edges tied to the row, which is narrower than the panel (the
    -- list is inset, and narrower again with the scrollbar). Widths taken
    -- from the panel ran the text under the quantity box and List button.
    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("TOPLEFT", 25, -NAME_TOP)
    row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -TEXT_INSET, -NAME_TOP)

    -- The list whose rules it follows (Logic/ListRules.lua), or "Own price"
    -- when its own price on the Prices tab wins, at the end of the name line.
    if ns.ListRulesUI then
        row.chip = ns.ListRulesUI.CreateChip(row, { plain = true })
        row.chip:SetPoint("TOPRIGHT", row, "TOPRIGHT", -TEXT_INSET, -NAME_TOP)
    end

    row.detail = Theme.CreateLabel(row, "tiny", "muted")
    row.detail:SetPoint("TOPLEFT", 8, -DETAIL_Y)
    row.detail:SetPoint("TOPRIGHT", row, "TOPRIGHT", -TEXT_INSET, -DETAIL_Y)

    -- The price line is a field: click it to set your own price each, or a
    -- total (UI/PriceEditor.lua, asked 2026-10-08 to sell a bad buy under
    -- market). Drawn as a box with a gold edge that lights under the mouse,
    -- so it reads as something to click rather than plain text.
    local field = CreateFrame("Button", nil, row)
    field:SetPoint("TOPLEFT", row.detail, "TOPLEFT", -4, 2)
    field:SetHeight(FIELD_HEIGHT)
    field:SetWidth(60)
    Theme.Fill(field, "panel", 0.6)
    Theme.Border(field, "metal", 0.45)
    if Theme.Halo then Theme.Halo(field, 4, 0) end
    -- The text stays on top of the box.
    row.detail:SetParent(field)
    row.detail:SetDrawLayer("OVERLAY")
    field:SetScript("OnEnter", function(self)
        Theme.SetBorderColor(self, "accentHi")
        if rawget(self, "haloTextures") then Theme.SetHalo(self, 0.25) end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Set your own price"], 1, 1, 1)
        GameTooltip:AddLine(L["Click to set a price each, or a total for the stack."], 0.9, 0.9, 0.9, true)
        if row.data and row.data.priceBasis == "chosen" and row.data.suggestedPrice then
            GameTooltip:AddDoubleLine(L["Suggested"],
                Util.FormatMoney(row.data.suggestedPrice, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    field:SetScript("OnLeave", function(self)
        Theme.SetBorderColor(self, "metal", 0.45)
        if rawget(self, "haloTextures") then Theme.SetHalo(self, 0) end
        GameTooltip:Hide()
    end)
    field:SetScript("OnClick", function()
        CommitTyping(PostPanel.list)
        if row.data and ns.PriceEditor then ns.PriceEditor:Open(row.data, PostPanel.frame) end
    end)
    row.priceField = field

    -- A click on the icon opens its Price History and picks the row
    -- (Widgets.PriceHistorySpot). The price box stays on top of it.
    local spot = Widgets.PriceHistorySpot and Widgets.PriceHistorySpot(row, {
        right = 25,
        item = function(line) return line.itemID, line.link end,
        onClick = function(line, itemID, link)
            CommitTyping(PostPanel.list)
            if not PostPanel:IsPicked(line) then PostPanel:Pick(itemID, link) end
        end,
    })
    local level = spot and spot.GetFrameLevel and spot:GetFrameLevel()
    if type(level) == "number" and field.SetFrameLevel then field:SetFrameLevel(level + 1) end

    row.post = Widgets.CreateButton(row, L["List"], function()
        CommitTyping(PostPanel.list)
        if not row.data then return end

        -- "Ask Before Listing" asked on this row: the button is List It,
        -- and this click is the one that lists.
        local asking = ns.Posting.AskingFor and ns.Posting:AskingFor(row.data.itemID)
        if asking then
            ns.Posting:AcceptConfirm(asking)
            return
        end

        -- Butler says wait: Sell Anyway tells Butler first, so it stops
        -- waiting for this visit, then lists it at the price shown.
        if row.data.butlerWait and ns.SisterKeeps then
            ns.SisterKeeps:SellAnyway(row.data.itemID)
        end
        PostPanel:ListRow(row.data, IsShiftKeyDown and IsShiftKeyDown())
    end, { width = POST_WIDTH, height = 18 })
    row.post:SetPoint("RIGHT", -(6 + IGNORE_WIDTH + 6), 0)

    -- Shift held over List: it reads List Anyway, the box shows the whole
    -- stack, and the tooltip says so (PostPanel:ShowShift).
    row.post.tooltipFunc = function(_, tooltip, wait)
        return PostPanel:ShiftTooltip(row, tooltip, wait)
    end
    if row.post.HookScript then
        row.post:HookScript("OnLeave", function() PostPanel:ShowShift(row, false) end)
    end

    -- How many to list, beside the button that lists them. Empty-handed this
    -- panel posted whole stacks with no way to say otherwise.
    row.quantity = Widgets.CreateNumberBox(row, {
        width = QUANTITY_WIDTH,
        height = 18,
        background = "panel",
        min = 1,
        onChange = function(value)
            if not row.data then return end

            ns.Posting:ApplyQuantity(row.data, value)
            UpdateRow(row, row.data)
        end,
    })
    row.quantity:SetPoint("RIGHT", row.post, "LEFT", -6, 0)

    -- The deposit this listing pays, on the name's line left of the amount
    -- box (a player asked, 2026-12-05). Known before a price check, from the
    -- item. Only the name gives way for it: the price line under it keeps
    -- its room (UpdateRow places it).
    row.deposit = Theme.CreateLabel(row, "small", "text")
    row.deposit:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(TEXT_INSET - 2), -NAME_TOP)
    pcall(row.deposit.SetWordWrap, row.deposit, false)

    -- Queue From Sell List: in the amount box's place on a row Craft First
    -- keeps back. Hidden on every other row.
    row.queue = Widgets.CreateButton(row, QUEUE_WORD, function()
        CommitTyping(PostPanel.list)
        if row.data then PostPanel:QueueRow(row.data) end
    end, { width = QUEUE_WIDTH, height = 18, primary = true })
    row.queue:SetPoint("RIGHT", row.post, "LEFT", -6, 0)
    row.queue.tooltipFunc = PostPanel.QueueTooltip
    row.queue:Hide()

    -- Takes the item off this list for good, on every character
    -- (2026-10-04). Settings lists what is ignored, with a Restore button for
    -- each, so a misclick is never for good.
    row.ignore = Widgets.CreateButton(row, "x", function()
        if not row.data then return end
        CommitTyping(PostPanel.list)

        -- By item, so every copy goes: a "Lead Band of the Wolf" ignores
        -- all Lead Bands, and Settings names it by the plain item name.
        local line = row.data
        ns.Posting:SetIgnored(line.itemID, true)
        ns.Print(L.Format("ignored %s: it no longer shows on Ready to sell. Restore it under Ignored items in Settings.",
            line.label or L["that item"]))
    end, { width = IGNORE_WIDTH, height = 18,
           tooltip = L["Hides this from Ready to sell. Restore it in Settings."] })
    row.ignore:SetPoint("RIGHT", -6, 0)

    -- Skip, beside List It, while "Ask Before Listing" asks on this row
    -- (Quick List, 2026-11-29). It stands where the amount box and the x
    -- are, which hide for the question.
    row.skip = Widgets.CreateButton(row, L["Skip"], function()
        local asking = row.data and ns.Posting.AskingFor and ns.Posting:AskingFor(row.data.itemID)
        if asking then ns.Posting:SkipConfirm(asking) end
    end, { width = SKIP_WIDTH, height = 18 })
    row.skip:SetPoint("RIGHT", -6, 0)
    row.skip:Hide()

    -- What the row has to say, under the price: "Price checked", the market
    -- and lowest prices while it asks, or that a listing did not go up.
    row.note = Theme.CreateLabel(row, "tiny", "muted")
    if row.note.SetJustifyH then row.note:SetJustifyH("LEFT") end
    row.note:Hide()

    -- The price trend and how long what's listed takes to sell, on a line
    -- of its own under the price (PostPanel.OutlookText).
    row.outlook = Theme.CreateLabel(row, "tiny", "muted")
    if row.outlook.SetJustifyH then row.outlook:SetJustifyH("LEFT") end
    pcall(row.outlook.SetWordWrap, row.outlook, false)
    row.outlook:Hide()
end

--- What one of this item is worth disenchanted, for an enchanter.
--
-- Only for a character that knows Disenchant (or a client that will not
-- say), since to anyone else it is not a choice they have.
-- @return value, beatsSale  -- nil when it does not apply
local function DisenchantFor(line)
    if not ns.Disenchant or not ns.Disenchanter then return nil end
    if ns.Disenchanter:Knows() == false then return nil end

    local value = ns.Disenchant:GetValue(line.itemID)
    if not value then return nil end

    return value, line.unitPrice ~= nil and value > line.unitPrice
end

PostPanel._DisenchantFor = DisenchantFor
PostPanel._CreateRow = CreateRow
PostPanel._TypingInList = TypingInList

--- Whether a row's detail line runs past the room it has. False when it
--- cannot be measured, so nothing is shortened on a guess.
--- What a row's post button says: Sell Anyway while Butler says wait,
--- Check Price when the click will look up the price first, else List.
--- Cheap enough for the label ticker: it never walks the bags.
local function PostLabel(line)
    -- What the listing is doing comes first (Posting:RowState).
    local state = line and ns.Posting and ns.Posting.RowState and ns.Posting:RowState(line.itemID)
    if state == "asking" then return L["List It"] end
    if state == "listing" then return LISTING_WORD end
    if state == "listed" then return LISTED_WORD end
    if state == "checking" then return L["Checking"] end
    if line and line.butlerWait and not line.held then return L["Sell Anyway"] end
    if line and PostPanel.shiftKey ~= nil and PostPanel.shiftKey == PostPanel.ShiftKey(line) then
        return L["List Anyway"]
    end
    local posting = ns.Posting
    if line and posting and posting.ClickChecksFirst and posting:ClickChecksFirst(line.itemID) then
        return L["Check Price"]
    end
    return L["List"]
end
PostPanel._PostLabel = PostLabel

local function DetailTooWide(row)
    local label = row.detail
    -- Theme.TextWidth, because a label's own GetStringWidth can stop at the
    -- label's width, and then nothing is ever too wide.
    local width = Theme.TextWidth(label)
    if not width then return false end

    local room = label:GetWidth()
    if type(room) ~= "number" or room <= 0 then
        -- Not laid out yet: the room its anchors will give it.
        local rowWidth = row:GetWidth()
        local inset = rawget(row, "textInset") or TEXT_INSET
        room = type(rowWidth) == "number" and (rowWidth - 8 - inset) or nil
    end

    return room ~= nil and room > 0 and width > room
end

PostPanel._DetailTooWide = DetailTooWide

--- Why a line is a loss, in words the player can act on.
local function LossText(line)
    if line.lossReason == "vendor" then
        return L["Below what a vendor would pay for it."]
    end
    if line.lossReason == "crafted" then
        return L["Below what you paid to make it, after the auction house's cut."]
    end
    return L["Below what the materials cost."]
end

--- Where the price line sits: under the name, which can wrap onto more
--- lines. A long name used to run over the price line (a player's report,
--- 2026-10-17), so a wrapped name pushes it down and the row grows to hold
--- both. `need` is how tall the wrapped name stands, nil on one line.
--- `aside` is the room kept at the line's right end for a short note
--- ("Price checked"), nil when there is none.
local function DetailTop(need)
    return need and (NAME_TOP + need + 2) or DETAIL_Y
end

local function PlaceDetail(row, need, aside)
    local y = -DetailTop(need)
    local inset = rawget(row, "textInset") or TEXT_INSET
    row.detail:SetPoint("TOPLEFT", row, "TOPLEFT", 8, y)
    row.detail:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(inset + (aside or 0)), y)
    if need then
        -- The price line under it, and a little room below.
        row.name.rowNeed = DetailTop(need) + DETAIL_SIZE
    end
end

PostPanel._PlaceDetail = PlaceDetail

--- What a row has to say under its price (Quick List, 2026-11-29).
-- @return text, colour key, tall. `tall` notes take a line of their own
--   under the price and the row grows for them; the short "Price checked"
--   sits at the end of the price line, so a check never moves the rows.
local function RowNote(line, state)
    if state == "asking" then
        local asking = ns.Posting:AskingFor(line.itemID)
        return asking and asking.text or nil, "muted", true
    end
    if state == "missed" then
        return L["Did not go up. Click List to try again."], "warn", true
    end
    if state == "checked" and line.unitPrice and not line.noted and not line.held
            and not (line.butlerWait and not line.held) then
        return L["Price checked"], "profit", false
    end
    return nil
end

PostPanel._RowNote = RowNote

--- Lay the row for its state: Skip beside List It while it asks, and the
--- note. `need` is how tall a wrapped name stands, nil on one line. Returns
--- the room to keep at the end of the price line.
local function LayState(row, line, state, need)
    local asking = state == "asking"

    -- Skip takes the place of the amount box and the x.
    local skip, ignore = rawget(row, "skip"), rawget(row, "ignore")
    if skip then skip:SetShown(asking) end
    if ignore then ignore:SetShown(not asking) end
    if asking then
        row.quantity:Hide()
        local queue = rawget(row, "queue")
        if queue then queue:Hide() end
    end
    if (rawget(row, "askLaid") or false) ~= asking then
        row.askLaid = asking
        row.post:ClearAllPoints()
        row.post:SetPoint("RIGHT", -(6 + (asking and SKIP_WIDTH or IGNORE_WIDTH) + 6), 0)
    end

    local note = rawget(row, "note")
    if not note then return nil end
    local text, colour, tall = RowNote(line, state)
    row.noteTall = (text ~= nil and tall) or false
    if not text then
        note:Hide()
        return nil
    end

    local inset = rawget(row, "textInset") or TEXT_INSET
    local y = -DetailTop(need)
    note:SetText(text)
    note:SetTextColor(Theme.Unpack(colour))
    note:ClearAllPoints()
    note:Show()

    if not tall then
        -- At the end of the price line, as wide as its words.
        pcall(note.SetWordWrap, note, false)
        pcall(note.SetHeight, note, 0)
        note:SetPoint("TOPRIGHT", row, "TOPRIGHT", -inset, y)
        local width = Theme.TextWidth(note) or (#text * 6)
        return math.ceil(width) + 8
    end

    -- A line of its own under the price, wrapped when it is long, and the
    -- row grows to hold it (the list reads the name's `rowNeed`).
    pcall(note.SetWordWrap, note, true)
    note:SetPoint("TOPLEFT", row, "TOPLEFT", 8, y - DETAIL_LINE)
    note:SetPoint("TOPRIGHT", row, "TOPRIGHT", -inset, y - DETAIL_LINE)
    local lines = 1
    local width = Theme.TextWidth(note)
    local okRoom, room = pcall(note.GetWidth, note)
    if not okRoom or type(room) ~= "number" or room <= 0 then
        local okRow, rowWidth = pcall(row.GetWidth, row)
        room = okRow and type(rowWidth) == "number" and (rowWidth - 8 - inset) or nil
    end
    if width and room and room > 0 then lines = math.max(1, math.ceil(width / room)) end
    local height = lines * NOTE_LINE
    local okHeight, drawn = pcall(note.GetStringHeight, note)
    if okHeight and type(drawn) == "number" and drawn > height then height = math.ceil(drawn) end
    pcall(note.SetHeight, note, height)

    local okText, shown = pcall(row.name.GetText, row.name)
    row.name.rowNeed = DetailTop(need) + DETAIL_SIZE + height + 2
    row.name.rowNeedText = okText and shown or line.label
    return nil
end

--- The Sell row's last line (the owner said build it 2026-12-03): "Price up
--- 11% this week." in profit green, "Price down 18% this week." in warn,
--- "Price steady." under 10%, then "Sells in about 5 days." Your own scans
--- first, the daily price list for what they lack (DailyPrices:Outlook).
--- nil when nothing is known, and the row keeps its height.
function PostPanel.OutlookText(itemID)
    local daily = ns.DailyPrices
    if not (daily and daily.Outlook and itemID) then return nil end
    local trend, sellsIn = daily:Outlook(itemID)
    local parts = {}
    if type(trend) == "number" then
        local steady = daily.STEADY or 0.10
        local percent = math.floor(math.abs(trend) * 100 + 0.5)
        local tip = ns.ItemTooltip
        if trend >= steady then
            local mark = tip and tip.TrendMark and tip.TrendMark(true, "profit") or ""
            parts[#parts + 1] = ("|c%s%s%s|r"):format(ns.COLORS.profit, mark, L.Format("Price up %d%% this week.", percent))
        elseif trend <= -steady then
            local mark = tip and tip.TrendMark and tip.TrendMark(false, "warn") or ""
            parts[#parts + 1] = ("|c%s%s%s|r"):format(ns.COLORS.warn, mark, L.Format("Price down %d%% this week.", percent))
        else
            parts[#parts + 1] = L["Price steady."]
        end
    end
    if sellsIn then
        parts[#parts + 1] = sellsIn <= 1 and L["Sells in about 1 day."] or L.Format("Sells in about %d days.", sellsIn)
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "   ")
end

local OUTLOOK_LINE = 11

--- The trend as a small arrow and its percent ("▲ 12%"), for the end of
--- the price line; nil when steady or not known. The words are on the hover.
function PostPanel.TrendShort(itemID)
    local daily = ns.DailyPrices
    if not (daily and daily.Outlook and itemID) then return nil end
    local trend = daily:Outlook(itemID)
    if type(trend) ~= "number" then return nil end
    local steady = daily.STEADY or 0.10
    if math.abs(trend) < steady then return nil end
    local up = trend > 0
    local key = up and "profit" or "warn"
    local tip = ns.ItemTooltip
    local mark = tip and tip.TrendMark and tip.TrendMark(up, key) or ""
    return ("|c%s%s%d%%|r"):format(ns.COLORS[key], mark, math.floor(math.abs(trend) * 100 + 0.5))
end

--- Put the outlook line under the price line (and under a tall note), and
--- grow the row to hold it. `need` as for PlaceDetail.
local function LayOutlook(row, line, need)
    local label = rawget(row, "outlook")
    if not label then return end
    -- The words now sit on the row's hover; the arrow and percent end the
    -- price line (PostPanel.TrendShort).
    local text = nil
    if not text then
        label:Hide()
        return
    end
    local inset = rawget(row, "textInset") or TEXT_INSET
    local top = need and (4 + need + 2) or 18
    local y = top + 13
    local note = rawget(row, "note")
    if rawget(row, "noteTall") and note then
        local ok, height = pcall(note.GetHeight, note)
        y = top + 15 + ((ok and type(height) == "number") and height or NOTE_LINE) + 1
    end
    label:SetText(text)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -y)
    label:SetPoint("TOPRIGHT", row, "TOPRIGHT", -inset, -y)
    label:Show()
    local okText, shown = pcall(row.name.GetText, row.name)
    row.name.rowNeed = y + OUTLOOK_LINE
    row.name.rowNeedText = okText and shown or line.label
end

PostPanel._LayOutlook = LayOutlook

--- The row's tag: its list's name, or "Own price", and what each means.
local function ListTag(line)
    if not line.listName then return nil end
    if line.ownPriceWins then
        return L["Own price"], "own", L.Format("On %s, but its own price wins", line.listName)
    end
    return line.listName, "list", L.Format("Following your %s list.", line.listName)
end

PostPanel._ListTag = ListTag

--- "Deposit: 21c": the label muted, the coins in their colours.
--- nil when the deposit is not known.
function PostPanel.DepositPair(copper, label)
    if type(copper) ~= "number" then return nil end
    return ("|c%s%s|r %s"):format(ns.COLORS.muted or ns.COLORS.accent,
        label or L["Deposit:"], Util.FormatMoney(copper, { short = true }))
end

--- True when the deposit is more than the listing sells for.
local function DepositOverSale(line)
    return type(line.deposit) == "number" and type(line.postTotal) == "number"
        and line.deposit > line.postTotal
end

--- The deposit for the price line, or "" when none is known yet.
local function DepositText(line)
    if type(line.deposit) ~= "number" then return "" end
    local money = Util.FormatMoney(line.deposit, { noColor = true, short = true })
    if DepositOverSale(line) then
        return "   " .. ("|c%s%s|r"):format(ns.COLORS.warn, L.Format("Deposit %s, more than it sells for", money))
    end
    return "   " .. L.Format("Deposit %s", money)
end

PostPanel._DepositText = DepositText
PostPanel._DepositOverSale = DepositOverSale

function UpdateRow(row, line)
    -- Queue From Sell List: the Queue button stands in the amount box's
    -- place, and the text gives way by what it needs past the box.
    local craft = PostPanel:CraftToQueue(line)
    local state = ns.Posting.RowState and ns.Posting:RowState(line.itemID) or nil
    local inset = (craft and QUEUE_INSET or TEXT_INSET) + (state == "asking" and SKIP_EXTRA or 0)
    local queue = rawget(row, "queue")
    -- The name's line ends further left than the price line when the
    -- deposit stands at its end. The price line kept giving way too, and its
    -- coins were cut off at the drawer's usual width (a player's report).
    local nameInset = inset
    local depositLabel = rawget(row, "deposit")
    if depositLabel then
        local pair = PostPanel.DepositPair(line.deposit)
        if rawget(row, "depositInset") ~= inset then
            row.depositInset = inset
            depositLabel:ClearAllPoints()
            depositLabel:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(inset - 2), -4)
        end
        depositLabel:SetText(pair or "")
        depositLabel:SetShown(pair ~= nil)
        local width = pair and Theme.TextWidth and Theme.TextWidth(depositLabel)
        if type(width) == "number" and width > 0 then
            nameInset = inset + math.ceil(width) + 8
        end
    end
    if queue then
        if craft then
            local queued = PostPanel.IsQueued(craft)
            queue.craft, queue.line = craft, line
            if queue.SetText then queue:SetText(queued and QUEUED_WORD or QUEUE_WORD) end
            queue:SetEnabledState(not queued)
            queue:Show()
            row.quantity:Hide()
        else
            queue.craft, queue.line = nil, nil
            queue:Hide()
            row.quantity:Show()
        end
    end
    row.textInset = inset
    if rawget(row, "nameInset") ~= nameInset then
        row.nameInset = nameInset
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", 25, -4)
        row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -nameInset, -4)
        if rawget(row, "chip") then
            row.chip:ClearAllPoints()
            row.chip:SetPoint("TOPRIGHT", row, "TOPRIGHT", -nameInset, -4)
        end
    end

    -- The tag first, so the name knows how much room it has.
    local chip = rawget(row, "chip")
    if chip then
        local text, kind, hover = ListTag(line)
        chip:Set(text, kind, hover)
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", 25, -4)
        if text then
            row.name:SetPoint("TOPRIGHT", chip, "TOPLEFT", -4, 0)
        else
            row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -nameInset, -4)
        end
    end

    -- Whole, never cut to "...": smaller, then wrapped, when it is long.
    if Theme.SetRowName then Theme.SetRowName(row.name, line.label) else row.name:SetText(line.label) end
    local need = rawget(row.name, "rowNeed")
    need = type(need) == "number" and need or nil
    PlaceDetail(row, need)
    -- After the name's own need is set: a tall note adds to it.
    local aside = LayState(row, line, state, need)
    if aside then PlaceDetail(row, need, aside) end
    LayOutlook(row, line, need)
    Theme.SetItemIcon(row.icon, line.itemID)

    local maxQuantity = line.maxQuantity or line.count or 1

    -- Not while it is being typed into: overwriting someone mid-number is how
    -- a field ends up refusing to accept what they meant.
    -- A reused row now showing another item drops the half-typed number,
    -- though: it was for the item that scrolled away, and pressing Enter
    -- would have set that many of this one. The Queue tab does the same.
    local typing = BeingTyped(row.quantity)
    if not typing or row.boundItemID ~= line.itemID then
        row.quantity:SetLimits(1, math.max(1, maxQuantity))
        row.quantity:SetValue(line.postQuantity or maxQuantity, true)
        if typing then row.quantity.editBox:ClearFocus() end
    end
    row.boundItemID = line.itemID

    -- Shift held over List: the box keeps the whole stack through a redraw,
    -- and lets go when the row shows another item or nothing is held back.
    if rawget(row, "shiftOn") then
        if PostPanel.shiftKey == PostPanel.ShiftKey(line) and PostPanel.HoldsBack(line) then
            local whole = row.shiftQuantity or maxQuantity
            row.quantity:SetLimits(1, math.max(1, whole))
            row.quantity:SetValue(whole, true)
        else
            row.shiftOn, row.shiftQuantity = false, nil
            PostPanel.shiftKey = nil
        end
    end

    -- Quantity and unit price on one line: together they are the decision,
    -- and a commodity posting 63 at once is worth noticing before clicking.
    -- Listing part of a stack says so, since "7 @ 6c" out of 20 in the bag
    -- reads the same as all of them otherwise.
    local eachPrice = Util.FormatMoney(line.unitPrice, { noColor = true, short = true })
    local each = line.postQuantity < maxQuantity
        and L.Format("%d of %d @ %s", line.postQuantity, maxQuantity, eachPrice)
        or L.Format("%d @ %s", line.postQuantity, eachPrice)
    -- Held down to the Highest price the player set (2026-10-28).
    if line.priceBasis == "highest" then each = L.Format("%s (the most you set)", each) end
    local total = "  =  " .. Util.FormatMoney(line.postTotal or 0, { noColor = true, short = true })

    -- Beside the price, so selling and disenchanting read against each
    -- other: green when disenchanting one is worth more than listing it.
    -- When disenchanting wins, a green "Disenchant: 92s" takes the total's
    -- place; otherwise the disenchant value and the deposit are on the hover.
    local disenchant, beats = DisenchantFor(line)
    local de = ""
    if disenchant and beats then
        de = "   " .. ("|c%s%s|r"):format(ns.COLORS.profit,
            L.Format("Disenchant: %s", Util.FormatMoney(disenchant, { noColor = true, short = true })))
    end
    local trend = PostPanel.TrendShort(line.itemID)
    trend = trend and ("   " .. trend) or ""

    -- Measured, and shortened rather than cut off: with gold-sized prices
    -- the end of the line ran under the LIST box. The trend goes first.
    local main = beats and (each .. de) or (each .. total)
    row.detail:SetText(main .. trend)
    if DetailTooWide(row) then
        row.detail:SetText(main)
        if DetailTooWide(row) then row.detail:SetText(each) end
    end

    -- Far under its usual price (Posting:FarUnderUsual): List Next passes
    -- it over, so the row says why; its own List asks first (the owner,
    -- 2026-10-31).
    local farUnder = not line.held and ns.Posting.FarUnderUsual
        and ns.Posting:FarUnderUsual(line.itemID, line.unitPrice, line.priceBasis == "chosen")
    if farUnder then
        local note = ("|c%s%s|r"):format(ns.COLORS.warn, L["Far under its usual price"])
        row.detail:SetText(each .. "   " .. note)
        if DetailTooWide(row) then row.detail:SetText(note) end
    end

    -- Another Blackthornes addon wants it kept: why, in place of the price
    -- (the price is on the tooltip and the List button).
    if line.held then
        row.detail:SetText(line.held)
        -- Too long for the row: the short form, the tooltip has it all.
        if line.heldShort and DetailTooWide(row) then row.detail:SetText(line.heldShort) end
    end

    -- Butler says wait for a better price (2026-11-14): its few words in
    -- place of the price, and the button reads Sell Anyway.
    local wait = not line.held and line.butlerWait
    if wait then
        local tag = ("|c%s%s|r"):format(ns.COLORS.warn, L["Butler Says Wait"])
        row.detail:SetText(wait.short and (tag .. "   " .. wait.short) or tag)
        if DetailTooWide(row) then row.detail:SetText(tag) end
    end
    if row.post.SetText then row.post:SetText(PostLabel(line)) end

    -- The field round the price line, as wide as its words.
    if row.priceField then
        local width = Theme.TextWidth(row.detail)
        local room = row.detail:GetWidth()
        if type(room) == "number" and room > 0 and width and width > room then width = room end
        row.priceField:SetWidth(math.max(40, (width or 60) + 8))
    end

    if line.held then
        row.name:SetTextColor(Theme.Unpack("muted"))
        row.detail:SetTextColor(Theme.Unpack("accent"))
    elseif line.atALoss then
        row.name:SetTextColor(Theme.Unpack("loss"))
        row.detail:SetTextColor(Theme.Unpack("loss"))
    else
        -- Rarity, the same as the Profit tab, so the two read alike.
        local r, g, b = Util.GetItemQualityColor(line.itemID)

        if r then
            row.name:SetTextColor(r, g, b)
        else
            row.name:SetTextColor(Theme.Unpack("text"))
        end

        -- A price of your own (the price editor) in gold, as the Prices
        -- tab draws "my price".
        row.detail:SetTextColor(Theme.Unpack(line.priceBasis == "chosen" and "accent" or "muted"))
    end

    row.post:SetEnabledState(line.unitPrice ~= nil)

    row.post.tooltipText = line.held
        and L.Format("%s. A click still lists it.", line.held)
        or wait
        and ((wait.reason or wait.short) .. "\n" .. L["Sell Anyway lists it at your price."])
        or farUnder
        and L["Far under what it usually sells for. List asks before it goes up."]
        or line.atALoss
        and LossText(line)
        or L.Format("List %d of %d at %s each.",
            line.postQuantity, maxQuantity,
            Util.FormatMoney(line.unitPrice or 0, { noColor = true }))
    if PostPanel.HoldsBack(line) then
        row.post.tooltipText = row.post.tooltipText .. "\n" .. L["Shift-click to list it anyway."]
    end
end

PostPanel._UpdateRow = UpdateRow

--------------------------------------------------------------------------------
-- Shift-click List (the owner said build it, 2026-11-28)
--------------------------------------------------------------------------------
--
-- "Bypass Disallowed Postings:" for one listing: Shift-click a row's List and
-- that row goes up whole, past the price floor, the cost guards, the queue's
-- keeps, Keep on this Character, the other addons' keeps, list rules and When
-- Cheaper (Posting:ListAnywayOnce). Ask Before Listing and the Far Under ask
-- still ask, and the game's limits stay. List Next, List All and the wheel
-- are unchanged, and so are Butler Says Wait rows (their List is Sell Anyway).

--- Whether Tradeskills holds any of this row back, so Shift-click has
--- something to do.
function PostPanel.HoldsBack(line)
    if type(line) ~= "table" or not line.unitPrice then return false end
    if line.butlerWait and not line.held then return false end
    if line.held or line.kept or line.queueKept or line.listCapped
            or line.atALoss or line.belowCrafted or line.noted then
        return true
    end
    local posting = ns.Posting
    return posting ~= nil and posting.IsUnderFloor ~= nil and posting:IsUnderFloor(line) == true
end

--- How many a Shift-click lists: the whole stack, or the row's own amount
--- when nothing is held back.
function PostPanel.AnywayQuantity(line)
    local whole = PostPanel.HoldsBack(line) and ns.Posting.WholeStack and ns.Posting:WholeStack(line.itemID)
    return whole or line.postQuantity
end

--- List one row, as its List button does. Shift lists it anyway, except on
--- a Butler Says Wait row.
function PostPanel:ListRow(line, shift)
    if shift and not (line.butlerWait and not line.held) then
        ns.Posting:Request(line.itemID, PostPanel.AnywayQuantity(line), line.unitPrice, { anyway = true, row = true })
    else
        ns.Posting:Request(line.itemID, line.postQuantity, line.unitPrice, { row = true })
    end
end

--------------------------------------------------------------------------------
-- Quick List (the owner said build it, 2026-11-29)
--------------------------------------------------------------------------------
--
-- The row itself says what its listing is doing (Posting:RowState): its
-- button reads Checking, Listing, then Listed; "Price checked" stands at
-- the end of its price line; a listing that did not go up says so under the
-- price; and "Ask Before Listing" asks on the row, List It and Skip. Prices
-- are checked ahead while the list shows (Logic/CheckAhead.lua).

--- The rows on show, top first.
function PostPanel:RowsOnShow()
    local lines = {}
    local list = self.list
    if not (list and list.rows) then return lines end
    for i = 1, #list.rows do
        local row = list.rows[i]
        if row and row.data and row.data.itemID then lines[#lines + 1] = row.data end
    end
    return lines
end

--- May "Ask Before Listing" ask on this item's row? Only while the Sell
--- list shows and the row is on it.
function PostPanel:CanAskOnRow(itemID)
    if not (self.frame and self.frame:IsShown()) or self.view ~= "sell" then return false end
    if self.IsCollapsed and self:IsCollapsed() then return false end
    for _, line in ipairs(self:RowsOnShow()) do
        if line.itemID == itemID then return true end
    end
    return false
end

--- One item's row has something new to say. Only that row is drawn again;
--- the rows are laid out again only when its note came or went on a line
--- of its own, which changes how tall it stands.
function PostPanel:RedoRow(itemID)
    local list = self.list
    if not (list and list.rows and self.frame and self.frame:IsShown()) or self.view ~= "sell" then return 0 end
    if TypingInList(list) then return 0 end

    local redone, relay = 0, false
    for i = 1, #list.rows do
        local row = list.rows[i]
        if row and row.data and row.data.itemID == itemID then
            local was = rawget(row, "noteTall") or false
            UpdateRow(row, row.data)
            if (rawget(row, "noteTall") or false) ~= was then relay = true end
            redone = redone + 1
        end
    end
    if relay and list.Refresh then list:Refresh() end
    return redone
end

--- A row whose name is still the stand-in "item 12345": the game had not
--- loaded the item when the row was made. During a scan it loads thousands
--- of items, and a bag item's name can come late (the owner's screenshot,
--- 2026-11-29).
function PostPanel.NameWaits(line)
    if type(line) ~= "table" or not line.itemID then return false end
    local ok, waits = pcall(function()
        return line.label == nil or line.label == L.Format("item %d", line.itemID)
    end)
    return ok and waits == true
end

--- The item's name once the game has it, or nil.
function PostPanel.LoadedLabel(itemID)
    if not (itemID and Util and Util.GetItemLabel) then return nil end
    local ok, label = pcall(Util.GetItemLabel, itemID)
    if ok and type(label) == "string" and label ~= "" and label ~= L.Format("item %d", itemID) then
        return label
    end
    return nil
end

--- The game loaded an item. A Sell row still showing its number takes the
--- name, and only that row is drawn again. Cheap: this runs for every item a
--- scan loads, so it looks only at the rows on show.
function PostPanel:ItemLoaded(itemID)
    local list = self.list
    if not (itemID and list and list.rows and self.frame and self.frame:IsShown()) or self.view ~= "sell" then
        return 0
    end
    local label
    for i = 1, #list.rows do
        local row = list.rows[i]
        local line = row and row.data
        if line and line.itemID == itemID and PostPanel.NameWaits(line) then
            label = label or PostPanel.LoadedLabel(itemID)
            if not label then return 0 end
            line.label = label
        end
    end
    if not label then return 0 end
    return self:RedoRow(itemID)
end

do
    local NameWatch = {}
    if ns.RegisterEvent then
        ns.RegisterEvent(NameWatch, "GET_ITEM_INFO_RECEIVED", function(_, _, itemID)
            PostPanel:ItemLoaded(itemID)
        end)
    end
end

--- Check prices ahead, from the label ticker: one cheap look.
function PostPanel:LookAhead()
    local ahead = ns.CheckAhead
    if not (ahead and ahead.Look) or self.view ~= "sell" then return end
    if self.IsCollapsed and self:IsCollapsed() then return end
    return ahead:Look(self.shownLines, self:RowsOnShow())
end

--- Which row Shift is on, by item and copy: the list is drawn again every
--- second with new line tables.
function PostPanel.ShiftKey(line)
    return tostring(line.itemID) .. ":" .. tostring(line.link or "")
end

-- Owner for the Shift event, so it never touches the panel's own events.
local ShiftWatch = {}

--- Turn the row's Shift look on or off. Returns true when it changed.
function PostPanel:ShowShift(row, over)
    local line = row and row.data
    local on = over and line ~= nil and IsShiftKeyDown ~= nil and IsShiftKeyDown() == true
        and PostPanel.HoldsBack(line)

    -- Watch Shift only while the mouse is on a List button.
    if over and self.shiftRow ~= row then
        self.shiftRow = row
        if not self.watchingShift and ns.RegisterEvent then
            self.watchingShift = true
            ns.RegisterEvent(ShiftWatch, "MODIFIER_STATE_CHANGED", function() PostPanel:ShiftChanged() end)
        end
    elseif not over and self.shiftRow == row then
        self.shiftRow = nil
        if self.watchingShift and ns.UnregisterEvent then
            self.watchingShift = false
            ns.UnregisterEvent(ShiftWatch, "MODIFIER_STATE_CHANGED")
        end
    end

    local was = rawget(row, "shiftOn") == true
    if (on and true or false) == was then return false end
    row.shiftOn = on and true or false

    if on then
        self.shiftKey = PostPanel.ShiftKey(line)
        local whole = PostPanel.AnywayQuantity(line) or line.postQuantity or 1
        row.shiftQuantity = whole
        row.quantity:SetLimits(1, math.max(1, whole))
        row.quantity:SetValue(whole, true)
    else
        if line and self.shiftKey == PostPanel.ShiftKey(line) then self.shiftKey = nil end
        row.shiftQuantity = nil
        if line then UpdateRow(row, line) end
    end
    if row.post.SetText then row.post:SetText(PostLabel(line)) end
    return true
end

--- Shift went up or down: redraw the row under the mouse and its tooltip.
function PostPanel:ShiftChanged()
    local row = self.shiftRow
    if not row then return end
    local over = not row.post.IsMouseOver or row.post:IsMouseOver()
    if not self:ShowShift(row, over) or not over then return end
    local onEnter = row.post.GetScript and row.post:GetScript("OnEnter")
    if onEnter then pcall(onEnter, row.post) end
end

--- The List button's hover. With Shift held on a row Tradeskills holds
--- back, it says what a click does then; else the usual words.
function PostPanel:ShiftTooltip(row, tooltip, wait)
    self:ShowShift(row, true)
    if not rawget(row, "shiftOn") then return false end
    local line = row.data
    local whole = row.shiftQuantity or line.postQuantity or 1
    if wait then tooltip:AddLine(wait, 1, 1, 1, true) end
    tooltip:AddLine(L["List Anyway"], 1, 1, 1)
    tooltip:AddLine(L.Format("List %d of %d at %s each.", whole, whole,
        Util.FormatMoney(line.unitPrice or 0, { noColor = true })), 0.9, 0.9, 0.9, true)
    tooltip:AddLine(L["Lists it even though Tradeskills would hold it back. Only this one."],
        Theme.Unpack("accent"))
    return true
end

--- The crafted cost lines (Logic/CraftedCost.lua) on the row's tooltip.
local function AddCraftedLines(line)
    if not ns.CraftedCost then return end
    for _, entry in ipairs(ns.CraftedCost:Lines(line.itemID, line.unitPrice)) do
        local r, g, b = 1, 1, 1
        if entry.color then r, g, b = Theme.Unpack(entry.color) end
        GameTooltip:AddDoubleLine(entry[1], entry[2], 0.7, 0.7, 0.7, r, g, b)
    end
end

--- The card drawn from the bag copy itself, while its slot still holds the
--- item. Drawn from a link, Forever puts the plain name on top and draws the
--- card again a moment later, so "of Magic" did not stay (a player's report,
--- 2026-11-24). True when drawn.
local function ShowBagCopy(row, line)
    if not (line.bag and line.slot and GameTooltip.SetBagItem) then return false end
    local api = _G.C_Container
    if not (type(api) == "table" and api.GetContainerItemInfo) then return false end
    local ok, info = pcall(api.GetContainerItemInfo, line.bag, line.slot)
    if not (ok and type(info) == "table" and info.itemID == line.itemID) then return false end

    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    if not pcall(GameTooltip.SetBagItem, GameTooltip, line.bag, line.slot) then return false end
    local counted, count = pcall(GameTooltip.NumLines, GameTooltip)
    if not counted or (tonumber(count) or 0) == 0 then return false end
    if ns.Widgets.TakeFullName then ns.Widgets.TakeFullName(line.label) end
    return true
end

local function ShowRowTooltip(row, line)
    -- The copy in the bags, else its own link, so a random suffix shows as
    -- itself.
    if not (line.link and ShowBagCopy(row, line)) then
        ns.Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", line.itemID, line.label, line.link)
    end
    GameTooltip:AddLine(" ")

    -- Another Blackthornes addon wants it kept (Logic/SisterKeeps.lua).
    if line.held then
        GameTooltip:AddLine(line.held, Theme.Unpack("accent"))
        if line.heldBy == "cheaper" then
            GameTooltip:AddLine(L["Held by your When Cheaper rule."], 0.7, 0.7, 0.7, true)
        elseif line.heldBy == "usual" then
            GameTooltip:AddLine(L["Held because the auction house usually pays more than a vendor."], 0.7, 0.7, 0.7, true)
        end
        if line.butlerWait then
            GameTooltip:AddLine(L["Butler also says wait."], 0.7, 0.7, 0.7, true)
        end
        GameTooltip:AddLine(L["List all leaves it. Its List button still lists it."], 0.5, 0.5, 0.5, true)
        GameTooltip:AddLine(" ")
    elseif line.butlerWait then
        -- Butler says wait (its Verdicts:Waiting): why, and the numbers.
        local wait = line.butlerWait
        local r, g, b = Theme.Unpack("warn")
        GameTooltip:AddLine(L["Butler Says Wait"], r, g, b)
        if wait.reason then GameTooltip:AddLine(wait.reason, 1, 1, 1, true) end
        if wait.cost then
            GameTooltip:AddDoubleLine(L["Costs to Make:"], Util.FormatMoney(wait.cost, { noColor = true }),
                0.7, 0.7, 0.7, 1, 1, 1)
        end
        if wait.now then
            GameTooltip:AddDoubleLine(L["Sells for Now:"], Util.FormatMoney(wait.now, { noColor = true }),
                0.7, 0.7, 0.7, 1, 1, 1)
        end
        if wait.usual then
            GameTooltip:AddDoubleLine(L["Usual Price:"], Util.FormatMoney(wait.usual, { noColor = true }),
                0.7, 0.7, 0.7, 1, 1, 1)
        end
        GameTooltip:AddLine(L["Sell Anyway lists it at your price."], 0.5, 0.5, 0.5, true)
        GameTooltip:AddLine(" ")
    elseif line.kept and line.keptWhy then
        GameTooltip:AddLine(L.Format("%d kept back: %s", line.kept, line.keptWhy), Theme.Unpack("accent"))
        GameTooltip:AddLine(" ")
    end

    -- The list it follows (Logic/ListRules.lua).
    local _, _, listHover = ListTag(line)
    if listHover and not (line.held or line.keptWhy == listHover) then
        GameTooltip:AddLine(listHover, Theme.Unpack("accent"))
        GameTooltip:AddLine(" ")
    end

    GameTooltip:AddDoubleLine(L["In bags"], tostring(line.count), 0.7, 0.7, 0.7, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Listing"], L.Format("%d of %d",
        line.postQuantity, line.maxQuantity or line.count), 0.7, 0.7, 0.7, 1, 1, 1)

    if line.unitCost then
        GameTooltip:AddDoubleLine(L["Cost each"],
            Util.FormatMoney(line.unitCost, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)
    end

    -- What it cost when it was made, what it last went up at, and what this
    -- listing makes over that cost (2026-10-05).
    AddCraftedLines(line)

    if line.vendorPrice then
        GameTooltip:AddDoubleLine(L["Vendor pays"],
            Util.FormatMoney(line.vendorPrice, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)
    end

    -- The price trend and how long it takes to sell, as words.
    local outlook = PostPanel.OutlookText(line.itemID)
    if outlook then GameTooltip:AddLine(outlook, 1, 1, 1, true) end

    if type(line.deposit) == "number" then
        GameTooltip:AddDoubleLine(L["Deposit"],
            Util.FormatMoney(line.deposit, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)
        GameTooltip:AddLine(L["You get the deposit back when it sells. You lose it if it doesn't."], 0.5, 0.5, 0.5, true)
        if DepositOverSale(line) then
            local r, g, b = Theme.Unpack("warn")
            GameTooltip:AddLine(L["The deposit is more than this sells for."], r, g, b, true)
        end
    end

    local disenchant, beats = DisenchantFor(line)
    if disenchant then
        GameTooltip:AddDoubleLine(L["Disenchant value"],
            Util.FormatMoney(disenchant, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)
        if beats then
            GameTooltip:AddLine(L.Format("Disenchanting it is worth %s more than listing it.",
                Util.FormatMoney(disenchant - line.unitPrice, { noColor = true })), 0.35, 0.85, 0.45, true)
        end
    end

    -- Overcutting (2026-10-15): why the price sits above the cheapest.
    if line.priceBasis == "overcut" and ns.Profit and ns.Profit.Overcut then
        local rival = ns.Prices:GetScanValue(line.itemID, "rival")
        local ok, over, _, wall, count, ahead = pcall(ns.Profit.Overcut, ns.Profit, line.itemID, rival,
            ns.Config:Get("undercutCopper") or 0)
        if ok and over then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Overcutting"], Theme.Unpack("accent"))
            GameTooltip:AddDoubleLine(L["Cheapest now"], Util.FormatMoney(rival, { noColor = true }),
                0.7, 0.7, 0.7, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Big stack"], L.Format("%d at %s", count,
                Util.FormatMoney(wall, { noColor = true })), 0.7, 0.7, 0.7, 1, 1, 1)
            GameTooltip:AddDoubleLine(L["Cheaper ones ahead of you"], tostring(ahead),
                0.7, 0.7, 0.7, 1, 1, 1)
            GameTooltip:AddLine(L["Those should sell first, then yours."], 0.5, 0.5, 0.5, true)
        end
    end

    -- List At: Average Price (2026-11-29): where the price came from.
    if line.priceBasis == "average" and ns.Profit and ns.Profit.AVERAGE_WHY then
        GameTooltip:AddLine(ns.Profit.AVERAGE_WHY, Theme.Unpack("accent"))
    end

    GameTooltip:AddLine(line.isCommodity
        and L["Sells from all your bags at once"]
        or L["Lists one stack at a time"], 0.5, 0.5, 0.5)

    if line.priceBasis == "chosen" then
        GameTooltip:AddDoubleLine(L["Your price"],
            Util.FormatMoney(line.unitPrice, { noColor = true }), 0.7, 0.7, 0.7, 0.78, 0.64, 0.30)
        if line.suggestedPrice then
            GameTooltip:AddDoubleLine(L["Suggested"],
                Util.FormatMoney(line.suggestedPrice, { noColor = true }), 0.7, 0.7, 0.7, 1, 1, 1)
        end
    end

    GameTooltip:AddLine(L["Type in the box to list fewer than that."], 0.5, 0.5, 0.5)
    GameTooltip:AddLine(L["Click the price to set your own."], 0.5, 0.5, 0.5)

    GameTooltip:Show()
end

PostPanel._ShowRowTooltip = ShowRowTooltip

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------

function PostPanel:Build()
    if self.frame then return self.frame end

    -- Measured again now the save has said which Text Size to draw at.
    LayMetrics()

    local frame = CreateFrame("Frame", "BlackthornesTSPostPanel", UIParent)
    frame:SetWidth(PANEL_WIDTH)
    frame:SetFrameStrata("HIGH")

    -- Opaque, so a click on a row cannot fall through to the auction window
    -- underneath, and raised on click: this panel shares its strata with the
    -- main window, and without this the two have a fixed order forever. That
    -- order put the sell list across the main window's tab row.
    frame:EnableMouse(true)
    if frame.SetToplevel then frame:SetToplevel(true) end
    frame:Hide()

    Theme.Fill(frame, "window")
    -- The house frame (UI/Titanforged.lua): the gold rim and corner gems,
    -- the name on its plate, and the close gem, which puts the drawer away
    -- until the next visit to the auction house.
    if ns.Titanforged then
        ns.Titanforged:Dress(frame, {
            title = L["Tradeskills"], unnamed = true,
            close = function() PostPanel:CloseForVisit() end,
        })
    else
        Theme.AddGameOutline(frame, { style = "dialog", color = "natural" })
    end
    -- The house glow round its edge, flaring as it opens.
    Theme.Halo(frame, 8, 0.08)

    -- Kept before the header is made: the header is UI/Main.lua's auction
    -- bar, which asks for this frame to live in.
    self.frame = frame
    self:WatchFade(frame)

    -- The mouse wheel lists and cancels while the drawer shows, if ticked.
    if ns.AuctionWheel then ns.AuctionWheel:Watch(frame) end

    local header, title
    local UI = ns.UI
    if UI and type(UI.GetAuctionBar) == "function" then
        header = UI:GetAuctionBar()
        title = header.title
    end
    if not (header and title) then
        header, title = ns.Collapse.CreateHeader(frame, L["Ready to Sell"])
    end
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", EDGE_PAD, -HEADER_TOP)
    header:SetWidth(PANEL_WIDTH - 2 * EDGE_PAD)
    header:SetHeight(HEADER_HEIGHT)
    self.header = header
    self.title = title

    -- Dragged by its plate or header (a player asked, the owner said build
    -- it, 2026-11-12): where it is dropped is kept beside the auction house
    -- (PostPanel:SaveSpot) and it stays on screen.
    self:MakeDraggable(frame, header)

    -- Everything under the title, so the collapse button can fold it away in
    -- one go and leave the title strip showing.
    local body = CreateFrame("Frame", nil, frame)
    body:SetAllPoints(frame)
    self.body = body

    ns.Collapse.Attach(frame, {
        key = COLLAPSE_KEY,
        header = header,
        title = title,
        body = body,
        onToggle = function()
            PostPanel:ApplyHeight()
            PostPanel:Refresh()
        end,
        -- As the one window's Auction House tab it never folds into its
        -- round button: folded there, the tab showed nothing to post
        -- (a player's report, 2026-11-22).
        canFold = function() return not PostPanel.inOne end,
    })

    -- Lists (a player asked, 2026-10-14): the player's own named shopping
    -- lists, UI/ShoppingListsView.lua. Auctions (asked the same day): your
    -- auctions, the undercut ones first with a Cancel each, UI/AuctionsView.lua.
    -- Favors (the owner, 2026-10-20): what a favor goal still needs, shown
    -- only while a goal is set (PostPanel:LayTabs), UI/FavorsView.lua.
    local views = { { "sell", L["Sell"] }, { "buy", L["Buy"] }, { "lists", L["Lists"] }, { "auctions", L["Auctions"] },
        { "favors", L["Favors"] }, { "snipe", L["Snipe"] } }
    local tabs = {}
    for _, view in ipairs(views) do tabs[#tabs + 1] = { key = view[1], text = view[2] } end
    -- The house's small view tabs, each as wide as its word (2026-10-29).
    local switch = Widgets.CreateViewTabs(body, tabs, function(key)
        PostPanel:SetView(key)
    end, { width = PANEL_WIDTH - 28 })
    switch:SetPoint("TOPLEFT", 14, CONTENT_TOP)
    self.switch = switch
    self:LayTabs(true)
    switch:Select(self.view)

    -- Hide losses (asked 2026-10-11): a small box at the summary line's right
    -- end that leaves out the rows drawn red, the ones the auction house would
    -- sell for less than they cost. Off by default and kept between sessions.
    local hideLosses = Widgets.CreateSwitch(body, L["Hide Losses:"], function(checked)
        ns.Config:Set("postHideLosses", checked and true or false)
        PostPanel:Refresh()
    end, PostPanel:HidingLosses())
    hideLosses:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, CONTENT_TOP - 28 - 3)
    hideLosses:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Hides items that would sell for less than they cost, or less than a vendor pays."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hideLosses:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.hideLosses = hideLosses

    -- Overcutting (the owner, 2026-10-15): the same switch as Settings,
    -- beside Hide losses on Sell. Off unless ticked.
    local overcut = Widgets.CreateSwitch(body, L["Overcutting:"], function(checked)
        ns.Config:Set("overcutting", checked and true or false)
        PostPanel:Refresh()
        if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
    end, ns.Config:Get("overcutting") == true)
    overcut:SetPoint("TOPRIGHT", hideLosses, "TOPLEFT", -10, 0)
    overcut:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.Profit.OVERCUT_HELP, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    overcut:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.overcutBox = overcut

    -- Crafted Only (a player asked, the owner said build it, 2026-11-08):
    -- Sell shows only items your characters can make, and List Next and
    -- List All follow it. Off unless ticked, kept between sessions.
    local craftedOnly = Widgets.CreateSwitch(body, L["Crafted Only:"], function(checked)
        ns.Config:Set("postCraftedOnly", checked and true or false)
        PostPanel:Refresh()
    end, PostPanel:CraftedOnly())
    craftedOnly:SetPoint("TOPRIGHT", overcut, "TOPLEFT", -10, 0)
    craftedOnly:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Shows only things your characters can make. List Next lists only these too."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    craftedOnly:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.craftedOnlyBox = craftedOnly

    -- Hidden (2026-11-06, the owner approved the mockup): the items the
    -- player hid with a row's x, the only ones kept off Sell. Opens the
    -- list to bring one back; shows on Sell only while something is hidden.
    local hiddenButton = Widgets.CreateButton(body, L.Format("Hidden (%d)", 0), function(button)
        if ns.HiddenItemsWindow then ns.HiddenItemsWindow:Toggle(PostPanel.frame) end
    end, { height = 20 })
    hiddenButton:SetPoint("RIGHT", craftedOnly, "LEFT", -10, 0)
    hiddenButton:Hide()
    self.hiddenButton = hiddenButton

    local summary = Theme.CreateLabel(body, "tiny", "muted")
    summary:SetPoint("TOPLEFT", switch, "BOTTOMLEFT", 0, -6)
    summary:SetPoint("RIGHT", craftedOnly, "LEFT", -8, 0)
    summary:SetWordWrap(true)
    if summary.SetJustifyV then summary:SetJustifyV("TOP") end
    self.summary = summary

    -- Butler Says Wait (the owner said build it from a mockup, 2026-11-14):
    -- a strip under the summary, on Sell only while Butler holds something
    -- back (or one of Tradeskills' own waits, 2026-12-02, so Show Waiting
    -- can always be ticked again). How many wait, Show Waiting and Sell All
    -- Waiting (that one tells Butler only).
    local waitStrip = CreateFrame("Frame", nil, body)
    waitStrip:SetHeight(22)
    -- As wide as the Sell line (PostPanel:LaySellRow sets it).
    waitStrip:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -4)
    waitStrip:SetWidth(PANEL_WIDTH - 28)
    waitStrip:Hide()
    self.waitStrip = waitStrip

    local waitCount = Theme.CreateLabel(waitStrip, "small", "warn")
    waitCount:SetPoint("LEFT", waitStrip, "LEFT", 0, 0)
    self.waitCount = waitCount

    local sellWaiting = Widgets.CreateButton(waitStrip, L["Sell All Waiting"], function()
        PostPanel:SellAllWaiting()
    end, { height = 20 })
    if sellWaiting.label and Theme.TextWidth then
        local width = Theme.TextWidth(sellWaiting.label)
        sellWaiting:SetWidth(math.max(90, math.ceil((width or 80) + 16)))
    end
    sellWaiting:SetPoint("RIGHT", waitStrip, "RIGHT", 0, 0)
    sellWaiting:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Sell Anyway lists it at your price."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    sellWaiting:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.sellWaitingButton = sellWaiting

    local showWaiting = Widgets.CreateSwitch(waitStrip, L["Show Waiting:"], function(checked)
        ns.Config:Set("postShowWaiting", checked and true or false)
        PostPanel:Refresh()
    end, PostPanel:ShowWaiting())
    showWaiting:SetPoint("RIGHT", sellWaiting, "LEFT", -10, 0)
    self.showWaitingBox = showWaiting
    waitCount:SetPoint("RIGHT", showWaiting, "LEFT", -8, 0)

    local divider = Theme.CreateDivider(body)
    divider:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -6)
    divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, 0)
    self.divider = divider

    local list = Widgets.CreateScrollList(body, {
        rowHeight = ROW_HEIGHT,
        -- Wider, with an edge: the thin bar was easy to miss (the owner,
        -- 2026-11-24).
        scrollbarWidth = 12,
        scrollbarEdge = true,
        createRow = CreateRow,
        updateRow = function(row, line, index)
            UpdateRow(row, line, index)
            local spot = rawget(row, "priceSpot")
            if spot then spot:Follow() end
        end,
        onEnter = ShowRowTooltip,
        onLeave = function() GameTooltip:Hide() end,
        -- A click picks the row for Price History (2026-11-26); a click on
        -- the picked row lets it go.
        isSelected = function(line) return PostPanel:IsPicked(line) end,
        -- Right-click: how many to keep on this character (UI/KeepBox.lua,
        -- the owner said build it 2026-10-18).
        onClick = function(line, _, mouseButton)
            if mouseButton == "RightButton" and line and line.itemID and ns.KeepBox then
                CommitTyping(PostPanel.list)
                ns.KeepBox:Open(line, PostPanel.frame)
            elseif mouseButton ~= "RightButton" and type(line) == "table" and line.itemID then
                PostPanel:Pick(line.itemID, line.link)
            end
        end,
    })
    list:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, LIST_BOTTOM)
    self.list = list

    local shopping = Widgets.CreateScrollList(body, {
        rowHeight = SHOPPING_ROW_HEIGHT,
        createRow = PostPanel.CreateShoppingRow,
        updateRow = PostPanel.UpdateShoppingRow,
        onEnter = PostPanel.ShowShoppingTooltip,
        onLeave = function() GameTooltip:Hide() end,
        -- A group's bar on the crate list reads like a picked row: dark
        -- gold glass with a gold edge down its left.
        isSelected = function(line) return type(line) == "table" and line.kind == "group" end,
        onClick = function(line)
            if type(line) == "table" and line.kind == "group" then
                PostPanel:FoldGroup(line.group)
            elseif PostPanel:CanSearch(line) then
                ns.UI:SearchAuctionHouse(line.itemID, line.shortfall)
            end
        end,
    })
    shopping:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
    shopping:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, LIST_BOTTOM)
    shopping:Hide()
    self.shoppingList = shopping

    local View = ns.ShoppingListsView
    if View then
        -- Kept, so the Lists tab can take its pieces back from the Lists
        -- window opened away from the auction house (PostPanel:TakeLists).
        self.listsSpot = { body, frame, divider, { bottom = LIST_BOTTOM, edge = EDGE_PAD, footHeight = FOOT_HEIGHT,
            placePaste = function(paste) paste:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, CONTENT_TOP - 28 - 3) end } }
        View:Build(unpack(self.listsSpot))
    end

    if ns.AuctionsView then
        ns.AuctionsView:Build(body, frame, divider, { bottom = LIST_BOTTOM, edge = EDGE_PAD, footHeight = FOOT_HEIGHT })
    end
    -- Where BuildSnipe puts the Snipe tab's pieces.
    self.snipeSpot = { body, frame, divider, { bottom = LIST_BOTTOM, edge = EDGE_PAD, footHeight = FOOT_HEIGHT } }
    if ns.FavorsView then
        ns.FavorsView:Build(body, frame, divider, { bottom = LIST_BOTTOM, edge = EDGE_PAD, footHeight = FOOT_HEIGHT })
    end

    local empty = Theme.CreateLabel(body, "small", "dim", "CENTER")
    empty:SetPoint("CENTER", list, "CENTER")
    empty:SetWidth(PANEL_WIDTH - 40)
    empty:SetWordWrap(true)
    self.empty = empty

    -- The foot: what List all does, and List all itself, the drawer's one
    -- solid gold button. One listing a click, most valuable first, since
    -- the game takes a click for every listing.
    if ns.Collapse.CreateFooter then ns.Collapse.CreateFooter(body, FOOT_HEIGHT) end

    local listAll = Widgets.CreateButton(body, L["List Next"], function()
        PostPanel:ListNext()
    end, { width = 110, height = 22, primary = true })
    listAll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(EDGE_PAD + 6), EDGE_PAD + 6)
    self.listAll = listAll

    -- Queue From Sell List: Queue All, left of List Next, only while some
    -- row Craft First keeps back can still be queued.
    local queueAll = Widgets.CreateButton(body, L.Format("Queue All (%d)", 0), function()
        PostPanel:QueueAll()
    end, { width = 110, height = 22, primary = true,
           tooltip = L["Queues the crafts for every item here that's worth more crafted."] })
    queueAll:SetPoint("RIGHT", listAll, "LEFT", -6, 0)
    queueAll:Hide()
    self.queueAll = queueAll

    -- Search all (asked 2026-10-14): on Buy, the same place holds one
    -- button that looks up everything the auction house can sell you at
    -- once, as the Lists view's Search does. Shown only on Buy.
    local searchAll = Widgets.CreateButton(body, L["Search All"], function()
        PostPanel:SearchAll()
    end, { width = 110, height = 22, primary = true })
    searchAll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(EDGE_PAD + 6), EDGE_PAD + 6)
    searchAll:Hide()
    self.searchAll = searchAll

    -- How long listings stay up (a player asked, 2026-10-14): the same
    -- account wide postDuration as the Post tab's, so a pick in either shows
    -- in both. Forever's auction house offers 2, 8 and 24 hours.
    local durationWidth = 70
    for _, option in ipairs(ns.Posting.DURATIONS) do
        local width = WordWidth("small", option.text)
        if width then durationWidth = math.max(durationWidth, width + 28) end
    end
    local duration = Widgets.CreateDropdown(body, ns.Posting.DURATIONS, function(value)
        ns.Config:Set("postDuration", value)
        if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
        PostPanel:Refresh()
    end, { width = durationWidth, up = true })
    duration:SetPoint("LEFT", frame, "BOTTOMLEFT", EDGE_PAD + 8, EDGE_PAD + FOOT_HEIGHT / 2)
    duration:SetValue(ns.Config:Get("postDuration") or 2)
    duration:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Duration"])
        GameTooltip:AddLine(L["How long each listing stays up. A longer one costs a bigger deposit."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    duration:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.duration = duration

    -- Price History (a player asked, the owner said build it from a
    -- mockup, 2026-11-26): opens the Prices tab on the picked row's item.
    -- Shows on Sell while a row is picked, in the foot note's place.
    local history = Widgets.CreateButton(body, L["Price History"], function()
        PostPanel:OpenPriceHistory()
    end, { height = 22 })
    if history.label and Theme.TextWidth then
        local width = Theme.TextWidth(history.label)
        history:SetWidth(math.max(80, math.ceil((width or 70) + 20)))
    end
    history:SetPoint("LEFT", duration, "RIGHT", 8, 0)
    history:Hide()
    self.priceHistory = history

    local footNote = Theme.CreateLabel(body, "tiny", "muted")
    footNote:SetPoint("LEFT", duration, "RIGHT", 8, 0)
    footNote:SetPoint("RIGHT", listAll, "LEFT", -8, 0)
    footNote:SetWordWrap(true)
    self.footNote = footNote

    return frame
end

--- Put the Scan strip in the header. The strip is UI/Main.lua's (it carries
--- the scan's status and the two buttons); this is where it goes.
function PostPanel:PlaceBar()
    local bar = self.header
    if not (bar and self.frame) then return end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", self.frame, "TOPLEFT", EDGE_PAD, -HEADER_TOP)
    bar:SetWidth(self:Width() - 2 * EDGE_PAD)
    bar:Show()
end

--- Lay the drawer into the one window's Auction House tab (UI/Main.lua's
--- TSTabs:Settle, while the one window sits beside the auction house). Its
--- own rim, plate, halo and fold go; the tab's area holds it.
function PostPanel:IntoOne(container)
    if not container then return end
    local frame = self:Build()
    self.inOne = true
    self.attached = false
    self.dockedTo, self.dockedLeft = nil, nil
    -- Folded into its round button beside the auction house: open it here.
    -- Taken as a close, so the player's fold still holds outside the tab.
    if ns.FoldWindow and ns.FoldWindow:IsFolded(frame) then ns.FoldWindow:Unfold(frame, true) end

    frame:SetParent(container)
    frame:ClearAllPoints()
    frame:SetAllPoints(container)
    if frame.SetToplevel then frame:SetToplevel(false) end
    pcall(frame.SetFrameStrata, frame, container:GetFrameStrata() or "MEDIUM")
    local trim = rawget(frame, "titan")
    if trim and trim.Hide then trim:Hide() end
    Theme.SetHalo(frame, 0)
    if self.body then self.body:Show() end

    local width = container:GetWidth()
    if not width or width < PANEL_WIDTH then width = PANEL_WIDTH end
    local bar = self.header
    if bar then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", frame, "TOPLEFT", EDGE_PAD, -HEADER_TOP)
        bar:SetWidth(width - 2 * EDGE_PAD)
        bar:Show()
    end
    if self.switch and self.switch.SetRoom then self.switch:SetRoom(width - 28) end

    frame:Show()
    -- The Full Window button goes: this is the full window.
    if ns.UI and ns.UI.AttachPostButton then pcall(ns.UI.AttachPostButton, ns.UI) end
    self:Refresh()
end

--- Back to the drawer's own frame, as the one window leaves the auction
--- house or Tradeskills' tab.
function PostPanel:OutOfOne()
    if not self.inOne then return end
    self.inOne = false
    local frame = self.frame
    if not frame then return end

    frame:Hide()
    frame:SetParent(UIParent)
    frame:ClearAllPoints()
    frame:SetWidth(self:Width())
    pcall(frame.SetFrameStrata, frame, "HIGH")
    if frame.SetToplevel then frame:SetToplevel(true) end
    local trim = rawget(frame, "titan")
    if trim and trim.Show then trim:Show() end
    Theme.SetHalo(frame, frame.haloRest or 0.08)
    ns.Collapse.Apply(frame)
    if self.switch and self.switch.SetRoom then self.switch:SetRoom(self:Width() - 28) end
    self:PlaceBar()
    -- On its own again: the Full Window button comes back.
    if ns.UI and ns.UI.AttachPostButton then pcall(ns.UI.AttachPostButton, ns.UI) end
end

--- The close gem: put the drawer away until the auction house is opened
--- again. Nothing is lost; the next visit brings it back.
function PostPanel:CloseForVisit()
    if self.inOne then return end
    self.closedThisVisit = true
    if self.frame then self.frame:Hide() end
    if ns.PriceEditor and ns.PriceEditor.IsShown and ns.PriceEditor:IsShown() then ns.PriceEditor:Hide() end
end

--- The lines Sell shows now, Hide losses applied.
---
--- Sell is not sorted again while the auction house is open: rows keep the
--- order they first showed in (PostPanel.HoldOrder), and new items join at
--- the bottom. A scan writes prices a few items a frame, so the list sorted
--- by worth moved under the mouse every second, and the second click of
--- Check Price then List landed on another item (a player's report; the
--- owner asked to stop sorting Sell, 2026-11-24). Under the mouse, an item
--- that turned into a loss stays too, so no row moves up under it.
function PostPanel:ShownLines()
    local all, toVendor = ns.Posting:GetPostable({ includeAll = true, showHeld = true, showNoted = true })
    all = PostPanel.KeepSteady(self.readLines, all)
    self.readLines = all
    local lines, hidden = all, 0
    if self:HidingLosses() then lines, hidden = PostPanel.WithoutLosses(lines) end
    if self:CraftedOnly() then lines = PostPanel.CraftedLines(lines) end
    local waiting = PostPanel.WaitingLines(lines)
    self.waitingLines = waiting
    if not self:ShowWaiting() then lines = PostPanel.WithoutWaiting(lines) end
    local over = self:HoldsOrder()
    lines = PostPanel.HoldOrder(self.shownLines, lines, over and all or nil)
    self.orderHeld = over or nil
    return lines, hidden, toVendor or 0
end

--- The lines read now, plus any read before that went missing while the
--- item is still in the bags and not hidden with its x. The auction house
--- answers by fits while it sends your auctions or a scan, and rows went
--- away and came back (the owner, 2026-11-24). Only listing an item, or it
--- leaving the bags, takes its row away. A row kept this way says so
--- (`carried`), so List all and the totals pass it over until it is read
--- again.
-- @param previous the lines read before, or nil
-- @param all      the lines read now
function PostPanel.KeepSteady(previous, all)
    all = all or {}
    if type(previous) ~= "table" or #previous == 0 then return all end
    local Posting, Inventory = ns.Posting, ns.Inventory
    if not (Inventory and Inventory.GetBagCount) then return all end

    local now = {}
    for _, line in ipairs(all) do
        if line.itemID then now[line.itemID] = true end
    end
    local kept
    for _, old in ipairs(previous) do
        local id = old.itemID
        if id and not now[id] then
            local ok, inBags = pcall(Inventory.GetBagCount, Inventory, id)
            inBags = ok and tonumber(inBags) or 0
            local ignored = Posting and Posting.IsIgnored and Posting:IsIgnored(id)
            if inBags > 0 and not ignored then
                local copy = {}
                for key, value in pairs(old) do copy[key] = value end
                copy.carried = true
                -- Made while the game had not loaded the item: read the
                -- name again, so the row never keeps "item 12345".
                if PostPanel.NameWaits(copy) then copy.label = PostPanel.LoadedLabel(copy.itemID) or copy.label end
                if copy.count and copy.count > inBags then copy.count = inBags end
                if copy.postQuantity and copy.postQuantity > inBags then copy.postQuantity = inBags end
                if copy.maxQuantity and copy.maxQuantity > inBags then copy.maxQuantity = inBags end
                if not kept then
                    kept = {}
                    for i, line in ipairs(all) do kept[i] = line end
                end
                kept[#kept + 1] = copy
                now[id] = true
            end
        end
    end
    return kept or all
end

--- True while the mouse is over the Sell list, so even a row that would
--- now be hidden keeps its place.
function PostPanel:HoldsOrder()
    local list = self.list
    if not (list and list.IsMouseOver and list.IsShown and self.shownLines) then return false end
    local ok, over = pcall(function() return list:IsShown() and list:IsMouseOver() end)
    return ok and over == true
end

--- The new lines in the order of the rows shown before. Each item keeps its
--- place with its new price. With `all` given (the mouse is on the list),
--- an item still in the bags stays even if it would now be hidden (a loss,
--- say), so no row below moves up. Items no longer shown go; new items join
--- at the bottom.
-- @param previous the lines shown before
-- @param lines    the lines that would show now, sorted
-- @param all      every line before Hide losses and the like
function PostPanel.HoldOrder(previous, lines, all)
    if type(previous) ~= "table" or #previous == 0 then return lines end
    local now, anyNow = {}, {}
    for _, line in ipairs(lines or {}) do
        if line.itemID then now[line.itemID] = line end
    end
    for _, line in ipairs(all or {}) do
        if line.itemID then anyNow[line.itemID] = line end
    end

    local held, placed = {}, {}
    for _, old in ipairs(previous) do
        local id = old.itemID
        local line = id and (now[id] or anyNow[id])
        if line and not placed[id] then
            held[#held + 1] = line
            placed[id] = true
        end
    end
    for _, line in ipairs(lines or {}) do
        if not (line.itemID and placed[line.itemID]) then
            held[#held + 1] = line
            if line.itemID then placed[line.itemID] = true end
        end
    end
    return held
end

--- Once the mouse leaves the list, drop the rows held only for it (a new
--- loss under Hide losses). The order stays. Called each second.
function PostPanel:LetGoOfOrder()
    if self.orderHeld and self.view == "sell" and not self:HoldsOrder() then self:Refresh() end
end

--- Show Waiting: true unless unticked, so Butler's held items stay in view.
function PostPanel:ShowWaiting()
    return ns.Config == nil or ns.Config:Get("postShowWaiting") ~= false
end

--- Whether a line waits: Butler says wait, or one of Tradeskills' own
--- waits ("Waiting, vendor pays ...", When Cheaper Wait, Keep Listed full).
function PostPanel.IsWaiting(line)
    return line ~= nil and (line.butlerWait ~= nil or line.waiting == true)
end

--- The lines that wait, Butler's and Tradeskills' own.
function PostPanel.WaitingLines(lines)
    local kept = {}
    for _, line in ipairs(lines or {}) do
        if PostPanel.IsWaiting(line) then kept[#kept + 1] = line end
    end
    return kept
end

--- The lines left once every waiting one is taken out.
function PostPanel.WithoutWaiting(lines)
    local kept = {}
    for _, line in ipairs(lines or {}) do
        if not PostPanel.IsWaiting(line) then kept[#kept + 1] = line end
    end
    return kept
end

--- Sell All Waiting: tell Butler to let every waiting item go to the
--- auction house this visit, then show them as ready to list.
function PostPanel:SellAllWaiting()
    if not ns.SisterKeeps then return end
    for _, line in ipairs(self.waitingLines or {}) do
        if line.itemID and line.butlerWait then ns.SisterKeeps:SellAnyway(line.itemID) end
    end
    self:Refresh()
end

--- The Butler Says Wait strip: on Sell only, while something waits. The
--- divider and the list under it move down to make room.
function PostPanel:UpdateWaitStrip()
    local strip = self.waitStrip
    if not strip then return end
    local count = #(self.waitingLines or {})
    local shown = self.view == "sell" and count > 0
    if shown then
        self.waitCount:SetText(L.Format("Waiting: %d", count))
        if self.showWaitingBox then self.showWaitingBox:SetChecked(self:ShowWaiting()) end
    end
    if self.waitShown == shown then return end
    self.waitShown = shown
    strip:SetShown(shown)
    if self.divider then
        self.divider:ClearAllPoints()
        self.divider:SetPoint("TOPLEFT", shown and strip or self.summary, "BOTTOMLEFT", 0, shown and -4 or -6)
        self.divider:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -14, 0)
    end
    -- The strip's words may need the drawer wider (PostPanel:NeedWidth).
    self:FitWidth()
end

--- List all: list the most valuable stack still on the list. Each click
--- lists one, as the game asks for a click a listing.
function PostPanel:ListNext()
    CommitTyping(self.list)

    local Posting = ns.Posting
    local lines = self.shownLines or self:ShownLines()
    local fast = Posting.FastListing ~= nil and Posting:FastListing()

    -- Fast listing passes over an item still being confirmed: before the
    -- bags catch up, the same stack would come up again.
    local line, settling = Posting:GetNextPostable(fast and { skipSettling = true } or nil, lines)
    if not line then
        if settling then
            ns.Print(L["waiting for your last listing to go through"])
        else
            ns.Print(L["nothing in your bags worth listing right now"])
        end
        return
    end

    -- Its price not checked lately: one search checks every price on the
    -- list, and the clicks after it list straight away. One the search
    -- could not price is searched for alone, as before.
    if fast and not Posting:IsFresh(line.itemID) and not Posting:BulkTried(line.itemID)
            and ns.Config:Get("verifyPriceBeforePosting") ~= false then
        local started, count = Posting:CheckAll(lines)
        if started then
            ns.Print(L.Format("checking the prices of %d items on your Sell list", count))
            return
        end
    end

    local allowed, reason = ns.Posting:CanPost(line.itemID)
    if not allowed then
        ns.Print(reason or L["cannot post right now"])
        return
    end

    ns.Posting:Request(line.itemID, line.postQuantity, line.unitPrice)
end

--- List all's label and tooltip, from the lines Sell shows.
function PostPanel:UpdateListAll(lines)
    local button = self.listAll
    if not button then return end

    local count = 0
    if lines then count = ns.Posting:GetSummary(nil, lines) or 0 end
    self.listAllCount = count

    -- The stack the next click lists, and the one after it, for the hover.
    local Posting = ns.Posting
    local fast = Posting.FastListing ~= nil and Posting:FastListing()
    local nextLine = count > 0 and lines and Posting:GetNextPostable(fast and { skipSettling = true } or nil, lines) or nil
    self.nextLine = nextLine
    self.afterLine = nil
    if nextLine then
        local after = {}
        for _, line in ipairs(lines) do
            if line ~= nextLine then after[#after + 1] = line end
        end
        self.afterLine = Posting:GetNextPostable(fast and { skipSettling = true } or nil, after)
    end

    button.tooltipFunc = PostPanel.ListNextTooltip
    self:RefreshListAllLabel()
    self:RefreshListAllTip()

    button:SetEnabledState(count > 0)
    button.tooltipText = count > 0
        and L["Lists the most valuable stack. Click again for the next one."]
        or L["Nothing on the list can be listed right now."]
end

--------------------------------------------------------------------------------
-- Queue From Sell List
--------------------------------------------------------------------------------

--- On while "Queue From Sell List" and Craft First are both ticked (off
--- unless ticked, the owner said build it 2026-11-23). Never rename
--- `sellQueueFromList`.
function PostPanel:QueueFromSell()
    local config = ns.Config
    if not (config and config.Get and config:Get("sellQueueFromList") == true) then return false end
    local keeps = ns.SisterKeeps
    return keeps ~= nil and keeps.CraftFirst ~= nil and keeps:CraftFirst() == true
end

--- The craft a row's Queue button asks for, or nil: only a row Craft First
--- keeps back, and the same answer Craft First and Butler's Queue button
--- read (Butler:CraftFor, `crafts` for what the bags make).
function PostPanel:CraftToQueue(line)
    if type(line) ~= "table" or not line.craftHeld or not line.itemID then return nil end
    if not self:QueueFromSell() then return nil end
    local butler = ns.Butler
    if not (butler and butler.CraftFor) then return nil end
    local ok, craft = pcall(butler.CraftFor, butler, line.itemID, line.count)
    if not ok or type(craft) ~= "table" then return nil end
    local recipeID, crafts = tonumber(craft.recipeID), tonumber(craft.crafts)
    if not recipeID or not crafts or crafts < 1 then return nil end
    return craft
end

--- True when the queue already has at least that many of the craft, the
--- same entry Queue:Ensure tops up.
function PostPanel.IsQueued(craft)
    local queue = ns.Queue
    if type(craft) ~= "table" or not (queue and queue.Find) then return false end
    local ok, _, entry = pcall(queue.Find, queue, tonumber(craft.recipeID), true)
    return ok and type(entry) == "table" and (tonumber(entry.quantity) or 0) >= (tonumber(craft.crafts) or 1)
end

local function CraftName(craft)
    local name = craft.itemID and Util.GetItemName and Util.GetItemName(craft.itemID, craft.name) or craft.name
    return type(name) == "string" and name or ""
end

local function ItemName(line)
    local name = Util.GetItemName and Util.GetItemName(line.itemID) or nil
    if type(name) ~= "string" or name == "" then name = line.label end
    return type(name) == "string" and name or ""
end

--- Ask the queue for `crafts` of a recipe, through the call Butler's Queue
--- button uses, so the queue only tops up and never doubles.
local function Ensure(recipeID, crafts)
    local butler = ns.Butler
    if not (butler and butler.QueueCraft) then return false end
    local ok, done, why = pcall(butler.QueueCraft, butler, recipeID, crafts)
    if ok and done == true then return true end
    return false, ok and type(why) == "string" and why or nil
end

--- One row's Queue button.
function PostPanel:QueueRow(line)
    local craft = self:CraftToQueue(line)
    if not craft or PostPanel.IsQueued(craft) then return false end
    local done, why = Ensure(tonumber(craft.recipeID), tonumber(craft.crafts))
    if done then
        ns.Print(L.Format("Added %d %s to your queue.", tonumber(craft.crafts), CraftName(craft)))
    elseif why then
        ns.Print(why)
    end
    self:Refresh()
    return done
end

--- The rows shown that can still be queued, with their crafts.
function PostPanel:QueueableRows(lines)
    local rows = {}
    if not self:QueueFromSell() then return rows end
    for _, line in ipairs(lines or self.shownLines or {}) do
        local craft = self:CraftToQueue(line)
        if craft and not PostPanel.IsQueued(craft) then rows[#rows + 1] = { line = line, craft = craft } end
    end
    return rows
end

--- Queue All: every row that can be queued. A recipe two rows share is
--- asked once, for the most either makes, the way Butler's Queue does.
function PostPanel:QueueAll()
    local rows = self:QueueableRows()
    local most, order = {}, {}
    for _, entry in ipairs(rows) do
        local recipeID = tonumber(entry.craft.recipeID)
        if not most[recipeID] then order[#order + 1] = recipeID end
        most[recipeID] = math.max(most[recipeID] or 0, tonumber(entry.craft.crafts))
    end
    local queued = {}
    for _, recipeID in ipairs(order) do queued[recipeID] = Ensure(recipeID, most[recipeID]) end
    local count = 0
    for _, entry in ipairs(rows) do
        if queued[tonumber(entry.craft.recipeID)] then count = count + 1 end
    end
    if count == 1 then
        ns.Print(L["Added 1 craft to your queue."])
    elseif count > 1 then
        ns.Print(L.Format("Added %d crafts to your queue.", count))
    end
    self:Refresh()
    return count
end

--- The foot's note runs up to Queue All while it shows, else List Next.
--- Price History takes the note's place while it shows; when the foot is
--- too narrow for it beside Queue All, it takes Duration's place too.
function PostPanel:AnchorFootNote()
    local note, queueAll = self.footNote, self.queueAll
    if not (note and self.listAll) or self.view ~= "sell" then return end
    local beside = queueAll and queueAll:IsShown() and queueAll or self.listAll
    local history = self.priceHistory
    if history and history:IsShown() then
        note:Hide()
        history:ClearAllPoints()
        local width = (self.frame and self.frame.GetWidth and self.frame:GetWidth()) or 0
        if width <= 0 then width = PANEL_WIDTH end
        local need = (EDGE_PAD + 8) + (self.duration and self.duration:GetWidth() or 0) + 8
            + history:GetWidth() + 8 + self.listAll:GetWidth() + (EDGE_PAD + 6)
        if beside ~= self.listAll then need = need + beside:GetWidth() + 6 end
        if self.duration and need > width then
            self.duration:Hide()
            history:SetPoint("LEFT", self.frame, "BOTTOMLEFT", EDGE_PAD + 8, EDGE_PAD + FOOT_HEIGHT / 2)
        else
            if self.duration then self.duration:Show() end
            history:SetPoint("LEFT", self.duration or self.frame, "RIGHT", 8, 0)
        end
        return
    end
    note:ClearAllPoints()
    if self.duration then note:SetPoint("LEFT", self.duration, "RIGHT", 8, 0) end
    note:SetPoint("RIGHT", beside, "LEFT", -8, 0)
end

--- True for the row picked for Price History.
function PostPanel:IsPicked(line)
    return type(line) == "table" and self.picked ~= nil and line.itemID == self.picked
end

--- Pick a row for Price History, or let it go when it is the one picked.
--- `link` is the row's copy, so a random suffix opens as itself.
function PostPanel:Pick(itemID, link)
    if self.picked == itemID then itemID = nil end
    self.picked = itemID
    self.pickedLink = itemID and link or nil
    if self.list then self.list:Refresh() end
    self:UpdatePriceHistory()
end

--- Price History shows on Sell while a row is picked.
function PostPanel:UpdatePriceHistory()
    local history = self.priceHistory
    if not history then return end
    local on = self.view == "sell" and self.picked ~= nil and ns.PricesUI ~= nil
        and ns.PricesUI.ShowItem ~= nil
    history:SetShown(on)
    if self.view == "sell" then
        if not on and self.footNote then self.footNote:Show() end
        if not on and self.duration then self.duration:Show() end
        self:AnchorFootNote()
    end
end

--- The Prices tab, on the picked row's item.
function PostPanel:OpenPriceHistory()
    if not self.picked or not ns.PricesUI or not ns.PricesUI.ShowItem then return end
    CommitTyping(self.list)
    ns.PricesUI:ShowItem(self.picked, self.pickedLink)
end

--- Queue All shows only while some row can still be queued.
function PostPanel:UpdateQueueAll(lines)
    local button = self.queueAll
    if not button then return end
    local count = #self:QueueableRows(lines)
    if count > 0 then
        button:SetText(L.Format("Queue All (%d)", count))
        local width = Theme.TextWidth and Theme.TextWidth(button.label)
        button:SetWidth(math.max(90, math.ceil((width or 80) + 20)))
    end
    button:SetShown(count > 0)
    self:AnchorFootNote()
end

--- The Queue button's hover: what it queues, from what, and what each is
--- worth. Returns true when drawn.
function PostPanel.QueueTooltip(button, tooltip)
    local craft, line = rawget(button, "craft"), rawget(button, "line")
    if type(craft) ~= "table" or type(line) ~= "table" then return false end
    tooltip:SetText(L.Format("Queues %d %s.", tonumber(craft.crafts) or 0, CraftName(craft)), 1, 1, 1, 1, true)
    tooltip:AddLine(L.Format("Uses the %d %s in your bags.", tonumber(line.count) or 0, ItemName(line)),
        0.9, 0.9, 0.9, true)
    if tonumber(craft.perItem) then
        tooltip:AddDoubleLine(L["Each Sells For:"], Util.FormatMoney(math.floor(craft.perItem + 0.5)),
            0.7, 0.7, 0.7, 1, 1, 1)
    end
    if tonumber(line.unitPrice) then
        tooltip:AddDoubleLine(L.Format("A %s sells for:", ItemName(line)), Util.FormatMoney(line.unitPrice),
            0.7, 0.7, 0.7, 1, 1, 1)
    end
    tooltip:AddLine(L["Anything else it needs goes on your shopping list."], 0.5, 0.5, 0.5, true)
    return true
end

--- "Check Prices" when the next click only checks prices, else "List Next".
--- Cheap: run with the wait labels too, since a check goes stale with time.
function PostPanel:RefreshListAllLabel()
    local button = self.listAll
    if not button then return end

    local count = self.listAllCount or 0
    local checks = count > 0 and ns.Posting.WouldCheckAll ~= nil
        and ns.Posting:WouldCheckAll(self.nextLine, self.shownLines) or false
    self.checksFirst = checks

    local label
    if count <= 0 then
        label = L["List Next"]
    elseif checks then
        label = L.Format("Check Prices (%d to list)", count)
    else
        label = L.Format("List Next (%d left)", count)
    end
    if label == self.listAllLabel then return end
    self.listAllLabel = label

    if button.waitingLabel ~= true then button:SetText(label) end

    button:SetWidth(PostPanel.ListNextWidth(label))
end

--- How wide List Next is for its words, at the Text Size picked.
function PostPanel.ListNextWidth(label)
    return math.max(110, (WordWidth("small", label) or 0) + 24)
end

--- What List Next's hover shows, as one string, so it is drawn again only
--- when that changes.
local function ListTipKey(self, button)
    local function LineKey(line)
        if not line then return "" end
        return table.concat({ tostring(line.itemID), tostring(line.link or ""),
            tostring(line.postQuantity or 1), tostring(line.unitPrice or 0) }, ":")
    end
    return table.concat({ LineKey(self.nextLine), LineKey(self.afterLine),
        tostring(self.listAllCount or 0), tostring(self.checksFirst),
        tostring(button.waitingLabel == true and button.waitTip or "") }, "|")
end

--- After a click lists a stack the mouse is still on List Next, so its hover
--- would keep showing the stack just listed. Draw it again for the next one,
--- only while it is ours and only when what it shows moved.
function PostPanel:RefreshListAllTip()
    local button = self.listAll
    if not button then return end

    local key = ListTipKey(self, button)
    if key == button.tipKey then return end
    button.tipKey = key

    if type(GameTooltip) ~= "table" or type(GameTooltip.IsOwned) ~= "function" then return end
    local ok, owned = pcall(GameTooltip.IsOwned, GameTooltip, button)
    if not (ok and owned == true) then return end
    if button.IsMouseOver and not button:IsMouseOver() then return end

    local onEnter = button.GetScript and button:GetScript("OnEnter")
    if onEnter then pcall(onEnter, button) end
end

local function Money(copper)
    return Util.FormatMoney(copper)
end

local function ItemIcon(itemID)
    local ok, icon = pcall(function()
        if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(itemID) end
        return GetItemIcon and GetItemIcon(itemID)
    end)
    return ok and icon or nil
end

--- List Next's hover: what the next click does. Returns true when drawn.
function PostPanel.ListNextTooltip(_, tooltip, wait)
    local self = PostPanel
    local line = self.nextLine
    if not line or (self.listAllCount or 0) <= 0 then return false end

    local gold = { 1, 0.82, 0 }
    if wait then
        tooltip:SetText(wait, 1, 1, 1, 1, true)
        tooltip:AddLine(" ")
    end
    local function Head(text)
        if wait then tooltip:AddLine(text, gold[1], gold[2], gold[3])
        else tooltip:SetText(text, gold[1], gold[2], gold[3]) end
    end

    if self.checksFirst then
        Head(L["Check prices first"])
        tooltip:AddLine(L["This click checks prices for everything here."], 1, 1, 1, true)
        tooltip:AddLine(L["Then each click lists one."], 1, 1, 1, true)
        return true
    end

    Head(L["Next to list"])
    local icon = ItemIcon(line.itemID)
    local name = line.label or Util.GetItemLabel(line.itemID)
    tooltip:AddLine((icon and ("|T%s:20:20|t "):format(icon) or "") .. tostring(name))

    local quantity = line.postQuantity or 1
    tooltip:AddLine(L.Format("%d at %s each", quantity, Money(line.unitPrice)), 1, 1, 1)
    tooltip:AddLine(" ")

    local total = line.postTotal or (line.unitPrice * quantity)
    local cut = ns.Config:Get("auctionCut") or 0.05
    tooltip:AddDoubleLine(L["Total"], Money(total), 1, 1, 1, 1, 1, 1)
    tooltip:AddDoubleLine(L["You get after the cut"], Money(total * (1 - cut)), 1, 1, 1, 1, 1, 1)
    if line.deposit then
        tooltip:AddDoubleLine(L["Deposit"], Money(line.deposit), 1, 1, 1, 1, 1, 1)
    end

    local Prices = ns.Prices
    local market
    if Prices then
        local ok, value = pcall(function()
            if line.link and Prices.GetLinkValue then return Prices:GetLinkValue(line.link) end
            return Prices:GetValue(line.itemID, "market")
        end)
        market = ok and value or nil
    end
    local disenchant
    if ns.Disenchant and ns.Disenchant.GetValue then
        local ok, value = pcall(ns.Disenchant.GetValue, ns.Disenchant, line.itemID)
        disenchant = ok and value or nil
    end
    local made = line.craftedCost or line.unitCost

    if market or line.vendorPrice or disenchant or made then tooltip:AddLine(" ") end
    local grey = 0.6
    if market then tooltip:AddDoubleLine(L["Market value"], Money(market), grey, grey, grey, 1, 1, 1) end
    if line.vendorPrice and line.vendorPrice > 0 then
        tooltip:AddDoubleLine(L["Vendor"], Money(line.vendorPrice), grey, grey, grey, 1, 1, 1)
    end
    if disenchant then tooltip:AddDoubleLine(L["Disenchant"], Money(disenchant), grey, grey, grey, 1, 1, 1) end
    if made then tooltip:AddDoubleLine(L["Cost to make"], Money(made), grey, grey, grey, 1, 1, 1) end

    local after = self.afterLine
    if after then
        tooltip:AddLine(" ")
        local afterName = after.label or Util.GetItemLabel(after.itemID)
        tooltip:AddLine(L.Format("Then: %s x%d", tostring(afterName), after.postQuantity or 1), grey, grey, grey)
    end
    return true
end

--- How tall the panel can be without running into the main window.
--
-- The auction window's own height, normally. But the auction window, this
-- panel and the main window together are wider than the screen on a lot of
-- setups, so when the main window is parked under this panel the two collide.
-- The panel is the one that gives way: it loses a row or two off the bottom,
-- where the main window would lose its title bar and tab row.
--
-- Returns nil while the frames have no screen coordinates yet, which is what
-- a frame that has never been laid out reports.
--
-- @param left  where the panel's left edge is, when it is not right beside the
--   auction window (it moves over for the character window)
function PostPanel:DesiredHeight(auctionFrame, left)
    local top, bottom, right =
        auctionFrame:GetTop(), auctionFrame:GetBottom(), auctionFrame:GetRight()

    if not top or not bottom or not right then return nil end

    left = left or right + PANEL_GAP

    local window = ns.UI and ns.UI.window

    if window and window:IsShown() then
        local windowTop, windowLeft, windowRight =
            window:GetTop(), window:GetLeft(), window:GetRight()

        -- Read in the window's own units, which a player-sized window does
        -- not share with this panel (/bts size): put into the panel's.
        local scale = type(window.GetScale) == "function" and window:GetScale()
        if type(scale) == "number" and scale > 0 and scale ~= 1
            and windowTop and windowLeft and windowRight then
            windowTop, windowLeft, windowRight =
                windowTop * scale, windowLeft * scale, windowRight * scale
        end

        -- Only when the two really do share screen space. The main window is
        -- movable, so most of the time it is somewhere else entirely.
        if windowTop and windowLeft and windowRight then
            if windowRight > left and windowLeft < left + PostPanel:Width()
                and windowTop > bottom then
                bottom = windowTop + PANEL_GAP
            end
        end
    end

    return math.max(top - bottom, PANEL_MIN_HEIGHT)
end

--------------------------------------------------------------------------------
-- Making room for the character window
--------------------------------------------------------------------------------

-- With the auction house open, the game puts the character window (and any
-- other window that opens beside it) in the slot to the auction window's
-- right. That is exactly where this panel docks, and the panel sits in a
-- higher strata, so it covered the paper doll completely. Now it moves over
-- to the right of whatever window has opened there, and steps aside if the
-- screen has no room for both.

-- Windows worth checking even if the game's panel slots cannot be read.
local SIDE_FRAME_NAMES = { "CharacterFrame" }

--- A frame edge in the panel's own coordinates (UIParent's), or nil.
--
-- Blizzard shrinks some windows to fit the screen, and an edge read off a
-- scaled frame is in that frame's units, not ours.
local function Edge(frame, method)
    local ok, value = pcall(frame[method], frame)
    if not ok or type(value) ~= "number" then return nil end

    local parent = _G.UIParent
    if frame == parent or type(frame.GetEffectiveScale) ~= "function"
        or type(parent) ~= "table" or type(parent.GetEffectiveScale) ~= "function" then
        return value
    end

    local okFrame, frameScale = pcall(frame.GetEffectiveScale, frame)
    local okParent, parentScale = pcall(parent.GetEffectiveScale, parent)

    if okFrame and okParent and type(frameScale) == "number"
        and type(parentScale) == "number" and parentScale > 0 then
        value = value * frameScale / parentScale
    end

    return value
end

--- How far a window's own buttons stick out past its right edge, in the
-- panel's coordinates.
--
-- A player's screenshot, 2026-10-04: with a custom interface, the Professions
-- window carries a column of buttons hanging off its right side, and the
-- list docked to the window's edge sat on top of them. The craft queue pane
-- already measures the same thing beside the profession window
-- (CraftPanel:RightOverhang), so the same measure is used here.
local function Overhang(frame)
    local panel = ns.CraftPanel
    if type(panel) ~= "table" or type(panel.RightOverhang) ~= "function" then return 0 end

    local ok, overhang = pcall(panel.RightOverhang, panel, frame)
    if not ok or type(overhang) ~= "number" or overhang <= 0 then return 0 end

    -- Measured in the window's own units, which a scaled window does not
    -- share with the panel.
    local parent = _G.UIParent
    if type(frame.GetEffectiveScale) == "function" and type(parent) == "table"
        and type(parent.GetEffectiveScale) == "function" then
        local okFrame, frameScale = pcall(frame.GetEffectiveScale, frame)
        local okParent, parentScale = pcall(parent.GetEffectiveScale, parent)
        if okFrame and okParent and type(frameScale) == "number"
            and type(parentScale) == "number" and parentScale > 0 then
            overhang = overhang * frameScale / parentScale
        end
    end

    return overhang
end

local function IsShownFrame(frame)
    if type(frame) ~= "table" or type(frame.IsShown) ~= "function" then return false end

    local ok, shown = pcall(frame.IsShown, frame)
    return ok and shown == true
end

--- The game window open beside the auction house, if one is in the way.
--
-- Anything in the game's right-hand panel slot counts, not just the character
-- window: the spellbook and the rest land in the same place.
function PostPanel:SideFrame(auctionFrame)
    local candidates = {}

    if type(_G.GetUIPanel) == "function" then
        local ok, frame = pcall(_G.GetUIPanel, "right")
        if ok and frame then candidates[#candidates + 1] = frame end
    end

    for _, name in ipairs(SIDE_FRAME_NAMES) do
        candidates[#candidates + 1] = _G[name]
    end

    local ahRight, ahTop, ahBottom =
        Edge(auctionFrame, "GetRight"), Edge(auctionFrame, "GetTop"), Edge(auctionFrame, "GetBottom")
    if not (ahRight and ahTop and ahBottom) then return nil end

    -- Where the panel would sit, docked beside the auction window.
    local dockLeft, dockRight = ahRight + PANEL_GAP, ahRight + PANEL_GAP + PostPanel:Width()

    for _, frame in ipairs(candidates) do
        if frame ~= auctionFrame and frame ~= self.frame and IsShownFrame(frame) then
            local left, right = Edge(frame, "GetLeft"), Edge(frame, "GetRight")
            local top, bottom = Edge(frame, "GetTop"), Edge(frame, "GetBottom")

            -- Only a window actually in the panel's spot. One the player has
            -- dragged somewhere else is left to itself.
            if left and right and top and bottom
                and left < dockRight and right > dockLeft
                and bottom < ahTop and top > ahBottom then
                return self:PastOwnPanes(frame, right + Overhang(frame), ahTop, ahBottom)
            end
        end
    end
end

-- Panes of this addon that dock to the right of a game window: the craft
-- queue beside the profession window, and its queued crafts beside that.
local function OwnPanes()
    local panel = ns.CraftPanel
    if type(panel) ~= "table" then return {} end
    return { panel.frame, panel.queuedFrame }
end

--- Past the craft queue panes, when they are docked beside the window found.
--
-- With the auction house and a profession both open, the profession window
-- takes the slot beside the auction window and the craft queue panes dock to
-- its right, which is where this panel went next. A screenshot,
-- 2026-10-01: Ready to sell drawn over the queued crafts and shopping list.
-- @return the frame to dock to, its right edge
function PostPanel:PastOwnPanes(frame, right, ahTop, ahBottom)
    local moved = true
    while moved do
        moved = false
        for _, pane in ipairs(OwnPanes()) do
            if pane ~= frame and IsShownFrame(pane) then
                local left, paneRight = Edge(pane, "GetLeft"), Edge(pane, "GetRight")
                local top, bottom = Edge(pane, "GetTop"), Edge(pane, "GetBottom")

                -- Anywhere in the panel's spot past the edge so far. The
                -- craft pane sits clear of the profession tabs, which stick
                -- out past that window's edge, so it is not right beside it.
                if left and paneRight and top and bottom
                    and left < right + PANEL_GAP + PostPanel:Width() and paneRight > right
                    and bottom < ahTop and top > ahBottom then
                    frame, right, moved = pane, paneRight, true
                end
            end
        end
    end
    return frame, right
end

--- Where the panel should be right now.
--
-- @return the frame to dock to, the panel's left edge (nil for "beside the
--   auction window"), and false when there is no room for it at all
function PostPanel:Placement(auctionFrame)
    local side, sideRight = self:SideFrame(auctionFrame)
    if not side then return auctionFrame, nil, true end

    local left = sideRight + PANEL_GAP
    local screenRight = _G.UIParent and Edge(_G.UIParent, "GetRight")
    local fits = not screenRight or left + PostPanel:Width() <= screenRight

    return side, left, fits
end

--------------------------------------------------------------------------------
-- A spot of the player's own
--------------------------------------------------------------------------------

--- The spot the player dragged the drawer to, as an offset from the auction
-- window's top right corner in the drawer's own units, or nil.
function PostPanel:Spot()
    local db = ns.db
    local spot = db and db.postPanelSpot
    if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then
        return spot
    end
    return nil
end

--- Keep where the drawer was dropped, beside the auction window it sits by.
function PostPanel:SaveSpot()
    local frame = self.frame
    local auctionFrame = ns.UI and ns.UI:FindAuctionFrame()
    if not (frame and auctionFrame and ns.db) then return end
    local ok, left, top, ours, right, atop, theirs = pcall(function()
        return frame:GetLeft(), frame:GetTop(), frame:GetEffectiveScale(),
            auctionFrame:GetRight(), auctionFrame:GetTop(), auctionFrame:GetEffectiveScale()
    end)
    if not (ok and left and top and right and atop and ours and theirs and ours > 0) then return end
    ns.db.postPanelSpot = {
        x = (left * ours - right * theirs) / ours,
        y = (top * ours - atop * theirs) / ours,
    }
    self.dockedTo = nil
    self:Redock()
end

--- Forget the dragged spot: the drawer goes back beside the auction house.
function PostPanel:ResetSpot()
    if ns.db then ns.db.postPanelSpot = nil end
    self.dockedTo = nil
    if self.frame and self.attached and not self.inOne then self:Redock() end
end

--- Let the drawer be dragged by itself and its header. Never in a fight.
function PostPanel:MakeDraggable(frame, header)
    if frame.SetMovable then frame:SetMovable(true) end
    if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
    local function Start()
        if PostPanel.inOne then return end
        if InCombatLockdown and InCombatLockdown() then return end
        PostPanel.dragging = true
        frame:StartMoving()
    end
    local function Stop()
        if not PostPanel.dragging then return end
        PostPanel.dragging = nil
        frame:StopMovingOrSizing()
        PostPanel:SaveSpot()
    end
    for _, piece in ipairs({ frame, header }) do
        if piece and piece.RegisterForDrag then
            pcall(piece.RegisterForDrag, piece, "LeftButton")
            if piece.HookScript then
                piece:HookScript("OnDragStart", Start)
                piece:HookScript("OnDragStop", Stop)
            end
        end
    end
end

--- Put the panel where Placement says, showing or hiding it to match.
--
-- Cheap enough for the one-second auction house ticker, which is what brings
-- the panel back after the character window closes if no event does.
function PostPanel:Redock()
    local frame = self.frame
    if not (frame and self.attached) or self.inOne then return end

    -- Put away with the close gem: it stays away until the next visit.
    if self.closedThisVisit then return end

    local auctionFrame = ns.UI:FindAuctionFrame()
    if not auctionFrame then return end

    if self.dragging then return end

    -- Dragged somewhere by the player: kept there, beside the auction house.
    local spot = self:Spot()
    if spot then
        if self.dockedTo ~= auctionFrame or self.dockedSpotX ~= spot.x or self.dockedSpotY ~= spot.y then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", auctionFrame, "TOPRIGHT", spot.x, spot.y)
            self.dockedTo, self.dockedOffset, self.dockedLeft = auctionFrame, spot.x, nil
            self.dockedSpotX, self.dockedSpotY = spot.x, spot.y
            self:ApplyHeight(true)
        end
        if not frame:IsShown() then
            frame:Show()
            self:ApplyHeight(true)
            self:Refresh()
            if ns.Motion then ns.Motion:Open(frame, 0) end
        end
        return
    end
    self.dockedSpotX, self.dockedSpotY = nil, nil

    local host, left, fits = self:Placement(auctionFrame)

    if not fits then
        -- No room beside the character window. Out of the way until it
        -- closes: the paper doll is what the player just asked to see.
        self.dockedTo = nil
        if frame:IsShown() then frame:Hide() end
        return
    end

    self.dockedLeft = left

    -- Past the window's edge by the gap, and by whatever of its own sticks
    -- out there (Overhang).
    local offset = PANEL_GAP
    local hostRight = left and Edge(host, "GetRight")
    if hostRight then offset = math.max(PANEL_GAP, left - hostRight) end

    if self.dockedTo ~= host or math.abs((self.dockedOffset or PANEL_GAP) - offset) > 0.5 then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", host, "TOPRIGHT", offset, 0)
        self.dockedTo, self.dockedOffset = host, offset

        -- Beside a different window, the main window may be in the way now,
        -- or no longer.
        self:ApplyHeight(true)
    end

    if not frame:IsShown() then
        frame:Show()
        self:ApplyHeight(true)
        self:Refresh()
        -- Fades in where it docked; it never rises, since it sits beside
        -- another window.
        if ns.Motion then ns.Motion:Open(frame, 0) end
    end
end

--- Redock as soon as the game has placed a window, rather than on the next
-- tick of the ticker. Hooked once; hooksecurefunc and HookScript leave the
-- game's own code untouched.
function PostPanel:WatchSideFrames()
    if self.watching then return end
    self.watching = true

    local function Soon()
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function() PostPanel:Redock() end)
        end
    end

    if type(_G.hooksecurefunc) == "function" then
        for _, name in ipairs({ "ShowUIPanel", "HideUIPanel" }) do
            if type(_G[name]) == "function" then pcall(_G.hooksecurefunc, name, Soon) end
        end
    end

    for _, name in ipairs(SIDE_FRAME_NAMES) do
        local frame = _G[name]
        if type(frame) == "table" and type(frame.HookScript) == "function" then
            pcall(frame.HookScript, frame, "OnShow", Soon)
            pcall(frame.HookScript, frame, "OnHide", Soon)
        end
    end
end

--- Dock to the right of the auction house, as tall as there is room for.
function PostPanel:Attach()
    -- Each visit works the crate list out again.
    self.crateAt, self.shoppingAt = nil, nil
    -- The one window's Auction House tab holds it: nothing to place.
    if self.inOne then return end
    local frame = self:Build()
    local auctionFrame = ns.UI:FindAuctionFrame()

    frame:ClearAllPoints()
    self.dockedTo, self.dockedLeft = nil, nil

    if auctionFrame then
        -- One anchor and a measured height, rather than a point on the auction
        -- window's top and another on its bottom. Two points would keep the
        -- height in step on their own, but they would also pin the bottom to
        -- the auction window, and the bottom is exactly what has to move out
        -- of the main window's way.
        --
        -- (The pair to avoid is TOPLEFT with BOTTOM, which is what this used to
        -- be: a BOTTOM point fixes the horizontal centre too, which TOPLEFT has
        -- already decided, so the client drops one of the two and the panel
        -- keeps whatever height it had. That is how it ended up half as tall as
        -- the window it was docked to.)
        frame:SetPoint("TOPLEFT", auctionFrame, "TOPRIGHT", PANEL_GAP, 0)
        self.dockedTo, self.dockedOffset = auctionFrame, PANEL_GAP
    else
        -- The auction house window is load-on-demand and may not exist yet.
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -120)
    end

    self.attached = true
    self:WatchSideFrames()
    self:PlaceBar()

    if self.closedThisVisit then
        frame:Hide()
        return
    end

    self:ApplyHeight(true)

    local opening = not frame:IsShown()
    frame:Show()
    self:Redock()
    self:Refresh()

    if opening and ns.Motion then ns.Motion:Open(frame, 0) end
end

--- The height to be right now: the title strip when collapsed, otherwise as
-- tall as there is room for.
--
-- @param fallback  use the fallback height when nothing can be measured,
--   rather than leaving the height alone
-- @return nil when there is nothing to go on
function PostPanel:TargetHeight(fallback)
    local auctionFrame = ns.UI:FindAuctionFrame()
    local full = auctionFrame and self:DesiredHeight(auctionFrame, self.dockedLeft)

    if not full and fallback then full = PANEL_FALLBACK_HEIGHT end
    if not full then return nil end

    if self:IsCollapsed() then return PostPanel.FOLDED_HEIGHT end
    return full
end

function PostPanel:IsCollapsed()
    -- In the one window it is a tab, which never folds on its own.
    if self.inOne then return false end
    return ns.Collapse.IsCollapsed(COLLAPSE_KEY)
end

--- Set the height outright, after attaching or folding.
function PostPanel:ApplyHeight(fallback)
    if not self.frame or self.inOne then return end

    local height = self:TargetHeight(fallback ~= false)
    if height then self.frame:SetHeight(height) end
end

--- Re-measure after the main window is opened, closed or dragged.
function PostPanel:Reflow()
    if not self.frame or not self.frame:IsShown() or self.inOne then return end

    local height = self:TargetHeight(false)

    -- Only when it actually moved. This runs on the auction house ticker, and
    -- setting the height every second would relayout the list for nothing.
    if height and math.abs(height - self.frame:GetHeight()) > 0.5 then
        self.frame:SetHeight(height)
    end
end

--------------------------------------------------------------------------------
-- Buy: the craft queue's shopping list
--------------------------------------------------------------------------------

PostPanel.view = "sell"

--- Is Hide losses ticked? Off until the player ticks it.
--- Crafted Only: true while Sell shows only items a recipe makes.
function PostPanel:CraftedOnly()
    return ns.Config ~= nil and ns.Config:Get("postCraftedOnly") == true
end

--- The lines whose item one of your characters' recipes makes.
function PostPanel.CraftedLines(lines)
    local kept = {}
    for _, line in ipairs(lines or {}) do
        if line.isCrafted then kept[#kept + 1] = line end
    end
    return kept
end

function PostPanel:HidingLosses()
    return ns.Config ~= nil and ns.Config:Get("postHideLosses") == true
end

--- The lines left once those at a loss are taken out, and how many went.
function PostPanel.WithoutLosses(lines)
    local kept, hidden = {}, 0
    for _, line in ipairs(lines) do
        if line.atALoss then
            hidden = hidden + 1
        else
            kept[#kept + 1] = line
        end
    end
    return kept, hidden
end

--- Switch between the sell list and the shopping list.
function PostPanel:SetView(view)
    if view == "favors" and not PostPanel.ShowsFavors() then view = "sell" end
    if view == "snipe" and not PostPanel.ShowsSnipe() then view = "sell" end
    self.view = (view == "buy" or view == "lists" or view == "auctions" or view == "favors" or view == "snipe") and view or "sell"
    self.searchStep = nil
    if self.switch then self.switch:Select(self.view, true) end
    self.shoppingAt = nil
    self:Refresh()
    if ns.AuctionWheel and ns.AuctionWheel.Update then ns.AuctionWheel:Update() end
end

--- A row worth searching the auction house for: still short, and not a
--- vendor material, which is a mistake to buy there. A vendor with limited
--- stock is the exception (Healing Potion, 2026-10-14): it may run out
--- before the queue has enough, so the auction house stays on offer.
function PostPanel:CanSearch(line)
    return type(line) == "table" and (line.shortfall or 0) > 0
        and (not line.fromVendor or line.vendorLimited == true)
end

--- The items Search all looks up: every line CanSearch passes, in list
--- order, with how many each is short of.
-- @return { itemID, ... }, { [itemID] = shortfall }
function PostPanel.SearchableIDs(lines)
    local ids, counts = {}, {}
    for _, line in ipairs(lines or {}) do
        if PostPanel:CanSearch(line) and type(line.itemID) == "number" then
            if counts[line.itemID] then
                -- The crates and the queue both want it: buy for both.
                counts[line.itemID] = counts[line.itemID] + line.shortfall
            else
                ids[#ids + 1] = line.itemID
                counts[line.itemID] = line.shortfall
            end
        end
    end
    return ids, counts
end

-- Search all, one at a time on a client that takes one item a search:
-- { ids, counts, pos }, the button reading "Next 2/5" until the last.
PostPanel.searchStep = nil

--- Search the auction house for everything on the Buy list it sells: all at
--- once where the game allows it (ShoppingLists:SearchMany, with each
--- count, so picking one fills the buy box), else one a click.
function PostPanel:SearchAll()
    local step = self.searchStep
    if step and step.pos <= #step.ids then
        local id = step.ids[step.pos]
        if ns.UI:SearchAuctionHouse(id, step.counts[id]) then step.pos = step.pos + 1 end
        if step.pos > #step.ids then self.searchStep = nil end
        self:UpdateSearchAll()
        return
    end
    self.searchStep = nil

    local ids, counts = PostPanel.SearchableIDs(self:BuyLines())
    if #ids == 0 then
        ns.Print(L["Nothing on this list to look for on the auction house."])
        return
    end

    local lists = ns.ShoppingLists
    local ok, why = false, "single"
    if #ids > 1 and lists and lists.SearchMany then ok, why = lists:SearchMany(ids, counts) end
    if not ok and why == "single" then
        if ns.UI:SearchAuctionHouse(ids[1], counts[ids[1]]) and #ids > 1 then
            self.searchStep = { ids = ids, counts = counts, pos = 2 }
        end
    elseif not ok and why then
        ns.Print(why)
    end
    self:UpdateSearchAll()
end

--- Search all's words and state: "Next 2/5" mid-way, greyed with nothing to
--- look for.
function PostPanel:UpdateSearchAll(lines)
    local button = self.searchAll
    if not button then return end
    local step = self.searchStep
    local label
    if step and step.pos <= #step.ids then
        label = L.Format("Next %d/%d", step.pos, #step.ids)
        button:SetEnabledState(true)
    else
        local ids = PostPanel.SearchableIDs(lines or self:BuyLines())
        label = #ids > 0 and L.Format("Search all %d", #ids) or L["Search All"]
        button:SetEnabledState(#ids > 0)
    end
    button:SetText(label)
    button:SetWidth(PostPanel.ListNextWidth(label))
    button.tooltipText = L["Searches the auction house for everything on this list. Pick one and how many you need fills in."]
end

-- Clicking the row searched already, but nothing said so. Asked for: "a button
-- would be clearer to a new user". The same size as the sell list's List
-- (BUTTON_WIDTH, measured by LayMetrics).

--- The craft pane's shopping row, with a Search button at its right end and
--- the counts moved over to make room for it.
function PostPanel.CreateShoppingRow(row)
    ns.CraftPanel.CreateShoppingRow(row)

    row.search = Widgets.CreateButton(row, L["Search"], function()
        if PostPanel:CanSearch(row.data) then
            ns.UI:SearchAuctionHouse(row.data.itemID, row.data.shortfall)
        end
    end, { width = BUTTON_WIDTH, height = 18, primary = true, tooltip = L["Searches the auction house. Pick it and how many you need fills in."] })
    row.search:SetPoint("RIGHT", row, "RIGHT", -8, 0)

    local inset = -(8 + BUTTON_WIDTH + 6)
    row.count:SetPoint("TOPRIGHT", row, "TOPRIGHT", inset, -4)
    row.tagRight = inset
    row.tag:SetPoint("TOPRIGHT", row, "TOPRIGHT", inset, -15)

    -- A click on the icon opens its Price History (Widgets.PriceHistorySpot).
    if Widgets.PriceHistorySpot then
        Widgets.PriceHistorySpot(row, {
            right = 25,
            item = function(line)
                if type(line) ~= "table" or line.kind == "group" or line.kind == "heading"
                    or line.kind == "note" then return nil end
                return line.itemID
            end,
        })
    end
end

function PostPanel.UpdateShoppingRow(row, line)
    local spot = rawget(row, "priceSpot")
    if PostPanel.UpdateGroupedRow(row, line) then
        if spot then spot:Follow() end
        return
    end
    ns.CraftPanel.UpdateShoppingRow(row, line)
    row.search:SetShown(PostPanel:CanSearch(line))
    if spot then spot:Follow() end
end

--- The Queue tab's tooltip, and what a click does.
function PostPanel.ShowShoppingTooltip(row, line)
    if type(line) == "table" and (line.kind == "group" or line.kind == "heading" or line.kind == "note") then return end
    if type(line) == "table" and line.kind == "crate" then
        PostPanel.ShowCrateTooltip(row, line)
    elseif ns.UI and ns.UI.ShowMaterialTooltip then
        ns.UI.ShowMaterialTooltip(row, line)
    end
    -- On the icon a click opens Price History instead (its own last line).
    if PostPanel:CanSearch(line) and not (Widgets.OnPriceHistorySpot and Widgets.OnPriceHistorySpot(row)) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Click to search the auction house"], 0.78, 0.64, 0.30)
        GameTooltip:Show()
    end
end

--------------------------------------------------------------------------------
-- The crate list on Buy (the owner said build it, 2026-11-16, from a
-- mockup): with "Crate Shopping List:" ticked and Waylaid Crates in your
-- bags, Buy shows a "Waylaid Crates: N" group of what they still need
-- (MerchantsFavor:CrateShoppingLines) above a "Craft Queue:" group of the
-- queue's list. Each group folds, and sorts by ITEM, BUY or COST. Off, Buy
-- is the queue's list as before.
--------------------------------------------------------------------------------

-- The crate lines are worked out at most this often, and again at each
-- visit (Attach) and once the bags change (CrateBagsChanged).
local CRATE_REFRESH_SECONDS = 5

-- Per group, this session only: folded, and the column sorting it.
PostPanel.folded = {}
PostPanel.buySort = {}

function PostPanel.ShowsCrates()
    return ns.Config ~= nil and ns.Config:Get("crateShoppingList") == true
        and ns.MerchantsFavor ~= nil and ns.MerchantsFavor.CrateShoppingLines ~= nil
end

--- What the crates in your bags still need, and how many crates there are.
function PostPanel:CrateLines(queueLines)
    if not PostPanel.ShowsCrates() then return {}, 0 end
    local favor = ns.MerchantsFavor
    local now = GetTime()
    if not self.crateLines or not self.crateAt or self.crateHeld ~= favor.held
        or now - self.crateAt >= CRATE_REFRESH_SECONDS then
        local ok, lines, crates = pcall(favor.CrateShoppingLines, favor, queueLines)
        if not ok then lines, crates = {}, 0 end
        self.crateLines, self.crateCount = lines or {}, crates or 0
        self.crateAt, self.crateHeld = now, favor.held
    end
    return self.crateLines, self.crateCount
end

--- The bags changed (a crate filled, a buy came in): work it out again.
function PostPanel:CrateBagsChanged()
    self.crateAt = nil
    if not PostPanel.ShowsCrates() or self.view ~= "buy" then return end
    if self.frame and self.frame:IsShown() then self:Refresh() end
end

--- Every line on Buy that can be bought, both groups: what Search all and
--- the summary line count.
function PostPanel:BuyLines()
    local queueLines = self:ShoppingLines()
    local crateLines = self:CrateLines(queueLines)
    if #crateLines == 0 then return queueLines end
    local lines = {}
    for _, line in ipairs(crateLines) do lines[#lines + 1] = line end
    for _, line in ipairs(queueLines) do lines[#lines + 1] = line end
    return lines
end

local SORTS = {
    name = function(line) return (Util.GetItemName(line.itemID) or ""):lower() end,
    buy = function(line) return line.shortfall or 0 end,
    cost = function(line) return line.estimatedCost or 0 end,
}

--- A sorted copy of a group's lines, by the column picked, else as given.
function PostPanel:SortedGroup(group, lines)
    local sort = self.buySort[group]
    local value = sort and SORTS[sort.key]
    if not value then return lines end
    local copy, keys = {}, {}
    for index, line in ipairs(lines) do
        copy[index] = line
        keys[line] = value(line)
    end
    table.sort(copy, function(a, b)
        local x, y = keys[a], keys[b]
        if x == y then return (a.itemID or 0) < (b.itemID or 0) end
        if sort.ascending then return x < y end
        return x > y
    end)
    return copy
end

--- A click on a column name: that column, biggest first (names A to Z),
--- then turned round, then the list's own order, as other lists sort.
function PostPanel:SortGroup(group, key)
    local sort = self.buySort[group]
    if not sort or sort.key ~= key then
        self.buySort[group] = { key = key, ascending = key == "name" }
    elseif sort.ascending == (key == "name") then
        sort.ascending = not sort.ascending
    else
        self.buySort[group] = nil
    end
    self:Refresh()
end

function PostPanel:FoldGroup(group)
    self.folded[group] = not self.folded[group] or nil
    self:Refresh()
end

local function GroupTotal(lines)
    local total = 0
    for _, line in ipairs(lines) do
        if (line.shortfall or 0) > 0 and line.estimatedCost then total = total + line.estimatedCost end
    end
    return total
end

--- What the Buy list draws: with crates, each group's bar, its column
--- names and its lines; without, the queue's lines alone.
-- @return data, lines (both groups, the ones that can be bought), crates
function PostPanel:BuyData()
    local queueLines = self:ShoppingLines()
    local crateLines, crates = self:CrateLines(queueLines)
    self.grouped = crates > 0
    if crates == 0 then return queueLines, queueLines, 0 end

    local data, lines = {}, {}
    local function Group(group, label, groupLines, note)
        data[#data + 1] = { kind = "group", group = group, label = label, total = GroupTotal(groupLines),
            folded = self.folded[group] == true }
        if self.folded[group] then return end
        if note then
            data[#data + 1] = { kind = "note", text = note }
            return
        end
        data[#data + 1] = { kind = "heading", group = group }
        for _, line in ipairs(self:SortedGroup(group, groupLines)) do data[#data + 1] = line end
    end

    local short = false
    for _, line in ipairs(crateLines) do
        lines[#lines + 1] = line
        if (line.shortfall or 0) > 0 then short = true end
    end
    Group("crates", L.Format("Waylaid Crates: %d", crates), crateLines,
        not short and L["Every crate in your bags is ready to fill."] or nil)

    if #queueLines > 0 then
        for _, line in ipairs(queueLines) do lines[#lines + 1] = line end
        Group("queue", L["Craft Queue:"], queueLines)
    end
    return data, lines, crates
end

--- The group bar, the column names and the note, on the shopping row:
--- the parts made the first time one is needed.
local function GroupParts(row)
    local parts = rawget(row, "groupParts")
    if parts then return parts end
    parts = {}

    -- Open or shut: our own mark, or the game's buttons on a client that
    -- lacks it. Either has its middle 14 in.
    local mark = ns.HouseKit and ns.HouseKit.FoldMark and ns.HouseKit.FoldMark(row)
    parts.fold = mark or row:CreateTexture(nil, "OVERLAY")
    if not mark then parts.fold:SetSize(12, 12) end
    parts.fold:SetPoint("CENTER", row, "LEFT", 14, 0)

    parts.total = Theme.CreateLabel(row, "small", "text", "RIGHT")
    parts.total:SetPoint("RIGHT", row, "RIGHT", -8, 0)

    parts.note = Theme.CreateLabel(row, "small", "muted", "CENTER")
    parts.note:SetPoint("LEFT", row, "LEFT", 8, 0)
    parts.note:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    parts.note:SetWordWrap(true)

    -- The crate list's cost column, left of BUY.
    parts.cost = Theme.CreateLabel(row, "small", "text", "RIGHT")
    parts.cost:SetWidth(76)
    parts.cost:SetPoint("TOPRIGHT", row.count, "TOPLEFT", -4, 0)

    -- Have: everything this line needs is in your bags already.
    parts.have = Theme.CreateLabel(row, "small", "profit", "CENTER")
    parts.have:SetPoint("CENTER", row.search, "CENTER")
    parts.have:SetText(L["Have"])

    -- ITEM, BUY and COST, each a click to sort the group.
    parts.headings = {}
    local function Heading(key, text, justify)
        local button = CreateFrame("Button", nil, row)
        button:SetHeight(16)
        local label = Theme.CreateLabel(button, "tiny", "heading", justify)
        label:SetAllPoints(button)
        label:SetText(Titled(text))
        button.label = label
        button:SetScript("OnClick", function()
            local line = rawget(row, "data")
            if type(line) == "table" and line.group then PostPanel:SortGroup(line.group, key) end
        end)
        parts.headings[key] = button
        return button
    end
    local item = Heading("name", L["ITEM"], "LEFT")
    item:SetPoint("TOPLEFT", row, "TOPLEFT", 25, -6)
    item:SetWidth(120)
    local buy = Heading("buy", L["BUY"], "RIGHT")
    buy:SetPoint("TOPRIGHT", row.count, "TOPRIGHT", 0, -2)
    buy:SetWidth(54)
    local cost = Heading("cost", L["COST"], "RIGHT")
    cost:SetPoint("TOPRIGHT", parts.cost, "TOPRIGHT", 0, -2)
    cost:SetWidth(76)

    row.groupParts = parts
    return parts
end

local function ShowParts(row, parts, which)
    parts.fold:SetShown(which == "group")
    parts.total:SetShown(which == "group")
    parts.note:SetShown(which == "note")
    parts.cost:SetShown(which == "line")
    parts.have:Hide()
    for _, button in pairs(parts.headings) do button:SetShown(which == "heading") end
    local plain = which == "line"
    row.icon:SetShown(plain)
    row.count:SetShown(plain)
    row.tag:SetShown(plain)
    row.name:SetShown(which == "line" or which == "group")
    if which == "heading" or which == "note" then Theme.SetRowName(row.name, "") end
    if not plain then
        row.search:Hide()
        row.bar:Set(nil)
        Theme.SetItemIcon(row.icon, nil)
    end
end

--- A Buy row while the crate list shows. False when it does not, and the
--- row is drawn as before.
function PostPanel.UpdateGroupedRow(row, line)
    local parts = rawget(row, "groupParts")
    if not PostPanel.grouped or type(line) ~= "table" then
        if parts then
            ShowParts(row, parts, "plain")
            parts.cost:Hide()
            row.icon:Show()
            row.count:Show()
            row.tag:Show()
            row.name:Show()
            row.name:SetPoint("TOPRIGHT", row.count, "TOPLEFT", -4, 0)
        end
        return false
    end
    parts = GroupParts(row)

    if line.kind == "group" then
        ShowParts(row, parts, "group")
        if rawget(parts.fold, "SetFolded") then
            parts.fold:SetFolded(line.folded)
        else
            pcall(parts.fold.SetTexture, parts.fold, line.folded
                and [[Interface\Buttons\UI-PlusButton-Up]] or [[Interface\Buttons\UI-MinusButton-Up]])
        end
        row.name:SetPoint("TOPRIGHT", parts.total, "TOPLEFT", -4, 0)
        Theme.SetRowName(row.name, line.label)
        row.name:SetTextColor(Theme.Unpack("accent"))
        parts.total:SetText(line.total > 0 and Util.FormatMoney(line.total, { short = true }) or "")
        return true
    end
    if line.kind == "heading" then
        ShowParts(row, parts, "heading")
        local sort = PostPanel.buySort[line.group]
        for key, button in pairs(parts.headings) do
            button.label:SetTextColor(Theme.Unpack(sort and sort.key == key and "text" or "heading"))
        end
        return true
    end
    if line.kind == "note" then
        ShowParts(row, parts, "note")
        parts.note:SetText(line.text)
        return true
    end

    ShowParts(row, parts, "line")
    row.name:SetPoint("TOPRIGHT", parts.cost, "TOPLEFT", -4, 0)
    ns.CraftPanel.UpdateShoppingRow(row, line)
    local short = line.shortfall or 0
    local look = ns.CraftPanel:ShoppingLook(line)

    row.count:SetText(short > 0 and tostring(short) or "")
    row.count:SetTextColor(Theme.Unpack("text"))
    if short > 0 and line.estimatedCost then
        local money = Util.FormatMoney(line.estimatedCost, { short = true })
        parts.cost:SetText(line.fromVendor and L.Format("|c%svendor|r %s", ns.COLORS.accent, money) or money)
    else
        parts.cost:SetText(short > 0 and L["no price"] or "")
    end
    -- Under the name, only what the cost column cannot say: in the bank,
    -- in the mail, on an alt.
    row.tag:SetText(look.colour == "warn" and look.tag or "")

    local canSearch = PostPanel:CanSearch(line)
    row.search:SetShown(canSearch)
    parts.have:SetShown(short <= 0 and look.colour == "profit")
    return true
end

--- The hover on a crate line: which crates it fills, what they need, what
--- you have, what one costs, and the next cheapest bundle.
function PostPanel.ShowCrateTooltip(row, line)
    Widgets.ShowItemTooltip(row, "ANCHOR_LEFT", line.itemID)
    GameTooltip:AddLine(" ")
    local fills = {}
    for _, fill in ipairs(line.fills or {}) do fills[#fills + 1] = ("%d %s"):format(fill.count, fill.label) end
    local r, g, b = 0.7, 0.7, 0.7
    GameTooltip:AddDoubleLine(L["Fills:"], table.concat(fills, ", "), r, g, b, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Needed:"], tostring(line.needed or 0), r, g, b, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["You Have:"], tostring(line.have or 0), r, g, b, 1, 1, 1)
    if line.unitCost then
        GameTooltip:AddDoubleLine(L["Each:"], Util.FormatMoney(line.unitCost, { short = true }), r, g, b, 1, 1, 1)
    end
    if line.others and #line.others > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Other Choice:"], Theme.Unpack("accent"))
        local seen = {}
        for _, other in ipairs(line.others) do
            local key = other.itemID .. ":" .. other.count
            if not seen[key] then
                seen[key] = true
                GameTooltip:AddDoubleLine(("%d %s"):format(other.count, Util.GetItemName(other.itemID) or "?"),
                    L.Format("%s a crate", Util.FormatMoney(other.cost, { short = true })), 1, 1, 1, 1, 1, 1)
            end
        end
    end
    -- On the icon a click opens Price History instead (its own last line).
    if PostPanel:CanSearch(line) and not (Widgets.OnPriceHistorySpot and Widgets.OnPriceHistorySpot(row)) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Click to search the auction house"], 0.78, 0.64, 0.30)
    end
    GameTooltip:Show()
end

--- The shopping list, at most once every couple of seconds.
function PostPanel:ShoppingLines()
    local now = GetTime()
    if not self.shoppingLines or not self.shoppingAt
        or now - self.shoppingAt >= SHOPPING_REFRESH_SECONDS then
        self.shoppingLines = ns.Queue:GetShoppingList()
        self.shoppingAt = now
    end
    return self.shoppingLines
end

--- What the Buy view's summary line says.
-- @return text, and how many lines are still short
function PostPanel:ShoppingSummary(lines)
    local short = 0
    for _, line in ipairs(lines) do
        if (line.shortfall or 0) > 0 then short = short + 1 end
    end

    if short == 0 then
        return L["You have everything the queue needs."], 0
    end

    -- From the lines in hand. Asked for on its own, the total built the whole
    -- list again on every one-second tick, which the cache above is there
    -- to stop.
    local cost = ns.Queue:GetShoppingTotal(lines)
    local about = Util.FormatMoney(cost or 0, { short = true })
    return short == 1 and L.Format("%d material to buy, about %s", short, about)
        or L.Format("%d materials to buy, about %s", short, about), short
end

function PostPanel:RefreshShopping()
    self.list:Hide()
    self.shoppingList:Show()

    local data, lines, crates = self:BuyData()
    local text, short = self:ShoppingSummary(lines)
    -- Only crates, every one ready: the group says so, the line stays empty.
    if short == 0 and crates > 0 then text = "" end

    self.title:SetText(self:IsCollapsed() and short > 0
        and L.Format("Shopping list (%d)", short) or L["Shopping list"])

    self.shoppingList:SetData(data)
    self.empty:SetShown(#data == 0)

    if #data == 0 then
        self.empty:SetText(ns.Queue:Count() == 0
            and L["Nothing queued.\n\nQueue crafts and the materials they need show up here."]
            or L["You already have everything the queue needs."])
        self:SetSummary("")
        return
    end

    self:SetSummary(text)
end

--- The summary line under the tabs. Never shorter than the tick boxes at
--- its right (a player's report, 2026-10-22): with no words in it the line
--- under it rose through Overcutting and Hide losses.
function PostPanel:SetSummary(text)
    local summary = self.summary
    if not summary then return end
    if self.view == "sell" and self.sellLay then self:PlaceSellSummary(text) end
    summary:SetText(text or "")
    if not summary.SetHeight then return end
    local least
    if self.view == "sell" and self.summaryLeast then
        -- On Sell, a line of the switch row (PostPanel:LaySellRow).
        least = self.summaryLeast
    else
        local box = self.hideLosses
        least = (box and box.GetHeight and box:GetHeight()) or 0
        if not least or least <= 0 then least = PostPanel.SUMMARY_LEAST end
    end
    local tall = (text and text ~= "" and summary.GetStringHeight and summary:GetStringHeight()) or 0
    summary:SetHeight(math.max(least, tall or 0))
end

--- Back in place, and laid out against the main window, without rebuilding
--- the list: what the one-second ticker does when nothing on it changed.
function PostPanel:Place()
    self:Redock()
    if self.frame and self.frame:IsShown() then self:Reflow() end
end

--- How wide the drawer must be for its words to show whole beside their
--- buttons: the header's count and scan status beside the Sale Total and
--- Scan, Butler's wait strip while it shows, and the foot's List Next beside
--- the duration and the deposit total. Counts are measured at three digits
--- and the total at two of gold, so the drawer keeps its width as they move.
--- 0 when there is nothing to measure yet.
function PostPanel:NeedWidth()
    -- Worked out again only when something it measures changed: the Text
    -- Size, the tab, the wait strip, the header's buttons or the counter.
    local UI = ns.UI
    local bar = UI and UI.auctionBar
    local total = ns.SaleTotal
    local key = table.concat({
        tostring(Theme.sizes.small), tostring(self.view == "sell"), tostring(self.waitShown and true or false),
        tostring(bar and (bar.buttonsWidth or -1) or "none"), tostring(self.listAll ~= nil),
        tostring(total and total.Showing and total:Showing() and (total.counterWidth or 0) or "off"),
    }, ":")
    if self.needKey == key then return self.needWidth end

    local need = 0
    if UI and type(UI.AuctionBarNeed) == "function" then
        local ok, bar = pcall(UI.AuctionBarNeed, UI, { L.Format("Ready to Sell: %d", 999) })
        if ok and type(bar) == "number" and bar > 0 then need = math.max(need, bar + 2 * EDGE_PAD) end
    end

    -- "Waiting: 8", Show Waiting and Sell All Waiting on one line.
    if self.waitShown and self.showWaitingBox and self.sellWaitingButton then
        local count = WordWidth("small", L.Format("Waiting: %d", 99)) or 0
        need = math.max(need, 14 + count + 8 + (self.showWaitingBox:GetWidth() or 0) + 10
            + (self.sellWaitingButton:GetWidth() or 0) + 14)
    end

    -- The foot on Sell: the duration, the deposit total over two lines at
    -- most, and List Next.
    if self.view == "sell" and self.duration and self.listAll then
        local note = math.max(WordWidth("tiny", L["Deposit Total:"]) or 0,
            WordWidth("tiny", Util.FormatMoney(999999, { short = true })) or 0) + 4
        local list = math.max(PostPanel.ListNextWidth(L.Format("List Next (%d left)", 999)),
            PostPanel.ListNextWidth(L.Format("Check Prices (%d to list)", 999)))
        need = math.max(need, (EDGE_PAD + 8) + (self.duration:GetWidth() or 0) + 8 + note + 8
            + list + (EDGE_PAD + 6))
    end
    self.needKey, self.needWidth = key, math.ceil(need)
    return self.needWidth
end

--- The drawer's width: wider on the Snipe tab by its rows' x (2026-12-08),
--- so item names keep their room, and wider when its words need it
--- (PostPanel:NeedWidth). Inside the one window it fills its place.
function PostPanel:Width()
    local width = math.max(PANEL_WIDTH, self.frame and self:NeedWidth() or 0)
    local Snipe = ns.SnipeView
    if self.view == "snipe" and Snipe and Snipe.parts and not Snipe.broken then
        return width + (tonumber(Snipe.EXTRA_WIDTH) or 0)
    end
    return width
end

--- Make the Snipe tab's pieces, the first time it is picked: the tab starts
--- switched off, and every first open of the auction house made them.
function PostPanel:BuildSnipe()
    local Snipe, spot = ns.SnipeView, self.snipeSpot
    if not (Snipe and spot) then return end
    self.snipeSpot = nil
    -- A fault in the Snipe tab never stops the rest of the drawer: its
    -- pieces are put away and the other tabs go on as usual.
    local ok, err = pcall(Snipe.Build, Snipe, unpack(spot))
    if ok then return end
    for _, part in ipairs({ Snipe.strip, Snipe.head, Snipe.cols, Snipe.list, Snipe.go, Snipe.buy, Snipe.note, Snipe.empty }) do
        if part and part.Hide then part:Hide() end
    end
    Snipe.parts, Snipe.broken = nil, true
    if ns.Debug then pcall(ns.Debug, "Snipe tab: " .. tostring(err)) end
end

function PostPanel:FitWidth()
    local frame = self.frame
    if not frame or self.inOne or self.fittingWidth then return end
    local width = self:Width()
    if frame.GetWidth and math.abs((frame:GetWidth() or 0) - width) < 0.5 then return end
    self.fittingWidth = true
    frame:SetWidth(width)
    if self.header and self.header.SetWidth then self.header:SetWidth(width - 2 * EDGE_PAD) end
    if self.switch and self.switch.SetRoom then self.switch:SetRoom(width - 28) end
    if self.empty and self.empty.SetWidth then self.empty:SetWidth(width - 40) end
    -- The header's words, the Sell line and the rows take the new room.
    if ns.UI and ns.UI.FitAuctionText then pcall(ns.UI.FitAuctionText, ns.UI) end
    if self.view == "sell" then self:LaySellRow(self.hiddenCount) end
    self.fittingWidth = nil
    if self.list and self.list.Refresh and self.list:IsShown() then self.list:Refresh() end
end

-- The Sell line's switches and Hidden button, SELL_LINE apart (LayMetrics),
-- and the summary's least room beside the last of them before it takes a
-- line of its own.
local SELL_GAP = 10
local SUMMARY_ROOM = 140

--- Lay the Sell tab's switches and Hidden button from the right, starting
--- a new line under the first when the next one would pass the left edge
--- (a player's report, 2026-12-09: on its own the drawer is too narrow for
--- all four, and Hidden sat outside the window). The summary sits beside
--- the last line, in its middle, when there is room for its words, else on
--- a line under it; Butler's wait strip and the list come under that. Only
--- laid again when the room or the Hidden button's width changes.
function PostPanel:LaySellRow(hiddenCount)
    local frame = self.frame
    if not frame or not self.hideLosses or not self.summary then return end
    local width = self.inOne and frame.GetWidth and frame:GetWidth() or self:Width()
    if not width or width < PANEL_WIDTH then width = PANEL_WIDTH end
    local room = width - 28

    local parts = { self.hideLosses, self.overcutBox, self.craftedOnlyBox }
    if (hiddenCount or 0) > 0 and self.hiddenButton then parts[#parts + 1] = self.hiddenButton end
    local widths = {}
    for i, part in ipairs(parts) do widths[i] = math.ceil(part:GetWidth() or 0) end

    local key = "sell:" .. math.floor(room) .. ":" .. table.concat(widths, ",")
    if self.summaryBeside == key then return end
    self.summaryBeside = key

    -- The middle of the first line, under the tabs.
    local first = CONTENT_TOP - 28 - 3 - 9
    local line, used = 0, 0
    for i, part in ipairs(parts) do
        local need = widths[i] + (used > 0 and SELL_GAP or 0)
        if used > 0 and used + need > room then
            line, used = line + 1, 0
            need = widths[i]
        end
        part:ClearAllPoints()
        part:SetPoint("RIGHT", frame, "TOPRIGHT", -14 - used - (used > 0 and SELL_GAP or 0),
            first - line * SELL_LINE)
        used = used + need
    end

    self.sellLay = { top = first - line * SELL_LINE + SELL_LINE / 2, beside = room - used - 8, room = room }
    self.sellSummaryKey = nil
    self.summaryLeast = SELL_LINE
    if self.waitStrip then self.waitStrip:SetWidth(room) end
    self:SetSummary(self.summary:GetText())
end

--- The Sell tab's summary, as tall as a line with its words in the line's
--- middle: beside the last line's switches when its words fit there on one
--- line, else on the line under them, where it has the whole width. Set by
--- its top left corner and its width, so the game and the tests place it
--- alike.
function PostPanel:PlaceSellSummary(text)
    local lay, summary = self.sellLay, self.summary
    if not (lay and summary and self.frame) then return end
    local need = (text and text ~= "") and WordWidth("tiny", text) or 0
    local beside = lay.beside >= SUMMARY_ROOM and (need or 0) <= lay.beside
    local key = (beside and "beside" or "own") .. ":" .. lay.top .. ":" .. lay.beside
    if self.sellSummaryKey == key then return end
    self.sellSummaryKey = key
    summary:ClearAllPoints()
    summary:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 14, beside and lay.top or (lay.top - SELL_LINE))
    summary:SetWidth(beside and lay.beside or lay.room)
    if summary.SetJustifyV then summary:SetJustifyV("MIDDLE") end
    self.summaryOwnLine = not beside
end

--- Is the drawer up but see-through (Blackthornes UI's auction house covers
--- it by alpha), so nothing drawn on it can be seen?
function PostPanel:FadedOut()
    local ok, alpha = pcall(self.frame.GetAlpha, self.frame)
    return ok and alpha == 0 and self.watchesFade == true
end

--- Draw at once, from fresh lists, when a drawer left behind while faded is
--- given any alpha again. Only our own frame is watched.
function PostPanel:WatchFade(frame)
    if self.watchesFade or type(hooksecurefunc) ~= "function" then return end
    self.watchesFade = pcall(hooksecurefunc, frame, "SetAlpha", function(_, alpha)
        if not PostPanel.behind or (tonumber(alpha) or 0) <= 0 then return end
        PostPanel.behind = nil
        PostPanel.shoppingAt, PostPanel.crateAt = nil, nil
        PostPanel:Refresh()
    end)
end

function PostPanel:Refresh()
    -- Before the shown check: this is how a panel that stepped aside for the
    -- character window comes back.
    self:Redock()

    if not self.frame or not self.frame:IsShown() then return end

    -- Faded out by Blackthornes UI's auction house, and on Buy, which that
    -- reads nothing from: drawn when it comes back in sight (WatchFade).
    if self.view == "buy" and self:FadedOut() then
        self.behind = true
        return
    end
    self.behind = nil
    -- What this drawing is made from, taken before it reads any of it, so
    -- the next look can tell nothing moved since (UI:SellListLook).
    local UI = ns.UI
    self.readKey = UI and UI.SellListKey and UI.SellListKey() or nil

    -- The Sale Total counter sits in the header, left of Scan
    -- (UI/SaleTotal.lua), folded or not, while it is on.
    local banding = ns.SaleTotal ~= nil and ns.SaleTotal:SetShown(true) or false

    -- Cheap, and it catches the main window being dragged, which has no event.
    self:Reflow()

    if self.hideLosses then
        local showBox = self.view == "sell"
        self.hideLosses:SetShown(showBox)
        if self.overcutBox then
            self.overcutBox:SetShown(showBox)
            self.overcutBox:SetChecked(ns.Config:Get("overcutting") == true)
            -- Greyed while List At is Average Price (2026-11-29).
            local average = ns.Config:Get("listAt") == "average"
            self.overcutBox:SetAlpha(average and 0.4 or 1)
            self.overcutBox:EnableMouse(not average)
        end
        if self.craftedOnlyBox then
            self.craftedOnlyBox:SetShown(showBox)
            self.craftedOnlyBox:SetChecked(self:CraftedOnly())
        end
        -- Hidden: the items the player hid, on Sell while there are any.
        local hiddenCount = 0
        self.hiddenCount = 0
        if self.hiddenButton then
            hiddenCount = showBox and ns.Posting and ns.Posting.GetIgnored and #ns.Posting:GetIgnored() or 0
            if hiddenCount > 0 then
                self.hiddenButton:SetText(L.Format("Hidden (%d)", hiddenCount))
                local width = Theme.TextWidth(self.hiddenButton.label)
                self.hiddenButton:SetWidth(math.max(70, math.ceil((width or 60) + 16)))
            end
            self.hiddenButton:SetShown(hiddenCount > 0)
            self.hiddenCount = hiddenCount
        end
        if ns.HiddenItemsWindow and ns.HiddenItemsWindow.Refresh then ns.HiddenItemsWindow:Refresh() end
        -- What sits at the summary line's right end: the switches on Sell
        -- (PostPanel:LaySellRow), Paste a list on Lists, nothing on Buy,
        -- where the summary has the whole width rather than wrapping beside
        -- an empty space.
        if showBox then
            self:LaySellRow(hiddenCount)
        else
            local beside = self.view == "lists" and "paste" or "none"
            if self.summaryBeside ~= beside and self.summary and self.frame then
                local View = ns.ShoppingListsView
                self.summary:ClearAllPoints()
                if self.summary.SetJustifyV then self.summary:SetJustifyV("TOP") end
                self.summary:SetPoint("TOPLEFT", self.switch, "BOTTOMLEFT", 0, -6)
                if beside == "paste" and View and View.paste then
                    self.summary:SetPoint("RIGHT", View.paste, "LEFT", -8, 0)
                else
                    self.summary:SetPoint("RIGHT", self.frame, "RIGHT", -14, 0)
                end
                self.summaryBeside = beside
            end
        end
    end

    if self.duration then
        local selling = self.view == "sell"
        self.duration:SetShown(selling)
        if selling then self.duration:SetValue(ns.Config:Get("postDuration") or 2) end
        -- On Buy the box is gone, so the note starts at the edge.
        if self.footNote and self.noteBeside ~= selling then
            self.footNote:ClearAllPoints()
            if selling then
                self.footNote:SetPoint("LEFT", self.duration, "RIGHT", 8, 0)
            else
                self.footNote:SetPoint("LEFT", self.frame, "BOTTOMLEFT", EDGE_PAD + 8, EDGE_PAD + FOOT_HEIGHT / 2)
            end
            self.footNote:SetPoint("RIGHT", (selling or not self.searchAll) and self.listAll or self.searchAll, "LEFT", -8, 0)
            self.noteBeside = selling
        end
    end

    if self.searchAll then self.searchAll:SetShown(self.view == "buy") end
    if self.view ~= "sell" then self:UpdateWaitStrip() end
    if self.view ~= "sell" and self.priceHistory then self.priceHistory:Hide() end

    self:UpdateAuctionsTab()
    -- Before the tabs are laid out: one that fails to build loses its tab.
    if self.view == "snipe" and PostPanel.ShowsSnipe() then self:BuildSnipe() end
    if self:LayTabs() and ((self.view == "favors" and not PostPanel.ShowsFavors())
        or (self.view == "snipe" and not PostPanel.ShowsSnipe())) then
        self.view = "sell"
        if self.switch then self.switch:Select(self.view, true) end
        -- The Snipe view's wheel switch no longer applies.
        if ns.AuctionWheel then ns.AuctionWheel:Update() end
    end
    local View = ns.ShoppingListsView
    if self.view == "lists" then self:TakeLists() end
    -- The Lists window may hold them while this drawer shows another tab.
    if View and View.list and View:HeldBy(self.frame) then View:SetShown(self.view == "lists") end
    local Auctions = ns.AuctionsView
    if Auctions and Auctions.list then Auctions:SetShown(self.view == "auctions") end
    self:FitWidth()
    local Snipe = ns.SnipeView
    if Snipe and Snipe.parts and (Snipe.shown or false) ~= (self.view == "snipe") then
        Snipe:SetShown(self.view == "snipe")
    end
    local Favors = ns.FavorsView
    if Favors and Favors.list and (Favors.shown or false) ~= (self.view == "favors") then
        Favors:SetShown(self.view == "favors")
    end
    if self.footNote then
        self.footNote:SetShown(self.view ~= "lists" and self.view ~= "auctions" and self.view ~= "favors" and self.view ~= "snipe")
    end

    if self.view == "snipe" then
        if self.listAll then self.listAll:Hide() end
        if self.queueAll then self.queueAll:Hide() end
        self.list:Hide()
        self.shoppingList:Hide()
        self.empty:Hide()
        if Snipe then
            Snipe:Refresh()
            self:SetSummary(Snipe:Summary())
            self:SetTitle(Snipe:Title())
        end
        return
    end

    if self.view == "favors" then
        if self.listAll then self.listAll:Hide() end
        if self.queueAll then self.queueAll:Hide() end
        self.list:Hide()
        self.shoppingList:Hide()
        self.empty:Hide()
        if Favors then
            Favors:Refresh()
            self:SetSummary(Favors:Summary())
            self:SetTitle(Favors:Title())
        end
        return
    end

    if self.view == "auctions" then
        if self.listAll then self.listAll:Hide() end
        if self.queueAll then self.queueAll:Hide() end
        self.list:Hide()
        self.shoppingList:Hide()
        self.empty:Hide()
        if Auctions then
            Auctions:Refresh()
            self:SetSummary(Auctions:Summary())
            self:SetTitle(Auctions:Title())
        end
        return
    end

    if self.view == "lists" then
        if self.listAll then self.listAll:Hide() end
        if self.queueAll then self.queueAll:Hide() end
        self.list:Hide()
        self.shoppingList:Hide()
        self.empty:Hide()
        self:SetTitle(L["Shopping lists"])
        if View then
            self:SetSummary(View:Summary())
            View:Refresh()
        end
        return
    end

    if self.view == "buy" then
        if self.listAll then self.listAll:Hide() end
        if self.queueAll then self.queueAll:Hide() end
        if self.footNote then self.footNote:SetText(L["Click a row to search the auction house for it."]) end
        self:RefreshShopping()
        self:UpdateSearchAll()
        return
    end

    self.shoppingList:Hide()
    self.list:Show()
    if self.listAll then self.listAll:Show() end
    -- What List Next does sits on its hover, not in the foot.
    if self.footNote then self.footNote:SetText("") end
    if self.listAll then self.listAll.tooltipText = L["Lists at your price or the market's."] end

    if TypingInList(self.list) then return end

    local lines, hidden, toVendor = self:ShownLines()
    self:UpdateWaitStrip()
    self.shownLines = lines
    -- The picked row sold, was listed or left the list: let it go.
    if self.picked then
        local still = false
        for _, line in ipairs(lines) do
            if line.itemID == self.picked then still = true break end
        end
        if not still then self.picked, self.pickedLink = nil, nil end
    end
    if self.priceHistory then
        self.priceHistory:SetShown(self.picked ~= nil and ns.PricesUI ~= nil and ns.PricesUI.ShowItem ~= nil)
    end
    self:UpdateListAll(lines)
    self:UpdateQueueAll(lines)

    self.list:SetData(lines)
    self.empty:SetShown(#lines == 0)

    if #lines == 0 then
        self.empty:SetText(hidden == 0 and toVendor > 0
            and (toVendor == 1
                and L.Format("A vendor pays more for everything here (%d item).\n\nSell it at a vendor.", toVendor)
                or L.Format("A vendor pays more for everything here (%d items).\n\nSell them at a vendor.", toVendor))
            or hidden > 0
            and (hidden == 1
                and L.Format("Everything here would sell at a loss (%d item).\n\nUntick Hide losses to see them.", hidden)
                or L.Format("Everything here would sell at a loss (%d items).\n\nUntick Hide losses to see them.", hidden))
            or L["Nothing in your bags with a known price.\n\nScan the auction house to find out what things sell for."])
        self:SetSummary("")
        self:SetTitle(L["Ready to Sell"])
        if banding then ns.SaleTotal:Update(lines, 0) end
        return
    end

    local total, losses, keptBack, notNow = 0, 0, 0, 0
    for _, line in ipairs(lines) do
        if line.noted then
            notNow = notNow + 1
        elseif line.held then
            keptBack = keptBack + 1
        else
            total = total + (line.postTotal or 0)
            if line.atALoss then losses = losses + 1 end
        end
    end

    -- Rows with a note stay on the list to see, but are not counted as
    -- ready to sell.
    local selling = #lines - notNow

    -- What it would all fetch, in gold beside the title, so it is still
    -- there to see with the drawer folded away; folded, the count too.
    -- "Ready to Sell: 12" with the worth beside it, the one number that
    -- leads. With the Sale Total counter on, the header has the worth.
    local worth = ("|c%s%s|r"):format(ns.COLORS.text or "ffffffff",
        Util.FormatMoney(total, { short = true }))
    local count = L.Format("Ready to Sell: %d", selling)
    if banding then
        self:SetTitle(count)
    else
        self:SetTitle(count .. "   " .. worth, count)
    end
    if banding then ns.SaleTotal:Update(lines, keptBack) end

    -- Label: Value pairs, each only when above 0.
    local accent = ns.COLORS.muted or ns.COLORS.accent
    local function Pair(label, value, key)
        return ("|c%s%s|r |c%s%d|r"):format(accent, label, ns.COLORS[key or "text"] or "ffffffff", value)
    end
    local bits = {}
    if hidden > 0 then
        bits[#bits + 1] = Pair(L["Hidden:"], hidden)
    elseif losses > 0 then
        bits[#bits + 1] = Pair(L["At a Loss:"], losses, "loss")
    end
    if keptBack > 0 then bits[#bits + 1] = Pair(L["Kept for Other Addons:"], keptBack) end
    if notNow > 0 then bits[#bits + 1] = Pair(L["Not for Now:"], notNow) end
    self:SetSummary(table.concat(bits, "   "))

    self:ShowDepositTotal(lines)
end

--- What listing every row that is ready to sell costs up front, or nil
--- when no deposit is known. Rows kept or not for now are left out, as in
--- the sale total.
function PostPanel.DepositTotal(lines)
    local sum, any = 0, false
    for _, line in ipairs(lines or {}) do
        if not line.noted and not line.held and type(line.deposit) == "number" then
            sum, any = sum + line.deposit, true
        end
    end
    return any and sum or nil
end

--- "Deposit Total:" in the foot, beside the length that sets it (a player
--- asked, 2026-12-05).
function PostPanel:ShowDepositTotal(lines)
    if not self.footNote then return end
    local total = PostPanel.DepositTotal(lines)
    self.footNote:SetText(total and PostPanel.DepositPair(total, L["Deposit Total:"]) or "")
end

--- The Favors switch shows only while a favor goal is set.
function PostPanel.ShowsFavors()
    local MerchantsFavor = ns.MerchantsFavor
    return MerchantsFavor ~= nil and ns.FavorsView ~= nil and MerchantsFavor.Goal() ~= nil
end

--- The Snipe switch shows only while its setting is ticked.
function PostPanel.ShowsSnipe()
    return ns.SnipeView ~= nil and not ns.SnipeView.broken and ns.Config:Get("snipeTab") == true
end

--- Lay the switch's tabs side by side, sharing the drawer's width, with
--- Favors only while a goal is set. Laid out again only when that changes.
-- @return true when the tabs moved
function PostPanel:LayTabs(force)
    local switch = self.switch
    if not (switch and switch.tabs) then return false end
    local withFavors = PostPanel.ShowsFavors()
    local withSnipe = PostPanel.ShowsSnipe()
    if not force and withFavors == self.tabsWithFavors and withSnipe == self.tabsWithSnipe then return false end
    self.tabsWithFavors = withFavors
    self.tabsWithSnipe = withSnipe

    switch:SetTabShown("favors", withFavors)
    switch:SetTabShown("snipe", withSnipe)
    if switch.selected then switch:Select(switch.selected, true) end
    return true
end

--- The Auctions switch says how many of yours are undercut, in red, so it
--- shows from Sell and Buy too. Set only when the count moves.
function PostPanel:UpdateAuctionsTab()
    local Auctions = ns.AuctionsView
    if not (self.switch and self.switch.tabs and Auctions and Auctions.UndercutCount) then return end
    local count = Auctions:UndercutCount()
    if count == self.undercutShown then return end
    self.undercutShown = count
    self.switch:SetTabText("auctions", count > 0
        and ("%s |c%s%d|r"):format(L["Auctions"], ns.COLORS.loss or "ffe5604f", count)
        or L["Auctions"])
end

--- The header's title, the first wording that fits beside the buttons.
function PostPanel:SetTitle(...)
    local title = self.title
    if not title then return end
    if Theme.FitText then Theme.FitText(title, { ... }) else title:SetText((...)) end
end

--- Put the current wait on every visible List button.
--
-- The bar's Post Crafted is not the only way to list something, and a row
-- button that did nothing for three seconds looked exactly as broken there as
-- it did on the bar. Every row shows the same number because the wait is the
-- auction house's, not the row's.
--
-- Labels only: called four times a second, so it must not rebuild the list or
-- touch anything that walks the bags.
function PostPanel:UpdateWaitLabels(seconds, reason)
    if not self.list or not self.list.rows then return end
    if not self.frame or not self.frame:IsShown() then return end

    self:LookAhead()

    local Apply = ns.UI and ns.UI.ApplyWaitLabel
    if not Apply then return end

    -- List all waits with the rest, back to its count once the wait is over.
    if self.listAll and self.listAll:IsShown() and (self.listAllCount or 0) > 0 then
        self:RefreshListAllLabel()
        Apply(self.listAll, self.listAllLabel or L["List Next"], seconds, reason)
        self:RefreshListAllTip()
    end

    for i = 1, #self.list.rows do
        local row = self.list.rows[i]

        -- A row with no price is disabled on its own account, and leaving it
        -- alone keeps that reason visible rather than replacing it with a
        -- countdown it is not really serving.
        if row and row.data and row.post and not row.post.disabled then
            -- Another copy of the item being confirmed does not wait for it.
            local pending = ns.Posting and ns.Posting.pending
            local label = PostLabel(row.data)
            local state = ns.Posting.RowState and ns.Posting:RowState(row.data.itemID)
            if state == "listing" or state == "listed" or state == "checking" then
                -- What the row is doing, not a wait.
                Apply(row.post, label)
            elseif pending and pending.itemID == row.data.itemID then
                Apply(row.post, label, ns.Posting:SecondsUntilPostable(row.data.itemID))
            else
                Apply(row.post, label, seconds, reason)
            end
        end
    end
end

function PostPanel:Hide()
    -- The auction house closed: nothing should bring the panel back now.
    self:OutOfOne()
    self.attached = false
    self.closedThisVisit = false
    self.dockedTo, self.dockedLeft = nil, nil
    -- The next visit starts with the list sorted by worth again.
    self.shownLines, self.orderHeld, self.readLines = nil, nil, nil

    if self.frame then self.frame:Hide() end

    -- A price being set for a listing goes with it: nothing can be listed
    -- away from the auction house.
    if ns.PriceEditor and ns.PriceEditor.IsShown and ns.PriceEditor:IsShown() then ns.PriceEditor:Hide() end
end

function PostPanel:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

--- The Lists tab takes the list pieces back from the Lists window
--- (UI/ShoppingListsView.lua's View:OpenWindow), which closes.
function PostPanel:TakeLists()
    local View = ns.ShoppingListsView
    if not (View and View.list and self.listsSpot) or View:HeldBy(self.frame) then return end
    View:Place(unpack(self.listsSpot))
end
