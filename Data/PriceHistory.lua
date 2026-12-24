-- Blackthornes Tradeskills -- Data/PriceHistory.lua
-- The cheapest price, hour by hour, for the items you craft and use.
--
-- Asked on Discord 2026-10-06: a price graph with 24 Hours and 7 Day views,
-- and when in the day a material is cheapest to buy and a craft dearest to
-- sell. The price table keeps only twelve smoothed readings per item, which
-- can draw neither, so this keeps its own record beside it.
--
-- What is kept, per realm and faction, in `priceHistory[realm][itemID]`: a
-- flat list of hour, price pairs (hour = time() / 3600, rounded down), one
-- pair for each hour a scan saw the item, for fourteen days (seven until
-- 2026-10-14, when players asked for a longer graph). Only items a
-- character on the account crafts or uses as a material, and starred items,
-- so a full scan of the whole auction house does not fill the saved file.
-- Never rename it. Nothing else reads or writes it, and losing it costs only
-- the graph, which the next scans start again.
--
-- The best times are only said when the scans cover enough of the day to
-- mean something: a player who always scans at 8pm has nothing to say about
-- 4am, and saying "cheapest at 8pm" from that would be a guess dressed up.

local _, ns = ...

local L = ns.L

local PriceHistory = ns.NewModule("PriceHistory")

local DAY = 24 * 3600
local KEEP_SECONDS = 14 * DAY
-- The best times look at the last week only: an hour's pattern from two
-- weeks back says little about this week's market.
local BEST_SECONDS = 7 * DAY
PriceHistory.KEEP_SECONDS = KEEP_SECONDS

-- What the best times need before they are said: scans in this many
-- different hours of the day, on this many different days, and at least
-- two days' scans in each hour compared.
PriceHistory.NEED_HOURS = 8
PriceHistory.NEED_DAYS = 5

-- Under this spread between the cheapest and dearest hour, the price holds
-- all day and no hour is named.
PriceHistory.STEADY = 0.05

-- How often the list of items worth keeping is worked out again.
local TRACKED_REFRESH = 60

--------------------------------------------------------------------------------
-- Saved data
--------------------------------------------------------------------------------

-- The listed quantity each hour sits apart from the prices, in
-- `priceListed[realm][itemID]`, the same hour, count pairs, for the volume
-- bars under the line. Kept apart so the price lists saved before it read
-- as they always did. Never rename it.
local function RealmTable(create, root)
    local db = ns.db
    if not db then return nil end
    root = root or "priceHistory"

    if type(db[root]) ~= "table" then
        if not create then return nil end
        db[root] = {}
    end

    local key = ns.Config:GetRealmKey()
    local realm = db[root][key]
    if type(realm) ~= "table" then
        if not create then return nil end
        realm = {}
        db[root][key] = realm
    end
    return realm
end

--------------------------------------------------------------------------------
-- Which items
--------------------------------------------------------------------------------

--- itemID -> true for everything a character on this account crafts, the
--- materials those crafts use, and starred items. Worked out at most once a
--- minute, since a full scan asks for every item it reads.
function PriceHistory:GetTracked()
    local now = time()
    if self.tracked and self.trackedAt and now - self.trackedAt < TRACKED_REFRESH then
        return self.tracked
    end

    local tracked = {}
    local db = ns.db

    if db and type(db.characters) == "table" then
        for _, character in pairs(db.characters) do
            if type(character) == "table" and type(character.recipes) == "table" then
                for _, recipe in pairs(character.recipes) do
                    if type(recipe) == "table" then
                        if recipe.outputItemID then tracked[recipe.outputItemID] = true end
                        for _, reagent in ipairs(type(recipe.reagents) == "table" and recipe.reagents or {}) do
                            if type(reagent) == "table" and reagent.itemID then
                                tracked[reagent.itemID] = true
                            end
                        end
                    end
                end
            end
        end
    end

    if db and type(db.favouritePrices) == "table" then
        for itemID in pairs(db.favouritePrices) do tracked[itemID] = true end
    end

    self.tracked, self.trackedAt = tracked, now
    return tracked
end

--- Forget the list, so a star or a new recipe counts on the next scan.
function PriceHistory:Retrack()
    self.tracked, self.trackedAt = nil, nil
end

function PriceHistory:IsTracked(itemID)
    return itemID ~= nil and self:GetTracked()[itemID] == true
end

--------------------------------------------------------------------------------
-- Recording
--------------------------------------------------------------------------------

--- Drop pairs older than fourteen days from the front of a list.
local function Trim(list, now)
    local oldest = math.floor((now - KEEP_SECONDS) / 3600)
    local drop = 0
    while list[drop * 2 + 1] and list[drop * 2 + 1] < oldest do
        drop = drop + 1
    end
    if drop == 0 then return end

    local count = #list
    for index = 1, count - drop * 2 do
        list[index] = list[index + drop * 2]
    end
    for index = count, count - drop * 2 + 1, -1 do
        list[index] = nil
    end
end

-- A random suffix's own lines (a player's report, 2026-11-21: picking
-- "Cabalist Chestpiece of Arcane Wrath" drew the plain item's graph). They
-- sit in `suffixHistory[realm][itemID][suffix]` and
-- `suffixListed[realm][itemID][suffix]`, the same hour, value pairs, apart
-- from the item's so its lists read as they always did. Never rename them.
local SUFFIX_ROOTS = { priceHistory = "suffixHistory", priceListed = "suffixListed" }

--- The list an item (or one of its suffixes) keeps in `root`, or nil.
local function ListFor(root, itemID, suffix, create)
    if not itemID then return nil end
    suffix = tonumber(suffix)
    if suffix == 0 then suffix = nil end
    local realm = RealmTable(create, suffix and SUFFIX_ROOTS[root] or root)
    if not realm then return nil end

    local holder, key = realm, itemID
    if suffix then
        holder = realm[itemID]
        if type(holder) ~= "table" then
            if not create then return nil end
            holder = {}
            realm[itemID] = holder
        end
        key = suffix
    end

    local list = holder[key]
    if type(list) ~= "table" then
        if not create then return nil end
        list = {}
        holder[key] = list
    end
    return list
end

--- Add one hour's value to an item's list in `root` (or one suffix's). A
--- second scan in the same hour replaces the first, so the newest stands
--- for the hour.
local function Append(root, itemID, value, at, suffix)
    local list = ListFor(root, itemID, suffix, true)
    if not list then return end

    local hour = math.floor(at / 3600)
    local count = #list
    value = math.floor(value + 0.5)

    if count >= 2 and list[count - 1] == hour then
        list[count] = value
    elseif count >= 2 and list[count - 1] > hour then
        -- Older than the newest pair (a clock change, or a scan read late):
        -- left out rather than written out of order.
        return
    else
        list[count + 1] = hour
        list[count + 2] = value
    end

    Trim(list, at)
    PriceHistory.changes = (PriceHistory.changes or 0) + 1
end

--- Note what an item cost at a scan.
-- @param price copper, the cheapest listing the scan saw
function PriceHistory:Note(itemID, price, at)
    if not itemID or type(price) ~= "number" or price <= 0 or price ~= price then return end
    if not self:IsTracked(itemID) then return end
    Append("priceHistory", itemID, price, at or time())
end

--- Note how many were listed at a scan; 0 when none were.
function PriceHistory:NoteListed(itemID, quantity, at)
    if not itemID or type(quantity) ~= "number" or quantity < 0 or quantity ~= quantity then return end
    if not self:IsTracked(itemID) then return end
    Append("priceListed", itemID, quantity, at or time())
end

--- Note one random suffix's cheapest price and count at a scan, kept when
--- its item is.
function PriceHistory:NoteSuffix(itemID, suffix, price, quantity, at)
    suffix = tonumber(suffix)
    if not itemID or not suffix or suffix == 0 or not self:IsTracked(itemID) then return end
    at = at or time()
    if type(price) == "number" and price > 0 and price == price then
        Append("priceHistory", itemID, price, at, suffix)
    end
    if type(quantity) == "number" and quantity >= 0 and quantity == quantity then
        Append("priceListed", itemID, quantity, at, suffix)
    end
end

--- A guildmate's price for an hour this account did not scan
--- (Logic/GuildPrices.lua). Put in its place in time; an hour that already
--- has a price, yours or a guildmate's, keeps it.
function PriceHistory:Fill(itemID, price, at)
    if not itemID or type(price) ~= "number" or price <= 0 or price ~= price then return end
    if type(at) ~= "number" or not self:IsTracked(itemID) then return end

    local now = time()
    if at > now + 3600 or now - at > KEEP_SECONDS then return end

    local realm = RealmTable(true)
    if not realm then return end
    local list = realm[itemID]
    if type(list) ~= "table" then
        list = {}
        realm[itemID] = list
    end

    local hour = math.floor(at / 3600)
    local position = #list + 1
    for index = 1, #list - 1, 2 do
        if list[index] == hour then return end
        if list[index] > hour then position = index break end
    end

    table.insert(list, position, math.floor(price + 0.5))
    table.insert(list, position, hour)
    Trim(list, now)
    PriceHistory.changes = (PriceHistory.changes or 0) + 1
end

--------------------------------------------------------------------------------
-- Reading
--------------------------------------------------------------------------------

--- The kept prices for an item, oldest first, as { t = time(), p = copper },
--- from `since` seconds ago until now (all fourteen days when not given).
--- With `suffix`, that random suffix's prices instead.
function PriceHistory:GetPoints(itemID, since, now, suffix)
    now = now or time()
    local list = ListFor("priceHistory", itemID, suffix, false)
    if type(list) ~= "table" then return {} end

    local from = since and (now - since) or (now - KEEP_SECONDS)
    local points = {}

    for index = 1, #list - 1, 2 do
        local hour, price = list[index], list[index + 1]
        if type(hour) == "number" and type(price) == "number" then
            local t = hour * 3600
            if t + 3600 > from and t <= now then
                points[#points + 1] = { t = t, p = price }
            end
        end
    end

    return points
end

--- How many were listed each hour a scan saw the item, oldest first, as
--- { t = time(), q = count }, over the same span as GetPoints.
function PriceHistory:GetListed(itemID, since, now, suffix)
    now = now or time()
    local list = ListFor("priceListed", itemID, suffix, false)
    if type(list) ~= "table" then return {} end

    local from = since and (now - since) or (now - KEEP_SECONDS)
    local listed = {}

    for index = 1, #list - 1, 2 do
        local hour, quantity = list[index], list[index + 1]
        if type(hour) == "number" and type(quantity) == "number" then
            local t = hour * 3600
            if t + 3600 > from and t <= now then
                listed[#listed + 1] = { t = t, q = quantity }
            end
        end
    end

    return listed
end

--- The average of the prices shown, for the graph's average line.
function PriceHistory.Average(points)
    local sum, count = 0, 0
    for _, point in ipairs(points or {}) do
        if type(point.p) == "number" then
            sum, count = sum + point.p, count + 1
        end
    end
    if count == 0 then return nil end
    return math.floor(sum / count + 0.5)
end

--- An hour of the day as players of each language write it: "8pm" in
--- English, "20 Uhr" in German. A translation takes the third value, the
--- hour from 0 to 23; one with no line here shows the English.
function PriceHistory.HourText(hour)
    local suffix = hour < 12 and "am" or "pm"
    local twelve = hour % 12
    if twelve == 0 then twelve = 12 end
    return L.Format("%d%s", twelve, suffix, hour)
end

--- When in the day an item is cheapest and dearest, from the last seven days.
--
-- Each price is compared with that day's own average, so a price falling all
-- week does not make the morning look cheap just because mornings came
-- later. Only days scanned in two or more hours count. An hour is compared
-- once it was scanned on two of those days.
--
-- @return a table:
--   ready      true when the scans cover enough of the day to say
--   hours      different hours of the day scanned (on counted days)
--   days       days counted
--   steady     ready, and no hour is more than STEADY from another
--   buyHour, buyBelow     cheapest hour (0..23), and how far under its
--                         day's average it runs (0.08 = 8%)
--   sellHour, sellAbove   dearest hour, and how far over
function PriceHistory:GetBestTimes(itemID, now, suffix)
    local points = self:GetPoints(itemID, BEST_SECONDS, now, suffix)

    -- Group by the day on the player's clock.
    local byDay = {}
    for _, point in ipairs(points) do
        local stamp = date("*t", point.t)
        local dayKey = stamp.year * 10000 + stamp.month * 100 + stamp.day
        local day = byDay[dayKey]
        if not day then
            day = { sum = 0, count = 0, hours = {} }
            byDay[dayKey] = day
        end
        day.sum = day.sum + point.p
        day.count = day.count + 1
        day.hours[#day.hours + 1] = { hour = stamp.hour, p = point.p }
    end

    local sums, counts = {}, {}
    local seenHours, hours, days = {}, 0, 0

    for _, day in pairs(byDay) do
        if day.count >= 2 and day.sum > 0 then
            days = days + 1
            local average = day.sum / day.count
            for _, entry in ipairs(day.hours) do
                local h = entry.hour
                sums[h] = (sums[h] or 0) + entry.p / average
                counts[h] = (counts[h] or 0) + 1
                if not seenHours[h] then
                    seenHours[h] = true
                    hours = hours + 1
                end
            end
        end
    end

    local result = { ready = false, hours = hours, days = days }
    if hours < self.NEED_HOURS or days < self.NEED_DAYS then return result end

    local low, high, compared = nil, nil, 0
    for h = 0, 23 do
        if (counts[h] or 0) >= 2 then
            compared = compared + 1
            local average = sums[h] / counts[h]
            if not low or average < low.v then low = { h = h, v = average } end
            if not high or average > high.v then high = { h = h, v = average } end
        end
    end

    -- Two hours to compare at least; every hour alike is steady, not unknown.
    if not low or not high or compared < 2 then return result end

    result.ready = true
    result.buyHour, result.buyBelow = low.h, math.max(0, 1 - low.v)
    result.sellHour, result.sellAbove = high.h, math.max(0, high.v - 1)
    result.steady = (high.v - low.v) < self.STEADY
    return result
end

--- "1 hour", "5 hours", "1 day" or "5 days", in the player's language.
local function Hours(count)
    return count == 1 and L["1 hour"] or L.Format("%d hours", count)
end
local function Days(count)
    return count == 1 and L["1 day"] or L.Format("%d days", count)
end

--- The best times in words, longest first, for Theme.FitText; and a longer
--- explanation for a tooltip.
function PriceHistory:DescribeBestTimes(itemID, now, suffix)
    local best = self:GetBestTimes(itemID, now, suffix)

    if not best.ready then
        local hoursLeft = math.max(0, self.NEED_HOURS - best.hours)
        local daysLeft = math.max(0, self.NEED_DAYS - best.days)
        local texts = {
            L.Format("Best times: learning (%d of %d hours, %d of %d days)",
                math.min(best.hours, self.NEED_HOURS), self.NEED_HOURS,
                math.min(best.days, self.NEED_DAYS), self.NEED_DAYS),
            L["Best times: still learning"],
        }
        local why = L.Format("Scan at different times of day to learn when the price is lowest and highest. It needs scans in %d different hours, on %d days in the last week, with each hour scanned on two of those days.", self.NEED_HOURS, self.NEED_DAYS)
            .. "\n\n" .. L.Format("So far: %s and %s.", Hours(best.hours), Days(best.days))
        if hoursLeft == 0 and daysLeft == 0 then
            why = why .. "\n\n" .. L["Scan again at hours you have seen before, so they can be compared."]
        end
        return texts, why, best
    end

    if best.steady then
        return {
            L["Best times: none, it costs about the same all day"],
            L["Steady all day"],
        }, L.Format("Over the last week no hour ran more than %d%% from another, so it does not matter when you buy or sell.",
            math.floor(self.STEADY * 100)), best
    end

    local buy, sell = self.HourText(best.buyHour), self.HourText(best.sellHour)
    local below = math.floor(best.buyBelow * 100 + 0.5)
    local above = math.floor(best.sellAbove * 100 + 0.5)

    return {
        L.Format("Cheapest around %s (-%d%%), highest around %s (+%d%%)", buy, below, sell, above),
        L.Format("Cheapest around %s, highest around %s", buy, sell),
        L.Format("Buy ~%s, sell ~%s", buy, sell),
    }, L.Format("From %d days of scans in %d different hours. Around %s it ran %d%% under that day's average, and around %s %d%% over. A pattern, not a promise: a big seller can change it any day.",
        best.days, best.hours, buy, below, sell, above), best
end

--------------------------------------------------------------------------------
-- Upkeep
--------------------------------------------------------------------------------

--- Drop items with nothing left in the last fourteen days.
function PriceHistory:Prune(now)
    now = now or time()
    local removed = 0

    for _, root in ipairs({ "priceHistory", "priceListed" }) do
        local realm = RealmTable(false, root)
        for itemID, list in pairs(realm or {}) do
            if type(list) == "table" then
                Trim(list, now)
                if #list == 0 then
                    realm[itemID] = nil
                    if root == "priceHistory" then removed = removed + 1 end
                end
            end
            -- Anything else is left as it is: never delete what cannot be read.
        end
    end

    -- Each suffix's lines, and an item once none of its suffixes has any.
    for _, root in ipairs({ "suffixHistory", "suffixListed" }) do
        local realm = RealmTable(false, root)
        for itemID, suffixes in pairs(realm or {}) do
            if type(suffixes) == "table" then
                for suffix, list in pairs(suffixes) do
                    if type(list) == "table" then
                        Trim(list, now)
                        if #list == 0 then suffixes[suffix] = nil end
                    end
                end
                if next(suffixes) == nil then realm[itemID] = nil end
            end
        end
    end
    return removed
end

--- How many items have a history on this realm.
function PriceHistory:Count()
    local realm = RealmTable(false)
    local count = 0
    for _ in pairs(realm or {}) do count = count + 1 end
    return count
end

function PriceHistory:OnEnable()
    self:Prune()
end
