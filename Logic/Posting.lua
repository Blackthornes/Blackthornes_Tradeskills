-- Blackthornes Tradeskills -- Logic/Posting.lua
-- What to sell, at what price, and listing it.
--
-- Posting is the one part of the addon that can lose gold outright, so it is
-- deliberately the least automatic: one click per listing, the price on the
-- button before it is pressed, and a refusal to list below material cost
-- unless you allow it.
--
-- Success is verified against your actual auctions rather than assumed from
-- an event, because AUCTION_HOUSE_AUCTION_CREATED fires for anything -- a
-- listing you made by hand included -- and claiming credit for that is worse
-- than reporting nothing. The Post tab also shows the price split into
-- Blizzard's gold/silver/copper boxes, so listing by hand stays easy when the
-- auction house is misbehaving.

local _, ns = ...

local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Posting = ns.NewModule("Posting")

local Util = ns.Util


-- How long to wait before asking the server what actually got listed. The
-- auction house is throttled and the reply can lag several seconds, so asking
-- immediately reads the state from before the listing.
local POST_VERIFY_DELAY = 3

-- How long a remembered deposit is served without asking the client again.
-- Short enough that changing the listing length is felt immediately -- that is
-- keyed separately anyway -- and long enough that a list rebuilding once a
-- second asks once rather than sixty times.
local DEPOSIT_CACHE_SECONDS = 30

-- How long a listing may stay unverified before we admit we do not know. Longer
-- than the request's own wait in the queue plus the reads that follow it.
local VERIFY_GIVE_UP = 15

-- How many different items may be waiting to be confirmed at once. Each is
-- told apart by its item ID, so they need not wait for each other (the owner,
-- 2026-10-13: the five seconds between listings); this only keeps a burst of
-- clicks from piling up more checks than the auction house can answer. Six
-- since fast listing (2026-10-14): listings close together share one read
-- back (VERIFY_SHARE), so more of them cost no more requests.
-- Thirty since 2026-11-21: at six, a steady run of listings (the wheel)
-- reached the cap in about three seconds and every click after it was
-- refused until a read back came in. A read sent after a listing settles
-- it (VerifyPending), so thirty waiting cost no more reads than six did.
local MAX_CONFIRMING = 30
Posting.MAX_CONFIRMING = MAX_CONFIRMING

-- A listing's read back waits for a newer listing's when that one is due
-- this soon, so a run of quick listings is confirmed by one read rather than
-- one each. Never later than VERIFY_SHARE_MOST past its own time, so a long
-- run still gets read.
local VERIFY_SHARE = 1.6
local VERIFY_SHARE_MOST = 3

-- Fast listing (the owner, 2026-10-14: players asked for posting quicker
-- than five seconds a listing). A price checked this recently lists on the
-- click itself, with no Yes/No box: the click is the real one the game
-- wants. Older, it is checked again first.
local FRESH_FOR = 600
Posting.FRESH_FOR = FRESH_FOR

-- A quick scan or full scan that finished this recently prices the whole
-- Sell list: nothing on it is searched again before it lists (the owner,
-- 2026-11-23: rechecking after a quick scan "is just adding too much time
-- and extra clunkiness to posting items"). Fifteen minutes, the same as the
-- wait before the game allows the next quick scan, so there is no gap
-- between one scan going stale and the next being possible.
local SCAN_FRESH_FOR = 900
Posting.SCAN_FRESH_FOR = SCAN_FRESH_FOR

-- One search for the whole Sell list asks about this many items at most.
local CHECK_ALL_MOST = 50

-- How long the answer to that search is waited for.
local CHECK_ALL_WAIT = 8

-- A cheapest listing under this share of market value may be a lone one far
-- below the rest, which only a search for that one item can tell (it reads
-- the whole book). Such an item is left to that search.
local CHECK_ALL_FAR_UNDER = 0.5

-- Confirmed against Blizzard's own Sell tab on Forever, which offers 2, 8 and
-- 24 hours: this is a Classic auction house, not retail's 12/24/48. The choice
-- is the length every listing goes up for, and sets its deposit.
local DURATIONS = {
    { text = L["2 hours"], value = 1 },
    { text = L["8 hours"], value = 2 },
    { text = L["24 hours"], value = 3 },
}

Posting.DURATIONS = DURATIONS

--- How long an item goes up for: its list's Post For (Logic/ListRules.lua),
--- else the length picked in the drawer and on the Post tab.
function Posting:DurationFor(itemID)
    if ns.ListRules then
        local ok, duration = pcall(ns.ListRules.Duration, ns.ListRules, itemID)
        if ok and tonumber(duration) then return duration end
    end
    return ns.Config:Get("postDuration") or 2
end

--------------------------------------------------------------------------------
-- Capability
--------------------------------------------------------------------------------

--- True once this client has been *seen* refusing an addon-created auction.
--
-- Deliberately not inferred from issecurevariable: that reports whether a
-- variable is untainted, which is true of nearly every Blizzard function an
-- addon has not overwritten, and says nothing about whether calling it is
-- allowed. Reading it as proof of protection was a mistake that removed a
-- working feature.
function Posting:IsBlocked()
    return self.blocked == true
end

--- Record that the client refused an auction started from addon code.
function Posting:MarkBlocked()
    if self.blocked then return end

    self.blocked = true
    ns.Warn(L["the game will not let addons list auctions."])
    ns.Warn(L["Ready to sell still shows what to list and at what price."])

    if ns.UI then ns.UI:RefreshActiveTab() end
end

--- Whether a listing can be attempted right now, and why not when it cannot.
-- @param itemID optional: the item about to be listed. Another copy of the
--   item still being confirmed can go straight away (see Post).
function Posting:CanPost(itemID)
    if self:IsBlocked() then
        return false, L["the game will not let addons list auctions"]
    end

    if not ns.Scanner.isAuctionHouseOpen then
        return false, L["the auction house must be open"]
    end

    if self:ScanBlocks() then
        return false, L["wait for the scan to finish"]
    end

    -- Restored as a real gate. It was demoted to advisory to unstick a button
    -- that never re-checked it, and the cost of that was our own traffic
    -- pushing the auction house into "You're doing that too fast" -- which
    -- blocks the player's own manual listings, not just ours. The one-second
    -- ticker now re-checks this, so a refusal here clears on its own.
    if self:IsThrottled() then
        return false, L["the auction house is busy, try again in a moment"]
    end

    -- Only one listing is in flight at a time, because a second one started
    -- before the first is confirmed cannot be told apart from it when the
    -- owned auctions are read back.
    --
    -- This gate used to live in Post alone, which is the last step. So a click
    -- spent a live price check and put up a confirmation dialog, and only after
    -- the player clicked that did anything mention the listing still settling.
    -- Refusing here means the buttons know, and SecondsUntilPostable can count
    -- it down instead of the player discovering it at the end.
    --
    -- Another copy of the same item is the exception (2026-10-04: "post
    -- them one at a time, just like the Blizzard AH UI does", not five seconds
    -- apart). Its listing joins the one being confirmed and both are counted
    -- together, so nothing has to be told apart.
    --
    -- And a different item no longer waits either (2026-10-13): each listing
    -- is confirmed by its own item ID, so several can be checked at once. Only
    -- a pile of them waits, so the checks never outrun the auction house.
    if self:ConfirmingFull(itemID) then
        return false, L["still confirming the last listing"]
    end

    return true
end

--- How long until the next listing can be attempted, and why it is waiting.
--
-- Posting from a click runs at urgent priority, which is deliberately exempt
-- from the stand-down that keeps background scans out of the player's way. So
-- the wait between two of the player's own posts is the pacing gap and the
-- rolling budget, not the six second courtesy -- asking the queue at the wrong
-- priority here would report a wait the player never actually serves.
--
-- Refusals that are not waits (no auction house, a client that will not take
-- addon auctions) return nothing, because they have their own wording already
-- and a countdown would imply they clear on their own.
--
-- @param itemID optional: the item about to be listed. Another copy of the
--   item being confirmed does not wait for it (see CanPost).
-- @return seconds, reason
function Posting:SecondsUntilPostable(itemID)
    if self:IsBlocked() then return 0, nil end
    if not ns.Scanner.isAuctionHouseOpen then return 0, nil end

    if self:ScanBlocks() then
        return 0, L["waiting for the scan to finish"]
    end

    local seconds, reason =
        ns.AHQueue:SecondsUntilReady(ns.AHQueue.PRIORITY.urgent)

    -- A fresh price lists on the click with no search, so the spacing kept
    -- between our own requests is not a wait this click serves. Counting it
    -- down after each listing read as "wait" on a button that would list.
    if self:FastListing() and (itemID == nil or self:IsFresh(itemID))
            and not (ns.AHQueue.backoffUntil and GetTime() < ns.AHQueue.backoffUntil) then
        seconds, reason = 0, nil
    end

    -- Listings still being confirmed no longer hold the next one back (each
    -- is told apart by its item), so the wait is the auction house's own
    -- spacing above. Only a pile of them waits, until the oldest settles,
    -- which is not a length that can honestly be named.
    if self:ConfirmingFull(itemID) then
        reason = L["still confirming the last listing"]
    end

    -- CanPost gates on this separately, so a countdown that ignored it would
    -- run to zero and leave the button still refusing.
    if self:IsThrottled() then
        reason = reason or L["the auction house is busy"]
    end

    return seconds, reason
end

--- The sell lists look again on the next frame (UI:SellListSoon), not at
--- the next tick of their one-second ticker.
local function SellListSoon()
    local ui = ns.UI
    if ui and ui.SellListSoon then ui:SellListSoon() end
end

--- The listing of this item still being confirmed, if any.
--
-- `pending` is the newest listing; older ones of other items wait in
-- `others`, by item ID, until their own check settles them.
function Posting:PendingFor(itemID)
    if itemID == nil then return nil end
    if self.pending and self.pending.itemID == itemID then return self.pending end
    local others = rawget(self, "others")
    return type(others) == "table" and others[itemID] or nil
end

--- Every listing still being confirmed, newest last.
function Posting:AllPending()
    local list = {}
    local others = rawget(self, "others")
    if type(others) == "table" then
        for _, pending in pairs(others) do
            if pending ~= self.pending then list[#list + 1] = pending end
        end
        table.sort(list, function(a, b) return (a.startedAt or 0) < (b.startedAt or 0) end)
    end
    if self.pending then list[#list + 1] = self.pending end
    return list
end

--- Is this listing still one being confirmed (not settled, not joined)?
function Posting:IsPending(pending)
    if not pending then return false end
    if self.pending == pending then return true end
    local others = rawget(self, "others")
    return type(others) == "table" and others[pending.itemID] == pending
end

--- Settle one listing: it is no longer waited on. The newest of the others
--- takes its place as `pending`, so whatever reads that still sees one.
function Posting:DropPending(pending)
    if not pending then return end
    SellListSoon()
    local others = rawget(self, "others")
    if type(others) == "table" and others[pending.itemID] == pending then
        others[pending.itemID] = nil
    end
    if self.pending == pending then
        self.pending = nil
        if type(others) == "table" then
            local newest
            for _, other in pairs(others) do
                if not newest or (other.startedAt or 0) > (newest.startedAt or 0) then newest = other end
            end
            if newest then
                others[newest.itemID] = nil
                self.pending = newest
            end
        end
    end
end

--- Are so many other items being confirmed that this one should wait?
function Posting:ConfirmingFull(itemID)
    local count = 0
    for _, pending in ipairs(self:AllPending()) do
        if not (itemID and pending.itemID == itemID) then count = count + 1 end
    end
    return count >= MAX_CONFIRMING
end

--- Is the auction house still catching up?
--
-- Advisory, not a block. A request sent while throttled can be dropped
-- silently, but this client can sit unready for a long time, and refusing to
-- even try leaves a button that never works and never says why. The listing
-- is verified against the server afterwards either way, so a dropped one is
-- reported rather than assumed successful.
function Posting:IsThrottled()
    if not Util.HasFunction("C_AuctionHouse.IsThrottledMessageSystemReady") then
        return false
    end

    local ok, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
    return ok and not ready
end

--- Whether live prices and deposits are available, and why not when they are not.
function Posting:CanPrice()
    if not ns.Scanner.isAuctionHouseOpen then
        return false, L["open the auction house for deposits and live prices"]
    end
    return true
end

--------------------------------------------------------------------------------
-- Finding stock
--------------------------------------------------------------------------------

--- What one of a recipe's output cost to make, for a sale: only the cost,
--- not the whole analysis (Profit:UnitCostForSale).
local function UnitCostOf(recipeID)
    local profit = ns.Profit
    if profit.UnitCostForSale then return profit:UnitCostForSale(recipeID) end
    local analysis = profit:Analyse(recipeID)
    return analysis and analysis.costPerUnit
end

--- What one of this item cost to make, to hold a listing back: nil for a
--- trade good. Light Leather is also made from scraps, and Medium Leather
--- from Light, but most in the bags were gathered and sell at the market's
--- price. Held to the scraps' worth, Light Leather never listed (the owner,
--- 2026-11-23). See Profit.IsTradeGood.
local function MadeCostOf(itemID, recipeID)
    if not recipeID then return nil end
    local isTradeGood = ns.Profit and ns.Profit.IsTradeGood
    if isTradeGood and isTradeGood(itemID) then return nil end
    return UnitCostOf(recipeID)
end

--- Bag slot holding an item, skipping locked slots.
-- @return bag, slot, stackCount
local function FindInBags(itemID)
    -- Inventory owns the list of containers the character is carrying, reagent
    -- bag included. Keeping a second list here is how the sell list came to
    -- offer a different set of items than the counts said you had.
    for _, bag in ipairs(ns.Inventory:GetCarriedBags()) do
        local slotsOk, slots = pcall(C_Container.GetContainerNumSlots, bag)

        if slotsOk and slots then
            for slot = 1, slots do
                local infoOk, info = pcall(C_Container.GetContainerItemInfo, bag, slot)

                if infoOk and info and info.itemID == itemID and not info.isLocked
                        and info.isBound ~= true then
                    return bag, slot, info.stackCount or 1
                end
            end
        end
    end
end

--- Everything the character is carrying, from one walk of the bags.
--
-- GetPostable used to ask FindInBags about every item it considered, and
-- FindInBags walks every bag from the beginning. On crafted stock that was a
-- handful of walks. Offering the whole bag makes it one walk per distinct
-- item, three times a second while the auction house is open, so the list is
-- built from a single pass instead.
--
-- @return order  the itemIDs found, in bag order
-- @return slots  { [itemID] = { bag, slot, stackCount } } naming the first
--   unlocked slot holding each -- the slot a listing is actually made from.
--   An item held only in locked slots gets an entry with no bag, which reads
--   the same as FindInBags finding nothing: it cannot be listed right now.
local function IndexBags()
    local order, slots = {}, {}

    for _, bag in ipairs(ns.Inventory:GetCarriedBags()) do
        local slotsOk, count = pcall(C_Container.GetContainerNumSlots, bag)

        if slotsOk and count then
            for slot = 1, count do
                local infoOk, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                local itemID = infoOk and info and info.itemID

                if itemID then
                    local entry = slots[itemID]

                    if not entry then
                        entry = {}
                        slots[itemID] = entry
                        order[#order + 1] = itemID
                    end

                    -- A soulbound copy can't be listed, so it is never
                    -- the slot a listing comes from: one bound bag among
                    -- six hid all six from the Sell list (2026-11-27).
                    local free = info.isBound ~= true
                    if free then entry.free = (entry.free or 0) + (info.stackCount or 1) end

                    if not entry.bag and not info.isLocked and free then
                        entry.bag, entry.slot = bag, slot
                        entry.stackCount = info.stackCount or 1
                        -- The copy that will be listed, so a random suffix
                        -- item shows as "Lead Band of the Wolf", not "Lead
                        -- Band". Read inside the pcall'd info above.
                        entry.link = info.hyperlink
                    end
                    if entry.quality == nil then
                        entry.quality = tonumber(info.quality)
                    end
                end
            end
        end
    end

    return order, slots
end

-- Poor quality (grey) items only ever go to a vendor: the house rule prices
-- them at vendor only, and Butler says "vendor only" for them, so no list
-- here offers to post one. The bag slot's own quality first, else the
-- client's answer for the item.
local POOR = (Enum and Enum.ItemQuality and Enum.ItemQuality.Poor) or 0

local function QualityOf(itemID, held)
    local quality = held and held.quality
    if quality == nil and type(C_Item) == "table" and type(C_Item.GetItemQualityByID) == "function" then
        local ok, value = pcall(C_Item.GetItemQualityByID, itemID)
        quality = ok and tonumber(value) or nil
    end
    local getInfo = (type(C_Item) == "table" and C_Item.GetItemInfo) or _G.GetItemInfo
    if quality == nil and type(getInfo) == "function" then
        local ok, _, _, value = pcall(getInfo, itemID)
        quality = ok and tonumber(value) or nil
    end
    return quality
end

local function IsGrey(itemID, held)
    return QualityOf(itemID, held) == POOR
end

--- Does a vendor's price count for this item on the Sell list? A player
--- asked (2026-11-28) to pick the colors: "Vendor Price For:" on the
--- Auction House page, saved as `vendorPriceFor`, the quality numbers
--- ticked ("1234" is White, Green, Blue and Purple, the default). For an
--- unticked color the item is never marked "A vendor pays more" and the
--- vendor price no longer stops a listing. Grey always counts; a quality
--- the client won't say counts too, as before. Epic and better follow
--- Purple. Item worth (max of auction and vendor) is not touched here.
function Posting.VendorPriceFor(itemID, held)
    local quality = QualityOf(itemID, held)
    if quality == nil or quality <= POOR then return true end
    if quality > 4 then quality = 4 end
    local picked
    local Config = ns.Config
    if Config and Config.Get then
        local ok, value = pcall(Config.Get, Config, "vendorPriceFor")
        if ok then picked = value end
    end
    if type(picked) ~= "string" then return true end
    return picked:find(tostring(quality), 1, true) ~= nil
end

--- A validated ItemLocation for a bag slot, or nil.
--
-- IsValid matters: a location built from a slot that has since changed still
-- looks like an object but points at nothing, and the client does float maths
-- on these in CalculateItemDeposit and IsSellItemValid.
local function MakeLocation(bag, slot)
    if type(_G.ItemLocation) ~= "table" then return nil end

    local ok, location = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if not ok or not location then return nil end

    local validOk, valid = pcall(location.IsValid, location)
    if not validOk or not valid then return nil end

    return location
end

--- The auction house's key for the copy of an item that would be listed,
--- when it has a random suffix; nil otherwise.
--
-- A search by item ID alone names no suffix, and for "Lead Band of the Wolf"
-- that search did not come back with the Wolf listings at 40s, so the price
-- fell back to an average across every Lead Band: 80s (a player's report,
-- 2026-10-02). The key the client gives the bag copy names its suffix, so the
-- check undercuts that suffix's own listings. Items with no suffix keep the
-- search they had.
function Posting:GetSearchKey(itemID)
    if not (C_AuctionHouse and C_AuctionHouse.GetItemKeyFromItem) then return nil end

    local bag, slot = FindInBags(itemID)
    if not bag then return nil end

    local linkOk, link = pcall(C_Container.GetContainerItemLink, bag, slot)
    if not linkOk or not Util.LinkSuffix(link) then return nil end

    local location = MakeLocation(bag, slot)
    if not location then return nil end

    local ok, key = pcall(C_AuctionHouse.GetItemKeyFromItem, location)
    if not ok or type(key) ~= "table" or key.itemID ~= itemID then return nil end

    -- The copy's link beside the game's own key for it: from here on this
    -- suffix is known wherever the copy is seen (Prices:LearnSuffix).
    if ns.Prices and ns.Prices.LearnSuffix then ns.Prices:LearnSuffix(link, key.itemSuffix) end

    ns.Debug(("searching %s by its suffix (%s)"):format(link, tostring(key.itemSuffix)))
    return key
end

-- Enum.ItemBind values meaning a copy sitting in a bag is already soulbound:
-- 1 binds on being picked up, 4 is a quest item. Written out rather than read
-- from Enum.ItemBind, because this client's Enum tables have been patchy and
-- a nil lookup here would hide sellable stock instead of junk.
local BOUND_ON_PICKUP = { [1] = true, [4] = true }

--- Does this item bind on pickup, so the copy in the bags cannot be auctioned?
--
-- Only consulted when C_AuctionHouse.IsSellItemValid is missing. That call is
-- the real answer; this is a guess, and it exists because the Post tab now
-- offers the whole bag -- without it, a client lacking that function would
-- list every hearthstone and quest item as something to sell.
--
-- Unknown reads as not bound, so an item the client has not cached yet is
-- offered rather than quietly missing from the list.
local function LooksBound(itemID)
    if not Util.HasFunction("C_Item.GetItemInfo") then return false end

    -- bindType is the fourteenth return.
    local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bindType =
        pcall(C_Item.GetItemInfo, itemID)

    if not ok or type(bindType) ~= "number" then return false end

    return BOUND_ON_PICKUP[bindType] == true
end

--- Can this item be auctioned at all, and how many of it?
--
-- Several copies of an item that does not stack, in one listing click
--------------------------------------------------------------------------------

-- Asked 2026-10-04: Mana Oils do not stack, so each went up on its own
-- click, with the wait for the last one to be confirmed in between. The
-- auction house's item listing takes a quantity: for an item that does not
-- stack it puts up that many separate auctions, one per copy, which is what
-- Blizzard's own Sell tab does with its quantity box. So one click lists
-- them all, still one listing click and one Yes from the player.
--
-- Only for items that cannot stack and have no random suffix: copies of
-- "Lead Band" with different suffixes are different items to a buyer, and a
-- stackable item auction still draws from the one slot it names.
--
-- When a batch of an item comes back with only one listed (or none), that
-- item goes back to one at a time for the rest of the session.
--
-- Reported 2026-10-04: "multiposting works sometimes for crafted items and
-- other times it does not". One doubtful reading used to turn this off for
-- every item until the next login, and the first listing of a visit is
-- measured against a count from the last visit, so a sale in between made a
-- full batch read as one. Now only a reading that can tell new auctions
-- apart counts, and only against the item it was about.
Posting.manyRefused = {}

--- Can this item's copies not stack? Item info that has not loaded yet
--- answers nothing, so the client's own stack size call is asked too.
local function MaxStack(itemID)
    local maxStack = Util.GetMaxStackSize(itemID)
    if maxStack then return maxStack end

    local api = _G.C_Item
    if type(api) == "table" and type(api.GetItemMaxStackSizeByID) == "function" then
        local ok, value = pcall(api.GetItemMaxStackSizeByID, itemID)
        if ok and type(value) == "number" and value >= 1 then return value end
    end
end

function Posting:CanPostMany(itemID, link)
    if type(self.manyRefused) ~= "table" then self.manyRefused = {} end
    if self.manyRefused[itemID] then return false end
    if link and Util.LinkSuffix(link) then return false end
    return MaxStack(itemID) == 1
end

--------------------------------------------------------------------------------
-- These take an ItemLocation and read the auction house's sell state, which
-- was investigated as a cause of Blizzard's own Sell tab failing with
-- "Internal auction error". It was ruled out: the error occurs with this addon
-- disabled entirely, so it is a realm-side problem and these calls are safe.
--
-- @param held  optional { bag, slot } the caller already found, so a list
--   building many of these does not re-walk the bags for each one. A table
--   with no bag means the caller looked and there is no slot to list from.
-- @return sellable, postableCount
-- The last time the auction house said an item could be listed, this visit:
-- sellSeen[itemID] = { bags = what the bags held then, count = how many }.
local sellSeen = {}

local function Now()
    return type(GetTime) == "function" and GetTime() or 0
end

--- Forget what the auction house said this visit (it closed).
function Posting:ForgetSellInfo()
    sellSeen = {}
end

--- Whether an item can be listed, and how many.
---
--- `steady` (the Sell list): while the auction house is busy sending your
--- auctions or a scan, it can answer "cannot be sold" or "none" for a stack
--- it took a moment before, and the row went away and came back (the owner,
--- 2026-11-24). So the last yes this visit stands while the bags still hold
--- the same number. Listing asks without it and takes the game's answer.
function Posting:GetSellInfo(itemID, held, steady)
    local bag, slot

    if held then
        bag, slot = held.bag, held.slot
    else
        bag, slot = FindInBags(itemID)
    end

    if not bag then return false, 0 end

    local location = MakeLocation(bag, slot)
    if not location then return false, 0 end

    local sellable = true
    if Util.HasFunction("C_AuctionHouse.IsSellItemValid") then
        local ok, valid = pcall(C_AuctionHouse.IsSellItemValid, location, false)
        if ok then sellable = valid and true or false end
    else
        sellable = not LooksBound(itemID)
    end

    local inBags = ns.Inventory:GetBagCount(itemID)
    local count = inBags
    if Util.HasFunction("C_AuctionHouse.GetAvailablePostCount") then
        local ok, available = pcall(C_AuctionHouse.GetAvailablePostCount, location)
        if ok and available then count = available end
    end
    -- Soulbound copies never go up: offer only the free ones.
    local free = held and tonumber(held.free)
    if free and count and count > free then count = free end

    local seen = sellSeen[itemID]
    if sellable and count and count > 0 then
        sellSeen[itemID] = { bags = inBags, count = count, at = Now() }
    elseif steady and seen and inBags and inBags > 0 and seen.bags == inBags then
        return true, math.min(seen.count, inBags)
    end

    return sellable, count
end

-- How long a listing of ours counts as going up. A listing settles once its
-- read back answers (POST_VERIFY_DELAY, then up to VERIFY_GIVE_UP); one older
-- than this has stalled, and must not hold every later click back.
local IN_FLIGHT_SECONDS = POST_VERIFY_DELAY + VERIFY_GIVE_UP + 2
Posting.IN_FLIGHT_SECONDS = IN_FLIGHT_SECONDS

--- The first copy in the bags that is free to sell but locked right now.
--- A copy goes locked while its listing goes up, while it is on the
--- cursor, and while it sits in the game's own Sell slot.
-- @return bag, slot, stackCount, or nil
local function FindLockedInBags(itemID)
    for _, bag in ipairs(ns.Inventory:GetCarriedBags()) do
        local slotsOk, slots = pcall(C_Container.GetContainerNumSlots, bag)
        if slotsOk and slots then
            for slot = 1, slots do
                local infoOk, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if infoOk and info and info.itemID == itemID and info.isLocked
                        and info.isBound ~= true then
                    return bag, slot, info.stackCount or 1
                end
            end
        end
    end
end

local function HasLockedCopy(itemID)
    return FindLockedInBags(itemID) ~= nil
end

--- Is a locked copy truly in use, so a listing can't be made from it?
--- Only two locks are: the item on the cursor, and the game's own Sell tab
--- listing several at once. The game's own Sell slot locks the copy put in
--- it too (a right-click in the bags with the auction house open puts it
--- there), but its Sell tab lists from that very copy, so that lock never
--- stops ours (a player's report, Discord 2026-12-03: "in use right now" on greens
--- sitting in the bags, every click).
local function LockedInUse(itemID)
    if type(GetCursorInfo) == "function" then
        local ok, kind, cursorID = pcall(GetCursorInfo)
        if ok and kind == "item" and cursorID == itemID then return true end
    end
    local multisell = rawget(_G, "AuctionHouseMultisellProgressFrame")
    if type(multisell) == "table" and type(multisell.IsShown) == "function" then
        local ok, shown = pcall(multisell.IsShown, multisell)
        if ok and shown then return true end
    end
    return false
end
Posting.LockedInUse = LockedInUse

--- Is a listing of ours really going up right now: one sent moments ago
--- whose read back has not answered yet?
function Posting:ListingInFlight()
    local now = Now()
    for _, pending in ipairs(self:AllPending()) do
        if now - (pending.startedAt or 0) <= IN_FLIGHT_SECONDS then return true end
    end
    return false
end

--- After GetSellInfo said no: is that only for a moment, while the last
--- listing goes up? Only when a listing of ours truly is going up.
---
--- It used to count a yes for the item in the last ten seconds too. The Sell
--- list asks the game about every row each time it draws, so that yes was
--- always fresh: one item the game kept saying no to showed "Still listing
--- the last one" on every click, the first click of a visit too (a
--- player's report, 2026-12-02, a random suffix green that came back unsold).
function Posting:StillListing(itemID)
    if not self:ListingInFlight() then return false end
    local bag = FindInBags(itemID)
    if not bag then return HasLockedCopy(itemID) end
    return true
end

--------------------------------------------------------------------------------
-- Pricing
--------------------------------------------------------------------------------

--- The price to list one unit at, and why.
--
-- One line, so the Sell tab, the Profit tab and /bts price can never quote
-- three different numbers for the same item. The rules live in
-- Profit:ChoosePostPrice, which is also where the whole-silver step that item
-- auctions impose is applied.
--
-- @return price, basis, why, uncertain, waits  -- as Profit:ChoosePostPrice
--
-- A random suffix ("of the Monkey") is priced as the copy that would be
-- listed, the first unlocked one in the bags, when its suffix has a price.
-- `link` false says the caller already knows the copy has none.
function Posting:GetPostPrice(itemID, link)
    if link == nil then link = self:ListedCopy(itemID) end
    return ns.Profit:ChoosePostPrice(itemID, nil, link or nil, true)
end

-- The link of the copy each item would be listed from, when it names a random
-- suffix, kept until the bags change (Inventory.changes). The Sell list asks
-- for every line, three times a second at the auction house, so only gear
-- that can have a suffix is looked for, and once per change of the bags.
Posting.copyLinks = { key = nil, links = {} }

function Posting:ListedCopy(itemID)
    if not itemID then return nil end
    local key = ns.Inventory and ns.Inventory.changes
    local kept = self.copyLinks
    if kept.key ~= key or key == nil then
        kept.key, kept.links = key, {}
    end
    local link = kept.links[itemID]
    if link ~= nil then return link or nil end

    link = false
    local quality
    local api = _G.C_Item
    if type(api) == "table" and type(api.GetItemQualityByID) == "function" then
        local ok, value = pcall(api.GetItemQualityByID, itemID)
        quality = ok and tonumber(value) or nil
    end
    local Scanner = ns.Scanner
    local may = quality == nil or (Scanner and Scanner.MayHaveSuffix and Scanner.MayHaveSuffix(itemID, quality))
    if may and C_Container and C_Container.GetContainerItemLink then
        local bag, slot = FindInBags(itemID)
        if bag then
            local ok, held = pcall(function()
                local text = C_Container.GetContainerItemLink(bag, slot)
                return type(text) == "string" and text .. "" or nil
            end)
            if ok and held and Util.LinkSuffix(held) then link = held end
        end
    end
    kept.links[itemID] = link
    return link or nil
end

--------------------------------------------------------------------------------
-- Deposits
--------------------------------------------------------------------------------

--- The least deposit any listing pays on Forever: 1 copper since the
--- 2026-11-10 patch (it was 1 silver from 2026-11-06). A guess made away
--- from the auction house never goes under it; at the auction house the
--- game's own number is used.
Posting.MIN_DEPOSIT = 1

--- When the 1 silver floor ended (2026-11-10 00:00 UTC). A least deposit
--- remembered from before then was that floor, not the item's own, so it
--- no longer holds a guess up.
Posting.FLOOR_ENDED = 1794268800

--- Deposit per unit, remembered from the last time it could be calculated.
--
-- The client only works deposits out at the auction house, but profit has to
-- account for them everywhere.
function Posting:GetCachedUnitDeposit(itemID)
    if not ns.db or not itemID then return nil end

    local record = ns.db.deposits and ns.db.deposits[itemID]
    if not record then return nil end

    -- A deposit quoted for a different listing length is not this one.
    if record.duration ~= self:DurationFor(itemID) then return nil end

    -- A share left over from the 1 silver floor is not the item's own.
    if Posting.IsFloorShare(record) then return nil end

    return record.unit
end

--- What the least deposit was, in copper, while the 1 silver floor stood.
Posting.OLD_FLOOR = 100

--- When a record's share each was worked out. Records made before this
--- was kept have only `at`, which a later, smaller quote also moves; such
--- a record's share is only as new as `at` when the quote that set `at`
--- is the one the share came from (its least is for the same count).
function Posting.UnitSeenAt(record)
    local seen = tonumber(record.unitAt)
    if seen then return seen end
    if tonumber(record.leastQuantity) ~= tonumber(record.quantity) then return nil end
    return tonumber(record.at)
end

--- True for a share each that is only the old 1 silver floor split over a
--- listing (100c for 11 is about 9c each). That floor ended on 2026-11-10,
--- so the share says nothing about the item now: left in, it made a cheap
--- item's sale look worth less than a vendor pays (2026-11-13, a player's
--- sell list flagged nearly every row). The next quote at the auction
--- house replaces it.
function Posting.IsFloorShare(record)
    if type(record) ~= "table" then return false end
    local unit, quantity = tonumber(record.unit), tonumber(record.quantity)
    if not unit or not quantity then return false end
    if math.abs(unit * quantity - Posting.OLD_FLOOR) > 0.5 then return false end
    local seen = Posting.UnitSeenAt(record)
    return seen == nil or seen < Posting.FLOOR_ENDED
end

function Posting:CacheUnitDeposit(itemID, deposit, quantity, duration)
    if not ns.db or not itemID or not deposit or deposit <= 0 then return end

    ns.db.deposits = ns.db.deposits or {}
    quantity = math.max(1, math.floor(tonumber(quantity) or 1))

    -- Kept exact. A deposit is worked out on the whole stack and rarely
    -- divides evenly: flooring 39c for 20 to 1c each made the next refresh
    -- show 20c, and a cheap stack could cache a deposit of 0.
    local record = {
        unit = deposit / quantity,
        quantity = quantity,
        least = deposit,
        leastQuantity = quantity,
        leastAt = time(),
        duration = duration,
        at = time(),
        unitAt = time(),
    }

    -- The auction house asks a least deposit on any listing (players see 1s
    -- for one and for twenty alike), so a small listing's share each runs
    -- high. The biggest listing seen gives the truest share, and the
    -- smallest says where that floor sits.
    local old = ns.db.deposits[itemID]
    if type(old) == "table" and old.duration == duration then
        local oldQuantity = tonumber(old.quantity)
        if oldQuantity and oldQuantity > quantity and tonumber(old.unit)
            and not Posting.IsFloorShare(old) then
            record.unit, record.quantity = old.unit, oldQuantity
            record.unitAt = Posting.UnitSeenAt(old) or record.unitAt
        end
        local oldLeast = tonumber(old.least)
        local oldLeastQuantity = tonumber(old.leastQuantity)
        if oldLeast and oldLeastQuantity and oldLeastQuantity < quantity
            and Posting.LeastStillHolds(old) then
            record.least, record.leastQuantity = oldLeast, oldLeastQuantity
            record.leastAt = Posting.LeastSeenAt(old)
        end
    end

    ns.db.deposits[itemID] = record
end

--- When a record's least deposit was seen (older records keep only `at`).
function Posting.LeastSeenAt(record)
    return tonumber(record.leastAt) or tonumber(record.at)
end

--- A least deposit seen before the 1 silver floor ended was that floor.
function Posting.LeastStillHolds(record)
    local seen = Posting.LeastSeenAt(record)
    return seen ~= nil and seen >= Posting.FLOOR_ENDED
end

--- The deposit a remembered record gives for a listing of `quantity`:
--- the share each times the count, but never under the least deposit the
--- auction house was seen to ask.
function Posting.DepositFromRecord(record, quantity)
    if type(record) ~= "table" or not tonumber(record.unit) then return nil end
    if Posting.IsFloorShare(record) then return nil end

    quantity = math.max(1, quantity or 1)
    local deposit = math.floor(record.unit * quantity + 0.5)

    -- Only a floor when the small listing paid more each than the big one.
    -- Without that, its deposit is just the same share for fewer.
    local least = tonumber(record.least)
    local leastQuantity = tonumber(record.leastQuantity)
    if least and leastQuantity and least > record.unit * leastQuantity + 1
        and Posting.LeastStillHolds(record) then
        deposit = math.max(deposit, least)
    end

    return math.max(Posting.MIN_DEPOSIT, deposit)
end

--- About what a listing of `quantity` costs to put up, from what the
--- auction house said before. nil until one was worked out at this length.
function Posting:EstimateDeposit(itemID, quantity)
    if not self:GetCachedUnitDeposit(itemID) then return nil end
    return Posting.DepositFromRecord(ns.db.deposits[itemID], quantity)
end

-- @param held  optional: the slot IndexBags found for it, which is the one
--   FindInBags would, so the bags are not walked again for each row
function Posting:GetDeposit(itemID, quantity, held)
    -- Away from an auction house the cached figure is the only honest answer.
    if not ns.Scanner.isAuctionHouseOpen then
        return self:EstimateDeposit(itemID, quantity)
    end

    -- A deposit is a property of the item and the listing length, not of the
    -- moment, so asking the client again for one worked out seconds ago buys
    -- nothing. It matters now that the Post tab offers the whole bag and
    -- rebuilds itself every second: without this, a bagful of items means a
    -- hundred deposit calculations a second, at the auction house, which is
    -- exactly where this addon must stay out of the way.
    local record = ns.db and ns.db.deposits and ns.db.deposits[itemID]
    local cached = self:GetCachedUnitDeposit(itemID)

    if cached and record and record.at
        and (time() - record.at) < DEPOSIT_CACHE_SECONDS then
        return Posting.DepositFromRecord(record, quantity)
    end

    local duration = self:DurationFor(itemID)

    if ns.Scanner:IsCommodity(itemID) then
        if Util.HasFunction("C_AuctionHouse.CalculateCommodityDeposit") then
            local ok, deposit = pcall(C_AuctionHouse.CalculateCommodityDeposit,
                itemID, duration, quantity)

            if ok and deposit then
                self:CacheUnitDeposit(itemID, deposit, quantity, duration)
                return deposit
            end
        end
        return nil
    end

    if Util.HasFunction("C_AuctionHouse.CalculateItemDeposit") then
        local bag, slot
        if held then bag, slot = held.bag, held.slot else bag, slot = FindInBags(itemID) end
        local location = bag and MakeLocation(bag, slot)

        if location then
            local ok, deposit = pcall(C_AuctionHouse.CalculateItemDeposit,
                location, duration, quantity)

            if ok and deposit then
                self:CacheUnitDeposit(itemID, deposit, quantity, duration)
                return deposit
            end
        end
    end

    return nil
end

--------------------------------------------------------------------------------
-- How many to list
--------------------------------------------------------------------------------

-- How many of each item the player has chosen to list, when they want fewer
-- than everything they are holding.
--
-- Session-only, and deliberately so. Bags change underneath a remembered
-- number -- a stack sold, split, or topped up by a craft -- and a saved "12"
-- applied to a later stack of 3 would list the wrong amount without anyone
-- asking. Every read is clamped against what is actually postable right now,
-- and an item never touched lists everything, which is what the button did
-- before this existed.
Posting.chosenQuantity = {}

--- How many of an item to list, given what could go up.
-- @param maxQuantity the most that can be listed in one go
function Posting:GetChosenQuantity(itemID, maxQuantity)
    maxQuantity = maxQuantity or 0
    if maxQuantity < 1 then return 0 end

    local chosen = itemID and self.chosenQuantity[itemID]
    if not chosen then return maxQuantity end

    return math.max(1, math.min(chosen, maxQuantity))
end

--- Remember how many of an item to list.
--
-- Stored unclamped: the player may set 20 while holding 5, craft more, and
-- expect the 20 back. Clamping happens on the way out instead.
function Posting:SetChosenQuantity(itemID, quantity)
    if not itemID then return end

    quantity = tonumber(quantity)
    if not quantity then return end

    self.chosenQuantity[itemID] = math.max(1, math.floor(quantity))
    Posting.changes = (Posting.changes or 0) + 1
end

--- Forget a choice, so the item goes back to listing everything.
function Posting:ClearChosenQuantity(itemID)
    if itemID then self.chosenQuantity[itemID] = nil end
    Posting.changes = (Posting.changes or 0) + 1
end

--- Change how many a line will list, and everything that follows from it.
--
-- The line is updated in place rather than rebuilt, because rebuilding the
-- list scrolls it back to the top -- losing your place every time you type a
-- number is worse than the problem being solved.
-- @return the quantity actually applied, after clamping
function Posting:ApplyQuantity(line, quantity)
    if not line then return end

    local maxQuantity = line.maxQuantity or line.count or 1

    self:SetChosenQuantity(line.itemID, quantity)
    quantity = self:GetChosenQuantity(line.itemID, maxQuantity)

    -- Asking for everything is not a choice to remember: keeping it would pin
    -- the item at today's stack size, so crafting ten more would still list
    -- only the old number.
    if quantity >= maxQuantity then
        self:ClearChosenQuantity(line.itemID)
    end

    line.postQuantity = quantity
    line.postTotal = line.unitPrice and (line.unitPrice * quantity) or nil
    line.deposit = self:GetDeposit(line.itemID, quantity)

    return quantity
end

--------------------------------------------------------------------------------
-- A price of the player's own, for now
--------------------------------------------------------------------------------

-- Asked 2026-10-08: a player wanted to sell under market value to get rid of
-- a bad buy, without going back to the plain auction house to type it. The
-- price editor on Ready to sell (UI/PriceEditor.lua) sets a price per unit,
-- or a total split over the stack, for that item.
--
-- Session-only, like the quantity above: a dump price is for this visit, and
-- one kept for good would go on undercutting the market next week. Keeping
-- it for good is the Prices tab's "Use this price", which the editor offers
-- as a tick box and never sets on its own.
Posting.chosenPrice = {}

--- A price the auction house will take for this item: one silver or more
--- for an item auction, any copper for a commodity. Rounded down, since the point
--- of a price typed by hand is that it sells at or under what was asked.
function Posting:NormalisePrice(price, isCommodity)
    price = tonumber(price)
    if not price or price < 1 then return nil end
    price = math.floor(price)
    if isCommodity == false then return Util.ItemAuctionPrice(price) end
    return price
end

--- The unit price that makes up a total over `quantity`, rounded down so the
--- listing never comes to more than the total asked for (40s over 6 is
--- 6s 66c each, 39s 96c in all).
function Posting:PriceFromTotal(total, quantity, isCommodity)
    total, quantity = tonumber(total), tonumber(quantity)
    if not total or total < 1 or not quantity or quantity < 1 then return nil end
    return self:NormalisePrice(math.floor(total / math.floor(quantity)), isCommodity)
end

--- The price the player set for this item this session, or nil.
function Posting:GetChosenPrice(itemID)
    return itemID and self.chosenPrice[itemID] or nil
end

--- Set the price for this item this session; nil goes back to the suggested
--- price. Saved rules (the Prices tab's My price) are not touched.
function Posting:SetChosenPrice(itemID, price)
    if not itemID then return end
    price = tonumber(price)
    if price and price >= 1 then
        self.chosenPrice[itemID] = math.floor(price)
    else
        self.chosenPrice[itemID] = nil
    end
    local passed = rawget(self, "passedOver")
    if type(passed) == "table" then passed[itemID] = nil end
    Posting.changes = (Posting.changes or 0) + 1
end

--- Change the price a line will list at, in place, as ApplyQuantity does.
-- @param price  copper per unit, or nil to go back to the suggested price
-- @return the unit price now on the line
function Posting:ApplyPrice(line, price)
    if not line then return end

    if line.suggestedPrice == nil and line.priceBasis ~= "chosen" then
        line.suggestedPrice, line.suggestedBasis = line.unitPrice, line.priceBasis
    end

    local commodity = line.isCommodity
    if commodity == nil and ns.Scanner and ns.Scanner.IsCommodity then
        commodity = ns.Scanner:IsCommodity(line.itemID)
    end
    price = self:NormalisePrice(price, commodity)
    self:SetChosenPrice(line.itemID, price)

    if price then
        line.unitPrice, line.priceBasis = price, "chosen"
    else
        line.unitPrice, line.priceBasis = line.suggestedPrice, line.suggestedBasis
    end

    local unit = line.unitPrice
    local quantity = line.postQuantity or line.maxQuantity or line.count or 1
    line.postTotal = unit and (unit * quantity) or nil
    line.total = unit and (unit * (line.count or quantity)) or nil

    local belowCrafted = unit ~= nil and self:BelowCraftedCost(line.itemID, unit) ~= nil
    local underFloor = unit ~= nil and line.lossFloor ~= nil and unit < line.lossFloor
    line.belowCrafted = belowCrafted or nil
    line.atALoss = belowCrafted or underFloor
    if belowCrafted and not underFloor then
        line.lossReason = "crafted"
    elseif line.lossReason == "crafted" then
        line.lossReason = line.lossFloorReason
    end

    return unit
end

--------------------------------------------------------------------------------
-- What to list
--------------------------------------------------------------------------------

--- The lowest a listing may go before it costs the player something, and why.
--
-- Two different floors, and the higher one wins.
--
-- Material cost is the obvious one, but it only exists for things made from a
-- recipe this account knows. Everything else in a player's bags -- gathered
-- mats, drops, vendor trash -- has no cost to compare against, and that was the
-- bug: `price < unitCost` cannot be true when unitCost is nil, so those lines
-- were never flagged however little they were about to sell for.
--
-- What a vendor pays is the floor that always exists. Listing below it is worse
-- than walking to a vendor, before the auction house takes its cut or keeps the
-- deposit on a listing nobody wants at that price either.
--
-- @return floor   copper, or nil if neither is known
-- @return reason  "cost" or "vendor", naming which floor applies
-- @return vendor  the vendor price itself, for display
--- True when a vendor pays at least what one would bring on the auction
--- house after its cut, so it is better sold to a vendor. A player asked
--- (2026-10-17) for Tradeskills to say so, rather than list it as a loss.
---
--- Only the auction house cut counts here. A deposit a listing might lose
--- never sends an item to the vendor (the owner, 2026-11-16, after a player
--- saw "A vendor pays more" while the auction house paid more).
function Posting.VendorPaysMore(itemID, price, vendorPrice)
    if not price or not vendorPrice or vendorPrice <= 0 then return false end
    local cut = 0.05
    local Config = ns.Config
    if Config and Config.Get then
        local ok, value = pcall(Config.Get, Config, "auctionCut")
        if ok and type(value) == "number" then cut = value end
    end
    if price * (1 - cut) > vendorPrice then return false end
    -- Breaking it into enchanting materials can pay more than the vendor.
    -- When a known disenchant value beats the vendor, the vendor does not pay
    -- more. Asked last, only when the vendor would win: it is the dear part.
    local DE = ns.Disenchant
    if DE and DE.GetValue then
        local ok, de = pcall(DE.GetValue, DE, itemID)
        if ok and type(de) == "number" and de > vendorPrice then return false end
    end
    return true
end

--- True when the item's usual price (its smoothed market value) beats a
--- vendor after the cut. A player's report (2026-11-17): one cheap Wool
--- Cloth listing made the Sell list say "A vendor pays more: 33c each"
--- while thousands sold near 1s 33c, and Butler said to wait for a better
--- price. Butler weighs the same market value (Logic/Butler.lua `auction`
--- against `auctionNow`), so the two now agree: wait, don't vendor it.
function Posting.UsuallyPaysMore(itemID, vendorPrice)
    if not itemID or not vendorPrice or vendorPrice <= 0 then return false end
    local prices = ns.Prices
    if not (prices and prices.GetValue) then return false end
    local ok, market = pcall(prices.GetValue, prices, itemID, "market")
    if not ok or type(market) ~= "number" or market <= 0 then return false end
    return not Posting.VendorPaysMore(itemID, market, vendorPrice), market
end

function Posting:GetLossFloor(itemID, unitCost, held)
    local vendorPrice = Util.GetVendorSellPrice(itemID)

    local floor, reason = unitCost, unitCost and "cost" or nil

    if vendorPrice and (not floor or vendorPrice > floor)
            and Posting.VendorPriceFor(itemID, held) then
        floor, reason = vendorPrice, "vendor"
    end

    return floor, reason, vendorPrice
end

--------------------------------------------------------------------------------
-- Ignored items
--------------------------------------------------------------------------------

-- Asked 2026-10-04: "an ignore button ... for items in the sell list so they
-- can be set to no longer appear in the list". The same shape as ignored
-- crafts on the Profit tab: kept for the whole account, by item, with the
-- item's name so Settings can list it with a Restore button.

--- The item's plain name, for Settings to list. Read inside a pcall: the
--- client can hand back a value that raises when touched.
local function PlainName(itemID)
    if Util.HasFunction("C_Item.GetItemInfo") then
        local ok, name = pcall(C_Item.GetItemInfo, itemID)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return "item " .. tostring(itemID)
end

--- A Sell row's name. While the game has not loaded the item (a scan loads
--- thousands), the bag copy's own link still carries its name, so the row
--- never reads "item 12345" (the owner's screenshot, 2026-11-29).
function Posting.LabelFor(itemID, held)
    local label = Util.GetItemLabel(itemID)
    if label ~= L.Format("item %d", itemID) then return label end
    local link = held and held.link
    local ok, named = pcall(function()
        return type(link) == "string" and link:find("|h%[[^%]]+%]|h") ~= nil
    end)
    if ok and named then return link end
    return label
end

function Posting:IsIgnored(itemID)
    return itemID ~= nil and ns.db ~= nil and ns.db.ignoredSellItems ~= nil
        and ns.db.ignoredSellItems[itemID] ~= nil
end

--- Ignore an item (ignored = true) or bring it back (false).
function Posting:SetIgnored(itemID, ignored, name)
    if not ns.db or not itemID then return end
    Posting.changes = (Posting.changes or 0) + 1
    ns.db.ignoredSellItems = ns.db.ignoredSellItems or {}

    if ignored then
        if type(name) ~= "string" or name == "" then name = PlainName(itemID) end
        ns.db.ignoredSellItems[itemID] = name
    else
        ns.db.ignoredSellItems[itemID] = nil
    end

    if ns.PostPanel and ns.PostPanel.Refresh then ns.PostPanel:Refresh() end
    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
end

--- The ignored items, A to Z: { { itemID, name }, ... }.
function Posting:GetIgnored()
    local list = {}
    for itemID, name in pairs(ns.db and ns.db.ignoredSellItems or {}) do
        list[#list + 1] = { itemID = itemID,
                            name = type(name) == "string" and name or ("item " .. tostring(itemID)) }
    end
    table.sort(list, function(a, b)
        local left, right = a.name:lower(), b.name:lower()
        if left ~= right then return left < right end
        return a.itemID < b.itemID
    end)
    return list
end

--- "Bypass Disallowed Postings" (the owner, 2026-10-31): ticked, nothing
--- this addon would hold back or refuse stops a listing. The price floor,
--- the cost guards, the queue's keeps, the other addons' keeps, list rules
--- and When Cheaper all step aside; the game's own limits stay.
---
--- Shift-click List on the Sell list (the owner said build it, 2026-11-28):
--- the same for that one item only, until it is listed, a plain click on it
--- comes, or ANYWAY_ONCE_SECONDS pass. Asked with an itemID, the one-shot
--- counts; asked without, only the setting does, so the list itself, List
--- Next, List All and the Far Under ask never see it.
function Posting:PostsAnyway(itemID)
    if ns.Config:Get("postAnyway") == true then return true end
    local once = rawget(self, "anywayOnce")
    if itemID == nil or type(once) ~= "table" or once.itemID ~= itemID then return false end
    if GetTime() - (once.at or 0) > Posting.ANYWAY_ONCE_SECONDS then
        self.anywayOnce = nil
        return false
    end
    return true
end

-- How long a Shift-click waits for its price check and the confirm box.
Posting.ANYWAY_ONCE_SECONDS = 120

--- List this one item as if "Bypass Disallowed Postings" were ticked.
function Posting:ListAnywayOnce(itemID)
    self.anywayOnce = itemID and { itemID = itemID, at = GetTime() } or nil
end

--- The one-shot for this item is used up (listed, or a plain click came).
function Posting:EndAnywayOnce(itemID)
    local once = rawget(self, "anywayOnce")
    if type(once) == "table" and once.itemID == itemID then self.anywayOnce = nil end
end

--- After a "not listing" line while the Sell list is open: how to list it
--- anyway.
function Posting:HintShiftClick()
    local panel = ns.PostPanel
    if not (panel and panel.IsShown and panel.view == "sell") then return end
    local ok, shown = pcall(panel.IsShown, panel)
    if ok and shown then ns.Print(L["Shift-click List to list it anyway."]) end
end

--- How many one listing of this item could take with nothing held back:
--- every free copy for a commodity or copies the auction house lists one
--- each, else the stack in the first slot. Nil when it cannot be listed.
function Posting:WholeStack(itemID)
    local sellable, count = self:GetSellInfo(itemID)
    if not sellable or not count or count < 1 then return nil end
    local bag, slot, slotStack = FindInBags(itemID)
    if not bag then return nil end
    if ns.Scanner:IsCommodity(itemID) then return count end
    local okLink, link = pcall(C_Container.GetContainerItemLink, bag, slot)
    if self:CanPostMany(itemID, okLink and link or nil) then return count end
    return math.min(count, slotStack or 1)
end

--- Items in your bags worth listing.
--
-- @param opts.includeAll  everything sellable in the bags, not only what one
--   of this account's recipes makes. The number of each reagent a queued
--   craft is waiting on is still held back, because listing those costs
--   real work to undo.
-- @param opts.showHeld  keep rows another addon wants all of kept (line.held,
--   the reason), so the Sell list can show them dimmed; nothing that picks
--   what to list ever takes one.
-- @param opts.includeUnpriced  keep items no scan has ever priced, which only
--   the Post tab wants; every caller that picks something to list on the
--   player's behalf must not see them.
--
-- @param opts.showNoted  the Sell tab's whole bag (the owner, 2026-11-06: only
--   what the player hid with the x stays off): an item it would leave out
--   for a grey, a queued craft needing it all, no price yet or a vendor
--   paying more stays on, dimmed, with why in line.held and line.noted set,
--   so List all, Check Prices and the totals pass it over as a keep.
--
-- Items the player ignored are never offered, on any list: ignoring one
-- means not selling it, so Post Crafted and Post ALL leave it alone too.
function Posting:GetPostable(opts)
    local cost = ns.Cost
    if cost and cost.InOnePass then return cost:InOnePass(self.BuildPostable, self, opts) end
    return self:BuildPostable(opts)
end

--- GetPostable's work.
function Posting:BuildPostable(opts)
    opts = opts or {}
    local anyway = self:PostsAnyway()

    local outputs = {}

    -- Straight from the saved recipes: GetAccountWide copies every recipe of
    -- every character, and this runs every second at the auction house.
    local recipes = ns.Recipes.GetAccountWideOutputs and ns.Recipes:GetAccountWideOutputs()
        or ns.Recipes:GetAccountWide()
    for _, recipe in pairs(recipes) do
        if recipe.outputItemID then
            outputs[recipe.outputItemID] = recipe.recipeID
        end
    end

    -- Never offer to sell what a queued craft is waiting on. Listing your
    -- own reagents is the one mistake here that costs real work to undo.
    -- Crafted stock included: a bolt made for a queued bag is still a
    -- reagent, and Post Crafted offered it when it was the priciest stack.
    -- Only the number the queue needs is held back, so one queued bag does
    -- not keep sixty bolts off the list.
    local reserved = {}

    if ns.Queue.GetReservedItems then
        reserved = ns.Queue:GetReservedItems()
    else
        for _, entry in ipairs(ns.Queue:GetShoppingList() or {}) do
            if entry.itemID then reserved[entry.itemID] = true end
        end
    end

    local lines = {}
    local order, slots = IndexBags()

    -- Why each item in the bags was left out, for /bts readysell.
    local skipped = {}

    -- How many were left for a vendor, for the drawer's summary line.
    local vendorPile = 0

    for _, itemID in ipairs(order) do
        -- Reagents the queue needs are offered too, less the number it needs
        -- (held back below), as crafted stock is: one queued craft needing
        -- six Linen Cloth kept all two hundred off the whole-bag lists.
        local wanted = outputs[itemID] ~= nil or opts.includeAll

        -- Why the Sell tab shows it dimmed (opts.showNoted), or nil.
        local note

        if not wanted then
            skipped[itemID] = "not asked for"
        elseif self:IsIgnored(itemID) then
            wanted = false
            skipped[itemID] = "ignored (Settings, Ignored items)"
        elseif IsGrey(itemID, slots[itemID]) then
            -- Greys never show, not even dimmed (the owner, 2026-11-06).
            skipped[itemID] = "grey, sells to a vendor"
            wanted = false
        end

        if wanted then
            local held = slots[itemID]
            -- Asked of the slot in hand the first time this item is met, so
            -- the price below does not look through every bag for it.
            if held.bag and ns.Scanner.LearnFromSlot then
                ns.Scanner:LearnFromSlot(itemID, held.bag, held.slot)
            end

            local sellable, count = self:GetSellInfo(itemID, held, opts.showNoted)
            local copy = held and held.link and Util.LinkSuffix(held.link) and held.link or nil
            local price, basis, _, _, waits = self:GetPostPrice(itemID, copy or false)

            -- A price the player set this session wins, with the suggested
            -- one kept beside it for the editor's reset.
            local suggested, suggestedBasis = price, basis
            local chosen = self:GetChosenPrice(itemID)
            if chosen then
                price, basis = self:NormalisePrice(chosen, ns.Scanner:IsCommodity(itemID)), "chosen"
            end

            local keep = not anyway and reserved[itemID]
            local bagCount = count
            if keep and count then
                count = count - (type(keep) == "number" and keep or count)
            end
            -- Some kept back for the queue: Shift-click List lists them too.
            local queueKept = keep and bagCount and count and count < bagCount or nil

            -- What the other Blackthornes addons want kept (a Farmer goal,
            -- an upgrade, pet food, Butler's lists, a quest, a clam worth
            -- more opened): only that many held back. All of it held, the
            -- row still shows dimmed with why when the caller asks
            -- (showHeld), so the player can list it by hand, but List all
            -- and Post Crafted never pick it (GetNextPostable).
            local heldAll, kept, keptWhy, craftHeld
            -- A shorter line for a narrow row, and which rule held it.
            local heldShort, heldBy
            -- The list the item is on (Logic/ListRules.lua): its Keep in
            -- Bags is one more keep, the bigger one wins.
            local listRule = ns.ListRules and ns.ListRules:For(itemID)
            if count and count > 0 and not anyway then
                local hold, why, kind = 0, nil, nil
                if ns.SisterKeeps then
                    local ok, sister, sisterWhy, sisterKind = pcall(ns.SisterKeeps.Hold, ns.SisterKeeps, itemID, held, count, price)
                    sister = ok and tonumber(sister) or 0
                    if sister > 0 and type(sisterWhy) == "string" then hold, why, kind = sister, sisterWhy, sisterKind end
                end
                -- Keep on Hand (Logic/KeepOnHand.lua): what the keep still
                -- needs from this character's bags is never listed.
                if ns.KeepOnHand then
                    local ok, onHand, keepCount = pcall(ns.KeepOnHand.HoldHere, ns.KeepOnHand, itemID, count)
                    onHand = ok and tonumber(onHand) or 0
                    -- Butler's number now holds the same copies; a tie
                    -- still says Keep on Hand, unless Craft First held it.
                    if onHand > hold or (onHand > 0 and onHand == hold and kind ~= "craft") then
                        hold, why, kind = onHand, L["Keep on Hand:"] .. " " .. tostring(keepCount or onHand), nil
                    end
                end
                local bags = listRule and listRule.rules.bags
                if bags and bags > hold then
                    hold, why, kind = bags, L.Format("Following your %s list.", listRule.name), nil
                end
                if hold > 0 and why then
                    if hold >= count then
                        heldAll = why
                        -- Kept by Craft First: the row can be queued
                        -- (Queue From Sell List, UI/PostPanel.lua).
                        craftHeld = kind == "craft" or nil
                    else
                        count, kept, keptWhy = count - hold, hold, why
                    end
                end
            end

            -- Keep Listed: no more up than the list allows. Full, it waits
            -- (dimmed, as a keep: its List button still lists it).
            local listRoom, listUp, listCapped
            if listRule and count and count > 0 and not heldAll and not anyway then
                listRoom, listUp = ns.ListRules:ListedRoom(itemID)
                if listRoom and listRoom <= 0 then
                    heldAll = L.Format("Waiting, already %d up", listUp)
                    heldBy = "listed"
                elseif listRoom and listRoom < count then
                    count = listRoom
                    listCapped = true
                end
            end

            -- When Cheaper, Wait (the Prices tab or its list, 2026-10-28):
            -- others sell it for less than the least the player set, so it
            -- waits in the bags, dimmed as a keep. A price typed this
            -- session still lists, and so does its own List button.
            if waits and not chosen and not anyway and count and count > 0 and not heldAll then
                heldAll = L["Waiting, others are selling for less"]
                heldShort, heldBy = heldAll, "cheaper"
                -- Say both numbers: what the cheapest listing is, and the
                -- least the player set.
                if type(waits) == "number" and price then
                    heldAll = L.Format("Waiting, cheapest listing %s, your least is %s",
                        Util.FormatMoney(waits, { noColor = true }),
                        Util.FormatMoney(price, { noColor = true }))
                end
            end

            if keep and count and count <= 0 then
                skipped[itemID] = "kept for a queued craft"
            elseif heldAll and not opts.showHeld then
                skipped[itemID] = "kept for another addon: " .. heldAll
            elseif not sellable then
                skipped[itemID] = "the auction house says it cannot be sold"
            elseif not count or count <= 0 then
                skipped[itemID] = "the auction house says none can be posted"
            elseif not price and opts.includeAll and not opts.includeUnpriced then
                skipped[itemID] = "no price"
            end

            -- The Sell tab keeps the whole of a stack the queue needs all of,
            -- dimmed, saying so; the queue's share is never listed for it.
            if opts.showNoted and keep and sellable and count and count <= 0
                    and bagCount and bagCount > 0 then
                count = bagCount
                note = note or L.Format("Your craft queue needs all %d of these.", bagCount)
            end
            if opts.showNoted and not note and not heldAll and sellable and count and count > 0
                    and not price and opts.includeAll and not opts.includeUnpriced then
                note = L["No price yet. Click Scan to find one."]
            end

            -- What it cost to make one, so a listing below that can be
            -- flagged rather than quietly recommended.
            local unitCost = MadeCostOf(itemID, outputs[itemID])

            local lossFloor, lossReason, vendorPrice =
                self:GetLossFloor(itemID, unitCost, held)

            -- Worth more at a vendor than the auction house pays after its
            -- cut: it goes to the vendor pile, not this list. A price the
            -- player typed this session still lists.
            -- Not for a color the player unticked under "Vendor Price For:".
            local toVendor = not anyway and basis ~= "chosen"
                and Posting.VendorPriceFor(itemID, held)
                and Posting.VendorPaysMore(itemID, price, vendorPrice)

            -- Only today's cheapest loses to the vendor, and the usual price
            -- beats it: wait, as Butler does, rather than sell to a vendor.
            local usuallyMore, usualMarket
            if toVendor then usuallyMore, usualMarket = Posting.UsuallyPaysMore(itemID, vendorPrice) end
            if toVendor and usuallyMore then
                toVendor = false
                if not chosen and count and count > 0 and not heldAll then
                    heldShort, heldBy = L["Waiting, it usually sells for more"], "usual"
                    heldAll = heldShort
                    if usualMarket and vendorPrice then
                        heldAll = L.Format("Waiting, vendor pays %s, auction usually %s",
                            Util.FormatMoney(vendorPrice, { noColor = true }),
                            Util.FormatMoney(usualMarket, { noColor = true }))
                    end
                    if not opts.showHeld then skipped[itemID] = "waiting, others sell for less than usual" end
                end
            end
            if toVendor and sellable and count and count > 0
                    and not (heldAll and not opts.showHeld) then
                vendorPile = vendorPile + 1
                skipped[itemID] = "a vendor pays more"
                if opts.showNoted and not note and not heldAll then
                    note = L.Format("A vendor pays more: %s each.",
                        Util.FormatMoney(vendorPrice or 0, { noColor = true }))
                end
            end

            -- Under what the last craft of it cost, with that guard on.
            local belowCrafted = price ~= nil
                and self:BelowCraftedCost(itemID, price) ~= nil
            local madeFor = ns.CraftedCost and (ns.CraftedCost.ForStock and ns.CraftedCost:ForStock(itemID) or nil)

            local isCommodity = ns.Scanner:IsCommodity(itemID)

            -- Commodities sell from across the bags at once; item
            -- auctions come from a single slot, so gear goes up one
            -- listing at a time. That is the ceiling, not the amount:
            -- the player may have asked for fewer.
            local maxQuantity = (isCommodity or self:CanPostMany(itemID, held and held.link))
                and count
                or math.min(count, (held and held.stackCount) or 1)

            local postQuantity = self:GetChosenQuantity(itemID, maxQuantity)

            -- Without a price there is nothing to list it at, and a guess on
            -- someone's bag contents is worse than a skip -- so the buttons
            -- that pick something to list never see one. The Post tab asks
            -- for them anyway with includeUnpriced: it draws the row, says
            -- there is no price and offers to go and find one, which beats an
            -- item the player is holding being silently absent from a list
            -- that claims to show their bags.
            local needsPrice = opts.includeAll and not opts.includeUnpriced

            -- A note stands in for a keep: dimmed, its why on the row.
            local noted = note ~= nil and sellable and count and count > 0
            if noted then heldAll = note end

            -- Tradeskills' own waits (Keep Listed full, When Cheaper Wait,
            -- usually sells for more): Show Waiting unticked hides these as
            -- well as Butler's (a player's report, 2026-12-02).
            local waiting = heldBy ~= nil and not noted or nil

            -- Butler says wait for a better price (Logic/SisterKeeps.lua):
            -- the row stays with a Sell Anyway button, List Next passes it.
            local butlerWait
            if ns.SisterKeeps and sellable and count and count > 0 and not anyway then
                local ok, wait = pcall(ns.SisterKeeps.ButlerWait, ns.SisterKeeps, itemID, held)
                if ok and type(wait) == "table" then butlerWait = wait end
            end

            if sellable and count > 0 and (price or not needsPrice or noted)
                    and (opts.showHeld or noted or not heldAll) and (not toVendor or noted) then
                lines[#lines + 1] = {
                    itemID = itemID,
                    recipeID = outputs[itemID],
                    count = count,
                    unitPrice = price,
                    priceBasis = basis,
                    suggestedPrice = suggested,
                    suggestedBasis = suggestedBasis,
                    unitCost = unitCost,
                    vendorPrice = vendorPrice,
                    lossFloor = lossFloor,
                    lossFloorReason = lossReason,
                    lossReason = (belowCrafted and not (price and lossFloor and price < lossFloor))
                        and "crafted" or lossReason,
                    atALoss = belowCrafted or (price ~= nil and lossFloor ~= nil
                        and price < lossFloor),
                    belowCrafted = belowCrafted or nil,
                    craftedCost = madeFor and madeFor.cost or nil,
                    postQuantity = postQuantity,
                    maxQuantity = maxQuantity,
                    quantityChosen = postQuantity ~= maxQuantity,
                    total = price and (price * count) or nil,
                    postTotal = price and (price * postQuantity) or nil,
                    deposit = self:GetDeposit(itemID, postQuantity, held),
                    isCommodity = isCommodity,
                    -- Whether one of this account's recipes makes it, so the
                    -- tab can tell crafted stock from the rest of the bag.
                    isCrafted = outputs[itemID] ~= nil,
                    -- Why another addon wants it all kept, or how many it
                    -- kept back and why (SisterKeeps).
                    held = heldAll,
                    heldShort = heldShort,
                    heldBy = heldBy,
                    craftHeld = craftHeld,
                    -- Left out of List all for the Sell tab's own reasons
                    -- (opts.showNoted), not another addon's keep.
                    noted = noted or nil,
                    butlerWait = butlerWait,
                    waiting = waiting,
                    kept = kept,
                    keptWhy = keptWhy,
                    -- Fewer offered than the bags hold, for the queue or
                    -- Keep Listed (Shift-click List lists the rest too).
                    queueKept = queueKept or nil,
                    listCapped = listCapped,
                    -- The copy itself when it has a random suffix: the item
                    -- ID alone names only "Lead Band".
                    link = held and Util.LinkSuffix(held.link) and held.link or nil,
                    -- Where that copy sits, for its card (UI/PostPanel.lua).
                    bag = held and held.bag or nil,
                    slot = held and held.slot or nil,
                    label = held and Util.LinkSuffix(held.link) and held.link
                        or Posting.LabelFor(itemID, held),
                    -- The list whose rules it follows, for the row's tag,
                    -- and whether its own price on the Prices tab wins.
                    listName = listRule and listRule.name or nil,
                    ownPriceWins = listRule and ns.ListRules:OwnPriceWins(itemID) or nil,
                }
            end
        end
    end

    table.sort(lines, function(a, b)
        -- Dimmed rows with a note go after the ones that would list.
        if (a.noted and true or false) ~= (b.noted and true or false) then return not a.noted end
        local left, right = a.total or 0, b.total or 0
        if left ~= right then return left > right end

        -- Ties used to be left to table.sort, which is not stable. With the
        -- whole bag on show, every unpriced row is worth the same nothing, so
        -- the bottom of the list reshuffled itself once a second. itemID is
        -- an arbitrary order, but it is the same arbitrary order every time.
        return (a.itemID or 0) < (b.itemID or 0)
    end)

    if opts.includeAll and not opts.includeUnpriced then
        self:WatchReadyToSell(lines, skipped)
    end

    return lines, vendorPile
end

--------------------------------------------------------------------------------
-- /bts readysell: what comes and goes on Ready to sell, and why
--------------------------------------------------------------------------------

local readyWatch = { untilTime = nil, last = nil }

--- Compare this Ready to sell list with the last one while a watch runs,
--- and say which items appeared or dropped out and why.
function Posting:WatchReadyToSell(lines, skipped)
    if not readyWatch.untilTime then return end

    if GetTime() > readyWatch.untilTime then
        readyWatch.untilTime, readyWatch.last = nil, nil
        ns.Print(("readysell: watch finished, %d change(s) seen"):format(readyWatch.changes or 0))

        -- Whether the Disenchanting list walked every scanned item meanwhile.
        if ns.Disenchant then
            ns.Print(("readysell: the Disenchanting list was rebuilt %d time(s) during the watch")
                :format((ns.Disenchant.rowBuilds or 0) - (readyWatch.builds or 0)))
        end
        return
    end

    local now = {}
    for _, line in ipairs(lines) do now[line.itemID] = true end

    local last = readyWatch.last
    readyWatch.last = now
    if not last then
        ns.Print(("readysell: watching for %d seconds, %d item(s) listed now")
            :format(readyWatch.seconds, #lines))
        return
    end

    for itemID in pairs(last) do
        if not now[itemID] then
            readyWatch.changes = (readyWatch.changes or 0) + 1
            ns.Print(("readysell: %s dropped out: %s"):format(Util.GetItemLabel(itemID),
                skipped[itemID] or "no longer in your bags"))
        end
    end

    for itemID in pairs(now) do
        if not last[itemID] then
            readyWatch.changes = (readyWatch.changes or 0) + 1
            ns.Print(("readysell: %s came back"):format(Util.GetItemLabel(itemID)))
        end
    end
end

ns.RegisterCommand("readysell", L["watch Ready to sell for 15 seconds and say why items come and go"], function()
    readyWatch.seconds = 15
    readyWatch.untilTime = GetTime() + readyWatch.seconds
    readyWatch.last, readyWatch.changes = nil, 0
    readyWatch.builds = ns.Disenchant and ns.Disenchant.rowBuilds or 0

    if not (ns.Scanner and ns.Scanner.isAuctionHouseOpen) then
        ns.Print("readysell: open the auction house first, Ready to sell only updates there")
        readyWatch.untilTime = nil
        return
    end

    ns.Print("readysell: watching, leave the windows as they are for 15 seconds")
end)

--- Would Post refuse this line's price outright (under the price floor)?
--- Such a line is never next: Post Crafted kept offering the same item,
--- refusing it after the price check and confirm, with everything else
--- stuck behind it.
function Posting:IsUnderFloor(line)
    if not line.unitPrice or self:PostsAnyway() then return false end
    local floor = self:GetPriceFloor(line.itemID, line.priceBasis == "chosen")
    return floor ~= nil and line.unitPrice < floor
end

--- Butler says wait for the copy a listing would draw from, asked fresh.
--- Posting lists by item from the first free slot, which can be a waiting
--- copy even when the line shown was a free one, or Butler may have changed
--- its mind since the list was drawn. Only a click on the row's Sell Anyway
--- lists a waiting item; List Next and the scroll wheel never do.
function Posting:ButlerWaitsNow(itemID)
    if not itemID or not ns.SisterKeeps or not ns.SisterKeeps.ButlerWait then return false end
    local bag, slot = FindInBags(itemID)
    if not bag then return false end
    local ok, wait = pcall(ns.SisterKeeps.ButlerWait, ns.SisterKeeps, itemID, { bag = bag, slot = slot })
    return ok and type(wait) == "table"
end

--- The most valuable stack worth listing right now.
--
-- Skips anything unpriced, anything under the price floor, and anything
-- that would sell below material cost unless losses are explicitly allowed.

-- @param lines  a GetPostable list already made, to save making it again
-- @param opts.skipSettling  pass over items with a listing still being
--   confirmed (fast listing: a second click on it before the bags catch up
--   must not list it twice). The second return says whether any were.
function Posting:GetNextPostable(opts, lines)
    local anyway = self:PostsAnyway()
    local allowLoss = anyway or ns.Config:Get("allowPostingAtALoss") == true
    local skipSettling = type(opts) == "table" and opts.skipSettling
    local settling = false

    for _, line in ipairs(lines or self:GetPostable(opts)) do
        if line.unitPrice and (allowLoss or not line.atALoss) and (anyway or not line.belowCrafted)
            and not line.held and not line.butlerWait and not line.carried
            and not self:IsUnderFloor(line)
            and not self:IsPassedOver(line.itemID)
            and (anyway or not self:ButlerWaitsNow(line.itemID)) then
            if skipSettling and self:PendingFor(line.itemID) then
                settling = true
            else
                return line
            end
        end
    end

    return nil, settling
end

--- Count and total value of everything worth listing.
function Posting:GetSummary(opts, lines)
    local anyway = self:PostsAnyway()
    local allowLoss = anyway or ns.Config:Get("allowPostingAtALoss") == true

    local count, total = 0, 0
    for _, line in ipairs(lines or self:GetPostable(opts)) do
        if line.unitPrice and (allowLoss or not line.atALoss) and (anyway or not line.belowCrafted)
            and not line.held and not line.butlerWait and not line.carried
            and not self:IsUnderFloor(line)
            and not self:IsPassedOver(line.itemID) then
            count = count + 1
            total = total + (line.total or 0)
        end
    end

    return count, total
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

function Posting:OnEnable()
    if self:IsBlocked() then
        ns.Debug("the game blocks addons from posting; the addon will only suggest prices")
    end

    -- Listing something by hand changes what is left to list, and what counts
    -- against your posted-stock limits.
    ns.RegisterEvent(self, "AUCTION_HOUSE_AUCTION_CREATED", function()
        ns.Auctions:Refresh()

        if ns.UI then
            ns.UI:RefreshActiveTab()
            ns.UI:UpdatePostButton()
        end
    end)

    -- Walking away with a confirmation still up takes it down too. Left up,
    -- its Yes could list later, back at the auction house, at a price
    -- checked minutes before.
    ns.RegisterEvent(self, "AUCTION_HOUSE_CLOSED", function()
        -- Prices move while away: the next visit checks them again.
        Posting:ForgetChecks()
        Posting:ForgetSellInfo()

        local data = Posting.confirming
        Posting.confirming = nil

        local ask = ns.PostConfirm
        if not (ask and ask:IsShown()) then return end

        ask:Close()
        if data then
            ns.Print(L.Format("the auction house closed, so %s was not listed.",
                Util.GetItemLabel(data.itemID)))
        end
    end)
end

--------------------------------------------------------------------------------
-- Diagnostics
--------------------------------------------------------------------------------

-- Kept because the answer is not obvious and the symptoms mislead: a protected
-- call returns without error and simply does nothing.
ns.RegisterCommand("taint", L["check whether the game lets this addon post and craft for you"], function()
    ns.Print("what the game lets addons do")

    local secure = issecure and issecure()
    ns.PrintRaw(("  issecure() here:              %s"):format(tostring(secure)))

    if type(C_AuctionHouse) == "table" and issecurevariable then
        local ok, isSecure = pcall(issecurevariable, C_AuctionHouse, "PostItem")
        ns.PrintRaw(("  PostItem is a secure value:   %s"):format(
            ok and tostring(isSecure) or "could not check"))
    end

    if type(C_TradeSkillUI) == "table" and issecurevariable then
        local ok, isSecure = pcall(issecurevariable, C_TradeSkillUI, "CraftRecipe")
        ns.PrintRaw(("  CraftRecipe is secure:        %s"):format(
            ok and tostring(isSecure) or "could not check"))
    end

    ns.PrintRaw(("  addon posting blocked:        %s"):format(
        tostring(ns.Posting:IsBlocked())))
    ns.PrintRaw(("  addon crafting blocked:       %s"):format(
        tostring(ns.Crafting:IsBlocked())))
end)

--------------------------------------------------------------------------------
-- Listing
--------------------------------------------------------------------------------

--- Send the game's confirm call for a listing it answered true to.
--- Returns ok and the error, as pcall does. A client without the call has
--- nothing to send, and the read back says whether the listing went up.
function Posting.ConfirmWithGame(name, ...)
    local confirm = type(C_AuctionHouse) == "table" and C_AuctionHouse[name]
    if type(confirm) ~= "function" then return true end
    return pcall(confirm, ...)
end

--- List one item. Must be called from a hardware event.
function Posting:Post(itemID, quantity, unitPrice, byHand)
    local allowed, reason = self:CanPost(itemID)
    if not allowed then
        ns.Print(reason)
        return false
    end

    -- Another copy of an item still being confirmed: this listing joins it,
    -- and the check counts both (see CanPost). Other items being confirmed
    -- carry on beside it.
    local previous = self:PendingFor(itemID)

    local sellable, available = self:GetSellInfo(itemID)
    -- Set when the only copy left is locked but free to list (see below).
    local fromLocked
    if not sellable then
        if self:StillListing(itemID) then
            ns.Print(L["Still listing the last one. Try again in a moment."])
            return false
        end
        local freeBag, _, freeStack = FindInBags(itemID)
        local lockedBag, lockedSlot, lockedStack
        if not freeBag then lockedBag, lockedSlot, lockedStack = FindLockedInBags(itemID) end
        if freeBag then
            -- A free copy that is not locked, and nothing of ours going up:
            -- the game's own Sell tab lists such a copy, so this listing is
            -- sent too. The game has the last word, and the read back says
            -- whether it went up. Holding it back here left an item that
            -- could never be listed from the Sell list.
            available = math.max(tonumber(available) or 0, freeStack or 1)
        elseif lockedBag and LockedInUse(itemID) then
            -- On the cursor, or the game's own Sell tab is listing it.
            -- Kept on the list.
            ns.Print(L.Format("%s is in use right now. Put it back in your bags and try again.",
                Util.GetItemLabel(itemID)))
            return false
        elseif lockedBag then
            -- Locked with nothing of ours going up and nothing truly using
            -- it: most likely in the game's own Sell slot, which its Sell tab
            -- lists from. Listed from that copy, one at a time, and the read
            -- back says whether it went up.
            fromLocked = { bag = lockedBag, slot = lockedSlot, stack = lockedStack or 1 }
            available = fromLocked.stack
        else
            ns.Print(L.Format("%s cannot be auctioned", Util.GetItemLabel(itemID)))
            self:PassOver(itemID)
            return false
        end
    end

    quantity = math.max(1, math.min(quantity or available, available))

    -- The slot the listing will draw from, found once and used throughout:
    -- for the commodity question below, which the client only answers for a
    -- location, and for the post call itself.
    local bag, slot, slotStack = FindInBags(itemID)
    if not bag and fromLocked then
        bag, slot, slotStack = fromLocked.bag, fromLocked.slot, fromLocked.stack
    end
    local location = bag and MakeLocation(bag, slot)

    if not location then
        ns.Warn(L["could not find that item in your bags"])
        return false
    end

    local isCommodity = ns.Scanner:IsCommodity(itemID, location)

    -- An item auction draws from the one slot it references, so gear goes up
    -- one listing at a time, unless it is copies of an item that does not
    -- stack (CanPostMany), which the auction house lists one per copy.
    local many = false
    if not isCommodity then
        local okLink, link = pcall(C_Container.GetContainerItemLink, bag, slot)
        if quantity > 1 and not fromLocked and self:CanPostMany(itemID, okLink and link or nil) then
            many = true
        else
            quantity = math.min(quantity, slotStack or 1)
        end
    end

    if available < 1 then
        ns.Print(L["you have none of that to list"])
        return false
    end

    unitPrice = math.floor(unitPrice or self:GetPostPrice(itemID) or 0)
    if unitPrice < 1 then
        ns.Print(L["no price data for that item. Scan the auction house first"])
        return false
    end

    -- Last line of defence on the price, wherever it came from. An item
    -- auction needs at least a silver. A price arriving here
    -- from a caller has not necessarily been through the chooser, so it is
    -- checked again rather than trusted.
    if not isCommodity and not Util.IsItemAuctionPrice(unitPrice) then
        local rounded = Util.ItemAuctionPrice(unitPrice)

        ns.Print(L.Format("item auctions only take whole silver, so %s becomes %s",
            Util.FormatMoney(unitPrice), Util.FormatMoney(rounded)))

        unitPrice = rounded
    end

    -- A nonsense price is caught before anything irreversible happens. This
    -- is separate from the material-cost check below: that one is about
    -- profit, this one is about the number being wrong.
    local anyway = self:PostsAnyway(itemID)
    local floor, why
    if not anyway then floor, why = self:GetPriceFloor(itemID, byHand) end

    if floor and unitPrice < floor then
        ns.Warn(L.Format("not listing %s at %s: %s.",
            Util.GetItemLabel(itemID), Util.FormatMoney(unitPrice), why or L["the price looks wrong"]))
        ns.Warn(L.Format("expected at least %s. Run a scan, or list it by hand.",
            Util.FormatMoney(floor)))
        self:HintShiftClick()
        self:PassOver(itemID)
        return false
    end

    -- Refuse to list below what the materials cost. An undercut war can drive
    -- the rival price under your own cost, and following it down loses gold on
    -- every sale.
    local unitCost = not anyway and self:BelowCost(itemID, unitPrice)
    if unitCost then
        ns.Warn(L.Format("not listing %s at %s, the materials cost %s",
            Util.GetItemLabel(itemID),
            Util.FormatMoney(unitPrice), Util.FormatMoney(unitCost)))
        ns.Warn(L["turn on 'Recommend selling at a loss' in Settings to allow it."])
        self:HintShiftClick()
        return false
    end

    -- Under what the last craft of it cost, with that guard turned on.
    local paid, net
    if not anyway then paid, net = self:BelowCraftedCost(itemID, unitPrice) end
    if paid then
        ns.Warn(ns.CraftedCost:RefusalText(itemID, unitPrice, paid, net))
        ns.Warn(L["turn off 'Never below what I paid' in Settings to allow it."])
        self:HintShiftClick()
        return false
    end

    local duration = self:DurationFor(itemID)

    -- Put back as they were if the game refuses the listing.
    local savedPending = self.pending
    local savedOthers = {}
    if type(rawget(self, "others")) == "table" then
        for key, value in pairs(self.others) do savedOthers[key] = value end
    end

    -- The newest listing is `pending`; the one it takes over from (another
    -- item) waits in `others`, and this item's earlier copy is replaced by
    -- the joined listing below.
    if type(rawget(self, "others")) ~= "table" then self.others = {} end
    if previous then self.others[itemID] = nil end
    if self.pending and self.pending ~= previous then
        self.others[self.pending.itemID] = self.pending
    end

    self.pending = {
        itemID = itemID,
        quantity = quantity,
        unitPrice = unitPrice,
        isCommodity = isCommodity,
        many = many,
        -- Measured against afterwards, so success is verified rather than
        -- inferred from an event that fires for any auction at all.
        postedBefore = ns.Auctions:GetOwnPostedCount(itemID),
        idsBefore = ns.Auctions.GetOwnedIDs and ns.Auctions:GetOwnedIDs(itemID) or nil,
        startedAt = GetTime(),
    }
    SellListSoon()

    -- Joining a listing still being confirmed: measured from before the
    -- first of them, and checked once for all of them, a few seconds after
    -- the last click. A check already out was asked before this listing
    -- existed, so it no longer settles anything: the joined listing is a new
    -- one, not yet being checked, and gets a fresh check of its own. Checks
    -- out for other items carry on.
    if previous then
        local joined = self.pending
        joined.quantity = (previous.quantity or 1) + quantity
        joined.postedBefore = previous.postedBefore
        joined.idsBefore = previous.idsBefore
        joined.many = many or previous.many
        joined.joined = true
    end

    local ok, err
    if isCommodity then
        ok, err = pcall(C_AuctionHouse.PostCommodity, location, duration, quantity, unitPrice)
    else
        -- Buyout only, with no starting bid. Blizzard's own Sell tab does this
        -- whenever Buyout Mode is ticked, and sending bid and buyout as the
        -- same value is the one place our call differed from theirs.
        --
        -- It also means nobody can win the item for less than the price you
        -- were shown, which was the point of matching them in the first place.
        ok, err = pcall(C_AuctionHouse.PostItem, location, duration, quantity,
            nil, unitPrice)
    end

    -- Both calls return needsConfirmation. True means nothing is listed yet:
    -- the game waits for the matching confirm call with the same arguments.
    -- Its own Sell tab asks in a pop-up and sends it from there, but that
    -- pop-up knows nothing of a listing sent from here, so ours never went
    -- up ("did not appear in your auctions", a player's report 2026-11-29).
    -- The player has already said yes with this click, so it is sent now,
    -- inside the same click.
    if ok and err == true then
        if isCommodity then
            ok, err = self.ConfirmWithGame("ConfirmPostCommodity", location, duration, quantity, unitPrice)
        else
            ok, err = self.ConfirmWithGame("ConfirmPostItem", location, duration, quantity, nil, unitPrice)
        end
    end

    -- The listing went down the auction house's throttled channel like any
    -- other request, so our own background requests space themselves out
    -- after it. The read back that confirms it does not wait on it.
    local noteListing = ns.AHQueue.NoteListing or ns.AHQueue.NoteSend
    if noteListing then noteListing(ns.AHQueue) end

    if not ok then
        -- The earlier copies are still up and still to be confirmed.
        self.pending = savedPending
        self.others = savedOthers

        if tostring(err):lower():find("addon") then
            self:MarkBlocked()
        else
            ns.Warn(L.Format("the game refused the listing: %s",
                (tostring(err):gsub("^.-:%d+: ", ""))))
            self:NoteRow("missedAt", itemID)
        end
        return false
    end
    self:NoteRow("missedAt", itemID, false)

    -- The return value is not a success flag. PostCommodity returns false on
    -- a listing that is genuinely created, so reading it as a refusal reports
    -- failure on every successful commodity sale. Only the server's own view
    -- settles this, which is what VerifyPending goes and asks for.
    ns.Print(L.Format("listing %dx %s at %s each",
        quantity, Util.GetItemLabel(itemID), Util.FormatMoney(unitPrice)))
    self:EndAnywayOnce(itemID)

    if ns.CraftedCost then ns.CraftedCost:NotePosted(itemID, unitPrice) end

    -- Nothing of ours competes with a listing that is settling. Verification is
    -- urgent and still gets through; scans and bookkeeping wait.
    ns.AHQueue:Yield(POST_VERIFY_DELAY + 2, L["your listing is going through"])

    -- The auction house is throttled and can take several seconds to reply, so
    -- wait, then ask the server what is actually listed.
    local listing = self.pending
    C_Timer.After(POST_VERIFY_DELAY, function() Posting:VerifyPending(listing) end)
    -- The row's button reads Listing on this very click.
    self:RowChanged(itemID)
    return true
end

--------------------------------------------------------------------------------
-- Price floor
--------------------------------------------------------------------------------

-- How old a scan's cheapest listing may be and still stand in for market
-- value in the price floor.
Posting.FLOOR_LISTED_FRESH = 24 * 3600

--- The cheapest listing (a lone low one left out) from a scan no older than
--- FLOOR_LISTED_FRESH, or nil. For a copy with a random suffix, what its own
--- suffix is listed at, when that was read as lately: a check of the copy
--- reads that suffix alone.
function Posting.ListedRecently(itemID)
    local copy = Posting:ListedCopy(itemID)
    local entry = copy and ns.Prices and ns.Prices.GetSuffixEntry
        and ns.Prices:GetSuffixEntry(itemID, Util.LinkSuffix(copy))
    if entry and time() - (tonumber(entry.seen) or 0) <= Posting.FLOOR_LISTED_FRESH then
        local own = entry.rival or entry.min
        if type(own) == "number" and own > 0 then return own end
    end

    local prices = ns.Prices
    if not (prices and prices.GetTable and prices.LowestListed) then return nil end
    local ok, all = pcall(prices.GetTable, prices)
    local record = ok and type(all) == "table" and all[itemID]
    if type(record) ~= "table" or type(record.seen) ~= "number" then return nil end
    if time() - record.seen > Posting.FLOOR_LISTED_FRESH then return nil end
    local lowest = prices.LowestListed(record)
    if type(lowest) ~= "number" or lowest <= 0 then return nil end
    return lowest
end

--- The lowest price worth listing at, below which something has gone wrong.
--
-- Exists because a bad price is silent and expensive: a scroll worth a silver
-- was once about to be listed at one copper, from an auction house search
-- whose quantity field meant something other than assumed. A guard here does
-- not need to know why the number is wrong, only that it cannot be right.
--
-- @param byHand  the price is one the player typed (the price editor): the
--   fifth-of-market guard stands aside, since selling far under market is
--   then the point. The vendor floor still holds.
-- @return floor, why, kind ("vendor" or "market": which floor it is)
function Posting:GetPriceFloor(itemID, byHand)
    local floor, why, kind = 0, nil, nil

    -- Below what a vendor pays, selling it to a vendor is strictly better.
    -- Remembered for the session: this runs for every line, every second,
    -- at the auction house.
    -- Not for a color the player unticked under "Vendor Price For:".
    local sellPrice = Util.GetVendorSellPrice(itemID)
    if sellPrice and sellPrice > 0 and Posting.VendorPriceFor(itemID) then
        floor, why, kind = sellPrice, L["a vendor pays more than that"], "vendor"
    end

    -- A fifth of market value. Wide enough for a real undercut war, narrow
    -- enough to catch an order of magnitude going missing.
    -- Scans first, so "Prefer TSM Prices" never moves what posting checks.
    local market = not byHand and ((ns.Prices.GetScanValue
        and ns.Prices:GetScanValue(itemID, "market"))
        or ns.Prices:GetValue(itemID, "market"))
    -- Market value moves slowly, so a scan that only saw a few far dearer
    -- listings keeps it high for days. Others listing near this price in a
    -- recent scan says the price is real (the owner, 2026-10-28: a cloak
    -- selling for 55s was refused against a market of 14g).
    local listed = market and Posting.ListedRecently(itemID)
    if listed and listed < market then market = listed end
    if market and market > 0 then
        local fraction = math.floor(market * 0.2)
        if fraction > floor then
            floor, why, kind = fraction, L["that is a fraction of what it normally sells for"], "market"
        end
    end

    if floor < 1 then return nil end
    return floor, why, kind
end

--- Is this price held back only by the fifth-of-market guard? Then the
--- player is asked rather than refused (the owner, 2026-10-31).
--- The usual price is a running average, so it can sit well above today's
--- after prices fall. The vendor floor still refuses. With "Bypass
--- Disallowed Postings" ticked nothing asks: it lists as it would.
function Posting:FarUnderUsual(itemID, price, byHand)
    if byHand or type(price) ~= "number" or self:PostsAnyway() then return false end
    local floor, _, kind = self:GetPriceFloor(itemID)
    if not (floor and kind == "market" and price < floor) then return false end
    local hard = self:GetPriceFloor(itemID, true)
    return not (hard and price < hard)
end

--- Ask before listing a price far under the usual one. Yes lists it with
--- the market guard stood aside, as a typed price is.
function Posting:AskFarUnder(itemID, quantity, price, state)
    self:Confirm(itemID, quantity, price, { state = state, farUnder = true })
    return true
end

--------------------------------------------------------------------------------
-- Confirmation
--------------------------------------------------------------------------------

-- Asked in Tradeskills' own window (UI/PostConfirm.lua), never the game's
-- pop-up: showing that box from an addon leaves it marked as ours, and the
-- game's own next question in it (replace a weapon's enchant, say) is then
-- blocked as "Blackthornes_TS has been blocked from an action only available
-- to the Blizzard UI" (a Spellstone, 2026-11-19). Its List It button
-- is a click, which posting needs.

--- List It in the confirmation.
function Posting:AcceptConfirm(data)
    data = data or self.confirming
    if not data then return end

    self.confirming = nil
    self:EndAsking(data)
    self:Post(data.itemID, data.quantity, data.unitPrice, data.byHand)
end

--- Skip in the confirmation (or Escape, or its close gem).
function Posting:SkipConfirm(data)
    data = data or self.confirming
    self.confirming = nil
    self:EndAsking(data)
    if data then self:PassOver(data.itemID) end
    ns.Print(L["skipped."])
end

--- Show the confirmation for a listing whose price is already settled.
--
-- Four lines, in the player's words: what it normally sells for, the cheapest
-- listing from anyone else, what is about to go up, and the question. Anything
-- more buried the one number that matters.
--
-- @param check what the price check found, or nil when there was none:
--   { state }. state is "fresh" (the auction house answered and had
--   listings), "recent" (answered moments ago), "empty" (answered, nothing
--   listed) or "unavailable" (no answer).
function Posting:Confirm(itemID, quantity, unitPrice, check)
    if self:AskOnRow(itemID, quantity, unitPrice, check) then return end
    self:ShowConfirm(itemID, quantity, unitPrice, self:BuildConfirmText(itemID, quantity, unitPrice, check),
        check and (check.byHand or check.farUnder))
end

--- Ask on the Sell list's own row, not in the box (Quick List, the owner
--- said build it 2026-11-29): List It and Skip on the row, with the market
--- and lowest prices under its name. Only for a click on that row's List,
--- and only the plain question: far under the usual price, a price typed by
--- hand and one under what it cost to make have more to say, so they keep
--- the box. Returns true when the row took it.
function Posting:AskOnRow(itemID, quantity, unitPrice, check)
    if not (type(check) == "table" and check.onRow) or check.farUnder or check.byHand then return false end
    local panel = ns.PostPanel
    if not (panel and panel.CanAskOnRow and panel:CanAskOnRow(itemID)) then return false end

    local unitCost = MadeCostOf(itemID, ns.Cost:FindAnyRecipeForItem(itemID))
    if unitCost and unitPrice < unitCost then return false end

    local marketText, lowestText = self:MarketAndLowest(itemID)
    if check.state == "unavailable" then
        lowestText = L.Format("%s (could not check, last seen)", lowestText)
    end

    local earlier = rawget(self, "asking")
    local asking = { itemID = itemID, quantity = quantity, unitPrice = unitPrice,
        text = L.Format("Market %s. Lowest %s.", marketText, lowestText) }
    self.asking = asking
    self.confirming = asking
    if earlier and earlier.itemID ~= itemID then self:RowChanged(earlier.itemID) end
    self:RowChanged(itemID)
    return true
end

--- The question waiting on this item's row, if any.
function Posting:AskingFor(itemID)
    local asking = rawget(self, "asking")
    if type(asking) == "table" and itemID ~= nil and asking.itemID == itemID then return asking end
    return nil
end

--- Take the row's question down, answered or not.
function Posting:EndAsking(data)
    local asking = rawget(self, "asking")
    if type(asking) ~= "table" or (data ~= nil and data ~= asking) then return end
    self.asking = nil
    if self.confirming == asking then self.confirming = nil end
    self:RowChanged(asking.itemID)
end

--------------------------------------------------------------------------------
-- What a Sell list row says (Quick List, 2026-11-29)
--------------------------------------------------------------------------------
--
-- The news a listing made was in chat only. Now the row's own button reads
-- Checking, Listing, then Listed, and a listing that did not go up says so
-- under the row's name. The chat lines stay. Kept by item, since the list's
-- lines are made again whenever the bags or prices move.

-- How long a row's button reads Listed.
Posting.LISTED_FOR = 3

--- Stamp a row state for an item (`listedAt`, `missedAt`) and redo its row.
--- `on` false clears it.
function Posting:NoteRow(field, itemID, on)
    if not itemID then return end
    if type(rawget(self, field)) ~= "table" then self[field] = {} end
    local had = self[field][itemID] ~= nil
    if on == false then
        if not had then return end
        self[field][itemID] = nil
    else
        self[field][itemID] = GetTime()
    end
    self:RowChanged(itemID)
end

--- One row has something new to say: only that row is drawn again.
function Posting:RowChanged(itemID)
    local panel = ns.PostPanel
    if itemID and panel and panel.RedoRow then pcall(panel.RedoRow, panel, itemID) end
end

--- What this item's row should say now: "asking", "listing", "listed",
--- "checking", "missed", "checked" or nil. Read four times a second by the
--- label ticker, so it never walks the bags.
function Posting:RowState(itemID)
    if not itemID then return nil end
    if self:AskingFor(itemID) then return "asking" end
    if self:PendingFor(itemID) then return "listing" end

    local now = GetTime()
    local listed = rawget(self, "listedAt")
    local at = type(listed) == "table" and listed[itemID]
    if type(at) == "number" and now - at <= Posting.LISTED_FOR then return "listed" end

    local requesting = rawget(self, "requesting")
    if type(requesting) == "table" and (requesting[itemID] or 0) > 0 then return "checking" end
    local ahead = ns.CheckAhead
    if ahead and ahead.IsChecking and ahead:IsChecking(itemID) then return "checking" end

    local missed = rawget(self, "missedAt")
    if type(missed) == "table" and missed[itemID] then return "missed" end

    if ns.Scanner and ns.Scanner.isAuctionHouseOpen and self:IsCheckedForRow(itemID) then return "checked" end
    return nil
end

--- Has the price a click on this row would list at been checked? The plain
--- item's check, or a check of one of its random suffix copies while the
--- box is off (CanListOnClick lists that copy on the click then).
function Posting:IsCheckedForRow(itemID)
    if self:IsFresh(itemID) then return true end
    if self:AsksFirst() then return false end
    local any = rawget(self, "checkedAnySuffix")
    local at = type(any) == "table" and any[itemID]
    return type(at) == "number" and (GetTime() - at) <= FRESH_FOR
end

--- What an item usually sells for and the cheapest listing from someone
--- else, as words for the question before a listing (the box, and the row's
--- own line). Also returns the market figure in copper.
function Posting:MarketAndLowest(itemID)
    local function Money(copper)
        return Util.FormatMoney(copper, { noColor = true })
    end

    -- The auction house's own figure, beside the price the player set. A
    -- random suffix reads its own, when one is kept.
    local copy = self:ListedCopy(itemID)
    local suffixMarket = copy and ns.Prices.GetSuffixValue
        and ns.Prices:GetSuffixValue(itemID, Util.LinkSuffix(copy), "market")
    local market = suffixMarket or (ns.Prices.GetScanValue and ns.Prices:GetScanValue(itemID, "market"))
        or ns.Prices:GetValue(itemID, "market")
    local NONE = L["none"]
    local marketText = (market and market > 0) and Money(market) or NONE

    -- Someone else's cheapest, never the player's own: the price being
    -- competed with. The check has just rewritten it, and an empty auction
    -- house has just cleared it, so nil here really does mean nobody.
    local lowest
    if copy and ns.Prices.GetLinkValue then
        lowest = ns.Prices:GetLinkValue(copy, "rival")
    else
        lowest = ns.Prices:GetValue(itemID, "rival")
    end
    local lowestText = (lowest and lowest > 0) and Money(lowest) or NONE

    -- Only the player's own listings are up: say so, rather than "none"
    -- beside an auction house that plainly has one.
    if lowestText == NONE then
        local own
        if copy and ns.Prices.GetSuffixValue then
            -- A recent look with no rival of this suffix: a listing of it is
            -- the player's. An old one may name someone else's.
            local entry = ns.Prices:GetSuffixEntry(itemID, Util.LinkSuffix(copy))
            local recent = entry and time() - (tonumber(entry.seen) or 0)
                <= (ns.Config:Get("staleAfterSeconds") or 48 * 3600)
            own = recent and not entry.rival and entry.min or nil
        else
            local record = ns.Prices:Get(itemID)
            own = record and record.ownMin
        end
        if own and own > 0 then lowestText = L.Format("%s (yours)", Money(own)) end
    end

    return marketText, lowestText, market
end

--- The confirmation's text, kept apart from the dialog so it can be tested.
function Posting:BuildConfirmText(itemID, quantity, unitPrice, check)
    check = check or {}

    local function Money(copper)
        return Util.FormatMoney(copper, { noColor = true })
    end

    local marketText, lowestText, market = self:MarketAndLowest(itemID)

    -- A lone listing far below the rest is not undercut. Say so, or the
    -- dialog disagrees with the auction house the player is looking at.
    local record = ns.Prices:Get(itemID)
    if record and record.ignoredLow and not self:ListedCopy(itemID) then
        lowestText = L.Format("%s (ignored a lone one at %s)", lowestText, Money(record.ignoredLow))
    end

    if check.state == "unavailable" then
        lowestText = L.Format("%s (could not check, last seen)", lowestText)
    end

    -- The price about to go up is the one number that matters, so it is
    -- drawn in gold to stand out from the two it is being compared with.
    local postingText = ("|c%s%s|r"):format(ns.COLORS.accent, Money(unitPrice))
    if quantity > 1 then
        postingText = L.Format("%s each, %d x %s", postingText, quantity, Util.GetItemLabel(itemID))
    else
        postingText = ("%s, %s"):format(postingText, Util.GetItemLabel(itemID))
    end

    local text = L.Format("Average Market Value: %s\nLowest Market Posting: %s\nPosting at: %s",
        marketText, lowestText, postingText)

    -- The one case worth a fifth line: this listing loses gold. Any
    -- character's recipe, so a bank alt listing the crafter's work is told
    -- as well.
    local recipeID = ns.Cost:FindAnyRecipeForItem(itemID)
    local unitCost = MadeCostOf(itemID, recipeID)

    if unitCost and unitPrice < unitCost then
        text = text .. "\n|cffE5604F" .. L.Format("Below the %s it cost to make.", Money(unitCost)) .. "|r"
    end

    -- Far under the usual price (FarUnderUsual): asked, not refused.
    if check.farUnder then
        text = text .. ("\n|c%s%s|r"):format(ns.COLORS.warn, L["This is far under what it usually sells for."])
    end

    -- A price the player typed: said so, and how far under market it is,
    -- since that guard stood aside for it.
    if check.byHand then
        local under = (market and market > 0 and unitPrice < market)
            and math.floor((market - unitPrice) / market * 100 + 0.5) or 0
        if under >= 1 then
            text = text .. ("\n|c%s%s|r"):format(ns.COLORS.warn, L.Format("Your own price, %d%% under market value.", under))
        else
            text = text .. "\n" .. L["Your own price."]
        end
    end

    return text .. "\n\n" .. L["List it at this price, or skip it."]
end

function Posting:ShowConfirm(itemID, quantity, unitPrice, text, byHand)
    local confirming = { itemID = itemID, quantity = quantity, unitPrice = unitPrice, byHand = byHand or nil }
    self.confirming = confirming

    local ask = ns.PostConfirm
    local shown = ask and ask:Show({
        text = text,
        itemID = itemID,
        data = confirming,
        accept = function(data) Posting:AcceptConfirm(data) end,
        skip = function(data) Posting:SkipConfirm(data) end,
    })
    if not shown then
        self.confirming = nil
        ns.Warn(L["could not open the confirmation dialog; nothing was listed."])
    end
end

--- Search the auction house for one item's price, without listing anything.
--
-- The Post tab offers the whole bag now, and a bag holds things no scan has
-- ever covered: a drop, a gathered stack, something bought this morning. Such
-- a row used to be a dead button beside a tooltip telling the player to go and
-- scan, and on a client that shows no Lua error a button that does nothing
-- looks exactly like a broken one.
--
-- This is the same single-item search the addon already makes immediately
-- before every listing, pointed at the row the player asked about. It never
-- posts: the price lands in the price table and the caller redraws.
--
-- @param onDone  called with (itemID, price, status) once the search settles.
--   status is Scanner's -- "fresh", "recent", "empty", "unavailable" or
--   "superseded". price is nil when nothing is listed and nothing is known.
-- @return true if a search actually went out
function Posting:CheckPrice(itemID, onDone)
    if not itemID then return false end

    local allowed, reason = self:CanPrice()
    if not allowed then
        ns.Print(reason or L["cannot check prices right now"])
        if onDone then onDone(itemID, nil, "unavailable") end
        return false
    end

    ns.Print(L.Format("checking the current price of %s", Util.GetItemLabel(itemID)))

    -- One answer only. A search can settle through the callback, through the
    -- fallback timer, or through both, and reporting twice would redraw the
    -- row underneath a price it had already been drawn with.
    local settled = false

    local function Settle(status)
        if settled then return end
        settled = true

        -- Read the price back after the search, never before. A search that
        -- came back empty has just cleared the rival price, and an empty
        -- auction house is an answer rather than a failure.
        local price = self:GetPostPrice(itemID)

        if onDone then onDone(itemID, price, status) end
    end

    local function OnAnswer(_, _, _, _, _, _, status)
        Settle(status or "fresh")
    end

    C_Timer.After(5, function()
        if settled then return end

        -- The search may still answer after this. It is no longer this
        -- check's answer, so it must not be served as a checked price later.
        ns.Scanner:AbandonItemScan(OnAnswer)

        ns.Warn(L["the price check did not come back."])
        Settle("unavailable")
    end)

    -- quiet: this check says for itself when nothing came back, and the
    -- search's own "using the last known price" is wrong here, with no price.
    local started = ns.Scanner:ScanItem(itemID, OnAnswer,
        { quiet = true, itemKey = self:GetSearchKey(itemID) })

    if not started then Settle("unavailable") end

    return started and true or false
end

--- What one of these cost to make, when `price` is under it and listing at a
--- loss is not allowed; nil when the listing may go ahead on cost.
function Posting:BelowCost(itemID, price)
    if not price or ns.Config:Get("allowPostingAtALoss") == true then return nil end

    -- Any character's recipe, so a bank alt holds back a craft the crafter
    -- mailed it just as the crafter would.
    local recipeID = ns.Cost:FindAnyRecipeForItem(itemID)
    local unitCost = MadeCostOf(itemID, recipeID)

    if unitCost and price < unitCost then return unitCost end
    return nil
end

--- What the last craft of one cost, when "Never below what I paid" is on and
--- `price` brings in less than that after the cut; nil otherwise.
-- @return cost, net
function Posting:BelowCraftedCost(itemID, price)
    if not ns.CraftedCost then return nil end
    return ns.CraftedCost:Refuses(itemID, price)
end

--- Say why a listing at `price` would be refused, before any dialog asks
--- about it. Asking "Do you wish to continue?" and refusing after Yes is the
--- same answer, one click later and after a question it had no use for.
-- @return true when it would be refused (and was said)
function Posting:RefusesEarly(itemID, price, byHand)
    if self:PostsAnyway(itemID) then return false end

    -- Under what a vendor pays, or a fraction of market after a dump.
    local floor, why = self:GetPriceFloor(itemID, byHand)
    if floor and price and price < floor then
        ns.Warn(L.Format("not listing %s at %s: %s. Expected at least %s.",
            Util.GetItemLabel(itemID), Util.FormatMoney(price), why or L["the price looks wrong"],
            Util.FormatMoney(floor)))
        self:HintShiftClick()
        self:PassOver(itemID)
        return true
    end

    -- Under what the materials cost, with selling at a loss turned off.
    local unitCost = self:BelowCost(itemID, price)
    if unitCost then
        ns.Warn(L.Format("not listing %s at %s, the materials cost %s",
            Util.GetItemLabel(itemID), Util.FormatMoney(price), Util.FormatMoney(unitCost)))
        ns.Warn(L["turn on 'Recommend selling at a loss' in Settings to allow it."])
        self:HintShiftClick()
        self:PassOver(itemID)
        return true
    end

    -- Under what the last craft of it cost, with that guard turned on.
    local paid, net = self:BelowCraftedCost(itemID, price)
    if paid then
        ns.Warn(ns.CraftedCost:RefusalText(itemID, price, paid, net) .. ".")
        ns.Warn(L["turn off 'Never below what I paid' in Settings to allow it."])
        self:HintShiftClick()
        self:PassOver(itemID)
        return true
    end

    return false
end

--------------------------------------------------------------------------------
-- Fast listing
--------------------------------------------------------------------------------
--
-- Asked 2026-10-14: "can we speed up the posting speed on the AH instead of
-- waiting 5 seconds". The wait was ours: every click searched for its one
-- item, waited for the answer, then asked Yes or No, and the Yes was the
-- click that listed. Now one search checks every price on the Sell list,
-- and while an item's price is fresh (FRESH_FOR) its click lists it at once.
-- Every guard Post has still runs, and each listing is still read back.

--- Is fast listing on? On unless unticked.
function Posting:FastListing()
    return ns.Config:Get("fastListing") ~= false
end

--- The auction house has just told us what this item sells for.
-- @param itemKey optional: the key searched. A search for one random suffix
--   ("of the Monkey") is not the price of the plain item, so it is not kept.
-- @param quiet true when many items are noted at once (a scan): the rows
--   are not drawn again one by one, since the list is built again anyway.
function Posting:NoteChecked(itemID, itemKey, quiet)
    if not itemID then return end
    -- A question on the row was asked with the prices from before this
    -- check: it comes down, and the next click asks with the new ones.
    if self:AskingFor(itemID) then self:EndAsking() end
    local suffix = type(itemKey) == "table" and tonumber(itemKey.itemSuffix) or 0
    if suffix ~= 0 then
        -- That one suffix's price, kept apart: only the copy with it may be
        -- listed on the click, and only while the box is off.
        if type(rawget(self, "checkedSuffix")) ~= "table" then self.checkedSuffix = {} end
        self.checkedSuffix[itemID .. ":" .. suffix] = GetTime()
        -- By item too, for the row's label (IsCheckedForRow), which must
        -- not walk the bags for the copy's suffix.
        if type(rawget(self, "checkedAnySuffix")) ~= "table" then self.checkedAnySuffix = {} end
        self.checkedAnySuffix[itemID] = GetTime()
        if not quiet then self:RowChanged(itemID) end
        return
    end
    if type(rawget(self, "checkedAt")) ~= "table" then self.checkedAt = {} end
    self.checkedAt[itemID] = GetTime()
    if not quiet then self:RowChanged(itemID) end
end

--- A scan just priced these items (a table keyed by item ID): each counts
--- as checked, so one click or wheel turn lists it at the scan's price
--- while the scan is under ten minutes old, with no search first and no
--- "Click again" (the owner's report, 2026-11-09).
--- @param whole true when the scan read the whole auction house: see
---   NoteWholeScan.
function Posting:NoteScanned(itemIDs, whole)
    if whole == true then self:NoteWholeScan() end
    if type(itemIDs) ~= "table" then return end
    -- What NoteChecked(itemID, nil, true) does, for thousands at once.
    local asking = rawget(self, "asking")
    local asked = type(asking) == "table" and asking.itemID
    if type(asked) == "number" and itemIDs[asked] ~= nil then self:EndAsking() end
    if type(rawget(self, "checkedAt")) ~= "table" then self.checkedAt = {} end
    local checked, now = self.checkedAt, GetTime()
    for itemID in pairs(itemIDs) do
        if type(itemID) == "number" then checked[itemID] = now end
    end
end

--- A scan of the whole auction house just finished. For SCAN_FRESH_FOR
--- (fifteen minutes since 2026-11-23, ten until then, five until
--- 2026-11-14) every price counts as checked, also for an item the scan did
--- not see (nobody is selling it) and for a copy with a random suffix, so
--- a click or wheel turn lists with no second search first (the owner,
--- 2026-11-12). Before, only the items the scan priced
--- were marked, so one nobody else sold cost a search of the list, a
--- search of its own and a "Click again". Kept through closing the auction
--- house: coming back inside fifteen minutes is still inside them.
function Posting:NoteWholeScan()
    self.wholeScanAt = GetTime()
end

--- Did a quick scan or full scan finish in the last fifteen minutes
--- (SCAN_FRESH_FOR)? Read from this session's own mark, and from the saved
--- scan stamp of this realm and faction, so a /reload or a relog inside the
--- fifteen minutes still counts (the quick scan cannot run again then). A
--- sweep that ran to the page limit counts; one cut short does not stamp.
function Posting:ScannedLately()
    local at = rawget(self, "wholeScanAt")
    if type(at) == "number" and (GetTime() - at) <= SCAN_FRESH_FOR then return true end
    local prices = ns.Prices
    if not (prices and prices.GetLastScan) then return false end
    local ok, last = pcall(prices.GetLastScan, prices)
    if not ok or type(last) ~= "number" then return false end
    local age = time() - last
    return age >= 0 and age <= SCAN_FRESH_FOR
end

--- Does a running scan hold listing back? Only one the player asked for.
--- The quiet scan the auction house starts by itself (the auto scan's quick
--- scan) runs behind the player's listing: it used to refuse every click
--- and wheel turn for up to thirty seconds, with "wait for the scan to
--- finish" in chat (the owner's report, 2026-11-09).
function Posting:ScanBlocks()
    local scanner = ns.Scanner
    if not (scanner and scanner.isScanning) then return false end
    return scanner.quickOnly ~= true
end

--- Is the Yes/No box on? Off unless ticked ("Ask Before Listing").
function Posting:AsksFirst()
    return ns.Config:Get("askBeforeListing") == true
end

--- Was the price of the copy that would be listed checked lately? For a
--- copy with a random suffix, that suffix's own search counts.
function Posting:IsFreshCopy(itemID)
    if self:ScannedLately() then return true end
    local key = self:GetSearchKey(itemID)
    if not key then return self:IsFresh(itemID) end
    local checked = rawget(self, "checkedSuffix")
    local at = type(checked) == "table" and checked[itemID .. ":" .. (tonumber(key.itemSuffix) or 0)]
    return type(at) == "number" and (GetTime() - at) <= FRESH_FOR
end

--- Will a click on this row look up the price before it lists? Then the
--- button says Check Price, not List (the owner, 2026-11-14). Read four
--- times a second by the label ticker, so it never walks the bags: a copy
--- with a random suffix is judged by the plain item's check.
function Posting:ClickChecksFirst(itemID)
    if not itemID or not (ns.Scanner and ns.Scanner.isAuctionHouseOpen) then return false end
    if ns.Config:Get("verifyPriceBeforePosting") == false then return false end
    if self:AsksFirst() and not self:FastListing() then return true end
    return not self:IsCheckedForRow(itemID)
end

--- Was this item's price checked recently enough to list on the click?
function Posting:IsFresh(itemID)
    if itemID and self:ScannedLately() then return true end
    local checked = rawget(self, "checkedAt")
    local at = type(checked) == "table" and itemID and checked[itemID]
    return type(at) == "number" and (GetTime() - at) <= FRESH_FOR
end

--- Forget every check: the auction house closed, and prices move while away.
function Posting:ForgetChecks()
    self.passedOver = {}
    self.checkedAt = {}
    self.checkedSuffix = {}
    self.checkedAnySuffix = {}
    self.bulkTried = {}
    self.checkAll = nil
    -- What the rows said goes too: nothing lists away from the auction house.
    self.listedAt, self.missedAt, self.asking = {}, {}, nil
    if ns.CheckAhead and ns.CheckAhead.Stop then ns.CheckAhead:Stop() end
end

--- Passed over for the rest of this visit: its listing was refused at the
--- price the check found, or the player skipped it in the box. Without this
--- the same stack stayed next on the list, so every List Next click and
--- wheel turn refused or asked about it again and nothing after it was ever
--- listed (the owner's report, 2026-11-08). Closing the auction house or setting the item's price
--- by hand gives it another go.
function Posting:PassOver(itemID)
    if not itemID then return end
    if type(rawget(self, "passedOver")) ~= "table" then self.passedOver = {} end
    self.passedOver[itemID] = true
    Posting.changes = (Posting.changes or 0) + 1
end

function Posting:IsPassedOver(itemID)
    local passed = rawget(self, "passedOver")
    return type(passed) == "table" and itemID ~= nil and passed[itemID] == true
end

--- Was this item in a search of the whole list lately? Then one that came
--- back without its price is searched for alone, not asked about again.
function Posting:BulkTried(itemID)
    if self:CheckPending(itemID) then return true end
    local tried = rawget(self, "bulkTried")
    local at = type(tried) == "table" and itemID and tried[itemID]
    return type(at) == "number" and (GetTime() - at) <= FRESH_FOR
end

--- Is a search for the whole list still out for this item: waiting in the
--- queue, or sent and not yet answered? One given up or answered is not.
function Posting:CheckPending(itemID)
    local check = rawget(self, "checkAll")
    if type(check) ~= "table" or not itemID or not (check.wanted and check.wanted[itemID]) then
        return false
    end
    return not check.sentAt or (GetTime() - check.sentAt) <= CHECK_ALL_WAIT
end

--- The cheapest price from someone else in one browse row, or nil when the
--- row cannot say. A row holding one of yours at its lowest price may be
--- yours alone; only your own listings being dearer settles it.
function Posting.RivalFromRow(itemID, price, ownerFlag)
    if type(price) ~= "number" or price <= 0 then return nil end
    if ownerFlag ~= true then return price end

    local own = ns.Auctions and ns.Auctions.GetOwnMinPrice and ns.Auctions:GetOwnMinPrice(itemID) or nil
    if type(own) == "number" and own > price then return price end
    return nil
end

--- Would List Next's click on this line only check prices? The same test
--- PostPanel:ListNext makes before it calls CheckAll, and the same reasons
--- CheckAll would not start, so the button can say so before the click.
function Posting:WouldCheckAll(line, lines)
    if not (line and line.itemID) then return false end
    if not self:FastListing() then return false end
    if self:IsFresh(line.itemID) or self:BulkTried(line.itemID) then return false end
    if ns.Config:Get("verifyPriceBeforePosting") == false then return false end

    local scanner = ns.Scanner
    if not (scanner and scanner.isAuctionHouseOpen) or self:ScanBlocks() then return false end
    if not (Util.HasFunction("C_AuctionHouse.SearchForItemKeys")
            and Util.HasFunction("C_AuctionHouse.MakeItemKey")) then
        return false
    end

    for _, other in ipairs(lines or {}) do
        if other.itemID and not other.link and not self:IsFresh(other.itemID) then return true end
    end
    return false
end

--- Check every price on a list in one search.
--
-- The game's search for several items at once (SearchForItemKeys) answers
-- with the cheapest listing of each, the way Search all does on the Buy
-- view. One request instead of one a listing, and the clicks after it list
-- straight away. Items with a random suffix are left out: one copy's price
-- is not another's.
-- @param opts.quiet  nobody clicked for it (Logic/CheckAhead.lua): it waits
--   its turn behind the player's own requests and says nothing in chat.
-- @return true and how many were asked about, or false and why
function Posting:CheckAll(lines, opts)
    local quiet = type(opts) == "table" and opts.quiet == true
    local scanner = ns.Scanner
    if not (scanner and scanner.isAuctionHouseOpen) then
        return false, L["the auction house must be open"]
    end
    if self:ScanBlocks() then return false, L["wait for the scan to finish"] end
    if not (Util.HasFunction("C_AuctionHouse.SearchForItemKeys")
            and Util.HasFunction("C_AuctionHouse.MakeItemKey")) then
        return false
    end

    local keys, wanted = {}, {}
    for _, line in ipairs(lines or {}) do
        local itemID = line.itemID
        if itemID and not line.link and not wanted[itemID] and not self:IsFresh(itemID) then
            local ok, key = pcall(C_AuctionHouse.MakeItemKey, itemID)
            if ok and type(key) == "table" then
                keys[#keys + 1] = key
                wanted[itemID] = true
            end
            if #keys >= CHECK_ALL_MOST then break end
        end
    end
    if #keys == 0 then return false end

    local check = { wanted = wanted, count = #keys, found = 0, quiet = quiet or nil }
    self.checkAll = check

    ns.AHQueue:Request({
        name = ("price check for %d items"):format(#keys),
        key = "price-check-all",
        priority = quiet and ns.AHQueue.PRIORITY.normal or ns.AHQueue.PRIORITY.urgent,
        expires = 8,
        send = function()
            if rawget(Posting, "checkAll") ~= check then return true end
            -- The player searched while this waited, or their favourites
            -- came up: those results stay on show, and the rows are checked
            -- one at a time instead.
            if quiet and ns.CheckAhead and ns.CheckAhead.KeepsResults
                    and ns.CheckAhead:KeepsResults() then
                Posting.checkAll = nil
                return true
            end
            Posting.sendingCheckAll = true
            local sent = pcall(C_AuctionHouse.SearchForItemKeys, keys, {})
            Posting.sendingCheckAll = nil
            if not sent then
                Posting.checkAll = nil
                if not quiet then ns.Warn(L["the game refused the search"]) end
                return false
            end
            check.sentAt = GetTime()
            -- Tried only once the search really went out: one that waited
            -- in the queue and was given up never asked anything, so the
            -- next click asks again rather than falling to one item at a
            -- time for ten minutes.
            if type(rawget(Posting, "bulkTried")) ~= "table" then Posting.bulkTried = {} end
            local now = GetTime()
            for itemID in pairs(wanted) do Posting.bulkTried[itemID] = now end
            return true
        end,
        onGiveUp = function()
            if rawget(Posting, "checkAll") == check then Posting.checkAll = nil end
        end,
    })

    return true, #keys
end

--- Browse results came in that the scanner did not ask for: read the ones
--- a CheckAll is waiting on. Called from Scanner:OnBrowseResults.
-- @return how many items it found a fresh price for
function Posting:OnCheckResults()
    local check = rawget(self, "checkAll")
    if type(check) ~= "table" or not check.sentAt then return 0 end
    if GetTime() - check.sentAt > CHECK_ALL_WAIT then
        self.checkAll = nil
        return 0
    end
    if not Util.HasFunction("C_AuctionHouse.GetBrowseResults") then return 0 end

    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return 0 end

    -- An item's rows taken together: the cheapest of them, and whether the
    -- game marked that cheapest as holding one of yours.
    local byItem = {}
    for _, row in ipairs(results) do
        local key = type(row) == "table" and row.itemKey
        local itemID = type(key) == "table" and key.itemID
        local price = row and row.minPrice
        if itemID and check.wanted[itemID] and (tonumber(key.itemSuffix) or 0) == 0
                and type(price) == "number" and price > 0 then
            local item = byItem[itemID]
            if not item then
                item = { price = price, owner = row.containsOwnerItem, quantity = 0 }
                byItem[itemID] = item
            elseif price < item.price then
                item.price, item.owner = price, row.containsOwnerItem
            end
            item.quantity = item.quantity + (tonumber(row.totalQuantity) or 0)
        end
    end

    local found = 0
    for itemID, item in pairs(byItem) do
        local rival = self.RivalFromRow(itemID, item.price, item.owner)
        local market = ns.Prices.GetScanValue and ns.Prices:GetScanValue(itemID, "market")
            or ns.Prices:GetValue(itemID, "market")
        local credible = not ns.Prices.IsCredible or ns.Prices.IsCredible(item.price)

        -- Only a price a single search would not read differently: someone
        -- else's, not far under the usual (a lone low one is that search's
        -- to judge), and the item seen before, so there is a usual at all.
        if rival and credible and type(market) == "number" and market > 0
                and rival >= market * CHECK_ALL_FAR_UNDER then
            local own = item.owner == true and ns.Auctions and ns.Auctions.GetOwnMinPrice
                and ns.Auctions:GetOwnMinPrice(itemID) or nil
            -- Recorded as a search the player made would be; the same
            -- reading again (passive capture got there first) is kept once.
            ns.Scanner:RecordPassive(itemID, item.price, item.price, item.quantity, rival, own)
            self:NoteChecked(itemID, nil, true)
            check.wanted[itemID] = nil
            found = found + 1
        end
    end

    if found > 0 then
        check.found = (check.found or 0) + found
        if ns.Persist and ns.Persist.SaveLater then ns.Persist:SaveLater() end
        if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
        if ns.PostPanel and ns.PostPanel.Refresh then pcall(ns.PostPanel.Refresh, ns.PostPanel) end
    end

    check.answeredAt = check.answeredAt or GetTime()

    if not check.told and not check.quiet and (check.found or 0) > 0 then
        check.told = true
        ns.Print(L.Format("checked the prices of %d items. Each click on List all now lists one.", check.found))
    end

    return found
end

--- List this item on this click, without the Yes/No box? Only while its
--- price is fresh, it is not a copy with a random suffix, and the box would
--- not have warned about anything (a listing under what it cost to make).
function Posting:CanListOnClick(itemID, price)
    if not (ns.Scanner and ns.Scanner.isAuctionHouseOpen) then return false end

    -- With the box off, a checked price is all it takes: Post and
    -- RefusesEarly still refuse what the box would have warned about.
    if not self:AsksFirst() then return self:IsFreshCopy(itemID) end

    if not self:FastListing() then return false end
    if not self:IsFresh(itemID) then return false end
    if self:GetSearchKey(itemID) then return false end

    local recipeID = ns.Cost:FindAnyRecipeForItem(itemID)
    local unitCost = MadeCostOf(itemID, recipeID)
    if unitCost and price and price < unitCost then return false end

    return true
end

--- Check the current price, then ask, then post. This is what the buttons call.
--
-- The price check is a real auction house search for this one item, not a
-- reading of the last full scan. A snapshot is minutes old by the time you
-- act on it, and undercutting a price that has since moved lists you above
-- the rival you were trying to beat.
--
-- The search is asynchronous and posting needs a hardware event, so the
-- confirmation click is what actually creates the listing. That ordering is
-- deliberate: search, show the fresh number, and let the click commit it.
-- With "Ask Before Listing" off (the default since 2026-10-28) there is no
-- box: the answer marks the price checked and the next click lists it.
--
-- @param opts.anyway  Shift-click List: this one listing goes up as if
--   "Bypass Disallowed Postings" were ticked (ListAnywayOnce). A plain click
--   on the item ends that.
-- @param opts.row  the click was on the item's own row of the Sell list:
--   with "Ask Before Listing" on, the question shows on that row (AskOnRow).
function Posting:Request(itemID, quantity, unitPrice, opts)
    if type(opts) == "table" and opts.anyway then
        self:ListAnywayOnce(itemID)
    else
        self:EndAnywayOnce(itemID)
    end
    local onRow = type(opts) == "table" and opts.row == true or nil

    -- A click is the player's: prices being checked ahead step aside for it,
    -- and a miss the row was showing is let go.
    if ns.CheckAhead and ns.CheckAhead.StandAside then ns.CheckAhead:StandAside() end
    self:NoteRow("missedAt", itemID, false)

    local allowed, reason = self:CanPost(itemID)
    if not allowed then
        ns.Print(reason or L["cannot post right now"])
        return false
    end

    quantity = quantity or 1

    -- A price the player set in the price editor is the one listed, checked
    -- or not: the check only brings the market figures up to date beside it.
    local chosen = self:GetChosenPrice(itemID)
    if chosen then
        unitPrice = self:NormalisePrice(chosen, ns.Scanner:IsCommodity(itemID))
    end
    unitPrice = unitPrice or self:GetPostPrice(itemID) or 0

    -- Fast listing: the price was checked moments ago, so this click lists
    -- it, read back from the check rather than the number the row was drawn
    -- with. Post refuses anything the box would have (CanPost, the floors,
    -- the costs), and says why.
    local fastPrice = chosen and unitPrice or self:GetPostPrice(itemID) or unitPrice
    if self:CanListOnClick(itemID, fastPrice) then
        if self:FarUnderUsual(itemID, fastPrice, chosen ~= nil) then
            return self:AskFarUnder(itemID, quantity, fastPrice)
        end
        if self:RefusesEarly(itemID, fastPrice, chosen ~= nil) then return false end
        -- "Ask Before Listing" on, and the click was on the row itself: the
        -- question shows there, with List It under the mouse. Prices checked
        -- ahead must not take the question away from a player who asked
        -- for it. List Next and the wheel list on the click, as before.
        if onRow and self:AsksFirst() and self:AskOnRow(itemID, quantity, fastPrice,
                { onRow = true, state = "recent", byHand = chosen ~= nil }) then
            return true
        end
        return self:Post(itemID, quantity, fastPrice, chosen ~= nil) and true or false
    end

    local verify = ns.Config:Get("verifyPriceBeforePosting") ~= false

    if not verify or not ns.Scanner.isAuctionHouseOpen then
        if ns.Scanner.isAuctionHouseOpen and self:FarUnderUsual(itemID, unitPrice, chosen ~= nil) then
            return self:AskFarUnder(itemID, quantity, unitPrice)
        end
        if self:RefusesEarly(itemID, unitPrice, chosen ~= nil) then return false end
        if not self:AsksFirst() and ns.Scanner.isAuctionHouseOpen then
            return self:Post(itemID, quantity, unitPrice, chosen ~= nil) and true or false
        end
        self:Confirm(itemID, quantity, unitPrice, { byHand = chosen ~= nil, onRow = onRow })
        return true
    end

    ns.Print(L.Format("checking the current price of %s", Util.GetItemLabel(itemID)))

    -- Whether an earlier click on this item is still waiting for its check.
    -- Only then is a "recent" answer already on its way to a dialog; the
    -- search still out may be anybody's (a scan's follow-up, a deep scan).
    self.requesting = self.requesting or {}
    local alreadyAsking = (self.requesting[itemID] or 0) > 0
    self.requesting[itemID] = (self.requesting[itemID] or 0) + 1
    -- The row's button reads Checking until the answer is in.
    self:RowChanged(itemID)

    -- A search that never answers must not leave the click doing nothing, so
    -- fall back to the price we already had and say that is what happened.
    local settled = false

    local function Settle(state)
        settled = true
        Posting.requesting[itemID] = math.max(0, (Posting.requesting[itemID] or 1) - 1)

        -- Another search took the slot before this one answered, so the
        -- price was never checked. Verifying is on, so nothing is listed on
        -- an unchecked number; the click is cheap to repeat.
        if state == "superseded" then
            -- Taken over by a newer click on this same item, whose check is
            -- still out and will bring up the dialog itself. Saying "click
            -- it again" then was wrong, with the dialog about to appear.
            if (Posting.requesting[itemID] or 0) > 0 then return end

            ns.Print(L.Format("the price check for %s was interrupted by another search; nothing was listed. Click it again.",
                Util.GetItemLabel(itemID)))
            return
        end

        -- The auction house closed while the check was out. A listing can
        -- only be made there, and a confirm popping up after walking away
        -- asks about something that cannot happen.
        if ns.Scanner.isAuctionHouseOpen == false then
            ns.Print(L.Format("the auction house closed before the price check for %s came back; nothing was listed.",
                Util.GetItemLabel(itemID)))
            return
        end

        -- A second click while this item's search is still out. That search
        -- will bring up the dialog when it answers; showing one now would be
        -- at the price from before the check, and then a second dialog for
        -- the same item would follow it.
        if state == "recent" and alreadyAsking then
            local pending = ns.Scanner.pendingItem
            if pending and pending.itemID == itemID then return end
        end

        -- Read the price back after the check, never before. A search that
        -- found nothing has just cleared the rival price, and this is where
        -- that becomes a listing at market value instead of an undercut of
        -- a seller who is not there.
        local price = self:GetPostPrice(itemID) or unitPrice
        if chosen then price = unitPrice end

        -- A price the listing step will refuse (under what a vendor pays, a
        -- fraction of market after a rival's dump, or under what it cost to
        -- make) is said now rather than after Yes. Far under the usual
        -- price alone is asked about instead, box or no box.
        if self:FarUnderUsual(itemID, price, chosen ~= nil) then
            self:AskFarUnder(itemID, quantity, price, state)
            return
        end
        if self:RefusesEarly(itemID, price, chosen ~= nil) then return end

        -- With the box off the check's answer has no click left to list
        -- with, so it is kept as checked and the next click lists it.
        if not self:AsksFirst() then
            self:NoteChecked(itemID, self:GetSearchKey(itemID))
            ns.Print(L.Format("checked the price of %s. Click again to list it.", Util.GetItemLabel(itemID)))
            return
        end

        self:Confirm(itemID, quantity, price, { state = state, byHand = chosen ~= nil, onRow = onRow })
    end

    -- Whatever the answer led to, the row says it now.
    local function Proceed(state)
        if settled then return end
        Settle(state)
        Posting:RowChanged(itemID)
    end

    local function OnAnswer(_, _, _, _, _, _, status)
        Proceed(status or "fresh")
    end

    C_Timer.After(5, function()
        if settled then return end

        -- The search can still answer for up to three more seconds. By then
        -- the confirm is up at the last known price, so that answer is not
        -- this click's any more: no second warning when it gives up, and not
        -- a "recent" check that would let the next click skip searching.
        ns.Scanner:AbandonItemScan(OnAnswer)

        if ns.Scanner.isAuctionHouseOpen == false then
            Proceed("closed")
            return
        end

        ns.Warn(L["the price check did not come back; using the last known price."])
        Proceed("unavailable")
    end)

    local started = ns.Scanner:ScanItem(itemID, OnAnswer, { itemKey = self:GetSearchKey(itemID) })

    if not started then
        Proceed("unavailable")
    end

    return true
end

--------------------------------------------------------------------------------
-- Verification
--------------------------------------------------------------------------------

--- Ask what we actually own, rather than guessing from the absence of an event.
-- @param target the listing whose timer ran; the newest when not given.
function Posting:VerifyPending(target)
    target = target or self.pending
    if not target or target.verifying then return end

    -- Another copy was listed since this timer was set: it replaced this one,
    -- and that listing's own timer checks them both.
    if not self:IsPending(target) then return end
    if GetTime() - (target.startedAt or 0) < POST_VERIFY_DELAY - 0.05 then return end

    -- A read of your auctions that went out after this listing was made,
    -- and is still being looked at, settles this one as it stands: no wait
    -- for a newer listing's, and no second read.
    local out = self:ReadOutSince(target)

    -- A newer listing whose own read back is moments away reads this one
    -- too (a read settles every listing made before it went out), so a run
    -- of quick listings costs one request, not one each.
    local share = not out and self:ShareVerify(target)
    if share then
        C_Timer.After(share, function() Posting:VerifyPending(target) end)
        return
    end

    -- An attempt older than this has already given up; leaving it in place lets
    -- an unrelated auction be mistaken for it.
    if (GetTime() - (target.startedAt or 0)) > 60 then
        self:DropPending(target)
        return
    end

    target.verifying = true

    -- Readings from a query sent before this listing existed must not settle
    -- it: a read-back still running from another item's check would report
    -- this one as missing. It waits for the next query to go out
    -- (Auctions:ScheduleConfirm clears this), and other items' checks run on.
    target.awaiting = true

    -- A newer listing's read is already asked for: it goes out after this
    -- listing was made, so it settles this one too, and no second read is
    -- spent. Out already, it is good for this one as it stands.
    local riding = self:NewerVerifying(target)
    if out then
        target.awaiting = nil
    elseif riding then
        target.awaiting = riding.awaiting
    else
        ns.Auctions:Refresh({ priority = ns.AHQueue.PRIORITY.urgent, force = true })
    end

    -- This listing's own give-up: another listing being verified when the
    -- timer runs is not this one, and must not be settled by it.
    local token = target

    -- Refresh reads the answer back itself once the query goes out, so this is
    -- no longer the thing that settles a listing: it is the backstop for a query
    -- that never went out at all, which is the one case where "could not tell"
    -- is the honest answer. It has to outlast the queue's own wait, or a slow
    -- send gets reported as a failure while the reading is still on its way.
    local function GiveUp()
        if not (Posting:IsPending(token) and token.verifying) then return end
        -- A second query asked for (Auctions:ReadOwned, lookedAgain) gets
        -- its own full wait.
        local left = token.lookedAgainAt and (token.lookedAgainAt + VERIFY_GIVE_UP - GetTime())
        if left and left > 0.05 then
            C_Timer.After(left, GiveUp)
            return
        end
        Posting:ResolvePending(nil, nil, token)
    end
    C_Timer.After(VERIFY_GIVE_UP, GiveUp)
end

--- Did a read of your auctions go out after this listing was made, with
--- its answers still being read (Auctions.sentAt, Auctions.READ_FOR)? Then
--- it settles this listing too. A little short of the last reading, so one
--- that joins late is not called missing by a reading already under way.
function Posting:ReadOutSince(target)
    local Auctions = ns.Auctions
    local sentAt = Auctions and rawget(Auctions, "sentAt")
    local span = Auctions and rawget(Auctions, "READ_FOR")
    if type(sentAt) ~= "number" or type(span) ~= "number" then return false end
    if sentAt <= (target.startedAt or 0) then return false end
    return (GetTime() - sentAt) < span - 1.5
end

--- How long this listing's read back should wait for a newer listing's,
--- or nil to read now.
function Posting:ShareVerify(target)
    local now = GetTime()
    local latest = (target.startedAt or 0) + POST_VERIFY_DELAY + VERIFY_SHARE_MOST
    if now >= latest then return nil end

    local due
    for _, other in ipairs(self:AllPending()) do
        if other ~= target and not other.verifying
                and (other.startedAt or 0) > (target.startedAt or 0) then
            local at = (other.startedAt or 0) + POST_VERIFY_DELAY
            if at > now and at - now <= VERIFY_SHARE and (not due or at > due) then due = at end
        end
    end
    if not due then return nil end

    -- Just after the newer one's, so its read is the one queued.
    return math.min(due, latest) - now + 0.05
end

--- A listing made after this one whose read back is already asked for.
function Posting:NewerVerifying(target)
    for _, other in ipairs(self:AllPending()) do
        if other ~= target and other.verifying
                and (other.startedAt or 0) > (target.startedAt or 0) then
            return other
        end
    end
end

--- Called once the owned-auction list has been re-read.
-- @param posted number now listed, or nil if that could not be determined
-- @param appeared true when a listing of the item not there before was seen
-- @param target the listing settled; the newest when not given
function Posting:ResolvePending(posted, appeared, target)
    local pending = target or self.pending
    if not pending then return end

    self:DropPending(pending)

    -- Several auctions in one go, from one click (CanPostMany) or copies
    -- listed back to back: how many went up. One of several from one click
    -- means the auction house took only the first, so the rest go one per
    -- click. A commodity's quantity is one auction, so it is not counted.
    local several = (pending.quantity or 1) > 1 and not pending.isCommodity
    local gained = posted and (posted - (pending.postedBefore or 0)) or 0
    local refused = false
    if pending.many and not pending.joined and posted and pending.idsBefore
        and gained < pending.quantity and gained <= 1 then
        if type(self.manyRefused) ~= "table" then self.manyRefused = {} end
        self.manyRefused[pending.itemID] = true
        refused = true
    end

    -- What went up, for Keep in stock's sell-out raise (Logic/SellOut.lua).
    local went
    if several and posted and gained >= pending.quantity then went = pending.quantity
    elseif several and posted and gained > 0 then went = gained
    elseif not several and posted and (appeared or posted > (pending.postedBefore or 0)) then
        went = pending.quantity or 1
    end
    if went and ns.SellOut then
        pcall(ns.SellOut.NotePosted, ns.SellOut, pending.itemID, went, Posting:DurationFor(pending.itemID))
    end
    if went and ns.SaleTotal then
        -- The drawer's Sale Total counts up by what this listing should bring in.
        pcall(ns.SaleTotal.NoteListed, ns.SaleTotal, pending.itemID, went, pending.unitPrice)
    end
    if went and ns.StatsLog then
        -- A commodity goes up as one auction, however many units it holds.
        pcall(ns.StatsLog.NotePosted, ns.StatsLog, pending.itemID, pending.isCommodity and 1 or went)
    end
    -- The row says so too (RowState): Listed, or that it did not go up.
    if went then
        self:NoteRow("listedAt", pending.itemID)
    elseif posted and not (posted > 0 and not pending.idsBefore) then
        self:NoteRow("missedAt", pending.itemID)
    end

    if several and posted and gained >= pending.quantity then
        ns.Print(L.Format("listed %d x %s", pending.quantity, Util.GetItemLabel(pending.itemID)))

    elseif several and posted and posted > 0 and not pending.idsBefore then
        -- Measured against last visit's count (see below), so a shortfall
        -- may only be listings that sold since. Nothing is concluded from it.
        ns.Print(L.Format("%s: you have %d listed now. This was the first check since the auction house opened, so the new listings could not be told apart from older ones.",
            Util.GetItemLabel(pending.itemID), posted))

    elseif several and posted and gained > 0 then
        ns.Print(L.Format("listed %d of %d x %s.", gained, pending.quantity, Util.GetItemLabel(pending.itemID)))
        if refused then
            ns.Print(L["the auction house took one at a time, so the rest go up one per click."])
        end

    elseif posted and (appeared or posted > (pending.postedBefore or 0)) then
        ns.Print(L.Format("listed %s", Util.GetItemLabel(pending.itemID)))

    elseif posted and posted > 0 and not pending.idsBefore then
        -- Listed before your auctions had been read this visit, so the count
        -- it is measured against is from last time. Listings that sold since
        -- then made a good listing read as missing. What is there can only be
        -- reported, not told apart.
        ns.Print(L.Format("%s: you have %d listed now. This was the first check since the auction house opened, so the new listing could not be told apart from older ones.",
            Util.GetItemLabel(pending.itemID), posted))

    elseif posted then
        -- The server answered and it is not there: it genuinely did not go up.
        ns.Warn(L.Format("%s did not appear in your auctions.",
            Util.GetItemLabel(pending.itemID)))
        if pending.many and not pending.joined then
            ns.Warn(L["listing several at once may not work here, so the next click lists one."])
        else
            ns.Warn(L["the auction house may be refusing listings; try Blizzard's own Sell tab."])
        end
    else
        ns.Warn(L["could not tell whether that listing went up. Check your Auctions tab"])
    end

    if ns.UI then
        ns.UI:RefreshActiveTab()
        ns.UI:UpdatePostButton()
    end
end

--- A gear listing with copper in its price that did not go up.
--- Forever takes copper on gear (tried in game 2026-11-16), and the owner
--- asked (2026-11-19) that gear always lists to the copper, so a miss never
--- switches to whole silver: one missed listing, often only a slow or
--- misread auctions list, had rounded every gear price after it up to a
--- silver for the rest of the session. Always false; the caller warns as
--- for any other miss. `Util.wholeSilverOnly` stays for the tests only.
function Posting:FallBackToWholeSilver(pending)
    return false
end

--- Sample the auction house throttle over a few seconds.
--
-- Posting blocks while the throttle says it is busy, so if this client never
-- reports ready that block is a bug on our side rather than a real wait.
ns.RegisterCommand("throttle", L["check how often the auction house is ready for requests"], function()
    ns.AHQueue:Report()

    if not ns.Util.HasFunction("C_AuctionHouse.IsThrottledMessageSystemReady") then
        ns.Print("the game gives no busy signal here; requests are just spaced out over time.")
        return
    end

    ns.Print("watching whether the auction house is busy for 10s...")

    local samples, ready = 0, 0

    local ticker
    ticker = C_Timer.NewTicker(0.5, function()
        samples = samples + 1

        local ok, isReady = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
        if ok and isReady then ready = ready + 1 end

        if samples >= 20 then
            ticker:Cancel()

            ns.Print(("the auction house was ready %d of %d times over 10s."):format(ready, samples))

            if ready == 0 then
                ns.Warn("never ready, so posting would always be blocked. Please report this so the addon stops waiting on it.")
            end
        end
    end)
end)

--- Attempt one listing and report every step, including the raw return value.
--
-- Exists because "prints a message but nothing happens" has several different
-- causes that look identical from the chat frame: the call being refused, the
-- call succeeding but the server dropping it, or the listing genuinely being
-- created and the addon failing to notice.
ns.RegisterCommand("posttest", L["try one listing and show every step: /bts posttest [name]"], function(args)
    local line

    if args and args ~= "" then
        local needle = args:lower()

        for _, candidate in ipairs(ns.Posting:GetPostable({ includeAll = true })) do
            if (candidate.label or ""):lower():find(needle, 1, true) then
                line = candidate
                break
            end
        end

        if not line then
            ns.Print(("nothing sellable matching '%s'."):format(args))
            return
        end
    else
        line = ns.Posting:GetNextPostable({ includeAll = true })
    end

    if not line then
        ns.Print("nothing in your bags with a known price to test with.")
        return
    end

    local itemID, quantity, unitPrice = line.itemID, line.postQuantity, line.unitPrice

    ns.Print("posttest build 3")
    ns.Print(("posttest: %s x%d at %s"):format(
        Util.GetItemLabel(itemID), quantity, Util.FormatMoney(unitPrice)))

    local allowed, reason = ns.Posting:CanPost()
    ns.PrintRaw(("  can post: %s%s"):format(tostring(allowed),
        allowed and "" or (" (" .. tostring(reason) .. ")")))
    ns.PrintRaw(("  throttled: %s"):format(tostring(ns.Posting:IsThrottled())))

    local sellable, available = ns.Posting:GetSellInfo(itemID)
    ns.PrintRaw(("  sellable: %s, available: %s"):format(
        tostring(sellable), tostring(available)))

    local isCommodity = ns.Scanner:IsCommodity(itemID)
    ns.PrintRaw(("  commodity: %s"):format(tostring(isCommodity)))

    -- The value we compare against. A status that reads 2 while the enum
    -- calls Commodity something else would classify everything wrongly.
    if Enum and Enum.ItemCommodityStatus then
        local names = {}
        for key, value in pairs(Enum.ItemCommodityStatus) do
            names[#names + 1] = ("%s=%s"):format(tostring(key), tostring(value))
        end
        table.sort(names)
        ns.PrintRaw(("  enum: %s"):format(table.concat(names, " ")))
    else
        ns.PrintRaw("  enum: Enum.ItemCommodityStatus missing")
    end

    -- Where that answer comes from. If these functions are missing, every
    -- item reads as "not a commodity" and the wrong post call gets used.
    -- The usage message says this takes an "item", which could be an ID, a
    -- link, or an ItemLocation. Rather than guess again, try each and report
    -- which one the client accepts.
    if Util.HasFunction("C_AuctionHouse.GetItemCommodityStatus") then
        local bagID, slotID = FindInBags(itemID)

        local candidates = {
            { "itemID", itemID },
            { "link", select(2, pcall(C_Item.GetItemInfo, itemID)) },
            { "location", bagID and MakeLocation(bagID, slotID) },
            { "itemKey", Util.HasFunction("C_AuctionHouse.MakeItemKey")
                and select(2, pcall(C_AuctionHouse.MakeItemKey, itemID)) or nil },
        }

        for _, candidate in ipairs(candidates) do
            local label, value = candidate[1], candidate[2]

            if value == nil then
                ns.PrintRaw(("  status(%s): not available"):format(label))
            else
                local statusOk, status = pcall(C_AuctionHouse.GetItemCommodityStatus, value)

                ns.PrintRaw(("  status(%s): ok=%s value=%s"):format(
                    label, tostring(statusOk),
                    tostring(status):gsub("Usage:.*", "Usage omitted")))
            end
        end
    end

    local bag, slot = FindInBags(itemID)
    local location = bag and MakeLocation(bag, slot)
    ns.PrintRaw(("  bag %s slot %s, location: %s"):format(
        tostring(bag), tostring(slot), location and "made" or "nil"))

    if not location then return end

    -- What the auction house itself says about this exact slot, before we
    -- ask it to list anything.
    if Util.HasFunction("C_AuctionHouse.IsSellItemValid") then
        local validOk, valid, err = pcall(C_AuctionHouse.IsSellItemValid, location, true)
        ns.PrintRaw(("  IsSellItemValid: ok=%s valid=%s err=%s"):format(
            tostring(validOk), tostring(valid), tostring(err)))
    end

    if Util.HasFunction("C_AuctionHouse.GetAvailablePostCount") then
        local countOk, postable = pcall(C_AuctionHouse.GetAvailablePostCount, location)
        ns.PrintRaw(("  GetAvailablePostCount: ok=%s value=%s"):format(
            tostring(countOk), tostring(postable)))
    end

    -- The two deposit calls do not agree on their first argument: the
    -- commodity one takes an item ID, the item one takes a location.
    local depositFn = isCommodity and "CalculateCommodityDeposit" or "CalculateItemDeposit"
    if Util.HasFunction("C_AuctionHouse." .. depositFn) then
        local subject = isCommodity and itemID or location

        local depOk, deposit = pcall(C_AuctionHouse[depositFn], subject,
            ns.Config:Get("postDuration") or 2, quantity)

        ns.PrintRaw(("  %s: ok=%s value=%s"):format(
            depositFn, tostring(depOk),
            tostring(deposit):gsub("Usage:.*", "Usage omitted")))
    end

    local before = ns.Auctions:GetOwnPostedCount(itemID)
    ns.PrintRaw(("  listed before: %d"):format(before))

    local duration = ns.Config:Get("postDuration") or 2

    local ok, returned
    if isCommodity then
        ok, returned = pcall(C_AuctionHouse.PostCommodity, location, duration, quantity, unitPrice)
    else
        ok, returned = pcall(C_AuctionHouse.PostItem, location, duration, quantity, unitPrice, unitPrice)
    end

    -- The distinction that matters: an error means the call was refused, a
    -- false return means the auction house declined, and nil usually means
    -- it accepted.
    ns.PrintRaw(("  call: ok=%s  returned=%s (%s)"):format(
        tostring(ok), tostring(returned), type(returned)))

    C_Timer.After(4, function()
        ns.Auctions:Refresh()

        C_Timer.After(2, function()
            local after = ns.Auctions:GetOwnPostedCount(itemID)

            ns.PrintRaw(("  listed after: %d"):format(after))

            if after > before then
                ns.Print("|cff4FD18Bthe listing was created.|r")
            else
                ns.Print("|cffE5604Fnothing was listed, the server refused it.|r")
            end
        end)
    end)
end)

--- Ask the client what arguments its auction functions expect.
--
-- A call with no arguments fails with a usage string naming the real
-- signature. That is how the commodity-status call was found to want an
-- ItemLocation rather than an item ID, after three wrong guesses.
--
-- Creates nothing: every call here is designed to fail.
ns.RegisterCommand("sig", L["show which auction functions this version of the game has"], function()
    -- PostItem and PostCommodity are deliberately absent. Calling them at all
    -- outside a real click trips "Interface action failed because of an
    -- AddOn", so probing their signature costs a scary red error for a string
    -- we already have: PostItem(item, duration, quantity [, bid, buyout]).
    local names = {
        "CalculateItemDeposit", "CalculateCommodityDeposit",
        "GetItemCommodityStatus", "IsSellItemValid", "GetAvailablePostCount",
        "MakeItemKey", "IsThrottledMessageSystemReady",
    }

    ns.Print("auction functions")

    -- The Classic posting path, which may be what item auctions still want.
    local legacy = {}
    for _, name in ipairs({ "StartAuction", "ClickAuctionSellItemButton",
        "GetAuctionSellItemInfo", "CalculateAuctionDeposit", "PickupContainerItem" }) do
        local present = type(_G[name]) == "function"
            or (name == "PickupContainerItem" and C_Container
                and type(C_Container.PickupContainerItem) == "function")

        legacy[#legacy + 1] = ("%s=%s"):format(name, present and "yes" or "no")
    end
    ns.PrintRaw(("  |cffC8A44Dold-style|r %s"):format(table.concat(legacy, " ")))

    for _, name in ipairs(names) do
        if not Util.HasFunction("C_AuctionHouse." .. name) then
            ns.PrintRaw(("  %s: |cffE5604Fmissing|r"):format(name))
        else
            local ok, err = pcall(C_AuctionHouse[name])

            if ok then
                ns.PrintRaw(("  %s: accepted no arguments"):format(name))
            else
                -- The usage line is the part worth reading; the file and line
                -- prefix is noise.
                local usage = tostring(err)
                    :gsub("^.-Usage:%s*", "")
                    :gsub("^.-:%d+:%s*", "")

                ns.PrintRaw(("  |cffC8A44D%s|r: %s"):format(name, usage))
            end
        end
    end
end)

--- Try one specific PostItem argument shape, and report whether it listed.
--
-- Blizzard's own Sell tab lists this item; our call with apparently the same
-- data is refused. So the difference is in how the arguments are passed, and
-- guessing has already been wrong twice. This walks the plausible shapes one
-- click at a time.
--
-- A slash command counts as a hardware event, which is why this can post at
-- all. It stops as soon as one works.
local POST_VARIANTS = {
    { name = "bid nil, buyout set",
      build = function(price) return nil, price end },

    { name = "bid = buyout",
      build = function(price) return price, price end },

    { name = "bid only, no buyout",
      build = function(price) return price, nil end },

    { name = "bid 1c under buyout",
      build = function(price) return math.max(1, price - 1), price end },

    { name = "no prices at all",
      build = function() return nil, nil end },

    { name = "the old Classic way: sell slot, then StartAuction",
      legacy = true,
      build = function(price) return price, price end },
}

--- The Classic way: put the item in the auction slot, then start the auction.
--
-- Forever is Classic content on the modern API, and the two posting paths may
-- not have been unified. Commodities demonstrably work through PostCommodity;
-- item auctions may still expect this.
local function TryLegacyPost(bagID, slotID, bid, buyout, duration)
    local missing = {}

    for _, name in ipairs({ "ClickAuctionSellItemButton", "StartAuction" }) do
        if type(_G[name]) ~= "function" then missing[#missing + 1] = name end
    end

    local pickup = C_Container and C_Container.PickupContainerItem or _G.PickupContainerItem
    if type(pickup) ~= "function" then missing[#missing + 1] = "PickupContainerItem" end

    if #missing > 0 then
        return false, "this version of the game has no " .. table.concat(missing, ", ")
    end

    -- Anything already on the cursor would be put into the slot instead.
    pcall(ClearCursor)

    local pickedUp = pcall(pickup, bagID, slotID)
    if not pickedUp then
        pcall(ClearCursor)
        return false, "could not pick the item up"
    end

    local clicked = pcall(ClickAuctionSellItemButton)
    if not clicked then
        pcall(ClearCursor)
        return false, "could not place it in the auction slot"
    end

    local ok, err = pcall(StartAuction, bid, buyout, duration)

    -- Whatever happened, do not leave the item stuck to the cursor.
    pcall(ClearCursor)

    if not ok then
        return false, tostring(err):gsub("^.-:%d+: ", "")
    end

    return true
end

ns.RegisterCommand("posttry", L["try one way of calling PostItem: /bts posttry <n> [name]"], function(args)
    local index, needle = (args or ""):match("^(%d+)%s*(.*)$")
    index = tonumber(index)

    if not index or not POST_VARIANTS[index] then
        ns.Print("ways to try:")
        for i, variant in ipairs(POST_VARIANTS) do
            ns.PrintRaw(("  |cffC8A44D/bts posttry %d|r  %s"):format(i, variant.name))
        end
        ns.PrintRaw("  add part of an item name to choose what to list.")
        return
    end

    local line
    for _, candidate in ipairs(ns.Posting:GetPostable({ includeAll = true })) do
        if needle == "" or (candidate.label or ""):lower():find(needle:lower(), 1, true) then
            if not ns.Scanner:IsCommodity(candidate.itemID) then
                line = candidate
                break
            end
        end
    end

    if not line then
        ns.Print("no item auction in your bags matching that. Commodities already work.")
        return
    end

    local itemID, quantity, price = line.itemID, line.postQuantity, line.unitPrice

    local bagID, slotID = FindInBags(itemID)
    local location = bagID and MakeLocation(bagID, slotID)
    if not location then
        ns.Warn(L["could not find that item in your bags"])
        return
    end

    local variant = POST_VARIANTS[index]
    local bid, buyout = variant.build(price)
    local duration = ns.Config:Get("postDuration") or 2

    ns.Print(("posttry %d (%s): %s x%d, bid=%s buyout=%s duration=%s"):format(
        index, variant.name, Util.GetItemLabel(itemID), quantity,
        tostring(bid), tostring(buyout), tostring(duration)))

    local before = ns.Auctions:GetOwnPostedCount(itemID)

    if variant.legacy then
        local worked, why = TryLegacyPost(bagID, slotID, bid, buyout, duration)
        ns.PrintRaw(("  old-style call: %s%s"):format(
            tostring(worked), why and (": " .. why) or ""))
    else
        local ok, returned = pcall(C_AuctionHouse.PostItem, location, duration, quantity, bid, buyout)
        ns.PrintRaw(("  call: ok=%s returned=%s"):format(tostring(ok), tostring(returned)))
    end

    C_Timer.After(4, function()
        ns.Auctions:Refresh()

        C_Timer.After(2, function()
            local after = ns.Auctions:GetOwnPostedCount(itemID)

            if after > before then
                ns.Print(("|cff4FD18Bway %d worked: %s.|r"):format(index, variant.name))
                ns.Print("report which number worked so it can be made the default.")
            else
                ns.Print(("|cffE5604Fway %d did not list.|r Try the next one."):format(index))
            end
        end)
    end)
end)

--- Watch what Blizzard's own Sell tab passes when a listing succeeds.
--
-- Six argument shapes have now failed while the default UI lists the same item
-- without complaint, so the difference is something not being guessed. Rather
-- than try a seventh, hook the call and read the arguments off a posting that
-- actually works.
--
-- hooksecurefunc observes without replacing, so Blizzard's call is unaffected
-- and nothing here can taint it.
ns.RegisterCommand("watchpost", L["show what Blizzard's Sell tab sends when you post"], function()
    if Posting.watching then
        ns.Print("already watching. Post something with Blizzard's Sell tab.")
        return
    end

    local function Describe(value)
        if type(value) ~= "table" then return tostring(value) end

        -- An ItemLocation prints as a table; the bag and slot are the point.
        local ok, bagID, slotID = pcall(value.GetBagAndSlot, value)
        if ok and bagID then
            return ("location(bag %s slot %s)"):format(tostring(bagID), tostring(slotID))
        end

        local keyOk, itemID = pcall(function() return value.itemID end)
        if keyOk and itemID then
            return ("itemKey(%s)"):format(tostring(itemID))
        end

        return "table"
    end

    local function Log(label, ...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[#parts + 1] = ("%d=%s"):format(i, Describe((select(i, ...))))
        end

        ns.Print(("|cff4FD18B%s|r %s"):format(label, table.concat(parts, "  ")))
    end

    local hooked = {}

    if C_AuctionHouse then
        for _, name in ipairs({ "PostItem", "PostCommodity", "SetSellItem" }) do
            if type(C_AuctionHouse[name]) == "function" then
                hooksecurefunc(C_AuctionHouse, name, function(...)
                    Log("C_AuctionHouse." .. name, ...)
                end)
                hooked[#hooked + 1] = name
            end
        end
    end

    for _, name in ipairs({ "StartAuction", "ClickAuctionSellItemButton" }) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, function(...) Log(name, ...) end)
            hooked[#hooked + 1] = name
        end
    end

    if #hooked == 0 then
        ns.Warn("nothing to watch; this version of the game has none of the posting functions.")
        return
    end

    Posting.watching = true

    ns.Print(("watching: %s"):format(table.concat(hooked, ", ")))
    ns.Print("now post an item with Blizzard's own Sell tab, and report what prints.")
end)
