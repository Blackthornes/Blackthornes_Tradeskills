-- Blackthornes Tradeskills -- Data/Vendor.lua
-- What a vendor will sell you, and for how much.
--
-- On a Classic-era realm this matters more than it looks. Thread, vials, and
-- similar reagents cost a few copper from any trade goods vendor, and people
-- routinely list them on the auction house for many times that. Pricing those
-- reagents from auction data alone either inflates the craft cost or, when
-- nothing is listed at all, marks the recipe unpriceable and hides it.
--
-- Prices are learned by watching merchants, and until a merchant has been seen
-- selling something, Data/VendorPrices.lua says what Classic's vendors charge
-- for it. A player who has never stood at a trade goods vendor still gets vials
-- and thread costed at the shop price instead of the auction house's (a player's
-- report, 2026-10-02). What a merchant is seen charging always wins.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Vendor = ns.NewModule("Vendor")

local Util = ns.Util

--------------------------------------------------------------------------------
-- Storage
--------------------------------------------------------------------------------

-- Vendor prices are fixed and identical everywhere, so this is account-wide
-- rather than per realm.
function Vendor:GetTable()
    if not ns.db then return {} end

    ns.db.vendorPrices = ns.db.vendorPrices or {}
    return ns.db.vendorPrices
end

--------------------------------------------------------------------------------
-- Bartering (a Legacy perk)
--------------------------------------------------------------------------------

-- Bartering takes 5% a rank off what every vendor charges in gold
-- (Logic/Legacy.lua). The shipped prices are full price, so they take
-- today's discount. A price seen at a merchant already had the discount of
-- that moment, kept beside it as `off` (never rename it), so it is moved to
-- today's: seen at 10% off and now with no ranks, it goes back up. A price
-- seen before `off` was kept, or while the perks could not be read yet, is
-- left as seen, so a discount is never taken twice. Vendors' payouts for
-- what you sell do not change.

--- How much less vendors charge now, 0 to 0.1, and whether it is known.
function Vendor:Discount()
    local legacy = ns.Legacy
    if not (legacy and legacy.VendorDiscount and legacy.Known) then return 0, false end
    local okKnown, known = pcall(legacy.Known, legacy)
    if not (okKnown and known) then return 0, false end
    local ok, off = pcall(legacy.VendorDiscount, legacy)
    if not ok or type(off) ~= "number" or off < 0 or off >= 1 then return 0, true end
    return off, true
end

local function Round(copper)
    return math.max(1, math.floor(copper + 0.5))
end

--- A full shop price (the shipped data's) with today's discount.
function Vendor:Discounted(price)
    if type(price) ~= "number" or price <= 0 then return price end
    local off = self:Discount()
    if off <= 0 then return price end
    return Round(price * (1 - off))
end

--- Copper for one unit, or nil if no vendor sells it.
function Vendor:GetUnitPrice(itemID)
    local record = self:GetTable()[itemID]
    if not record then
        return self:Discounted(ns.VENDOR_PRICES and ns.VENDOR_PRICES[itemID] or nil)
    end

    -- Items bought with honour, tokens or similar are not purchasable with
    -- gold, so they have no meaningful cash price.
    if record.extendedCost then return nil end

    local was = record.off
    if type(was) ~= "number" or was < 0 or was >= 1 or type(record.price) ~= "number" then
        return record.price
    end
    local now, known = self:Discount()
    if not known or now == was then return record.price end
    return Round(record.price * (1 - now) / (1 - was))
end

function Vendor:IsLimited(itemID)
    local record = self:GetTable()[itemID]
    return record ~= nil and record.limited == true
end

--- True when a vendor sells this for gold without a stock limit, so it is
--- never worth sending the player to the auction house for it (the owner,
--- 2026-10-13: Red Dye was offered there). Only what the addon knows: a
--- price seen at a merchant, or the shipped table, which holds only items
--- most vendors sell without a limit. "Offer the auction house for vendor
--- items" (`vendorItemsOnAuction`, off unless ticked) turns this off, and
--- the cheaper of the two wins again.
function Vendor:KeepsInStock(itemID)
    if ns.Config and ns.Config.Get and ns.Config:Get("vendorItemsOnAuction") == true then
        return false
    end
    -- Nor one the player set to Buy on the Level Up tab.
    if ns.Cost and ns.Cost.SkipsVendor and ns.Cost:SkipsVendor(itemID) then
        return false
    end
    return self:GetUnitPrice(itemID) ~= nil and not self:IsLimited(itemID)
end

function Vendor:Count()
    return Util.Count(self:GetTable())
end

--------------------------------------------------------------------------------
-- What a vendor really pays
--------------------------------------------------------------------------------

-- Forever's vendors pay less than the game's own item data says for some
-- items, and on charged items neither the item info nor the tooltip shows
-- it: Minor Wizard Oil reads 5s and a vendor pays 1s (a player's report,
-- 2026-10-09), which put a 1s "flip" on the Deals tab that lost 3s. So what
-- a vendor actually paid, read off the merchant's buyback list after a sale,
-- beats everything else. Until one is sold, this short list of payouts seen
-- on Forever stands in, in copper for one.
ns.FOREVER_SELL_PRICES = {
    [20744] = 100, -- Minor Wizard Oil (item data says 5s)
    [273127] = 5000, -- Golem Heart (item data said 2g 50c before build 71346)
    [273128] = 5000, -- Maker's Spark (the same)
    [5530] = 0, -- Blinding Powder: item data has a price, vendors won't take it (2026-12-13)
}

-- The game build, read once a session. Forever changes what vendors pay
-- between builds (Golem Heart went from 2g 50c to 50s in build 71346), so
-- each payout keeps the build it was seen under (b), and one from another
-- build is not used until a vendor pays again. When the build can't be read,
-- the saved payout stands.
local clientBuild

local function ClientBuild()
    if clientBuild == nil then
        clientBuild = false
        if type(GetBuildInfo) == "function" then
            local ok, _, build = pcall(GetBuildInfo)
            if ok and (type(build) == "string" or type(build) == "number") then
                clientBuild = tostring(build)
            end
        end
    end
    return clientBuild or nil
end

local function OldBuild(record)
    local now = ClientBuild()
    return now ~= nil and record.b ~= now
end

-- Account wide, like the shop prices:
-- [itemID] = { pay = copper for one, at = time(), b = game build }.
function Vendor:GetPaidTable()
    if not ns.db then return {} end

    ns.db.vendorPaid = ns.db.vendorPaid or {}
    return ns.db.vendorPaid
end

--- What a vendor pays for one, as seen on Forever, or nil when nobody has
--- seen one sold. A sale of yours from another game build is not used.
-- @return copper, and "sold" (a sale of yours) or "reported" (the list above)
function Vendor:GetPaid(itemID)
    if not itemID then return nil end

    local record = self:GetPaidTable()[itemID]
    if type(record) == "table" and type(record.pay) == "number" and not OldBuild(record) then
        return record.pay, "sold"
    end

    local reported = ns.FOREVER_SELL_PRICES[itemID]
    if reported then return reported, "reported" end

    return nil
end

local function BuybackItemID(index)
    if Util.HasFunction("C_MerchantFrame.GetBuybackItemID") then
        local ok, itemID = pcall(C_MerchantFrame.GetBuybackItemID, index)
        if ok and type(itemID) == "number" and itemID > 0 then return itemID end
    end

    if Util.HasFunction("GetBuybackItemLink") then
        local ok, link = pcall(GetBuybackItemLink, index)
        if ok and type(link) == "string" then return tonumber(link:match("item:(%d+)")) end
    end

    return nil
end

--- The vendor's buyback list as it stands: { {itemID, quantity, price} },
--- the price for the whole stack.
-- @return the list (nil when the client has none to ask), and whether every
--   entry could be read
function Vendor:BuybackList()
    if not Util.HasFunction("GetNumBuybackItems") or not Util.HasFunction("GetBuybackItemInfo") then
        return nil, false
    end

    local ok, count = pcall(GetNumBuybackItems)
    if not ok or type(count) ~= "number" then return nil, false end

    local list, whole = {}, true
    local counted = pcall(function()
        for index = 1, count do
            local itemID = BuybackItemID(index)
            local read, _, _, price, quantity = pcall(GetBuybackItemInfo, index)

            -- Inside a pcall too: a value the client keeps secret raises when
            -- compared.
            local fine, item = pcall(function()
                if itemID and read and type(price) == "number" and type(quantity) == "number"
                        and quantity > 0 and price >= 0 then
                    return { itemID = itemID, quantity = quantity, price = price }
                end
            end)
            if fine and item then list[#list + 1] = item else whole = false end
        end
    end)
    return list, whole and counted
end

--- Read what the merchant paid for everything on the buyback list.
-- @return how many payouts were new or changed
function Vendor:ReadBuyback()
    local sales, whole = self:BuybackList()
    if not sales then return 0 end

    local paid, changed = self:GetPaidTable(), 0
    for _, sale in ipairs(sales) do
        local pay = math.floor(sale.price / sale.quantity)
        local record = paid[sale.itemID]
        if type(record) ~= "table" or record.pay ~= pay or OldBuild(record) then
            changed = changed + 1
        end
        paid[sale.itemID] = { pay = pay, at = time(), b = ClientBuild() }
    end

    -- What is new on the list was just sold: the Sales tab's Profit by method.
    if ns.MethodProfit then pcall(ns.MethodProfit.NoteBuyback, ns.MethodProfit, sales, whole) end

    if changed > 0 then
        ns.Debug(("learned what a vendor pays for %d item(s)"):format(changed))
        -- Lists that read vendor prices rebuild when the item facts change.
        if ns.Disenchant then
            ns.Disenchant.factsVersion = (ns.Disenchant.factsVersion or 0) + 1
        end
        if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
    end

    return changed
end

-- An item a vendor won't take at all still has a sell price in the item
-- data on Forever: Blinding Powder showed a vendor value, so a player bought
-- it off the auction house to sell and the vendor said no (a player's
-- report, 2026-12-13). So the game's "doesn't want that item" error at a
-- merchant saves a payout of 0 for the item it was about: the one on the
-- cursor (dragged onto the merchant), else the one offered just before:
-- the bag slot under the mouse when the right button went down, or a stack
-- Sell Marked sold (NoteOffered). Never the slot under the mouse when the
-- answer comes: the mouse has often moved on by then, and a sell run from
-- addon code sells while it rests anywhere (a bug pass, 2026-12-14: that
-- saved the wrong item at 0 for good). Nothing hooks the bag calls, which
-- would block using items (see tools/test_baguse_notaint.lua). A real sale
-- later puts the price back (ReadBuyback).

-- How long after an offer the vendor's answer still names it.
Vendor.OFFER_WAIT = 2

local function BagItemID(bag, slot)
    if Util.HasFunction("C_Container.GetContainerItemID") then
        local ok, itemID = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and type(itemID) == "number" and itemID > 0 then return itemID end
    end
    return nil
end

--- The bag slot under the mouse, read from the button there. Read only.
local function SlotUnderMouse()
    local focus
    if type(GetMouseFoci) == "function" then
        local ok, foci = pcall(GetMouseFoci)
        focus = ok and type(foci) == "table" and foci[1] or nil
    elseif type(GetMouseFocus) == "function" then
        local ok, found = pcall(GetMouseFocus)
        focus = ok and found or nil
    end
    if type(focus) ~= "table" then return nil end
    local ok, bag, slot = pcall(function()
        if type(focus.GetBagID) ~= "function" or type(focus.GetID) ~= "function" then return nil end
        return focus:GetBagID() + 0, focus:GetID() + 0
    end)
    if ok and type(bag) == "number" and type(slot) == "number" and slot > 0 then return bag, slot end
    return nil
end

local function IsRefusal(message)
    local ok, same = pcall(function()
        return type(_G.ERR_VENDOR_DOESNT_BUY) == "string" and message == _G.ERR_VENDOR_DOESNT_BUY
    end)
    return ok and same
end

local function CursorItemID()
    if not Util.HasFunction("GetCursorInfo") then return nil end
    local ok, kind, itemID = pcall(GetCursorInfo)
    if ok and kind == "item" and type(itemID) == "number" then return itemID end
    return nil
end

--- Note the item in a bag slot as just offered to the vendor: sold from
--- addon code, or right-clicked. A refusal names only this item.
function Vendor:NoteOffered(bag, slot, itemID)
    itemID = itemID or BagItemID(bag, slot)
    if not itemID or type(GetTime) ~= "function" then return end
    self.offered = { itemID = itemID, bag = bag, slot = slot, at = GetTime() }
end

--- A button went down anywhere. At a merchant, a right-click on a bag slot
--- sells what is in it: note it now, while the mouse is still on it.
function Vendor:OnMouseDown(_, button)
    if not self.isMerchantOpen or button ~= "RightButton" then return end
    local bag, slot = SlotUnderMouse()
    if bag then self:NoteOffered(bag, slot) end
end

local function OfferedItem()
    local offered = Vendor.offered
    Vendor.offered = nil
    if not offered or type(GetTime) ~= "function" then return nil end
    if GetTime() - offered.at > Vendor.OFFER_WAIT then return nil end
    -- A refused item stays in its slot. Something else there now was sold
    -- or moved, so the answer is not about it.
    if offered.bag and BagItemID(offered.bag, offered.slot) ~= offered.itemID then return nil end
    return offered.itemID
end

--- The item a vendor just said no to, or nil when it can't be told.
function Vendor.RefusedItem()
    local itemID = CursorItemID()
    if itemID then
        Vendor.offered = nil
        return itemID
    end
    return OfferedItem()
end

--- The game's error line: a vendor that won't buy the item offered.
function Vendor:OnUIError(_, _, message)
    if not self.isMerchantOpen or not IsRefusal(message) then return end

    local itemID = Vendor.RefusedItem()
    if not itemID then return end

    local paid = self:GetPaidTable()
    local record = paid[itemID]
    if type(record) == "table" and record.pay == 0 and not OldBuild(record) then return end
    paid[itemID] = { pay = 0, at = time(), b = ClientBuild() }

    ns.Debug(("a vendor won't buy item %d"):format(itemID))
    if ns.Disenchant then
        ns.Disenchant.factsVersion = (ns.Disenchant.factsVersion or 0) + 1
    end
    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
end

--------------------------------------------------------------------------------
-- Reading a merchant
--------------------------------------------------------------------------------

--- Resolve the item behind a merchant slot.
--
-- C_MerchantFrame.GetItemInfo does not carry an item ID on this client, so the
-- link is the reliable source. Name lookup is a last resort, since it only
-- works for items already cached.
local function GetMerchantItemID(index, info)
    if info and info.itemID then return info.itemID, "info" end

    if Util.HasFunction("GetMerchantItemLink") then
        local ok, link = pcall(GetMerchantItemLink, index)
        if ok and link then
            local itemID = tonumber(link:match("item:(%d+)"))
            if itemID then return itemID, "link" end
        end
    end

    if info and info.name and Util.HasFunction("C_Item.GetItemInfoInstant") then
        local ok, itemID = pcall(C_Item.GetItemInfoInstant, info.name)
        if ok and itemID then return itemID, "name" end
    end

    return nil, "unresolved"
end
Vendor.GetMerchantItemID = GetMerchantItemID

-- The game's item class for recipes.
local CLASS_RECIPE = 9
-- At most this many costs read for one item (gold aside).
local MOST_COSTS = 3

local function PlainText(value)
    local ok, copy = pcall(function()
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    return ok and copy or nil
end

--- "Requires %s - %s" as a pattern that takes the two parts back out, and
--- which capture is the faction (a language may put the standing first).
function Vendor.RequiresPattern(template)
    template = PlainText(template) or PlainText(rawget(_G, "ITEM_REQ_REPUTATION")) or "Requires %s - %s"
    local order, n = {}, 0
    local marked = template:gsub("%%(%d?)%$?s", function(place)
        n = n + 1
        order[n] = tonumber(place) or n
        return "\1"
    end)
    marked = marked:gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]", "%%%0"):gsub("\1", "(.+)")
    local factionAt = 1
    for i, place in ipairs(order) do
        if place == 1 then factionAt = i end
    end
    return "^" .. marked .. "$", factionAt
end

--- The standing a merchant item asks for, off its tooltip: faction, standing.
local function ReputationNeeded(index)
    local tips = rawget(_G, "C_TooltipInfo")
    if type(tips) ~= "table" or type(tips.GetMerchantItem) ~= "function" then return nil end
    local ok, data = pcall(tips.GetMerchantItem, index)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local pattern, factionAt = Vendor.RequiresPattern()
    for _, line in ipairs(data.lines) do
        local text = type(line) == "table" and PlainText(line.leftText)
        if text then
            local a, b = text:match(pattern)
            if a and b then
                if factionAt == 2 then return b, a end
                return a, b
            end
        end
    end
    return nil
end

--- What a merchant item costs besides gold: { { name, amount, currency } }.
-- Merchant's Favor and the like, named as the game names them.
local function OtherCosts(index)
    local costs = {}
    if not Util.HasFunction("GetMerchantItemCostInfo") then return costs end
    local ok, count = pcall(GetMerchantItemCostInfo, index)
    count = ok and tonumber(count) or 0
    for i = 1, math.min(count, MOST_COSTS) do
        local read, _, amount, link, name = pcall(GetMerchantItemCostItem, index, i)
        if read then
            link, name = PlainText(link), PlainText(name)
            if not name and link then name = link:match("%[(.-)%]") end
            amount = tonumber(amount)
            if name and amount and amount > 0 then
                costs[#costs + 1] = {
                    name = name, amount = amount,
                    currency = link and tonumber(link:match("currency:(%d+)")) or nil,
                    item = link and tonumber(link:match("item:(%d+)")) or nil,
                }
            end
        end
    end
    return costs
end

--- A recipe a merchant sells, whatever it costs, for where recipes are
--- learned (VendorPins:Learn): { gold, costs, faction, standing } or nil.
function Vendor.RecipeOffer(index, info, itemID)
    if not (itemID and type(_G.C_Item) == "table" and type(_G.C_Item.GetItemInfoInstant) == "function") then
        return nil
    end
    local ok, _, _, _, _, _, classID = pcall(_G.C_Item.GetItemInfoInstant, itemID)
    if not ok or classID ~= CLASS_RECIPE then return nil end
    local offer = { gold = (info and tonumber(info.price) or 0) > 0 and info.price or nil }
    if info and info.hasExtendedCost then offer.costs = OtherCosts(index) end
    if offer.costs and #offer.costs == 0 then offer.costs = nil end
    offer.faction, offer.standing = ReputationNeeded(index)
    return offer
end

function Vendor:Scan()
    if not Util.HasFunction("C_MerchantFrame.GetItemInfo") then return 0 end

    -- Rebuilt every scan: merchant slot indices are only valid for the vendor
    -- currently open.
    self.merchantItems = {}
    -- Every recipe it sells, gold or not (the trade camps' recipes cost
    -- Merchant's Favor), for where a recipe is learned.
    self.merchantRecipes = {}

    local countOk, numItems
    if Util.HasFunction("GetMerchantNumItems") then
        countOk, numItems = pcall(GetMerchantNumItems)
    end

    if not countOk or not numItems or numItems == 0 then
        ns.Debug("could not read what this vendor sells")
        self.lastCount, self.lastUnresolved = 0, 0
        return 0
    end
    self.lastCount = numItems

    local prices = self:GetTable()
    local learned, unresolved = 0, 0

    for index = 1, numItems do
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)

        if ok and info then
            local recipeID = GetMerchantItemID(index, info)
            local offered, offer = pcall(Vendor.RecipeOffer, index, info, recipeID)
            if offered and offer then
                -- Its place in the list, for the wishlist card's Buy (Logic/Wishlist.lua).
                offer.index = index
                self.merchantRecipes[recipeID] = offer
            end
        end

        if ok and info and info.price and info.price > 0 then
            local itemID, method = GetMerchantItemID(index, info)

            if itemID then
                -- Vendors sell in stacks; we want the price of one unit.
                local stack = math.max(1, info.stackCount or 1)

                local record = {
                    price = math.floor(info.price / stack),
                    stack = stack,
                    -- numAvailable is -1 for unlimited stock. A limited item
                    -- cannot be relied on for bulk crafting.
                    limited = (info.numAvailable or -1) >= 0,
                    extendedCost = info.hasExtendedCost == true,
                    seenAt = time(),
                    method = method,
                }
                -- The Bartering discount this price has, once it can be read.
                local off, known = self:Discount()
                if known then record.off = off end
                -- Learned means changed: every buy and sale at a vendor
                -- scans it again, and reading the same prices back is not
                -- news worth throwing the cost index away for.
                local was = prices[itemID]
                if type(was) ~= "table" or was.price ~= record.price or was.stack ~= record.stack
                    or was.off ~= record.off
                    or was.limited ~= record.limited or was.extendedCost ~= record.extendedCost then
                    learned = learned + 1
                end
                prices[itemID] = record

                self.merchantItems[itemID] = {
                    index = index,
                    price = math.floor(info.price / stack),
                    -- What one click actually costs. The unit price above is
                    -- floored, so a bundle of 5 for 1s read as 20c each and 3
                    -- of them as 60c, when the vendor charges the whole 1s.
                    bundlePrice = info.price,
                    stack = stack,
                    numAvailable = info.numAvailable or -1,
                    extendedCost = info.hasExtendedCost == true,
                }
            else
                unresolved = unresolved + 1
            end
        end
    end

    if learned > 0 then
        ns.Debug(("learned %d vendor price(s), %d could not be read"):format(learned, unresolved))

        ns.Cost:InvalidateIndex()
        if ns.UI then ns.UI:RefreshActiveTab() end
    end

    -- Where this vendor stands and what it sells, for the vendor map pins.
    if ns.VendorPins then
        pcall(ns.VendorPins.Learn, ns.VendorPins, self.merchantItems, self.merchantRecipes)
    end

    self.lastUnresolved = unresolved
    return learned
end

--------------------------------------------------------------------------------
-- Buying what the queue needs
--------------------------------------------------------------------------------

Vendor.isMerchantOpen = false

function Vendor:CanBuy()
    if not self.isMerchantOpen then
        return false, L["no vendor is open"]
    end
    if not Util.HasFunction("BuyMerchantItem") then
        return false, L["Buying doesn't work here."]
    end
    return true
end

--- Is this material cheaper on the auction house than at this vendor, with
--- enough listed there to cover what is short?
--
-- The auction price is the cheapest posting from someone else at the last
-- look, leaving out a lone low one. Only what was actually listed counts:
-- with nothing up, the market value is no price anyone can buy at, and the
-- vendor is the only place to get it. A tie goes to the vendor, which is a
-- sure purchase.
--
-- The cheapest posting can be a few units in front of a shelf of dearer
-- ones, so the market value, the going price across the cheaper part of
-- what is listed, has to be under the vendor price as well. Going by the
-- cheapest alone, 3 thread at 8c and the rest at 15c sent all 20 that were
-- short to the auction house, against 10c each here.
--
-- The player's own listings are left out of both the price and the count.
-- Counted, his own auction was "the cheaper one" and the vendor buy was
-- skipped when nobody else had any cheaper.
local function CheaperAtAuction(itemID, stock, shortfall)
    -- A shop that never runs out is where it is bought, whatever is listed.
    if stock.numAvailable < 0 and not stock.extendedCost and Vendor:KeepsInStock(itemID) then
        return false
    end

    local Prices = ns.Prices
    if not Prices or not Prices.Get then return false end

    local record = Prices:Get(itemID)
    if type(record) ~= "table" then return false end

    -- A book read with no owners (rivalMin, ownMin and a lone low all unset)
    -- still has its cheapest listing as a rival price.
    local auction = record.rivalMin
    if not auction and not record.ownMin and not record.ignoredLow then auction = record.min end
    if not auction or auction <= 0 then return false end

    local own = 0
    if ns.Auctions and ns.Auctions.GetPostedCount then
        local ok, count = pcall(ns.Auctions.GetPostedCount, ns.Auctions, itemID)
        own = ok and tonumber(count) or 0
    end
    if (record.quantity or 0) - own < shortfall then return false end

    -- What one really costs here. A bundle's stored unit price is floored,
    -- so it is worked out from the bundle price instead.
    local vendorUnit = stock.price
    if stock.stack and stock.stack > 1 and stock.bundlePrice then
        vendorUnit = stock.bundlePrice / stock.stack
    end

    if record.market and record.market >= vendorUnit then return false end

    return auction < vendorUnit
end

--- How much of a shopping line this character's own crafts still need.
--
-- The queue is shared with the alts, so a line can hold an alt's part too
-- (`forOthers`, less what the alts already hold). That part is bought when
-- the alt stands at a vendor. Bought here it had to be mailed over, with
-- postage (2026-11-27: Heavy Silken Thread for an alt's bag).
local function MyShortfall(line)
    local shortfall = tonumber(line.shortfall) or 0
    if type(line.forOthers) ~= "table" then return shortfall end
    local others = 0
    for _, units in pairs(line.forOthers) do others = others + (tonumber(units) or 0) end
    others = math.max(0, others - (tonumber(line.othersHold) or 0))
    return math.max(0, shortfall - others)
end

--- Queue shortfalls that this vendor can actually supply, where it is the
--- cheaper place to buy them. Only this character's part (MyShortfall).
--
-- When every material it sells is cheaper at the auction house, those are
-- the lines (each marked `cheaperAtAuction`), so the button can still buy
-- them here: the choice is the player's (the owner, 2026-12-04). With
-- anything this vendor is the place for, only that is offered, and the
-- rest follow once it is bought.
-- @return lines, totalCost, how many are cheaper at the auction house
function Vendor:GetNeeded()
    local lines, total, cheaperElsewhere = {}, 0, 0
    local held, heldTotal = {}, 0

    if not self.isMerchantOpen or not self.merchantItems then
        return lines, 0, 0
    end

    for _, line in ipairs(ns.Queue:GetShoppingList()) do
        local stock = self.merchantItems[line.itemID]
        local shortfall = MyShortfall(line)

        -- Items bought with tokens or honour cannot be paid for in gold.
        local buyable = shortfall > 0 and stock and not stock.extendedCost

        local cheaper = buyable and CheaperAtAuction(line.itemID, stock, shortfall)
        if cheaper then cheaperElsewhere = cheaperElsewhere + 1 end

        if buyable then
            local affordable = shortfall

            -- Limited stock: never ask for more than the vendor has.
            if stock.numAvailable >= 0 then
                affordable = math.min(affordable, stock.numAvailable * stock.stack)
            end
            local limited = affordable < shortfall

            if affordable > 0 then
                local cost = affordable * stock.price
                if stock.stack > 1 and stock.bundlePrice then
                    cost = math.ceil(affordable / stock.stack) * stock.bundlePrice
                end

                local offer = {
                    itemID = line.itemID,
                    index = stock.index,
                    amount = affordable,
                    unitPrice = stock.price,
                    cost = cost,
                    stack = stock.stack,
                    bundlePrice = stock.bundlePrice,
                    short = limited,
                    cheaperAtAuction = cheaper or nil,
                }

                if cheaper then
                    held[#held + 1] = offer
                    heldTotal = heldTotal + cost
                else
                    lines[#lines + 1] = offer
                    total = total + cost
                end
            end
        end
    end

    if #lines == 0 and #held > 0 then return held, heldTotal, cheaperElsewhere end
    return lines, total, cheaperElsewhere
end

--- How many are in the bags right now, read fresh.
local function BagCount(itemID)
    local Inventory = ns.Inventory
    if not (Inventory and Inventory.GetBagCount) then return 0 end
    if Inventory.InvalidateBagCounts then Inventory:InvalidateBagCounts() end
    local ok, count = pcall(Inventory.GetBagCount, Inventory, itemID)
    return ok and tonumber(count) or 0
end

--- Buy everything the queue needs from the open vendor.
--
-- Purchases are chunked and re-checked against your actual bags between each
-- one, rather than fired blindly in a loop: if a purchase silently fails, or
-- you already had more than expected, this stops instead of over-buying.
function Vendor:BuyNeeded()
    local allowed, reason = self:CanBuy()
    if not allowed then
        ns.Print(reason)
        return false
    end

    if self.buying then
        ns.Print(L["already buying"])
        return false
    end

    local lines, total, cheaperElsewhere = self:GetNeeded()
    if #lines == 0 then
        if cheaperElsewhere > 0 then
            ns.Print(L["the auction house has it all for less."])
        else
            ns.Print(L["this vendor has nothing your queue needs."])
        end
        return false
    end

    local moneyOk, money = pcall(GetMoney)
    if moneyOk and money and money < total then
        ns.Warn(L.Format("that would cost %s and you have %s",
            Util.FormatMoney(total), Util.FormatMoney(money)))
        return false
    end

    self.buying = true
    self.buyIndex = 1
    self.buySpent = 0
    self.buyLines = lines
    self.buySteps = 0
    self.buyPurchased = {}
    self.settling = nil

    -- What the bags held before, so the end of the run can tell when the
    -- purchases have actually arrived (see FinishBuying).
    self.buyStartBags = {}
    for _, line in ipairs(lines) do
        self.buyStartBags[line.itemID] = BagCount(line.itemID)
    end

    ns.Print(L.Format("buying %d material(s) for %s...", #lines, Util.FormatMoney(total)))

    self:BuyStep()
    return true
end

-- How long the button waits for bought items to show up in the bags before
-- it is drawn from whatever the bags say.
local SETTLE_SECONDS = 3

-- A hard ceiling on purchase calls, so a miscount can never spend
-- unbounded gold in a runaway loop.
local MAX_BUY_STEPS = 60

function Vendor:BuyStep()
    if not self.buying then return end

    self.buySteps = self.buySteps + 1
    if self.buySteps > MAX_BUY_STEPS then
        ns.Warn(L["stopped after a lot of buys. Click again for more."])
        self:FinishBuying()
        return
    end

    local line = self.buyLines[self.buyIndex]
    if not line then
        self:FinishBuying()
        return
    end

    -- How much of this item this run has already bought.
    --
    -- This tally, not the live bag count, is what stops the purchase. Bag
    -- updates are asynchronous: checking GetItemCount a fraction of a second
    -- after buying can still return the pre-purchase number, and deciding from
    -- that buys the same item twice.
    local purchased = self.buyPurchased[line.itemID] or 0
    local remaining = line.amount - purchased

    -- Live shortfall is still consulted, but only ever to buy LESS. If bag
    -- counts have caught up and show the need already met, stop early; if they
    -- lag, the tally above has already capped us.
    local liveShortfall
    for _, current in ipairs(ns.Queue:GetShoppingList()) do
        if current.itemID == line.itemID then
            liveShortfall = MyShortfall(current)
            break
        end
    end

    if liveShortfall then
        remaining = math.min(remaining, liveShortfall)
    end

    if remaining <= 0 then
        self.buyIndex = self.buyIndex + 1
        C_Timer.After(0.1, function() Vendor:BuyStep() end)
        return
    end

    -- One merchant stack per call is the reliable maximum. An item sold one
    -- at a time (thread, vials) can still be bought a bag stack at once, up to
    -- what the merchant says one purchase may hold; one per click turned a
    -- queue needing 40 thread into 40 purchases and hit the stop below.
    local perCall = math.max(1, line.stack)
    if perCall == 1 and Util.HasFunction("GetMerchantItemMaxStack") then
        local ok, most = pcall(GetMerchantItemMaxStack, line.index)
        if ok and type(most) == "number" and most > 1 then perCall = most end
    end
    local amount = math.min(remaining, perCall)

    local ok = pcall(BuyMerchantItem, line.index, amount)
    if not ok then
        ns.Warn(L.Format("could not buy %s", Util.GetItemLabel(line.itemID)))
        self.buyIndex = self.buyIndex + 1
    else
        self.buyPurchased[line.itemID] = purchased + amount
        -- By the bundle where the vendor sells in bundles: the unit price is
        -- floored, and "about 60c spent" for 3 of a 5-for-1s bundle was 1s.
        if line.stack and line.stack > 1 and line.bundlePrice then
            self.buySpent = self.buySpent + math.ceil(amount / line.stack) * line.bundlePrice
        else
            self.buySpent = self.buySpent + (amount * line.unitPrice)
        end
    end

    -- Long enough for BAG_UPDATE to land, so the live check above is meaningful
    -- rather than always reading stale counts.
    C_Timer.After(0.35, function() Vendor:BuyStep() end)
end

function Vendor:FinishBuying()
    if not self.buying then return end

    -- The last purchase is often still on its way to the bags when the run
    -- ends. Redrawn now, the button read the old counts and came back as
    -- "Buy materials 1s 8c" for the 12 thread just bought, and nothing
    -- redrew it once they landed (2026-10-03). So it stays on
    -- "Buying..." until the bags hold what was bought, checked again on
    -- every bag update, or until SETTLE_SECONDS have passed.
    local waiting
    for itemID, amount in pairs(self.buyPurchased or {}) do
        if amount > 0 then
            waiting = waiting or {}
            waiting[itemID] = ((self.buyStartBags or {})[itemID] or 0) + amount
        end
    end

    self.buying = false
    self.buyLines = nil
    self.buyPurchased = nil
    self.buyStartBags = nil
    self.settling = waiting

    ns.Print(L.Format("done buying (about %s spent)", Util.FormatMoney(self.buySpent or 0)))

    if waiting then
        -- A purchase the game turned down (bags full) never arrives, so the
        -- wait has an end. The token keeps an old run's timer off a new one.
        local token = {}
        self.settleToken = token
        C_Timer.After(SETTLE_SECONDS, function()
            if Vendor.settleToken == token and Vendor.settling then
                Vendor.settling = nil
                Vendor:Redraw()
            end
        end)
        -- Already there when the bags were quick; otherwise "Buying..." holds.
        self:CheckSettled()
        if self.settling and ns.UI then ns.UI:UpdateMerchantButton() end
        return
    end

    self:Redraw()
end

--- The button and the open tab, after the bags changed under them.
function Vendor:Redraw()
    if ns.UI then
        ns.UI:UpdateMerchantButton()
        ns.UI:RefreshActiveTab()
    end
end

--- Have the purchases from the last run reached the bags? Once they all
--- have, the button is drawn from the new counts.
function Vendor:CheckSettled()
    if not self.settling then return end

    for itemID, target in pairs(self.settling) do
        if BagCount(itemID) >= target then
            self.settling[itemID] = nil
        end
    end

    if next(self.settling) == nil then
        self.settling = nil
        self:Redraw()
    end
end

--- Buying, or waiting for what was just bought to reach the bags.
function Vendor:IsBuying()
    return self.buying == true or self.settling ~= nil
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

-- The waits, in seconds, before a vendor whose list was not all there is
-- read again. The first reading is 0.2 s after it opens.
Vendor.READ_AGAIN = { 0.5, 1, 2, 4 }

--- Read the open vendor and put the Buy Materials button up.
--
-- The list is not always there when the vendor opens, and an item's link
-- can lag behind the list. Read once, a slow vendor was taken for an empty
-- one and the button was gone for the whole visit (players' reports,
-- 2026-12-04), so it is read again a few times until it is all there.
-- `visit` counts vendors opened: a reading left over from the last vendor
-- stops here.
function Vendor:ReadOpenVendor(visit, again)
    if not self.isMerchantOpen or visit ~= self.visit then return end

    -- Putting the new prices on screen is not worth the button: an error
    -- there used to end the reading before the button was put up.
    local ok, err = pcall(self.Scan, self)
    if not ok and type(geterrorhandler) == "function" then pcall(geterrorhandler(), err) end
    pcall(self.ReadBuyback, self)
    if ns.UI then ns.UI:AttachToMerchant() end

    local wait = self.READ_AGAIN[(again or 0) + 1]
    if not wait then return end
    if ok and (self.lastCount or 0) > 0 and (self.lastUnresolved or 0) == 0 then return end
    C_Timer.After(wait, function() Vendor:ReadOpenVendor(visit, (again or 0) + 1) end)
end

function Vendor:OnEnable()
    ns.RegisterEvent(self, "UI_ERROR_MESSAGE", self.OnUIError)
    ns.RegisterEvent(self, "GLOBAL_MOUSE_DOWN", self.OnMouseDown)

    ns.RegisterEvent(self, "MERCHANT_SHOW", function()
        Vendor.isMerchantOpen = true
        Vendor.visit = (Vendor.visit or 0) + 1
        local visit = Vendor.visit

        -- The merchant list is not always populated on the event itself.
        -- A vendor closed inside the wait has nothing left to read, and
        -- attaching then left the button floating where the window had been.
        C_Timer.After(0.2, function() Vendor:ReadOpenVendor(visit) end)
    end)

    -- These come one a stack bought or sold, so a run of buys is a run of
    -- them; one read a moment after the last, not one each.
    ns.RegisterEvent(self, "MERCHANT_UPDATE", function()
        if Vendor.updateTimer then return end
        Vendor.updateTimer = C_Timer.NewTimer(0.2, function()
            Vendor.updateTimer = nil
            if not Vendor.isMerchantOpen then return end
            Vendor:Scan()
            -- Selling something puts it on the buyback list.
            pcall(Vendor.ReadBuyback, Vendor)
            if ns.UI then ns.UI:UpdateMerchantButton() end
        end)
    end)

    -- Bags changed at the vendor: things just bought arriving, or bought
    -- by hand, or moved. The button only redrew on vendor events, so it
    -- kept offering what the bags already held.
    ns.RegisterEvent(self, "BAG_UPDATE_DELAYED", function()
        if not Vendor.isMerchantOpen or Vendor.buying then return end
        -- Something sold leaves the bags; the buyback list says for how much.
        pcall(Vendor.ReadBuyback, Vendor)
        if Vendor.settling then
            Vendor:CheckSettled()
        elseif ns.UI then
            if ns.Inventory and ns.Inventory.InvalidateBagCounts then
                ns.Inventory:InvalidateBagCounts()
            end
            ns.UI:UpdateMerchantButton()
        end
    end)

    ns.RegisterEvent(self, "MERCHANT_CLOSED", function()
        Vendor.isMerchantOpen = false
        Vendor.merchantItems = nil
        Vendor.offered = nil

        -- Walking away mid-purchase must not leave a timer buying things.
        if Vendor.buying then Vendor:FinishBuying() end
        Vendor.settling = nil

        if ns.UI and ns.UI.merchantButton then
            ns.UI.merchantButton:Hide()
        end
    end)
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

ns.RegisterCommand("vendor", L["show learned vendor prices"], function()
    local count = ns.Vendor:Count()

    if count == 0 then
        ns.Print(L["no vendor prices learned yet. Open a trade goods vendor once"])
        return
    end

    ns.Print(L.Format("%d vendor price(s) learned", count))

    local shown = 0
    for itemID, record in pairs(ns.Vendor:GetTable()) do
        if shown < 15 then
            ns.PrintRaw(("  %s  %s%s"):format(
                Util.GetItemLabel(itemID),
                Util.FormatMoney(record.price),
                record.limited and ("  |cff857c68" .. L["(limited stock)"] .. "|r") or ""))
            shown = shown + 1
        end
    end
end)
