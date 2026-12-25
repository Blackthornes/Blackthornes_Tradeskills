-- Blackthornes Tradeskills -- Data/Scanner.lua
-- Auction house scanning.
--
-- Forever exposes C_AuctionHouse.ReplicateItems, retail's bulk snapshot call,
-- so a full sweep is one request plus a read loop rather than hundreds of
-- throttled browse pages. The read loop is still tens of thousands of rows, so
-- it runs through a frame-budgeted worker instead of blocking the client.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Scanner = ns.NewModule("Scanner")

local Util = ns.Util

-- The random suffix a link names, or nil (Util.LinkSuffix, when there).
local function LinkSuffix(link)
    if type(link) ~= "string" or type(Util.LinkSuffix) ~= "function" then return nil end
    -- Only one that could be placed: a stand-in is never a price's key.
    local suffix, sure = Util.LinkSuffix(link)
    if sure == false then return nil end
    return suffix
end

-- Blizzard rate-limits the bulk snapshot hard. Asking more often than this just
-- returns the same cached data and wastes the allowance.
local REPLICATE_COOLDOWN = 15 * 60

-- How long to wait for the quick full scan to answer before scanning page by
-- page instead. It was six seconds, and as the auction house filled up the
-- server took longer than that to build the snapshot: every quick scan gave
-- way to the page-by-page one even hours after the last (2026-10-03).
-- An answer that comes later still is read anyway; see
-- REPLICATE_ITEM_LIST_UPDATE.
local QUICK_SCAN_WAIT = 30

-- The auto scan's quick scan, once a visit, when the last scan is older than
-- this (the owner, 2026-10-28). The same as the server's own cooldown, so the
-- quick scan is ready again by then.
Scanner.AUTO_QUICK_AFTER = 15 * 60

-- A quick scan cut short by leaving the auction house is read again on the
-- way back in, when that is within this long of asking for it. The game
-- keeps the rows it sent, and will not send new ones for fifteen minutes.
-- Short, so the prices are still close to what is listed.
Scanner.REREAD_WITHIN = 5 * 60

-- A browse sweep that never reports itself complete would otherwise page for
-- ever, one throttled request at a time. Only a stop for that: it was 40,
-- about 2,000 rows, and on Forever's auction house everything on later
-- pages kept the price of the scan before, so crafts showed a profit on old
-- prices (a player's report; the owner said build it, 2026-12-06). A sweep
-- now runs to the game's own last page, a few minutes on a big auction
-- house, and 400 pages is far past any seen.
local MAX_BROWSE_PAGES = 400
Scanner.MAX_BROWSE_PAGES = MAX_BROWSE_PAGES

-- How many pages a page-by-page sweep is drawn against when nothing better
-- is known. The game never says how many pages there are, so the bar fills
-- toward a guess and the label gives the real count read so far.
local BROWSE_PAGES_FOR_BAR = 20

-- Rows the game hands out a page.
local BROWSE_PAGE_ROWS = 50

--- How many pages this sweep is likely to be, for the bar: from how many
--- items the last whole scan on this realm saw, a page holding 50 rows.
--- Never fewer than the pages read plus one, so the bar is not full early.
function Scanner:BrowsePagesGuess()
    local guess = BROWSE_PAGES_FOR_BAR
    local key = ns.Config and (ns.Config.GetPriceKey or ns.Config.GetRealmKey)
    key = key and key(ns.Config)
    local seen = ns.db and key and type(ns.db.sweepSeenByRealm) == "table" and tonumber(ns.db.sweepSeenByRealm[key])
    if seen and seen > 0 then
        guess = math.max(guess, math.ceil(seen / BROWSE_PAGE_ROWS))
    end
    return math.max(guess, (self.browsePages or 0) + 1)
end

-- How long to wait for a targeted search to answer before deciding it never
-- will. Leaving the wait open is what left the searching indicator turning.
local SEARCH_TIMEOUT = 8

-- How long one page of a page-by-page sweep may take to answer, timed from
-- when that page was asked for.
local BROWSE_TIMEOUT = 15

-- Enum.ItemCommodityStatus.Commodity, hardcoded only as a fallback.
local COMMODITY_STATUS = (Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity) or 2
local ITEM_STATUS = (Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Item) or 1

Scanner.isAuctionHouseOpen = false
Scanner.isScanning = false

--------------------------------------------------------------------------------
-- Which house a scan belongs to
--------------------------------------------------------------------------------

-- A goblin auction house keeps its own prices (Config:GetPriceTable). A
-- scan stopped by closing the house keeps the rows it read, but by then the
-- house counted as shut, so a goblin scan's rows went into your side's
-- prices (a bug pass, 2026-12-10). So each scan remembers the house it was
-- sent at: `scanHouse` for this visit's scan, `replicateHouse` for the
-- quick scan's snapshot. While the house shuts, `keepingHouse` holds the
-- scan's house (Auctions:AtNeutralHouse), and a snapshot asked for at
-- another house is never read here.

--- The house open now, "home" or "neutral", as prices are kept by it.
function Scanner:HouseNow()
    local auctions = ns.Auctions
    if not (auctions and auctions.CurrentHouse) then return "home" end
    local ok, kind = pcall(auctions.CurrentHouse, auctions)
    return ok and kind == "neutral" and "neutral" or "home"
end

--- True when a quick scan's snapshot was asked for at another house than
--- the one open now. Its rows are not this house's, so they are let go.
function Scanner:SnapshotFromElsewhere()
    return self.replicateHouse ~= nil and self.replicateHouse ~= self:HouseNow()
end

--- Let go of a quick scan's snapshot asked for at another house.
function Scanner:DropSnapshot()
    self.awaitingReplicate = false
    self.stoppedWaiting = nil
    self.replicateUnread = nil
end

--------------------------------------------------------------------------------
-- Identity
--------------------------------------------------------------------------------

-- Undercutting the cheapest listing is only correct when that listing belongs
-- to somebody else. Beating your own auction by a copper just walks your own
-- price down, which on a quiet realm compounds with every relist.

local function GetPlayerIdentity()
    if Scanner.playerName then
        return Scanner.playerName, Scanner.playerFullName, Scanner.playerSurname, Scanner.playerRealm
    end

    local ok, name = pcall(UnitName, "player")
    Scanner.playerName = (ok and name) or "?"

    -- An empty name (Forever 1.60.1 gives one) is no realm: "" would
    -- tell every listing of yours apart from you, and you would undercut
    -- yourself. Tested and copied inside the pcall, as a dungeon can hand
    -- back a name that raises when compared.
    local realmOk, realm = pcall(function()
        local value = GetRealmName()
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    if realmOk and realm then
        -- ownerFullName arrives as Name-Realm with spaces stripped.
        Scanner.playerRealm = realm:gsub("%s", "")
        Scanner.playerFullName = Scanner.playerName .. "-" .. Scanner.playerRealm
    end

    -- Forever lets any number of characters share a first name, so a first
    -- name alone is not you. Asked once a session: finding it looks through
    -- the game's functions, which is far too slow to do for every row.
    if ns.Config and ns.Config.ReadSurname then
        local surnameOk, surname = pcall(ns.Config.ReadSurname, ns.Config)
        if surnameOk and type(surname) == "string" and surname ~= "" then
            Scanner.playerSurname = surname
        end
    end

    return Scanner.playerName, Scanner.playerFullName, Scanner.playerSurname, Scanner.playerRealm
end

-- A seller's name and realm, from "Name" or "Name-Realm".
local function SplitOwner(text)
    if type(text) ~= "string" or text == "" then return nil end

    local name, realm = text:match("^(.-)%-([^%-]+)$")
    if not name or name == "" then return text, nil end

    return name, (realm:gsub("%s", ""))
end

function Scanner:IsOwnAuction(owner, ownerFullName)
    local name, fullName, surname, realm = GetPlayerIdentity()

    -- With a last name known, only the whole name is you. A rival who shares
    -- your first name used to be read as you, and your own listings were then
    -- never undercut against theirs.
    if surname then
        local wanted = name .. " " .. surname

        local function Matches(text)
            local rowName, rowRealm = SplitOwner(text)
            if rowRealm and realm and rowRealm ~= realm then return false end

            -- A row that carries only a first name cannot be told apart, and
            -- whether Forever writes the seller that way is not yet known.
            -- Reading your own listing as a rival's would have you undercut
            -- yourself, which costs more than the rare same-name rival.
            if rowName and not rowName:find(" ", 1, true) then return rowName == name end

            return rowName == wanted
        end

        return Matches(ownerFullName) or Matches(owner)
    end

    -- No last name to go on (a character without one, or a client that will
    -- not say), so the first name is all there is.
    if ownerFullName and fullName and ownerFullName == fullName then return true end
    if owner and owner == name then return true end

    return false
end

--------------------------------------------------------------------------------
-- Commodity status cache
--------------------------------------------------------------------------------

-- Whether an item is a commodity decides how to read its price, and the answer
-- never changes for an item, so it is kept in the database and travels with
-- it. It used to live only for the session, and only for items you happened
-- to be holding: every craft you had not made yet was priced as an item
-- auction, whole-silver step included, so a 45c commodity showed as 1s.
local sessionCommodity = {}

local function CommodityStore()
    if not ns.db then return sessionCommodity end
    ns.db.commodity = ns.db.commodity or {}
    return ns.db.commodity
end

-- Items looked for in the bags and not found, cleared whenever the bags
-- change and never trusted for long in case that event is missed. A full
-- scan asked about every row, and for anything not held that was a walk of
-- every bag slot per row.
local notHeld = {}
local NOT_HELD_SECONDS = 10

function Scanner:ForgetNotHeld()
    notHeld = {}
end

--- Find an item in the bags, as an ItemLocation.
--
-- GetItemCommodityStatus wants a location rather than an ID, so commodity
-- status can only be determined for something you are actually holding.
local function LocateInBags(itemID)
    if type(_G.ItemLocation) ~= "table" then return nil end

    -- Every container being carried, not the four ordinary bags: an item held
    -- only in a reagent bag would otherwise have no commodity status, and
    -- commodity status is what decides how the thing is priced and listed.
    for _, bag in ipairs(ns.Inventory:GetCarriedBags()) do
        local slotsOk, slots = pcall(C_Container.GetContainerNumSlots, bag)

        if slotsOk and slots then
            for slot = 1, slots do
                local infoOk, info = pcall(C_Container.GetContainerItemInfo, bag, slot)

                if infoOk and info and info.itemID == itemID then
                    -- A colon method: ItemLocation has to be passed as self.
                    local ok, location =
                        pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)

                    if ok and location then
                        local validOk, valid = pcall(location.IsValid, location)
                        if validOk and valid then return location end
                    end
                end
            end
        end
    end
end

--- Every item ID in the carried bags, as a set, or nil when they can't be read.
--
-- A quick scan asks about thousands of items, almost none of them held.
-- Looking once and handing the set to IsCommodity spares a walk of every
-- bag slot for each item that isn't there.
function Scanner.HeldItems()
    if type(_G.ItemLocation) ~= "table" or not (ns.Inventory and ns.Inventory.GetCarriedBags) then
        return nil
    end

    local held = {}
    for _, bag in ipairs(ns.Inventory:GetCarriedBags()) do
        local slotsOk, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if slotsOk and slots then
            for slot = 1, slots do
                local infoOk, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if infoOk and info and info.itemID then held[info.itemID] = true end
            end
        end
    end
    return held
end

--- Does the auction house sell this by the stack rather than as one listing?
--
-- This decides whether posting uses PostCommodity or PostItem, and getting it
-- wrong means the auction house declines the listing with no explanation.
--
-- On this client GetItemCommodityStatus takes an ItemLocation. An item ID, an
-- item link and an item key are all rejected with "bad argument #1", which a
-- pcall turns into a silent "not a commodity" for everything.
function Scanner:IsCommodity(itemID, location, held)
    return self:GetCommodityStatus(itemID, location, held) == true
end

--- Commodity or not, or nil when nobody has been able to say yet.
--
-- Three answers rather than two, because "not known" and "not a commodity"
-- want different handling from anything estimating a price: the second is a
-- whole-silver item auction, the first is a guess either way.
--
-- @param location  optional ItemLocation the caller already holds, as the
--   posting path does. It is asked about directly, so a listing never
--   depends on the bag memo below being fresh.
-- @param held  optional set from Scanner.HeldItems: an item not in it is
--   not looked for in the bags.
function Scanner:GetCommodityStatus(itemID, location, held)
    if not itemID then return nil end

    local known = CommodityStore()[itemID]
    if known ~= nil then return known end

    -- Most of a full scan's items stop here.
    if held and not location and not held[itemID] then return nil end

    if not Util.HasFunction("C_AuctionHouse.GetItemCommodityStatus") then
        return nil
    end

    if not location then
        local missedAt = notHeld[itemID]
        if missedAt and (GetTime() - missedAt) < NOT_HELD_SECONDS then return nil end

        location = LocateInBags(itemID)
        if not location then
            -- Not held, so there is nothing to ask about. Remembered only
            -- briefly: the answer becomes available as soon as one is in
            -- the bags.
            notHeld[itemID] = GetTime()
            return nil
        end
    end

    local ok, status = pcall(C_AuctionHouse.GetItemCommodityStatus, location)
    if not ok then
        if not self.warnedCommodityStatus then
            self.warnedCommodityStatus = true
            ns.Warn(L["the game wouldn't say whether this item is a commodity, so posting it may go wrong."])
        end
        return nil
    end

    -- Only a clear answer is kept for good. Unknown (0, item data not in yet)
    -- was saved as "not a commodity" and priced listings per stack.
    if status ~= COMMODITY_STATUS and status ~= ITEM_STATUS then return nil end
    local result = (status == COMMODITY_STATUS)

    self:LearnCommodity(itemID, result)
    return result
end

--- GetCommodityStatus for an item not known yet, from the bag slot the
--- caller found it in.
function Scanner:LearnFromSlot(itemID, bag, slot)
    if CommodityStore()[itemID] ~= nil or type(_G.ItemLocation) ~= "table" then return end
    if not Util.HasFunction("C_AuctionHouse.GetItemCommodityStatus") then return end
    local ok, location = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if not ok or not location then return end
    local validOk, valid = pcall(location.IsValid, location)
    if validOk and valid then self:GetCommodityStatus(itemID, location) end
end

--- Remember what a search or the client said about an item.
--
-- A targeted search answers through one of two events, and which one is the
-- status: a commodity's book arrives as COMMODITY_SEARCH_RESULTS_UPDATED and
-- an item auction's as ITEM_SEARCH_RESULTS_UPDATED. So the status can be
-- learned for something you have never held, which is most of what the
-- Profit tab is pricing.
function Scanner:LearnCommodity(itemID, isCommodity)
    if not itemID or type(isCommodity) ~= "boolean" then return end
    CommodityStore()[itemID] = isCommodity
end

--------------------------------------------------------------------------------
-- Full scan
--------------------------------------------------------------------------------

--- Whether a scan of any kind can run.
--
-- The bulk snapshot being rate limited is not a reason to refuse: browsing
-- is slower but always available, so the button should still work.
function Scanner:CanFullScan()
    if not self.isAuctionHouseOpen then
        return false, L["the auction house must be open"]
    end
    if self.isScanning then
        return false, L["a scan is already running"]
    end
    if self.scanQueued or self.browseQueued then
        return false, L["a scan is already waiting to start"]
    end

    local caps = ns.Compat:Get().auction
    if not caps.hasReplicate and not caps.hasBrowseQuery then
        return false, L["Scanning doesn't work here."]
    end

    return true
end

--- Seconds until the bulk snapshot is usable again, or nil if it is ready.
function Scanner:GetSnapshotCooldown()
    if not ns.Compat:Get().auction.hasReplicate then return nil end

    local last = ns.db and ns.db.lastReplicateRequest or 0
    local remaining = REPLICATE_COOLDOWN - (time() - last)

    return remaining > 0 and remaining or nil
end

--- opts.quickOnly (the auto scan's quick scan): only the quick full scan,
--- said nothing about in chat. When it is not ready, nothing starts; when it
--- does not answer or comes back empty, it stops quietly rather than
--- sweeping page by page.
function Scanner:StartFullScan(opts)
    local quickOnly = type(opts) == "table" and opts.quickOnly == true
    local allowed, reason = self:CanFullScan()
    if not allowed then
        if not quickOnly then ns.Print(reason) end
        return false
    end
    if quickOnly and (not ns.Compat:Get().auction.hasReplicate or self:GetSnapshotCooldown()) then
        return false
    end
    self.quickOnly = quickOnly

    self.scanStartedAt = GetTime()
    -- Wall-clock start, so a finished scan can tell its own records from
    -- ones a search wrote while it ran (Prices:ClearMissing).
    self.scanStartedWall = time()

    -- Snapshot when it is available, browse when it is not. Both end up in
    -- the same price database.
    local cooldown = self:GetSnapshotCooldown()
    if cooldown and ns.db.lastReplicateByOther then
        -- With Auctionator loaded it is most likely the one that asked, and
        -- its scan when the auction house opens is a setting it can turn off.
        if type(rawget(_G, "Auctionator")) == "table" then
            ns.Print(L["Another addon just did a full scan, so doing a page by page scan instead. Turn off Auctionator's scan when the auction house opens to get the quick scan back."])
        else
            ns.Print(L["Another addon just did a full scan, so doing a page by page scan instead."])
        end
        return self:StartBrowseScan()
    end
    if cooldown then
        -- Says when it was last used as well, so a cooldown nobody remembers
        -- starting can be checked against what the player was doing then.
        ns.Print(L.Format("the quick full scan was last used %s and can be used again in %s, so scanning page by page instead",
            Util.FormatAgeAgo(REPLICATE_COOLDOWN - cooldown),
                cooldown < 60 and L["under a minute"] or Util.FormatAge(cooldown)))
        return self:StartBrowseScan()
    end

    if not quickOnly then ns.Print(L["asking for a quick full scan..."]) end

    -- Queued rather than sent. A scan is the addon's heaviest use of a channel
    -- the player is also posting on, so it waits behind anything they clicked
    -- and behind Blizzard's own sell frame. isScanning is set when the request
    -- actually goes out, so a queued scan does not grey out the Post button.
    self.scanQueued = true

    ns.AHQueue:Request({
        name = "quick full scan",
        key = "scan",
        priority = ns.AHQueue.PRIORITY.scan,
        expires = 60,

        send = function()
            Scanner.scanQueued = false
            Scanner.isScanning = true

            -- Stamped here, when the request really goes out, and not when it
            -- was queued. A queued scan can wait behind the player's posting
            -- and then give up, or be cancelled by closing the auction house,
            -- and stamping it at queue time started a fifteen minute cooldown
            -- for a scan the server never heard about.
            ns.db.lastReplicateRequest = time()
            ns.db.lastReplicateAnswered = nil
            ns.db.lastReplicateByOther = nil
            Scanner.awaitingReplicate = true
            Scanner.replicateHouse = Scanner:HouseNow()
            Scanner.scanHouse = Scanner.replicateHouse

            Scanner.sendingOwnReplicate = true
            local sent = pcall(C_AuctionHouse.ReplicateItems)
            Scanner.sendingOwnReplicate = false
            if not sent then
                Scanner.awaitingReplicate = false
                if Scanner.quickOnly then
                    Scanner:StopQuickOnly()
                    return true
                end
                ns.Print(L["the game refused the quick full scan, so scanning page by page instead"])
                Scanner:StartBrowseScan()
                return true
            end

            -- ReplicateItems is throttled server-side to roughly once every
            -- fifteen minutes, and when it is on cooldown it does not answer at
            -- all -- no event, no error. Our own cooldown record can also be
            -- lost, so silence here is expected rather than exceptional. Fall
            -- back to browsing instead of leaving the player watching nothing.
            -- A big auction house is also slow to answer, so the wait is
            -- generous and a late answer still takes over from the browse.
            Scanner.timeoutHandle = C_Timer.NewTimer(QUICK_SCAN_WAIT, function()
                Scanner.timeoutHandle = nil
                if Scanner.isScanning and not Scanner.isReading then
                    -- Still listening: a late answer is read all the same.
                    if Scanner.quickOnly then
                        Scanner:StopQuickOnly()
                        return
                    end
                    ns.Print(L.Format("the quick full scan has not answered in %d seconds, so scanning page by page until it does",
                        QUICK_SCAN_WAIT))
                    Scanner:StartBrowseScan()
                end
            end)

            return true
        end,

        onGiveUp = function()
            Scanner.scanQueued = false

            if not Scanner.isScanning then
                if not Scanner.quickOnly and not (ns.AHQueue and ns.AHQueue.IsFlushing and ns.AHQueue:IsFlushing()) then
                    ns.Print(L["the auction house stayed busy; the scan was not sent."])
                end
                if ns.UI then ns.UI:OnScanComplete() end
            end
        end,
    })

    return true
end

--------------------------------------------------------------------------------
-- Browse scan
--------------------------------------------------------------------------------

-- The paged fallback. It returns less per item than the bulk snapshot -- the
-- cheapest listing and the total quantity, rather than the whole order book --
-- but it is not rate limited, so it always works. Exact rival prices come from
-- the targeted search done before posting anyway.

--- Would a search the player clicks now cut a scan short? A page-by-page
--- sweep reads the game's one set of search results, so a search sent
--- under it ends it early. The auto scan's quiet quick scan reads its own
--- rows and never turns into a sweep, so a search may go out beside it:
--- refusing it left a list's Search All showing nothing on the first visit
--- of a session (a player's report, 2026-12-13). The Scan button's quick
--- scan can still turn into a sweep, so it waits.
function Scanner:SearchWouldCutShort()
    if self.isBrowsing or self.browseQueued then return true end
    return self.isScanning == true and not self.quickOnly
end

function Scanner:StartBrowseScan()
    if self.isBrowsing or self.browseQueued then return false end

    if not Util.HasFunction("C_AuctionHouse.SendBrowseQuery") then
        self.isScanning = false
        ns.Warn(L["this version of the game does not let addons scan page by page either"])
        return false
    end

    self.browsePages = 0
    self.browseRowsSeen = nil
    self.browseLast = nil
    -- A page by page scan is the player's own, never the quiet auto scan,
    -- so listing waits for it as before.
    self.quickOnly = false
    self.scanStartedAt = self.scanStartedAt or GetTime()

    -- isBrowsing is deliberately not set yet. It means "our browse query is out
    -- and the next results event is ours", and setting it while the request is
    -- still waiting its turn would make us read the player's own search as a
    -- scan -- and then page through it, one throttled request at a time.
    self.browseQueued = true

    ns.Print(L["scanning the auction house page by page..."])

    if self.verbose then
        -- A rejected event registration is silent and looks exactly like a
        -- hung scan, so state it up front.
        local unknown = ns.GetUnknownEvents()
        for _, event in ipairs({
            "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
            "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
        }) do
            ns.PrintRaw(("  %s: %s"):format(event,
                unknown[event] and "|cffe5604fREJECTED|r" or "|cff4fd18bregistered|r"))
        end
    end

    self:QueueBrowseQuery("", {
        onSend = function()
            Scanner.browseQueued = false
            Scanner.isScanning = true
            Scanner.isBrowsing = true
            Scanner.browseForeign = false
            Scanner.scanHouse = Scanner:HouseNow()
        end,

        onGiveUp = function()
            Scanner.browseQueued = false
            Scanner.isScanning = false
            Scanner.isBrowsing = false

            if not (ns.AHQueue and ns.AHQueue.IsFlushing and ns.AHQueue:IsFlushing()) then
                ns.Warn(L["the auction house stayed busy; the scan was not sent."])
            end
            if ns.UI then ns.UI:OnScanComplete() end
        end,
    })

    return true
end

--- Send one browse query, paced, and start the no-answer timer when it goes.
--
-- The timeout is armed on send rather than on queue: a request still waiting its
-- turn has not failed to answer, and warning about it was how a polite wait
-- looked like a hung scan.
function Scanner:QueueBrowseQuery(searchString, opts)
    opts = opts or {}

    ns.AHQueue:Request({
        name = "browse query",
        key = "browse",
        priority = ns.AHQueue.PRIORITY.scan,
        expires = 60,
        onGiveUp = opts.onGiveUp,

        send = function()
            if opts.onSend then opts.onSend() end

            -- Marked so the watch on every browse send (OnEnable) can tell
            -- this one from a search somebody else started.
            Scanner.sendingOwnBrowse = true
            local ok = pcall(C_AuctionHouse.SendBrowseQuery, {
                searchString = searchString or "",
                sorts = {},
                filters = {},
                itemClassFilters = {},
                minLevel = 0,
                maxLevel = 0,
            })
            Scanner.sendingOwnBrowse = false

            if not ok then
                ns.Warn(L["the game refused the page-by-page scan"])
                return false
            end

            Scanner:ArmBrowseTimeout()

            return true
        end,
    })
end

--- Start (or restart) the wait for the next page of a sweep to answer.
--
-- Armed each time a request actually goes out, the first query and every
-- page after it, and stopped when a page lands. It used to be armed once, on
-- the first query, and never again. Paging is paced at eight requests in
-- fifteen seconds, so a sweep still going strong reached page 8 just as that
-- one timer ran out, and was declared dead while it was waiting its turn.
function Scanner:ArmBrowseTimeout()
    if self.browseTimeout then self.browseTimeout:Cancel() end

    self.browseTimeout = C_Timer.NewTimer(BROWSE_TIMEOUT, function()
        Scanner.browseTimeout = nil
        if not Scanner.isBrowsing then return end

        ns.Warn(L.Format("the page-by-page scan stopped answering after %ds, so keeping the %d page(s) read",
            BROWSE_TIMEOUT, Scanner.browsePages or 0))

        -- Finish it properly rather than just stopping: save what was read,
        -- hide the progress bar and give the Scan button back. Only setting
        -- the flags left the bar sitting at its last value for good.
        Scanner:CommitBrowseResults(Scanner:SweepSoFar())

        -- Blizzard's own list is waiting on the same results we are, so a
        -- query that never answered leaves its spinner turning.
        Scanner:SettleSearchDisplay("the page-by-page scan did not answer")
    end)
end

function Scanner:StopBrowseTimeout()
    if self.browseTimeout then
        self.browseTimeout:Cancel()
        self.browseTimeout = nil
    end
end

function Scanner:Report(...)
    if self.verbose then
        ns.Print(...)
    else
        ns.Debug(...)
    end
end

-- @param event, added  as the game sends them. AUCTION_HOUSE_BROWSE_RESULTS_ADDED
--   hands over the rows of the new page; they are added to the rows this
--   sweep already holds. The whole list was read again for every page, and
--   it grows with each one: thousands of rows a page late in a long sweep.
--   Any other call reads the whole list, as before.
function Scanner:OnBrowseResults(event, added)
    if not self.isBrowsing then
        -- Somebody else's query filled the shared results -- the player's own
        -- search, most likely. There is nothing of ours to page or to finish,
        -- but the rows are real prices and reading them is free.
        local learned = self:CapturePassiveBrowse()
        pcall(self.SettleNameSearch, self)

        -- Or fast listing's one search for the whole Sell list.
        if ns.Posting and ns.Posting.OnCheckResults then
            pcall(ns.Posting.OnCheckResults, ns.Posting)
        end

        -- The Snipe tab's own small search.
        if ns.Snipe and ns.Snipe.OnBrowseResults then
            pcall(ns.Snipe.OnBrowseResults, ns.Snipe)
        end

        self:Report(("picked up %d price(s) from a search the addon did not start")
            :format(learned))
        if learned > 0 then self:RedrawAfterLearn() end
        return
    end

    local ok, results
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and type(added) == "table"
        and type(self.browseLast) == "table" and not self.browseForeign then
        results = self.browseLast
        for i = 1, #added do results[#results + 1] = added[i] end
        ok = true
    else
        ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    end
    if not ok or type(results) ~= "table" then
        self:Report("the search results could not be read")
        return
    end

    -- A page arrived, so the wait for it is over. The next one is timed from
    -- when it is actually asked for, not from now.
    self:StopBrowseTimeout()

    self:Report(("page %d: %d row(s)"):format(self.browsePages + 1, #results))

    -- Browse results accumulate across the pages of one query, so a set that has
    -- shrunk is not our sweep any more: a different query -- the player's own
    -- search, most likely -- has taken the shared results over. Paced paging made
    -- a sweep long enough for that to be likely, so take the smaller set as the
    -- end of ours rather than paging through somebody else's search.
    --
    -- "What was read so far" is the last page of ours, kept below: by now the
    -- shared results hold the other search, and committing those kept its
    -- twenty rows and threw the sweep away. Likewise once anybody else's
    -- search has gone out, the next page cannot be trusted to be ours.
    if (self.browseRowsSeen and #results < self.browseRowsSeen) or self.browseForeign then
        self:Report("another search replaced the results; keeping what was read so far")
        self:CommitBrowseResults(self:SweepSoFar())
        return
    end

    self.browseRowsSeen = #results
    self.browseLast = results
    self.browsePages = self.browsePages + 1

    local full = true
    -- Whether the game said, in so many words, that this set is whole. Only
    -- that may mark unseen items sold out; assuming it (no function, or a
    -- call that failed) is fine for "stop paging" but not for clearing.
    local saidWhole = false
    if Util.HasFunction("C_AuctionHouse.HasFullBrowseResults") then
        local fullOk, hasFull = pcall(C_AuctionHouse.HasFullBrowseResults)
        full = (not fullOk) or hasFull
        saidWhole = fullOk and hasFull == true
    end

    if not full and self.browsePages < MAX_BROWSE_PAGES then
        -- Results accumulate, so simply ask for the next page.
        if ns.UI and ns.UI.SetScanProgress then
            ns.UI:SetScanProgress(math.min(0.95, self.browsePages / self:BrowsePagesGuess()))
        end

        -- Paced like everything else. This used to fire the instant each page
        -- landed, which is a request per server reply for as long as the sweep
        -- ran -- the single largest drain on an allowance the player's own
        -- posting needs a share of.
        --
        -- A page can land while the last ask for one is still waiting its
        -- turn, when something else asked for more of the same results.
        -- Queued again under the same key, the waiting one was replaced and
        -- its give-up ran, which ended the sweep after that page. It is
        -- taken out quietly first instead.
        if ns.AHQueue.Cancel then ns.AHQueue:Cancel("browse-more", true) end

        ns.AHQueue:Request({
            name = "browse page",
            key = "browse-more",
            priority = ns.AHQueue.PRIORITY.scan,
            expires = 60,

            send = function()
                if not Scanner.isBrowsing then return true end
                if not pcall(C_AuctionHouse.RequestMoreBrowseResults) then return false end

                Scanner:ArmBrowseTimeout()
                return true
            end,

            onGiveUp = function()
                -- Commit what we have rather than abandon the sweep: a partial
                -- price update beats none, and it releases the shared results.
                if not Scanner.isBrowsing then return end

                -- Not when the auction house has just closed, though: the
                -- queue lets its waiting requests go before the scanner hears
                -- of the close, and this read a walk-away as a finished scan.
                -- The scanner's own close handler cancels the scan.
                if ns.AHQueue.IsFlushing and ns.AHQueue:IsFlushing() then return end

                Scanner:CommitBrowseResults(Scanner:SweepSoFar())
            end,
        })
        return
    end

    -- Only a sweep the game says is whole may mark missing items sold out.
    -- One stopped at the page cap has not looked everywhere, and results
    -- after anybody else's search went out may be that search's, not ours:
    -- the results slot is shared, and a first page cannot tell them apart.
    --
    -- Nor is one stopped at the cap a full scan at all. Stamped as one, it
    -- hid the deals on the pages it never reached (they looked older than
    -- the scan), so it is reported as stopped at the page limit instead.
    local capped = not full
    self:CommitBrowseResults(results, {
        ended = not capped,
        capped = capped,
        whole = full and saidWhole and not self.browseForeign,
    })
end

--- The rows of the last page this sweep accepted as its own.
function Scanner:SweepSoFar()
    if self.browseLast then return self.browseLast end
    local ok, partial = pcall(C_AuctionHouse.GetBrowseResults)
    return (ok and type(partial) == "table") and partial or {}
end

--- Read one browse row into a rival price and an own price.
--
-- A browse row is one price for the whole item, and its only clue about
-- ownership is containsOwnerItem, which means "you have at least one listing
-- of this item among these results". It does NOT mean the cheapest listing
-- is yours, and reading it that way is how a rival who had undercut you got
-- recorded as you: rivalMin went to nil, the Profit tab said you held the
-- lowest, and the listing sat.
--
-- So the flag is settled against your own auctions as last read back: the
-- row is yours only when you have this item listed at exactly that price.
-- Otherwise the price is a rival's, and your own price is whatever is known.
-- When your auctions have never been read the row counts as a rival's:
-- undercutting yourself by a silver costs less than never undercutting
-- anybody.
--
-- A row at your own price says nothing about rivals AT that price. Measured
-- 2026-09-20 on Heavy Woolen Gloves: we listed at 63s and 64s, and other
-- sellers sat at 63s and 64s too. The row reads 63s, yours, and only an
-- exact search can tell that tie from a lead. So a rival already on record
-- at or above your price is kept -- the row does not contradict it -- and
-- the third value asks the caller to settle the row with an exact search
-- when nothing is on record.
--
-- @return rivalMin, ownMin, unsettled
local function SplitBrowseRow(itemID, price, ownerFlag)
    if ownerFlag ~= true then return price, nil, false end

    local own = ns.Auctions and ns.Auctions.GetOwnMinPrice
        and ns.Auctions:GetOwnMinPrice(itemID) or nil
    local record = ns.Prices.Get and ns.Prices:Get(itemID) or nil

    if own and own == price then
        local rival = record and record.rivalMin
        if rival and rival >= price then return rival, price, false end
        return nil, price, true
    end

    return price, own or (record and record.ownMin) or nil, false
end

Scanner.SplitBrowseRow = SplitBrowseRow

--- Keep the price of each random suffix a combined browse row saw.
--- `follow` when the rows are not all of the item: its cheapest then moves
--- with them (Prices:RecordSuffixRow), as nothing else wrote it.
function Scanner.RecordRowSuffixes(item, now, follow)
    if type(item.suffixes) ~= "table" or not (ns.Prices and ns.Prices.RecordSuffix) then return end
    for suffix, own in pairs(item.suffixes) do
        if follow then
            ns.Prices:RecordSuffixRow(item.itemID, suffix, own.price, own.rival, own.quantity, now)
        else
            ns.Prices:RecordSuffix(item.itemID, suffix, own.price, own.price, own.rival, own.quantity, now)
        end
    end
end

-- Gear that can carry a random suffix: weapons and armour (classes 2 and 4)
-- of green quality or better. Only these rows of a full scan are asked for
-- their link, so a scan of the whole auction house asks for few.
local SUFFIX_CLASSES = { [2] = true, [4] = true }

function Scanner.MayHaveSuffix(itemID, quality, memo)
    if type(quality) ~= "number" or quality < 2 then return false end
    if memo and memo[itemID] ~= nil then return memo[itemID] end

    local classID
    local api = _G.C_Item
    local instant = type(api) == "table" and api.GetItemInfoInstant or _G.GetItemInfoInstant
    if type(instant) == "function" then
        local ok, _, _, _, _, _, class = pcall(instant, itemID)
        if ok then classID = tonumber(class) end
    end

    local may = classID ~= nil and SUFFIX_CLASSES[classID] == true
    if memo then memo[itemID] = may end
    return may
end

--- The suffix of a full scan's row, or nil. Read inside a pcall.
function Scanner.ReplicateSuffix(index)
    if not Util.HasFunction("C_AuctionHouse.GetReplicateItemLink") then return nil end
    local ok, link = pcall(C_AuctionHouse.GetReplicateItemLink, index)
    if not ok or type(link) ~= "string" then return nil end
    return LinkSuffix(link)
end

--- Browse rows put together into one reading per item.
--
-- An item can come back as several rows, one per item key: gear with a
-- random suffix ("of the Bear", "of the Eagle") shares one itemID. Recorded a
-- row at a time, each row overwrote the one before, so the item kept
-- whichever row came last as its cheapest and its count, and was counted as
-- scanned once per row. Taken together, the cheapest row is the price and
-- the counts add up. Whose price each row is still goes through
-- SplitBrowseRow, row by row.
--
-- @param seen optional set, filled with every itemID a row names, priced or not
-- @return items in the order first seen, each { itemID, price, quantity,
--   rivalMin, ownMin, ask }, then the rows with no item or price, then the
--   rows priced past what anyone could pay
local function CombineBrowseRows(results, seen)
    local items, byItem = {}, {}
    local skipped, implausible = 0, 0

    for _, result in ipairs(results) do
        local itemID = result.itemKey and result.itemKey.itemID
        local price = result.minPrice

        if itemID and seen then seen[itemID] = true end

        if not (itemID and price and price > 0) then
            skipped = skipped + 1

        -- A browse row carries one price and nothing to fall back on, so a
        -- row priced past what anyone could pay is passed over whole
        -- rather than recorded as what the item is worth.
        elseif not ns.Prices.IsCredible(price) then
            implausible = implausible + 1

        else
            local rivalMin, ownMin, ask = SplitBrowseRow(itemID, price, result.containsOwnerItem)

            local item = byItem[itemID]
            if not item then
                item = { itemID = itemID, price = price, quantity = 0 }
                byItem[itemID] = item
                items[#items + 1] = item
            end

            item.price = math.min(item.price, price)
            item.quantity = item.quantity + (result.totalQuantity or 0)

            -- A row for one random suffix also keeps that suffix's own price
            -- (Prices:RecordSuffix), beside the item's.
            local suffix = tonumber(result.itemKey.itemSuffix) or 0
            if suffix ~= 0 then
                if ns.Prices.LearnKeyName then ns.Prices:LearnKeyName(result.itemKey) end
                item.suffixes = item.suffixes or {}
                local own = item.suffixes[suffix]
                if not own then
                    own = { price = price, quantity = 0 }
                    item.suffixes[suffix] = own
                end
                own.price = math.min(own.price, price)
                own.quantity = own.quantity + (result.totalQuantity or 0)
                if rivalMin and (not own.rival or rivalMin < own.rival) then own.rival = rivalMin end
            end
            if rivalMin and (not item.rivalMin or rivalMin < item.rivalMin) then item.rivalMin = rivalMin end
            if ownMin and (not item.ownMin or ownMin < item.ownMin) then item.ownMin = ownMin end
            item.ask = item.ask or ask
        end
    end

    -- A row at your own price wants an exact search only while no rival is
    -- known. Another row of the item naming one settles it, the same way a
    -- rival already on record does in SplitBrowseRow.
    for _, item in ipairs(items) do
        item.ask = item.ask and item.rivalMin == nil
    end

    return items, skipped, implausible
end

--- @param opts.ended true when paging reached its natural end, so this was
---   a full scan rather than one cut short.
--- @param opts.capped true when paging stopped at the page limit, so the
---   end of the auction house was never reached.
--- @param opts.whole true when the sweep read the whole auction house, so an
---   item it did not see has sold out. Partial sweeps leave the rest alone.
---   Passing true is the same as both.
-- Seconds the next seller's price stands while your own listing is the
-- cheapest and hides it from a page-by-page scan.
Scanner.RIVAL_KEPT = 15 * 60

-- Sweeps longer than this are recorded over several frames.
Scanner.COMMIT_AT_ONCE = 100

function Scanner:CommitBrowseResults(results, opts)
    if opts == true then opts = { ended = true, whole = true } end
    opts = opts or {}
    local complete = opts.whole == true

    self:StopBrowseTimeout()
    self.browseLast = nil

    self.isBrowsing = false
    self.isScanning = false

    local recorded = 0
    local now = time()
    local unsettled = {}
    local lonelyLow = {}
    local seen = {}

    local items, skipped, implausible = CombineBrowseRows(results, seen)
    local scanned = {}
    local crafts = Scanner.CraftItems()

    local function One(item)
        -- Your listing is the cheapest, so the page says nothing about the
        -- next seller, whose price on record may be days old. A craft sells
        -- at that price, so it is searched when nothing read it lately.
        local before = ns.Prices:Get(item.itemID)
        if crafts[item.itemID] and not item.ask and item.ownMin and item.ownMin == item.price
            and item.rivalMin and now - (before and before.ladderAt or 0) > Scanner.RIVAL_KEPT then
            item.ask = true
        end

        -- A browse row is one price, not a book, so market and minimum are
        -- the same figure here: the item's cheapest row.
        local _, held = ns.Prices:Record(item.itemID, item.price, item.price, item.quantity, now,
            item.rivalMin, item.ownMin)
        Scanner.RecordRowSuffixes(item, now)

        if item.ask then unsettled[#unsettled + 1] = item.itemID end

        -- One cheap listing far under the usual price (Prices.BrowseLow):
        -- a search for the item settles it, and until then a click asks
        -- first rather than list at the scan's price.
        if held == "lone low" then
            lonelyLow[#lonelyLow + 1] = item.itemID
        else
            scanned[item.itemID] = true
        end

        recorded = recorded + 1
    end

    local function Finish()
        -- Every item the scan priced lists on one click for a while.
        if ns.Posting and ns.Posting.NoteScanned then ns.Posting:NoteScanned(scanned, complete) end

        if skipped > 0 then
            self:Report(("%d row(s) had no item or price"):format(skipped))
        end

        -- Plus anything Prices itself refused, so a price that got past the row
        -- filter and was stopped at the database is still reported rather than
        -- quietly dropped.
        implausible = implausible + ns.Prices:TakeImplausibleCount()

        if implausible > 0 then
            local ceiling = Util.FormatMoney(ns.Prices.MAX_CREDIBLE_COPPER, { noColor = true, short = true })
            if implausible == 1 then
                ns.Print(L.Format("%d listing ignored: priced above %s", implausible, ceiling))
            else
                ns.Print(L.Format("%d listings ignored: priced above %s", implausible, ceiling))
            end
        end

        for _, itemID in ipairs(lonelyLow) do unsettled[#unsettled + 1] = itemID end
        self:FollowUpOwned(unsettled, crafts)

        local soldOut = 0
        if complete then
            local why
            soldOut, why = ns.Prices:ClearMissingIfWhole(seen, self.scanStartedWall, now)
            if why then self:Report(why .. ", so no item is marked sold out") end
        end

        self.verbose = false

        -- Only a scan that ran to its end counts as a full scan. A cut-short one
        -- stamped as full hid every deal it had not reached (they looked older
        -- than the scan) and put off the next automatic scan for two days.
        local elapsed = GetTime() - (self.scanStartedAt or GetTime())
        if opts.ended then
            ns.Prices:SetLastFullScan(now)
            ns.Print(L.Format("scan complete: %s items in %.1fs", Util.Comma(recorded), elapsed))
        elseif opts.capped then
            -- Remembered apart from the full scan stamp, so the automatic scan
            -- does not start the same capped sweep again on every visit.
            if ns.db and ns.Config.GetRealmKey then
                ns.db.lastCappedScanByRealm = ns.db.lastCappedScanByRealm or {}
                -- A goblin house's stamp sits apart (Config:GetPriceKey).
                local key = ns.Config.GetPriceKey and ns.Config:GetPriceKey() or ns.Config:GetRealmKey()
                ns.db.lastCappedScanByRealm[key] = now
            end
            ns.Print(L.Format("scan stopped at the %d page limit: %s items updated in %.1fs. Items on later pages were not reached, so this does not count as a full scan.",
                MAX_BROWSE_PAGES, Util.Comma(recorded), elapsed))
        else
            ns.Print(L.Format("scan stopped early: %s items updated in %.1fs", Util.Comma(recorded), elapsed))
        end
        if soldOut > 0 then
            ns.Print(L.Format("%s item(s) sold out since they were last seen", Util.Comma(soldOut)))
        end

        if ns.UI and ns.UI.OnScanComplete then
            ns.UI:OnScanComplete({ items = recorded, soldOut = soldOut })
        end

        -- Written out rather than held until logout, because this client loses
        -- saved variables and a crash would cost the scan. Deferred, though:
        -- serialising the database and writing several large CVars in the frame
        -- a scan completes puts that work right where the client is busiest.
        if ns.Persist then ns.Persist:SaveLater() end
    end

    -- A long sweep is recorded a few items a frame, so the frame the last
    -- page lands in does not hitch. The scan counts as running until
    -- Finish. Stopped partway (the auction house shut, Cancel), the rest
    -- is recorded at once: every row was read.
    if #items > Scanner.COMMIT_AT_ONCE and Util.NewWorker then
        self.isScanning = true
        self.committing = true
        local commit
        local function Done()
            self.committing = nil
            -- Every listing read is held by it: let them go.
            if self.worker == commit then self.worker = nil end
            self.isScanning = false
            Finish()
        end
        commit = Util.NewWorker({
            budgetMs = ns.Config:Get("scanBudgetMs") or 8,
            onItem = One,
            onDone = Done,
            doneAlone = true,
            onCancel = function(stopped)
                for i = (stopped.index or 0) + 1, #items do
                    local ok, err = pcall(One, items[i])
                    if not ok then geterrorhandler()(err) end
                end
                Done()
            end,
        })
        self.worker = commit
        commit:Start(items)
        return
    end

    for _, item in ipairs(items) do One(item) end
    Finish()
end

function Scanner:REPLICATE_ITEM_LIST_UPDATE()
    -- Only an answer to our own request: another addon can ask too.
    if not self.awaitingReplicate or self.isReading then return end

    -- The answer to a scan the player walked away from, with the auction
    -- house shut. Its rows wait for the next visit (ReadWaitingSnapshot).
    if self.stoppedWaiting and not self.isAuctionHouseOpen then
        self.replicateUnread = true
        return
    end

    -- The answer to a scan walked away from at another house: its rows are
    -- that house's, never this one's.
    if self.stoppedWaiting and self:SnapshotFromElsewhere() then
        self:DropSnapshot()
        return
    end

    local ok, numItems = pcall(C_AuctionHouse.GetNumReplicateItems)
    local answered = ok and type(numItems) == "number" and numItems > 0

    -- A late answer, after the wait ran out and the page-by-page scan took
    -- over. It used to be thrown away, and the snapshot is the whole
    -- auction house where the browse is forty pages at most, so the browse
    -- is stopped and the snapshot read instead. Stopped first: running both
    -- would have the quick scan finishing end the other one halfway.
    local late = self.isBrowsing or self.browseQueued
    if late then
        if not answered then return end
        self:StopBrowse()
        ns.Print(L["the quick full scan answered after all, so reading it instead"])
    end

    -- An empty answer is not the end of it. The game can send the event
    -- with no rows before the real ones, and taking that for the answer
    -- stopped listening: the auto scan's quick scan ended a few seconds in,
    -- saying nothing, the real rows were never read, and the quick scan
    -- could not be asked for again for fifteen minutes (a player's report,
    -- 2026-12-02). So it keeps listening. The auto scan's quick scan waits
    -- out its wait as before; the Scan button's goes page by page at once,
    -- and real rows that come after still take over.
    if not answered then
        if self.quickOnly or self.stoppedWaiting then return end
        if self.timeoutHandle then
            self.timeoutHandle:Cancel()
            self.timeoutHandle = nil
        end
        ns.Print(L["the quick full scan came back empty, so scanning page by page instead"])
        self:StartBrowseScan()
        return
    end

    if self.timeoutHandle then
        self.timeoutHandle:Cancel()
        self.timeoutHandle = nil
    end

    self.awaitingReplicate = false
    self.scanHouse = self.replicateHouse or self:HouseNow()

    -- The answer to a scan that was stopped while it waited (Cancel, or the
    -- auction house shut and opened again). The game has counted the scan
    -- and will not answer another for fifteen minutes, so the answer is
    -- read all the same: quietly, behind the player's listing, and never
    -- page by page. One that takes over from a new scan speaks as before.
    if self.stoppedWaiting then
        self.stoppedWaiting = nil
        if not late then self.quickOnly = true end
    end

    ns.db.lastReplicateAnswered = time()

    -- The page-by-page scan may already have finished, and the snapshot is
    -- still the fuller picture.
    self.isScanning = true

    self:ReadReplicateResults(numItems)
end

--- Read a quick scan's rows that were never read to the end: the auction
--- house shut while they were being read, or before they came. Called when
--- the auction house opens again. Quiet, like the auto scan's quick scan.
-- @return true when a read started
function Scanner:ReadWaitingSnapshot()
    if not self.replicateUnread then return false end
    if not self.isAuctionHouseOpen or self.isScanning or self.isReading
        or self.scanQueued or self.browseQueued then
        return false
    end
    self.replicateUnread = nil

    -- Asked for at another house: those rows are not this house's.
    if self:SnapshotFromElsewhere() then
        self:DropSnapshot()
        return false
    end
    self.scanHouse = self:HouseNow()

    local sent = ns.db and ns.db.lastReplicateRequest
    if not sent or time() - sent > Scanner.REREAD_WITHIN then
        -- Too old to pass off as prices read just now. Nothing is waited
        -- for any longer either.
        self.awaitingReplicate = false
        self.stoppedWaiting = nil
        return false
    end

    local ok, numItems = pcall(function() return C_AuctionHouse.GetNumReplicateItems() end)
    if not (ok and type(numItems) == "number" and numItems > 0) then return false end

    self.awaitingReplicate = false
    self.stoppedWaiting = nil
    self.quickOnly = true
    self.isScanning = true
    self.scanStartedAt = GetTime()
    -- From when it was asked for, so a price a search wrote since then is
    -- not taken for sold out (Prices:ClearMissing).
    self.scanStartedWall = sent
    ns.db.lastReplicateAnswered = ns.db.lastReplicateAnswered or time()

    self:ReadReplicateResults(numItems, true)
    return true
end

--- The auto scan's quick scan gave nothing back: stand down, saying nothing.
function Scanner:StopQuickOnly()
    self.isScanning = false
    if ns.UI then ns.UI:OnScanComplete() end
end

--- Stop a page-by-page sweep without saving it, for a quick scan that has
--- answered and will price everything it would have.
function Scanner:StopBrowse()
    self:StopBrowseTimeout()

    self.isBrowsing = false
    self.browseQueued = false
    self.browseLast = nil
    self.browseRowsSeen = nil

    if ns.AHQueue then
        ns.AHQueue:Cancel("browse", true)
        ns.AHQueue:Cancel("browse-more", true)
    end
end

--- Walk the snapshot, accumulating per-item listings.
-- @param reread true for rows read again after the auction house was shut
--        (ReadWaitingSnapshot): the game may no longer hand them out.
function Scanner:ReadReplicateResults(numItems, reread)
    -- An automatic quick scan reads its answer without a word in chat.
    local Say = self.quickOnly and ns.Debug or ns.Print
    self.isReading = true

    local observations = {}
    local skipped = 0
    local implausible = 0
    -- Every item with a live listing, priced or not, and the rows that could
    -- not be read at all. See the sold-out pass in onDone.
    local seen = {}
    local unreadable = 0
    -- Commodities read in this scan; see the one-off reset in onDone.
    local commodities = {}
    -- Each random suffix's listings, { [itemID] = { [suffix] = listings } },
    -- and which items can have one at all (Scanner.MayHaveSuffix).
    local suffixObservations = {}
    local suffixGear = {}

    -- What each item, seller and stack size turned out to be, asked once a
    -- read. A big auction house has thousands of rows of the same few
    -- thousand items, and asking again for every row (with a walk of the
    -- bags for each item not held) made the read take minutes.
    local held = Scanner.HeldItems()
    local commodityOf, stackOf, ownBy = {}, {}, {}

    local function RowIsCommodity(itemID)
        local known = commodityOf[itemID]
        if known == nil then
            known = self:IsCommodity(itemID, nil, held) == true
            commodityOf[itemID] = known
        end
        return known
    end

    local function StackOf(itemID)
        local stack = stackOf[itemID]
        if stack == nil then
            stack = Util.GetMaxStackSize(itemID) or false
            stackOf[itemID] = stack
        end
        return stack or nil
    end

    local function RowIsOwn(owner, ownerFullName)
        if (owner ~= nil and type(owner) ~= "string")
            or (ownerFullName ~= nil and type(ownerFullName) ~= "string") then
            return self:IsOwnAuction(owner, ownerFullName)
        end
        local byFull = ownBy[owner or ""]
        if not byFull then
            byFull = {}
            ownBy[owner or ""] = byFull
        end
        local own = byFull[ownerFullName or ""]
        if own == nil then
            own = self:IsOwnAuction(owner, ownerFullName) == true
            byFull[ownerFullName or ""] = own
        end
        return own
    end

    -- GetReplicateItemInfo is 0-based.
    local indices = {}
    for i = 0, numItems - 1 do
        indices[i + 1] = i
    end

    -- Fold what was read into the prices. Shared by a scan read to its end
    -- and one stopped partway (closing the auction house, Cancel): the game
    -- will not hand out another snapshot for fifteen minutes, and throwing
    -- away the rows already read cost the player all of them. A partial
    -- read is never a full scan and never marks anything sold out.
    local function KeepRead(now, partial)
        -- Market value is an average carried from scan to scan, so the
        -- ones built from whole-row prices would take many scans to come
        -- down. Once, the first time this reading prices it, a commodity
        -- starts its market afresh from this scan. Its history is kept.
        --
        -- Marked on each price rather than once for the account: prices
        -- are kept per realm and faction, and one account-wide mark let
        -- only the first realm scanned start afresh. That old mark,
        -- commodityRowPriceFixed, is left in the saved data unread.
        local table_ = ns.Prices:GetTable()
        for itemID in pairs(commodities) do
            local record = table_ and table_[itemID]
            if record and observations[itemID] and not record.rowPriceFixed then
                record.market = nil
            end
        end

        local recorded = ns.Prices:CommitScan(observations, now, partial)
        -- Every item the scan priced lists on one click for a while. Not
        -- after a stop partway: an item may have had only some of its
        -- listings read, so posting searches it first as usual.
        if not partial and ns.Posting and ns.Posting.NoteScanned then
            ns.Posting:NoteScanned(observations, true)
        end

        -- Each random suffix beside its item, now the item has a price.
        if ns.Prices.CommitSuffixes then
            for itemID, bySuffix in pairs(suffixObservations) do
                ns.Prices:CommitSuffixes(itemID, bySuffix, now)
            end
        end

        -- After the commit, so a commodity priced for the first time in
        -- this scan is marked too and never starts afresh later.
        for itemID in pairs(commodities) do
            local record = table_ and table_[itemID]
            if record and observations[itemID] then record.rowPriceFixed = true end
        end

        return recorded
    end

    -- KeepRead for a scan read to its end, a few items a frame. Every item
    -- used to be summed up and recorded in the frame the read finished,
    -- thousands at once, and the game froze there for a moment. Each item
    -- gets what KeepRead gives it, in the same order: its commodity market
    -- started afresh, its price, its suffixes, its mark. The scan stays
    -- "reading" until `done(recorded)` runs. Stopped partway (the auction
    -- house shut, Cancel), the rest is recorded at once: every row was
    -- read, so it is still a whole scan.
    local function KeepReadSoon(now, done)
        local table_ = ns.Prices:GetTable()
        local ids = {}
        for itemID in pairs(observations) do ids[#ids + 1] = itemID end

        local recorded = 0
        local commit
        local function One(itemID)
            local isCommodity = commodities[itemID]
            local record = table_ and table_[itemID]
            if isCommodity and record and not record.rowPriceFixed then record.market = nil end

            if ns.Prices:CommitOne(itemID, observations[itemID], now) then recorded = recorded + 1 end

            local bySuffix = suffixObservations[itemID]
            if bySuffix and ns.Prices.CommitSuffixes then ns.Prices:CommitSuffixes(itemID, bySuffix, now) end

            if isCommodity then
                record = table_ and table_[itemID]
                if record then record.rowPriceFixed = true end
            end
        end

        local function Done()
            self.committing = nil
            -- Every listing read is held by it: let them go.
            if self.worker == commit then self.worker = nil end
            ns.Prices:SetLastFullScan(now)
            if ns.Posting and ns.Posting.NoteScanned then ns.Posting:NoteScanned(observations, true) end
            -- Nothing is left to read on the next visit.
            self.replicateUnread = nil
            done(recorded)
        end

        self.committing = true
        commit = Util.NewWorker({
            budgetMs = ns.Config:Get("scanBudgetMs") or 8,
            onItem = One,
            onDone = Done,
            doneAlone = true,
            onCancel = function(stopped)
                for i = (stopped.index or 0) + 1, #ids do
                    local ok, err = pcall(One, ids[i])
                    if not ok then geterrorhandler()(err) end
                end
                Done()
            end,
        })
        self.worker = commit
        commit:Start(ids)
    end

    local worker = Util.NewWorker({
        budgetMs = ns.Config:Get("scanBudgetMs") or 8,

        onItem = function(index)
            -- GetReplicateItemInfo returns, in order: name, texture, count,
            -- qualityID, usable, level, levelColHeader, minBid, minIncrement,
            -- buyoutPrice, bidAmount, highBidder, bidderFullName, owner,
            -- ownerFullName, saleStatus, itemID, hasAllInfo.
            local ok, _, _, count, quality, _, _, _, _, _, buyoutPrice,
                  _, _, _, owner, ownerFullName, saleStatus, itemID =
                      pcall(C_AuctionHouse.GetReplicateItemInfo, index)

            if not ok or not itemID then
                unreadable = unreadable + 1
                skipped = skipped + 1
                return
            end

            -- saleStatus 1 means the auction already sold; it is not on offer.
            if saleStatus == 1 then
                skipped = skipped + 1
                return
            end

            -- On offer, so not sold out, even when it has no buyout to read.
            seen[itemID] = true

            if not buyoutPrice or buyoutPrice <= 0 then
                skipped = skipped + 1
                return
            end

            local quantity = count or 1

            -- Every row quotes its whole quantity, commodities included. They
            -- were read as priced per unit, and /bts verify in game on Linen
            -- Cloth (2026-09-29) settled it: a fresh search said 40c each, the
            -- quick scan had stored 83c, and the market was 16 times too high.
            -- A commodity row can hold more than a stack, so the stack-size
            -- guard item auctions use does not apply to it.
            --
            -- That includes a commodity nobody has told us is one yet, which
            -- is most reagents. No item auction holds more than a stack, so a
            -- row that does is a commodity's. Read as an item auction, the
            -- stack-size guard kept its whole price as the price of one, and
            -- Wool Cloth at 1s each was stored at 40s.
            --
            -- Gear, bags and recipes never stack and are never commodities, so a
            -- count over one says nothing about the price: it is left whole.
            local unitPrice
            if RowIsCommodity(itemID)
                or (quantity > 1 and quantity > (StackOf(itemID) or quantity)
                    and not Util.NeverStacks(itemID)) then
                commodities[itemID] = true
                if quantity > 1 and buyoutPrice >= quantity then
                    -- Only a commodity gets here.
                    unitPrice = math.floor(buyoutPrice / quantity + 0.5) -- bug-pattern-ok: buyout-over-count
                else
                    unitPrice = buyoutPrice
                end
            else
                -- The stack size only matters for a row of more than one.
                -- Asked for every row, it sent the client off for thousands
                -- of items it hadn't cached (most gear is listed one at a
                -- time), and their answers came back over the next seconds
                -- as a flood of item data events: the game stuttered while
                -- a quick scan was read (a player's report, 2026-11-27).
                local stack = false
                if quantity > 1 and buyoutPrice >= quantity then stack = StackOf(itemID) or false end
                unitPrice = Util.UnitPriceFromStack(itemID, buyoutPrice, quantity, stack)
            end

            -- A price nothing can pay is not a market observation, so it is
            -- dropped here rather than allowed to drag the item's mean up.
            -- Summarise's outlier pass cannot be relied on for this: it works
            -- off the cheapest quarter of the book, and an item whose only
            -- listing is a troll price has no cheap end to judge against.
            if unitPrice <= 0 then
                skipped = skipped + 1
                return
            end

            if not ns.Prices.IsCredible(unitPrice) then
                implausible = implausible + 1
                skipped = skipped + 1
                return
            end

            local listing = {
                unitPrice = unitPrice,
                quantity = quantity,
                isOwn = RowIsOwn(owner, ownerFullName),
                -- Only counted, for the Stats tab's sellers (Data/StatsLog.lua).
                seller = type(owner) == "string" and owner or nil,
            }
            local listings = observations[itemID]
            if listings then
                listings[#listings + 1] = listing
            else
                observations[itemID] = { listing }
            end

            -- The same listing under its random suffix too, when it has one.
            if not commodities[itemID] and Scanner.MayHaveSuffix(itemID, quality, suffixGear) then
                local suffix = Scanner.ReplicateSuffix(index)
                if suffix then
                    local bySuffix = suffixObservations[itemID]
                    if not bySuffix then
                        bySuffix = {}
                        suffixObservations[itemID] = bySuffix
                    end
                    local own = bySuffix[suffix]
                    if own then
                        own[#own + 1] = listing
                    else
                        bySuffix[suffix] = { listing }
                    end
                end
            end
        end,

        onProgress = function(fraction)
            if ns.UI and ns.UI.SetScanProgress then
                ns.UI:SetScanProgress(fraction)
            end
        end,

        onDone = function()
            local startedWall = self.scanStartedWall
            local now = time()

            -- Rows the game would not hand out a second time are no scan
            -- at all: nothing is stamped and nothing is marked sold out.
            if reread and not next(observations) then
                self.isScanning = false
                self.isReading = false
                if ns.UI and ns.UI.OnScanComplete then ns.UI:OnScanComplete() end
                return
            end

            local function Finish(recorded)
                local elapsed = GetTime() - (self.scanStartedAt or GetTime())

                -- The snapshot is the whole auction house, so an item it did not
                -- list has sold out. A row that could not be read at all might be
                -- any item, though, so a snapshot with more than a handful of
                -- those does not get to decide. (Prices:ClearMissing also refuses
                -- to clear a large share of the book in one go.)
                local soldOut = 0
                if unreadable <= 5 then
                    local why
                    soldOut, why = ns.Prices:ClearMissingIfWhole(seen, startedWall, now)
                    if why then self:Report(why .. ", so no item is marked sold out") end
                else
                    self:Report(("%d row(s) could not be read, so no item is marked sold out this time"):format(unreadable))
                end

                self.isScanning = false
                self.isReading = false

                Say(L.Format("scan complete: %s listings across %s items in %.1fs%s",
                    Util.Comma(numItems - skipped), Util.Comma(recorded), elapsed,
                    skipped > 0 and L.Format(" (%s skipped)", Util.Comma(skipped)) or ""))

                if soldOut > 0 then
                    Say(L.Format("%s item(s) sold out since they were last seen", Util.Comma(soldOut)))
                end

                implausible = implausible + ns.Prices:TakeImplausibleCount()

                if implausible > 0 then
                    local ceiling = Util.FormatMoney(ns.Prices.MAX_CREDIBLE_COPPER, { noColor = true, short = true })
                    if implausible == 1 then
                        Say(L.Format("%s listing ignored: priced above %s", Util.Comma(implausible), ceiling))
                    else
                        Say(L.Format("%s listings ignored: priced above %s", Util.Comma(implausible), ceiling))
                    end
                end

                if ns.UI and ns.UI.OnScanComplete then
                    ns.UI:OnScanComplete({ items = recorded, soldOut = soldOut })
                end
            end

            -- Recorded a few items a frame, then finished (KeepReadSoon).
            if ns.Prices.CommitOne then
                KeepReadSoon(now, Finish)
            else
                Finish(KeepRead(now, false))
            end
        end,

        onCancel = function()
            self.worker = nil
            -- Keep the rows read so far (see KeepRead).
            local recorded = next(observations) and KeepRead(time(), true) or 0
            local elapsed = GetTime() - (self.scanStartedAt or GetTime())

            self.isScanning = false
            self.isReading = false
            if recorded > 0 then
                Say(L.Format("scan stopped early: %s items updated in %.1fs", Util.Comma(recorded), elapsed))
            else
                Say(L["scan cancelled"])
            end

            if ns.UI and ns.UI.OnScanComplete then
                ns.UI:OnScanComplete(recorded > 0 and { items = recorded, soldOut = 0 } or nil)
            end
        end,
    })

    self.worker = worker
    worker:Start(indices)

    Say(L.Format("reading %s listings...", Util.Comma(numItems)))
end

function Scanner:CancelScan()
    if self.browseTimeout then
        self.browseTimeout:Cancel()
        self.browseTimeout = nil
    end

    if self.timeoutHandle then
        self.timeoutHandle:Cancel()
        self.timeoutHandle = nil
    end

    -- A page-by-page sweep stopped partway keeps the pages it read, as a
    -- quick scan keeps its rows. A whole sweep takes minutes, and walking
    -- away from the auction house threw every page away.
    local sweep = self.isBrowsing and not self.browseForeign and self.browseLast or nil
    if type(sweep) ~= "table" or #sweep == 0 then sweep = nil end

    self.isBrowsing = false
    self.scanQueued = false
    self.browseQueued = false

    -- A quick scan already sent is still listened for. The game counted it
    -- when it was sent and will not answer another for fifteen minutes, so
    -- dropping the answer here left the player with no prices and the wait
    -- (a player's report, 2026-11-22). See REPLICATE_ITEM_LIST_UPDATE.
    if self.awaitingReplicate then self.stoppedWaiting = true end

    -- A cancelled sweep's last page must not stand in for the next sweep's
    -- rows, where it would be recorded as prices read just now.
    self.browseLast = nil

    self:ClearSearchState()

    -- Anything of ours still waiting for a turn is no longer wanted, and a
    -- request sent after the player cancelled spends their allowance for nothing.
    if ns.AHQueue then
        ns.AHQueue:Cancel("scan", true)
        ns.AHQueue:Cancel("browse", true)
        ns.AHQueue:Cancel("browse-more", true)
    end

    if self.worker and self.worker:IsRunning() then
        self.worker:Cancel()
    elseif sweep then
        -- Not a full scan and nothing is marked sold out: it says "scan
        -- stopped early" and tells the window itself.
        self:CommitBrowseResults(sweep)
        -- Written at once: nobody is at the auction house to wait for it.
        if self.worker and self.worker:IsRunning() then self.worker:Cancel() end
    else
        self.isScanning = false
        self.isReading = false

        if ns.UI then ns.UI:OnScanComplete() end
    end
end

function Scanner:GetProgress()
    -- Every row is read and the prices are being written: the bar stays full.
    if self.committing then return 1 end
    if self.worker and self.worker:IsRunning() then
        return self.worker:GetProgress()
    end
    return nil
end

--- What the scan is doing right now, read from the scanner's own state, for
--- the progress bar on the auction house bar.
--
-- Returns nil when no scan is running or waiting. Otherwise a table:
--   text      what to show beside the bar
--   fraction  0 to 1, or nil while there is nothing to measure yet
function Scanner:GetScanStatus()
    if self.isReading then
        local fraction = self:GetProgress() or 0
        return {
            text = L.Format("Reading listings %d%%", math.floor(fraction * 100)),
            fraction = fraction,
        }
    end

    if self.isBrowsing then
        local pages = self.browsePages or 0
        return {
            text = pages == 0 and L["Scanning page 1"]
                or L.Format("Scanning page %d (%d read)", pages + 1, pages),
            fraction = math.min(0.95, pages / self:BrowsePagesGuess()),
        }
    end

    -- Before the quick-scan line: after the quick scan goes unanswered the
    -- scan is still "running" while the page-by-page one waits its turn,
    -- and the bar said it was asking for a quick scan all that time.
    if self.browseQueued then
        return { text = L["Waiting to start the page-by-page scan"] }
    end

    if self.isScanning then
        return { text = L["Asking for a quick scan"] }
    end

    if self.scanQueued then
        return { text = L["Waiting to start the scan"] }
    end

    return nil
end

--------------------------------------------------------------------------------
-- Targeted scan
--------------------------------------------------------------------------------

-- A full snapshot gives breadth but only shallow depth per item. Before acting
-- on a specific item it is worth asking for its real order book.

-- Rows of the addon's own browse scan that showed your price with nothing
-- on record about rivals. Looked up one at a time with an exact search, at
-- background priority, never over a search the player is waiting on.
local MAX_FOLLOW_UP = 8

-- The player's crafts and their materials are searched first, up to this
-- many (players' reports, 2026-12-22): with eight in any order, prices that
-- fell a lot stayed old on the Profit tab after every page-by-page scan,
-- until each item was opened by hand. About 20 go out a minute. What is
-- left goes first after the next scan.
local MAX_CRAFT_FOLLOW_UP = 60

-- Seconds a follow-up may wait for its turn, and how often one is asked for
-- again when it lost its turn or got no answer.
local FOLLOW_UP_WAIT = 60
local FOLLOW_UP_AGAIN = 3

-- Requests of the auction house's allowance a follow-up leaves for the
-- player, whose own price check waits five seconds at most.
local FOLLOW_UP_ROOM = 3

-- When a follow-up last answered for each item, this session. An item only
-- you sell has no listings to stamp on its record, and would otherwise be
-- the longest unread on every scan.
Scanner.followedAt = {}

-- Seconds between redraws of the open tab while follow-ups come in.
local FOLLOW_UP_REDRAW = 10

--- What your characters make and what goes into it: { [itemID] = 1 } for
--- the one playing, 2 for the others (the Profit tab's All Characters).
function Scanner.CraftItems()
    local wanted = {}
    local recipes = ns.Recipes
    local function Add(recipe, rank)
        if type(recipe) ~= "table" then return end
        if recipe.outputItemID then wanted[recipe.outputItemID] = wanted[recipe.outputItemID] or rank end
        for _, reagent in ipairs(recipe.reagents or {}) do
            if reagent.itemID then wanted[reagent.itemID] = wanted[reagent.itemID] or rank end
        end
    end
    for _, recipe in pairs(recipes and recipes.GetAll and recipes:GetAll() or {}) do
        if not (recipes.IsDropped and recipes:IsDropped(recipe)) then Add(recipe, 1) end
    end
    for _, recipe in ipairs(recipes and recipes.GetAccountWideOutputs and recipes:GetAccountWideOutputs() or {}) do
        Add(recipe, 2)
    end
    return wanted
end

--- @param crafts Scanner.CraftItems(), searched ahead of the rest
function Scanner:FollowUpOwned(itemIDs, crafts)
    if not itemIDs or #itemIDs == 0 then return end

    local first, rest, taken = {}, {}, {}
    for _, itemID in ipairs(itemIDs) do
        if not taken[itemID] then
            taken[itemID] = true
            if crafts and crafts[itemID] then
                first[#first + 1] = itemID
            elseif #rest < MAX_FOLLOW_UP then
                rest[#rest + 1] = itemID
            end
        end
    end
    -- This character's crafts, then the ones whose listings were read
    -- longest ago, so a long list gets through over a few scans.
    local readAt = {}
    for _, itemID in ipairs(first) do
        local record = ns.Prices:Get(itemID)
        readAt[itemID] = math.max(record and tonumber(record.ladderAt) or 0, self.followedAt[itemID] or 0)
    end
    table.sort(first, function(a, b)
        if crafts[a] ~= crafts[b] then return crafts[a] < crafts[b] end
        if readAt[a] ~= readAt[b] then return readAt[a] < readAt[b] end
        return a < b
    end)
    for i = #first, MAX_CRAFT_FOLLOW_UP + 1, -1 do first[i] = nil end
    for _, itemID in ipairs(rest) do first[#first + 1] = itemID end

    self.followUp = first
    self.followUpTries = {}
    self:NextFollowUp()
end

--- @param from  the list a waiting timer belongs to; it stops once a newer
--   scan's list has taken over
function Scanner:NextFollowUp(from)
    local list = self.followUp
    if from and from ~= list then return end
    if not list or #list == 0 or not self.isAuctionHouseOpen then
        self.followUp = nil
        return
    end

    -- Somebody is waiting on a search, on Check Places or on a buy's price.
    -- Come back rather than take the slot.
    if self.pendingItem or (ns.MyAuctions and ns.MyAuctions.checking)
        or (ns.AHBuys and ns.AHBuys.IsBuying and ns.AHBuys:IsBuying()) then
        C_Timer.After(3, function() Scanner:NextFollowUp(list) end)
        return
    end

    local queue = ns.AHQueue
    if queue and queue.RecentSendCount and queue:RecentSendCount() >= queue.BUDGET_MAX - FOLLOW_UP_ROOM then
        C_Timer.After(1, function() Scanner:NextFollowUp(list) end)
        return
    end

    local itemID = table.remove(list, 1)

    local started = self:ScanItem(itemID, function(_, _, _, _, _, _, status)
        -- A newer scan's list has taken over.
        local current = Scanner.followUp == list

        -- Pushed aside by a click, or never answered: asked for again after
        -- the others, since nothing else would read its price.
        if current and (status == "superseded" or status == "unavailable") then
            local tries = Scanner.followUpTries or {}
            tries[itemID] = (tries[itemID] or 0) + 1
            if tries[itemID] < FOLLOW_UP_AGAIN then list[#list + 1] = itemID end
        end
        if status == "fresh" or status == "empty" then
            Scanner.followedAt[itemID] = time()
            Scanner:RedrawAfterLearn(FOLLOW_UP_REDRAW)
        end

        if not current then return end
        -- The slot is busy after a click, so wait before the next.
        if status == "superseded" then
            C_Timer.After(3, function() Scanner:NextFollowUp(list) end)
        else
            Scanner:NextFollowUp()
        end
    end, { priority = ns.AHQueue and ns.AHQueue.PRIORITY.scan, quiet = true, expires = FOLLOW_UP_WAIT })
    -- Never sent, so no answer will move the list on.
    if not started then C_Timer.After(1, function() Scanner:NextFollowUp(list) end) end
end

--- Search for one item's real order book.
--
-- @param opts  optional; `priority` overrides the urgent default, for a
--   follow-up nobody is waiting on. `itemKey` searches that exact key: the
--   one the auction house gives a copy in the bags, which for a random
--   suffix item ("Lead Band of the Wolf") names its suffix. Searched by item
--   ID alone, such an item's own listings never came back, and the post
--   price fell back to a market average across every suffix (kronosbest's
--   report, 2026-10-02: 80s asked with "of the Wolf" listed at 40s).
function Scanner:ScanItem(itemID, callback, opts)
    opts = opts or {}

    if not self.isAuctionHouseOpen then
        ns.Print(L["the auction house must be open"])
        return false
    end

    local itemKey = type(opts.itemKey) == "table" and opts.itemKey.itemID == itemID and opts.itemKey or nil
    if not itemKey then
        local keyOk, made = pcall(C_AuctionHouse.MakeItemKey, itemID)
        if not keyOk or not made then
            ns.Warn(L.Format("could not look up item %s", tostring(itemID)))
            return false
        end
        itemKey = made
    end

    -- Remembered per suffix, so a search for one suffix is never served as
    -- the checked price of another.
    local suffix = tonumber(itemKey.itemSuffix) or 0
    local recentKey = suffix ~= 0 and (itemID .. ":" .. suffix) or itemID

    -- Asking again about something we just looked at spends throttle budget
    -- for an answer that has not changed.
    self.recentItemScans = self.recentItemScans or {}

    local last = self.recentItemScans[recentKey]
    -- A follow-up for this very item is still out: the player's click has to
    -- wait for a real answer, not the price from before it.
    local out = self.pendingItem
    if out and out.quiet and not opts.quiet and out.recentKey == recentKey then last = nil end
    if last and (GetTime() - last) < 20 then
        -- Answered from a search made moments ago. That is still a checked
        -- price, not a check that failed to happen, and the caller is told
        -- which so it does not warn about a stale number that is not stale.
        if callback then callback(itemID, nil, nil, nil, nil, nil, "recent") end
        return true
    end

    -- A new search supersedes the old one, timer and all. Whoever was waiting
    -- on the old one is told so now: dropped silently, its five-second
    -- fallback fired and listed at a price nobody had checked.
    local superseded = self.pendingItem
    self:ClearSearchState()

    if superseded then
        -- Its answer will never be read, so it is not a recent check: asked
        -- about again within twenty seconds, it has to be searched again
        -- rather than served as "recent" at the old price.
        self.recentItemScans[superseded.recentKey or superseded.itemID] = nil

        if superseded.callback then
            superseded.callback(superseded.itemID, nil, nil, nil, nil, nil, "superseded")
        end
    end

    -- Kept by identity as well as in the shared slot. The queue tells a request
    -- it replaced to give up only after the replacement is already installed,
    -- so a give-up that looked at the shared slot was reading its successor:
    -- it cleared the new request, told the new caller its check had failed,
    -- and the new search then never went out. Two List clicks a second apart
    -- during a scan were enough to list at an unchecked price.
    -- quiet: a background follow-up nobody clicked for says nothing when it
    -- goes unanswered, since there is no price the player is waiting on.
    local mine = { itemID = itemID, itemKey = itemKey, recentKey = recentKey,
        callback = callback, quiet = opts.quiet }
    self.pendingItem = mine

    -- Urgent priority: this is only reached because the player clicked something
    -- and is waiting on the price, so it goes ahead of any background sweep, and
    -- it is the one kind of request allowed out while Blizzard's sell frame is
    -- open.
    Util.WhenAuctionReady(function()
        if Scanner.pendingItem ~= mine then return end

        Scanner.recentItemScans[recentKey] = GetTime()

        -- Cheapest first, as Blizzard's own search asks: with no order a
        -- deep listing could come back without its cheapest rows.
        local sorts = {}
        local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price
        if order ~= nil then sorts[1] = { sortOrder = order, reverseSort = false } end

        if not pcall(C_AuctionHouse.SendSearchQuery, itemKey, sorts, true) then
            local refused = Scanner.pendingItem
            Scanner.pendingItem = nil

            ns.Warn(L["the game refused the search"])

            -- Say so now rather than leaving the caller to time out. A button
            -- that sits doing nothing for five seconds before admitting the
            -- check never happened reads as a broken button.
            if refused and refused.callback then
                refused.callback(itemID, nil, nil, nil, nil, nil, "unavailable")
            end
            return
        end

        -- Search results are one slot of client state shared with Blizzard's own
        -- lists, and nothing fires when a request is dropped. Without this the
        -- pending search stayed here for the rest of the session, and whatever
        -- was waiting on that state kept waiting with it.
        Scanner.searchTimeout = C_Timer.NewTimer(SEARCH_TIMEOUT, function()
            Scanner.searchTimeout = nil

            -- A search its caller gave up on still gets its display settled:
            -- this timer is the only thing that does it when the auction house
            -- drops a query without a word.
            if Scanner.abandonedItem == mine then
                Scanner.abandonedItem = nil
                Scanner:SettleSearchDisplay("a search did not answer")
                return
            end

            local pending = Scanner.pendingItem
            if not pending or pending.itemID ~= itemID then return end

            Scanner.pendingItem = nil

            -- Ask again next time rather than serving this silence as a checked
            -- price for the next twenty seconds.
            Scanner.recentItemScans[recentKey] = nil

            if not pending.quiet then
                ns.Warn(L["the auction house did not answer that search; using the last known price."])
            end
            Scanner:SettleSearchDisplay("a search did not answer")

            if pending.callback then
                pending.callback(itemID, nil, nil, nil, nil, nil, "unavailable")
            end
        end)
    end, function()
        -- Never got a turn. Hand back what we already know rather than leaving
        -- the caller waiting forever. Only for this request, though: if a newer
        -- search has taken the slot, this one was already told "superseded"
        -- and the newer one is still waiting for its turn.
        if Scanner.pendingItem ~= mine then return end
        Scanner.pendingItem = nil

        if not mine.quiet and not (ns.AHQueue and ns.AHQueue.IsFlushing and ns.AHQueue:IsFlushing()) then
            ns.Warn(L["the auction house stayed busy; using the last known price."])
        end
        if mine.callback then
            mine.callback(itemID, nil, nil, nil, nil, nil, "unavailable")
        end
    end, {
        name = ("price check for %s"):format(Util.GetItemLabel(itemID)),
        key = "item-search",
        priority = opts.priority or ns.AHQueue.PRIORITY.urgent,
        expires = opts.expires or 6,
    })

    return true
end

--------------------------------------------------------------------------------
-- Passive capture
--------------------------------------------------------------------------------

-- Auction house results are one piece of shared client state, and the events
-- that announce them are not addressed to whoever asked. When the player types
-- into Blizzard's own search box, or clicks a row in its list, exactly the same
-- events fire and exactly the same getters answer -- so the prices they found
-- can be read straight out, for no request and no throttle budget at all.
--
-- The addon used to drop all of that on the floor, because the handlers began
-- by checking the results were its own. They still do; this is what happens
-- instead of the early return.
--
-- Two rules keep it safe:
--
--  * It never sends anything. Paging through somebody else's search is what
--    the old early returns were really guarding against, and passive capture
--    reads whatever has already arrived and stops there.
--  * It never records an empty answer. A targeted search of ours coming back
--    empty is information -- nothing is listed, so there is nobody to undercut
--    -- but an empty shared results set is just as likely to be a set that was
--    cleared for the next query. Clearing a real rival price on that guess is
--    how the addon would talk itself into listing far under value, so a
--    passive observation may only ever add a price, never remove one.
--    The one exception is a search by an item's own name whose whole answer
--    leaves it out (SettleNameSearch, below).

-- The same rows arrive several times over as a search fills in, and a browse
-- of the whole house repeats every item the player scrolls past. Recording a
-- price we already hold at the same figure only pushes the moving average
-- toward a number it is already at and fills the history with copies, so the
-- same price for the same item is ignored for this long.
local PASSIVE_REPEAT_SECONDS = 60

-- How many of the most recent captures `/bts learned` shows.
local PASSIVE_RECENT = 8

function Scanner:PassiveCaptureEnabled()
    return ns.Config:Get("learnFromSearches") ~= false
end

--- Record one price observed from a search the addon did not make.
--
-- Returns true only when the database actually changed, so callers can report
-- what happened rather than what was attempted.
--
-- `book` sums up the rest of what was seen (cheapest, count, each suffix's
-- cheapest). A repeat is the same value AND the same book: a new listing up
-- the book, or a cheaper copy of a dear suffix, leaves the item's cheap end
-- and so its value alone, and was skipped as "seen" for a minute.
--
-- `part` names the part of the item looked at, when it was not all of it: one
-- suffix, or "browse" for a search by a suffix's name. The caller keeps the
-- suffixes' own prices; the item's is only written when it has none.
function Scanner:RecordPassive(itemID, marketValue, minBuyout, quantity, rivalMin, ownMin, ignoredLow, ladder, partial,
    book, part)
    if not itemID or not marketValue or marketValue <= 0 then return false end

    self.passiveSeen = self.passiveSeen or {}

    local now = GetTime()
    local looks, key = self.passiveSeen, itemID
    if part then
        self.passiveParts = self.passiveParts or {}
        looks, key = self.passiveParts[itemID] or {}, part
        self.passiveParts[itemID] = looks
    end
    local seen = looks[key]

    if seen and seen.price == marketValue and seen.book == book and (now - seen.at) < PASSIVE_REPEAT_SECONDS then
        return false
    end

    looks[key] = { at = now, price = marketValue, book = book }

    if not part or not ns.Prices:HasScanPrice(itemID) then
        ns.Prices:Record(itemID, marketValue, minBuyout, quantity or 0, time(), rivalMin, ownMin, ignoredLow, ladder,
            partial or part ~= nil)
    end

    self.passiveCount = (self.passiveCount or 0) + 1

    self.passiveItems = self.passiveItems or {}
    if not self.passiveItems[itemID] then
        self.passiveItems[itemID] = true
        self.passiveItemCount = (self.passiveItemCount or 0) + 1
    end

    self.passiveRecent = self.passiveRecent or {}
    table.insert(self.passiveRecent, 1, {
        itemID = itemID,
        price = minBuyout or marketValue,
        at = time(),
    })
    while #self.passiveRecent > PASSIVE_RECENT do
        table.remove(self.passiveRecent)
    end

    return true
end

--- A short key for one look at a book: its cheapest, count, rival and own
--- prices, and each suffix's cheapest and count. Two looks with one key saw
--- the same thing.
function Scanner.BookKey(minBuyout, quantity, rivalMin, ownMin, partial, bySuffix)
    local parts = { tostring(minBuyout), tostring(quantity), tostring(rivalMin), tostring(ownMin),
        partial and "p" or "" }
    if type(bySuffix) == "table" then
        local suffixes = {}
        for suffix in pairs(bySuffix) do suffixes[#suffixes + 1] = suffix end
        table.sort(suffixes)
        for _, suffix in ipairs(suffixes) do
            local cheapest, count = nil, 0
            for _, listing in ipairs(bySuffix[suffix]) do
                count = count + (listing.quantity or 1)
                if not cheapest or listing.unitPrice < cheapest then cheapest = listing.unitPrice end
            end
            parts[#parts + 1] = ("%s=%s/%d"):format(tostring(suffix), tostring(cheapest), count)
        end
    end
    return table.concat(parts, ":")
end

--- Did the search on show name this item's suffix ("of the Wolf")? Its rows
--- are then only the suffixes that match, not all of the item. A text the
--- item's own name holds too brings every suffix.
function Scanner:SearchedBySuffix(item)
    local text = self.browseText
    if not text or type(item.suffixes) ~= "table" then return false end
    local base = Util.GetItemName and Util.GetItemName(item.itemID)
    if type(base) ~= "string" or base:lower():find(text, 1, true) then return false end
    for suffix in pairs(item.suffixes) do
        local name = ns.Prices.SuffixName(item.itemID, suffix)
        if name and name:lower():find(text, 1, true) then return true end
    end
    return false
end

--- Read the shared browse results after somebody else's query filled them.
function Scanner:CapturePassiveBrowse()
    if not self:PassiveCaptureEnabled() then return 0 end
    if not Util.HasFunction("C_AuctionHouse.GetBrowseResults") then return 0 end

    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return 0 end

    local learned = 0

    -- One price per item, not a book, so market and minimum are the same
    -- figure -- the same reading CommitBrowseResults makes of the same rows,
    -- ownership included and an item's rows taken together. A row priced
    -- past what anyone can pay is passed over for the same reason it is there.
    for _, item in ipairs((CombineBrowseRows(results))) do
        local held = self:HeldAfterBuy(item.itemID, item.price)
        local part = self:SearchedBySuffix(item)
        if held then
            -- The listing just bought, still in the browse row: not read.
        elseif self:RecordPassive(item.itemID, item.price, item.price, item.quantity,
            item.rivalMin, item.ownMin, nil, nil, nil, nil, part and "browse" or nil) then
            learned = learned + 1
        end
        Scanner.RecordRowSuffixes(item, time(), part and not held)
    end

    if learned > 0 and ns.Persist then ns.Persist:SaveLater() end

    return learned
end

--- Seconds after a buy that a browse row still at the price paid is
--- taken as the listing just bought, not as another one.
Scanner.BOUGHT_HOLD = 15

--- A buy of one listing went through at this unit price (AHBuys:Confirm).
--- On Forever the browse row can still show it for a moment after, and
--- reading that put the sold out price back on the Disenchanting tab.
function Scanner:NoteBought(itemID, unitPrice)
    if not itemID then return end
    self:ForgetPassive(itemID)
    if not unitPrice then return end
    self.boughtHold = self.boughtHold or {}
    self.boughtHold[itemID] = { at = time(), price = unitPrice }
end

--- Is this browse row the listing just bought? Within BOUGHT_HOLD of the
--- buy, at the price paid or under it. A dearer row is the next listing.
function Scanner:HeldAfterBuy(itemID, price)
    local hold = self.boughtHold and self.boughtHold[itemID]
    if not hold then return false end
    if time() - hold.at > self.BOUGHT_HOLD then
        self.boughtHold[itemID] = nil
        return false
    end
    return price ~= nil and price <= hold.price + 1
end

--- Forget the last price passive capture read for an item, so the next
--- reading is recorded even at the same price: after a buy or an empty
--- search, the same price again is another listing, not a repeat.
function Scanner:ForgetPassive(itemID)
    if self.passiveSeen and itemID then self.passiveSeen[itemID] = nil end
    if self.passiveParts and itemID then self.passiveParts[itemID] = nil end
end

--------------------------------------------------------------------------------
-- "No items found"
--------------------------------------------------------------------------------
--
-- A player found the Disenchanting tab still listing an item after searching
-- the auction house for it by name and getting "no items found". Passive
-- capture never records an empty answer (see above): an empty shared set is
-- as likely to be one cleared for the next query. A search by an item's own
-- name is different: when the whole answer to it is in and the item is not
-- in it, nobody is selling one, and that is recorded like a sold out item
-- (Prices:RecordEmpty), whoever typed it.
--
-- Which item a search names: the one the addon's own search buttons sent
-- (UI:SearchAuctionHouse calls ExpectSearch), else a row of the
-- Disenchanting tab with exactly that name. Any other query sent after it
-- owns the results, so it stops waiting (NameSearchSent).

-- Seconds a search by name may take to answer.
Scanner.NAME_SEARCH_WAIT = 10

--- The addon is about to search for this item by name.
function Scanner:ExpectSearch(itemID, name)
    if not itemID or type(name) ~= "string" or name == "" then return end
    self.expectedSearch = { itemID = itemID, text = name:lower() }
end

--- The item a search text names exactly, or nil.
function Scanner:ItemNamedBy(text)
    if type(text) ~= "string" or text == "" then return nil end
    local lower = text:lower()

    local expected = self.expectedSearch
    if expected and expected.text == lower then return expected.itemID end

    local shown = ns.Disenchant and ns.Disenchant.shownRows
    if type(shown) == "table" then
        for _, row in ipairs(shown) do
            if type(row.name) == "string" and row.name:lower() == lower then return row.itemID end
        end
    end
    return nil
end

--- A query went out (hooked, after the client's own). Only a plain browse by
--- an item's name, with no filter that could hide it, is waited on.
function Scanner:NameSearchSent(query)
    self.nameSearch, self.browseText = nil, nil
    if self.isBrowsing or self.sendingOwnBrowse or type(query) ~= "table" then return end

    -- What was typed, without the quotes of an exact search (SearchedBySuffix).
    if type(query.searchString) == "string" then
        local text = query.searchString:lower():gsub('"', ""):match("^%s*(.-)%s*$")
        self.browseText = text ~= "" and text or nil
    end

    if (tonumber(query.minLevel) or 0) > 0 or (tonumber(query.maxLevel) or 0) > 0 then return end
    if type(query.itemClassFilters) == "table" and #query.itemClassFilters > 0 then return end

    local filters = type(Enum) == "table" and Enum.AuctionHouseFilter
    if type(query.filters) == "table" and type(filters) == "table" then
        for _, filter in ipairs(query.filters) do
            if filter == filters.UsableOnly or filter == filters.UpgradesOnly then return end
        end
    end

    local itemID = self:ItemNamedBy(query.searchString)
    self.expectedSearch = nil
    if itemID then self.nameSearch = { itemID = itemID, at = GetTime() } end
end

--- Browse results came in: does the search by name we wait on have its
--- whole answer, without the item? Then nobody is selling one.
-- @return true when the item was recorded as not listed
function Scanner:SettleNameSearch()
    local search = self.nameSearch
    if not search then return false end
    if GetTime() - search.at > self.NAME_SEARCH_WAIT then
        self.nameSearch = nil
        return false
    end

    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return false end

    for _, row in ipairs(results) do
        local key = type(row) == "table" and row.itemKey
        if type(key) == "table" and key.itemID == search.itemID then
            -- Listed: passive capture has just read its price.
            self.nameSearch = nil
            return false
        end
    end

    -- Only the client saying the answer is whole will do; more rows may
    -- still come (AUCTION_HOUSE_BROWSE_RESULTS_ADDED). A client without the
    -- call can only be believed when nothing at all came back.
    local whole
    if Util.HasFunction("C_AuctionHouse.HasFullBrowseResults") then
        local fullOk, full = pcall(C_AuctionHouse.HasFullBrowseResults)
        whole = fullOk and full == true
    else
        whole = #results == 0
    end
    if not whole then return false end

    self.nameSearch = nil
    ns.Prices:RecordEmpty(search.itemID)
    self:ForgetPassive(search.itemID)
    self:Report(("item %d is not listed: recorded as sold out"):format(search.itemID))

    if ns.Persist then ns.Persist:SaveLater() end
    if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
    return true
end

--- Record the order book of a search the player ran on a single item.
--- Did a look at one item read the whole book? Asks the client's
-- HasFull...SearchResults with the look's item id or key. Anything but a
-- plain yes (no such call, an error, false) is taken as a part read, so the
-- look's count stays out of Sold a day; its price is still learned.
function Scanner.HasFullResults(path, arg)
    if not Util.HasFunction(path) then return false end
    local fn = C_AuctionHouse and C_AuctionHouse[path:match("[^.]+$")]
    if type(fn) ~= "function" then return false end
    local ok, full = pcall(fn, arg)
    return ok and full == true
end

-- `bySuffix` ({ [suffix] = listings }) is the same book split by random
-- suffix, when it has any: it counts toward whether this is a new look.
-- `suffix` is set when the search was for that one suffix alone.
function Scanner:CapturePassiveListings(itemID, listings, partial, bySuffix, suffix)
    if not self:PassiveCaptureEnabled() then return false end

    -- Empty is not recorded; see the rules above.
    if not listings or #listings == 0 then return false end

    local marketValue, minBuyout, quantity, rivalMin, ownMin, ignoredLow, ladder =
        ns.Prices:Summarise(listings, ns.Prices:GetScanValue(itemID, "market"))
    if not marketValue then return false end

    -- The player is looking at what they may buy: what the shopping list
    -- said before this is the estimate a purchase is held to.
    if ns.Prices.KeepBeforeLook then ns.Prices:KeepBeforeLook(itemID) end

    local learned = self:RecordPassive(itemID, marketValue, minBuyout, quantity, rivalMin, ownMin, ignoredLow, ladder,
        partial, Scanner.BookKey(minBuyout, quantity, rivalMin, ownMin, partial, bySuffix), suffix)

    if learned and ns.Persist then ns.Persist:SaveLater() end
    if learned then self:RedrawAfterLearn() end

    return learned
end

--- Tabs that show what a listing costs right now, so a price read from the
--- player's own search (or Blizzard's refresh button) is shown at once.
--- The Profit tab ranks every craft, so it waits longer for more prices and
--- is worked out over frames (players' reports, 2026-12-22: a search fixed
--- the price and the open tab kept the old one).
Scanner.REDRAW_TABS = { disenchanting = 0.2, deals = 0.2, profit = 2 }

--- A search the addon did not start taught a new price: redraw the tab
--- showing it, once for a burst of results. Nothing redrew before, so
--- Buy for on the Disenchanting tab kept a listing someone had bought
--- until something else happened to redraw it.
--- @param slow seconds to wait instead, when many answers are coming: each
---   redraw works the whole list out again
function Scanner:RedrawAfterLearn(slow)
    local ui = ns.UI
    local wait = ui and ui.RefreshActiveTab and self.REDRAW_TABS[ui.activeTab]
    if not wait then return end
    wait = slow or wait
    if not (C_Timer and C_Timer.After) then return end

    -- One waiting that comes sooner covers this; a later one gives way.
    local due = GetTime() + wait
    if self.learnRedrawDue and self.learnRedrawDue <= due then return end
    self.learnRedrawDue = due
    C_Timer.After(wait, function()
        if Scanner.learnRedrawDue ~= due then return end
        Scanner.learnRedrawDue = nil
        local now = ns.UI
        if not (now and Scanner.REDRAW_TABS[now.activeTab]) then return end
        local redraw = now.activeTab == "profit" and now.RefreshActiveTabOverFrames or now.RefreshActiveTab
        pcall(redraw, now)
    end)
end

--------------------------------------------------------------------------------
-- Shared search state
--------------------------------------------------------------------------------

-- Browse and search results are one set of client state, shared with Blizzard's
-- auction house frame. Whichever query was sent last owns it, so our price check
-- and Blizzard's sell-tab search overwrite each other -- and a query dropped by
-- the throttle leaves whatever was waiting on that state waiting for ever. Hence
-- both halves of this: never leave a request of ours pending, and when one does
-- go missing, settle the shared state on the way out.

--- Forget any search of ours that is in flight, timer included.
--- Drop a search whose caller has stopped waiting for it.
--
-- A price check gives up at five seconds and goes on with the last known
-- price, while the search itself may still answer up to three seconds later.
-- That late answer is not a check of the price the player was already shown,
-- so it is no longer this caller's: it is read like anybody else's results.
-- The search is also forgotten as a recent one, or the next click within
-- twenty seconds was told "recent" and treated as checked when it never was.
--
-- Matched by the caller's own callback, so a newer search for the same item
-- from somewhere else is left alone.
function Scanner:AbandonItemScan(callback)
    local pending = self.pendingItem
    if callback == nil or not pending or pending.callback ~= callback then return false end

    -- The timer is kept, with nobody waiting on it: it is what settles
    -- Blizzard's results panel if the auction house never answers. Cancelled
    -- here, the panel could sit on "searching" for the rest of the visit.
    self.pendingItem = nil
    self.abandonedItem = pending
    if self.recentItemScans then self.recentItemScans[pending.recentKey or pending.itemID] = nil end

    return true
end

function Scanner:ClearSearchState()
    if self.searchTimeout then
        self.searchTimeout:Cancel()
        self.searchTimeout = nil
    end

    self.pendingItem = nil
    self.abandonedItem = nil
end

--- What the player has typed into Blizzard's search box, if it can be read.
local function GetBlizzardSearchText()
    local frame = _G.AuctionHouseFrame
    if type(frame) ~= "table" then return nil end

    local bar = frame.SearchBar
    local box = type(bar) == "table" and bar.SearchBox

    if type(box) ~= "table" or type(box.GetText) ~= "function" then return nil end

    local ok, text = pcall(box.GetText, box)
    return ok and text or nil
end

--- Put the shared browse state back into a finished condition.
--
-- Blizzard's list shows its searching indicator for exactly as long as
-- HasFullBrowseResults reports false, and nothing else will ever set that true
-- if the query it was waiting on got dropped. So when the auction house is open
-- and that state is still unfinished after a request of ours went missing, send
-- one more query -- the player's own search text where it can be read -- so a
-- results event actually arrives and the indicator clears.
--
-- Once per visit to the auction house: this is a repair, and a repair that
-- retries is just the loop that caused the problem.
function Scanner:SettleSearchDisplay(reason)
    if not self.isAuctionHouseOpen then return false end
    if self.settledSearchDisplay then return false end

    -- A page-by-page scan waiting its turn shares the "browse" slot in the
    -- queue: this query would replace it, and the scan would never run. Its
    -- own queries settle the display anyway.
    if self.browseQueued or self.isBrowsing then return false end

    if not Util.HasFunction("C_AuctionHouse.HasFullBrowseResults") then return false end

    local ok, hasFull = pcall(C_AuctionHouse.HasFullBrowseResults)
    if not ok or hasFull then return false end

    self.settledSearchDisplay = true

    ns.Debug(("tidying the auction house search results: %s"):format(
        reason or "no reason"))

    -- No onSend, so isBrowsing stays false and OnBrowseResults treats what
    -- comes back as somebody else's results rather than a page of a sweep. That
    -- is the intent: this query exists to let the client finish a search it is
    -- stuck on, and it must not restart paging. Passive capture will read the
    -- rows it returns, which is a bonus and not the reason for sending it.
    self:QueueBrowseQuery(GetBlizzardSearchText() or "")

    return true
end

function Scanner:COMMODITY_SEARCH_RESULTS_UPDATED(_, itemID)
    if not itemID then return end

    local pending = self.pendingItem
    local ours = pending ~= nil and pending.itemID == itemID

    -- Your place in line, for an item you have up (MyAuctions, read only).
    if ns.MyAuctions and ns.MyAuctions.NoteCommodityPlaces then ns.MyAuctions:NoteCommodityPlaces(itemID) end

    -- Not ours, and not wanted: leave the results alone exactly as before.
    if not ours and not self:PassiveCaptureEnabled() then return end

    local listings, raw = {}, {}
    local ok, count = pcall(C_AuctionHouse.GetNumCommoditySearchResults, itemID)

    if ok and count then
        for i = 1, count do
            local infoOk, info = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, i)
            if infoOk and info and info.unitPrice then
                -- Priced past what anyone can pay, it is junk rather than a
                -- market observation, so it never reaches Summarise. It still
                -- goes into raw: `/bts listings` reports what the client said.
                if ns.Prices.IsCredible(info.unitPrice) then
                    local quantity = info.quantity or 1
                    local ownUnits = tonumber(info.numOwnerItems)

                    -- A price level holds everyone's units at that price. When
                    -- the client says how many of them are yours, only those
                    -- are yours: a level you share with a rival is still a
                    -- rival price, and calling it all yours had the next
                    -- listing undercut the level above instead.
                    if info.containsOwnerItem == true and ownUnits and ownUnits > 0
                        and ownUnits < quantity then
                        listings[#listings + 1] = {
                            unitPrice = info.unitPrice, quantity = ownUnits, isOwn = true,
                        }
                        listings[#listings + 1] = {
                            unitPrice = info.unitPrice, quantity = quantity - ownUnits, isOwn = false,
                        }
                    else
                        listings[#listings + 1] = {
                            unitPrice = info.unitPrice,
                            quantity = quantity,
                            isOwn = info.containsOwnerItem == true,
                        }
                    end
                end

                raw[#raw + 1] = {
                    quantity = info.quantity or 1,
                    unitPrice = info.unitPrice,
                    ownerFlag = info.containsOwnerItem,
                    ownUnits = info.numOwnerItems,
                }
            end
        end
    end

    -- Recorded here as well as on the item path. Without it `/bts listings`
    -- answered a commodity search with whatever item was searched before it,
    -- under that item's name.
    self.lastItemListings = { itemID = itemID, raw = raw, isCommodity = true }

    -- A book of unit-priced listings only ever comes back for a commodity.
    -- Read off the raw rows, not the priced book: whether an item is a
    -- commodity is true regardless of what anyone listed it for, and a book
    -- emptied by the credibility filter would otherwise unlearn it.
    if #raw > 0 then self:LearnCommodity(itemID, true) end

    -- Only part of the book may have come back. Its count is then not what
    -- is listed, and Sold a day must not read the gap as sales.
    local partial = not Scanner.HasFullResults("C_AuctionHouse.HasFullCommoditySearchResults", itemID)

    if not ours then
        self:CapturePassiveListings(itemID, listings, partial)
        return
    end

    self:FinishItemScan(itemID, listings, true, partial)
end

function Scanner:ITEM_SEARCH_RESULTS_UPDATED(_, itemKey)
    local pending = self.pendingItem

    -- An event with no key at all can only be read as an answer to whatever we
    -- asked about last; one that carries a key speaks for itself.
    local ours = pending ~= nil
        and (type(itemKey) ~= "table" or itemKey.itemID == nil or itemKey.itemID == pending.itemID)

    -- Read the book with the key that describes it: ours when it is our search,
    -- the event's own otherwise. The getters take the key, not the item id, so
    -- without one there is nothing to read.
    local key = ours and pending.itemKey or itemKey
    if type(key) ~= "table" then return end

    local itemID = key.itemID or (ours and pending.itemID)
    if not itemID then return end

    -- Your place in line, for an item you have up (MyAuctions, read only).
    if key.itemID and ns.MyAuctions and ns.MyAuctions.NoteItemPlaces then ns.MyAuctions:NoteItemPlaces(key) end

    if not ours and not self:PassiveCaptureEnabled() then return end

    local listings = {}
    local raw = {}
    local bySuffix = {}

    local ok, count = pcall(C_AuctionHouse.GetNumItemSearchResults, key)

    if ok and count then
        for i = 1, count do
            local infoOk, info = pcall(C_AuctionHouse.GetItemSearchResultInfo, key, i)
            if infoOk and info and info.buyoutAmount and info.buyoutAmount > 0 then
                local quantity = info.quantity or 1
                local unitPrice = Util.UnitPriceFromStack(itemID, info.buyoutAmount, quantity)

                -- Kept as the client gave them, so `/bts listings` can show
                -- what was read rather than what was concluded from it.
                raw[#raw + 1] = {
                    buyoutAmount = info.buyoutAmount,
                    quantity = quantity,
                    maxStack = Util.GetMaxStackSize(itemID),
                    unitPrice = unitPrice,

                    -- Kept unnormalised, because nil and false mean different
                    -- things here: false is "the client says this is not
                    -- yours", nil is "the client never said". Pricing has to
                    -- collapse them, a diagnostic must not -- undercutting
                    -- your own listing by a silver every repost, and this
                    -- client not reporting ownership at all, look identical
                    -- from the chat frame and want opposite responses.
                    ownerFlag = info.containsOwnerItem,
                }

                -- Junk prices stay out of the book for the same reason as on
                -- the commodity path, and stay in raw for the same reason too.
                if ns.Prices.IsCredible(unitPrice) then
                    local listing = {
                        unitPrice = unitPrice,
                        quantity = quantity,
                        isOwn = info.containsOwnerItem == true,
                    }
                    listings[#listings + 1] = listing

                    -- Under its random suffix too: the key's own, or the
                    -- listing's link when the search was for every suffix.
                    local suffix = tonumber(key.itemSuffix) or 0
                    if suffix == 0 then
                        suffix = LinkSuffix(info.itemLink) or 0
                    elseif ns.Prices.LearnSuffix then
                        -- The listing's link beside its key: which bonus
                        -- is which suffix, for the copies in the bags.
                        ns.Prices:LearnSuffix(info.itemLink, suffix)
                    end
                    if suffix ~= 0 then
                        bySuffix[suffix] = bySuffix[suffix] or {}
                        table.insert(bySuffix[suffix], listing)
                    end
                end
            end
        end
    end

    self.lastItemListings = { itemID = itemID, raw = raw }

    -- A listing with a stack buyout is an item auction, so the item is not a
    -- commodity, and that is now known without ever holding one.
    if #raw > 0 then self:LearnCommodity(itemID, false) end

    -- As on the commodity path: a book only partly read gives no count.
    local partial = not Scanner.HasFullResults("C_AuctionHouse.HasFullItemSearchResults", key)

    -- A key that names a suffix finds that suffix's listings and no others:
    -- they say nothing about the rest of the item (Prices:RecordSuffixLook).
    local only = tonumber(key.itemSuffix) or 0
    if only ~= 0 then
        if ours then
            self:FinishItemScan(itemID, listings, false, partial, only)
        elseif self:CapturePassiveListings(itemID, listings, partial, bySuffix, only) then
            ns.Prices:RecordSuffixLook(itemID, only, listings, time(), partial)
        end
        return
    end

    if not ours then
        if self:CapturePassiveListings(itemID, listings, partial, bySuffix) and next(bySuffix)
            and ns.Prices.CommitSuffixes then
            ns.Prices:CommitSuffixes(itemID, bySuffix, time())
        end
        return
    end

    self:FinishItemScan(itemID, listings, false, partial)
    -- After the item's own price, so the suffixes have one to sit beside.
    if next(bySuffix) and ns.Prices.CommitSuffixes then ns.Prices:CommitSuffixes(itemID, bySuffix, time()) end
end

-- @param suffix set when the search was for that one random suffix alone
function Scanner:FinishItemScan(itemID, listings, isCommodity, partial, suffix)
    local pending = self.pendingItem
    self.pendingItem = nil

    local marketValue, minBuyout, quantity, rivalMin, ownMin, ignoredLow, ladder =
        ns.Prices:Summarise(listings, ns.Prices:GetScanValue(itemID, "market"))

    -- As CapturePassiveListings: the estimate from before this look is kept.
    if ns.Prices.KeepBeforeLook then ns.Prices:KeepBeforeLook(itemID) end

    -- "fresh" and "empty" both mean the auction house answered. They are told
    -- apart because an empty answer is information -- there is nothing listed
    -- -- while no answer at all leaves us on old data.
    local status = marketValue and "fresh" or "empty"

    if suffix then
        ns.Prices:RecordSuffixLook(itemID, suffix, listings, time(), partial)
    elseif marketValue then
        ns.Prices:Record(itemID, marketValue, minBuyout, quantity, nil, rivalMin, ownMin, ignoredLow, ladder, partial)
    else
        -- The search came back with nothing in it. Recording that is the whole
        -- point of asking: it clears the rival price, so the next listing
        -- cannot undercut a seller who has already sold out or expired.
        ns.Prices:RecordEmpty(itemID)
    end

    -- A price just checked: fast listing lists it on the next click.
    if ns.Posting and ns.Posting.NoteChecked then
        pcall(ns.Posting.NoteChecked, ns.Posting, itemID, pending and pending.itemKey)
    end

    if pending and pending.callback then
        pending.callback(itemID, marketValue, minBuyout, quantity, isCommodity,
            listings, status)
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

function Scanner:AUCTION_HOUSE_SHOW()
    self.isAuctionHouseOpen = true
    self.autoScanTried = false
    -- No scan of this visit yet: the last visit's house is not this one's.
    self.scanHouse = nil
    -- A new visit: purchases are held to what the list says from now on.
    if ns.Prices.ForgetBeforeLook then ns.Prices:ForgetBeforeLook() end
    self.settledSearchDisplay = false

    -- Give the auction house a moment to be ready for queries. Longer than it
    -- strictly needs, on purpose: the player often opens the house to post
    -- something, and a sweep starting underneath their first click is how their
    -- own listing ended up refused for going too fast.
    C_Timer.After(3, function()
        -- First the rows of a quick scan the last visit cut short.
        if not Scanner:ReadWaitingSnapshot() then Scanner:ConsiderAutoScan() end
    end)
end

--- Scan without being asked when there is nothing useful to work from.
--
-- The Forever beta can start a session with no saved data at all. Rather
-- than leave the addon looking broken until the player finds the Scan
-- button, rebuild the price database on the spot. A full sweep is one
-- request and a read loop, so this costs seconds, not minutes.
function Scanner:ConsiderAutoScan(attempt)
    if ns.Config:Get("autoScan") == false then return end
    if self.isScanning or self.scanQueued then return end
    -- One a visit: whatever happened to it, it is not tried again until the
    -- auction house is opened again.
    if self.autoScanTried then return end

    -- Queueing behind the sell frame would also work, but then a scan nobody
    -- asked for sits in the queue until it expires. Come back later instead, and
    -- give up quietly if the player is selling the whole time.
    attempt = attempt or 1

    local fighting = type(InCombatLockdown) == "function" and InCombatLockdown()
    if fighting or ns.AHQueue:PlayerIsSelling() then
        if attempt > 4 then return end

        ns.Debug("waiting to scan: Blizzard's Sell tab is open")
        C_Timer.After(20, function() Scanner:ConsiderAutoScan(attempt + 1) end)
        return
    end

    local allowed = self:CanFullScan()
    if not allowed then return end

    local count = ns.Prices:Count()
    -- A sweep that stopped at the page limit is not a full scan, but it is
    -- as far as a sweep can get here, so repeating it at once gains nothing.
    local lastScan = ns.Prices:GetLastScan()

    local stale = not lastScan
        or (time() - lastScan) > (ns.Config:Get("staleAfterSeconds") or 172800)

    if count > 0 and not stale then
        -- Prices that are fine but not fresh: one quiet quick scan, when the
        -- last scan is over AUTO_QUICK_AFTER old and the quick scan is ready.
        -- Never page by page for this; that is the Scan button's.
        if time() - lastScan <= Scanner.AUTO_QUICK_AFTER then return end
        self.autoScanTried = true
        self:StartFullScan({ quickOnly = true })
        return
    end

    self.autoScanTried = true
    ns.Print(count == 0
        and L["no price data, so scanning automatically"]
        or L["prices are out of date, so scanning automatically"])

    self:StartFullScan()
end

function Scanner:AUCTION_HOUSE_CLOSED()
    self.isAuctionHouseOpen = false
    self.settledSearchDisplay = false
    -- Rows still being read are kept as far as they got (CancelScan), and
    -- read to the end on the way back in (ReadWaitingSnapshot).
    if self.isReading then self.replicateUnread = true end
    -- Kept as the house they were read at, a goblin one too.
    self.keepingHouse = self.scanHouse
    local ok, err = pcall(self.CancelScan, self)
    self.keepingHouse = nil
    if not ok then geterrorhandler()(err) end
end

function Scanner:OnEnable()
    -- Every browse search, whoever sends it. A search sent while a sweep is
    -- out means the next results may be that search's, so the sweep can no
    -- longer claim to have seen the whole auction house. hooksecurefunc
    -- watches without replacing, so Blizzard's own call is untouched.
    -- Favourites and item-key searches fill the same results slot (the Buy
    -- tab runs a favourites search by itself), so they count too.
    if type(hooksecurefunc) == "function" and type(C_AuctionHouse) == "table" then
        local function Foreign()
            if Scanner.isBrowsing and not Scanner.sendingOwnBrowse then
                Scanner.browseForeign = true
            end
        end
        -- Another addon asking for the quick full scan uses up the same
        -- fifteen minutes. Ours asked then would go unanswered and only
        -- give way to the page-by-page scan half a minute later, so the
        -- cooldown is stamped here and the next scan goes straight to pages.
        if type(C_AuctionHouse.ReplicateItems) == "function" then
            pcall(hooksecurefunc, C_AuctionHouse, "ReplicateItems", function()
                if Scanner.sendingOwnReplicate or not ns.db then return end
                ns.db.lastReplicateRequest = time()
                ns.db.lastReplicateAnswered = nil
                ns.db.lastReplicateByOther = true
            end)
        end

        for _, name in ipairs({ "SendBrowseQuery", "SearchForFavorites", "SearchForItemKeys" }) do
            if type(C_AuctionHouse[name]) == "function" then
                pcall(hooksecurefunc, C_AuctionHouse, name, function(query)
                    Foreign()
                    -- Whichever query went last owns the results, so only a
                    -- browse by name can be read as "not listed" (NameSearchSent).
                    pcall(Scanner.NameSearchSent, Scanner, name == "SendBrowseQuery" and query or nil)
                end)
            end
        end
    end

    ns.RegisterEvent(self, "AUCTION_HOUSE_SHOW", self.AUCTION_HOUSE_SHOW)
    ns.RegisterEvent(self, "AUCTION_HOUSE_CLOSED", self.AUCTION_HOUSE_CLOSED)
    ns.RegisterEvent(self, "REPLICATE_ITEM_LIST_UPDATE", self.REPLICATE_ITEM_LIST_UPDATE)

    -- Browse results arrive as either event depending on whether this is a
    -- fresh query or another page of one.
    ns.RegisterEvent(self, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", self.OnBrowseResults)
    ns.RegisterEvent(self, "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", self.OnBrowseResults)
    ns.RegisterEvent(self, "COMMODITY_SEARCH_RESULTS_UPDATED", self.COMMODITY_SEARCH_RESULTS_UPDATED)
    ns.RegisterEvent(self, "ITEM_SEARCH_RESULTS_UPDATED", self.ITEM_SEARCH_RESULTS_UPDATED)

    -- What is and is not in the bags is only worth remembering until they
    -- change.
    ns.RegisterEvent(self, "BAG_UPDATE_DELAYED", self.ForgetNotHeld)
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

ns.RegisterCommand("scan", L["scan the auction house (open it first)"], function()
    ns.Scanner:StartFullScan()
end)

ns.RegisterCommand("cancel", L["stop the running scan"], function()
    ns.Scanner:CancelScan()
end)

-- What the addon knows about the quick full scan's cooldown, and what a
-- running scan is doing. The cooldown is the server's, so this can only say
-- when the addon last really sent the request and whether anything came back.
ns.RegisterCommand("scanstatus", L["show when the quick full scan was last used and what a scan is doing"], function()
    local S = ns.Scanner
    local sent = ns.db and ns.db.lastReplicateRequest
    local answered = ns.db and ns.db.lastReplicateAnswered

    if not sent then
        ns.Print("quick full scan: not used since this was recorded")
    else
        ns.Print(("quick full scan: last sent %s, %s"):format(
            Util.FormatAgeAgo(time() - sent),
            answered and answered >= sent and ("and it answered after %ds"):format(answered - sent)
                or "and it did not answer"))
    end

    local cooldown = S:GetSnapshotCooldown()
    ns.Print(cooldown and ("the addon will wait %s before asking again"):format(
            cooldown < 60 and "under a minute" or Util.FormatAge(cooldown))
        or "the addon will ask for it on the next scan")

    if S.isBrowsing or S.browseQueued then
        ns.Print(("page-by-page scan running: %d page(s) read, %s"):format(
            S.browsePages or 0,
            S.browseTimeout and "waiting for the next page to answer" or "waiting its turn to ask for the next page"))
    elseif S.scanQueued then
        ns.Print("quick full scan waiting its turn to be sent")
    elseif S.isScanning then
        ns.Print("a scan is running")
    else
        ns.Print("no scan running")
    end
end)

-- Forces the paged path, skipping the rate-limited snapshot entirely. Useful
-- when the snapshot is unavailable and for testing the fallback on its own.
ns.RegisterCommand("browse", L["scan page by page, skipping the quick full scan"], function()
    if not ns.Scanner.isAuctionHouseOpen then
        ns.Print(L["the auction house must be open"])
        return
    end

    ns.Scanner:CancelScan()
    ns.Scanner.scanStartedAt = GetTime()
    ns.Scanner.scanStartedWall = time()
    ns.Scanner.verbose = true
    ns.Scanner:StartBrowseScan()
end)

-- Proves, rather than assumes, that the bulk snapshot's prices are being read
-- with the right units: a targeted search is authoritative, so if the two
-- disagree the snapshot maths is wrong.
ns.RegisterCommand("listings", L["what the last price check found"], function()
    local last = ns.Scanner.lastItemListings

    if not last or not last.raw or #last.raw == 0 then
        ns.Print("no price check has come back yet. Click List on something first")
        return
    end

    ns.Print(("what the auction house said about %s"):format(Util.GetItemLabel(last.itemID)))

    for i = 1, math.min(#last.raw, 10) do
        local entry = last.raw[i]

        -- A quantity above the stack size is the misreport worth seeing: it is
        -- the total on offer, not this listing's stack, and dividing by it is
        -- what priced a Linen Bag at one copper.
        local suspect = entry.maxStack and entry.quantity > entry.maxStack

        ns.PrintRaw(("  %2d. buyout %s  qty %d  stacks to %s  -> %s each%s%s"):format(
            i,
            Util.FormatMoney(entry.buyoutAmount or entry.unitPrice, { noColor = true }),
            entry.quantity,
            entry.maxStack and tostring(entry.maxStack) or "unknown",
            Util.FormatMoney(entry.unitPrice, { noColor = true }),
            entry.ownerFlag == true and "  <-- yours" or "",
            suspect and "  <-- qty is not a stack size, so the price was not divided" or ""))
    end

    if #last.raw > 10 then
        ns.PrintRaw(("  ... and %d more"):format(#last.raw - 10))
    end

    -- Pricing skips your own listings when picking a rival to undercut, which
    -- only works if the client says which are yours. If it never says, every
    -- repost undercuts your own auction by a silver, and nothing on screen
    -- would look wrong. So report whether the answer was given, not just what
    -- it was.
    local mine, answered = 0, 0

    for i = 1, #last.raw do
        local flag = last.raw[i].ownerFlag
        if flag ~= nil then answered = answered + 1 end
        if flag == true then mine = mine + 1 end
    end

    if answered == 0 then
        ns.Warn(("the game did not say who owns any of those %d listing(s), "):format(#last.raw)
            .. "so your own auctions cannot be told apart from anyone else's.")
    else
        ns.PrintRaw(("  owner known for %d of %d; %d of them yours"):format(
            answered, #last.raw, mine))
    end
end)

ns.RegisterCommand("verify", L["<itemID>: compare the scanned price with a fresh search"], function(args)
    local itemID = tonumber(args:match("(%d+)"))
    if not itemID then
        ns.Print("usage: /bts verify <itemID>")
        return
    end

    local before = ns.Prices:Get(itemID)
    local snapshotMarket = before and before.market
    local snapshotMin = before and before.min

    ns.Print(("checking item %d against a fresh search..."):format(itemID))

    ns.Scanner:ScanItem(itemID, function(_, marketValue, minBuyout, quantity, isCommodity, _, status)
        -- Only an answered search can say nobody is selling it.
        if status == "recent" then
            ns.Print("that item was searched under 20 seconds ago; run this again shortly.")
            return
        elseif status == "superseded" or status == "unavailable" then
            ns.Warn("the search did not get an answer; try again in a moment.")
            return
        end

        if not marketValue then
            ns.Warn("nobody has that item listed right now")
            return
        end

        ns.PrintRaw(("  now:      market %s   min %s   qty %d   %s"):format(
            Util.FormatMoney(marketValue), Util.FormatMoney(minBuyout), quantity or 0,
            isCommodity and "commodity" or "item auction"))

        if snapshotMin then
            ns.PrintRaw(("  scanned:  market %s   min %s"):format(
                Util.FormatMoney(snapshotMarket), Util.FormatMoney(snapshotMin)))

            local ratio = minBuyout > 0 and (snapshotMin / minBuyout) or 0
            if ratio > 0.9 and ratio < 1.1 then
                ns.PrintRaw(("  |c%sthe two agree|r"):format(ns.COLORS.profit))
            else
                ns.PrintRaw(("  |c%sMISMATCH: the scanned price is %.2fx the price now|r"):format(
                    ns.COLORS.loss, ratio))
            end
        else
            ns.PrintRaw("  no scanned price yet; run /bts scan first to compare")
        end
    end)
end)

-- Reports the OUTCOME of passive capture, not that it is switched on: how many
-- prices this session actually took from searches the addon did not make, and
-- which items they were. A diagnostic that says "enabled" would have been true
-- the whole time the handlers were dropping every row on the floor.
ns.RegisterCommand("learned", L["prices picked up from your own auction house searches"], function()
    local Scanner = ns.Scanner

    if not Scanner:PassiveCaptureEnabled() then
        ns.Print("learning from your searches is turned off in Settings, under Advanced")
        return
    end

    local count = Scanner.passiveCount or 0

    if count == 0 then
        ns.Print("no prices learned from your searches yet this session")

        if not Scanner.isAuctionHouseOpen then
            ns.PrintRaw("  the auction house is closed; search for something with it open")
        else
            ns.PrintRaw("  type in the auction house search box and run this again")
        end
        return
    end

    ns.Print(("%s price update%s from %s item%s, learned from your own searches"):format(
        Util.Comma(count), count == 1 and "" or "s",
        Util.Comma(Scanner.passiveItemCount or 0),
        (Scanner.passiveItemCount or 0) == 1 and "" or "s"))

    for _, entry in ipairs(Scanner.passiveRecent or {}) do
        ns.PrintRaw(("  %s  %s  %s"):format(
            Util.GetItemLabel(entry.itemID),
            Util.FormatMoney(entry.price, { noColor = true }),
            Util.FormatAgeAgo(time() - entry.at)))
    end
end)
