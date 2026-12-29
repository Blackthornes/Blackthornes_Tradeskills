-- Random suffixes ("of the Monkey") in Snipe. Every suffix of an item shares
-- its item ID, and Snipe knew a find by that ID alone: a green from the last
-- scan was judged by one price mixed from every suffix, its hover had no
-- random stats, and the first search dropped it.
--
-- What must hold:
--   1. Start lists each suffix's own deal from the last scan, judged by that
--      suffix's own price, and never one made by the mixed price.
--   2. The search asks for that very suffix, and its answer keeps the find.
--   3. The hover shows one auction's own card, stats and all, and the row
--      has the suffix's name. The readied listing's card once it is known.
--   4. A buy reads that suffix's listings and no other's.
--   5. One suffix gone leaves the others; the x hides the item whole.
--   6. To Disenchant judges every suffix by the item's materials. My Lists
--      goes by item and leaves suffixes alone.

Suite.Keep({ "time", "GetTime", "C_Item", "GetItemInfo", "GetLocale", "C_AuctionHouse", "C_Timer",
    "AuctionHouseFrame", "GameTooltip", "GameTooltipTextLeft1", "GetMoney", "PlaySoundFile" })
local check, same = Suite.Check, Suite.Same

local clock = 5000000
time = function() return clock end
GetTime = function() return clock end
GetLocale = function() return "enUS" end
GetMoney = function() return 1e9 end
AuctionHouseFrame = nil
local timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end }
local function Wait(seconds)
    local stop = clock + seconds
    while true do
        local soonest
        for i, t in ipairs(timers) do
            if t.at <= stop and (not soonest or t.at < timers[soonest].at) then soonest = i end
        end
        if not soonest then break end
        local t = table.remove(timers, soonest)
        clock = math.max(clock, t.at)
        t.fn()
    end
    clock = stop
end

local PANTS, MONKEY, WOLF, OWL = 2852, 14455, 14306, 14312
local TAIL = { [MONKEY] = " of the Monkey", [WOLF] = " of the Wolf", [OWL] = " of the Owl" }
local function Link(suffix, bonus)
    return ("|cff1eff00|Hitem:2852::::::::18:1485:::1:%d|h[Copper Chain Pants%s]|h|r"):format(bonus, TAIL[suffix])
end
local SAMPLE, LISTED = Link(MONKEY, 12721), Link(MONKEY, 12745)

C_Item = {
    GetItemInfo = function(id) if tonumber(id) == PANTS then return "Copper Chain Pants", nil, 2 end end,
    GetItemInfoInstant = function(id) return id, "Armor", "Mail", "INVTYPE_LEGS", 1, 4, 3 end,
    GetItemQualityByID = function() return 2 end,
    GetDetailedItemLevelInfo = function() return 18 end,
}
GetItemInfo = C_Item.GetItemInfo

local browse, listings, asked, searched, bids = {}, {}, {}, nil, {}
-- The real rows' keys carry the item's level: a key without it finds none.
local function KeyText(key)
    if key.itemSuffix ~= 0 and key.itemLevel ~= 18 then return "nothing" end
    return key.itemID .. ":" .. (key.itemSuffix or 0)
end
C_AuctionHouse = {
    MakeItemKey = function(id, level, suffix, pet)
        return { itemID = id, itemLevel = level or 0, itemSuffix = suffix or 0, battlePetSpeciesID = pet or 0 }
    end,
    GetItemKeyInfo = function(key) return { itemName = "Copper Chain Pants" .. (TAIL[key.itemSuffix] or "") } end,
    SearchForItemKeys = function(keys)
        asked = {}
        for _, key in ipairs(keys) do asked[KeyText(key)] = true end
    end,
    GetBrowseResults = function() return browse end,
    HasFullBrowseResults = function() return true end,
    GetItemKeySampleLink = function(key) return key.itemSuffix == MONKEY and SAMPLE or nil end,
    SendSearchQuery = function(key) searched = key end,
    GetNumItemSearchResults = function(key) return #(listings[KeyText(key)] or {}) end,
    GetItemSearchResultInfo = function(key, i) return (listings[KeyText(key)] or {})[i] end,
    PlaceBid = function(id, total) bids[#bids + 1] = { id, total } end,
}

local ns = { db = {}, COLORS = setmetatable({}, { __index = function() return "ffffffff" end }) }
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end
ns.Notice = { Show = function() end }
local settings = { snipeCap = 1e8, snipePct = 75, snipeWatch = "priced", snipeSound = false }
local prices = {}
ns.Config = {
    Get = function(_, key) return settings[key] end,
    GetPriceTable = function() return prices end,
    GetRealmKey = function() return "TestRealm" end,
}
local requests = {}
ns.AHQueue = {
    BUDGET_MAX = 8, PRIORITY = { urgent = 10, scan = 90 },
    RecentSendCount = function() return 0 end,
    Request = function(_, r) requests[r.key] = r; return true end,
    Cancel = function(_, key, silent)
        local r = requests[key]
        requests[key] = nil
        if r and r.onGiveUp and not silent then r.onGiveUp() end
        return true
    end,
}
ns.Theme = {}
ns.Widgets = {}
local tip
ns.Widgets.ShowItemTooltip = function(_, _, itemID, name, link) tip = { itemID = itemID, name = name, link = link } end
GameTooltip = { AddLine = function() end, Show = function() end, Hide = function() end }

for _, file in ipairs({ "Core/Util.lua", "Data/Prices.lua", "Logic/Snipe.lua", "UI/SnipeView.lua" }) do
    assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
end
local Prices, Snipe, View = ns.Prices, ns.Snipe, ns.SnipeView
Snipe.noReady = true

-- What the scans keep: the item's mixed price is 80g. A Monkey sells for
-- 142g with one up at 97g (69%), a Wolf for 35g with one at 20g (59%). The
-- Owl is up at 50g and sells for 51g: only the mixed price makes it a deal.
local G = 10000
local function Scan()
    prices[PANTS] = nil
    Prices:Record(PANTS, 80 * G, 20 * G, 5, clock, 20 * G, nil)
    for suffix, row in pairs({ [MONKEY] = { 142, 97 }, [WOLF] = { 35, 20 }, [OWL] = { 51, 50 } }) do
        Prices:RecordSuffix(PANTS, suffix, row[1] * G, row[2] * G, row[2] * G, 1, clock)
    end
end
Scan()
Prices.GetLastScan = function() return clock end

local function FindOf(suffix)
    for _, find in ipairs(Snipe:Finds()) do if find.suffix == suffix then return find end end
end
local function Row(suffix, price, quantity)
    return { itemKey = { itemID = PANTS, itemLevel = 18, itemSuffix = suffix, battlePetSpeciesID = 0 },
        minPrice = price * G, totalQuantity = quantity or 1 }
end
local function Answer(rows)
    if not (requests.snipe and requests.snipe.send()) then return false end
    browse = rows
    Snipe:OnBrowseResults()
    return true
end

-- 1. The last scan's deals.
Snipe:Start()
Wait(0.1)
local monkey, wolf = FindOf(MONKEY), FindOf(WOLF)
same("two deals, a suffix each", #Snipe:Finds(), 2)
check("the Monkey by its own price", monkey and monkey.price == 97 * G and monkey.worth == 142 * G and monkey.deal == 32,
    monkey and monkey.deal)
check("the Wolf by its own", wolf and wolf.price == 20 * G and wolf.worth == 35 * G)
check("no deal made by the mixed price", FindOf(OWL) == nil and FindOf(nil) == nil)

-- A price from TSM is the item's, whatever the suffix.
Prices.PreferredTSM = function() return 80 * G end
check("no worth from the item's TSM price", Snipe:WorthOf(PANTS, "priced", OWL) == 51 * G
    and Snipe:WorthOf(PANTS, "priced", WOLF) == 35 * G)
Prices.PreferredTSM = function() return nil end

-- Readied only once a search has brought its row, so none reads as gone.
if monkey then
    Snipe:Buy(monkey, true)
    check("a suffix from the last scan waits for its row", Snipe.pending == nil and monkey.retryAt ~= nil)
end

-- 2. The search.
check("the answer is read", Answer({ Row(MONKEY, 97), Row(WOLF, 20), Row(OWL, 50) }))
check("each suffix is asked for", asked[PANTS .. ":" .. MONKEY] and asked[PANTS .. ":" .. WOLF])
check("the same finds stay", FindOf(MONKEY) == monkey and FindOf(WOLF) == wolf and #Snipe:Finds() == 2)
check("seen live now", monkey and not monkey.fromScan and monkey.retryAt == nil)

-- 3. The row and its hover.
if monkey and View.FindName then
    check("the row names the suffix", View.FindName(monkey):find("Copper Chain Pants of the Monkey", 1, true) ~= nil,
        View.FindName(monkey))
    View._ShowTooltip({}, monkey)
    same("the hover shows one auction's card", tip.link, SAMPLE)
    same("Tradeskills knows which suffix the card is", Prices.ResolveSuffix(SAMPLE), MONKEY)
    View._ShowTooltip({}, wolf)
    check("no auction to show: the item's card under the full name", tip.link == nil and tip.itemID == PANTS
        and tip.name == "Copper Chain Pants of the Wolf", tip.name)
    View._ShowTooltip({}, { itemID = 2589, kind = "priced" })
    check("a plain find as before", tip.link == nil and tip.itemID == 2589 and tip.name == nil)
else
    check("a find for the Monkey, with its name", false)
end

-- The list holding still under the mouse keeps both.
View.Changed = function() end
View:Hold(true)
same("held, both rows stay", #View:SortedFinds(), 2)
same("and nothing counts as new", View.newCount, 0)
View:Hold(false)

-- 4. The buy.
listings[PANTS .. ":" .. MONKEY] = {
    { auctionID = 11, buyoutAmount = 97 * G, quantity = 1, itemLink = LISTED },
    { auctionID = 12, buyoutAmount = 141 * G, quantity = 1, itemLink = LISTED },
}
listings[PANTS .. ":" .. WOLF] = { { auctionID = 21, buyoutAmount = 20 * G, quantity = 1, itemLink = Link(WOLF, 12700) } }
if monkey then
    Snipe:Buy(monkey)
    requests["snipe-buy"].send()
    check("the buy asks with the row's own key", searched and searched.itemSuffix == MONKEY and searched.itemLevel == 18)
    Snipe:ItemResults(Row(WOLF, 20).itemKey)
    same("another suffix's listings are not its answer", Snipe.pending and Snipe.pending.phase, "asking")
    check("the scanner is told whose listings these are", Snipe:IsReading(PANTS, MONKEY)
        and not Snipe:IsReading(PANTS, WOLF))
    Snipe:ItemResults(searched)
    check("the cheapest Monkey is readied", Snipe.pending and Snipe.pending.auctionID == 11
        and Snipe.pending.total == 97 * G)
    View._ShowTooltip({}, monkey)
    same("its hover is the readied auction's", tip.link, LISTED)
    Snipe.ConfirmOver = function() return 1e12 end
    Snipe:Pay()
    check("the click pays for it", #bids == 1 and bids[1][1] == 11 and bids[1][2] == 97 * G)
    Snipe:Bought()
    check("bought: the Monkey goes, the Wolf stays", FindOf(MONKEY) == nil and FindOf(WOLF) == wolf)
end

-- 5. Gone from the auction house, and ignored.
Snipe:Stop(nil, true)
Scan()
Snipe:Start()
Wait(0.1)
Answer({ Row(WOLF, 20) })
check("one gone leaves the other", FindOf(MONKEY) == nil and FindOf(WOLF) ~= nil)
if FindOf(WOLF) then Snipe:Ignore(FindOf(WOLF)) end
same("the x hides the item", #Snipe:Finds(), 0)
Snipe:Stop(nil, true)
Snipe:Start()
Wait(0.1)
same("and every suffix of it", #Snipe:Finds(), 0)
Snipe:Stop(nil, true)
Snipe:SetIgnored(PANTS, false)

-- A click before the first search answers: asked by a made key, then by one
-- with the item's level, which finds it.
Snipe:Start()
Wait(0.1)
monkey = FindOf(MONKEY)
Snipe:Buy(monkey)
requests["snipe-buy"].send()
Snipe:ItemResults(searched)
check("nothing by the made key: asked with the level", Snipe.pending and Snipe.pending.phase == "asking")
requests["snipe-buy"].send()
same("the second key has it", searched.itemLevel, 18)
Snipe:ItemResults(searched)
check("and the Monkey is readied", Snipe.pending and Snipe.pending.auctionID == 11)
Snipe:CancelBuy()
local up = listings[PANTS .. ":" .. MONKEY]
listings[PANTS .. ":" .. MONKEY] = nil
Snipe:Buy(monkey)
for _ = 1, 2 do requests["snipe-buy"].send(); Snipe:ItemResults(searched) end
check("neither finds it: off the list", Snipe.pending == nil and FindOf(MONKEY) == nil)
listings[PANTS .. ":" .. MONKEY] = up
Wait(5)
Answer({ Row(MONKEY, 97), Row(WOLF, 20) })
check("a search that sees it brings it back", FindOf(MONKEY) ~= nil)
Snipe:Stop(nil, true)

-- The best deal of all: one Monkey at 1g.
Prices:RecordSuffix(PANTS, MONKEY, 1 * G, 1 * G, 1 * G, 1, clock)
Snipe:Start()
Wait(0.1)
check("one far under its average still shows", FindOf(MONKEY) and FindOf(MONKEY).price == 1 * G
    and FindOf(MONKEY).worth == 142 * G)
Snipe:Stop(nil, true)

-- A dear suffix among cheap ones: the item's average is the cheap ones'.
prices[PANTS] = nil
Prices:Record(PANTS, 1 * G, 1 * G, 5, clock, 1 * G, nil)
Prices:RecordSuffix(PANTS, MONKEY, 12 * G, 5 * G, 5 * G, 1, clock)
Snipe:Start()
Wait(0.1)
check("a suffix worth far more than the rest shows", FindOf(MONKEY) and FindOf(MONKEY).worth == 12 * G)
Snipe:Stop(nil, true)
Prices:RecordSuffix(PANTS, WOLF, 6000 * G, 2 * G, 2 * G, 1, clock)
check("an average far above everything is still silly", Snipe:WorthOf(PANTS, "priced", WOLF) == nil)

-- Two of the player's own up, nobody else's: no deal in either.
prices[PANTS] = nil
Prices:Record(PANTS, 80 * G, 10 * G, 2, clock, nil, 10 * G)
Prices:RecordSuffix(PANTS, WOLF, 35 * G, 10 * G, nil, 1, clock)
Prices:RecordSuffix(PANTS, OWL, 51 * G, 30 * G, nil, 1, clock)
Snipe:Start()
Wait(0.1)
same("the player's own are no deals", #Snipe:Finds(), 0)
Snipe:Stop(nil, true)
Scan()

-- 6. To Disenchant, and My Lists.
settings.snipeWatch = "disenchant"
ns.Disenchanter = { Knows = function() return true end }
ns.Disenchant = { IsDisenchantable = function() return true end, GetValue = function() return 100 * G end }
ns.Profit = { NetFromListing = function(_, _, copper) return copper end }
Snipe:Start()
Wait(0.1)
check("to disenchant: every suffix under the materials", FindOf(WOLF) and FindOf(OWL) and not FindOf(MONKEY)
    and FindOf(OWL).worth == 100 * G)
Snipe:Stop(nil, true)
settings.snipeWatch = "lists"
Snipe.ListItems = function() return { [PANTS] = { id = PANTS, want = 1 } }, { PANTS } end
Snipe.LimitFor = function() return 90 * G end
Snipe.Need = function(want) return want or 0 end
Snipe:Start()
Wait(0.1)
same("My Lists: no find a buy could not reach", #Snipe:Finds(), 0)
Snipe:Stop(nil, true)
