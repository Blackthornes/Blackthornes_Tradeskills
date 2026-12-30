-- Blackthornes Tradeskills -- Logic/CheckAhead.lua
-- Prices on the Sell list, checked before the player clicks.
--
-- Asked 2026-11-29 (the owner, after a player's report): posting should be easier and answer faster. A listing took two
-- clicks: the first searched for the item's price, the second listed it.
-- Now, while the Sell list shows at the auction house, the prices of its
-- rows are checked in the background, so the first click on a row lists it.
--
-- How it stays out of the way:
--   * One search asks about the whole list at once (Posting:CheckAll, the
--     same search List Next makes). What that leaves (a copy with a random
--     suffix, an item never seen) is searched for one at a time, the rows
--     on show first, top row first.
--   * Nothing goes out while a scan runs, while a search the player asked
--     for is out, while a listing is still being confirmed, or for a few
--     seconds after any click on List. Each search waits its turn in the
--     queue (Core/AHQueue.lua) behind anything the player is waiting on.
--   * A scan that just priced everything (Posting:ScannedLately) leaves
--     nothing to check. With "Auto Scan:" on, the scan the auction house
--     starts by itself is waited for.
--   * Once the player has searched this visit (a list's Search All, a
--     row's search, the game's own search box), the search for the whole
--     list stays home and rows are checked one at a time. The game keeps
--     one set of search results, and the whole-list search took over the
--     player's: a list's Search All showed nothing on the Buy tab until
--     the auction house was opened again (a player's report, 2026-12-12).
--     The favourites the Buy tab shows as the auction house opens are kept
--     the same way, until another search replaces them.
--   * It never lists anything and never asks anything. A check marks the
--     price checked (Posting:NoteChecked, by the scanner), and only the row
--     it was for is drawn again.
--
-- "Check Prices Ahead:" on the Auction House page (checkPricesAhead, on
-- unless unticked; never rename it). Looked at from the Sell list's label
-- ticker (PostPanel:UpdateWaitLabels), so it has no timer of its own and
-- stops with the panel. Tested in tools/test_checkahead.lua.

local _, ns = ...

local CheckAhead = ns.NewModule("CheckAhead")

-- Seconds between two looks at the list. A look is cheap: it reads a few
-- flags and the rows on show.
CheckAhead.LOOK_EVERY = 0.5

-- After a click on List, nothing is checked ahead for this long.
CheckAhead.AFTER_CLICK = 3

-- Between two single searches, so the auction house is free for a click
-- most of the time.
CheckAhead.BETWEEN = 2

-- A single search that never reports back is let go after this long.
CheckAhead.GIVE_UP = 12

-- After the search for the whole list, single searches wait this long for
-- its answer.
CheckAhead.AFTER_ALL = 3

-- An item whose single search found no answer is not asked about again for
-- this long.
CheckAhead.TRY_AGAIN = 120

-- With "Auto Scan:" on, how long after the first look the auction
-- house's own scan is waited for before anything is checked ahead.
CheckAhead.SCAN_FIRST = 4

-- Sends of ours inside the queue's window that still leave room for the
-- player's own requests.
CheckAhead.ROOM = 4

--- Is the setting on? On unless unticked.
function CheckAhead:On()
    return ns.Config:Get("checkPricesAhead") ~= false
end

--- Is this item's price being checked ahead right now?
-- @param link  only this copy (Posting.RowKey), when given
function CheckAhead:IsChecking(itemID, link)
    local current = rawget(self, "current")
    return type(current) == "table" and itemID ~= nil and current.itemID == itemID
        and (link == nil or current.key == ns.Posting.RowKey(itemID, link))
end

--- Let go of the search that is out, without an answer.
local function Drop(self)
    local current = rawget(self, "current")
    if type(current) ~= "table" then return nil end
    self.current = nil
    if ns.Scanner and ns.Scanner.AbandonItemScan then
        pcall(ns.Scanner.AbandonItemScan, ns.Scanner, current.callback)
    end
    return current.itemID, current.key
end

--- The player clicked List: the search that is out is let go, so the
--- click's own search is a new one, and nothing more goes out for a moment.
function CheckAhead:StandAside()
    self.holdUntil = GetTime() + CheckAhead.AFTER_CLICK
    Drop(self)
end

--- The auction house closed, or the checks were forgotten.
function CheckAhead:Stop()
    Drop(self)
    self.tried, self.allAt, self.holdUntil, self.nextLook, self.since = nil, nil, nil, nil, nil
    self.playerSearched, self.favourites = nil, nil
end

--- Has the player sent a search of their own this visit? Its results are
--- the ones on show, and the search for the whole list would replace them.
function CheckAhead:PlayerSearched()
    return rawget(self, "playerSearched") == true
end

--- Are the player's favourites the results on show? The Buy tab searches
--- for them by itself as the auction house opens, and again on a click on
--- its star.
function CheckAhead:FavouritesOnShow()
    return rawget(self, "favourites") == true
end

--- Would the search for the whole list replace results the player is
--- looking at?
function CheckAhead:KeepsResults()
    return self:PlayerSearched() or self:FavouritesOnShow()
end

--- The favourites search went out. The game sends it before the addon
--- hears that the auction house opened, so that is not asked here. Leaving
--- the auction house forgets it (Stop).
function CheckAhead:NoteFavourites()
    self.favourites = true
end

--- A search went out that fills the game's one set of results. Ours (the
--- whole-list check, a scan's pages) do not count; anyone else's does.
function CheckAhead:NoteSearch()
    -- Whoever sent it, it replaced the favourites.
    self.favourites = nil
    local scanner, posting = ns.Scanner, ns.Posting
    if not (scanner and scanner.isAuctionHouseOpen) then return end
    if posting and rawget(posting, "sendingCheckAll") then return end
    if scanner.isBrowsing or scanner.sendingOwnBrowse then return end
    self.playerSearched = true
end

function CheckAhead:OnEnable()
    -- hooksecurefunc runs after the game's call and changes nothing. The
    -- favourites search the Buy tab sends by itself on opening is nobody's
    -- click, so it is kept apart: a scan or a check the player asked for
    -- replaces it, and the whole list is checked at once again.
    if type(hooksecurefunc) ~= "function" or type(C_AuctionHouse) ~= "table" then return end
    if type(C_AuctionHouse.SearchForFavorites) == "function" then
        pcall(hooksecurefunc, C_AuctionHouse, "SearchForFavorites", function() CheckAhead:NoteFavourites() end)
    end
    for _, name in ipairs({ "SendBrowseQuery", "SearchForItemKeys" }) do
        if type(C_AuctionHouse[name]) == "function" then
            pcall(hooksecurefunc, C_AuctionHouse, name, function() CheckAhead:NoteSearch() end)
        end
    end
end

--- Why nothing may be sent right now, or nil when a search may go out.
function CheckAhead:Waits()
    local scanner, posting, queue = ns.Scanner, ns.Posting, ns.AHQueue
    if not (scanner and scanner.isAuctionHouseOpen) then return "closed" end
    if ns.Config:Get("verifyPriceBeforePosting") == false then return "no checks" end
    if posting.IsBlocked and posting:IsBlocked() then return "blocked" end

    -- A scan is running, or is about to: it prices more than this would.
    if scanner.isScanning or scanner.scanQueued or scanner.isBrowsing or scanner.browseQueued then
        return "scan"
    end
    -- The scan the auction house starts by itself comes a few seconds after
    -- it opens (Scanner:AUCTION_HOUSE_SHOW); it is given that long to start.
    local now = GetTime()
    if ns.Config:Get("autoScan") ~= false and now - (rawget(self, "since") or now) < CheckAhead.SCAN_FIRST then
        return "scan soon"
    end
    if posting:ScannedLately() then return "scanned" end

    -- Someone is waiting on a search, or a listing is going through.
    if scanner.pendingItem then return "search" end
    if rawget(posting, "pending") then return "listing" end
    if now < (rawget(self, "holdUntil") or 0) then return "click" end
    if queue and queue.WhyNotReady and queue:WhyNotReady(queue.PRIORITY.normal) then return "busy" end
    if queue and queue.RecentSendCount and queue:RecentSendCount() >= CheckAhead.ROOM then return "room" end
    return nil
end

--- Does this line still need its price checked?
local function Needs(line)
    if type(line) ~= "table" or not line.itemID or line.noted then return false end
    local posting = ns.Posting
    if line.link then return not posting:IsFreshCopy(line.itemID, line.link) end
    return not posting:IsFresh(line.itemID)
end

--- Was a single search for this item tried lately without an answer?
local function Tried(self, line)
    local tried = rawget(self, "tried")
    local at = type(tried) == "table" and tried[ns.Posting.LineKey(line)]
    return type(at) == "number" and (GetTime() - at) < CheckAhead.TRY_AGAIN
end

--- One search for every plain item on the list not asked about yet. True
--- when it went into the queue.
function CheckAhead:CheckList(lines)
    if self:KeepsResults() then return false end
    local posting = ns.Posting
    local fresh = 0
    for _, line in ipairs(lines or {}) do
        if Needs(line) and not line.link and not posting:BulkTried(line.itemID) then fresh = fresh + 1 end
    end
    -- One item alone is searched for by itself: that reads its real listings.
    if fresh < 2 then return false end

    local unasked = {}
    for _, line in ipairs(lines) do
        if not line.noted and not (line.itemID and posting:BulkTried(line.itemID)) then
            unasked[#unasked + 1] = line
        end
    end
    local started = posting:CheckAll(unasked, { quiet = true })
    if started then self.allAt = GetTime() end
    return started and true or false
end

--- Search for one row's price. True when it was asked.
function CheckAhead:CheckOne(line)
    local posting, scanner = ns.Posting, ns.Scanner
    local itemID = line.itemID
    local key = posting.LineKey(line)
    local current = { itemID = itemID, key = key, at = GetTime() }

    current.callback = function(_, _, _, _, _, _, status)
        if rawget(CheckAhead, "current") ~= current then return end
        CheckAhead.current = nil
        -- Pushed aside by the player's own search: asked again later.
        if status ~= "superseded" then
            if type(rawget(CheckAhead, "tried")) ~= "table" then CheckAhead.tried = {} end
            CheckAhead.tried[key] = GetTime()
        end
        CheckAhead.nextLook = GetTime() + CheckAhead.BETWEEN
        posting:RowChanged(itemID)
    end

    self.current = current
    local started = scanner:ScanItem(itemID, current.callback, {
        priority = ns.AHQueue.PRIORITY.normal,
        quiet = true,
        itemKey = posting:GetSearchKey(itemID, posting.LineCopy(line)),
    })
    if not started then
        if rawget(self, "current") == current then self.current = nil end
        if type(rawget(self, "tried")) ~= "table" then self.tried = {} end
        self.tried[key] = GetTime()
        return false
    end
    -- Answered at once (a search made moments ago) and already let go.
    if rawget(self, "current") == current then posting:RowChanged(itemID) end
    return true
end

--- One look: send the next search if one may go and a row needs it.
-- @param lines    every line on the Sell list, in order
-- @param onShow   the lines of the rows on show, top first
-- @return "all", "one" or nil for what went out
function CheckAhead:Look(lines, onShow)
    local now = GetTime()
    if now < (rawget(self, "nextLook") or 0) then return nil end
    self.nextLook = now + CheckAhead.LOOK_EVERY
    self.since = rawget(self, "since") or now

    if not self:On() then
        Drop(self)
        return nil
    end

    -- A search out too long is let go, so the rest are not held up.
    local current = rawget(self, "current")
    if type(current) == "table" then
        if now - current.at < CheckAhead.GIVE_UP then return nil end
        local itemID, key = Drop(self)
        if type(rawget(self, "tried")) ~= "table" then self.tried = {} end
        self.tried[key] = now
        ns.Posting:RowChanged(itemID)
    end

    if self:Waits() then return nil end

    if self:CheckList(lines) then return "all" end

    -- The answer to the search for the whole list is still coming.
    local posting = ns.Posting
    local allAt = rawget(self, "allAt")
    if allAt and now - allAt < CheckAhead.AFTER_ALL then return nil end

    -- Once that search has answered, what it left out is not waited for.
    local all = rawget(posting, "checkAll")
    local answered = type(all) == "table" and all.answeredAt ~= nil

    for _, line in ipairs(onShow or {}) do
        if Needs(line) and not Tried(self, line)
                and (answered or not posting:CheckPending(line.itemID)) then
            if self:CheckOne(line) then return "one" end
        end
    end
    return nil
end
