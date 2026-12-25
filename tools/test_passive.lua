-- Learning prices from the player's own auction house searches.
--
-- The client announces search results the same way whoever asked for them, so
-- when the owner types into Blizzard's search box the addon's handlers fire with a
-- full set of real prices sitting in the shared state. They used to return
-- early on "not ours" and throw all of it away.
--
-- Two things have to hold for reading them to be safe, and both are checked
-- here because getting either wrong costs gold rather than just data:
--
--  * a passive observation may ADD a price but never REMOVE one. An empty
--    shared result set is as likely to be a set cleared for the next query as
--    it is to be an item nobody has listed, and clearing a real rival price on
--    that guess is how the addon would list far under value.
--  * nothing may be sent. Paging through somebody else's search is exactly
--    what the old early returns were guarding against, and it would spend the
--    throttle budget the owner's own posting needs.

local ns = {}
ns.COLORS = setmetatable({}, {__index = function() return "ffffffff" end})
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

ns.Util = {
    Clamp = function(v, l, h) return math.max(l, math.min(h, v)) end,
    Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
    Comma = function(n) return tostring(n) end,
    FormatMoney = function(c) return tostring(c) end,
    FormatAge = function() return "" end,
    FormatAgeAgo = function() return "just now" end,
    GetItemLabel = function(i) return "item" .. tostring(i) end,
    GetMaxStackSize = function() return 20 end,
    UnitPriceFromStack = function(_, buyout, quantity) return math.floor(buyout / (quantity or 1)) end,
    HasFunction = function(path) return path == "C_AuctionHouse.GetBrowseResults" end,
    -- No queue here, so a follow-up search goes out at once.
    WhenAuctionReady = function(action) action() end,
}

local settings = { learnFromSearches = true }
local priceTable = {}

ns.Config = {
    Get = function(_, k) return settings[k] end,
    GetPriceTable = function() return priceTable end,
    GetRealmKey = function() return "TestRealm" end,
}

ns.db = {}
ns.AHQueue = { PRIORITY = { urgent = 10, normal = 50, scan = 90 } }

-- Your own auctions as last read back. A browse row's owner flag only says
-- you have SOME listing of the item among the results, so it is settled
-- against these: yours when you have it listed at exactly that price.
local ownListings = {}
ns.Auctions = { GetOwnMinPrice = function(_, itemID) return ownListings[itemID] end }

-- WoW globals the scanner touches. Anything that would SEND a request is
-- recorded rather than stubbed silently, so the test can assert on it.
time = time or os.time
local clock = 1000
GetTime = function() return clock end
C_Timer = { NewTimer = function() return { Cancel = function() end } end,
            After = function() end }
Enum = { ItemCommodityStatus = { Commodity = 2 }, BagIndex = {} }
UnitName = function() return "Tester" end
GetRealmName = function() return "TestRealm" end

local sent = {}

-- The shared client state a search fills in, and the getters that read it.
local browseResults = {}
local itemResults = {}

C_AuctionHouse = {
    GetBrowseResults = function() return browseResults end,
    HasFullBrowseResults = function() return true end,
    RequestMoreBrowseResults = function() sent[#sent + 1] = "RequestMoreBrowseResults" return true end,
    SendBrowseQuery = function() sent[#sent + 1] = "SendBrowseQuery" return true end,
    SendSearchQuery = function() sent[#sent + 1] = "SendSearchQuery" return true end,
    MakeItemKey = function(itemID) return { itemID = itemID } end,
    GetNumItemSearchResults = function() return #itemResults end,
    GetItemSearchResultInfo = function(_, i) return itemResults[i] end,
    GetNumCommoditySearchResults = function() return #itemResults end,
    GetCommoditySearchResultInfo = function(_, i) return itemResults[i] end,
}

assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)

local Prices, Scanner = ns.Prices, ns.Scanner
Scanner.isAuctionHouseOpen = true

local function reset()
    for k in pairs(priceTable) do priceTable[k] = nil end
    sent = {}
    Scanner.passiveSeen = nil
    Scanner.passiveRecent = nil
    Scanner.passiveItems = nil
    Scanner.passiveCount = nil
    Scanner.passiveItemCount = nil
    Scanner.pendingItem = nil
    Scanner.isBrowsing = false
    settings.learnFromSearches = true
    for k in pairs(ownListings) do ownListings[k] = nil end
end

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

print("\npassive capture from the player's own searches")

--------------------------------------------------------------------------------
-- A browse the player ran
--------------------------------------------------------------------------------

reset()
ownListings[5498] = 900
browseResults = {
    { itemKey = { itemID = 2589 }, minPrice = 30,  totalQuantity = 400 },
    { itemKey = { itemID = 4306 }, minPrice = 120, totalQuantity = 60 },
    { itemKey = { itemID = 5498 }, minPrice = 900, totalQuantity = 3, containsOwnerItem = true },
}

Scanner:OnBrowseResults()

check("the player's browse is recorded", Prices:Get(2589) ~= nil and Prices:Get(2589).min == 30)
check("every row is taken, not just the first", Prices:Get(4306) ~= nil)
check("a row at the price you have it listed at sets ownMin, not rivalMin",
    Prices:Get(5498).ownMin == 900 and Prices:Get(5498).rivalMin == nil)
check("a rival row sets rivalMin", Prices:Get(2589).rivalMin == 30)
check("nothing was sent to the auction house", #sent == 0)

--------------------------------------------------------------------------------
-- The same results arriving again
--------------------------------------------------------------------------------

local scansBefore = Prices:Get(2589).scans
Scanner:OnBrowseResults()

check("a repeat of the same price is not recorded twice",
    Prices:Get(2589).scans == scansBefore)

clock = clock + 120
browseResults[1].minPrice = 34
Scanner:OnBrowseResults()

check("a price that has actually moved is recorded",
    Prices:Get(2589).min == 34 and Prices:Get(2589).scans == scansBefore + 1)

--------------------------------------------------------------------------------
-- An item search the player ran by clicking a row
--------------------------------------------------------------------------------

reset()
itemResults = {
    { buyoutAmount = 500, quantity = 1 },
    { buyoutAmount = 700, quantity = 1, containsOwnerItem = true },
    { buyoutAmount = 900, quantity = 1 },
}

Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = 4306 })

local record = Prices:Get(4306)
check("clicking an item in Blizzard's list records its book", record ~= nil)
check("the cheapest rival is the cheapest listing that is not yours",
    record.rivalMin == 500)
check("your own listing is remembered separately", record.ownMin == 700)
check("no request was sent reading it", #sent == 0)

--------------------------------------------------------------------------------
-- THE RULE THAT PROTECTS THE GOLD: a passive empty never clears a price
--------------------------------------------------------------------------------

reset()
Prices:Record(4306, 500, 500, 10, nil, 500, nil)

itemResults = {}
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = 4306 })

check("an empty result from somebody else's search leaves rivalMin alone",
    Prices:Get(4306).rivalMin == 500)
check("and leaves the minimum buyout alone", Prices:Get(4306).min == 500)

-- The addon's own search is different: there, empty is a real answer and must
-- still clear the rival price. That is what test_postprice guards; this checks
-- only that passive capture did not take the decision away from it.
reset()
Prices:Record(4306, 500, 500, 10, nil, 500, nil)
Scanner.pendingItem = { itemID = 4306, itemKey = { itemID = 4306 } }
itemResults = {}
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = 4306 })

check("the addon's OWN empty search still clears the rival price",
    Prices:Get(4306).rivalMin == nil)

--------------------------------------------------------------------------------
-- Our own search is still ours
--------------------------------------------------------------------------------

reset()
local gotCallback
Scanner.pendingItem = {
    itemID = 2589,
    itemKey = { itemID = 2589 },
    callback = function(_, market, min, qty, isCommodity, _, status)
        gotCallback = { market = market, min = min, qty = qty,
                        isCommodity = isCommodity, status = status }
    end,
}

itemResults = { { buyoutAmount = 60, quantity = 2 } }
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = 2589 })

check("a search of ours still reaches its callback", gotCallback ~= nil)
check("and reports itself fresh", gotCallback.status == "fresh")
check("and is not counted as learned from the player",
    (Scanner.passiveCount or 0) == 0)

--------------------------------------------------------------------------------
-- A commodity search the player ran
--------------------------------------------------------------------------------

reset()
itemResults = {
    { unitPrice = 28, quantity = 200 },
    { unitPrice = 31, quantity = 100 },
}
Scanner:COMMODITY_SEARCH_RESULTS_UPDATED(nil, 2589)

check("a commodity search the player ran is recorded",
    Prices:Get(2589) ~= nil and Prices:Get(2589).min == 28)

--------------------------------------------------------------------------------
-- Turned off
--------------------------------------------------------------------------------

reset()
settings.learnFromSearches = false

Scanner:OnBrowseResults()
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = 4306 })
Scanner:COMMODITY_SEARCH_RESULTS_UPDATED(nil, 2589)

check("with the setting off nothing is recorded", next(priceTable) == nil)
check("and still nothing is sent", #sent == 0)

--------------------------------------------------------------------------------
-- A browse of ours is untouched by any of this
--------------------------------------------------------------------------------

reset()
Scanner.isBrowsing = true
Scanner.browsePages = 0
browseResults = { { itemKey = { itemID = 2589 }, minPrice = 30, totalQuantity = 400 } }

Scanner:OnBrowseResults()

check("our own browse still commits through the scan path",
    Scanner.isBrowsing == false and Prices:Get(2589) ~= nil)
check("and is not counted as learned from the player",
    (Scanner.passiveCount or 0) == 0)

--------------------------------------------------------------------------------
-- A rival who has undercut you
--
-- The row's owner flag is set because you have a listing of the item among
-- the results; the cheapest price on the row is somebody else's. Reading the
-- flag as "the cheapest is mine" erased that rival and said you held the
-- lowest, and the listing sat.
--------------------------------------------------------------------------------

reset()
ownListings[2996] = 500
Prices:Record(2996, 500, 300, 40, time(), 300, 500)   -- a full scan had it right
browseResults = {
    { itemKey = { itemID = 2996 }, minPrice = 300, totalQuantity = 40, containsOwnerItem = true },
}

Scanner:OnBrowseResults()

check("the rival under you is still a rival", Prices:Get(2996).rivalMin == 300)
check("and your own price is still yours", Prices:Get(2996).ownMin == 500)
check("so you do not hold the lowest", not Prices:HoldsLowest(2996))

-- Your auctions never read: the row counts as a rival's rather than erasing
-- one. Undercutting yourself by a silver costs less than undercutting nobody.
reset()
browseResults = {
    { itemKey = { itemID = 2996 }, minPrice = 300, totalQuantity = 40, containsOwnerItem = true },
}
Scanner:OnBrowseResults()
check("with your auctions unread the row is a rival's", Prices:Get(2996).rivalMin == 300)

-- The cheapest listing is yours and a rival is known to sit above it: the
-- row does not contradict that rival, so it stays.
reset()
ownListings[2996] = 300
Prices:Record(2996, 500, 300, 40, time(), 500, 300)
browseResults = {
    { itemKey = { itemID = 2996 }, minPrice = 300, totalQuantity = 40, containsOwnerItem = true },
}
Scanner:OnBrowseResults()
check("a rival known to be above you is kept", Prices:Get(2996).rivalMin == 500)
check("and you hold the lowest", Prices:HoldsLowest(2996))

--------------------------------------------------------------------------------
-- A rival tied with you
--
-- Measured 2026-09-20: the owner at 63s and 64s, other sellers at 63s and 64s.
-- The row reads 63s and yours; it cannot see the tie. A rival on record at
-- your price is not contradicted by that row, so it stays.
--------------------------------------------------------------------------------

reset()
ownListings[2996] = 6300
Prices:Record(2996, 6300, 6300, 17, time(), 6300, 6300)   -- an exact search saw the tie
browseResults = {
    { itemKey = { itemID = 2996 }, minPrice = 6300, totalQuantity = 17, containsOwnerItem = true },
}
Scanner:OnBrowseResults()
check("a rival tied at your price is kept", Prices:Get(2996).rivalMin == 6300)
check("so a tie is not 'you hold the lowest'", not Prices:HoldsLowest(2996))
check("a settled row sends nothing", #sent == 0)

-- Nothing on record about rivals: the addon's own scan settles the row with an
-- exact search, at background priority, rather than guessing either way.
reset()
ownListings[2996] = 6300
Scanner.recentItemScans = nil
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 2996 }, minPrice = 6300, totalQuantity = 17, containsOwnerItem = true },
})
check("an unsettled row leaves no rival rather than a wrong one", Prices:Get(2996).rivalMin == nil)
check("and the addon's own scan follows it up with an exact search",
    sent[1] == "SendSearchQuery" and Scanner.pendingItem and Scanner.pendingItem.itemID == 2996)

-- The exact answer arrives with the tie in it.
itemResults = {
    { buyoutAmount = 6300, quantity = 1, containsOwnerItem = true },
    { buyoutAmount = 6300, quantity = 1, containsOwnerItem = false },
    { buyoutAmount = 6400, quantity = 1, containsOwnerItem = true },
}
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = 2996 })
check("the follow-up records the tied rival", Prices:Get(2996).rivalMin == 6300
    and Prices:Get(2996).ownMin == 6300)
check("and the follow-up list is spent", Scanner.followUp == nil)

-- The player's own browse never sends anything, unsettled rows included.
reset()
ownListings[2996] = 6300
Scanner:OnBrowseResults()
check("a passive browse still sends nothing", #sent == 0)

--------------------------------------------------------------------------------
-- Sold out since the last scan
--
-- Asked 2026-09-29: a full scan clears items that sold out. A sweep
-- that read the whole auction house marks every item it did not see as having
-- nothing listed. One cut short leaves the rest alone.
--------------------------------------------------------------------------------

print("\nsold out since the last scan")

reset()
local before = time() - 600
Prices:Record(2589, 400, 400, 5, before, 400)     -- listed last scan, gone now
Prices:Record(2592, 900, 900, 3, before, 900)     -- still listed
Scanner.scanStartedWall = time() - 60
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 2592 }, minPrice = 950, totalQuantity = 2 },
})
check("a partial sweep leaves an unseen item as it was", Prices:Get(2589).rivalMin == 400
    and Prices:Get(2589).quantity == 5)

Prices:Record(2593, 700, 700, 4, time(), 700)     -- a search during the scan
ns.db.sweepSeenByRealm = { TestRealm = 1 }
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 2592 }, minPrice = 950, totalQuantity = 2 },
}, { ended = true, whole = true })
check("a whole sweep marks the unseen item sold out", Prices:Get(2589).rivalMin == nil
    and Prices:Get(2589).min == nil and Prices:Get(2589).quantity == 0)
check("and keeps what it is worth", Prices:Get(2589).market == 400)
check("the item it saw is updated, not cleared", Prices:Get(2592).rivalMin == 950)
check("a price read during the scan is left alone", Prices:Get(2593).rivalMin == 700)

-- A sweep that saw far fewer items than the last whole one on this realm is
-- a search, not the auction house. Seen in review: a search typed while page
-- 1 was out came back as "the whole sweep" and would have cleared the rest.
reset()
ns.db.sweepSeenByRealm = { TestRealm = 40 }
for id = 5000, 5039 do Prices:Record(id, 400, 400, 5, before, 400) end
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 5000 }, minPrice = 400, totalQuantity = 5 },
}, { ended = true, whole = true })
check("a sweep much smaller than the last clears nothing", Prices:Get(5001).rivalMin == 400
    and Prices:Get(5039).quantity == 5)

-- But the check heals: a market that really shrank is refused once, not for
-- ever. The first guard used a share of the book, and as listings aged the
-- share only grew, so nothing was ever marked sold out again.
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 5000 }, minPrice = 400, totalQuantity = 5 },
}, { ended = true, whole = true })
check("the next sweep of that size is trusted", Prices:Get(5001).rivalMin == nil
    and Prices:Get(5039).quantity == 0)

-- One stray search is not taken as the new size. It was, and a second
-- stray search of a different size was then trusted and cleared the rest.
reset()
ns.db.sweepSeenByRealm, ns.db.sweepRefusedByRealm = { TestRealm = 40 }, nil
for id = 5000, 5039 do Prices:Record(id, 400, 400, 5, before, 400) end
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 5000 }, minPrice = 400, totalQuantity = 5 },
}, { ended = true, whole = true })
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 5000 }, minPrice = 400, totalQuantity = 5 },
    { itemKey = { itemID = 5001 }, minPrice = 400, totalQuantity = 5 },
    { itemKey = { itemID = 5002 }, minPrice = 400, totalQuantity = 5 },
}, { ended = true, whole = true })
check("two small stray sweeps in a row clear nothing", Prices:Get(5039).quantity == 5)

-- The first whole sweep on a realm has no size to compare with, so what
-- the saved prices say is listed stands in for it.
reset()
ns.db.sweepSeenByRealm, ns.db.sweepRefusedByRealm = nil, nil
for id = 5000, 5039 do Prices:Record(id, 400, 400, 5, before, 400) end
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 5000 }, minPrice = 400, totalQuantity = 5 },
}, { ended = true, whole = true })
check("a first sweep far smaller than the saved book clears nothing",
    Prices:Get(5039).quantity == 5)

-- The scan stamp is per realm and faction. The old account-wide one is
-- read only until some realm has a stamp of its own; after that it is just
-- whichever realm scanned last.
ns.db.lastFullScan, ns.db.lastFullScanByRealm = 1000, { OtherRealm = 1000 }
check("another realm's scan is not this realm's", Prices:GetLastFullScan() == nil)
ns.db.lastFullScanByRealm = nil
check("the old stamp still counts before any realm has its own", Prices:GetLastFullScan() == 1000)

-- A sweep cut short is not a full scan: no stamp, so deals it never reached
-- are not hidden as older than it.
reset()
ns.db.lastFullScan, ns.db.lastFullScanByRealm = nil, nil
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 2592 }, minPrice = 950, totalQuantity = 2 },
})
check("a cut-short sweep is not stamped as a full scan", Prices:GetLastFullScan() == nil)
Scanner:CommitBrowseResults({
    { itemKey = { itemID = 2592 }, minPrice = 950, totalQuantity = 2 },
}, { ended = true })
check("one that ran to its end is", Prices:GetLastFullScan() ~= nil
    and ns.db.lastFullScanByRealm.TestRealm ~= nil)

--------------------------------------------------------------------------------
-- A random suffix's price follows the auction house even when the item's
-- cheap end did not move (a player's report, 2026-11-23: "of the Sorcerer"
-- kept an old high price, and the auction house needed several refreshes).
--------------------------------------------------------------------------------

reset()
local HOOP, MONKEY, SORCERER = 11986, 14311, 14325
-- Forever's link shape: the old suffix field is empty and the suffix is the
-- one bonus ID at the end. Util.LinkSuffix is not loaded here; this stand-in
-- reads that bonus, as Util's does once the bonus is placed.
local function HoopLink(suffix)
    return ("|cff1eff00|Hitem:%d::::::::39:::::1:%d|h[Thallium Hoop]|h|r"):format(HOOP, suffix)
end
ns.Util.LinkSuffix = function(link)
    local suffix = type(link) == "string" and tonumber(link:match(":1:(%d+)|h"))
    return suffix, suffix ~= nil
end
local function HoopBook(sorcererPrices)
    local rows = {}
    for _ = 1, 12 do rows[#rows + 1] = { buyoutAmount = 2000, quantity = 1, itemLink = HoopLink(MONKEY) } end
    for _, price in ipairs(sorcererPrices) do
        rows[#rows + 1] = { buyoutAmount = price, quantity = 1, itemLink = HoopLink(SORCERER) }
    end
    return rows
end

itemResults = HoopBook({ 48398, 48399 })
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = HOOP, itemSuffix = 0 })
check("the Sorcerer's own cheapest is kept", Prices:GetSuffixValue(HOOP, SORCERER, "min") == 48398)

-- A refresh a few seconds later: someone listed a cheaper Sorcerer. The
-- Monkey rows, the item's cheap end, are the same as before.
clock = clock + 5
itemResults = HoopBook({ 30000, 48398, 48399 })
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = HOOP, itemSuffix = 0 })
check("a new cheaper Sorcerer is read on the next look",
    Prices:GetSuffixValue(HOOP, SORCERER, "min") == 30000)
check("the item's count follows too", Prices:Get(HOOP).quantity == 15)

-- The very same book again is still a repeat: nothing new is kept.
local readings = #(Prices:GetSuffixEntry(HOOP, SORCERER).history or {})
clock = clock + 5
Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = HOOP, itemSuffix = 0 })
check("the same book twice is not kept twice",
    #(Prices:GetSuffixEntry(HOOP, SORCERER).history or {}) == readings)
ns.Util.LinkSuffix = nil


-- Buy for on the Disenchanting tab followed the player's own refresh only
-- now and then: a price read from a search the addon did not start was kept
-- but nothing redrew the tab, so it showed a listing already bought until
-- something else redrew it. One redraw per burst, on the tabs that show it.
do
    local redraws, waiting = 0, {}
    ns.UI = { activeTab = "disenchanting", RefreshActiveTab = function() redraws = redraws + 1 end }
    local oldAfter = C_Timer.After
    C_Timer.After = function(_, fn) waiting[#waiting + 1] = fn end
    local function Run() local list = waiting; waiting = {}; for _, fn in ipairs(list) do fn() end end

    local BRACERS = 2868
    clock = clock + 120
    itemResults = { { buyoutAmount = 539, quantity = 1 } }
    Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = BRACERS, itemSuffix = 0 })
    Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = BRACERS, itemSuffix = 0 })
    Run()
    check("a refreshed list redraws the Disenchanting tab once", redraws == 1)

    -- Someone bought the 5s 39c one; the refresh shows 5s 40c.
    clock = clock + 2
    itemResults = { { buyoutAmount = 540, quantity = 1 } }
    Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = BRACERS, itemSuffix = 0 })
    Run()
    check("the next refresh redraws it again", redraws == 2)
    check("and Buy for reads the new cheapest", Prices:Get(BRACERS).rivalMin == 540)

    -- The same list again teaches nothing, so nothing redraws.
    clock = clock + 2
    Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = BRACERS, itemSuffix = 0 })
    Run()
    check("the same list again redraws nothing", redraws == 2)

    -- A tab that does not show listing prices is left alone.
    ns.UI.activeTab = "prices"
    clock = clock + 2
    itemResults = { { buyoutAmount = 545, quantity = 1 } }
    Scanner:ITEM_SEARCH_RESULTS_UPDATED(nil, { itemID = BRACERS, itemSuffix = 0 })
    Run()
    check("other tabs are not redrawn", redraws == 2)

    C_Timer.After = oldAfter
    ns.UI = nil
end

print(("\n%d check(s) passed\n"):format(checks))
