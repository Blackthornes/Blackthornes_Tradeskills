-- A random suffix item is priced by its own suffix (a player's report,
-- 2026-10-02): "Lead Band of the Wolf" in the bags, Wolf listings at 40s,
-- and the Post tab asked 80s. The check searched by item ID alone, which
-- names no suffix, so the Wolf listings never came back.
--
-- What must hold:
--   1. The suffix is read from an item link, negative ones included.
--   2. A price check for a suffix item searches the key the auction house
--      gives that copy; an item with no suffix searches as before.
--   3. One suffix's search is never served as another's recent check.

Suite.Keep({ "time", "GetTime", "Enum", "UnitName", "GetRealmName", "C_Timer",
    "C_AuctionHouse", "C_Container", "ItemLocation" })

local check = Suite.Check

print("\nreading the suffix from a link")

do
    local util = {}
    util.NewModule = function(name) local m = {}; util[name] = m; return m end
    util.RegisterCommand, util.RegisterEvent = function() end, function() end
    assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", util)
    local LinkSuffix = util.Util.LinkSuffix

    check("of the Wolf", LinkSuffix("|cff1eff00|Hitem:1076::::::612:1:60|h[Lead Band of the Wolf]|h|r") == 612)
    check("a negative suffix", LinkSuffix("|Hitem:1001::::::-12:1:60|h[x]|h") == -12)
    check("no suffix", LinkSuffix("|Hitem:2589::::::::60|h[Linen Cloth]|h") == nil)
    check("a zero suffix is none", LinkSuffix("|Hitem:2589:0:0:0:0:0:0:0:60|h[x]|h") == nil)
    check("nothing at all", LinkSuffix(nil) == nil)
end

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

local LEAD_BAND, CLOTH, WOLF = 1076, 2589, 612
local LINKS = {
    [1] = "|cff1eff00|Hitem:1076::::::612:1:60|h[Lead Band of the Wolf]|h|r",
    [2] = "|cffffffff|Hitem:2589::::::::60|h[Linen Cloth]|h|r",
}
local SLOTS = { [1] = LEAD_BAND, [2] = CLOTH }

ns.Util = {
    Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
    Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
    Comma = tostring,
    FormatMoney = function(c) return tostring(c) end,
    FormatAge = function() return "" end,
    FormatAgeAgo = function() return "" end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
    GetMaxStackSize = function() return 20 end,
    GetVendorSellPrice = function() return nil end,
    UnitPriceFromStack = function(_, buyout, quantity) return math.floor(buyout / (quantity or 1)) end,
    HasFunction = function() return false end,
    ItemAuctionPrice = function(p) if p < 100 then return 100 end return math.floor(p / 100) * 100 end,
    IsItemAuctionPrice = function(p) return p >= 100 and p % 100 == 0 end,
    WhenAuctionReady = function(action) action() end,
    LinkSuffix = function(link)
        local suffix = link and tonumber(link:match("item:%d*:%d*:%d*:%d*:%d*:%d*:(%-?%d+)"))
        return suffix ~= 0 and suffix or nil
    end,
}

local priceTable = {}
ns.Config = {
    Get = function(_, key)
        if key == "undercutCopper" then return 1 end
        if key == "verifyPriceBeforePosting" then return true end
        return nil
    end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}
ns.db = {}
ns.Cost = { FindRecipeForItem = function() return nil end }
ns.Cost.FindAnyRecipeForItem = ns.Cost.FindRecipeForItem
ns.Auctions = { GetPostedCount = function() return 0 end }
ns.AHQueue = { PRIORITY = { urgent = 10, normal = 50, scan = 90 } }
ns.Inventory = { GetCarriedBags = function() return { 0 } end }

time = os.time
GetTime = function() return 100 end
Enum = { ItemCommodityStatus = { Commodity = 2 }, BagIndex = {} }
UnitName = function() return "Tester" end
GetRealmName = function() return "TestRealm" end
C_Timer = {
    NewTimer = function() return { Cancel = function() end } end,
    After = function() end,
    NewTicker = function() return { Cancel = function() end } end,
}

C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        if bag ~= 0 or not SLOTS[slot] then return nil end
        return { itemID = SLOTS[slot], stackCount = 1, hyperlink = LINKS[slot] }
    end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and LINKS[slot] or nil end,
}

ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot)
        return { bag = bag, slot = slot, IsValid = function() return true end }
    end,
}

local sent = {}
C_AuctionHouse = {
    MakeItemKey = function(itemID) return { itemID = itemID, itemLevel = 0, itemSuffix = 0 } end,
    GetItemKeyFromItem = function(location)
        local itemID = SLOTS[location.slot]
        return { itemID = itemID, itemLevel = 7, itemSuffix = itemID == LEAD_BAND and WOLF or 0 }
    end,
    SendSearchQuery = function(key) sent[#sent + 1] = key; return true end,
    GetNumItemSearchResults = function() return 0 end,
}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Profit.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Logic/Posting.lua"))("Blackthornes_TS", ns)

local Scanner, Posting = ns.Scanner, ns.Posting
Scanner.isAuctionHouseOpen = true
Posting.Confirm = function() end

print("\nthe key a price check searches")

do
    local key = Posting:GetSearchKey(LEAD_BAND)
    check("the Lead Band in the bags gives its own key", key and key.itemSuffix == WOLF)
    check("cloth has no suffix, so no special key", Posting:GetSearchKey(CLOTH) == nil)

    Scanner:ScanItem(LEAD_BAND, function() end, { itemKey = Posting:GetSearchKey(LEAD_BAND) })
    check("the check searches for the Wolf suffix", sent[#sent] and sent[#sent].itemSuffix == WOLF)

    Scanner:ClearSearchState()
    Posting:Request(CLOTH, 1)
    check("cloth searches as it always did", sent[#sent] and sent[#sent].itemID == CLOTH
        and sent[#sent].itemLevel == 0)
end

print("\none suffix is not another's recent check")

do
    Scanner:ClearSearchState()
    Scanner.recentItemScans = {}
    local before = #sent
    Scanner:ScanItem(LEAD_BAND, nil, { itemKey = { itemID = LEAD_BAND, itemSuffix = WOLF } })
    Scanner:ClearSearchState()
    local answered
    Scanner:ScanItem(LEAD_BAND, function(_, _, _, _, _, _, status) answered = status end,
        { itemKey = { itemID = LEAD_BAND, itemSuffix = 613 } })
    check("of the Bear right after of the Wolf searches again", #sent == before + 2 and answered == nil)

    Scanner:ClearSearchState()
    Scanner:ScanItem(LEAD_BAND, function(_, _, _, _, _, _, status) answered = status end,
        { itemKey = { itemID = LEAD_BAND, itemSuffix = WOLF } })
    check("of the Wolf again is served from its own recent search", answered == "recent")
end

print("\na look at one suffix leaves the rest of the item alone")

do
    local Prices, BEAR = ns.Prices, 613
    local clock, wall = 1000, 1700000000
    GetTime = function() return clock end
    time = function() return wall end
    local rows = {}
    ns.Util.HasFunction = function() return true end
    C_AuctionHouse.GetNumItemSearchResults = function() return #rows end
    C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return rows[i] end
    C_AuctionHouse.HasFullItemSearchResults = function() return true end
    local browse = {}
    C_AuctionHouse.GetBrowseResults = function() return browse end
    ns.Util.GetItemName = function() return "Lead Band" end
    Prices.SuffixName = function(_, suffix)
        return suffix == WOLF and "Lead Band of the Wolf" or "Lead Band of the Bear"
    end

    local function Rows(count, price, own)
        rows = {}
        for i = 1, count do rows[i] = { buyoutAmount = price, quantity = 1, containsOwnerItem = own } end
    end
    -- A scan an hour ago: 50 up from 50s, 2 of them of the Wolf at `wolf`.
    local function Scanned(wolf)
        for key in pairs(priceTable) do priceTable[key] = nil end
        Scanner.passiveSeen, Scanner.passiveParts, Scanner.recentItemScans = nil, nil, {}
        Scanner:ClearSearchState()
        wall = wall + 86400
        local low = math.min(5000, wolf)
        Prices:Record(LEAD_BAND, 5000, low, 50, wall, low)
        Prices:RecordSuffix(LEAD_BAND, WOLF, wolf, wolf, wolf, 2, wall)
        Prices:RecordSuffix(LEAD_BAND, BEAR, 5000, 5000, 5000, 48, wall)
        wall, clock = wall + 3600, clock + 3600
    end
    local function Look(ours)
        clock = clock + 100
        local key = { itemID = LEAD_BAND, itemSuffix = WOLF }
        if ours then Scanner:ScanItem(LEAD_BAND, function() end, { itemKey = key }) end
        Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, key)
    end
    local function Whole(label)
        local record = Prices:Get(LEAD_BAND)
        check(label .. ": still 50 listed", record.quantity == 50)
        check(label .. ": still from 50s", record.rivalMin == 5000)
        check(label .. ": the average stays", record.market == 5000)
        check(label .. ": nothing counted as sold", (Prices.SoldOn(record, math.floor(wall / 86400)) or 0) == 0)
    end

    for _, ours in ipairs({ true, false }) do
        local who = ours and "a price check" or "the player's own search"
        Scanned(40000)
        Rows(2, 41000)
        Look(ours)
        Whole(who)
        check(who .. ": the Wolf price is kept", Prices:GetSuffixValue(LEAD_BAND, WOLF, "rival") == 41000)
    end

    Scanned(40000)
    Rows(0)
    Look(true)
    Whole("no Wolf listed")
    local wolf = Prices:GetSuffixEntry(LEAD_BAND, WOLF)
    check("no Wolf listed: its own row says so", wolf.quantity == 0 and wolf.rival == nil and wolf.market == 40000)
    check("the Bear's row is not touched", Prices:GetSuffixValue(LEAD_BAND, BEAR, "rival") == 5000)

    -- No suffix rows yet: another suffix's rival is not the Wolf's.
    Scanned(40000)
    priceTable[LEAD_BAND].suffixes = nil
    Look(true)
    check("no row yet: no rival for the Wolf", Prices:GetLinkValue(LINKS[1], "rival") == nil)

    -- The Wolf was the item's cheapest and is gone.
    Scanned(3000)
    Rows(1, 6000)
    Look(false)
    check("the cheapest was the Wolf's: the next one up stands in", Prices:Get(LEAD_BAND).rivalMin == 5000
        and Prices:Get(LEAD_BAND).min == 5000 and Prices:Get(LEAD_BAND).quantity == 50)

    -- A lone cheap Wolf, kept apart from the item's price, is gone too.
    Scanned(3000)
    priceTable[LEAD_BAND].rivalMin, priceTable[LEAD_BAND].ignoredLow = 5000, 1000
    Prices:RecordSuffix(LEAD_BAND, WOLF, 1000, 1000, 1000, 1, wall)
    priceTable[LEAD_BAND].min = 1000
    Rows(2, 41000)
    Look(false)
    check("a lone cheap one that is gone is not offered", Prices:Get(LEAD_BAND).ignoredLow == nil
        and Prices:Get(LEAD_BAND).min == 5000)

    -- One of three at 30s bought: the two left are on offer.
    Scanned(3000)
    Prices:NoteBought(LEAD_BAND, 3000, 1, wall)
    Rows(2, 3000)
    Look(false)
    check("after a buy, the ones left are the cheapest", Prices:Get(LEAD_BAND).rivalMin == 3000)
    Scanned(40000)
    Rows(1, 4000)
    Look(false)
    check("a cheaper Wolf is the item's cheapest", Prices:Get(LEAD_BAND).rivalMin == 4000
        and Prices:Get(LEAD_BAND).quantity == 50)
    Scanned(40000)
    Rows(1, 10)
    Look(false)
    check("one for next to nothing is kept apart", Prices:Get(LEAD_BAND).rivalMin == 5000
        and Prices:Get(LEAD_BAND).ignoredLow == 10)

    -- The Wolf's row changes before the look that says what is gone: by a
    -- search for its name, or by the first part of its listings.
    Scanned(3000)
    browse = { { itemKey = { itemID = LEAD_BAND, itemSuffix = WOLF }, minPrice = 6000, totalQuantity = 1 } }
    Scanner:NameSearchSent({ searchString = "of the Wolf" })
    Scanner:CapturePassiveBrowse()
    check("a search by name lets the gone one go", Prices:Get(LEAD_BAND).rivalMin == 5000)
    browse[1].minPrice = 4000
    clock = clock + 100
    Scanner:CapturePassiveBrowse()
    check("and finds a cheaper one", Prices:Get(LEAD_BAND).rivalMin == 4000)

    -- Snipe asks for the Wolf by its key, again and again (2026-12-28).
    local hooks = {}
    local savedHook, savedQuery = hooksecurefunc, C_AuctionHouse.SearchForItemKeys
    hooksecurefunc = function(_, name, fn) hooks[name] = fn end
    C_AuctionHouse.SearchForItemKeys = function() end
    ns.RegisterEvent = function() return true end
    Scanner:OnEnable()
    hooksecurefunc, C_AuctionHouse.SearchForItemKeys = savedHook, savedQuery
    Scanned(40000)
    browse[1].minPrice = 20000
    for _ = 1, 5 do
        hooks.SearchForItemKeys({ { itemID = LEAD_BAND, itemSuffix = WOLF } }, {})
        clock = clock + 100
        Scanner:CapturePassiveBrowse()
    end
    Whole("Snipe looking for the Wolf")
    check("its look moves no average", Prices:GetSuffixValue(LEAD_BAND, WOLF, "market") == 40000)
    hooks.SearchForItemKeys({ { itemID = LEAD_BAND, itemSuffix = 0 } }, {})
    Scanner:CapturePassiveBrowse()
    check("a search for the item itself is read as before", Prices:GetSuffixValue(LEAD_BAND, WOLF, "market") < 40000)

    -- Nor do the listings of a deal it keeps readied, read twice a minute.
    Scanned(40000)
    Rows(1, 20000)
    ns.Snipe = { IsReading = function(_, id, suffix) return id == LEAD_BAND and suffix == WOLF end }
    for _ = 1, 5 do Look(false) end
    Whole("a readied Wolf")
    check("a readied deal moves no average", Prices:GetSuffixValue(LEAD_BAND, WOLF, "market") == 40000)
    ns.Snipe = nil

    Scanned(3000)
    Rows(1, 6000)
    C_AuctionHouse.HasFullItemSearchResults = function() return false end
    Look(false)
    check("a part look lets nothing go", Prices:Get(LEAD_BAND).rivalMin == 3000)
    C_AuctionHouse.HasFullItemSearchResults = function() return true end
    Look(false)
    check("the whole one after it does", Prices:Get(LEAD_BAND).rivalMin == 5000)

    -- The listings can be read again before the buy is confirmed.
    Scanned(3000)
    local asked = wall
    wall = wall + 1
    Rows(2, 3000)
    Look(false)
    Prices:NoteBought(LEAD_BAND, 3000, 1, asked)
    check("the ones left, read before the buy was confirmed, stay", Prices:Get(LEAD_BAND).rivalMin == 3000)

    -- A dear Wolf bought: the cheaper Bears are still up.
    Scanned(40000)
    Rows(2, 40000)
    Look(false)
    Prices:NoteBought(LEAD_BAND, 40000, 1, wall)
    check("buying a dear one leaves the cheaper suffixes", Prices:Get(LEAD_BAND).rivalMin == 5000
        and Prices:Get(LEAD_BAND).quantity == 49)
    priceTable[LEAD_BAND] = nil
    Rows(0)
    Look(true)
    check("never scanned and none found: none listed", Prices:Get(LEAD_BAND).quantity == 0
        and Prices:Get(LEAD_BAND).market == nil)

    -- An old look's cheapest is someone else's, never called yours.
    Scanned(40000)
    wall = wall + 5 * 86400
    local _, lowest = Posting:MarketAndLowest(LEAD_BAND)
    check("an old rival is not called yours", not lowest:find("yours", 1, true))
    Rows(1, 39000, true)
    Look(true)
    _, lowest = Posting:MarketAndLowest(LEAD_BAND)
    check("your own, just read, is", lowest:find("yours", 1, true) ~= nil)

    -- An item never scanned still gets a price, with no sales read from it.
    for _, ours in ipairs({ true, false }) do
        Scanned(3000)
        priceTable[LEAD_BAND] = nil
        Rows(3, 7000)
        Look(ours)
        check("never scanned: priced from the Wolf", Prices:Get(LEAD_BAND).market == 7000
            and Prices:GetSuffixValue(LEAD_BAND, WOLF, "rival") == 7000)
        Rows(1, 7000)
        Look(ours)
        check("never scanned: no sales from a second look",
            (Prices.SoldOn(Prices:Get(LEAD_BAND), math.floor(wall / 86400)) or 0) == 0)
    end

    -- "of the wolf" typed in the search box shows the Wolf rows alone.
    Scanned(40000)
    browse = { { itemKey = { itemID = LEAD_BAND, itemSuffix = WOLF }, minPrice = 42000, totalQuantity = 2 } }
    Scanner:NameSearchSent({ searchString = "of the Wolf" })
    Scanner:CapturePassiveBrowse()
    Whole("a search for of the Wolf")
    check("a search for of the Wolf: its price is kept", Prices:GetSuffixValue(LEAD_BAND, WOLF, "min") == 42000)
    Scanner:NameSearchSent({ searchString = "lead band" })
    Scanner:CapturePassiveBrowse()
    check("a search for the item's own name is all of it", Prices:Get(LEAD_BAND).quantity == 2)

    -- The guard on far too low prices asks what this suffix is listed at.
    Scanned(5000)
    priceTable[LEAD_BAND].market, priceTable[LEAD_BAND].seen = 140000, wall - 9 * 86400
    Rows(2, 5500)
    Look(true)
    check("a price its own suffix sells at is not far under", not Posting:FarUnderUsual(LEAD_BAND, 5400))
end
