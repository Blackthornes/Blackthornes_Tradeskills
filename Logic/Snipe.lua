-- Blackthornes Tradeskills -- Logic/Snipe.lua
-- The auction house drawer's Snipe tab (the owner approved the mockup and
-- its words, 2026-11-03). While a session runs it asks the auction house for
-- the cheapest listings of items worth sniping, a few items at a time, and
-- keeps the ones priced well under what they are worth. Nothing starts by
-- itself: Start is a click, Stop (or the auction house closing, or the
-- Spending Cap) ends it. Stop keeps the finds on the list so they can still
-- be bought; the auction house closing or the Spending Cap clears them.
--
-- Two ways to watch:
--   "priced"  every item with a price of ours, against that price.
--   "disenchant"  green or better gear the character (or the disenchanter
--                 picked on the Mail page) can break, against what the
--                 materials sell for after the cut.
--   "vendor"  any item a vendor pays for, against what the vendor pays (the
--             same price the Deals tab's vendor flips use). No cut, greys
--             count, and any listing under it is a find; Snipe Below is not
--             used. An item with charges whose vendor price isn't sure yet is
--             left out.
-- A find is a deal when its price is at or under worth * Snipe Below
-- (for "vendor", under the vendor price).
--
-- "of the Monkey" and "of the Wolf" share one item ID, so each suffix is a
-- find of its own (`find.suffix`), judged by its own price and searched for
-- and bought by its own key. Snipe.KeyOf tells finds and pool rows apart.
--
-- Gentle by design: one small search at a time at scan priority (AHQueue
-- holds it while the player sells or buys), the cheapest page only, and the
-- next one only after the last answered. Buying is one click a listing; a
-- big one asks for a second click (Confirm). Nothing here touches a
-- Blizzard frame.

local _, ns = ...

local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Snipe = ns.NewModule("Snipe")

local Util = ns.Util

-- Item keys in one search, and the pause between searches.
Snipe.BATCH = 10
-- Searches start at BATCH_MOST items at once, the most tried on Forever so
-- far. A search that goes unanswered, or comes back with only part of its
-- rows, steps the size back toward BATCH; each full answer steps it up again.
Snipe.BATCH_MOST = 50
Snipe.BATCH_STEP = 5
Snipe.REST = 1.5
-- Nothing below this worth (copper) is watched.
Snipe.MIN_WORTH = 5000
-- A buy at or over this asks twice.
Snipe.CONFIRM_OVER = 100000
Snipe.CONFIRM_FOR = 5
-- Waits, in seconds.
Snipe.REPLY_WAIT = 12
Snipe.QUOTE_WAIT = 10
Snipe.BUY_WAIT = 15
-- A deal readied in the background is checked again this many seconds
-- before its quote runs out, and a quote is never kept past READY_KEEP.
Snipe.REQUOTE_BEFORE = 2
Snipe.READY_KEEP = 30
-- A find that could not be readied waits this long before another try.
Snipe.RETRY_AFTER = 6
-- May a stack's price be asked for outside the player's own click? The
-- game's notes say StartCommoditiesPurchase needs the click, so no: Snipe
-- never calls it from a timer or an event.
Snipe.ASK_OUTSIDE_CLICK = false
-- Most of a stack bought in one click.
Snipe.MOST_UNITS = 20
-- Searches left free in the auction house's budget for the player's own
-- clicks (a buy, a search). Snipe waits while fewer than this are left.
Snipe.HEADROOM = 3
-- Requests kept back from the top find's price check too, for a click.
Snipe.BUY_ROOM = 1
-- An average more than this many times the last scan's cheapest is left out.
Snipe.SILLY_OVER = 10
-- A scan stamp is when the scan started; records seen a little before count.
Snipe.SCAN_SLACK = 3600
-- Pool building: items looked at a frame.
Snipe.SLICE = 300
-- To Disenchant reads at most this many items new to it in one frame.
Snipe.READS_A_FRAME = 20
-- How long a find whose listings held nothing to buy stays off the list
-- while its row still shows the same price.
Snipe.GONE_FOR = 300
-- A search whose answer came in parts is held open this long for the rest
-- (AUCTION_HOUSE_BROWSE_RESULTS_ADDED) before it is read as it stands.
Snipe.PART_WAIT = 2
-- Likely deals come up every pass: the last scan's cheapest was within
-- HOT_NEAR times the deal line, or LISTED_A_LOT or more were up. The rest
-- come up every COLD_EVERY passes, a share of them each pass.
Snipe.HOT_NEAR = 1.25
Snipe.LISTED_A_LOT = 40
Snipe.COLD_EVERY = 3
-- Seconds a pass took for each item, kept from the player's own passes;
-- a new pass is weighed in by this share.
Snipe.PACE_WEIGHT = 0.5
-- A first guess at a pass's length waits for this many items checked.
Snipe.PACE_LEAST = 20

Snipe.SOUND = [[Interface\AddOns\]] .. (ns.ADDON_NAME or "Blackthornes_TS") .. [[\Media\Sounds\snipe-bell-single.ogg]]

Snipe.running = false
Snipe.spent = 0
Snipe.finds = {}
Snipe.version = 0

local pool, cursor, waiting, building, session = {}, 1, nil, false, 0
-- The items this pass looks at, in order (likely deals and the last
-- scan's finds first), and the pass count that picks the rest.
local lane, passNo = {}, 0

local function Now() return (GetTime and GetTime()) or 0 end

local function After(seconds, fn)
    if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end
end

local function Moved()
    Snipe.version = Snipe.version + 1
    if ns.SnipeView and ns.SnipeView.Changed then pcall(ns.SnipeView.Changed, ns.SnipeView) end
    if Snipe.ReadySoon then Snipe:ReadySoon() end
end

local function Get(key, default)
    local ok, value = pcall(function() return ns.Config:Get(key) end)
    if ok and value ~= nil then return value end
    return default
end

--- What the player set: Spending Cap (copper), Snipe Below (percent).
function Snipe:Cap() return tonumber(Get("snipeCap", 0)) or 0 end
--- Buys at or over this many copper take a second click. snipeConfirmOver
--- is unset until the player changes it, which reads as CONFIRM_OVER (10g).
function Snipe:ConfirmOver()
    local over = tonumber(Get("snipeConfirmOver", self.CONFIRM_OVER))
    return math.max(0, math.floor(over or self.CONFIRM_OVER))
end
function Snipe:Percent()
    local pct = tonumber(Get("snipePct", 70)) or 70
    return math.max(10, math.min(95, pct))
end
local WATCHES = { priced = true, disenchant = true, vendor = true, lists = true }
function Snipe:Watch()
    local watch = Get("snipeWatch", "priced")
    return WATCHES[watch] and watch or "priced"
end
function Snipe:Enabled() return Get("snipeTab", false) == true end

--------------------------------------------------------------------------
-- My Lists: the items on the player's shopping lists (2026-11-06)
--------------------------------------------------------------------------

local function Lists() return ns.ShoppingLists end

--- The list My Lists watches: its id, or nil for All Lists. A list that is
--- gone reads as All Lists.
function Snipe:ListChoice()
    local id = tonumber(Get("snipeList", nil))
    if not id or not Lists() then return nil end
    for _, held in ipairs(Lists():Readable()) do
        if tonumber(held.list.id) == id then return id end
    end
    return nil
end

--- The items My Lists watches, each once: the first list on the Lists view
--- that holds it gives how many are wanted and its Most I'll Pay.
-- @return { [itemID] = { id, want, own, rule, list } }, item IDs in order
function Snipe.ListItems(listID)
    local out, order = {}, {}
    if not Lists() then return out, order end
    for _, held in ipairs(Lists():Readable()) do
        local list = held.list
        if not listID or tonumber(list.id) == listID then
            local rule = ns.ListRules and ns.ListRules.Of and ns.ListRules.Of(list).maxPay or nil
            for _, item in ipairs(type(list.items) == "table" and list.items or {}) do
                local id = type(item) == "table" and tonumber(item.id)
                if id and not out[id] then
                    out[id] = {
                        id = id,
                        want = math.max(1, math.floor(tonumber(item.want) or 1)),
                        own = Lists().MaxPayOf and Lists().MaxPayOf(item) or nil,
                        rule = rule,
                        list = list.name,
                    }
                    order[#order + 1] = id
                end
            end
        end
    end
    -- All Lists also watches the other account's lists (Share Shopping
    -- Lists), after this account's own; they have no Most I'll Pay.
    if not listID and Lists().Linked then
        for _, linked in ipairs(Lists():Linked()) do
            for _, item in ipairs(linked.items or {}) do
                local id = type(item) == "table" and tonumber(item[1])
                -- How many they still need: what the list wants less what they have.
                local need = id and math.floor((tonumber(item[2]) or 0) - (tonumber(item[3]) or 0)) or 0
                if id and need > 0 and not out[id] then
                    out[id] = { id = id, want = need, list = linked.name }
                    order[#order + 1] = id
                end
            end
        end
    end
    return out, order
end

--- The most My Lists pays for one: the item's own Most I'll Pay, else its
--- list's rule, else its worth times Snipe Below.
-- @return copper and where it came from ("item", "list", "worth"), or nil
function Snipe:LimitFor(entry)
    if type(entry) ~= "table" then return nil end
    if entry.own then return entry.own, "item" end
    if entry.rule then return entry.rule, "list" end
    if not (ns.Prices and ns.Prices.GetValue) then return nil end
    local ok, value = pcall(ns.Prices.GetValue, ns.Prices, entry.id)
    if not (ok and type(value) == "number" and value > 0) then return nil end
    if ns.Prices.IsCredible and not ns.Prices.IsCredible(value) then return nil end
    local limit = math.floor(value * self:Percent() / 100)
    if limit < 1 then return nil end
    return limit, "worth"
end

--- How many of an item the player owns, counted as the Lists view counts:
--- bags, bank and mail, and a buy still on its way to the mailbox.
function Snipe.Have(itemID)
    if ns.AHBuys and ns.AHBuys.OwnedWithBuys then
        local ok, owned = pcall(ns.AHBuys.OwnedWithBuys, itemID)
        if ok and type(owned) == "number" then return owned end
    end
    if ns.Inventory and ns.Inventory.GetOwnedCount then
        local ok, owned = pcall(ns.Inventory.GetOwnedCount, ns.Inventory, itemID)
        if ok and type(owned) == "number" then return owned end
    end
    return 0
end

--- How many more the player wants (0 once they have enough).
function Snipe.Need(want, itemID)
    return math.max(0, (want or 0) - Snipe.Have(itemID))
end

function Snipe:IsRunning() return self.running end
function Snipe:Spent() return self.spent end
function Snipe:Finds() return self.finds end

--- Remaining under the cap.
function Snipe:Left() return math.max(0, self:Cap() - self.spent) end

--- Can the cap left buy at least one of this find? Prices are each, so a
--- stack whose single unit costs more than what's left is no find at all.
function Snipe.Fits(price, left)
    return type(price) == "number" and type(left) == "number" and price <= left
end

--- Take out the finds the cap left can't buy even one of, so the list only
--- offers what the player can afford. The one being bought stays.
-- @return true when a find was taken out
function Snipe:FitCap()
    local left, pendingFind = self:Left(), self.pending and self.pending.find
    local kept = {}
    for _, find in ipairs(self.finds) do
        if find == pendingFind or Snipe.Fits(find.price, left) then kept[#kept + 1] = find end
    end
    if #kept == #self.finds then return false end
    self.finds = kept
    return true
end

local function Say(text)
    if ns.Notice and ns.Notice.Show then
        local ok = pcall(ns.Notice.Show, ns.Notice, text, { hold = 5, key = "snipe" })
        if ok then return end
    end
    ns.Print(text)
end

--------------------------------------------------------------------------
-- What an item is worth, and who may be watched
--------------------------------------------------------------------------

local function ItemClass(itemID)
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemID)
    if ok then return classID end
end

local function Quality(itemID)
    if not (C_Item and C_Item.GetItemQualityByID) then return nil end
    local ok, quality = pcall(C_Item.GetItemQualityByID, itemID)
    if ok then return quality end
end

local function CanBreak()
    local d = ns.Disenchanter
    if d and d.Knows then
        local ok, knows = pcall(d.Knows, d)
        if ok and knows then return true end
    end
    local mail = ns.QueueMail
    if mail and mail.GetDisenchanter then
        local ok, name = pcall(mail.GetDisenchanter, mail)
        if ok and name and name ~= "" then return true end
    end
    return false
end

--- To Disenchant: read green or better gear the client already holds, so
--- it can be watched. Disenchant reads nothing new by itself while the
--- auction house is open, and Snipe only runs there.
-- @return true when an item was read just now
local function ReadGear(itemID)
    local d = ns.Disenchant
    if not (d and d.ReadHeld) then return false end
    local class = ItemClass(itemID)
    if class ~= 2 and class ~= 4 then return false end
    local quality = Quality(itemID)
    if not quality or quality < 2 then return false end
    local ok, fresh = pcall(d.ReadHeld, d, itemID)
    return ok and fresh == true
end

local function AfterCut(copper)
    if ns.Profit and ns.Profit.NetFromListing then
        local ok, net = pcall(ns.Profit.NetFromListing, ns.Profit, 0, copper)
        if ok and type(net) == "number" and net > 0 then return net end
    end
    return math.floor(copper * (1 - Util.AuctionCut()))
end

--------------------------------------------------------------------------
-- Ignored in Snipe (2026-12-08): items the player put away with a row's x.
-- Account wide, kept apart from Ready to sell's ignoredSellItems. My Lists
-- still shows them: an item on the player's own list is wanted.
--------------------------------------------------------------------------

local function IgnoredTable()
    local db = ns.db
    if not db then return nil end
    if type(db.snipeIgnoredItems) ~= "table" then db.snipeIgnoredItems = {} end
    return db.snipeIgnoredItems
end

function Snipe:IsIgnored(itemID)
    local db = ns.db
    return itemID ~= nil and db ~= nil and type(db.snipeIgnoredItems) == "table"
        and db.snipeIgnoredItems[itemID] ~= nil
end

--- Is this item left out of the watch kind? Never for My Lists.
function Snipe:Hides(itemID, kind)
    return (kind or self:Watch()) ~= "lists" and self:IsIgnored(itemID)
end

local function PlainName(itemID)
    local name
    if C_Item and C_Item.GetItemNameByID then
        local ok, got = pcall(C_Item.GetItemNameByID, itemID)
        if ok and type(got) == "string" and got ~= "" then name = got end
    end
    if not name and Util.GetItemLabel then
        local ok, got = pcall(Util.GetItemLabel, itemID)
        if ok and type(got) == "string" and got ~= "" then name = got end
    end
    return name or ("item " .. tostring(itemID))
end

--- Ignore an item (on = true) or bring it back (false).
function Snipe:SetIgnored(itemID, on, name)
    local list = IgnoredTable()
    if not (list and itemID) then return end
    if on then
        if type(name) ~= "string" or name == "" then name = PlainName(itemID) end
        list[itemID] = name
        -- Out of the pool and the pass, so it is never asked about again.
        local keptPool = {}
        for _, row in ipairs(pool) do
            if row.id ~= itemID then keptPool[#keptPool + 1] = row end
        end
        local keptLane, at = {}, cursor
        for i, row in ipairs(lane) do
            if row.id ~= itemID then keptLane[#keptLane + 1] = row
            elseif i < cursor then at = at - 1 end
        end
        if self:Watch() ~= "lists" then pool, lane, cursor = keptPool, keptLane, math.max(1, at) end
    else
        list[itemID] = nil
        -- Back in the next time Snipe starts.
    end
    Moved()
end

--- The ignored items, A to Z: { { itemID, name }, ... }.
function Snipe:GetIgnored()
    local out = {}
    local db = ns.db
    for itemID, name in pairs(db and type(db.snipeIgnoredItems) == "table" and db.snipeIgnoredItems or {}) do
        out[#out + 1] = { itemID = itemID,
            name = type(name) == "string" and name or ("item " .. tostring(itemID)) }
    end
    table.sort(out, function(a, b)
        local left, right = a.name:lower(), b.name:lower()
        if left ~= right then return left < right end
        return a.itemID < b.itemID
    end)
    return out
end

--- The row's x: a readied buy for the item goes first, then the item
--- leaves the list at once and is never watched again.
function Snipe:Ignore(find)
    if not (find and find.itemID) then return false end
    if find.kind == "lists" then return false end
    local id = find.itemID
    local pending = self.pending
    if pending and pending.find and pending.find.itemID == id then self:CancelBuy() end
    local name = PlainName(id)
    self:SetIgnored(id, true, name)
    local kept = {}
    for _, other in ipairs(self.finds) do
        if other.itemID ~= id then kept[#kept + 1] = other end
    end
    self.finds = kept
    if self.dinged then self.dinged[Snipe.KeyOf(find)] = nil end
    Moved()
    local label = (Util.GetItemLabel and Util.GetItemLabel(id)) or name
    if ns.Print then
        ns.Print(L.Format("ignored %s: it no longer shows in Snipe. Restore it under Ignored in Snipe in Settings.", label))
    end
    return true
end

--- What a find or a pool row is known by: its item ID, with its random
--- suffix beside it when it has one.
function Snipe.KeyOf(row)
    local id = row.itemID or row.id
    if row.suffix then return id .. ":" .. row.suffix end
    return id
end

--- Worth of one unit, or nil when it is not watched. kind: priced, disenchant.
-- @param suffix  a random suffix, judged by its own price and never by the
--   item's, which mixes every suffix together
function Snipe:WorthOf(itemID, mode, suffix)
    mode = mode or self:Watch()
    if mode ~= "lists" and self:IsIgnored(itemID) then return nil end
    if mode == "vendor" then
        local d = ns.Disenchant
        if not (d and d.GetSellPrice) then return nil end
        if d.SellPriceUnsure then
            local okU, unsure = pcall(d.SellPriceUnsure, d, itemID)
            if not okU or unsure then return nil end
        end
        local ok, value = pcall(d.GetSellPrice, d, itemID)
        if not (ok and type(value) == "number" and value > 0) then return nil end
        return value
    end
    if mode == "disenchant" then
        local class = ItemClass(itemID)
        if class ~= 2 and class ~= 4 then return nil end
        local quality = Quality(itemID)
        if not quality or quality < 2 then return nil end
        if not (ns.Disenchant and ns.Disenchant.IsDisenchantable) then return nil end
        local ok, can = pcall(ns.Disenchant.IsDisenchantable, ns.Disenchant, itemID)
        if not (ok and can == true) then return nil end
        local okv, value = pcall(ns.Disenchant.GetValue, ns.Disenchant, itemID)
        if not (okv and type(value) == "number" and value > 0) then return nil end
        return AfterCut(value)
    end
    if not (ns.Prices and ns.Prices.GetValue) then return nil end
    -- Greys are worth their vendor price only, never a snipe. White
    -- weapons and armor neither (2026-12-08): a vendor pays more than any
    -- buyer, and one listed high made a fake deal. Below Vendor keeps
    -- them, and white materials still show.
    local quality = Quality(itemID)
    if quality == 0 then return nil end
    if quality == 1 then
        local class = ItemClass(itemID)
        if class == 2 or class == 4 then return nil end
    end
    local ok, value
    if suffix then
        -- From our own scans, or a price the player set. Never TSM's, even
        -- when preferred: it knows the item alone.
        ok, value = pcall(function()
            local own = ns.Prices:GetSuffixValue(itemID, suffix, "market")
            local mine, how = ns.Prices:GetMine(itemID, suffix)
            if own and mine and (how == "use" or own < mine) then return mine end
            return own
        end)
    else
        ok, value = pcall(ns.Prices.GetValue, ns.Prices, itemID)
    end
    if not (ok and type(value) == "number") then return nil end
    if value < self.MIN_WORTH then return nil end
    if ns.Prices.IsCredible and not ns.Prices.IsCredible(value) then return nil end
    -- A silly average (68,000g for a grey) made every listing look 100%
    -- under. One far above the cheapest listing the last scan saw is left out.
    local low = Snipe.LastLow(itemID)
    if suffix then
        -- Its cheapest may be the very deal, and the item's average follows
        -- the junk suffixes: only far above both is silly.
        local entry = ns.Prices:GetSuffixEntry(itemID, suffix)
        low = entry and entry.min
        local usual = ns.Prices:GetScanValue(itemID, "market")
        if low and usual and usual > low then low = usual end
    end
    if low and value > low * self.SILLY_OVER then return nil end
    return value
end

--- The cheapest listing the last scan saw, or nil.
function Snipe.LastLow(itemID)
    local record = ns.Prices and ns.Prices.Get and ns.Prices:Get(itemID)
    if type(record) ~= "table" then return nil end
    local low = ns.Prices.LowestListed and ns.Prices.LowestListed(record) or record.min
    if type(low) == "number" and low > 0 then return low end
end

--- Was it for sale in the last scan?
function Snipe.InLastScan(itemID, since)
    local record = ns.Prices and ns.Prices.Get and ns.Prices:Get(itemID)
    if type(record) ~= "table" or (record.quantity or 0) <= 0 then return false end
    if since and (record.seen or 0) < since then return false end
    return true
end

--- Is this price a deal against its worth?
function Snipe.IsDeal(price, worth, percent)
    if type(price) ~= "number" or type(worth) ~= "number" or worth <= 0 then return false end
    return price <= worth * (percent or 70) / 100
end

--- A deal for this way of watching: under a vendor's price, at or under
--- the most My Lists pays, or under worth times Snipe Below.
function Snipe.IsDealFor(price, worth, kind, percent)
    if kind == "lists" then
        return type(price) == "number" and type(worth) == "number" and price > 0 and price <= worth
    end
    if kind == "vendor" then
        return type(price) == "number" and type(worth) == "number" and price > 0 and price < worth
    end
    return Snipe.IsDeal(price, worth, percent)
end

--- What one unit makes over its price (a vendor find's profit).
function Snipe.Profit(find)
    return math.max(0, (find.worth or 0) - (find.price or 0))
end

--- Best first: biggest profit for vendor finds, else the most under worth.
function Snipe.Better(a, b)
    local x, y
    if a.kind == "vendor" and b.kind == "vendor" then
        x, y = Snipe.Profit(a), Snipe.Profit(b)
    else
        x, y = a.deal or 0, b.deal or 0
    end
    if x ~= y then return x > y end
    if a.itemID ~= b.itemID then return (a.itemID or 0) < (b.itemID or 0) end
    return (a.suffix or 0) < (b.suffix or 0)
end

--- Percent under worth, for sorting and showing.
function Snipe.Deal(price, worth)
    if not worth or worth <= 0 then return 0 end
    return math.floor((1 - price / worth) * 100 + 0.5)
end

--------------------------------------------------------------------------
-- The pool: what a session looks at, laid out a slice a frame
--------------------------------------------------------------------------

--- My Lists' pool: every item still wanted that has a limit. Small, so it
--- is laid out at once.
function Snipe:BuildListPool()
    local items, order = Snipe.ListItems(self:ListChoice())
    local out, onLists, lastScan = {}, #order > 0, ns.Prices and ns.Prices.GetLastScan and ns.Prices:GetLastScan()
    local since = lastScan and (lastScan - self.SCAN_SLACK) or nil
    for _, id in ipairs(order) do
        local entry = items[id]
        if Snipe.Need(entry.want, id) > 0 then
            local limit = self:LimitFor(entry)
            if limit then
                -- Every list item is wanted: each comes up every pass.
                out[#out + 1] = { id = id, worth = limit, want = entry.want, listed = Snipe.InLastScan(id, since), hot = true }
            end
        end
    end
    return Snipe.OrderPool(out), onLists
end

--- Add an item's random suffixes to the pool: those the last scan saw at or
--- near a deal, so a pass is not made long by every suffix ever seen.
function Snipe:PoolSuffixes(itemID, mode, since, pct)
    local record = since and ns.Prices.EachSuffixPrice and ns.Prices.Get and ns.Prices:Get(itemID)
    if type(record) ~= "table" or not record.suffixes then return end
    for suffix, seen, low, rival, quantity in ns.Prices.EachSuffixPrice(record) do
        if (tonumber(seen) or 0) >= since then
            -- Cheaper than the rival's: a lone low one, or the player's own.
            -- With some of the item theirs, only the rival's is sure.
            local price = (tonumber(quantity) or 0) > 0 and (record.ownMin and rival or not record.ownMin and low) or nil
            local worth = price and self:WorthOf(itemID, mode, suffix)
            if worth and price <= Snipe.DealLine(worth, mode, pct) * self.HOT_NEAR then
                pool[#pool + 1] = { id = itemID, suffix = suffix, worth = worth, listed = true, hot = true,
                    scan = { price = price, qty = tonumber(quantity) or 1 } }
            end
        end
    end
end

function Snipe:BuildPool(done)
    local mine = session
    local mode = self:Watch()
    if mode == "lists" then
        local onLists
        pool, onLists = self:BuildListPool()
        cursor, building = 1, false
        self.poolVersion = Lists() and Lists().version
        self.emptyWhy = (#pool == 0) and (onLists and L["Got all you need"] or L["Put items on a list first."]) or nil
        return done()
    end
    self.emptyWhy = nil
    local ids = {}
    local table_ = ns.Prices and ns.Prices.GetTable and ns.Prices:GetTable() or {}
    for id in pairs(table_) do
        if type(id) == "number" then ids[#ids + 1] = id end
    end
    -- In any order: OrderPool puts what is kept in one order at the end.
    pool, cursor, building = {}, 1, true
    if mode == "disenchant" and not CanBreak() then
        building = false
        self.emptyWhy = L["You need an enchanter for this. Learn Enchanting, or name yours in Settings."]
        return done()
    end
    local lastScan = ns.Prices and ns.Prices.GetLastScan and ns.Prices:GetLastScan()
    local since = lastScan and (lastScan - self.SCAN_SLACK) or nil
    local at = 1
    local pct = self:Percent()
    -- A big pool took long to put in order, and the scan's finds are laid
    -- out and drawn next: that waits for the next frame.
    local function Finish()
        if #pool <= self.SLICE then
            building = false
            return done()
        end
        After(0, function()
            if mine ~= session or not self.running then return end
            building = false
            done()
        end)
    end
    local function Step()
        if mine ~= session or not self.running then return end
        local last = math.min(#ids, at + self.SLICE - 1)
        local reads = 0
        for i = at, last do
            -- Gear nobody has read yet: read it now when the client holds
            -- it, a few a frame.
            if mode == "disenchant" and ReadGear(ids[i]) then reads = reads + 1 end
            local worth = self:WorthOf(ids[i], mode)
            if worth then
                local listed = Snipe.InLastScan(ids[i], since)
                pool[#pool + 1] = { id = ids[i], worth = worth, listed = listed,
                    -- With no scan to go by, every item comes up every pass.
                    hot = not since or (listed and Snipe.IsHot(ids[i], worth, mode, pct)) or false }
            end
            self:PoolSuffixes(ids[i], mode, since, pct)
            if reads >= self.READS_A_FRAME then last = i; break end
        end
        at = last + 1
        if at > #ids then
            Snipe.OrderPool(pool)
            if #pool == 0 and #ids > 0 and mode == "disenchant" then
                self.emptyWhy = L["No gear worth disenchanting in your last scan."]
            end
            return Finish()
        end
        After(0, Step)
    end
    Step()
end

--- What was for sale in the last scan first, most valuable first.
function Snipe.OrderPool(list)
    -- The two kinds sorted apart: fewer rows each, less to compare.
    local listed, rest = {}, {}
    for _, row in ipairs(list) do
        if row.listed then listed[#listed + 1] = row else rest[#rest + 1] = row end
    end
    local function Dearer(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        if a.id ~= b.id then return a.id < b.id end
        return (a.suffix or 0) < (b.suffix or 0)
    end
    table.sort(listed, Dearer)
    table.sort(rest, Dearer)
    local count = #listed
    for i = 1, count do list[i] = listed[i] end
    for i = 1, #rest do list[count + i] = rest[i] end
    return list
end

--- The cheapest listing anyone else had up in the last scan, a lone low
--- one included (a snipe is just that), or nil.
function Snipe.ScanPrice(record)
    if type(record) ~= "table" or (tonumber(record.quantity) or 0) <= 0 then return nil end
    local price = record.rivalMin
    local lone = tonumber(record.ignoredLow)
    if lone and lone > 0 and (not price or lone < price) then price = lone end
    if not price and not record.ownMin then price = record.min end
    price = tonumber(price)
    if price and price > 0 then return price end
end

--- The most a deal costs, for this way of watching.
function Snipe.DealLine(worth, kind, pct)
    if kind == "lists" or kind == "vendor" then return worth end
    return worth * (pct or 70) / 100
end

--- Did the last scan see random suffixes of this item? Its cheapest is then
--- one of theirs, and no deal of the item's own.
function Snipe.GoesBySuffix(record, since)
    if not (record.suffixes and ns.Prices.EachSuffixPrice) then return false end
    for _, seen, _, _, quantity in ns.Prices.EachSuffixPrice(record) do
        if (tonumber(seen) or 0) >= since and (tonumber(quantity) or 0) > 0 then return true end
    end
    return false
end

--- A likely deal: the last scan's cheapest came near the deal line, or
--- many were listed. It comes up every pass.
function Snipe.IsHot(itemID, worth, kind, pct)
    local record = ns.Prices and ns.Prices.Get and ns.Prices:Get(itemID)
    if type(record) ~= "table" then return false end
    if (tonumber(record.quantity) or 0) >= Snipe.LISTED_A_LOT then return true end
    local low = Snipe.ScanPrice(record)
    if not (low and type(worth) == "number" and worth > 0) then return false end
    return low <= Snipe.DealLine(worth, kind, pct) * Snipe.HOT_NEAR
end

--- Lay out the next pass: the last scan's finds first, then the likely
--- deals, then this pass's share of the rest, each in the pool's order.
function Snipe:NewPass(first)
    passNo = passNo + 1
    local front, hot, cold = {}, {}, {}
    local every = math.max(1, math.floor(self.COLD_EVERY or 1))
    local scanned = first and self.scanFirst or nil
    for i, row in ipairs(pool) do
        if scanned and scanned[Snipe.KeyOf(row)] then
            front[#front + 1] = row
        elseif row.hot then
            hot[#hot + 1] = row
        elseif i % every == passNo % every then
            cold[#cold + 1] = row
        end
    end
    lane = front
    for _, row in ipairs(hot) do lane[#lane + 1] = row end
    for _, row in ipairs(cold) do lane[#lane + 1] = row end
    cursor = 1
    self.pass = { total = #lane, checked = 0, started = Now() }
end

--- A pass ran to its end: keep how long each item took, for the next guess.
function Snipe:NotePace()
    local pass = self.pass
    if not (pass and pass.total and pass.total > 0) then return end
    local each = (Now() - pass.started) / pass.total
    if each <= 0 then return end
    local db = ns.db
    local old = db and tonumber(db.snipePace)
    local pace = old and (old * (1 - self.PACE_WEIGHT) + each * self.PACE_WEIGHT) or each
    self.pace = pace
    if db then db.snipePace = pace end
end

--- How far this pass is: items checked, items in it, and about how many
--- seconds a whole pass takes (nil until it can be told).
function Snipe:Progress()
    local pass = self.pass
    if not (self.running and pass) then return nil end
    local pace = self.pace or (ns.db and tonumber(ns.db.snipePace))
    if not pace and pass.checked >= self.PACE_LEAST then
        pace = (Now() - pass.started) / pass.checked
    end
    local seconds = pace and pace * pass.total or nil
    return math.min(pass.checked, pass.total), pass.total, seconds
end

--- Deals the last full scan already saw, put on the list at Start before
--- any search. Each is marked fromScan until a live search sees it, and
--- its item is searched first.
function Snipe:FindsFromScan()
    self.scanFirst = {}
    local lastScan = ns.Prices and ns.Prices.GetLastScan and ns.Prices:GetLastScan()
    if not (lastScan and ns.Prices.Get) then return end
    local since = lastScan - self.SCAN_SLACK
    local kind, pct = self:Watch(), self:Percent()
    local fresh = false
    for _, row in ipairs(pool) do
        local price, qty
        if row.scan then
            price, qty = row.scan.price, row.scan.qty
        else
            local record = ns.Prices:Get(row.id)
            if type(record) == "table" and (tonumber(record.seen) or 0) >= since then
                price, qty = Snipe.ScanPrice(record), tonumber(record.quantity) or 1
                -- Asked last, for the few that look like deals.
                if price and Snipe.IsDealFor(price, row.worth, kind, pct) and Snipe.GoesBySuffix(record, since) then
                    price = nil
                end
            end
        end
        if price then
            local key = Snipe.KeyOf(row)
            if not (ns.Prices.IsCredible and not ns.Prices.IsCredible(price))
                and Snipe.IsDealFor(price, row.worth, kind, pct) and Snipe.Fits(price, self:Left())
                and not self:WasGone(key, price) then
                self.finds[#self.finds + 1] = {
                    itemID = row.id, suffix = row.suffix, price = price, qty = qty, worth = row.worth,
                    deal = Snipe.Deal(price, row.worth), kind = kind, want = row.want, fromScan = true,
                }
                self.scanFirst[key] = true
                if self.dinged then self.dinged[key] = price end
                fresh = true
            end
        end
    end
    if not fresh then return end
    self:FitCap()
    table.sort(self.finds, Snipe.Better)
    self:Chime()
    Moved()
end

--------------------------------------------------------------------------
-- Start and Stop
--------------------------------------------------------------------------

local function AuctionOpen()
    if AuctionHouseFrame and AuctionHouseFrame.IsShown then
        local ok, shown = pcall(AuctionHouseFrame.IsShown, AuctionHouseFrame)
        return ok and shown and true or false
    end
    return true
end

function Snipe:Start()
    if self.running then return end
    if self:Cap() <= 0 then
        Say(L["Set a Spending Cap first."])
        return
    end
    if not AuctionOpen() then return end
    session = session + 1
    self.running, self.spent, self.finds = true, 0, {}
    self.dinged, self.gone = {}, {}
    self.pending, self.armed, waiting = nil, nil, nil
    self.pass, self.scanFirst, lane, passNo = nil, nil, {}, 0
    Moved()
    self:BuildPool(function()
        Snipe:FindsFromScan()
        Snipe:NewPass(true)
        Snipe:Next()
    end)
end

--- Stop searching. The finds stay on the list (they can still be bought)
--- unless `clear` is set: the cap was reached or the auction house closed.
function Snipe:Stop(reason, clear)
    if clear then
        if self.pending then self:CancelBuy() end
        self.finds = {}
    end
    if not self.running then
        if clear then Moved() end
        return
    end
    session = session + 1
    self.running = false
    self.armed, waiting = nil, nil
    pool, building, lane, self.pass = {}, false, {}, nil
    if ns.AHQueue and ns.AHQueue.Cancel then pcall(ns.AHQueue.Cancel, ns.AHQueue, "snipe") end
    if reason then Say(reason) end
    Moved()
end

--- Watch or List changed while running: the pool's worths were worked out
--- for the old choice, so start over with the new one. The spent total
--- carries on, so the cap still counts what was already bought.
function Snipe:Restart()
    if not self.running then return end
    local spent = self.spent
    if self.pending then self:CancelBuy() end
    self:Stop(nil, true)
    self:Start()
    if self.running then self.spent = spent; Moved() end
end

function Snipe:CapReached()
    self:Stop(L["You've reached your Spending Cap. Snipe stopped."], true)
end

--- The auction house closed: nothing left can be bought.
function Snipe:Closed()
    self:Stop(nil, true)
end

--------------------------------------------------------------------------
-- Searching, one small batch at a time
--------------------------------------------------------------------------

--- Do the requests sent just now leave fewer than `room` of the budget?
local function Crowds(room)
    local q = ns.AHQueue
    if not (q and q.RecentSendCount) then return false end
    local ok, count = pcall(q.RecentSendCount, q)
    if not (ok and type(count) == "number") then return false end
    return count >= (q.BUDGET_MAX or 8) - room
end

--- Has Snipe used so much of the auction house's budget that the player's
--- own click would have to wait?
function Snipe.CrowdsPlayer() return Crowds(Snipe.HEADROOM) end

--- Is the top find's price check still getting too little room? It may
--- use the requests searching leaves alone, all but BUY_ROOM.
function Snipe.CrowdsBuy() return Crowds(Snipe.BUY_ROOM) end

--- A deal readied in the background, waiting for the player's click.
function Snipe:WaitingReady()
    local p = self.pending
    if p == nil then return false end
    -- A run-out price waits for a click and holds nothing up.
    if p.phase == "expired" then return true end
    return p.auto == true and (p.phase == "quoted" or p.phase == "planned")
end

--- Is there a top find whose price is not ready yet? Searching holds
--- while there is, so the click on it pays at once.
function Snipe:WantsReady()
    if self.noReady or self.pending or not (self.running or self.viewShown) then return false end
    local top = self:Top()
    if not top then return false end
    return not (top.retryAt and Now() < top.retryAt)
end

local function Busy()
    if Snipe.pending and not Snipe:WaitingReady() then return true end
    if Snipe:WantsReady() then return true end
    if Snipe.CrowdsPlayer() then return true end
    if ns.AHQueue and ns.AHQueue.PlayerIsSelling then
        local ok, selling = pcall(ns.AHQueue.PlayerIsSelling, ns.AHQueue)
        if ok and selling then return true end
    end
    return false
end

--- The auction house's key for an item, or for one random suffix of it.
function Snipe.AuctionKey(itemID, suffix)
    local key = C_AuctionHouse.MakeItemKey(itemID)
    if not (key and suffix) then return key end
    return C_AuctionHouse.MakeItemKey(itemID, key.itemLevel, suffix, key.battlePetSpeciesID)
end

--- A suffix's key with the item's level in it, when the made key leaves the
--- level out. The game's own rows may carry one, so both are asked for.
local function LevelKey(itemID, suffix)
    if not (suffix and C_Item and C_Item.GetDetailedItemLevelInfo) then return nil end
    local ok, key = pcall(function()
        local made = Snipe.AuctionKey(itemID, suffix)
        local level = C_Item.GetDetailedItemLevelInfo(itemID)
        if type(level) ~= "number" or level <= 0 or level == made.itemLevel then return nil end
        return C_AuctionHouse.MakeItemKey(itemID, level, suffix, made.battlePetSpeciesID)
    end)
    return ok and key or nil
end

--- Put a pool row's keys on the end of `keys`.
local function AddKeys(keys, row)
    local key = Snipe.AuctionKey(row.id, row.suffix)
    if not key then return false end
    keys[#keys + 1] = key
    keys[#keys + 1] = LevelKey(row.id, row.suffix)
    return true
end

function Snipe:Next()
    if not self.running or waiting or building then return end
    if #pool == 0 then
        -- Nothing to watch: say so once and stop.
        self:Stop(self.emptyWhy or L["Nothing to snipe yet. Scan the auction house first."])
        return
    end
    if cursor > #lane then
        if self.pass and self.pass.total > 0 and cursor > 1 then self:NotePace() end
        self:NewPass(false)
        if #lane == 0 then
            -- Nothing due this pass: the next one has its share.
            return After(self.REST, function() Snipe:Next() end)
        end
    end
    if Busy() then
        if self:WantsReady() then self:ReadySoon() end
        After(self.REST * 2, function() Snipe:Next() end)
        return
    end
    if not (Util.HasFunction("C_AuctionHouse.MakeItemKey") and ns.AHQueue and ns.AHQueue.Request) then return end

    if self:Watch() == "lists" then
        -- A list changed while running: lay the pool out again.
        if Lists() and Lists().version ~= self.poolVersion then
            pool = self:BuildListPool()
            self.poolVersion = Lists().version
            self:NewPass(false)
        end
        if not self:DropMet() then return end
    end

    local batch, keys, wants, ids = {}, {}, {}, {}
    local size, count = self:BatchSize(), 0
    while cursor <= #lane and #keys < size do
        local row = lane[cursor]
        cursor = cursor + 1
        local ok, added = false, false
        if not self:Hides(row.id) then ok, added = pcall(AddKeys, keys, row) end
        if ok and added then
            count = count + 1
            batch[Snipe.KeyOf(row)] = row.worth
            wants[Snipe.KeyOf(row)] = row.want
            ids[row.id] = true
        end
    end
    if #keys == 0 then return After(self.REST, function() Snipe:Next() end) end

    local mine = { batch = batch, ids = ids, wants = wants, at = Now(), count = count }
    waiting = mine
    local mineSession = session
    ns.AHQueue:Request({
        name = "snipe",
        key = "snipe",
        priority = ns.AHQueue.PRIORITY and ns.AHQueue.PRIORITY.scan or 90,
        expires = self.REPLY_WAIT,
        send = function()
            if mineSession ~= session or not Snipe.running then return false end
            local ok = pcall(C_AuctionHouse.SearchForItemKeys, keys, {})
            if ok then mine.sent = Now() end
            return ok
        end,
        onGiveUp = function()
            if waiting == mine then
                waiting = nil
                -- Put aside for the player's click: not the game's fault.
                if not Snipe.yielding then Snipe:Shrink() end
                Snipe:Later()
            end
        end,
    })
    After(self.REPLY_WAIT + 3, function()
        if waiting == mine then waiting = nil; Snipe:Shrink(); Snipe:Later() end
    end)
end

--- How many items the next search asks about.
function Snipe:BatchSize()
    local size = tonumber(self.batch) or self.BATCH_MOST
    return math.max(self.BATCH, math.min(self.BATCH_MOST, math.floor(size)))
end

--- A search went unanswered or came back short: ask about fewer next time.
function Snipe:Shrink()
    self.batch = math.max(self.BATCH, math.floor(self:BatchSize() / 2))
end

--- A search came back whole: ask about a few more next time.
function Snipe:Grow()
    self.batch = math.min(self.BATCH_MOST, self:BatchSize() + self.BATCH_STEP)
end

--- Did the game send every row of the last search? A client without the
--- call is taken at its word.
local function FullResults()
    if not Util.HasFunction("C_AuctionHouse.HasFullBrowseResults") then return true end
    local ok, full = pcall(C_AuctionHouse.HasFullBrowseResults)
    if not ok then return true end
    return full ~= false
end

--- My Lists: take out what the player has enough of now, from the pool
--- and the finds. Stops, saying so, once nothing is left.
-- @return false when it stopped
function Snipe:DropMet()
    local kept = {}
    for _, row in ipairs(pool) do
        if Snipe.Need(row.want, row.id) > 0 then kept[#kept + 1] = row end
    end
    if #kept ~= #pool then
        pool = kept
        -- Out of this pass too, or the next search still asks for them.
        local left, at, unasked = {}, cursor, 0
        for i, row in ipairs(lane) do
            if Snipe.Need(row.want, row.id) > 0 then
                left[#left + 1] = row
            elseif i < cursor then
                at = at - 1
            else
                unasked = unasked + 1
            end
        end
        lane, cursor = left, at
        if self.pass then self.pass.total = math.max(0, self.pass.total - unasked) end
    end
    local finds, dropped = {}, false
    for _, find in ipairs(self.finds) do
        if find.kind ~= "lists" or Snipe.Need(find.want, find.itemID) > 0 or find == (self.pending and self.pending.find) then
            finds[#finds + 1] = find
        else
            dropped = true
        end
    end
    if dropped then self.finds = finds; Moved() end
    if #pool == 0 then
        self:Stop(L["Got all you need"])
        return false
    end
    return true
end

function Snipe:Later()
    local mineSession = session
    -- Slower while a ready deal waits, so its quote and the player's click
    -- get the auction house first.
    local rest = self:WaitingReady() and self.REST * 3 or self.REST
    After(rest, function()
        if mineSession == session then Snipe:Next() end
    end)
end

--- Are these rows our own search's? A search the player made (or another
--- addon made) lists items outside our batch; those rows are left alone, so
--- a find is never dropped and found again because of them.
-- @param ids  the item IDs our search asked for, as keys
function Snipe.OwnResults(rows, ids)
    if type(ids) ~= "table" then return false end
    for _, row in ipairs(rows) do
        local id = row.itemKey and row.itemKey.itemID
        if not (id and ids[id]) then return false end
    end
    return true
end

--- The scanner's browse hook: the rows of our search are ready.
function Snipe:OnBrowseResults()
    local mine = waiting
    if not (self.running and mine and mine.sent) then return end
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
    local ok, rows = pcall(C_AuctionHouse.GetBrowseResults)
    if not (ok and type(rows) == "table") then return end
    if not Snipe.OwnResults(rows, mine.ids) then return end

    -- Only part of the answer is in: the rest comes with
    -- AUCTION_HOUSE_BROWSE_RESULTS_ADDED, which calls this again and reads
    -- every row so far. Wait a moment for it rather than close the search.
    local full = FullResults()
    if not full and not mine.partDone then
        if not mine.partTimer then
            mine.partTimer = true
            After(self.PART_WAIT, function()
                if waiting == mine then
                    mine.partDone = true
                    Snipe:OnBrowseResults()
                end
            end)
        end
        return
    end

    local cheapest = {}
    for _, row in ipairs(rows) do
        local key = row.itemKey
        local id = key and key.itemID
        local suffix = key and tonumber(key.itemSuffix) or 0
        if suffix == 0 then suffix = nil end
        local known = id and Snipe.KeyOf({ id = id, suffix = suffix })
        if id and mine.batch[known] and not self:Hides(id) then
            local price = ns.Posting and ns.Posting.RivalFromRow
                and ns.Posting.RivalFromRow(id, row.minPrice, row.containsOwnerItem)
                or row.minPrice
            if type(price) == "number" and price > 0
                and not (ns.Prices and ns.Prices.IsCredible and not ns.Prices.IsCredible(price)) then
                local have = cheapest[known]
                if not have or price < have.price then
                    cheapest[known] = { itemID = id, suffix = suffix, itemKey = suffix and key or nil,
                        price = price, qty = row.totalQuantity or 1 }
                end
            end
        end
    end

    waiting = nil
    -- Still only part of the rows after the wait: a find the page left out
    -- may still be there, so it stays. Only a search with no answer at all
    -- asks about fewer next time (onGiveUp, REPLY_WAIT).
    if full then self:Grow() end
    if self.pass then self.pass.checked = self.pass.checked + (mine.count or 0) end
    local pct = self:Percent()
    local kind = self:Watch()
    -- A find still for sale stays the same find (its readied price, its
    -- wait and its place are kept), and the list is drawn again only when
    -- something on it changed.
    local byItem = {}
    for _, find in ipairs(self.finds) do byItem[Snipe.KeyOf(find)] = find end
    local kept, fresh, changed = {}, false, false
    for _, find in ipairs(self.finds) do
        local known = Snipe.KeyOf(find)
        if not mine.batch[known] or (not full and not cheapest[known]) then
            kept[#kept + 1] = find
        end
    end
    for known, hit in pairs(cheapest) do
        local worth = mine.batch[known]
        if Snipe.IsDealFor(hit.price, worth, kind, pct) and Snipe.Fits(hit.price, self:Left())
            and not self:WasGone(known, hit.price)
            -- Got enough while the search was out: no find any more.
            and (kind ~= "lists" or Snipe.Need(mine.wants and mine.wants[known], hit.itemID) > 0
                or (self.pending and self.pending.find and self.pending.find == byItem[known])) then
            local find = byItem[known]
            local want = mine.wants and mine.wants[known] or nil
            if find and find.kind == kind then
                -- A live search saw it: no longer only from the last scan.
                if find.fromScan then find.fromScan = nil; changed = true end
                if find.price ~= hit.price then
                    find.price, find.deal, find.retryAt = hit.price, Snipe.Deal(hit.price, worth), nil
                    changed = true
                    self:PriceMoved(find)
                end
                if find.qty ~= hit.qty or find.worth ~= worth or find.want ~= want then
                    find.qty, find.worth, find.want = hit.qty, worth, want
                    find.deal = Snipe.Deal(find.price, worth)
                    changed = true
                end
            else
                find = {
                    itemID = hit.itemID, suffix = hit.suffix, price = hit.price, qty = hit.qty, worth = worth,
                    deal = Snipe.Deal(hit.price, worth), kind = kind, want = want,
                }
                changed = true
            end
            -- Its real key is known now, so it can be readied.
            if hit.itemKey and not find.itemKey then find.retryAt = nil end
            find.itemKey = hit.itemKey
            kept[#kept + 1] = find
            -- One ding a new item, and again only when it gets cheaper.
            local rang = self.dinged and self.dinged[known]
            if not rang or hit.price < rang then
                fresh = true
                if self.dinged then self.dinged[known] = hit.price end
            end
        end
    end
    if #kept ~= #self.finds then changed = true end
    self.finds = kept
    if self:FitCap() then changed = true end
    table.sort(self.finds, Snipe.Better)
    if fresh then self:Chime() end
    if changed then Moved() end
    self:Later()
end

--- A find's listings held nothing to buy: remember the price its row
--- showed, so the same row does not bring it straight back. A row can
--- show a bid with no buyout, or one the game has not caught up on, and
--- the find then left and came back with every search.
function Snipe:NoteGone(find)
    if not (find and find.itemID and find.price) then return end
    self.gone = self.gone or {}
    self.gone[Snipe.KeyOf(find)] = { price = find.price, at = Now() }
end

--- Was this item let go at this very price a short while ago? Another
--- price is another listing, and after GONE_FOR it is looked at again.
-- @param key  the find's Snipe.KeyOf
function Snipe:WasGone(key, price)
    local gone = self.gone and self.gone[key]
    if not gone then return false end
    if gone.price ~= price or Now() - gone.at >= self.GONE_FOR then
        self.gone[key] = nil
        return false
    end
    return true
end

--- A readied find's row shows another price: read its price again in
--- place rather than wait for it to get old. One being confirmed waits.
function Snipe:PriceMoved(find)
    local pending = self.pending
    if not (pending and pending.find == find and pending.auto and pending.phase == "quoted") then return end
    if self.armed == pending or pending.refreshing then return end
    self:Refresh(pending)
end

function Snipe:Chime()
    if Get("snipeSound", true) ~= true then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if PlaySoundFile then pcall(ns.PlaySoundFile or PlaySoundFile, self.SOUND, "Master") end
end

--------------------------------------------------------------------------
-- Buying: one listing a click
--------------------------------------------------------------------------

--- Take a buy's find off the list.
local function Drop(pending)
    local key = Snipe.KeyOf(pending.find or pending)
    local kept = {}
    for _, find in ipairs(Snipe.finds) do
        if Snipe.KeyOf(find) ~= key then kept[#kept + 1] = find end
    end
    Snipe.finds = kept
end

--- Say it only when the player clicked: a deal readied in the background
--- fails quietly and the next one is readied.
local function Tell(pending, text)
    if not (pending and pending.auto) then Say(text) end
end

--- The find the player sees at the top: the view's order when it has one
--- (it holds still under the mouse), else the best find.
function Snipe:Top()
    if self.topFn then
        local ok, top = pcall(self.topFn)
        if ok and top then
            for _, find in ipairs(self.finds) do
                if find == top then return find end
            end
        end
    end
    return self.finds[1]
end

--- Ready the top find in the background: read its listings and ask the
--- game for the price, so one click (or key, or wheel) buys it. Nothing is
--- ever bought here; Pay is only called from the player's click.
function Snipe:ReadySoon()
    if self.readyQueued then return end
    self.readyQueued = true
    After(0.2, function()
        Snipe.readyQueued = nil
        Snipe:Ready()
    end)
end

function Snipe:Ready()
    if self.noReady or not (self.running or self.viewShown) then return end
    if not AuctionOpen() then return end
    local top, pending = self:Top(), self.pending
    if pending then
        -- A new top: let the old readied deal go and ready the new one.
        if pending.auto and pending.find ~= top and pending.phase ~= "buying" and self.armed ~= pending then
            self:CancelBuy()
        end
        return
    end
    if not top then return end
    if top.retryAt and Now() < top.retryAt then
        After(top.retryAt - Now() + 0.1, function() Snipe:ReadySoon() end)
        return
    end
    if self.CrowdsBuy() then
        After(self.REST, function() Snipe:ReadySoon() end)
        return
    end
    self:Buy(top, true)
    -- A check that could not even start must not hold searching for good.
    if not self.pending and not (top.retryAt and Now() < top.retryAt) then
        top.retryAt = Now() + self.READY_KEEP
    end
end

--- Seconds a stack's price still holds, or nil when the game won't say.
function Snipe:QuoteLeft()
    local p = self.pending
    if not (p and p.phase == "quoted" and not p.item) then return nil end
    if not (Util.HasFunction and Util.HasFunction("C_AuctionHouse.GetQuoteDurationRemaining")) then return nil end
    local ok, left = pcall(C_AuctionHouse.GetQuoteDurationRemaining)
    if ok and type(left) == "number" then
        if not p.quoteFor or left > p.quoteFor then p.quoteFor = left end
        return math.max(0, left)
    end
    return nil
end

--- Can a stack's price be asked for outside the player's click? Forever
--- answers only inside one.
function Snipe:AsksOnTimer()
    return self.ASK_OUTSIDE_CLICK == true and not self.noAutoStack
end

--- Keep a readied quote fresh: ask again just before it runs out, and
--- never keep one past READY_KEEP. A big buy the player is confirming waits.
--- Where the game prices a stack only inside a click, nothing is asked on
--- a timer: the price is marked run out, and the next click asks again.
function Snipe:KeepFresh(pending)
    local wait = self.READY_KEEP
    local stack = not pending.item
    local onTimer = not stack or self:AsksOnTimer()
    if stack then
        local left = self:QuoteLeft()
        if left and left > 0 then
            wait = onTimer and math.max(1, math.min(wait, left - self.REQUOTE_BEFORE)) or left
        end
    end
    After(wait, function()
        if Snipe.pending ~= pending or pending.phase ~= "quoted" then return end
        if not onTimer then
            local left = Snipe:QuoteLeft()
            if left and left > 0.5 then return Snipe:KeepFresh(pending) end
            return Snipe:Expire(pending)
        end
        if Snipe.armed == pending then
            After(Snipe.CONFIRM_FOR, function() Snipe:KeepFresh(pending) end)
            return
        end
        Snipe:Refresh(pending)
    end)
end

--- A stack's price ran out before the click. The buy stays; the button
--- says so, and the next click asks again from inside the click.
function Snipe:Expire(pending)
    if self.pending ~= pending or pending.phase ~= "quoted" then return end
    pending.phase, pending.refreshing, pending.quoteFor = "expired", nil, nil
    if self.armed == pending then self.armed = nil end
    Moved()
end

--- A readied price got old: ask again in place, so the deal stays ready
--- for the click and is never let go just for its age.
local PriceSort   -- set further down

function Snipe:Refresh(pending)
    if self.pending ~= pending or pending.phase ~= "quoted" then return end
    local token = {}
    pending.refreshing = token
    local function Mine()
        return Snipe.pending == pending and pending.phase == "quoted" and pending.refreshing == token
    end
    if not pending.item then
        -- A stack: ask the game for the same units again. Until it answers
        -- the old price can't be paid, so the buttons wait.
        local ok = Util.HasFunction("C_AuctionHouse.StartCommoditiesPurchase")
            and pcall(C_AuctionHouse.StartCommoditiesPurchase, pending.itemID, pending.count)
        if not ok then return self:CancelBuy() end
        Moved()
        After(self.QUOTE_WAIT, function() if Mine() then Snipe:CancelBuy() end end)
        return
    end
    -- One listing: read the listings again. The old listing can still be
    -- paid for meanwhile.
    local function Later()
        if not Mine() then return end
        pending.refreshing = nil
        Snipe:KeepFresh(pending)
    end
    local q = ns.AHQueue
    if not (q and q.Request and Util.HasFunction("C_AuctionHouse.SendSearchQuery")) then return Later() end
    q:Request({
        name = "snipe buy",
        key = "snipe-buy",
        priority = q.PRIORITY and q.PRIORITY.urgent or 10,
        expires = self.QUOTE_WAIT,
        send = function()
            if not Mine() then return false end
            local sent = pcall(C_AuctionHouse.SendSearchQuery, pending.key, PriceSort(), true)
            if sent then pending.sent = Now() end
            return sent
        end,
        onGiveUp = Later,
    })
    After(self.QUOTE_WAIT + 3, Later)
end

--- Is a readied stack's price being asked for again? It can't be paid
--- until the answer is in.
function Snipe:Repricing()
    local p = self.pending
    return p ~= nil and p.phase == "quoted" and p.refreshing ~= nil and not p.item
end

--- The link of one auction of a find with a random suffix, its stats in it:
--- the readied listing's, else one the game gives for its key. Nil for a
--- plain item, and when the game has none.
function Snipe.LinkOf(find)
    if not (find and find.suffix) then return nil end
    local link = find.link
    if not link and Util.HasFunction("C_AuctionHouse.GetItemKeySampleLink") then
        local ok, given = pcall(function()
            local key = find.itemKey or Snipe.AuctionKey(find.itemID, find.suffix)
            local sample = C_AuctionHouse.GetItemKeySampleLink(key)
            return sample:find("item:", 1, true) and sample
        end)
        link = ok and given or nil
    end
    -- So the card's own price lines are this suffix's.
    if link and ns.Prices and ns.Prices.LearnSuffix then ns.Prices:LearnSuffix(link, find.suffix) end
    return link
end

--- Is this item sold in stacks? True, false, or nil when nobody can say
--- yet. Forever's GetItemCommodityStatus takes an item in the bags, never
--- an item ID (asked with an ID it raises), so an ID alone used to read as
--- "sold one at a time" for every material, and a material's listings were
--- then waited for on the wrong event. The scanner's memory is asked first;
--- what is still unknown is settled by the event that answers (Crossed).
local function IsStack(itemID)
    local scanner = ns.Scanner
    if scanner and scanner.GetCommodityStatus then
        local ok, known = pcall(scanner.GetCommodityStatus, scanner, itemID)
        if ok and type(known) == "boolean" then return known end
    end
    if not Util.HasFunction("C_AuctionHouse.GetItemCommodityStatus") then return nil end
    local ok, status = pcall(function()
        local value = C_AuctionHouse.GetItemCommodityStatus(itemID)
        if type(value) == "number" then return value end
        local enum = rawget(_G, "Enum") and Enum.ItemCommodityStatus
        if enum and value == enum.Item then return 1 end
        if enum and value == enum.Commodity then return 2 end
        return nil
    end)
    -- 1 is an item sold one at a time, 2 a stack; 0 is "not known yet".
    if not ok then return nil end
    if status == 1 then return false end
    if status == 2 then return true end
    return nil
end

--- Keep what a search's answer showed about an item, for the next buy.
local function Learn(itemID, stack)
    local scanner = ns.Scanner
    if scanner and scanner.LearnCommodity then pcall(scanner.LearnCommodity, scanner, itemID, stack) end
end

--- Units to ask for: the listing, the cap and the most-at-once allow.
function Snipe:UnitsFor(find)
    local units = math.min(find.qty or 1, self:MostFor(find))
    if find.price > 0 then units = math.min(units, math.floor(self:Left() / find.price)) end
    return math.max(0, units)
end

local PRICE_SORT

function PriceSort()
    if PRICE_SORT then return PRICE_SORT end
    local enum = rawget(_G, "Enum") and Enum.AuctionHouseSortOrder
    PRICE_SORT = { { sortOrder = enum and enum.Price or 0, reverseSort = false } }
    return PRICE_SORT
end

--- Let a queued snipe search wait for the player's click. Not silent, so it
--- picks up again on its own.
local function Yield()
    local q = ns.AHQueue
    if not (q and q.Cancel) then return end
    Snipe.yielding = true
    pcall(q.Cancel, q, "snipe")
    Snipe.yielding = false
end

local function Intend(find)
    if find.kind == "disenchant" and ns.DisenchantBuys and ns.DisenchantBuys.Intend then
        pcall(ns.DisenchantBuys.Intend, ns.DisenchantBuys, find.itemID, "snipe")
    end
end

--- Get a find ready to buy. `auto` is a background ready: it is quiet, it
--- never stops the session, and the player's click still does the buying.
function Snipe:Buy(find, auto)
    if not find or self.pending then return end
    if not AuctionOpen() then return end
    -- A suffix from the last scan waits for the search to bring its row:
    -- asked by a made key, one still up could read as gone.
    if auto and find.suffix and not find.itemKey then
        find.retryAt = Now() + self.RETRY_AFTER
        return
    end
    local units = self:UnitsFor(find)
    if units < 1 then
        if auto then find.retryAt = Now() + self.READY_KEEP; return end
        if self.running and self:Left() <= 0 then return self:CapReached() end
        if find.kind == "lists" and find.want and Snipe.Need(find.want, find.itemID) <= 0 then
            Say(L["Got all you need"])
            return
        end
        -- Cap money is still left for cheaper finds: keep going without
        -- this one, rather than stopping the whole session.
        Say(L["That costs more than your Spending Cap has left."])
        if self.running and self:FitCap() then Moved() end
        return
    end

    if not auto then Intend(find) end

    -- Not known reads as a stack first: the answer's own event says which
    -- it is, and the other path picks it up (StackResults, ItemResults).
    -- Gear with a random suffix is never a stack.
    local stack = not find.suffix and IsStack(find.itemID)
    if stack == false then
        return self:AskItem(find, auto)
    end
    if self:AskStack(find, auto) then return end
    if stack == nil then return self:AskItem(find, auto) end
    -- An old client with no listings to read: ask for the units as before.
    self:StartStack(find, units, nil, auto, not auto)
end

--- A stack readied without a quote, for a client that won't let the price
--- be asked for in the background: the click asks, the next click pays.
function Snipe:Plan(find, units, expected, clicked)
    local mine = { itemID = find.itemID, count = units, phase = "planned", find = find,
        expected = expected, total = expected, auto = not clicked or nil, stack = true }
    self.pending = mine
    Moved()
    After(self.READY_KEEP, function()
        if Snipe.pending == mine and mine.phase == "planned" then Snipe:CancelBuy() end
    end)
end

--- Ask the auction house to price `units` of a stack. `expected` is what
--- those units cost by the listings, when they were read. `fromClick` is
--- true only when this runs inside the player's own click: Forever answers
--- a stack's price only then, so an ask made anywhere else (a timer, or the
--- listings coming in after a click) that gets no price turns into a
--- planned buy, and the next click asks.
function Snipe:StartStack(find, units, expected, auto, fromClick)
    if not auto then Yield() end
    if not Util.HasFunction("C_AuctionHouse.StartCommoditiesPurchase") then return end
    local ok = pcall(C_AuctionHouse.StartCommoditiesPurchase, find.itemID, units)
    if not ok then
        if not fromClick then self.noAutoStack = true; return self:Plan(find, units, expected, not auto) end
        return
    end
    local mine = { itemID = find.itemID, count = units, phase = "asking", find = find,
        expected = expected, auto = auto, stack = true, fromClick = fromClick }
    self.pending = mine
    Moved()
    After(self.QUOTE_WAIT, function()
        if Snipe.pending == mine and mine.phase == "asking" then
            if not mine.fromClick then
                -- No price for an ask outside a click: this client wants a
                -- click to ask, so stacks are only planned from now on.
                Snipe.noAutoStack = true
                if Util.HasFunction("C_AuctionHouse.CancelCommoditiesPurchase") then
                    pcall(C_AuctionHouse.CancelCommoditiesPurchase)
                end
                Snipe.pending = nil
                return Snipe:Plan(find, units, expected, not mine.auto)
            end
            Snipe:CancelBuy()
            Tell(mine, L["the auction house is busy, try again in a moment"])
        end
    end)
end

--- How many units of a stack to buy, read off its listings cheapest first:
--- each unit must be a deal on its own and the whole must fit the cap left.
--- The player's own units are skipped, as the auction house does.
-- @param listings { { unitPrice, quantity, own }, ... } cheapest first
-- @return units, their cost in copper, and whether any unit was a deal
function Snipe.UnitsFromListings(listings, find, pct, left, most)
    local units, cost, anyDeal = 0, 0, false
    if type(listings) ~= "table" or most < 1 then return 0, 0, false end
    for _, row in ipairs(listings) do
        local price = tonumber(row.unitPrice)
        local qty = math.max(0, (tonumber(row.quantity) or 0) - (tonumber(row.own) or 0))
        if price and price > 0 and qty > 0 then
            if not Snipe.IsDealFor(price, find.worth, find.kind, pct) then break end
            anyDeal = true
            local take = math.min(qty, most - units, math.floor((left - cost) / price))
            if take > 0 then units, cost = units + take, cost + take * price end
            if take < qty or units >= most then break end
        end
    end
    return units, cost, anyDeal
end

--- The most units of this find one click may buy, before the cap.
function Snipe:MostFor(find)
    local most = self.MOST_UNITS
    if find.kind == "lists" and find.want then
        most = math.min(most, Snipe.Need(find.want, find.itemID))
    end
    return math.max(0, most)
end

--- Sold in stacks: read the item's listings first, so only units that are a
--- deal each are bought, as many as the cap allows. False when the client
--- can't read listings.
function Snipe:AskStack(find, auto)
    local q = ns.AHQueue
    if not (Util.HasFunction("C_AuctionHouse.MakeItemKey")
        and Util.HasFunction("C_AuctionHouse.SendSearchQuery")
        and Util.HasFunction("C_AuctionHouse.GetNumCommoditySearchResults")
        and Util.HasFunction("C_AuctionHouse.GetCommoditySearchResultInfo")
        and q and q.Request) then
        return false
    end
    local ok, key = pcall(C_AuctionHouse.MakeItemKey, find.itemID)
    if not (ok and key) then return false end
    local mine = { itemID = find.itemID, phase = "listing", find = find, item = true, stack = true, key = key, auto = auto }
    self.pending = mine
    if not auto then Yield() end
    Moved()
    q:Request({
        name = "snipe buy",
        key = "snipe-buy",
        priority = q.PRIORITY and q.PRIORITY.urgent or 10,
        expires = self.QUOTE_WAIT,
        send = function()
            if Snipe.pending ~= mine then return false end
            local sent = pcall(C_AuctionHouse.SendSearchQuery, key, PriceSort(), true)
            if sent then mine.sent = Now() end
            return sent
        end,
        onGiveUp = function()
            if Snipe.pending == mine and mine.phase == "listing" then
                Snipe:CancelBuy()
                Tell(mine, L["the auction house is busy, try again in a moment"])
            end
        end,
    })
    After(self.QUOTE_WAIT + 3, function()
        -- Sent, and no answer came. An item answer turns `mine` into a
        -- one-at-a-time buy; that one is left alone here.
        if Snipe.pending == mine and (mine.phase == "listing" or (mine.phase == "asking" and not mine.total)) then
            Snipe:CancelBuy()
            Tell(mine, L["the auction house is busy, try again in a moment"])
        end
    end)
    return true
end

local function StackListings(itemID)
    local okN, count = pcall(C_AuctionHouse.GetNumCommoditySearchResults, itemID)
    if not (okN and type(count) == "number") then return nil end
    local listings = {}
    for i = 1, count do
        local ok, row = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, i)
        if ok and type(row) == "table" then
            local price = tonumber(row.unitPrice)
            if price and not (ns.Prices and ns.Prices.IsCredible and not ns.Prices.IsCredible(price)) then
                listings[#listings + 1] = {
                    unitPrice = price,
                    quantity = tonumber(row.quantity) or 0,
                    own = tonumber(row.numOwnerItems) or 0,
                }
            end
        end
    end
    table.sort(listings, function(a, b) return a.unitPrice < b.unitPrice end)
    return listings
end

--- A stack's listings came in: work out the units, then ask for the price.
function Snipe:StackResults(itemID)
    local pending = self.pending
    if not (pending and pending.sent) then return end
    -- Asked as an item sold one at a time, answered as a stack: it is a
    -- stack. Only an answer that names this item counts; the player's own
    -- searches fire the same event.
    if pending.item and not pending.stack and pending.phase == "asking" and itemID == pending.itemID then
        pending.stack, pending.phase = true, "listing"
    end
    if not (pending.stack and pending.phase == "listing") then return end
    if itemID and itemID ~= pending.itemID then return end
    if itemID then Learn(pending.itemID, true) end
    local listings = StackListings(pending.itemID)
    if not listings then
        self:CancelBuy()
        return Tell(pending, L["That buy didn't go through. Try it again."])
    end
    local find, pct = pending.find, self:Percent()
    local units, cost, anyDeal = Snipe.UnitsFromListings(listings, find, pct, self:Left(), self:MostFor(find))
    self.pending = nil
    if units < 1 then
        if not anyDeal then
            self:NoteGone(find)
            Drop(pending)
            Tell(pending, L["That auction is gone already."])
        else
            if pending.auto then find.retryAt = Now() + self.READY_KEEP end
            Tell(pending, L["That costs more than your Spending Cap has left."])
        end
        Moved()
        return
    end
    -- Deal units past this buy: the find stays on the list for them.
    local all = Snipe.UnitsFromListings(listings, find, pct, math.huge, math.huge)
    -- This runs from the listings event, never inside a click, and the
    -- game prices a stack only inside one (ASK_OUTSIDE_CLICK). So the buy
    -- is planned straight away and the next click asks.
    if self.noAutoStack or not self.ASK_OUTSIDE_CLICK then
        self:Plan(find, units, cost, not pending.auto)
    else
        self:StartStack(find, units, cost, pending.auto, false)
    end
    if self.pending and self.pending.find == find then self.pending.others = math.max(0, all - units) end
end

--- Sold one at a time: ask for the item's own listings, cheapest first,
--- then the next click buys the cheapest one that is still a deal.
-- @param otherKey  asks by this key instead: a suffix's second try
function Snipe:AskItem(find, auto, otherKey)
    local q = ns.AHQueue
    if not (Util.HasFunction("C_AuctionHouse.MakeItemKey")
        and Util.HasFunction("C_AuctionHouse.SendSearchQuery") and q and q.Request) then
        if auto then return end
        -- An old client: the game's own search, the player buys there.
        if ns.UI and ns.UI.SearchAuctionHouse then ns.UI:SearchAuctionHouse(find.itemID, 1) end
        return
    end
    local ok, key = true, find.itemKey or otherKey
    if not key then ok, key = pcall(Snipe.AuctionKey, find.itemID, find.suffix) end
    if not (ok and key) then return end
    local mine = { itemID = find.itemID, phase = "asking", find = find, item = true, key = key, auto = auto,
        -- Asked by a key we made, before a search brought the row's own.
        made = find.suffix and not find.itemKey or nil, second = otherKey ~= nil }
    self.pending = mine
    if not auto then Yield() end
    Moved()
    q:Request({
        name = "snipe buy",
        key = "snipe-buy",
        priority = q.PRIORITY and q.PRIORITY.urgent or 10,
        expires = self.QUOTE_WAIT,
        send = function()
            if Snipe.pending ~= mine then return false end
            local sent = pcall(C_AuctionHouse.SendSearchQuery, key, PriceSort(), true)
            if sent then mine.sent = Now() end
            return sent
        end,
        onGiveUp = function()
            if Snipe.pending == mine and mine.phase == "asking" then
                Snipe:CancelBuy()
                Tell(mine, L["the auction house is busy, try again in a moment"])
            end
        end,
    })
    After(self.QUOTE_WAIT + 3, function()
        if Snipe.pending == mine and (mine.phase == "asking" or mine.phase == "listing") then
            Snipe:CancelBuy()
            Tell(mine, L["the auction house is busy, try again in a moment"])
        end
    end)
end

--- Is Snipe reading this suffix's listings now? It reads a readied deal's
--- again and again, and each look would pull the suffix's saved average
--- toward the deal's price, so the scanner leaves them be.
function Snipe:IsReading(itemID, suffix)
    local pending = self.pending
    return pending ~= nil and pending.item == true and pending.find ~= nil
        and pending.find.itemID == itemID and pending.find.suffix == suffix
end

--- The item's listings came in: pick the cheapest one we may buy.
function Snipe:ItemResults(itemKey)
    local pending = self.pending
    if not (pending and pending.item and pending.sent) then return end
    local named = type(itemKey) == "table" and itemKey.itemID or nil
    -- Asked as a stack, answered as an item sold one at a time: it is one.
    if pending.stack and pending.phase == "listing" and named == pending.itemID then
        pending.stack, pending.phase = nil, "asking"
    end
    local again = pending.phase == "quoted" and pending.refreshing ~= nil and not pending.stack
    if pending.stack or not (pending.phase == "asking" or again) then return end
    if named and named ~= pending.itemID then return end
    -- Another suffix of the same item: some other search's answer.
    if named and pending.find.suffix and itemKey.itemSuffix ~= pending.find.suffix then return end
    if named then Learn(pending.itemID, false) end
    if not (Util.HasFunction("C_AuctionHouse.GetNumItemSearchResults")
        and Util.HasFunction("C_AuctionHouse.GetItemSearchResultInfo")) then
        self:CancelBuy()
        return Tell(pending, L["That buy didn't go through. Try it again."])
    end
    local okN, count = pcall(C_AuctionHouse.GetNumItemSearchResults, pending.key)
    if not (okN and type(count) == "number") then
        self:CancelBuy()
        return Tell(pending, L["That buy didn't go through. Try it again."])
    end
    local find, pct, left = pending.find, self:Percent(), self:Left()
    local best, anyDeal, deals = nil, false, 0
    for i = 1, count do
        local ok, info = pcall(C_AuctionHouse.GetItemSearchResultInfo, pending.key, i)
        if ok and type(info) == "table" and info.auctionID and not info.containsOwnerItem then
            local buyout, qty = info.buyoutAmount, info.quantity or 1
            if type(buyout) == "number" and buyout > 0 and qty > 0 then
                local each = buyout / qty -- bug-pattern-ok: buyout-over-count (UnitPriceFromStack below decides)
                if Util.UnitPriceFromStack then
                    local okU, unit = pcall(Util.UnitPriceFromStack, pending.itemID, buyout, qty)
                    if okU and type(unit) == "number" and unit > 0 then each = unit end
                end
                if Snipe.IsDealFor(each, find.worth, find.kind, pct) then
                    anyDeal, deals = true, deals + 1
                    if buyout <= left and (not best or each < best.each) then
                        best = { auctionID = info.auctionID, total = buyout, count = qty, each = each,
                            link = info.itemLink }
                    end
                end
            end
        end
    end
    if not best then
        if not anyDeal then
            if pending.made and count == 0 then
                local other = not pending.second and LevelKey(find.itemID, find.suffix)
                if other then
                    self:CancelBuy()
                    return self:AskItem(find, pending.auto, other)
                end
                -- A made key may only have missed it: a search that sees
                -- the row can bring it straight back.
            else
                self:NoteGone(find)
            end
            Drop(pending)
            Tell(pending, L["That auction is gone already."])
        else
            if pending.auto then find.retryAt = Now() + self.READY_KEEP end
            Tell(pending, L["That costs more than your Spending Cap has left."])
        end
        return self:CancelBuy()
    end
    -- A price that moved under a buy being confirmed asks for the click again.
    if again and self.armed == pending and best.total ~= pending.total then self.armed = nil end
    pending.refreshing = nil
    pending.phase, pending.total, pending.count, pending.auctionID = "quoted", best.total, best.count, best.auctionID
    pending.others = deals - 1
    if find.suffix then find.link = best.link end
    Moved()
    self:KeepFresh(pending)
end

function Snipe:CancelBuy()
    local pending = self.pending
    self.pending, self.armed = nil, nil
    -- A background check that got no price waits a moment before it is
    -- tried again, and searching goes on meanwhile.
    if pending and pending.auto and pending.find
        and (pending.phase == "asking" or pending.phase == "listing")
        and not (pending.find.retryAt and Now() < pending.find.retryAt) then
        pending.find.retryAt = Now() + self.RETRY_AFTER
    end
    if pending and pending.item then
        if ns.AHQueue and ns.AHQueue.Cancel then pcall(ns.AHQueue.Cancel, ns.AHQueue, "snipe-buy", true) end
    elseif pending and Util.HasFunction("C_AuctionHouse.CancelCommoditiesPurchase") then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    Moved()
end

--- Is this a stack buy of ours the game is answering now? The stack
--- events are the same for every buy at the auction house, the player's
--- own included, so one that comes while our buy is only readied (its
--- price in, waiting for the click) or still reading listings is not ours.
-- @param paying  true for "it went through": only a buy being paid for
function Snipe.OwnStackBuy(pending, paying)
    if not pending or pending.item then return false end
    if pending.phase == "buying" then return true end
    if paying then return false end
    return pending.phase == "asking" or (pending.phase == "quoted" and pending.refreshing ~= nil)
end

--- The game would not price a stack, or would not sell it: let the buy go
--- and say so. A quiet ready stays quiet.
function Snipe:Refused()
    local pending = self.pending
    if not Snipe.OwnStackBuy(pending) then return end
    self:CancelBuy()
    Tell(pending, L["That buy didn't go through. Try it again."])
end

--- The game answered with the real total.
function Snipe:PriceUpdated(total)
    local pending = self.pending
    if not pending then return end
    if pending.phase == "quoted" and pending.refreshing and not pending.item then
        -- The same units priced again: still ours unless they cost more now.
        if type(total) ~= "number" or total <= 0 or total > self:Left()
            or total > (pending.expected or pending.total) then
            return self:CancelBuy()
        end
        if self.armed == pending and total ~= pending.total then self.armed = nil end
        pending.refreshing, pending.total = nil, total
        Moved()
        return self:KeepFresh(pending)
    end
    if pending.phase ~= "asking" or pending.item then return end
    if type(total) ~= "number" or total <= 0 then
        self:CancelBuy()
        return Tell(pending, L["That buy didn't go through. Try it again."])
    end
    -- The real price must still be a deal; if not, let it go.
    if total > self:Left() then
        if pending.auto then pending.find.retryAt = Now() + self.READY_KEEP end
        Tell(pending, L["That costs more than your Spending Cap has left."])
        return self:CancelBuy()
    end
    if pending.expected then
        -- Units were picked off the listings, each a deal. A higher total
        -- means some of them sold first; the find stays for another try.
        if total > pending.expected then
            Tell(pending, L["That auction is gone already."])
            return self:CancelBuy()
        end
    elseif not Snipe.IsDealFor(total / pending.count, pending.find.worth, pending.find.kind, self:Percent()) then
        self:NoteGone(pending.find)
        Drop(pending)
        Tell(pending, L["That auction is gone already."])
        return self:CancelBuy()
    end
    pending.phase, pending.total = "quoted", total
    Moved()
    self:KeepFresh(pending)
end

--- Pay: spend the quoted total. A big one needs a second click.
function Snipe:Pay()
    local pending = self.pending
    if pending and (pending.phase == "planned" or pending.phase == "expired") then
        -- This client asks for a stack's price only on a click: ask now,
        -- and the next click pays. A run-out price is asked again for the
        -- same units, and costing more now lets it go.
        self.pending = nil
        Intend(pending.find)
        self:StartStack(pending.find, pending.count, pending.expected or pending.total, false, true)
        return "checking"
    end
    if not (pending and pending.phase == "quoted") then return false end
    if self:Repricing() then return "checking" end
    if type(GetMoney) == "function" then
        local ok, money = pcall(GetMoney)
        if ok and type(money) == "number" and money < pending.total then
            ns.Print(L.Format("You need %s for that.", Util.FormatMoney(pending.total, { noColor = true })))
            return false
        end
    end
    if pending.total >= self:ConfirmOver() and self.armed ~= pending then
        self.armed = pending
        Moved()
        After(self.CONFIRM_FOR, function()
            if Snipe.armed == pending then Snipe.armed = nil; Moved() end
        end)
        return "confirm"
    end
    if pending.auto then Intend(pending.find) end
    local ok
    if pending.item then
        if type(GetMoney) == "function" then
            local okM, money = pcall(GetMoney)
            if okM then pending.moneyBefore = money end
        end
        -- Waiting before PlaceBid: the game can take the money (and send
        -- PLAYER_MONEY) inside the call, which a later mark missed.
        pending.phase = "buying"
        ok = Util.HasFunction("C_AuctionHouse.PlaceBid")
            and pcall(C_AuctionHouse.PlaceBid, pending.auctionID, pending.total)
        -- Bought already, inside the call: nothing more to mark.
        if ok and Snipe.pending ~= pending then
            self.armed = nil
            Moved()
            return true
        end
    else
        -- Marked first here too: only a buy being paid for takes the
        -- game's "it went through" as its own (OwnStackBuy).
        pending.phase = "buying"
        ok = Util.HasFunction("C_AuctionHouse.ConfirmCommoditiesPurchase")
            and pcall(C_AuctionHouse.ConfirmCommoditiesPurchase, pending.itemID, pending.count)
    end
    if not ok then
        self:CancelBuy()
        Say(L["That buy didn't go through. Try it again."])
        return false
    end
    pending.phase, self.armed = "buying", nil
    Moved()
    After(self.BUY_WAIT, function()
        if Snipe.pending == pending and pending.phase == "buying" then
            Snipe.pending = nil
            Say(L["That buy didn't go through. Try it again."])
            Moved()
        end
    end)
    return true
end

function Snipe:Bought()
    local pending = self.pending
    if not pending then return end
    self.pending, self.armed = nil, nil
    self.spent = self.spent + (pending.total or 0)
    -- More of it still a deal: stay on it, and the next ready reads its
    -- listings again.
    local find = pending.find
    local others = tonumber(pending.others) or 0
    if find and others > 0 and not (find.kind == "lists" and Snipe.Need(find.want, find.itemID) <= 0) then
        find.left, find.retryAt = others, nil
        if not pending.item then find.qty = others end
    else
        Drop(pending)
    end
    -- Nothing is put down as waiting in the mail here: AHBuys watches
    -- PlaceBid and ConfirmCommoditiesPurchase itself and writes every buy
    -- down. Doing it here as well counted a stack buy twice.
    -- What's left of the cap may no longer reach every find.
    self:FitCap()
    Moved()
    if self:Left() <= 0 then
        if self.running then self:CapReached() else self.finds = {}; Moved() end
    end
end

--- An item buy went through when the money left the purse.
function Snipe:MoneyMoved()
    local pending = self.pending
    if not (pending and pending.item and pending.phase == "buying" and pending.moneyBefore) then return end
    if type(GetMoney) ~= "function" then return end
    local ok, money = pcall(GetMoney)
    if ok and type(money) == "number" and pending.moneyBefore - money >= pending.total then
        self:Bought()
    end
end

--- The game said no to an item buy (gone, or not enough money).
function Snipe:BuyError()
    local pending = self.pending
    if pending and pending.item and pending.phase == "buying" then
        -- Read its listings again in a moment: another may still be a deal.
        if pending.find then pending.find.retryAt = Now() + self.RETRY_AFTER end
        self:CancelBuy()
    end
end

--- The wheel (or any one-click caller): buy the best find, or pay a quote.
function Snipe:BuyNext()
    local pending = self.pending
    if pending then
        if pending.phase == "quoted" or pending.phase == "planned" or pending.phase == "expired" then
            return self:Pay()
        end
        return
    end
    local top = self:Top()
    if top then self:Buy(top) end
end

--------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------

-- The addon runs OnEnable at login; nothing else calls Init, so without
-- this the auction house events were never heard in the game.
function Snipe:Init()
    if self.eventsOn then return end
    self.eventsOn = true
    ns.RegisterEvent(self, "COMMODITY_PRICE_UPDATED", function(_, _, _, total) Snipe:PriceUpdated(total) end)
    ns.RegisterEvent(self, "COMMODITY_PRICE_UNAVAILABLE", function() Snipe:Refused() end)
    ns.RegisterEvent(self, "COMMODITY_PURCHASE_SUCCEEDED", function()
        if Snipe.OwnStackBuy(Snipe.pending, true) then Snipe:Bought() end
    end)
    ns.RegisterEvent(self, "COMMODITY_PURCHASE_FAILED", function() Snipe:Refused() end)
    ns.RegisterEvent(self, "ITEM_SEARCH_RESULTS_UPDATED", function(_, _, itemKey) Snipe:ItemResults(itemKey) end)
    ns.RegisterEvent(self, "COMMODITY_SEARCH_RESULTS_UPDATED", function(_, _, itemID) Snipe:StackResults(itemID) end)
    ns.RegisterEvent(self, "AUCTION_HOUSE_PURCHASE_COMPLETED", function()
        local p = Snipe.pending
        if p and p.item and p.phase == "buying" then Snipe:Bought() end
    end)
    ns.RegisterEvent(self, "PLAYER_MONEY", function() Snipe:MoneyMoved() end)
    ns.RegisterEvent(self, "AUCTION_HOUSE_SHOW_ERROR", function() Snipe:BuyError() end)
    ns.RegisterEvent(self, "AUCTION_HOUSE_CLOSED", function() Snipe:Closed() end)
end

function Snipe:OnEnable() self:Init() end
