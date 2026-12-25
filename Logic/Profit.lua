-- Blackthornes Tradeskills -- Logic/Profit.lua
-- Is it worth making?
--
-- The headline number is profit per craft after the auction house takes its
-- cut. It is deliberately reported alongside confidence and liquidity, because
-- a 900% margin on an item that sells twice a month is not an opportunity, and
-- a table that ranks purely on margin will put exactly those items on top.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Profit = ns.NewModule("Profit")

local Util = ns.Util

-- Shown wherever an unpriceable craft says why: the Profit tab's detail
-- panel, the craft pane's tooltip and /bts why.
local SOULBOUND_REASON = L["binds on pickup, so it cannot be sold"]

--------------------------------------------------------------------------------
-- What to list at
--------------------------------------------------------------------------------

--- About the deposit for listing `quantity` of an item, from what the
--- auction house said before; nil until it has said.
--- The least deposit a listing pays (1c on Forever since 2026-11-10).
local function LeastDeposit()
    local posting = ns.Posting
    return (posting and tonumber(posting.MIN_DEPOSIT)) or 1
end

local function HeldDeposit(itemID, quantity)
    local posting = ns.Posting
    if not posting then return nil end
    if posting.EstimateDeposit then return posting:EstimateDeposit(itemID, quantity) end
    local unit = posting.GetCachedUnitDeposit and posting:GetCachedUnitDeposit(itemID)
    return unit and math.max(LeastDeposit(), math.floor(unit * quantity + 0.5)) or nil
end

--- Net profit for one craft, if a unit sold at this price.
--
-- The same arithmetic Analyse does, split out so the price can be chosen by
-- asking what each candidate would actually earn.
local function ProfitAtPrice(recipe, cost, unitPrice)
    if not recipe or not cost or not cost.priceable or not unitPrice then return nil end

    local yield = cost.yield or 1
    local revenue = unitPrice * yield
    local cut = revenue * (ns.Config:Get("auctionCut") or 0.05)

    local deposit = Profit.LostDepositEach(recipe.outputItemID) * yield
        * Profit.LostListings(recipe.outputItemID)

    return (revenue - cut) - (cost.total or 0) - deposit
end

-- Used when the setting has never been written, so the rule still holds on a
-- database saved before it existed.
local DEFAULT_MARKUP_PERCENT = 50

--- What to charge when nothing is competing: what the materials are worth,
--- plus a markup.
--
-- Two situations reach this, and they are different facts about the world
-- that happen to want the same number:
--
--   * Nobody has ever listed one, so there is no market to read at all. That
--     is not the same as the craft being worthless, and returning nothing for
--     it kept the craft out of the Profit tab and unlistable from the Sell
--     tab -- exactly the position a new recipe starts in.
--   * Every listing on the book is yours. Market value then largely reflects
--     your own prices, so holding at it means charging whatever you happened
--     to charge last time, forever, with nobody undercutting you.
--
-- In both, the materials answer: whatever they are worth, plus the markup in
-- Settings. It is never written back into the price database, because a
-- number the addon worked out must not come back an hour later looking like
-- something the auction house said. A rival listing beats it outright.
--
-- @param knownCost  a costing the caller already has, used only when it is
--   for this same recipe and is already the full-value one. Analyse costs
--   every recipe before it asks for a price, and the profession panes analyse
--   hundreds of recipes at a time, so a second walk of the same tree is worth
--   avoiding.
-- @return price, why  -- nil when there is no recipe, no material price, or
--   the setting is off. why names the markup and the material value, without
--   saying why nothing is competing; the caller knows which case it is in
--   and says so.
function Profit:DeriveFromMaterials(itemID, knownCost)
    if not itemID then return nil end
    if ns.Config:Get("priceUnscannedCrafts") == false then return nil end
    -- A trade good sells at the market's price, not what it is made of.
    if Profit.IsTradeGood(itemID) then return nil end

    -- Any character's recipe: an alt's craft is worth as much to sell.
    local recipeID = ns.Cost:FindAnyRecipeForItem(itemID)
    if not recipeID then return nil end

    -- Full material value, not the cash-out-of-pocket view: a craft is not
    -- worth less to sell because its reagents happen to be paid for already.
    -- The two are the same walk while materials are valued at market, which
    -- is the default, so the caller's costing can stand in for it -- but only
    -- when it is a costing of this very recipe. Two recipes can make the same
    -- item, and pricing one off the other's materials would be a wrong number
    -- presented as a right one.
    local perUnit

    if knownCost and knownCost.recipeID == recipeID and knownCost.priceable
        and knownCost.perUnit and ns.Config:Get("valueOwnedMaterials") ~= false then
        perUnit = knownCost.perUnit
    else
        perUnit = ns.Cost:GetMaterialValue(recipeID)
    end

    if not perUnit or perUnit <= 0 then return nil end

    local markup = ns.Config:Get("unscannedMarkupPercent")
    if type(markup) ~= "number" then markup = DEFAULT_MARKUP_PERCENT end

    local price = math.floor(perUnit * (1 + markup / 100))

    -- Never under what a vendor pays for it. Below that, walking to a vendor
    -- beats the listing outright, and Posting's own floor would refuse it --
    -- so the estimate would be a price nothing could be done with.
    local vendor = Util.GetVendorSellPrice(itemID)
    if vendor and vendor > price then price = vendor end

    price = math.max(1, price)

    -- Cheap reagents cannot produce an impossible price, but a restored
    -- database carrying one can, and this is a price the player may post at.
    if not ns.Prices.IsCredible(price) then return nil end

    return price, L.Format("%d%% over the %s its materials are worth",
        markup, Util.FormatMoney(perUnit, { noColor = true }))
end

--- Round a no-competition price for the kind of auction it will be listed as.
--
-- Upwards on an item auction, unlike an undercut. There is no rival to get
-- beneath, and rounding down (to a whole silver, if the server ever stops
-- taking copper) can put a cheap craft under what its materials cost.
local function RoundForSale(price, isCommodity)
    if isCommodity then return price end
    return Util.ItemAuctionPriceUp(price)
end

--- The unit price to list an item at, and why.
--
-- Commodities and item auctions both take any price down to the copper
-- (item auctions from one silver up; see Util.ItemAuctionPrice for the whole
-- silver fallback). An item auction matches the cheapest rival, and only
-- undercuts it when the sale would still clear the minimum profit
-- setting. Anything the profit cannot be worked out for matches, since
-- the unknown case is the one where giving gold away is least defensible.
--
-- @return price, basis, why, uncertain  -- basis is "undercut", "match",
--   "market", "derived", "uncontested", "mine", "floor", "list" (raised to
--   its list's Lowest Price), "highest" (lowered to the Highest the player
--   set), "overcut", "average" (List At: Average Price) or "yours" (held
--   down to your own cheapest listing, see YourCheapest), and nil price when there is
--   nothing to go on. "derived" (never scanned) and "uncontested" (scanned,
--   but every listing is yours) are both the material-value figure from
--   DeriveFromMaterials above, and are the two bases that are not evidence
--   of what anybody else is charging. why is a sentence explaining a match
--   or either of those, since none of those words says on its own where the
--   number came from. uncertain is true when the item's commodity status is
--   not known, see below. A fifth return, waits, is the cheapest rival's
--   price (copper, never nil when set) when the player said to wait while
--   others sell for less than their Lowest Price: the price is that Lowest
--   Price, and the Sell list holds the item back, saying both numbers.
-- @param knownCost  optional, passed straight to DeriveFromMaterials; see
--   there for when it is used and when it is ignored.
-- @param link optional: the copy to be listed. A random suffix ("of the
--   Monkey") is priced as that suffix sells, when a recent price is kept.
-- @param forSale optional: true only when listing something already in the
--   bags (Posting:GetPostPrice). Post at Minimum Profit has its say only
--   then, so the Profit tab and other craft lists keep the market's price.
function Profit:ChoosePostPrice(itemID, knownCost, link, forSale)
    if not itemID then return nil, nil end

    -- A price the player set on the Prices tab (2026-10-06): "use"
    -- lists at it, "floor" undercuts as usual but never goes below it.
    -- A "floor" may also carry Highest and When Cheaper (2026-10-28).
    -- A random suffix's own price, when the link names one that has it.
    local suffix = link and ns.Prices.SuffixOf and ns.Prices.SuffixOf(link) or nil
    local mine, mode, high, wait
    if ns.Prices.GetMine then mine, mode = ns.Prices:GetMine(itemID, suffix) end
    if mode == "floor" and ns.Prices.GetMyLimits then high, wait = ns.Prices:GetMyLimits(itemID, suffix) end

    -- Else its list's Lowest Price (Logic/ListRules.lua, 2026-10-19):
    -- undercuts as usual, never below it; and its Highest Price and When
    -- Cheaper (2026-10-28). The Lowest Price may be a percent of the
    -- market price or of what one cost to make.
    local listName
    if not mine and ns.ListRules then
        mine, listName = ns.ListRules:Floor(itemID, knownCost)
        mode = mine and "floor" or nil
        if ns.ListRules.Limits then
            local limitsName
            high, wait, limitsName = ns.ListRules:Limits(itemID)
            listName = listName or limitsName
        end
    end
    if not mine and not high then return self:ChooseMarketPostPrice(itemID, knownCost, link, forSale) end

    local status
    if ns.Scanner.GetCommodityStatus then
        status = ns.Scanner:GetCommodityStatus(itemID)
    else
        status = ns.Scanner:IsCommodity(itemID)
    end
    local floor = mine and RoundForSale(mine, status ~= false)

    if mode == "use" then
        return floor, "mine", L["your own price, set on the Prices tab"], status == nil
    end

    local price, basis, why, uncertain = self:ChooseMarketPostPrice(itemID, knownCost, link, forSale)

    -- Highest: never list above it, rounded down to a price an item
    -- auction takes. Under the Lowest Price it means nothing and is left out.
    local top = high and (status == false and Util.ItemAuctionPrice(high) or high)
    if top and floor and top < floor then top = nil end

    if floor and (not price or price < floor) then
        -- When Cheaper, Wait: others are selling for less, so it stays in
        -- the bags. Only while others really are: a price worked out from
        -- the materials, or one where every listing is yours, is no rival.
        local waits = (wait and price and basis ~= "derived" and basis ~= "uncontested"
            and basis ~= "yours") and price or nil
        if listName then
            return floor, "list", L.Format("Following your %s list.", listName), status == nil, waits
        end
        return floor, "floor", L["the least you set on the Prices tab"], status == nil, waits
    end

    if top and price and price > top then
        if listName then
            return top, "highest", L.Format("Following your %s list.", listName), status == nil
        end
        return top, "highest", L["the most you set on the Prices tab"], status == nil
    end
    return price, basis, why, uncertain
end

-- Why a price matches the cheapest rival when Undercut by is set to 0c.
local MATCH_BY_CHOICE = L["your Undercut By is set to 0c, so it matches the cheapest listing"]

--- ChoosePostPrice from the auction house alone, before the player's own
--- price is applied. Same returns. Post at Minimum Profit only when
--- `forSale` (see ChoosePostPrice).
function Profit:ChooseMarketPostPrice(itemID, knownCost, link, forSale)
    local price, basis, why, uncertain = self:ChooseRivalPostPrice(itemID, knownCost, link)
    if not forSale then return price, basis, why, uncertain end
    local yours = self:YourCheapest(itemID, link, price, basis)
    if yours then price, basis, why = yours, "yours", Profit.YOURS_WHY end
    local least, leastWhy = self:MinimumProfitPrice(itemID, price, basis)
    if least then return least, "minprofit", leastWhy, uncertain end
    return price, basis, why, uncertain
end

-- A player's report (2026-11-30, the owner said build it): a writ they had
-- listed at 5g, then dropped to 75s, was still offered at 5g. Their own
-- auctions are left out of the price to undercut, so with only theirs up it
-- fell back on the usual price, which their old 5g listings had set (and a
-- drop that big waits for three scans to agree). With others selling at
-- 1g 50s it matched them, a copper over their own 1g 49s 99c. So a new
-- listing never goes above your own cheapest one up now: it would only wait
-- behind it. Only when listing from the bags, only where the book set the
-- price (List At: Average Price and Overcutting are left alone, they list
-- higher on purpose), and not for a random suffix, whose own copies are not
-- told apart. Your Prices tab price, list rules and Post at Minimum Profit
-- still come after this.
Profit.YOURS_WHY = L["You have one listed for less, so it matches yours"]
local HELD_TO_YOURS = { market = true, uncontested = true, match = true, undercut = true }

--- Your own cheapest listing when the price would go above it, else nil.
function Profit:YourCheapest(itemID, link, price, basis)
    if not price or not HELD_TO_YOURS[basis] then return nil end
    if link and ns.Prices.SuffixOf and ns.Prices.SuffixOf(link) then return nil end
    local record = ns.Prices.Get and ns.Prices:Get(itemID)
    local own = type(record) == "table" and tonumber(record.ownMin)
    -- Only while that listing is still up. The scan's own price stays on
    -- record until the next scan of the item, so one that sold, ran out or
    -- was cancelled held new listings at its price (the audit, 2026-12-07),
    -- and so did a cheaper one gone while a dearer one stayed up (a bug
    -- pass, 2026-12-14). Your auctions as last read say what is up and at
    -- what price; before they are read for this character, the scan's word
    -- stands.
    local auctions = ns.Auctions
    if auctions and auctions.HasOwnReading and auctions.GetOwnPostedCount then
        local ok, read = pcall(auctions.HasOwnReading, auctions)
        local okCount, up = pcall(auctions.GetOwnPostedCount, auctions, itemID)
        if ok and read and okCount then
            if (tonumber(up) or 0) <= 0 then return nil end
            local okCheapest, cheapest = false, nil
            if auctions.GetOwnCheapest then
                okCheapest, cheapest = pcall(auctions.GetOwnCheapest, auctions, itemID)
            end
            if okCheapest and tonumber(cheapest) then own = tonumber(cheapest) end
        end
    end
    if not own or own <= 0 or own >= price then return nil end
    return math.max(1, math.floor(own))
end

--------------------------------------------------------------------------------
-- Minimums by profession
--------------------------------------------------------------------------------

-- The owner said build it (2026-11-17, from a mockup): each profession can
-- have its own Minimum Profit and Minimum Margin. Account wide in
-- `professionMinimums` (never rename it):
--   [a profession's English name] = { profit = copper, margin = percent }
-- Either can be missing, and a missing one uses minProfit or
-- minMarginPercent. The Profit tab, Queue All, Level Up's "worth it" pick,
-- Post at Minimum Profit and the undercut check follow it. Deals and
-- Vendor Flips stay on the usual numbers.
--
-- The owner asked (2026-11-22, from a mockup): a "Disenchanting" row
-- (Profit.DISENCHANTING, saved under that name in the same table) sets the
-- numbers for buying gear on the auction house to disenchant (the
-- Disenchanting tab's deals, Disenchant:AuctionContext). It is not a
-- craft, so the crafts' checks (HasProfessionMinimums) leave it out.
Profit.DISENCHANTING = "Disenchanting"

--- A profession's name as the client shows it.
local function ProfessionLabel(profession)
    if ns.Auctions and ns.Auctions.ProfessionLabel then
        local ok, name = pcall(ns.Auctions.ProfessionLabel, ns.Auctions, profession)
        if ok and name then return name end
    end
    return L[profession] or profession
end

--- A profession's own numbers, either one nil when it uses the usual.
-- @return profit (copper) or nil, margin (percent) or nil
function Profit:GetProfessionMinimums(profession)
    local all = ns.db and ns.db.professionMinimums
    local own = type(profession) == "string" and type(all) == "table" and all[profession]
    if type(own) ~= "table" then return nil, nil end
    return tonumber(own.profit), tonumber(own.margin)
end

--- Set one of a profession's numbers: field "profit" (copper) or "margin"
--- (percent). nil puts it back to the usual; 0 shows everything.
function Profit:SetProfessionMinimum(profession, field, value)
    if not ns.db or type(profession) ~= "string" or profession == "" then return end
    if field ~= "profit" and field ~= "margin" then return end

    value = tonumber(value)
    if value then
        value = math.max(0, math.floor(value))
        if field == "margin" then value = math.min(100, value) end
    end

    ns.db.professionMinimums = ns.db.professionMinimums or {}
    local own = ns.db.professionMinimums[profession] or {}
    own[field] = value
    ns.db.professionMinimums[profession] = (own.profit or own.margin) and own or nil

    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
end

--- Put both of a profession's numbers back to the usual.
function Profit:ClearProfessionMinimums(profession)
    if not ns.db or not ns.db.professionMinimums or type(profession) ~= "string" then return end
    ns.db.professionMinimums[profession] = nil
    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
end

--- Does any profession have a number of its own? (Disenchanting is not
--- a craft and doesn't count.)
function Profit:HasProfessionMinimums()
    for profession in pairs(ns.db and ns.db.professionMinimums or {}) do
        if profession ~= Profit.DISENCHANTING then
            local profit, margin = self:GetProfessionMinimums(profession)
            if profit or margin then return true end
        end
    end
    return false
end

--- The Minimum Profit (copper) and Minimum Margin (percent) a gear piece
--- bought to disenchant must clear: the Disenchanting row's own, else the
--- usual. The third value is true when one of its own was used.
function Profit:DisenchantMinimums()
    local profit = ns.Config:Get("minProfit") or 0
    local margin = ns.Config:Get("minMarginPercent") or 0
    local ownProfit, ownMargin = self:GetProfessionMinimums(Profit.DISENCHANTING)
    return ownProfit or profit, ownMargin or margin, (ownProfit or ownMargin) ~= nil
end

--- The English name of the profession a recipe, an analysis, an item or a
--- profession name is about, or nil.
function Profit:ProfessionFor(what)
    local recipes = ns.Recipes
    local english = recipes and recipes.EnglishProfessionName
    if type(what) == "string" then
        if english then
            local ok, name = pcall(english, what)
            if ok and name then return name end
        end
        return what
    end
    if type(what) == "table" then
        if what.skillLineID and english then
            local ok, name = pcall(english, { skillLineID = what.skillLineID })
            if ok and name then return name end
        end
        what = what.outputItemID or what.itemID
    end
    if type(what) ~= "number" then return nil end

    if ns.Auctions and ns.Auctions.ProfessionOf then
        local name = ns.Auctions:ProfessionOf(what)
        if name then return name end
    end
    -- The character playing's own recipes, when the shared index has none.
    local recipeID = ns.Cost and ns.Cost.FindAnyRecipeForItem and ns.Cost:FindAnyRecipeForItem(what)
    local recipe = recipeID and recipes and recipes.GetAny and recipes:GetAny(recipeID)
    if recipe and recipe.skillLineID and english then
        local ok, name = pcall(english, { skillLineID = recipe.skillLineID })
        if ok and name then return name end
    end
    return nil
end

--- The Minimum Profit and Minimum Margin a craft must clear: its
--- profession's own numbers first, else minProfit and minMarginPercent.
-- @param what a recipe or analysis (by its skill line), an itemID, or a
--             profession's name
-- @return profit (copper), margin (percent), and the profession's English
--         name when one of its own numbers was used (nil otherwise)
function Profit:MinimumsFor(what)
    local profit = ns.Config:Get("minProfit") or 0
    local margin = ns.Config:Get("minMarginPercent") or 0

    local profession = what ~= nil and self:ProfessionFor(what) or nil
    local ownProfit, ownMargin = self:GetProfessionMinimums(profession)
    if ownProfit == nil and ownMargin == nil then return profit, margin, nil end

    return ownProfit or profit, ownMargin or margin, profession
end

--------------------------------------------------------------------------------
-- Post at Minimum Profit
--------------------------------------------------------------------------------

-- The owner asked (2026-11-16): when others sell a craft for less than it
-- can earn, list it at the least that still makes the Minimum Profit
-- instead of following them down. Off unless ticked (`postAtMinProfit`,
-- never rename it). Only when a rival set the price (matched, undercut or
-- overcut) and the craft's cost is known; the Prices tab and list prices
-- still come first, since ChoosePostPrice applies them after this.
-- Only for listing what is already in the bags (the owner, 2026-11-17):
-- the Profit tab, Queue, Level Up and the other craft lists keep the
-- market's price, so turning it on never makes every craft look worth it.
Profit.RIVAL_BASES = { match = true, undercut = true, overcut = true, average = true, yours = true }

function Profit:PostAtMinimumProfit()
    return ns.Config:Get("postAtMinProfit") == true
end

--- The lowest price one craft can list at and still earn `minProfit`
--- (after the cut and the deposits ProfitAtPrice counts), rounded up to a
--- price the auction takes. Nil when the recipe or its cost is unknown.
function Profit:LeastProfitablePrice(itemID, minProfit)
    if not itemID then return nil end
    local recipeID = ns.Cost:FindAnyRecipeForItem(itemID)
    local recipe = recipeID and ns.Recipes:GetAny(recipeID)
    local cost = recipeID and ns.Cost:GetCraftCost(recipeID)
    if not recipe or not cost or not cost.priceable then return nil end

    local yield = cost.yield or 1
    local keep = 1 - (ns.Config:Get("auctionCut") or 0.05)
    if yield <= 0 or keep <= 0 then return nil end

    -- Profit grows in a straight line with the price, so the break point
    -- is worked out once, then nudged up past any rounding.
    local zero = ProfitAtPrice(recipe, cost, 0)
    if not zero then return nil end
    local price = math.max(1, math.ceil(((minProfit or 0) - zero) / (yield * keep)))

    local status
    if ns.Scanner.GetCommodityStatus then
        status = ns.Scanner:GetCommodityStatus(itemID)
    else
        status = ns.Scanner:IsCommodity(itemID)
    end
    local function Round(p)
        if status == false then return Util.ItemAuctionPriceUp(p) end
        return p
    end
    price = Round(price)
    for _ = 1, 3 do
        local profit = ProfitAtPrice(recipe, cost, price)
        if not profit or profit >= (minProfit or 0) then break end
        price = Round(price + 1)
    end
    return price
end

--- Is this a trade good (leather, cloth, bars, herbs and the like)?
-- Many are also a craft (Light Leather from Ruined Leather Scraps, a bolt
-- from cloth), but most in the bags were gathered, and a material sells at
-- the market's price. Reported 2026-11-20: with a 20s Minimum Profit, Light
-- Leather listed at 21s 44c while the auction house sold it at 34c.
local TRADE_GOODS = 7
function Profit.IsTradeGood(itemID)
    local items = rawget(_G, "C_Item")
    local instant = type(items) == "table" and items.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
    if type(instant) ~= "function" or not itemID then return false end
    local ok, _, _, _, _, _, classID = pcall(instant, itemID)
    return ok and classID == TRADE_GOODS
end

--- When Post at Minimum Profit is on and a rival's price leaves less than
--- the Minimum Profit, the price to list at instead and why. Trade goods
--- are left at the market's price (see IsTradeGood).
-- @return price, why  -- nil when the rival's price is fine or it is off
function Profit:MinimumProfitPrice(itemID, price, basis)
    if not price or not Profit.RIVAL_BASES[basis] or not self:PostAtMinimumProfit() then return nil end
    if Profit.IsTradeGood(itemID) then return nil end
    local minProfit, _, profession = self:MinimumsFor(itemID)
    minProfit = math.max(0, minProfit or 0)
    local least = self:LeastProfitablePrice(itemID, minProfit)
    if not least or price >= least then return nil end
    if minProfit <= 0 then
        return least, L["others sell for less, so it lists where you break even"]
    end
    -- Named when the profession's own number was the one used.
    if profession then
        return least, L.Format("others sell for less, so it lists at the least that still makes your %s profit for %s",
            Util.FormatMoney(minProfit, { noColor = true }), ProfessionLabel(profession))
    end
    return least, L.Format("others sell for less, so it lists at the least that still makes your %s profit",
        Util.FormatMoney(minProfit, { noColor = true }))
end

--- The market's price before Post at Minimum Profit has its say.
function Profit:ChooseRivalPostPrice(itemID, knownCost, link)
    if not itemID then return nil, nil end

    -- The copy's own suffix price when the link names one with a recent
    -- price, else the item's.
    local function Read(which)
        if link and ns.Prices.GetLinkValue then return (ns.Prices:GetLinkValue(link, which)) end
        return ns.Prices:GetValue(itemID, which)
    end

    -- "rival" excludes your own auctions, so listing a second one does not
    -- undercut the first.
    local rival = Read("rival")

    -- true, false or nil. Nil is something never held and never searched
    -- for, which is most crafts not yet made, and it is priced WITHOUT the
    -- whole-silver step: the step floors anything under a silver up to one,
    -- so guessing "item auction" overstated a cheap commodity's revenue by
    -- up to double, while guessing "commodity" only understates an item
    -- auction's by the silver it would be rounded to.
    local status
    if ns.Scanner.GetCommodityStatus then
        status = ns.Scanner:GetCommodityStatus(itemID)
    else
        status = ns.Scanner:IsCommodity(itemID)
    end

    local isCommodity = status ~= false
    local uncertain = status == nil

    -- Nobody to undercut, so nothing is holding the price down to what the
    -- competition charges. What the materials are worth plus the markup is
    -- the answer in both the cases below.
    if not rival then
        local market = Read("market")
        -- A random green prices from its own suffix alone, as its own item:
        -- the item's price mixes every suffix (the owner, 2026-12-02).
        if link and Util.LinkSuffix and Util.LinkSuffix(link) and ns.Prices.GetSuffixOwnValue then
            market = ns.Prices:GetSuffixOwnValue(link, "market")
        end
        local materials, markup = self:DeriveFromMaterials(itemID, knownCost)

        -- Nothing scanned, ever. Not the same as an empty auction house: an
        -- item seen before keeps its market value through an empty search, so
        -- this is only reached by something the addon has never had a price
        -- for. A stale price is still evidence and is left alone.
        if not market then
            if not materials then return nil, nil end

            return RoundForSale(materials, isCommodity), "derived",
                L.Format("no scan has priced this, so it is %s", markup), uncertain
        end

        market = math.max(1, math.floor(market))

        -- Scanned, and every listing on the book is yours. Market value is
        -- then mostly a reflection of your own prices, so holding at it means
        -- charging roughly what you charged last time for as long as nobody
        -- turns up to compete. With no competition the markup over materials
        -- is what the craft is worth selling at.
        --
        -- Only ever upwards. A market value already above the markup is a
        -- real observation of what these have sold for, and giving that up
        -- would be cutting your own price for no reason.
        --
        -- That also settles this rather than letting it run: listing at the
        -- markup pulls market value towards it over the next few scans,
        -- since your listings are the only ones in it, until market reaches
        -- the markup and holds there. The price stops moving; only the label
        -- changes, from "no competition" back to market value.
        if materials and materials > market then
            return RoundForSale(materials, isCommodity), "uncontested",
                L.Format("nothing else is listed, so it is %s", markup), uncertain
        end

        if isCommodity then return market, "market", nil, uncertain end

        return Util.ItemAuctionPrice(market), "market"
    end

    local undercut = ns.Config:Get("undercutCopper") or 0

    -- List At: Average Price (the owner said build it, 2026-11-29, from a
    -- mockup): list at the smoothed market value from scans, the same usual
    -- price Butler reads before the cut, or at the cheapest rival's price
    -- when that is higher. Never under what others ask. No market value
    -- yet falls through to the usual undercut. The player's own price, list
    -- rules and Post at Minimum Profit still apply on top (ChoosePostPrice).
    if self:ListAtAverage() then
        local market = Read("market")
        if type(market) == "number" and market > 0 then
            local cheapest = math.max(1, math.floor(rival))
            if not isCommodity then cheapest = Util.ItemAuctionPriceUp(cheapest) end
            local average = math.max(1, math.floor(market))
            if not isCommodity then average = Util.ItemAuctionPrice(average) end
            if average > cheapest then
                return average, "average", Profit.AVERAGE_WHY, uncertain
            end
            return cheapest, "match", nil, uncertain
        end
    end

    -- Overcutting (the owner, 2026-10-15): post just under the big stack
    -- rather than under a few cheap ones that will sell first anyway.
    if status == true and not (link and Util.LinkSuffix and Util.LinkSuffix(link)) then
        local over, why = self:Overcut(itemID, rival, undercut)
        if over then return over, "overcut", why, uncertain end
    end

    -- Undercut by 0c is the player turning undercutting off (asked on
    -- Discord, 2026-10-09): list at the cheapest rival's own price, for
    -- commodities and item auctions alike, and say that is why.
    --
    -- An item auction matches to the copper too: a rival at 2g 45s 37c is
    -- matched at 2g 45s 37c (a player's report, 2026-11-16). Only in the
    -- whole silver fallback does it round up, never below the rival.
    if undercut <= 0 then
        local price = math.max(1, math.floor(rival))
        if not isCommodity then price = Util.ItemAuctionPriceUp(price) end
        return price, "match", MATCH_BY_CHOICE, uncertain
    end

    if isCommodity then
        return math.max(1, math.floor(rival - undercut)), "undercut", nil, uncertain
    end

    local matchPrice = Util.ItemAuctionPrice(rival)
    local underPrice = Util.ItemAuctionPrice(math.max(1, math.floor(rival - undercut)))

    -- A rival already sitting at the lowest price the server allows leaves
    -- nothing below it, so matching is the only move.
    if underPrice >= matchPrice then
        return matchPrice, "match", L["the game won't allow a price below the rival's"]
    end

    local recipeID = ns.Cost:FindAnyRecipeForItem(itemID)

    -- Nothing makes it (a drop, a looted green): there is no cost to lose
    -- money against, so Undercut By applies as set. Holding drops at the
    -- cheapest rival's price ignored the player's own setting (a player's
    -- report, 2026-12-02).
    if not recipeID then return underPrice, "undercut", nil, uncertain end

    local recipe = ns.Recipes:GetAny(recipeID)
    -- The caller's costing when it is a plain one of this very recipe: every
    -- craft analysed was costed twice, once to show and once to check this.
    local cost = type(knownCost) == "table" and knownCost.recipeID == recipeID
        and not knownCost.apart and knownCost
        or ns.Cost:GetCraftCost(recipeID)
    local profit = ProfitAtPrice(recipe, cost, underPrice)

    if not profit then
        return matchPrice, "match",
            L.Format("the cost to make this is unknown, so dropping %s was not worth the risk",
                Util.FormatMoney(matchPrice - underPrice, { noColor = true }))
    end

    local minProfit, _, profession = self:MinimumsFor(itemID)

    if profit >= minProfit then return underPrice, "undercut" end

    if profession then
        return matchPrice, "match",
            L.Format("undercutting to %s leaves %s profit, below your %s minimum for %s",
                Util.FormatMoney(underPrice, { noColor = true }),
                Util.FormatMoney(profit, { noColor = true }),
                Util.FormatMoney(minProfit, { noColor = true }),
                ProfessionLabel(profession))
    end
    return matchPrice, "match",
        L.Format("undercutting to %s leaves %s profit, below your %s minimum",
            Util.FormatMoney(underPrice, { noColor = true }),
            Util.FormatMoney(profit, { noColor = true }),
            Util.FormatMoney(minProfit, { noColor = true }))
end

--------------------------------------------------------------------------------
-- Overcutting
--------------------------------------------------------------------------------

-- The owner asked (2026-10-15): optionally post a little up the book, just
-- under the price where the big stacks sit, when the few cheaper listings
-- below it should sell within a day. Off unless ticked (`overcutting`,
-- never rename it). Stackable goods only: gear is listed a piece at a time.
--
-- A step is the big stack when it holds at least WALL_MIN and at least
-- WALL_RATIO times everything cheaper. The cheaper ones must add up to no
-- more than a day of sales (Prices:GetUnitsSoldPerDay), the steps must be
-- read within FRESH seconds and still start at the cheapest rival, and the
-- price may sit at most CAP over the scanned market value.
Profit.OVERCUT = { WALL_MIN = 5, WALL_RATIO = 2, FRESH = 3600, CAP = 1.25 }

-- What the switch does, in Settings and on the auction house drawer.
Profit.OVERCUT_HELP = L["Posts just under the big stack when a few cheaper ones should sell within a day. Only for things that stack."]

-- List At (2026-11-29): "cheapest" (the start) lists at the cheapest
-- listing, less Undercut By; "average" lists at the average price from
-- scans, or the cheapest when that is higher. Saved as `listAt`, never
-- rename it. Overcutting only works with Cheapest Listing.
Profit.AVERAGE_WHY = L["Average price from your scans"]

function Profit:ListAtAverage()
    return ns.Config:Get("listAt") == "average"
end

function Profit:Overcutting()
    return ns.Config:Get("overcutting") == true and not self:ListAtAverage()
end

--- The overcut price for one, or nil when Overcutting is off or the book
--- does not call for it.
-- @return price, why, wall (the big stack's price), count (how many there),
--   ahead (how many cheaper ones sell first)
function Profit:Overcut(itemID, rival, undercut)
    if not self:Overcutting() or not itemID or not rival then return nil end
    local rules = Profit.OVERCUT

    local record = ns.Prices.GetTable and ns.Prices:GetTable()[itemID]
    if type(record) ~= "table" then return nil end
    local ladder = record.ladder
    if not (ns.Prices.ValidLadder and ns.Prices.ValidLadder(ladder)) then return nil end
    if type(ladder) == "string" then
        if ns.Prices.LadderFirst(ladder) ~= rival then return nil end
        ladder = ns.Prices.Ladder(record)
    end
    if ladder[1] ~= rival then return nil end
    if type(record.ladderAt) ~= "number" or time() - record.ladderAt > rules.FRESH then return nil end

    if ns.Demand and ns.Demand.Get then
        local ok, demand = pcall(ns.Demand.Get, ns.Demand, itemID)
        if ok and type(demand) == "table" and demand.level == "low" then return nil end
    end

    local perDay
    if ns.Prices.GetUnitsSoldPerDay then
        local ok, value = pcall(ns.Prices.GetUnitsSoldPerDay, ns.Prices, itemID)
        perDay = ok and tonumber(value) or nil
    end
    if not perDay or perDay <= 0 then return nil end

    local ahead, wall, count = 0, nil, nil
    for i = 1, #ladder, 2 do
        local price, units = ladder[i], ladder[i + 1]
        if i > 1 and units >= rules.WALL_MIN and units >= ahead * rules.WALL_RATIO then
            wall, count = price, units
            break
        end
        ahead = ahead + units
        if ahead > perDay then return nil end
    end
    if not wall then return nil end

    local price = math.max(1, math.floor(wall - math.max(0, undercut or 1)))
    if price <= rival then return nil end

    local market = ns.Prices.GetScanValue and ns.Prices:GetScanValue(itemID, "market")
    if market and price > market * rules.CAP then return nil end

    local why = ahead == 1 and L["1 cheaper one should sell first, then yours"]
        or L.Format("%d cheaper ones should sell first, then yours", ahead)
    return price, why, wall, count, ahead
end

--------------------------------------------------------------------------------
-- Profit at Average Price
--------------------------------------------------------------------------------

-- "Profit at Average Price:" (a Discord ask, the owner said yes 2026-12-10):
-- the Profit tab counts a craft's sale at the week's average price rather
-- than today's cheapest listing. Saved as `profitAverage`, off by default,
-- never rename it. Listing prices never change with it.
Profit.AVERAGE_DAYS = 7
-- Own scans count once there are this many readings in the week.
Profit.AVERAGE_READINGS = 3

function Profit:CountsAverage()
    return ns.Config ~= nil and ns.Config:Get("profitAverage") == true
end

--- The week's average price for one, in copper, or nil when nothing knows
--- one (the caller keeps today's price then). The daily price list's week
--- average first, then the average of your own scans this week.
-- @return copper, "list" or "scans"
function Profit:AveragePrice(itemID)
    if type(itemID) ~= "number" then return nil end

    local daily = ns.DailyPrices
    if daily and daily.Info and daily.Week and daily.Fresh then
        local ok, info = pcall(daily.Info, daily, itemID)
        if ok and type(info) == "table" and daily.Fresh(info) then
            local week = daily.Week(info)
            if type(week) == "number" and week > 0 then return math.floor(week), "list" end
        end
    end

    local prices = ns.Prices
    local record = prices and prices.ReadRecord and prices:ReadRecord(itemID)
    if type(record) == "table" and record.history ~= nil and prices.EachReading then
        local since = time() - Profit.AVERAGE_DAYS * 86400
        local sum, count = 0, 0
        -- Through History, which keeps what it unpacks: a list asks often.
        for _, t, m in prices.EachReading(prices.History and prices.History(record) or record.history) do
            if type(t) == "number" and t >= since and type(m) == "number" and m > 0 then
                sum, count = sum + m, count + 1
            end
        end
        if count >= Profit.AVERAGE_READINGS then return math.floor(sum / count), "scans" end
    end
    return nil
end

--------------------------------------------------------------------------------
-- Single recipe
--------------------------------------------------------------------------------

--- How many crafts the current bags support.
--
-- Bags only, deliberately. The crafting UI cannot pull from the bank, so
-- counting bank stock here would claim you can craft things you cannot.
--
-- The game is asked too, for the character playing while its profession
-- window is open, and the larger count wins. Forever's Reagent Economy legacy
-- perk drops the vendor reagents from class crafts such as poisons, while the
-- saved recipe still lists them, so the bags alone said "need materials" for
-- a craft the game made (Discord 2026-12-14). A reagent the game showed it
-- does not need is left out of the count, so the queue agrees after the
-- window closes, until it shows it is needed after all. The game's answer never lowers the
-- count: a recipe outside the open window can read 0.

-- [characterKey][recipeID][itemID] = the bag count when the game crafted
-- without that reagent, and [characterKey][recipeID].game: its last count. Kept for the session
-- only, never saved.
Profit.notNeeded = nil

local function IsPlaying(characterKey)
    if not (characterKey and ns.Characters and ns.Characters.IsPlaying) then return false end
    local ok, playing = pcall(ns.Characters.IsPlaying, ns.Characters, characterKey)
    return ok and playing == true
end

--- The game's own count of crafts, or nil when it can't say.
function Profit.GameCraftableCount(recipeID)
    if not (ns.Crafting and ns.Crafting.isTradeSkillOpen) then return nil end
    local api = _G.C_TradeSkillUI
    if type(api) ~= "table" or type(api.GetRecipeInfo) ~= "function" then return nil end
    local ok, count = pcall(function()
        local info = api.GetRecipeInfo(recipeID)
        local n = type(info) == "table" and info.numAvailable
        if type(n) ~= "number" or n < 0 then return nil end
        return math.floor(n)
    end)
    if ok then return count end
    return nil
end

function Profit:GetCraftableCount(recipeID, characterKey)
    local recipe, owner = ns.Recipes:GetAny(recipeID)
    if not recipe or not recipe.reagents or #recipe.reagents == 0 then return 0 end

    characterKey = characterKey or owner

    local game = IsPlaying(characterKey) and Profit.GameCraftableCount(recipeID) or nil
    local skipped = self.notNeeded and self.notNeeded[characterKey]
    skipped = skipped and skipped[recipeID]

    local possible = math.huge

    for _, reagent in ipairs(recipe.reagents) do
        -- Counted against whoever would do the crafting, not against you.
        local have = ns.Inventory:GetCharacterBagCount(characterKey, reagent.itemID)
        local canMake = math.floor(have / reagent.quantity)

        -- A reagent left out comes back once it shows it is needed: the
        -- game's count fits inside it again, or crafting used some up. One
        -- read where the game ran ahead of the bags no longer sticks.
        local markedAt = skipped and skipped[reagent.itemID]
        if markedAt and ((game and game > 0 and game <= canMake) or have < markedAt) then
            skipped[reagent.itemID] = nil
            markedAt = nil
        end

        -- The game made more than this reagent allows: it isn't needed.
        if game and game > canMake then
            self.notNeeded = self.notNeeded or {}
            self.notNeeded[characterKey] = self.notNeeded[characterKey] or {}
            skipped = self.notNeeded[characterKey][recipeID] or {}
            self.notNeeded[characterKey][recipeID] = skipped
            skipped[reagent.itemID] = have
        elseif not markedAt then
            if canMake < possible then possible = canMake end
        end
    end

    if skipped and game and game > 0 then skipped.game = game end

    -- Every reagent left out: the game's last count is all there is.
    if possible == math.huge then possible = (skipped and skipped.game) or 0 end
    if game and game > possible then possible = game end
    return possible
end

--- What one craft is short of, counted against whoever would craft it, the
--- same bags GetCraftableCount reads.
-- @return { held = materials you have enough of, total = how many it takes,
--   missing = { { itemID, have, need }, ... } in the recipe's order }, or nil
--   for a recipe with no materials known
function Profit:MissingMaterials(recipeID, characterKey)
    local recipe, owner = ns.Recipes:GetAny(recipeID)
    if not recipe or not recipe.reagents or #recipe.reagents == 0 then return nil end

    characterKey = characterKey or owner
    local result = { held = 0, total = #recipe.reagents, missing = {} }

    -- A reagent the game showed it does not need (GetCraftableCount) is never
    -- called missing.
    local skipped = self.notNeeded and self.notNeeded[characterKey]
    skipped = skipped and skipped[recipeID]

    for _, reagent in ipairs(recipe.reagents) do
        local need = reagent.quantity or 1
        local have = ns.Inventory:GetCharacterBagCount(characterKey, reagent.itemID) or 0
        if have >= need or (skipped and skipped[reagent.itemID]) then
            result.held = result.held + 1
        else
            result.missing[#result.missing + 1] = { itemID = reagent.itemID, have = have, need = need }
        end
    end

    return result
end

--- How much having some already drags a craft down the ranking.
--
-- There is no cap to configure and deliberately so. The reason a craft you
-- already hold ten of is a worse use of the next hour than an equally
-- profitable one you hold none of is not a rule about inventory -- it is that
-- the eleventh only sells once the other ten have, so the gold comes back
-- roughly ten times slower. Profit per unit of time, not profit.
--
-- Hence dividing rather than filtering: hold none and nothing changes at all,
-- hold some and the craft slides down by about as much as it deserves. Nothing
-- is ever hidden by this, so a craft cannot silently vanish from the list.
local function StockDivisor(pipeline)
    local weight = ns.Config:Get("stockPenalty")
    if weight == nil then weight = 1 end

    if weight <= 0 or not pipeline or pipeline <= 0 then return 1 end

    return 1 + (pipeline * weight)
end

--- The value a craft is ranked on: its profit, set against what you already
--- have of it.
--
-- A loss is left alone. Dividing a negative number by a larger divisor moves it
-- closer to zero, which would promote the worst crafts in the list for the sole
-- reason that you are already sitting on a pile of them.
local function RankValue(analysis, field)
    local value = analysis[field]
    if value == nil then return -math.huge end

    if value > 0 then
        return value / (analysis.stockDivisor or 1)
    end

    return value
end

--- How many CRAFTS fit in the room left under the posted limit.
--
-- The limit and the room under it are counted in ITEMS, because that is what
-- goes up for sale. Every queue is counted in CRAFTS. A recipe that yields
-- five per craft makes those two numbers differ by five, so clamping a craft
-- count straight against the item room lets a limit of ten become fifty items
-- on the auction house.
--
-- quantityMin rather than the average yield, matching Logic/Queue.lua,
-- Logic/Crafting.lua and Data/Auctions.lua: the panes must agree with each
-- other on the same recipe, and a fraction of a craft is not a thing.
--
-- Any room at all allows one craft. You cannot make part of one, and refusing
-- the craft outright would stall a queue on a recipe that still has shelf
-- space.
local function RoomInCrafts(room, recipe)
    if room == nil then return nil end
    if room <= 0 then return 0 end

    local perCraft = math.max(1, (recipe and recipe.quantityMin) or 1)

    return math.max(1, math.floor(room / perCraft))
end

-- Exposed for tools/test_mail.lua. These two decide the order of the list the
-- player actually reads, and they are the part most likely to want tuning, so
-- they are testable without standing up the whole analysis.
Profit._StockDivisor = StockDivisor
Profit._RankValue = RankValue

-- Exposed for tools/test_craftroom.lua, and called directly by the panes
-- when they hold a recipe but no analysis.
Profit.RoomInCrafts = RoomInCrafts

--- What the Profit tab's Max button fills in: whichever runs out first,
--- materials or room under the limit. Room left at all allows one craft,
--- but none left is 0. It said 1 there, and Add queued one past the limit.
---
--- With no Keep in Stock set, `learnedRoom` (crafts up to what your sales
--- taught) is the answer, as Queue All has it: "0/3" fills in 3 (a player
--- asked, the owner said yes, 2026-10-22).
function Profit.MaxCrafts(craftableNow, roomInCrafts, learnedRoom)
    if roomInCrafts == nil and learnedRoom ~= nil then return math.max(0, learnedRoom) end
    if roomInCrafts and roomInCrafts <= 0 then return 0 end

    local most = math.max(1, craftableNow or 1)
    if roomInCrafts then most = math.max(1, math.min(most, roomInCrafts)) end
    return most
end

--- What one unit listed at a price pays once sold: the price, less the
--- auction house's cut and the deposits lost to relisting. A deposit not yet
--- known counts as none, so this never undersells the listing.
function Profit:NetFromListing(itemID, unitPrice)
    local cut = ns.Config:Get("auctionCut") or 0.05
    local lost = Profit.LostListings(itemID)
    if lost <= 0 then return unitPrice * (1 - cut) end
    return unitPrice * (1 - cut) - Profit.LostDepositEach(itemID) * lost
end

--- What one unit listed at a price is worth when choosing between the
--- auction house and a vendor: `NetFromListing`, less one deposit when that
--- counts none. A listing that runs out keeps its deposit, so beating the
--- vendor by less than one deposit is not worth the risk (2026-11-09). The
--- Sell list (Posting.VendorPaysMore) and Butler's `auction` read this one
--- answer, so the two never disagree on the same item.
function Profit:NetAfterRisk(itemID, unitPrice)
    local ok, keep, off = pcall(Profit.RiskOf, itemID)
    if not ok then return unitPrice end
    return unitPrice * keep - off
end

--- NetAfterRisk's two numbers for an item: the share of a price kept after
--- the cut, and the deposits that come off. They don't turn on the price, so
--- a caller weighing two prices for one item (Butler) asks once.
-- @return keep, off  -- the net is unitPrice * keep - off
function Profit.RiskOf(itemID)
    local cut = ns.Config:Get("auctionCut") or 0.05
    local lost = Profit.LostListings(itemID)
    return 1 - cut, Profit.LostDepositEach(itemID) * math.max(1, lost)
end

--- What one unit's share of a lost deposit is: the remembered share, but
--- never under the least deposit (1c) spread over a listing. A listing is
--- taken as the biggest one seen, else a full stack, else one item, so a
--- cheap thing listed alone still loses its whole least deposit when it runs out.
function Profit.LostDepositEach(itemID)
    -- "Ignore Deposit:" (a player asked, the owner said build it, 2026-11-14):
    -- ticked, no deposit is counted anywhere profit or sell advice is worked out.
    if ns.Config and ns.Config:Get("ignoreDeposit") == true then return 0 end
    local posting = ns.Posting
    local each = (posting and posting.GetCachedUnitDeposit and posting:GetCachedUnitDeposit(itemID)) or 0
    local record = posting and ns.db and ns.db.deposits and ns.db.deposits[itemID]
    local size = type(record) == "table" and tonumber(record.quantity) or nil
    if not size and ns.Util and ns.Util.GetMaxStackSize then
        local ok, stack = pcall(ns.Util.GetMaxStackSize, itemID)
        if ok then size = tonumber(stack) end
    end
    size = math.max(1, math.floor(size or 1))
    return math.max(each, LeastDeposit() / size)
end

--- About what a listing of `quantity` paid to go up, for one that came back
--- (expired or cancelled): the deposit remembered for the item, at any
--- listing length. nil when none was ever seen. Saved on the ledger entry
--- when its mail is read, so a later deposit can't change it (a player
--- asked, the owner said build it, 2026-12-04).
function Profit.DepositForListing(itemID, quantity)
    local posting = ns.Posting
    if not (itemID and posting and posting.DepositFromRecord and ns.db and ns.db.deposits) then
        return nil
    end
    local ok, deposit = pcall(posting.DepositFromRecord, ns.db.deposits[itemID], quantity)
    if ok and type(deposit) == "number" and deposit > 0 then return math.floor(deposit) end
    return nil
end

--- The deposit an expired or cancelled ledger entry lost, as the Sales tab
--- counts it: 0 for a sale, an entry from before this was saved, or with
--- Ignore Deposit ticked.
function Profit.LostDepositOf(entry)
    if type(entry) ~= "table" or (entry.kind ~= "expired" and entry.kind ~= "removed") then return 0 end
    if ns.Config and ns.Config:Get("ignoreDeposit") == true then return 0 end
    local lost = tonumber(entry.lostDeposit)
    return (lost and lost > 0) and lost or 0
end

--- How many deposits a sale is expected to lose.
--
-- The auction house hands the deposit back with the money when an item
-- sells, so only a listing that runs out or is cancelled keeps it. The
-- saved `expectedRelists` counts the listings it takes to sell (1, the
-- default, sells on the first), so the deposits lost are one fewer. Counting
-- one deposit on every sale took it off profit twice over.
--
-- An item that sells slowly (Demand "low") is expected to run out once
-- before it sells, so it loses at least one deposit (the owner, 2026-10-20).
-- @param itemID optional; without it only the saved number counts
function Profit.LostListings(itemID)
    local listings = tonumber(ns.Config:Get("expectedRelists")) or 1
    local lost = math.max(0, math.floor(listings) - 1)
    if itemID and lost < 1 and ns.Demand and ns.Demand.Get then
        local ok, demand = pcall(ns.Demand.Get, ns.Demand, itemID)
        if ok and type(demand) == "table" and demand.level == "low" then lost = 1 end
    end
    return lost
end

--------------------------------------------------------------------------------
-- Ways to turn a craft into gold
--------------------------------------------------------------------------------

-- A player's request (Discord, 2026-10-06): see what a craft makes sold at
-- the auction house, sold to a vendor and disenchanted, and rank the list by
-- whichever is picked. "best" takes whichever pays most, as the Level Up
-- tab's GETS BACK does. Ties go to the vendor, then the auction house: the
-- surer sale.
Profit.WAYS = { "vendor", "auction", "disenchant" }

-- What the Profit tab's switch offers, in its order.
-- "vendordisenchant" (a player asked, 2026-11-12) leaves the auction house
-- out and takes whichever of vendor and disenchant pays more.
Profit.METHODS = { "best", "auction", "vendor", "vendordisenchant", "disenchant" }

-- The ways each method that weighs more than one way picks from, in tie
-- order. A method not listed here counts its own way alone.
Profit.METHOD_WAYS = {
    best = Profit.WAYS,
    vendordisenchant = { "vendor", "disenchant" },
}

-- Short names, for the VIA column and the switch.
Profit.WAY_LABELS = { auction = L["AH"], vendor = L["Vendor"], disenchant = L["DE"] }

--- The source tag that rides after a profit number where there is no VIA
--- column: "(AH)", "(Vendor)" or "(DE)", in that way's colour. "" for none.
--- Colours text the way a profit came by (AH blue, Vendor cream gold, DE
--- purple); the text as it is when the way has no colour.
function Profit.WayColored(way, text)
    local Theme = ns.Theme
    local color = way and Theme and Theme.colors and Theme.colors["way_" .. way]
    if type(color) == "table" and color[1] then
        return string.format("|cff%02x%02x%02x%s|r", math.floor(color[1] * 255 + 0.5),
            math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5), text)
    end
    return text
end

--- "(AH)", "(Vendor)" or "(DE)" in the way's colour, put after a profit
--- number; "" when no way is known.
function Profit.WayTag(way)
    local label = way and Profit.WAY_LABELS[way]
    if not label then return "" end
    return Profit.WayColored(way, L.Format("(%s)", label))
end

-- How /bts why names where a material's price came from (Cost's sources).
local SOURCE_NOTES = {
    buy = L["buy"], vendor = L["vendor"], craft = L["craft"], owned = L["owned"],
}

-- Why a craft has no profit when the list is ranked by one way only.
local NO_WAY_REASON = {
    auction = L["no auction price"],
    vendor = L["no vendor price"],
    disenchant = L["cannot be disenchanted"],
    vendordisenchant = L["no vendor price"],
}

--- Can one of your characters disenchant this? Read from what each last
--- recorded, so an alt counts without logging in. nil when nobody knows
--- Enchanting. On Forever any Enchanting skill breaks any item.
local function CanDisenchant(itemID)
    local Disenchant = ns.Disenchant
    if Disenchant and Disenchant.AnyEnchanter then return Disenchant:AnyEnchanter() or nil end
    if not (Disenchant and Disenchant.GetBestEnchanter) then return nil end

    local skill = Disenchant:GetBestEnchanter()
    if skill == nil then return nil end
    return true
end

--- The method the Profit tab and its commands rank by: Settings' choice,
--- or "best".
function Profit:GetMethod()
    local method = ns.Config:Get("profitBy")
    for _, known in ipairs(self.METHODS) do
        if known == method then return method end
    end
    return "best"
end

--- The Profit: drop-down's choices, in Profit.METHODS order. My Crafts and
--- Recipes to Learn show the same drop-down (a player saw "(Vendor)" on
--- every Recipes to Learn row and could not tell why, 2026-11-21).
function Profit.MethodOptions()
    local labels = Profit.WAY_LABELS or {}
    local options = { { text = L["Profit: Best"], value = "best" } }
    for _, method in ipairs(Profit.METHODS) do
        if labels[method] then
            options[#options + 1] = { text = L.Format("Profit: %s", labels[method]), value = method }
        elseif method == "vendordisenchant" then
            -- The AH left out, for a player who finds it slow (asked 2026-11-12).
            options[#options + 1] = { text = L["Profit: Vendor and DE"], value = method,
                tooltip = L["Counts vendor and disenchant money. Leaves the AH out."] }
        end
    end
    return options
end

--- The profession picked on the Profit tab, shared by My Crafts, All
--- Recipes and Recipes to Learn (a player's ask, 2026-11-27: pick
--- Engineering on one and the others jumped to another profession). Kept
--- by English name, false for All professions, for this session only.
--- Each view keeps the version it last took and takes a newer pick on its
--- next redraw; a view that lacks the profession falls back on its own.
local picked = { version = 0, english = nil }

--- A view's profession drop-down was changed.
-- @param english  the English profession name, or nil/false for all
function Profit.PickProfession(english)
    picked.version = picked.version + 1
    picked.english = type(english) == "string" and english or false
end

--- The shared pick: its version (0 until one is made) and the English
--- name, or false for All professions.
function Profit.PickedProfession()
    return picked.version, picked.english
end

--- The English name of a skill line's profession, or nil.
function Profit.ProfessionOfLine(skillLineID)
    local lines = ns.Recipes and ns.Recipes.SKILL_LINE_PROFESSIONS
    return type(lines) == "table" and skillLineID ~= nil and lines[skillLineID] or nil
end

--- Set the Profit: choice, from either drop-down. The pane beside the
--- profession window counts the same way, so it redraws too.
function Profit:SetMethod(method)
    ns.Config:Set("profitBy", method)
    local pane = ns.CraftPanel
    if pane and pane.RequestRefresh and pane.IsShown and pane:IsShown() then
        pane:RequestRefresh()
    end
end

--- The ways a craft can be turned into gold, for the row tooltip, the
--- detail pane and /bts why. Empty when there is only one: the profit
--- already says it.
-- @return { { way, label, profit, chosen, note }, ... } in Profit.WAYS order
function Profit:DescribeWays(analysis)
    local lines = {}
    local ways = analysis and analysis.ways
    if not ways then return lines end

    local labels = { auction = L["If sold at AH"], vendor = L["If vendored"], disenchant = L["If disenchanted"] }

    for _, way in ipairs(self.WAYS) do
        local option = ways[way]
        if option then
            local note
            if way == "disenchant" then
                if option.canDisenchant == nil then
                    note = L["no enchanter"]
                elseif option.canDisenchant == false then
                    note = L["skill too low"]
                end
            end
            lines[#lines + 1] = { way = way, label = labels[way], profit = option.profit,
                chosen = analysis.via == way, note = note }
        end
    end

    if #lines < 2 then return {} end
    return lines
end

--- Full profitability breakdown for one recipe.
--
-- @param method nil for the sale the Sell tab would make (max(auction,
--   vendor), the house rule), "best" for whichever of auction, vendor and
--   disenchanting pays most, or one of those alone. analysis.ways holds
--   all three either way, and analysis.via names the one the profit is for.
--- What a craft makes a day on the auction house: its profit each times
--- about how many sell a day (Prices:GetUnitsSoldPerDay, the Stats tab's
--- number), no more than Keep in stock lists at once. The Profit tab's
--- A DAY, in place of gold an hour, which said nothing of whether it sells
--- (the owner, 2026-10-16). Only for a craft sold on the auction house.
--- A craft with a wait (analysis.cooldown, from CooldownFor) counts no more
--- than can be made a day: Mooncloth every 4 days is 0.25 (a Discord
--- player, the owner said build it 2026-11-28).
-- @return copper a day, how many that counts, true when Keep in stock
--         cut the count, and true when the wait cut it; nil while there
--         is no sales estimate
function Profit:PerDay(analysis, itemID)
    if analysis.via ~= "auction" or type(analysis.profitPerUnit) ~= "number" then return nil end
    local ok, sells = pcall(ns.Prices.GetUnitsSoldPerDay, ns.Prices, itemID)
    if not ok or type(sells) ~= "number" or sells <= 0 then return nil end

    local capped = false
    if ns.Auctions and ns.Auctions.GetLimit then
        local fine, limit = pcall(ns.Auctions.GetLimit, ns.Auctions, itemID)
        limit = fine and tonumber(limit) or 0
        if limit > 0 and sells > limit then sells, capped = limit, true end
    end
    local byWait = false
    local cooldown = analysis.cooldown
    if type(cooldown) == "table" and type(cooldown.perDay) == "number" and cooldown.perDay < sells then
        sells, capped, byWait = cooldown.perDay, false, true
    end
    return analysis.profitPerUnit * sells, sells, capped, byWait
end

--------------------------------------------------------------------------------
-- Crafts with a wait (the owner said build it, 2026-11-28)
--------------------------------------------------------------------------------
--
-- Mooncloth, transmutes and the like can be made once a wait. A DAY counts
-- one per wait (PerDay), the row says Ready or the time left after the
-- name, MAKE is 1 when ready and 0 while waiting, and GOLD/HR shows --.
-- Which crafts: Cost:IsCooldownCraft, the same test as RoadPlan.OnCooldown.
-- How long: Cooldowns:WaitFor. Tested in tools/test_profitcooldowns.lua.

--- { wait, perDay, readyAt } for a craft with a wait, for the character who
--- would make it; nil for any other craft. readyAt nil means ready.
function Profit:CooldownFor(recipeID, recipe, characterKey)
    local Cost, Cooldowns = ns.Cost, ns.Cooldowns
    if not (Cost and Cost.IsCooldownCraft and Cooldowns and Cooldowns.WaitFor) then return nil end
    local ok, has = pcall(Cost.IsCooldownCraft, Cost, recipeID, recipe)
    if not ok or has ~= true then return nil end
    local wait = Cooldowns:WaitFor(recipeID)
    local readyAt = Cooldowns:ReadyAtFor(characterKey, recipeID, type(recipe) == "table" and recipe.name or nil)
    return { wait = wait, perDay = Cooldowns.DAY / wait, readyAt = readyAt }
end

--- When the craft is ready, as a row shows it: for the character who would
--- make it, or the soonest of every character who knows it (`everyone`,
--- with All Characters ticked). nil means ready now.
function Profit.CooldownReadyAt(analysis, everyone)
    local cooldown = analysis and analysis.cooldown
    if type(cooldown) ~= "table" then return nil end
    local readyAt = cooldown.readyAt
    if everyone and ns.Cooldowns and ns.Cooldowns.SoonestFor then
        readyAt = ns.Cooldowns:SoonestFor(analysis.recipeID, analysis.name, analysis.owner)
    end
    if readyAt and readyAt <= time() then return nil end
    return readyAt
end

--- How many MAKE shows: 1 at most for a craft with a wait, and 0 while it
--- waits; the plain count for any other craft.
function Profit.MakeNow(analysis)
    local count = analysis and analysis.craftableNow or 0
    if type(analysis) == "table" and type(analysis.cooldown) == "table" then
        if Profit.CooldownReadyAt(analysis) then return 0 end
        return math.min(count, 1)
    end
    return count
end

local HOURGLASS = "|TInterface\\Icons\\INV_Misc_PocketWatch_01:0|t"

--- The name with the mark after it: "Ready" in green, or the time left
--- muted. The name alone for a craft with no wait.
function Profit.WithCooldownMark(name, analysis, everyone)
    if type(analysis) ~= "table" or type(analysis.cooldown) ~= "table" then return name end
    local colors = ns.COLORS or {}
    local readyAt = Profit.CooldownReadyAt(analysis, everyone)
    if readyAt then
        local left = ns.Cooldowns and ns.Cooldowns.LeftText(readyAt - time()) or ""
        return ("%s  %s |c%s%s|r"):format(name, HOURGLASS, colors.muted or "ff857c68", left)
    end
    return ("%s  %s |c%s%s|r"):format(name, HOURGLASS, colors.profit or "ff4fd17a", L["Ready"])
end

--- How often it can be made, in words.
function Profit.CooldownWaitText(wait)
    wait = tonumber(wait) or 86400
    if wait >= 86400 * 1.5 then
        return L.Format("You can make one every %d days.", math.floor(wait / 86400 + 0.5))
    elseif wait >= 86400 * 0.75 then
        return L["You can make one a day."]
    end
    return L.Format("You can make one every %d hours.", math.max(1, math.floor(wait / 3600 + 0.5)))
end

--- A count a day as the tooltip says it: "0.25", "1.5", "4".
function Profit.CountText(count)
    count = tonumber(count) or 0
    if count >= 10 then return ("%d"):format(math.floor(count + 0.5)) end
    local text = ("%.2f"):format(count):gsub("0+$", ""):gsub("%.$", "")
    return text
end

--- The tooltip lines for a craft with a wait, in order: { text, ready }
--- where `ready` is true for the green Ready line. `perDayNote` adds "So it
--- counts N a day." when the wait is what holds A DAY back.
function Profit.CooldownLines(analysis, everyone, perDayNote)
    local lines = {}
    if type(analysis) ~= "table" or type(analysis.cooldown) ~= "table" then return lines end
    lines[#lines + 1] = { text = Profit.CooldownWaitText(analysis.cooldown.wait) }
    if perDayNote and analysis.perDayByWait then
        lines[#lines + 1] = { text = L.Format("So it counts %s a day.", Profit.CountText(analysis.perDaySells)) }
    end
    local readyAt = Profit.CooldownReadyAt(analysis, everyone)
    if readyAt then
        lines[#lines + 1] = { text = L.Format("Ready in %s", ns.Cooldowns.LeftText(readyAt - time())) }
    else
        lines[#lines + 1] = { text = L["Ready"], ready = true }
    end
    return lines
end

--- What one of a recipe's output cost to make, as Analyse gives it in
--- `costPerUnit` for the sale the Sell tab would make (method nil), and
--- nothing else. The Sell list and a List click ask only this, for every
--- crafted stack in the bags, and the whole analysis (stock, skill-ups,
--- disenchanting, craft time, sales) was worked out each time to get it.
--- nil wherever Analyse leaves costPerUnit unset: no recipe or output, a
--- craft that binds on pickup, an output nothing prices, a reagent with no
--- price. Checked against Analyse in tools/test_salecost.lua.
function Profit:UnitCostForSale(recipeID)
    local recipe = ns.Recipes:GetAny(recipeID)
    if not recipe or not recipe.outputItemID then return nil end

    local itemID = recipe.outputItemID
    if Util.IsBoundOnPickup and Util.IsBoundOnPickup(itemID) == true then return nil end

    local cost = ns.Cost:GetCraftCost(recipeID)
    if not cost or not cost.priceable then return nil end

    -- Priced by a vendor or by a listing; either is enough for Analyse.
    if not Util.GetVendorSellPrice(itemID) and not self:ChoosePostPrice(itemID, cost) then return nil end

    return cost.perUnit
end

-- @param counted  true when no method is given but the profit is for showing
--   (AnalyseCounted), not for the listing the Sell tab would make
-- @param sale  optional, for a caller after the money alone (Butler): a
--   table, with the costing in `cost` when it has one. What each way pays,
--   `via`, `cost` and `priceable` are as ever; the craft time, skill-up,
--   wait, stock, sales and ages are left out.
function Profit:Analyse(recipeID, characterKey, method, counted, sale)
    local recipe, owner = ns.Recipes:GetAny(recipeID)
    if not recipe then return nil end

    local crafter = characterKey or owner

    local analysis = {
        recipeID = recipeID,
        name = recipe.name,
        outputItemID = recipe.outputItemID,
        skillLineID = recipe.skillLineID,
        owner = crafter,
        ownerName = ns.Recipes:GetCharacterName(crafter),
        -- For the narrow WHO column; the full name goes in the row's tooltip.
        ownerShortName = ns.Recipes.GetShortCharacterName
            and ns.Recipes:GetShortCharacterName(crafter) or nil,
        isMine = crafter == ns.Config:GetCharacterKey(),
    }

    local cost = sale and sale.cost or ns.Cost:GetCraftCost(recipeID)
    analysis.cost = cost

    -- Whether the character playing can make it: an alt's recipe, or one of
    -- a dropped profession, has no time or gold an hour (a player asked,
    -- 2026-10-09), since those only mean something for crafts you can cast.
    local myRecipe = ns.Recipes.Get and ns.Recipes:Get(recipeID)
    analysis.knownByMe = myRecipe ~= nil and not (ns.Recipes.IsDropped
        and ns.Recipes:IsDropped(myRecipe, ns.Config:GetCharacterKey()))

    -- How long one takes, sub-crafts included, before the early exits: the
    -- time needs no price.
    if ns.CraftTime and cost and analysis.knownByMe and not sale then
        local timing = ns.CraftTime:ForCost(recipeID, cost)
        analysis.craftTime = timing
        analysis.craftSeconds = timing.seconds
    end

    -- Read before the early exits below, so a craft that cannot be priced can
    -- still say it would raise your skill.
    analysis.skillUp = not sale and ns.SkillUp and ns.SkillUp:GetForRecipe(recipeID, recipe) or nil

    -- A craft with a wait, read before the early exits too: the mark after
    -- the name needs no price (CooldownFor).
    analysis.cooldown = not sale and self:CooldownFor(recipeID, recipe, crafter) or nil

    if not recipe.outputItemID then
        -- Enchants and similar have no sellable output item.
        analysis.reason = L["makes nothing that can be sold"]
        return analysis
    end

    -- What the craft is worth disenchanted, read before the early exits
    -- below: a craft that cannot be sold may still be worth breaking down.
    -- Shown beside the sale price, never ranked on.
    if ns.Disenchant then
        analysis.disenchantable = ns.Disenchant:IsDisenchantable(recipe.outputItemID) or nil
        if analysis.disenchantable then
            local breakdown
            analysis.disenchantValue, analysis.disenchantPartial, breakdown =
                ns.Disenchant:GetValue(recipe.outputItemID)

            -- The material a disenchant most often gives, whose price's
            -- age is the age of a disenchant profit. Every outcome counts
            -- toward the average now, so `counted` no longer picks one out:
            -- read that way, the age was the rarest material's (the shard).
            for _, outcome in ipairs((breakdown and breakdown.outcomes) or {}) do
                if outcome.likely or (outcome.likely == nil and outcome.counted) then
                    analysis.disenchantMaterial = outcome.itemID
                    break
                end
            end
        end
    end

    -- Binds on pickup: the thing made is soulbound the moment it exists, so
    -- it can never be listed. A vendor still buys it and it can still be
    -- disenchanted (a player's report, 2026-11-17), so only the auction
    -- house is left out: ranked by AH, or as the sale the Sell tab would
    -- make (method nil), it stays out of the list and off the skill-up star,
    -- while "Show unpriced" and the craft pane still show it with its
    -- skill-up colour. Under Best, Vendor, DE and Vendor and DE it is costed
    -- like any craft, from the ways left. Unknown (not cached yet) is kept:
    -- the tab redraws when the item arrives, and a craft that may well sell
    -- should not vanish on a guess.
    local soulbound = Util.IsBoundOnPickup and Util.IsBoundOnPickup(recipe.outputItemID) == true
    if soulbound then
        analysis.soulbound = true
        if method == nil or method == "auction" then
            analysis.reason = SOULBOUND_REASON
            return analysis
        end
    end

    -- Revenue is what you will actually be paid, which means undercutting the
    -- cheapest listing rather than assuming you get the market average. If
    -- nothing is listed there is no competition to undercut, so the smoothed
    -- market value is the only estimate available.
    -- "rival" excludes your own auctions. If the only listing is yours there is
    -- nobody to undercut, so we hold at market rather than walking our own
    -- price down a copper at a time.
    local competitor = not soulbound and ns.Prices:GetValue(recipe.outputItemID, "rival") or nil

    -- Shown for context so the full picture is visible: the overall cheapest
    -- listing and your own, alongside the rival price actually being undercut.
    local priceRecord = ns.Prices:Get(recipe.outputItemID)
    analysis.overallMin = priceRecord and priceRecord.min or nil
    analysis.ownListing = priceRecord and priceRecord.ownMin or nil

    -- Priced through the same chooser the Sell tab posts at, so the profit
    -- shown here is the profit of the listing that would actually be made.
    -- On an item auction that may be a match rather than an undercut, because
    -- the server will not take a price with copper in it. No sale flag:
    -- Post at Minimum Profit is for listing what is in the bags, and here it
    -- would make every craft look worth making.
    local unitRevenue, basis, _, uncertain
    if not soulbound then
        unitRevenue, basis, _, uncertain = self:ChoosePostPrice(recipe.outputItemID, cost)
    end

    -- When nobody else is selling ("uncontested") the Sell tab lists at the
    -- materials plus the markup, but nobody has paid that. Profit is counted
    -- at the market value, what it last sold for, as Level Up and the
    -- tooltip do (a player's report, 2026-11-22: a helm ranked first at 8g
    -- that sold for 5g). The listing price is kept in listsAt for showing.
    if basis == "uncontested" then
        local market = ns.Prices:GetValue(recipe.outputItemID, "market")
        if type(market) == "number" and market > 0 then
            analysis.listsAt = unitRevenue
            unitRevenue = math.floor(market)
        end
    end

    -- Profit at Average Price (a Discord ask, 2026-12-10): one odd listing,
    -- a 75s posting on a 7s item, should not make a craft look like gold.
    -- On, the Profit tab counts the week's average instead (AveragePrice).
    -- Off by default. Only for the tab (method given), never for the sale
    -- the Sell tab would make, and never for what gets listed.
    --
    -- An average over the cheapest listing is not a sale anyone makes today
    -- (a player's report, 2026-12-22: a bar listed at 7s 94c counted at
    -- 48s 05c). So the profit shown counts that listing instead, with this switch or
    -- List At: Average Price, and the listing itself stays as set. A price
    -- the player set for the item is left alone.
    local sellsAt = (method ~= nil or counted) and competitor and unitRevenue and Profit.RIVAL_BASES[basis]
        and math.max(1, math.floor(competitor)) or nil
    if sellsAt and basis == "average" and sellsAt < unitRevenue then
        analysis.countsCheapest, analysis.listsAt = true, unitRevenue
        unitRevenue, basis = sellsAt, "undercut"
    end
    if method ~= nil and unitRevenue and self:CountsAverage() then
        local average, from = self:AveragePrice(recipe.outputItemID)
        if average and sellsAt and sellsAt < average then
            -- Overcutting lists above the cheapest one.
            if unitRevenue > sellsAt then
                analysis.countsCheapest, analysis.listsAt = true, unitRevenue
                unitRevenue = sellsAt
            end
        elseif average then
            unitRevenue, basis, uncertain = average, "average", nil
            analysis.listsAt = nil
            analysis.priceAverage = from
        end
    end

    -- The listing on its own, kept for analysis.ways before a vendor that
    -- pays more takes its place below.
    local listPrice, listBasis, listUncertain = unitRevenue, basis, uncertain

    -- Worth whichever pays more, that listing or a vendor (the house rule:
    -- max(auction, vendor)). Under what a vendor pays, Posting refuses the
    -- listing anyway, so the vendor is the sale that would be made. A craft
    -- shown as a loss and hidden could be making money at the vendor.
    --
    -- Compared on what each puts in your pocket, as Vendor Flips compares
    -- (a player's report, 2026-10-02): a listing loses the house's cut and its
    -- deposit, a vendor pays in full. A 1g listing against a 97s vendor price
    -- is the vendor's sale, though 1g is the bigger number.
    local vendor = Util.GetVendorSellPrice(recipe.outputItemID)
    if vendor and (not unitRevenue
            or vendor >= self:NetFromListing(recipe.outputItemID, unitRevenue)) then
        unitRevenue, basis, uncertain = vendor, "vendor", nil
    end

    analysis.priceBasis = basis
    -- Set when the price above is the materials-plus-markup estimate rather
    -- than anything the auction house said. Every display of the number
    -- checks this: an estimate presented as a market price is how you end up
    -- crafting for a demand that was never measured.
    analysis.priceDerived = basis == "derived" or nil
    -- Set when the item is scanned but every listing is yours, so the price
    -- above is the markup over materials rather than what anyone else
    -- charges. Told apart from priceDerived because there IS scan data here,
    -- and the age and confidence beside it are real.
    analysis.priceUncontested = basis == "uncontested" or nil
    -- Set when nobody has been able to say whether the output sells as a
    -- commodity or an item auction, so the price above is the plain undercut
    -- and may round to a silver when it is actually listed.
    analysis.priceUncertain = uncertain or nil

    if competitor then
        analysis.competitorPrice = competitor
        analysis.undercut = true
        analysis.matchedRival = basis == "match"
    else
        analysis.undercut = false
        analysis.youHoldLowest = not soulbound and ns.Prices:HoldsLowest(recipe.outputItemID) or nil
    end

    -- What you already hold, listed or otherwise. Crafting past this gets
    -- you nothing you do not already own, and ties up gold doing it. Read
    -- before the price checks below, since none of it needs a price: a craft
    -- with no price still has a Keep in stock limit.
    local room, posted, onHand, queued, limit, inMail, waiting, extra = nil, 0, 0, 0
    if not sale then
        room, posted, onHand, queued, limit, inMail, waiting, extra =
            ns.Auctions:GetRoom(recipe.outputItemID)
    end

    analysis.posted = posted
    analysis.onHand = onHand
    analysis.inMail = inMail or 0
    analysis.stock = posted + onHand + analysis.inMail
    analysis.queuedElsewhere = queued
    analysis.postLimit = limit
    analysis.postRoom = room
    analysis.roomInCrafts = RoomInCrafts(room, recipe)
    analysis.atPostLimit = room ~= nil and room <= 0
    -- Held back only by "Wait until it runs low", not by the limit itself.
    analysis.waitingForLow = waiting == true
    analysis.restockAt = waiting and ns.Auctions:GetRestockAt() or nil
    analysis.fastSellerExtra = extra or 0
    -- The limit as set, without the fast-seller extra: what the Keep in
    -- stock box shows and saves, or each edit would add the extra again.
    analysis.baseLimit = room ~= nil and math.max(0, (limit or 0) - (extra or 0)) or 0
    -- With no number set, what your sales taught: Queue All and a sale's
    -- restock use it, and the detail pane says so.
    analysis.learnedLimit = not sale and room == nil and ns.Auctions.GetLearnedLimit
        and ns.Auctions:GetLearnedLimit(recipe.outputItemID) or nil
    -- And the crafts that leaves room for, which Max fills in.
    if analysis.learnedLimit then
        local learnedRoom = ns.Auctions:GetRoom(recipe.outputItemID, nil, true)
        analysis.learnedRoomInCrafts = RoomInCrafts(learnedRoom, recipe)
    end

    -- Ranked by disenchanting, a craft no auction or vendor prices may
    -- still be worth breaking down.
    local countsDisenchant = (method == "best" or method == "disenchant"
        or method == "vendordisenchant")
        and analysis.disenchantValue ~= nil

    if not unitRevenue and not countsDisenchant then
        -- A craft can land here with priced materials when the estimate is
        -- switched off, and with unpriced ones either way; the reason below
        -- covers both, since the output is what has no price in each.
        analysis.reason = soulbound and SOULBOUND_REASON or L["output has no price data"]
        return analysis
    end

    if not cost or not cost.priceable then
        analysis.reason = L["a reagent has no price data"]
        analysis.unpriced = cost and cost.unpriced or nil
        return analysis
    end

    local yield = cost.yield or 1

    analysis.yield = yield

    -- One item disenchanted against one item sold at the price above.
    if analysis.disenchantValue and unitRevenue and analysis.disenchantValue > unitRevenue then
        analysis.disenchantBeatsSale = true
    end

    analysis.totalCost = cost.total
    analysis.costPerUnit = cost.perUnit

    local auctionCut = ns.Config:Get("auctionCut") or 0.05

    -- Every way to turn the craft into gold, each costed in full.
    local ways = {}

    if listPrice then
        local revenue = listPrice * yield
        local cut = revenue * auctionCut

        -- The deposit is paid up front and comes back when the item sells,
        -- so only the listings expected to run out first cost it.
        -- Each item's share of a listing's deposit, not a whole listing's:
        -- one craft goes up in a stack with the rest, and a stack pays one
        -- deposit. Charging the 1s least deposit to every craft made a
        -- 2s 60c oil from 2s of materials read as a 54c loss (a player's
        -- report, 2026-11-08), and ten queued as a 5s loss.
        local held = HeldDeposit(recipe.outputItemID, yield)
        local deposit = Profit.LostDepositEach(recipe.outputItemID) * yield
            * Profit.LostListings(recipe.outputItemID)

        ways.auction = { unit = listPrice, revenue = revenue, cut = cut, deposit = deposit,
            depositHeld = held, depositKnown = held ~= nil, basis = listBasis, uncertain = listUncertain,
            profit = revenue - cut - cost.total - deposit }
    end

    -- A vendor takes no cut and asks no deposit.
    if vendor and vendor > 0 then
        local revenue = vendor * yield
        ways.vendor = { unit = vendor, revenue = revenue, cut = 0, deposit = 0,
            depositKnown = true, basis = "vendor", profit = revenue - cost.total }
    end

    -- The average result, less the cut on selling the materials. No
    -- deposit: the materials' is small, and nobody can say which listing
    -- they would join.
    if analysis.disenchantValue and analysis.disenchantValue > 0 then
        local revenue = analysis.disenchantValue * yield
        local cut = revenue * auctionCut
        ways.disenchant = { unit = analysis.disenchantValue, revenue = revenue, cut = cut,
            deposit = 0, depositKnown = true, basis = "disenchant",
            partial = analysis.disenchantPartial,
            canDisenchant = CanDisenchant(recipe.outputItemID),
            profit = revenue - cut - cost.total }
    end

    analysis.ways = ways

    -- Which way the profit shown is for.
    local via
    if method == nil then
        -- The sale the Sell tab would make, decided above.
        via = basis == "vendor" and "vendor" or "auction"
    elseif self.METHOD_WAYS[method] then
        for _, way in ipairs(self.METHOD_WAYS[method]) do
            local option = ways[way]
            -- Disenchanting counts only when one of your characters can.
            local usable = option and (way ~= "disenchant" or option.canDisenchant == true)
            if usable and (not via or option.profit > ways[via].profit) then via = way end
        end
    else
        via = method
    end

    local chosen = via and ways[via]
    if not chosen then
        analysis.reason = method and NO_WAY_REASON[method] or L["output has no price data"]
        return analysis
    end

    analysis.via = via
    analysis.priceBasis = chosen.basis
    analysis.priceDerived = chosen.basis == "derived" or nil
    analysis.priceUncontested = chosen.basis == "uncontested" or nil
    analysis.priceUncertain = chosen.uncertain or nil
    if analysis.undercut then analysis.matchedRival = chosen.basis == "match" end

    analysis.unitRevenue = chosen.unit
    analysis.revenue = chosen.revenue
    analysis.cut = chosen.cut
    analysis.netRevenue = chosen.revenue - chosen.cut
    analysis.depositKnown = chosen.depositKnown
    analysis.deposit = chosen.deposit
    analysis.depositHeld = chosen.depositHeld

    analysis.profit = chosen.profit
    analysis.profitPerUnit = analysis.profit / yield
    if sale then
        analysis.priceable = true
        return analysis
    end

    -- Gold an hour, for the time the crafts take. Disenchanted, each item
    -- made is a disenchant cast more.
    local seconds = analysis.craftSeconds
    if seconds and via == "disenchant" then
        local cast = ns.CraftTime:GetCast(ns.CraftTime.DISENCHANT_SPELL)
        seconds = cast and (seconds + cast * yield) or nil
    end
    analysis.timeSeconds = seconds
    analysis.goldPerHour = ns.CraftTime and ns.CraftTime.PerHour(analysis.profit, seconds) or nil

    -- Buy the parts or make them, whichever earns more an hour (a Discord
    -- player, 2026-11-12). Only while "Gold an Hour:" is ticked, and only
    -- for a craft whose own cast is timed (Logic/HourPlans.lua).
    -- A craft with a wait (Mooncloth, transmutes) can't be made again and
    -- again for an hour, so it has no gold an hour (GOLD/HR shows --).
    if analysis.knownByMe and not analysis.cooldown and ns.HourPlans and ns.HourPlans:IsOn() then
        analysis.hourPlans = ns.HourPlans:For(recipeID, analysis)
    end

    -- Margin is profit against revenue; ROI is profit against the gold you must
    -- actually front. They rank very differently and both are worth seeing.
    analysis.margin = analysis.revenue > 0 and (analysis.profit / analysis.revenue) or 0
    analysis.roi = cost.total > 0 and (analysis.profit / cost.total) or 0

    analysis.confidence, analysis.confidenceReason = ns.Prices:GetConfidence(recipe.outputItemID)
    analysis.liquidity = ns.Prices:GetSalesPerDay(recipe.outputItemID)
    analysis.perDay, analysis.perDaySells, analysis.perDayCapped, analysis.perDayByWait =
        self:PerDay(analysis, recipe.outputItemID)
    -- The age of the price the profit is for (Discord, 2026-10-08):
    -- a disenchant is valued at its material, so that scan's age is the one
    -- that says how far to trust it. A vendor's price does not age; the
    -- output's own scan stays here for /bts why and the row draws a dash.
    local agedItem = via == "disenchant" and analysis.disenchantMaterial or recipe.outputItemID
    analysis.ageItemID = agedItem
    analysis.stale = ns.Prices:IsStale(agedItem)
    analysis.age = ns.Prices:GetAge(agedItem)
    self:AgeMaterials(analysis, cost)

    analysis.craftableNow = self:GetCraftableCount(recipeID, crafter)
    analysis.priceable = true

    -- Everything already committed to this item: what you hold, plus what the
    -- queue is about to make. This is what pushes a craft down the list.
    analysis.pipeline = analysis.stock + queued
    analysis.stockDivisor = StockDivisor(analysis.pipeline)

    -- Worth a star: it raises your skill and it pays. Only a mark -- the
    -- ranking is untouched, so nothing moves up the list for being a skill up
    -- and nothing is hidden for not being one.
    analysis.recommended = ns.SkillUp and ns.SkillUp:IsWorthIt(analysis) or false

    return analysis
end

--------------------------------------------------------------------------------
-- The age of every price in a profit (2026-12-06)
--------------------------------------------------------------------------------
--
-- A player's report: after the morning's scan a few crafts still showed a
-- profit and sold at a loss, each with dozens of listings. A page-by-page
-- scan stops at the page limit, and what sits on later pages keeps its old
-- price. AGE read the made item's price alone and stayed grey for two days,
-- so nothing on the row said a price was yesterday's. Now `age` is the
-- oldest price the profit is made from, the made item's or a bought
-- material's, `stale` is set when any of them is, and `scanMissed` when the
-- newest scan did not read one of them (Prices:MissedByScan). The row's AGE
-- wears the warning color for either (AgeIsOld). No words changed.

--- Fold the bought materials of `cost` (Cost:GetCraftCost's result) into
--- the analysis's age, stale and scanMissed. A material a vendor sells, one
--- owned and one priced by hand have no scan to grow old; one made from
--- others is read through to what it is made from.
function Profit:AgeMaterials(analysis, cost)
    local prices = ns.Prices
    if not (prices.GetAgeInUse and prices.MissedByScan) then return end

    local missed = analysis.ageItemID and prices:MissedByScan(analysis.ageItemID) or false
    local staleAfter = ns.Config:Get("staleAfterSeconds") or (48 * 3600)

    local function Fold(result, depth)
        if type(result) ~= "table" or depth > 6 then return end
        for _, line in ipairs(result.reagents or {}) do
            if line.source == "buy" then
                -- The age of the price in use: a guildmate's newer one
                -- counts as its own age, TSM's has none.
                local age = prices:GetAgeInUse(line.itemID)
                if age then
                    if not analysis.age or age > analysis.age then analysis.age = age end
                    if age > staleAfter then analysis.stale = true end
                end
                if prices:MissedByScan(line.itemID) then missed = true end
            elseif line.source == "craft" and line.subCost then
                Fold(line.subCost, depth + 1)
            end
        end
    end
    Fold(cost, 1)

    analysis.scanMissed = missed or nil
end

--- True when a craft's AGE wants the warning color: a price in its profit
--- is stale, or the newest scan did not read it.
function Profit.AgeIsOld(analysis)
    if type(analysis) ~= "table" then return false end
    return (analysis.stale or analysis.scanMissed) and true or false
end

--------------------------------------------------------------------------------
-- How a profit adds up (the owner said build it, 2026-11-26)
--------------------------------------------------------------------------------
--
-- One sum, read by every place that shows a craft's profit: the Profit tab,
-- the Queue and the craft pane all ask Counted, so the three can't disagree,
-- and the How This Profit Adds Up card (UI/ProfitCard.lua) shows Sum's parts.
-- Sum adds no new math: it lays out what Analyse already worked out, and its
-- parts add up to analysis.profit to the copper.

--- How the Profit tab's "Profit:" choice is counted outside the tab: the
--- craft pane and the Queue. Auction stays the sale (max(auction, vendor)),
--- as the craft pane always counted it.
-- @return "best", "vendor", "disenchant", "vendordisenchant", or nil
function Profit:CountedMethod()
    local method = self:GetMethod()
    if method == "auction" then return nil end
    return method
end

--- One craft's profit, counted one way, as the Queue and the craft pane
--- show it. With Profit: DE picked, a craft that can't be disenchanted is
--- counted the best other way (on Discord, 2026-12-12: every such craft in
--- the queue said "cannot be disenchanted" in place of its profit). The
--- Profit tab still ranks by DE alone.
function Profit:AnalyseCounted(recipeID, characterKey, method)
    local analysis = self:Analyse(recipeID, characterKey, method, true)
    if method == "disenchant" and analysis and not analysis.via
        and analysis.reason == NO_WAY_REASON.disenchant then
        return self:Analyse(recipeID, characterKey, "best")
    end
    return analysis
end

--- One craft's profit as the Queue and the craft pane show it.
function Profit:Counted(recipeID, characterKey)
    return self:AnalyseCounted(recipeID, characterKey, self:CountedMethod())
end

--- What a material line's note says about where it comes from.
local function MaterialNote(reagent)
    local source = reagent.source
    if source == "craft" then
        local name = reagent.madeBy and ns.Cost and ns.Cost.MadeByName
            and ns.Cost.MadeByName(reagent.madeBy) or nil
        if not name and ns.Recipes and ns.Recipes.GetCharacterName and ns.Config then
            local ok, mine = pcall(ns.Recipes.GetCharacterName, ns.Recipes, ns.Config:GetCharacterKey())
            name = ok and type(mine) == "string" and mine ~= "" and mine or nil
        end
        -- Made, as the cheaper way, unless nothing sells it to compare.
        local bought = ns.Cost and ns.Cost.GetReagentUnitCost
            and select(1, ns.Cost:GetReagentUnitCost(reagent.itemID)) or nil
        local cheaper = type(bought) == "number" and type(reagent.unitCost) == "number"
            and reagent.unitCost < bought
        if name and cheaper then return L.Format("Made by %s, cheaper than buying", name) end
        if name then return L.Format("Made by %s", name) end
        return L["Made by you"]
    elseif source == "vendor" then
        return L["From a vendor"]
    elseif source == "mine" then
        return L["Your own price"]
    elseif source == "owned" then
        return L["In your bags"]
    end
    return L["Bought, at today's price"]
end

--- What the Sells For line's note says.
local function SaleNote(analysis)
    local via = analysis.via
    if via == "vendor" then return L["What a vendor pays"] end
    if via == "disenchant" then return L["What it disenchants into"] end
    local basis = analysis.priceBasis
    if basis == "uncontested" then return L["What it last sold for"] end
    if basis == "derived" then return L["Materials plus your markup"] end
    if analysis.priceAverage then return L["Average price this week"] end
    return L["The lowest posting right now"]
end

--- Low and high profit for a craft whose output comes with random rolls
--- (of the Bear, of the Eagle...): the same sum at each roll's lowest
--- posting, cheapest roll to dearest. Only for the auction sale, and only
--- with two or more rolls priced. Worked out once per analysis.
-- @return low, high (copper for one craft), or nil
function Profit:RollRange(analysis)
    if type(analysis) ~= "table" then return nil end
    if analysis.rollRange ~= nil then
        if analysis.rollRange == false then return nil end
        return analysis.rollRange[1], analysis.rollRange[2]
    end
    analysis.rollRange = false
    if not analysis.priceable or analysis.via ~= "auction" then return nil end
    local itemID = analysis.outputItemID
    local prices = ns.Prices
    if not (itemID and prices and prices.GetTable and prices.SuffixCount) then return nil end
    local okCount, count = pcall(prices.SuffixCount, prices, itemID)
    if not okCount or type(count) ~= "number" or count < 2 then return nil end

    local okTable, all = pcall(prices.GetTable, prices)
    local record = okTable and type(all) == "table" and all[itemID] or nil
    -- They may be packed into one string (Prices.SuffixTable).
    local suffixes = type(record) == "table" and record.suffixes or nil
    if type(suffixes) == "string" then suffixes = prices.SuffixTable(record) end
    if type(suffixes) ~= "table" then return nil end

    local oldest = time() - (prices.SUFFIX_KEEP or 0)
    local yield = analysis.yield or 1
    local cutRate = ns.Config:Get("auctionCut") or 0.05
    local deposit = analysis.deposit or 0
    local cost = analysis.totalCost or 0
    local low, high
    for _, entry in pairs(suffixes) do
        local price = type(entry) == "table" and (tonumber(entry.seen) or 0) >= oldest
            and tonumber(entry.min or entry.market) or nil
        if price and price > 0 then
            local revenue = price * yield
            local profit = revenue - revenue * cutRate - deposit - cost
            if not low or profit < low then low = profit end
            if not high or profit > high then high = profit end
        end
    end
    if not low or low == high then return nil end
    analysis.rollRange = { low, high }
    return low, high
end

--- The parts of one craft's profit, for the How This Profit Adds Up card.
-- @param analysis  a Profit:Analyse result
-- @return { itemID, name, lines = { { label, note, amount } }, yield, profit,
--           low, high }, or nil for a craft with no profit worked out.
--           Each amount is copper, signed: the sale counts up, the rest down.
function Profit:Sum(analysis)
    if type(analysis) ~= "table" or not analysis.priceable or type(analysis.profit) ~= "number" then
        return nil
    end
    local lines = {}
    lines[#lines + 1] = { label = L["Sells For"], note = SaleNote(analysis),
        amount = analysis.revenue or 0, sale = true }

    if (analysis.cut or 0) > 0 then
        local rate = ns.Config:Get("auctionCut") or 0.05
        local percent = math.floor(rate * 1000 + 0.5) / 10
        local shown = percent == math.floor(percent) and tostring(math.floor(percent)) or tostring(percent)
        lines[#lines + 1] = { label = L["Auction Cut"],
            note = L.Format("%s%% of the sale", shown), amount = -analysis.cut }
    end

    if analysis.via == "auction" then
        lines[#lines + 1] = { label = L["Deposit"], note = L["Lost if it doesn't sell the first time"],
            amount = -(analysis.deposit or 0) }
    end

    local cost = analysis.cost
    for _, reagent in ipairs((cost and cost.reagents) or {}) do
        local name = Util.GetItemLabel and Util.GetItemLabel(reagent.itemID) or tostring(reagent.itemID)
        lines[#lines + 1] = {
            label = ("%d %s"):format(reagent.quantity or 0, name),
            note = MaterialNote(reagent),
            amount = -(reagent.lineCost or 0),
            itemID = reagent.itemID,
        }
    end

    -- Each line is shown to the copper, so the cut, the one part with a
    -- fraction in it, takes what rounding leaves: the lines add up to the
    -- profit as it is shown, on every row of the card.
    local function Round(value) return math.floor((value or 0) + 0.5) end
    local profit = Round(analysis.profit)
    local rest, cutLine = 0, nil
    for _, line in ipairs(lines) do
        if line.label == L["Auction Cut"] then
            cutLine = line
        else
            line.amount = line.sale and Round(line.amount) or -Round(-line.amount)
            rest = rest + line.amount
        end
    end
    if cutLine then cutLine.amount = profit - rest end

    local low, high = self:RollRange(analysis)
    return {
        recipeID = analysis.recipeID,
        itemID = analysis.outputItemID,
        name = analysis.name,
        lines = lines,
        yield = analysis.yield or 1,
        profit = analysis.profit,
        low = low,
        high = high,
    }
end

--- A yield for the Makes line: whole numbers plain, an average to one place.
function Profit.YieldText(yield)
    yield = tonumber(yield) or 1
    if yield == math.floor(yield) then return tostring(math.floor(yield)) end
    return ("%.1f"):format(yield)
end

--------------------------------------------------------------------------------
-- Ignored crafts
--------------------------------------------------------------------------------

-- Asked 2026-10-03: a way to "permanently add a profit listed craft to
-- ignore so it no longer appears in the recommended list". Kept for the whole
-- account, and Settings lists them with a Restore button, so a misclick is
-- never for good.

function Profit:IsIgnored(recipeID)
    return recipeID ~= nil and ns.db ~= nil and ns.db.ignoredCrafts ~= nil
        and ns.db.ignoredCrafts[recipeID] ~= nil
end

--- Ignore a craft (ignored = true) or bring it back (false).
function Profit:SetIgnored(recipeID, ignored, name)
    if not ns.db or not recipeID then return end
    ns.db.ignoredCrafts = ns.db.ignoredCrafts or {}

    if ignored then
        local known = ns.Recipes and ns.Recipes.GetAny and ns.Recipes:GetAny(recipeID)
        ns.db.ignoredCrafts[recipeID] = name or (known and known.name)
            or ("recipe " .. tostring(recipeID))
    else
        ns.db.ignoredCrafts[recipeID] = nil
    end

    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
    -- The pane beside the profession window leaves ignored crafts out too.
    if ns.CraftPanel and ns.CraftPanel.RequestRefresh then ns.CraftPanel:RequestRefresh() end
    -- Butler's Craft rows leave ignored crafts out too, so it judges again.
    local butler = rawget(_G, "BlackthornesButler")
    local verdicts = type(butler) == "table" and rawget(butler, "Verdicts")
    if type(verdicts) == "table" and type(verdicts.Changed) == "function" then
        pcall(verdicts.Changed, verdicts)
    end
end

--------------------------------------------------------------------------------
-- Camp crafts
--------------------------------------------------------------------------------

-- "Hide Camp Crafts:" (a player's ask, 2026-12-09): a craft that needs a
-- station a camp builds (a Loom, an Iron Oven) can leave the Profit tab's
-- lists. The station comes from Data/ForeverRecipes.lua (Book.STATIONS); a
-- town's Anvil, Forge or Cooking Fire is never in it. Only the Profit tab
-- reads this: the Queue, Butler and Road to 300 are not touched.

--- Does this recipe need a camp station? Only a sure yes counts.
function Profit.NeedsCamp(recipeID)
    if recipeID == nil then return false end
    local book = ns.RECIPE_BOOK
    local stations = type(book) == "table" and book.STATIONS or nil
    if stations and stations[recipeID] then return true end
    -- A recipe the game lists under an ID of its own.
    local RecipeBook = ns.RecipeBook
    if RecipeBook and RecipeBook.Get then
        local ok, record = pcall(RecipeBook.Get, RecipeBook, recipeID)
        if ok and type(record) == "table" and record.station then return true end
    end
    return false
end

--- Is "Hide Camp Crafts:" on?
function Profit.HidesCamp()
    return ns.Config ~= nil and ns.Config:Get("profitHideCamp") == true
end

--- The ignored crafts, A to Z: { { recipeID, name }, ... }.
function Profit:GetIgnored()
    local list = {}
    for recipeID, name in pairs(ns.db and ns.db.ignoredCrafts or {}) do
        list[#list + 1] = { recipeID = recipeID,
                            name = type(name) == "string" and name or ("recipe " .. tostring(recipeID)) }
    end
    table.sort(list, function(a, b)
        local left, right = a.name:lower(), b.name:lower()
        if left ~= right then return left < right end
        return a.recipeID < b.recipeID
    end)
    return list
end

--------------------------------------------------------------------------------
-- Crafts that almost pay (2026-12-22)
--------------------------------------------------------------------------------

-- A craft that loses less than this share of its cost is close to paying.
Profit.NEAR_SHARE = 0.1

--- True for a priced craft that loses gold, but under a tenth of its cost.
function Profit.AlmostPays(analysis)
    if type(analysis) ~= "table" or not analysis.priceable then return false end
    local profit, cost = analysis.profit, analysis.totalCost
    return type(profit) == "number" and type(cost) == "number"
        and profit < 0 and profit > -Profit.NEAR_SHARE * cost
end

--- What the costliest material must cost for a craft that almost pays to
--- break even, the rest staying as it is. A shop's price never moves and
--- what is already paid for costs nothing, so neither is named.
-- @return itemID, copper each (rounded down), or nil
function Profit.PaysWhen(analysis)
    if not Profit.AlmostPays(analysis) then return nil end
    local top
    for _, reagent in ipairs(analysis.cost and analysis.cost.reagents or {}) do
        if reagent.source ~= "vendor" and reagent.source ~= "owned" and reagent.lineCost
            and (not top or reagent.lineCost > top.lineCost) then
            top = reagent
        end
    end
    local count = top and (top.paidFor or top.quantity) or 0
    if count <= 0 then return nil end
    local each = math.floor((top.lineCost + analysis.profit) / count)
    if each < 1 then return nil end
    return top.itemID, each
end

--- Smallest loss first, then by name.
local function SortNear(near)
    table.sort(near, function(a, b)
        if a.profit ~= b.profit then return a.profit > b.profit end
        if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
        return (a.recipeID or 0) < (b.recipeID or 0)
    end)
    return near
end

--------------------------------------------------------------------------------
-- Ranking
--------------------------------------------------------------------------------

--- Analyse every cached recipe.
-- @param opts { craftableOnly, minProfit, minMargin, includeUnpriceable,
--               includeIgnored, hideCamp, skillLineID, sortBy = "profit"|"margin"|"roi",
--               method = see Analyse,
--               near = true to list the crafts that almost pay too }
-- @return the list, and with opts.near the crafts left out of it that
--         almost pay, smallest loss first
function Profit:GetRanked(opts)
    local ranking = self:BeginRanked(opts)
    for _, item in ipairs(ranking.items) do
        self:RankOne(ranking, item)
    end
    return self:FinishRanked(ranking)
end

-- GetRanked in three steps, so a list that need not answer at once can
-- analyse a few recipes a frame (the smooth play rule; the Profit tab does
-- when it is picked): BeginRanked lists the recipes, RankOne analyses one
-- and keeps it if it belongs, FinishRanked sorts what was kept. Run straight
-- through they are GetRanked.

--- @return ranking { items = { { recipeID, recipe }, ... }, results = {} }
function Profit:BeginRanked(opts)
    opts = opts or {}

    -- Numbers given by the caller hold for every craft; otherwise each
    -- craft clears its own profession's (MinimumsFor), read once a
    -- profession.
    local fixedProfit, fixedMargin = opts.minProfit, opts.minMargin
    local usualProfit = ns.Config:Get("minProfit") or 0
    local usualMargin = ns.Config:Get("minMarginPercent") or 0
    local anyOwn = self:HasProfessionMinimums()
    local bySkillLine = {}
    local function Minimums(analysis)
        local profit, margin = usualProfit, usualMargin
        if anyOwn and analysis.skillLineID then
            local known = bySkillLine[analysis.skillLineID]
            if not known then
                local p, m = self:MinimumsFor({ skillLineID = analysis.skillLineID })
                known = { p, m }
                bySkillLine[analysis.skillLineID] = known
            end
            profit, margin = known[1], known[2]
        end
        return fixedProfit or profit, (fixedMargin or margin) / 100
    end

    -- Account-wide pulls in every character's cached recipes, each analysed
    -- against the bags of whoever actually knows it.
    -- Crafts of a profession the character has dropped are left out.
    local source = opts.accountWide and ns.Recipes:GetAccountWide(true) or ns.Recipes:GetAll()

    local items = {}
    for recipeID, recipe in pairs(source) do
        items[#items + 1] = { recipeID = recipeID, recipe = recipe }
    end

    return { opts = opts, items = items, results = {}, Minimums = Minimums,
        near = opts.near and {} or nil }
end

--- Analyse one recipe of a ranking and keep it if it belongs on the list.
function Profit:RankOne(ranking, item)
    local opts, results, Minimums = ranking.opts, ranking.results, ranking.Minimums
    local recipeID, recipe = item.recipeID, item.recipe

    local dropped = not opts.accountWide and ns.Recipes.IsDropped ~= nil
        and ns.Recipes:IsDropped(recipe)
    -- An ignored craft is never analysed, so it is gone everywhere this
    -- list is used: the rows, Queue All and the empty-list message.
    local ignored = not opts.includeIgnored and self:IsIgnored(recipeID)
    -- Hide Camp Crafts: left out before it is analysed, so it is gone from
    -- the rows, the count and Crafts That Pay alike.
    local camp = opts.hideCamp and Profit.NeedsCamp(recipeID)
    local analysis = nil
    if not dropped and not ignored and not camp then
        if ns.Cost and ns.Cost.Keeping then
            analysis = ns.Cost:Keeping(ranking, self.Analyse, self, recipeID, nil, opts.method)
        else
            analysis = self:Analyse(recipeID, nil, opts.method)
        end
    end

    if analysis then
        local keep = true
        -- Off the list for its profit alone, and close to paying.
        local near = false

        if not analysis.priceable then
            keep = opts.includeUnpriceable == true
        else
            local minProfit, minMargin = Minimums(analysis)
            if analysis.profit < minProfit then keep = false end
            if keep and analysis.margin < minMargin then keep = false end
            if not keep and ranking.near and Profit.AlmostPays(analysis) then
                keep, near = true, true
            end
            if keep and opts.craftableOnly and analysis.craftableNow < 1 then keep = false end

            -- Already holding as many as you want listed. Not a row
            -- already on screen, though: queueing up to the limit would
            -- make it vanish under the cursor.
            if keep and analysis.atPostLimit
               and ns.Config:Get("hideAtPostLimit") ~= false
               and not opts.ignorePostLimit
               and not (opts.keepOrder and opts.keepOrder[recipeID]) then
                keep = false
            end
        end

        if keep and opts.skillLineID and analysis.skillLineID ~= opts.skillLineID then
            keep = false
        end

        if keep then
            local list = near and ranking.near or results
            list[#list + 1] = analysis
        end
    end
end

--- Sort what a ranking kept. @return what GetRanked gives
function Profit:FinishRanked(ranking)
    local opts, results = ranking.opts, ranking.results

    local sortBy = opts.sortBy or "profit"

    -- Ranked on profit adjusted for what you already hold; the columns still
    -- show the real figure, because that is the number you are deciding on.
    -- opts.ignoreStock is for callers that want the raw order, such as the
    -- tests and anything reporting on the market rather than on your shelf.
    --
    -- opts.keepOrder ({ [recipeID] = place }) holds rows already on screen
    -- where they are, and anything new goes after them in the usual order.
    -- Queueing counts as stock you will have, so without it a right-click
    -- to queue dropped the row and the next click queued something else.
    local keepOrder = opts.keepOrder

    table.sort(results, function(a, b)
        if keepOrder then
            local ka, kb = keepOrder[a.recipeID], keepOrder[b.recipeID]
            if ka and kb then return ka < kb end
            if ka or kb then return ka ~= nil end
        end

        local left = opts.ignoreStock and (a[sortBy] or -math.huge) or RankValue(a, sortBy)
        local right = opts.ignoreStock and (b[sortBy] or -math.huge) or RankValue(b, sortBy)

        if left == right then
            -- Two recipes can share a name, so the recipe ID settles the
            -- rest; otherwise those rows swapped places on every redraw.
            if (a.name or "") ~= (b.name or "") then
                return (a.name or "") < (b.name or "")
            end
            return (a.recipeID or 0) < (b.recipeID or 0)
        end
        return left > right
    end)

    return results, ranking.near and SortNear(ranking.near)
end

--- A ranking already worked out, put in order again for new options with
--- no recipe analysed. For a list whose search changed: the search is not
--- part of the ranking, but a changed search lets go of the rows held in
--- place (opts.keepOrder), so a row kept only because it was on screen,
--- past its listing limit, leaves as RankOne would leave it out.
-- @param results  what GetRanked gave for the same options, keepOrder aside
-- @param near     the crafts that almost pay it gave with them, if any
-- @return new lists, as GetRanked gives; the ones passed in stay as they were
function Profit:RankAgain(results, opts, near)
    opts = opts or {}
    local hideAtLimit = ns.Config:Get("hideAtPostLimit") ~= false and not opts.ignorePostLimit
    local function Again(list)
        local again = {}
        for _, analysis in ipairs(list or {}) do
            local held = opts.keepOrder and opts.keepOrder[analysis.recipeID]
            if not (analysis.priceable and analysis.atPostLimit and hideAtLimit and not held) then
                again[#again + 1] = analysis
            end
        end
        return again
    end
    return self:FinishRanked({ opts = opts, results = Again(results), near = near and Again(near) or nil })
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

local function ProfitColor(value)
    return value >= 0 and ns.COLORS.profit or ns.COLORS.loss
end

-- The last list shown to the player, so they can refer to a row by its number
-- instead of hunting for an internal recipe ID.
Profit.lastListing = {}

--- Turn player input into a single recipe.
-- Accepts a row number from the last listing, a shift-clicked item link, an
-- item or recipe ID, or part of a recipe name.
-- @return recipe, errorMessage, ambiguousMatches
function Profit:Resolve(query)
    query = (query or ""):gsub("^%s+", ""):gsub("%s+$", "")

    if query == "" then
        return nil, L["type a name, shift-click an item, or give a row number from /bts top"]
    end

    -- Plain small numbers are row numbers from the last listing, which is what
    -- someone reading that list will naturally type.
    local rowNumber = tonumber(query)
    if rowNumber and self.lastListing[rowNumber] then
        return self.lastListing[rowNumber]
    end

    local matches = ns.Recipes:Find(query)

    if #matches == 0 then
        return nil, L.Format("none of your recipes match '%s'", query)
    end

    if #matches > 1 then
        -- An exact name match wins outright even if it also prefixes others.
        local needle = query:lower()
        if (matches[1].name or ""):lower() == needle then
            return matches[1]
        end
        return nil, nil, matches
    end

    return matches[1]
end

ns.RegisterCommand("top", L["[count]: most profitable crafts right now"], function(args)
    -- At least one: "/bts top 0" printed a heading over an empty list.
    local limit = math.max(1, tonumber(args:match("(%d+)")) or 10)

    if ns.Recipes:Count() == 0 then
        ns.Print(L["no recipes read yet. Open a profession window once"])
        return
    end

    if ns.Prices:Count() == 0 then
        ns.Print(L["no price data yet. Run |cffc8a44d/bts scan|r at the auction house"])
        return
    end

    local ranked = ns.Profit:GetRanked({ sortBy = "profit", method = ns.Profit:GetMethod() })

    if #ranked == 0 then
        ns.Print(L["nothing is profitable with the current price data"])
        return
    end

    local shown = math.min(limit, #ranked)
    ns.Print(L.Format("top %d by profit per craft", shown))

    wipe(ns.Profit.lastListing)

    for i = 1, shown do
        local entry = ranked[i]
        ns.Profit.lastListing[i] = ns.Recipes:Get(entry.recipeID)

        local flags = {}
        if entry.stale then flags[#flags + 1] = L["stale"] end
        if entry.craftableNow > 0 then flags[#flags + 1] = L.Format("can make %d", entry.craftableNow) end
        if (entry.confidence or 0) < 0.4 and entry.confidenceReason then
            flags[#flags + 1] = entry.confidenceReason
        end

        ns.PrintRaw(L.Format("  |c%s%2d.|r %s  |c%s%s|r  (%d%% margin)  %s",
            ns.COLORS.accent, i,
            ns.Recipes:GetDisplayLink(entry.recipeID),
            ProfitColor(entry.profit), Util.FormatMoney(entry.profit, { short = true }),
            math.floor((entry.margin or 0) * 100),
            #flags > 0 and ("|c%s[%s]|r"):format(ns.COLORS.muted, table.concat(flags, ", ")) or ""))
    end

    ns.PrintRaw(L.Format("|c%sFor detail: |r|c%s/bts why 1|r|c%s, or /bts why <name>, or shift-click an item into the command.|r",
        ns.COLORS.muted, ns.COLORS.accent, ns.COLORS.muted))
end)

ns.RegisterCommand("why", L["<name, link or row number>: full cost breakdown"], function(args)
    local recipe, errorMessage, ambiguous = ns.Profit:Resolve(args)

    if ambiguous then
        ns.Print(L.Format("several recipes match '%s':", args))

        wipe(ns.Profit.lastListing)
        for i = 1, math.min(#ambiguous, 10) do
            ns.Profit.lastListing[i] = ambiguous[i]
            ns.PrintRaw(("  |c%s%2d.|r %s"):format(
                ns.COLORS.accent, i, ns.Recipes:GetDisplayLink(ambiguous[i].recipeID)))
        end

        ns.PrintRaw(L.Format("|c%sRun |r|c%s/bts why <number>|r|c%s to pick one.|r",
            ns.COLORS.muted, ns.COLORS.accent, ns.COLORS.muted))
        return
    end

    if not recipe then
        ns.Print(errorMessage)
        return
    end

    local analysis = ns.Profit:Analyse(recipe.recipeID, nil, ns.Profit:GetMethod())
    if not analysis then
        ns.Print(L["that recipe is no longer saved"])
        return
    end

    ns.Print(ns.Recipes:GetDisplayLink(recipe.recipeID))

    if not analysis.priceable then
        ns.PrintRaw(("  |c%s%s|r"):format(ns.COLORS.warn, analysis.reason or L["cannot be priced"]))

        if analysis.unpriced then
            for _, itemID in ipairs(analysis.unpriced) do
                ns.PrintRaw(L.Format("    |c%sno auction data for|r %s",
                    ns.COLORS.muted, Util.GetItemLabel(itemID)))
            end
        end
        return
    end

    for _, reagent in ipairs(analysis.cost.reagents) do
        local maker = reagent.madeBy and ns.Cost and ns.Cost.MadeByName and ns.Cost.MadeByName(reagent.madeBy)
        local note = maker and L.Format("made by %s", maker)
            or reagent.crafted and L["cheaper to craft"]
            or reagent.source == "mine" and L["my price"] or SOURCE_NOTES[reagent.source] or reagent.source
        local shortfall = reagent.shortfall > 0
            and L.Format(" |c%sneed %d more|r", ns.COLORS.warn, reagent.shortfall)
            or ""

        ns.PrintRaw(("  %dx %s  @ %s = %s  |c%s%s|r%s"):format(
            reagent.quantity, Util.GetItemLabel(reagent.itemID),
            Util.FormatMoney(reagent.unitCost), Util.FormatMoney(reagent.lineCost),
            ns.COLORS.muted, note or "", shortfall))
    end

    ns.PrintRaw(L.Format("  material cost   %s", Util.FormatMoney(analysis.totalCost)))

    if analysis.priceBasis == "disenchant" then
        ns.PrintRaw(L.Format("  |c%sdisenchanting pays most, so it is valued at what it gives on average|r",
            ns.COLORS.profit))
        ns.PrintRaw(L.Format("  disenchants to  %s  (makes %.1f)",
            Util.FormatMoney(analysis.unitRevenue), analysis.yield))
    elseif analysis.priceBasis == "vendor" then
        -- Said before the number: this one is not going to the auction house.
        if analysis.undercut then
            ns.PrintRaw(L.Format("  cheapest rival  %s", Util.FormatMoney(analysis.competitorPrice)))
        end
        ns.PrintRaw(L.Format("  |c%sa vendor pays more than a listing would, so it is valued at that|r",
            ns.COLORS.profit))
        ns.PrintRaw(L.Format("  vendor pays     %s  (makes %.1f)",
            Util.FormatMoney(analysis.unitRevenue), analysis.yield))
    elseif analysis.priceBasis == "mine" or analysis.priceBasis == "floor"
        or analysis.priceBasis == "highest" then
        local said = L["raised to the least you set on the Prices tab"]
        if analysis.priceBasis == "mine" then
            said = L["priced at your own price, set on the Prices tab"]
        elseif analysis.priceBasis == "highest" then
            said = L["lowered to the most you set on the Prices tab"]
        end
        ns.PrintRaw(("  |c%s%s|r"):format(ns.COLORS.warn, said))
        ns.PrintRaw(L.Format("  you post at     %s  (makes %.1f)",
            Util.FormatMoney(analysis.unitRevenue), analysis.yield))
    elseif analysis.undercut then
        ns.PrintRaw(L.Format("  cheapest rival  %s", Util.FormatMoney(analysis.competitorPrice)))
        ns.PrintRaw(L.Format("  you post at     %s  (makes %.1f)",
            Util.FormatMoney(analysis.listsAt or analysis.unitRevenue), analysis.yield))
    elseif analysis.priceUncontested then
        -- Said before the number: nobody is competing, so this price is your
        -- own materials plus the markup, not what the market is doing.
        ns.PrintRaw(L.Format("  |c%snobody else is listing one, so this is priced off your materials|r",
            ns.COLORS.profit))
        ns.PrintRaw(L.Format("  you post at     %s  (makes %.1f)",
            Util.FormatMoney(analysis.listsAt or analysis.unitRevenue), analysis.yield))
    elseif analysis.youHoldLowest then
        ns.PrintRaw(L.Format("  |c%syou already have the cheapest listing, so staying at market price|r",
            ns.COLORS.profit))
        ns.PrintRaw(L.Format("  you post at     %s  (makes %.1f)",
            Util.FormatMoney(analysis.unitRevenue), analysis.yield))
    elseif analysis.priceDerived then
        -- Said before the number, not after it: this one is the addon's own
        -- estimate and reading it as a market price is the mistake to avoid.
        ns.PrintRaw(L.Format("  |c%snever scanned, so estimated from material value|r",
            ns.COLORS.warn))
        ns.PrintRaw(L.Format("  estimate at     %s  (makes %.1f)",
            Util.FormatMoney(analysis.unitRevenue), analysis.yield))
    else
        ns.PrintRaw(L.Format("  none listed     posting at market %s  (makes %.1f)",
            Util.FormatMoney(analysis.unitRevenue), analysis.yield))
    end
    if analysis.priceBasis == "vendor" then
        ns.PrintRaw(L.Format("  |c%sno auction cut or deposit on a vendor sale|r", ns.COLORS.muted))
    elseif analysis.priceBasis == "disenchant" then
        ns.PrintRaw(L.Format("  cut on the materials -%s", Util.FormatMoney(analysis.cut)))
    else
        ns.PrintRaw(L.Format("  auction cut     -%s", Util.FormatMoney(analysis.cut)))

        if analysis.depositKnown and (analysis.deposit or 0) <= 0 and analysis.depositHeld then
            ns.PrintRaw(L.Format("  deposit         %s, back when it sells", Util.FormatMoney(analysis.depositHeld)))
        elseif analysis.depositKnown then
            ns.PrintRaw(L.Format("  deposit         -%s", Util.FormatMoney(analysis.deposit)))
        else
            ns.PrintRaw(L.Format("  |c%sdeposit unknown until you visit an auction house|r",
                ns.COLORS.muted))
        end
    end
    ns.PrintRaw(L.Format("  |c%sprofit          %s|r  (%.0f%% margin, %.0f%% return on cost)",
        ProfitColor(analysis.profit), Util.FormatMoney(analysis.profit),
        math.floor(analysis.margin * 100), math.floor(analysis.roi * 100)))
    for _, line in ipairs(ns.Profit:DescribeWays(analysis)) do
        ns.PrintRaw(("  |c%s%s|r  %s%s"):format(line.chosen and ns.COLORS.accent or ns.COLORS.muted,
            line.label, Util.FormatMoney(line.profit), line.note and ("  |c%s%s|r"):format(ns.COLORS.muted, line.note) or ""))
    end
    ns.PrintRaw(L.Format("  |c%sconfidence %d%%%s, data read %s|r",
        ns.COLORS.muted, math.floor((analysis.confidence or 0) * 100),
        analysis.confidenceReason and (" (" .. analysis.confidenceReason .. ")") or "",
        Util.FormatAgeAgo(analysis.age)))
end)

--- What the client says about binding, for every cached recipe's output.
--
-- The Profit list drops a craft on the strength of one number out of
-- GetItemInfo. This is how to see that number rather than trust it: how many
-- outputs read as bound, how many as sellable, how many the client has not
-- cached yet, and which crafts were taken out.
ns.RegisterCommand("soulbound", L["which crafts are left out of the Profit list for binding on pickup"],
function()
    local bound, free, unknown = {}, 0, 0
    local byType = {}

    for recipeID, recipe in pairs(ns.Recipes:GetAll()) do
        if recipe.outputItemID then
            local isBound, bindType = Util.IsBoundOnPickup(recipe.outputItemID)

            if bindType then
                byType[bindType] = (byType[bindType] or 0) + 1
            end

            if isBound == nil then
                unknown = unknown + 1
            elseif isBound then
                bound[#bound + 1] = recipeID
            else
                free = free + 1
            end
        end
    end

    ns.Print(L.Format("|c%sSoulbound crafts|r", ns.COLORS.accent))
    ns.PrintRaw(L.Format("  %d bind on pickup (left out), %d can be sold, %d not loaded by the game yet",
        #bound, free, unknown))

    local types = {}
    for bindType, count in pairs(byType) do
        types[#types + 1] = ("type %d: %d"):format(bindType, count)
    end
    table.sort(types)
    ns.PrintRaw(("  |c%sbind type the game gave: %s  (1 pickup, 2 equip, 3 use, 4 quest)|r"):format(
        ns.COLORS.muted, #types > 0 and table.concat(types, ", ") or "nothing answered"))

    table.sort(bound, function(a, b)
        local left, right = ns.Recipes:GetAny(a), ns.Recipes:GetAny(b)
        return ((left and left.name) or "") < ((right and right.name) or "")
    end)

    for i = 1, math.min(#bound, 15) do
        ns.PrintRaw("    " .. ns.Recipes:GetDisplayLink(bound[i]))
    end

    if #bound > 15 then
        ns.PrintRaw(L.Format("    |c%sand %d more|r", ns.COLORS.muted, #bound - 15))
    end
end)
