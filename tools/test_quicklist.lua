-- Quick List on the Sell list (the owner said build it, 2026-11-29).
--
-- Asked after a player's report: posting should be easier and answer faster. The real Posting, CheckAhead and PostPanel
-- together, with rows made the way the drawer makes them.
--
-- What must hold:
--   1. With the Sell list showing, its prices are checked ahead: one quiet
--      search for the plain items, then one at a time for the rest, the top
--      row first. Nothing is said in chat and nothing is ever listed.
--   2. Nothing goes out while a scan runs, a listing is being confirmed, a
--      search someone waits on is out, right after a click, after a scan
--      that priced everything, or with the setting off.
--   3. A check redoes only its own row: the list is not built again.
--   4. A click steps in front of a check that is out.
--   5. The row's button reads Checking, Listing, then Listed, a checked
--      row says Price checked, and the chat lines stay.
--   6. A listing that did not go up says so on the row until the next click.
--   7. With "Ask Before Listing" on, a click on the row's List asks on the
--      row (List It, Skip, market and lowest), never in the box. List It
--      lists in that click, Skip passes it over. List Next lists as before,
--      and a listing under what it cost to make still asks in the box.
--   8. A scan marking thousands of prices does not redo rows one by one.
--   9. While a scan runs every row reads "wait", through any redraw, and a
--      row reused for another item never keeps the last one's wait.

local GLOBALS = { "CreateFrame", "C_Container", "ItemLocation", "GetTime", "time", "C_Timer",
    "C_AuctionHouse", "IsShiftKeyDown", "GameTooltip", "hooksecurefunc" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

local function Stub(fields)
    local frame = fields or {}
    return setmetatable(frame, { __index = function(self, key)
        if type(key) == "string" and key:match("^%u") then
            rawset(self, key, noop)
            return noop
        end
    end })
end

-- Something that shows or hides.
local function Shower(fields)
    local frame = Stub(fields)
    frame.shown = frame.shown ~= false
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetShown = function(self, on) self.shown = on and true or false end
    frame.IsShown = function(self) return self.shown end
    return frame
end

-- A label that keeps its words.
local function Label()
    local label = Shower()
    label.SetText = function(self, value) self.text = value end
    label.GetText = function(self) return self.text end
    label.GetWidth = function() return 200 end
    label.SetTextColor = function(self, colour) self.colour = colour end
    return label
end

local function Button(text, onClick)
    local button = Shower({ text = text, enabled = true, label = Label() })
    button.SetText = function(self, value) self.text = value end
    button.SetEnabledState = function(self, on)
        self.enabled = on and true or false
        self.disabled = not on
    end
    button.SetPoint = function(self, point, x) self.point, self.x = point, x end
    button.Click = function() onClick() end
    return button
end

local clock, wall = 1000, 100000
local lastScanStamp
CreateFrame = function() return Shower() end
GetTime = function() return clock end
time = function() return wall end
IsShiftKeyDown = function() return false end
GameTooltip = Stub()
C_Timer = {
    After = noop,
    NewTicker = function() return { Cancel = noop } end,
    NewTimer = function() return { Cancel = noop } end,
}

local POTION, OIL, RING = 929, 20748, 1500

local bags
local function FillBags()
    bags = { [0] = {
        { itemID = POTION, stackCount = 5 },
        { itemID = OIL, stackCount = 3 },
        { itemID = RING, stackCount = 1 },
    } }
end
FillBags()

C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local e = bags[bag] and bags[bag][slot]
        if e then return { itemID = e.itemID, stackCount = e.stackCount, isLocked = false } end
    end,
    GetContainerItemLink = function() return nil end,
}
ItemLocation = { CreateFromBagAndSlot = function() return { IsValid = function() return true end } end }

local popup
local said = {}
local ns = {}

ns.PostConfirm = {
    Show = function(_, ask)
        popup = { text = ask.text, data = ask.data }
        return true
    end,
    IsShown = function() return popup ~= nil end,
    Close = function() popup = nil end,
}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = function() return true end
ns.UnregisterEvent = function() return true end
ns.Print = function(text) said[#said + 1] = text end
ns.Warn = function(text) said[#said + 1] = "WARN " .. text end
ns.PrintRaw, ns.Debug = noop, noop

local settings
local function FreshSettings()
    settings = { postDuration = 2, verifyPriceBeforePosting = true, autoScan = false }
end
FreshSettings()
ns.db = {}
ns.Config = {
    Get = function(_, k) return settings[k] end,
    Set = function(_, k, v) settings[k] = v end,
    GetRealmKey = function() return "Realm-Alliance" end,
    GetCharacterKey = function() return "Player-1" end,
}

-- Searches for one item: kept, and answered by the test.
local searches, abandoned, recorded = {}, {}, {}
ns.Scanner = {
    isAuctionHouseOpen = true, isScanning = false,
    IsCommodity = function() return true end,
    ScanItem = function(_, itemID, cb, opts)
        searches[#searches + 1] = { itemID = itemID, cb = cb, opts = opts or {} }
        return true
    end,
    AbandonItemScan = function(_, cb) abandoned[#abandoned + 1] = cb; return true end,
    RecordPassive = function(_, itemID, _, _, _, rival)
        recorded[itemID] = rival
        return true
    end,
}

local MARKET = { [POTION] = 300, [OIL] = 1000, [RING] = 5000 }
ns.Prices = {
    GetValue = function(_, itemID, key)
        if key == "market" then return MARKET[itemID] end
        if key == "rival" then return recorded[itemID] end
    end,
    GetScanValue = function(_, itemID, key) if key == "market" then return MARKET[itemID] end end,
    Get = function() return {} end,
    IsCredible = function(price) return type(price) == "number" and price > 0 end,
    GetLastScan = function() return lastScanStamp end,
}
ns.Inventory = {
    GetCarriedBags = function() return { 0 } end,
    GetBagCount = function(_, itemID)
        for _, e in ipairs(bags[0]) do if e.itemID == itemID then return e.stackCount end end
        return 0
    end,
}
ns.Recipes = { GetAccountWide = function() return {} end }
ns.Queue = { GetReservedItems = function() return {} end }
local costs = {}
ns.Cost = { FindAnyRecipeForItem = function(_, itemID) return costs[itemID] and itemID or nil end }
ns.Profit = {
    ChoosePostPrice = function(_, itemID) return recorded[itemID] or MARKET[itemID], "undercut" end,
    Analyse = function(_, recipeID) return { costPerUnit = costs[recipeID] } end,
}

-- The queue: requests are kept, and sent when the test says.
local queued, busy, sends = {}, nil, 0
ns.AHQueue = {
    Yield = noop, NoteSend = noop, NoteListing = noop, MIN_SPACING = 1.2,
    PRIORITY = { urgent = 10, normal = 50, scan = 90 },
    SecondsUntilReady = function() return 0, nil end,
    WhyNotReady = function() return busy end,
    RecentSendCount = function() return sends end,
    Request = function(_, request) queued[#queued + 1] = request; return true end,
}
local function SendQueued()
    local list = queued
    queued = {}
    for _, request in ipairs(list) do request.send() end
end

local posted, keysSearched, browseRows = {}, nil, {}
C_AuctionHouse = {
    PostCommodity = function(_, _, quantity, price) posted[#posted + 1] = { quantity = quantity, price = price } end,
    MakeItemKey = function(itemID) return { itemID = itemID, itemSuffix = 0 } end,
    SearchForItemKeys = function(keys) keysSearched = keys end,
    SearchForFavorites = function() end,
    GetBrowseResults = function() return browseRows end,
}

-- As the game's: the hook runs after the call and changes nothing.
hooksecurefunc = function(owner, name, fn)
    local real = owner[name]
    owner[name] = function(...)
        real(...)
        fn(...)
    end
end

-- The wait label, as UI/Main.lua puts it on a button.
ns.UI = {
    RefreshActiveTab = noop, UpdatePostButton = noop,
    ApplyWaitLabel = function(button, name, seconds, reason)
        local waits = seconds and seconds > 0.05 or reason ~= nil
        button.waitingLabel, button.waitTip = waits, waits and reason or nil
        if seconds and seconds > 0.05 then button:SetText(("%ds"):format(math.ceil(seconds)))
        elseif reason then button:SetText("wait")
        else button:SetText(name) end
    end,
}

ns.Theme = {
    CreateLabel = function() return Label() end,
    Unpack = function(key) return key end,
    CreateItemIcon = function() return Stub() end,
    SetItemIcon = noop,
    TextWidth = function() return 60 end,
    Fill = noop, Border = noop,
}
ns.Widgets = {
    CreateButton = function(_, text, onClick) return Button(text, onClick) end,
    CreateNumberBox = function()
        local box = Shower()
        box.editBox = Stub()
        return box
    end,
    CreateCheckbox = function() return Stub() end,
    CreateDropdown = function() return Stub() end,
}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/CheckAhead.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Auctions.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)

local Posting, CheckAhead, PostPanel = ns.Posting, ns.CheckAhead, ns.PostPanel
Posting:OnEnable()
CheckAhead:OnEnable()

local passed, failed = 0, 0
local function check(label, got, want)
    if want == nil then want = true end
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function Said(fragment)
    for _, line in ipairs(said) do
        if line:find(fragment, 1, true) then return true end
    end
    return false
end

-- The Sell list as the drawer shows it: three rows, made by its own CreateRow.
local lines, rows
local listDraws, panelBuilds = 0, 0
local function Line(itemID, count, price, label, link)
    return { itemID = itemID, count = count, maxQuantity = count, postQuantity = count,
        unitPrice = price, postTotal = price * count, label = label, link = link }
end
local function RowFor(itemID)
    for _, row in ipairs(rows) do
        if row.data and row.data.itemID == itemID then return row end
    end
end

PostPanel.frame = Shower()
PostPanel.view = "sell"
PostPanel.inOne = true
-- The whole list built again (bags or prices moved): counted, and the rows
-- drawn from their lines as the list does.
PostPanel.Refresh = function()
    panelBuilds = panelBuilds + 1
    for _, row in ipairs(rows) do PostPanel._UpdateRow(row, row.data) end
end

local function Tick()
    PostPanel:UpdateWaitLabels(0, nil)
end

local function Reset()
    said, popup, searches, abandoned, posted, queued, recorded, costs = {}, nil, {}, {}, {}, {}, {}, {}
    keysSearched, browseRows, busy, sends = nil, {}, nil, 0
    FreshSettings()
    Posting.confirming, Posting.pending, Posting.others, Posting.requesting = nil, nil, nil, {}
    Posting:ForgetChecks()
    Posting.wholeScanAt = nil
    lastScanStamp = nil
    ns.Scanner.isAuctionHouseOpen, ns.Scanner.isScanning, ns.Scanner.pendingItem = true, false, nil
    FillBags()
    clock = clock + 1000

    lines = {
        Line(POTION, 5, 290, "Healing Potion"),
        Line(OIL, 3, 990, "Wizard Oil"),
        Line(RING, 1, 4900, "Lead Band of the Wolf", "|Hitem:1500::::::::18:1485:::1:585|h[Lead Band of the Wolf]|h"),
    }
    rows = {}
    for i, line in ipairs(lines) do
        local row = Shower({ data = line })
        PostPanel._CreateRow(row)
        rows[i] = row
    end
    PostPanel.list = { rows = rows, Refresh = function() listDraws = listDraws + 1 end }
    PostPanel.shownLines = lines
    for _, row in ipairs(rows) do PostPanel._UpdateRow(row, row.data) end
    listDraws, panelBuilds = 0, 0
end

--------------------------------------------------------------------------------
print("")
print("the Sell list opens: prices are checked ahead")

Reset()
check("a row not checked yet reads Check Price", RowFor(POTION).post.text, "Check Price")
check("and has no note", RowFor(POTION).note.shown, false)
Tick()
check("one search is queued for the plain items", #queued, 1)
check("behind anything the player waits on", queued[1] and queued[1].priority, 50)
check("nothing is said in chat", #said, 0)
SendQueued()
check("it asks about both plain items", keysSearched and #keysSearched, 2)

browseRows = {
    { itemKey = { itemID = POTION, itemSuffix = 0 }, minPrice = 280, totalQuantity = 40 },
    { itemKey = { itemID = OIL, itemSuffix = 0 }, minPrice = 950, totalQuantity = 12 },
}
Posting:OnCheckResults()
check("the answer makes the potion checked", Posting:IsFresh(POTION), true)
check("and the oil", Posting:IsFresh(OIL), true)
check("still nothing in chat", #said, 0)
check("its row reads List", RowFor(POTION).post.text, "List")
check("and says Price checked", RowFor(POTION).note.shown and RowFor(POTION).note.text, "Price checked")
check("in green", RowFor(POTION).note.colour, "profit")

print("")
print("then one at a time for what that search left out")

clock = clock + 1
Tick()
check("not while that answer may still be coming", #searches, 0)
clock = clock + 3
local buildsBefore = panelBuilds
Tick()
check("the ring is searched for by itself", searches[1] and searches[1].itemID, RING)
check("quietly", searches[1] and searches[1].opts.quiet, true)
check("behind the player's own requests", searches[1] and searches[1].opts.priority, 50)
check("its row reads Checking", RowFor(RING).post.text, "Checking")
check("the list was not built again", panelBuilds, buildsBefore)
check("and its rows were not laid out again", listDraws, 0)
Tick()
check("one search at a time", #searches, 1)

-- The scanner marks the price checked, then answers.
Posting:NoteChecked(RING)
searches[1].cb(RING, 5000, 4900, 1, true, {}, "fresh")
check("answered, the row reads List", RowFor(RING).post.text, "List")
check("and says Price checked", RowFor(RING).note.shown and RowFor(RING).note.text, "Price checked")
check("the list was still not built again", panelBuilds, buildsBefore)
clock = clock + 5
Tick()
check("nothing is left to check", #searches, 1)
check("and nothing was ever listed", #posted, 0)
check("or asked", popup == nil, true)

--------------------------------------------------------------------------------
print("")
print("it keeps out of the way")

local function Quiet(label, setup)
    Reset()
    setup()
    Tick()
    clock = clock + 10
    Tick()
    check(label, #queued + #searches, 0)
end
Quiet("nothing while a scan runs", function() ns.Scanner.isScanning = true end)
Quiet("nothing while a search someone waits on is out", function() ns.Scanner.pendingItem = { itemID = OIL } end)
Quiet("nothing while a listing is being confirmed", function() Posting.pending = { itemID = OIL, startedAt = clock } end)
Quiet("nothing after a scan priced everything", function() lastScanStamp = wall - 60 end)
Quiet("nothing with the setting unticked", function() settings.checkPricesAhead = false end)
Quiet("nothing with Check Price First unticked", function() settings.verifyPriceBeforePosting = false end)
Quiet("nothing while the auction house is busy", function() busy = "spacing out requests" end)
Quiet("nothing when our own sends would crowd the player's", function() sends = 4 end)
Quiet("nothing on another tab of the drawer", function() PostPanel.view = "buy" end)
PostPanel.view = "sell"

Reset()
settings.autoScan = nil
Tick()
check("with Auto Scan on, the auction house's own scan goes first", #queued, 0)
clock = clock + 5
Tick()
check("and none came, so the prices are checked", #queued, 1)

Reset()
CheckAhead:StandAside()
Tick()
check("right after a click, nothing goes out", #queued, 0)
clock = clock + 4
Tick()
check("a moment later it carries on", #queued, 1)

print("")
print("a search that never answers")

Reset()
lines = { lines[3] }
rows = { rows[3] }
PostPanel.list.rows, PostPanel.shownLines = rows, lines
Tick()
check("the ring is asked about", #searches, 1)
clock = clock + 13
Tick()
check("it is let go", CheckAhead:IsChecking(RING), false)
check("its row stops reading Checking", RowFor(RING).post.text, "Check Price")
clock = clock + 30
Tick()
check("and it is not asked about again straight away", #searches, 1)

--------------------------------------------------------------------------------
print("")
print("a click steps in front of a check that is out")

Reset()
lines = { lines[3] }
rows = { rows[3] }
PostPanel.list.rows, PostPanel.shownLines = rows, lines
Tick()
local ahead = searches[1]
check("the ring is being checked ahead", CheckAhead:IsChecking(RING), true)
RowFor(RING).post:Click()
check("the check ahead is let go", abandoned[1] == ahead.cb, true)
check("the click's own search goes out", #searches, 2)
check("the row reads Checking", RowFor(RING).post.text, "Checking")
check("chat says so, as before", Said("checking the current price of"), true)
recorded[RING] = 4900
searches[2].cb(RING, 5000, 4900, 1, true, {}, "fresh")
check("answered, chat says to click again", Said("Click again to list it."), true)
check("the row reads List", RowFor(RING).post.text, "List")
check("and says Price checked", RowFor(RING).note.text, "Price checked")
check("nothing listed yet", #posted, 0)

print("")
print("one click lists a checked row, and the row says so")

RowFor(RING).post:Click()
check("it lists on that click", #posted, 1)
check("at the checked price", posted[1] and posted[1].price, 4900)
check("the button reads Listing at once", RowFor(RING).post.text, "Listing")
check("chat still says it is listing", Said("listing 1x"), true)
Tick()
check("the label ticker keeps Listing", RowFor(RING).post.text, "Listing")
local listing = Posting.pending
Posting:ResolvePending(1, true, listing)
check("once it is up the button reads Listed", RowFor(RING).post.text, "Listed")
check("chat still says listed", Said("listed "), true)
clock = clock + 4
Tick()
check("a few seconds on it reads List again", RowFor(RING).post.text, "List")

--------------------------------------------------------------------------------
print("")
print("a listing that did not go up")

Reset()
recorded[POTION] = 290
Posting:NoteChecked(POTION)
RowFor(POTION).post:Click()
check("it was sent", #posted, 1)
listDraws = 0
Posting:ResolvePending(0, false, Posting.pending)
local note = RowFor(POTION).note
check("the row says so", note.shown and note.text, "Did not go up. Click List to try again.")
check("in the warning colour", note.colour, "warn")
check("the rows are laid out again for the taller row", listDraws, 1)
check("the row grows to hold the line", (rawget(RowFor(POTION).name, "rowNeed") or 0) > 28, true)
check("the button is List again", RowFor(POTION).post.text, "List")
check("chat still says it too", Said("did not appear in your auctions"), true)
check("the other rows say nothing of it", RowFor(OIL).note.text ~= note.text, true)
RowFor(POTION).post:Click()
check("the next click tries again", #posted, 2)
check("and the note is gone", RowFor(POTION).note.text ~= "Did not go up. Click List to try again.", true)

--------------------------------------------------------------------------------
print("")
print("Ask Before Listing asks on the row")

Reset()
settings.askBeforeListing = true
recorded[POTION] = 290
Posting:NoteChecked(POTION)
local row = RowFor(POTION)
row.post:Click()
check("the click lists nothing", #posted, 0)
check("no box in the middle of the screen", popup == nil, true)
check("the button reads List It", row.post.text, "List It")
check("Skip shows beside it", row.skip.shown, true)
check("where the x was", row.ignore.shown, false)
check("and the amount box", row.quantity.shown, false)
check("the row gives the market and lowest prices",
    row.note.shown and row.note.text:find("Market 3s 00c. Lowest 2s 90c.", 1, true) ~= nil, true)
check("the other rows are as they were", RowFor(OIL).skip.shown, false)
Tick()
check("the label ticker keeps List It", row.post.text, "List It")

row.post:Click()
check("List It lists in that click", #posted, 1)
check("at the price asked about", posted[1] and posted[1].price, 290)
check("Skip is gone", row.skip.shown, false)
check("the x is back", row.ignore.shown, true)
check("the button reads Listing", row.post.text, "Listing")

Reset()
settings.askBeforeListing = true
recorded[OIL] = 950
Posting:NoteChecked(OIL)
row = RowFor(OIL)
row.post:Click()
check("asked again on another row", row.post.text, "List It")
row.skip:Click()
check("Skip lists nothing", #posted, 0)
check("says skipped", Said("skipped."), true)
check("passes it over for List Next", Posting:IsPassedOver(OIL), true)
check("and the row is as it was", row.post.text == "List" and row.skip.shown == false and row.quantity.shown, true)

Reset()
settings.askBeforeListing = true
row = RowFor(POTION)
row.post:Click()
check("not checked yet: the click searches first", #searches, 1)
check("the button reads Checking", row.post.text, "Checking")
recorded[POTION] = 290
searches[1].cb(POTION, 300, 290, 5, true, {}, "fresh")
check("then asks on the row", row.post.text, "List It")
check("not in the box", popup == nil, true)
Posting:EndAsking()

Reset()
settings.askBeforeListing = true
recorded[POTION] = 290
Posting:NoteChecked(POTION)
Posting:Request(POTION, 5, 290)
check("List Next lists a checked price on the click, as before", #posted, 1)

Reset()
settings.askBeforeListing = true
settings.allowPostingAtALoss = true
costs[POTION] = 500
recorded[POTION] = 290
Posting:NoteChecked(POTION)
RowFor(POTION).post:Click()
if searches[1] then searches[1].cb(POTION, 300, 290, 5, true, {}, "recent") end
check("under what it cost to make still asks in the box", popup ~= nil, true)
check("with its warning", popup and popup.text:find("cost to make", 1, true) ~= nil, true)
check("and not on the row", RowFor(POTION).post.text ~= "List It", true)
popup = nil

Reset()
settings.askBeforeListing = true
recorded[POTION] = 290
Posting:NoteChecked(POTION)
RowFor(POTION).post:Click()
check("asked", RowFor(POTION).post.text, "List It")
recorded[POTION] = 250
Posting:NoteChecked(POTION)
check("a newer price check takes the old question down", RowFor(POTION).post.text, "List")
check("and nothing was listed", #posted, 0)

Reset()
settings.askBeforeListing = true
recorded[POTION] = 290
Posting:NoteChecked(POTION)
RowFor(POTION).post:Click()
ns.Scanner.isAuctionHouseOpen = false
Posting:ForgetChecks()
check("leaving the auction house takes the question down", Posting:AskingFor(POTION) == nil, true)

--------------------------------------------------------------------------------
print("")
print("a scan marks thousands of prices")

Reset()
local redone = 0
local realRedo = PostPanel.RedoRow
PostPanel.RedoRow = function(...) redone = redone + 1; return realRedo(...) end
local scanned = {}
for itemID = 1, 3000 do scanned[itemID] = 100 end
Posting:NoteScanned(scanned)
check("no row is redone for each of them", redone, 0)
check("and they count as checked", Posting:IsFresh(POTION), true)
Posting:NoteChecked(OIL)
check("one check redoes its row once", redone, 1)
PostPanel.RedoRow = realRedo

Reset()
settings.askBeforeListing = true
recorded[POTION] = 290
Posting:NoteChecked(POTION)
RowFor(POTION).post:Click()
check("asked", RowFor(POTION).post.text, "List It")
Posting:NoteScanned({ [OIL] = 100 })
check("a scan without the item leaves its question", Posting:AskingFor(POTION) ~= nil, true)
Posting:NoteScanned({ [POTION] = 290, [OIL] = 100 })
check("a scan of it takes the question down", Posting:AskingFor(POTION) == nil, true)

--------------------------------------------------------------------------------
print("")
print("a list's Search All keeps its results")

-- A player's report: Lists, Search All showed nothing on the Buy tab on the
-- first visit, until the auction house was closed and opened again. The
-- quiet search for the whole Sell list went out after the player's own and
-- took over the one set of results the game keeps.
local LIST = { { itemID = 2447, itemSuffix = 0 }, { itemID = 765, itemSuffix = 0 } }
local function PlayerSearches() C_AuctionHouse.SearchForItemKeys(LIST, {}) end
local function QueuedKey(key)
    for _, request in ipairs(queued) do if request.key == key then return request end end
end

Reset()
PlayerSearches()
Tick()
check("after the player's search, no search for the whole list", QueuedKey("price-check-all") == nil, true)
SendQueued()
check("the results stay the list's", keysSearched, LIST)

Reset()
Tick()
check("a search for the whole list waits in the queue", QueuedKey("price-check-all") ~= nil, true)
PlayerSearches()
SendQueued()
check("it does not go out after the player's", keysSearched, LIST)
check("and the rows do not wait on it", Posting:CheckPending(POTION), false)
clock = clock + 5
Tick()
check("they are checked one at a time instead", #searches, 1)

Reset()
check("the next visit checks the whole list again", (function()
    Tick()
    return QueuedKey("price-check-all") ~= nil
end)(), true)
SendQueued()
check("its own search is not taken for the player's", CheckAhead:PlayerSearched(), false)

--------------------------------------------------------------------------------
print("")
print("the Buy tab's favourites stay on show")

-- Found 2026-12-12: the Buy tab searches for the player's favourites by
-- itself as the auction house opens. A few seconds later the quiet search
-- for the whole Sell list took over the one set of results the game keeps,
-- and the favourites on show became the Sell list's items.
local function FavouritesShow() C_AuctionHouse.SearchForFavorites({}) end

Reset()
FavouritesShow()
Tick()
check("with favourites on show, no search for the whole list", QueuedKey("price-check-all") == nil, true)
clock = clock + 5
Tick()
check("the rows are checked one at a time instead", #searches, 1)

-- The game sends that search before the addon hears the auction house open.
Reset()
ns.Scanner.isAuctionHouseOpen = false
FavouritesShow()
ns.Scanner.isAuctionHouseOpen = true
Tick()
check("favourites sent as the auction house opens count too", QueuedKey("price-check-all") == nil, true)

Reset()
Tick()
check("a search for the whole list waits in the queue", QueuedKey("price-check-all") ~= nil, true)
FavouritesShow()
SendQueued()
check("it does not go out after the favourites", keysSearched == nil, true)
check("and the rows do not wait on it", Posting:CheckPending(POTION), false)

-- A search of ours the player asked for (List Next's check, a scan) has
-- already replaced the favourites: nothing is left to keep.
Reset()
FavouritesShow()
Posting.sendingCheckAll = true
C_AuctionHouse.SearchForItemKeys(LIST, {})
Posting.sendingCheckAll = nil
Tick()
check("once another search has replaced them, the whole list is checked again",
    QueuedKey("price-check-all") ~= nil, true)

Reset()
FavouritesShow()
Reset()
Tick()
check("the next visit without favourites checks the whole list", QueuedKey("price-check-all") ~= nil, true)

--------------------------------------------------------------------------------
print("")
print("a scan runs: the rows read wait and stay that way")

-- As UI:UpdateWaitLabels calls it, four times a second.
local function WaitTick() PostPanel:UpdateWaitLabels(Posting:SecondsUntilPostable()) end

do
    Reset()
    lastScanStamp = wall - 60
    ns.Scanner.isScanning = true
    -- Butler says wait on the ring, so its own words are Sell Anyway.
    lines[3].butlerWait = { short = "Better price soon" }

    -- Every word put on a row's button from here on.
    local shown = {}
    for _, row in ipairs(rows) do
        local set = row.post.SetText
        row.post.SetText = function(self, value) shown[value] = true; set(self, value) end
    end
    local function Only(want)
        for word in pairs(shown) do if word ~= want then return word end end
        return want
    end

    WaitTick()
    for _ = 1, 5 do
        PostPanel:Refresh()
        WaitTick()
    end
    check("the list drawn again five times shows only wait", Only("wait"), "wait")
    PostPanel:RedoRow(POTION)
    check("so does one row drawn again", Only("wait"), "wait")
    check("the hover says what it waits for", rows[1].post.waitTip, "waiting for the scan to finish")

    -- Shift held on a row that is held back, then let go.
    lines[1].held = "Kept for the queue"
    IsShiftKeyDown = function() return true end
    PostPanel:ShowShift(rows[1], true)
    IsShiftKeyDown = function() return false end
    PostPanel:ShowShift(rows[1], false)
    lines[1].held = nil
    check("and Shift held on a row", Only("wait"), "wait")

    -- Rows are reused as the list scrolls and sorts.
    local unpriced = Line(OIL, 3, 0, "Wizard Oil")
    unpriced.unitPrice, unpriced.postTotal = nil, nil
    rows[1].data = unpriced
    PostPanel._UpdateRow(rows[1], rows[1].data)
    check("a row reused for an item with no price drops the wait", rows[1].post.text ~= "wait", true)
    check("and its hover's reason", rows[1].post.waitTip == nil, true)
    WaitTick()
    check("and keeps its own words after the next look", rows[1].post.text ~= "wait", true)

    rows[1].data = lines[1]
    PostPanel._UpdateRow(rows[1], lines[1])
    check("reused for one with a price, it waits at once", rows[1].post.text, "wait")

    rows[1].data = lines[2]
    Posting.requesting = { [OIL] = 1 }
    PostPanel._UpdateRow(rows[1], lines[2])
    check("reused for one being checked, it reads Checking", rows[1].post.text, "Checking")
    Posting.requesting = {}
    rows[1].data = lines[1]

    ns.Scanner.isScanning = false
    PostPanel:Refresh()
    check("the scan over, the row reads List", rows[1].post.text, "List")
    check("and Butler's row Sell Anyway", rows[3].post.text, "Sell Anyway")
    check("with no wait left on the hover", rows[3].post.waitTip == nil, true)
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(("%d passed, %d failed"):format(passed, failed))
assert(failed == 0, "quick list checks failed")
