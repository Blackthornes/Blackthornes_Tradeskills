-- Blackthornes Tradeskills -- UI/Tab_Prices.lua
-- The price database, browsable.
--
-- The Profit tab tells you what to make; this tells you why it thinks so. Every
-- number the profit engine uses is visible here, including the ones that
-- undermine it: how thin the market is, how old the reading is, and how few
-- scans it rests on.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

-- Headings and tab words in Title Case under the glass look (Core/Util.lua).
local function Titled(text)
    local fn = ns.Util and ns.Util.Titled
    if fn then return fn(text) end
    return text
end

local Theme = ns.Theme
local Widgets = ns.Widgets
local Util = ns.Util

local UI = ns.UI

local ROW_HEIGHT = 22
local DETAIL_WIDTH = 300
-- Room between the detail pane's rows. With every row shown the graph was
-- left a sliver (a player's report, 2026-10-18), so the gaps are a little
-- smaller and the three rows below go under the Market value row's hover.
local ROW_GAP = 6
-- A search opens items to show their suffixes when it finds this many or fewer.
local AUTO_OPEN_MOST = 30
local FOLDED_ROWS = { quantity = true, scans = true, confidence = true }
-- The price graph's plot never gets less than this. In a short window a
-- "Never below" price (with its Highest and When Cheaper rows) left it one
-- line tall (a player's report, 2026-11-23), so while it would be shorter
-- these rows go under the Market value row's hover too, in this order.
local GRAPH_MIN = 60
local SQUEEZE_ORDER = { "bags", "liquidity", "rival", "own" }

-- Right to left. Money sits to the right, so its coins line up; the rest is
-- centred under its heading. `width` is the least each gets:
-- Widgets.FitColumns widens it to fit the heading and a full amount.
local COLUMNS = {
    -- Market value now against its average over the picked period
    -- (2026-10-14): green up, red down.
    { key = "trend",     label = L["TREND"], width = 48, justify = "CENTER" },
    { key = "age",       label = L["AGE"], width = 44, justify = "CENTER" },
    { key = "liquidity", label = L["MOVES"], width = 52, justify = "CENTER" },
    { key = "quantity",  label = L["LISTED"], width = 52, justify = "CENTER" },
    -- Few columns, so room for two digits of gold.
    { key = "min",       label = L["CHEAPEST"], width = 80, money = true, sample = "88g 88s 88c" },
    { key = "market",    label = L["MARKET"], width = 80, money = true, sample = "88g 88s 88c" },
}

-- Any column but the name can be hidden (UI/Columns.lua).
ns.Columns:Register("prices", L["Prices"], COLUMNS)

local state = {
    search = "",
    reagentsOnly = false,
    favouritesOnly = false,
    mineOnly = false,
    enchantingOnly = false,
    sortBy = "market",
    selected = nil,
    -- Items opened or closed by hand to show their suffixes, by item ID
    -- (true or false). Unset means open while searching, else closed.
    open = {},
}

local widgets = {}

--------------------------------------------------------------------------------
-- Data
--------------------------------------------------------------------------------

--- Item IDs used as reagents by any cached recipe.
local function GetReagentSet()
    local reagents = {}

    for _, recipe in pairs(ns.Recipes:GetAll()) do
        for _, reagent in ipairs(recipe.reagents or {}) do
            reagents[reagent.itemID] = true
        end

        if recipe.outputItemID then
            reagents[recipe.outputItemID] = true
        end
    end

    return reagents
end

--- An item's plain name without fetching it: the saved facts first, then
--- the client only for an item it already holds. The whole price table is
--- thousands of items, and reading each through the client on every redraw
--- pushed bag items out of its small cache (Ready to sell then flickers).
local function PlainName(itemID)
    local name = ns.Disenchant and ns.Disenchant.KnownName and ns.Disenchant:KnownName(itemID)
    if name then return name end

    if Util.HasFunction("C_Item.IsItemDataCachedByID") then
        local ok, cached = pcall(C_Item.IsItemDataCachedByID, itemID)
        if not ok or cached ~= true then return nil end
    else
        return nil
    end

    local ok, itemName = pcall(C_Item.GetItemInfo, itemID)
    return ok and itemName or nil
end

--- Names the addon saved itself, for items the game has not loaded: the
--- sales history's item names and what your recipes make. Read from saved
--- data only, so a search never asks the game to load anything.
local function StoredNames()
    local names = {}

    if ns.Mail and ns.Mail.GetLedger then
        local ok, ledger = pcall(ns.Mail.GetLedger, ns.Mail)
        for _, entry in ipairs(ok and type(ledger) == "table" and ledger.entries or {}) do
            if entry.itemID and type(entry.name) == "string" then names[entry.itemID] = entry.name end
        end
    end

    for _, record in pairs(ns.db and ns.db.characters or {}) do
        for _, recipe in pairs(type(record) == "table" and record.recipes or {}) do
            local itemID = type(recipe) == "table" and recipe.outputItemID
            if itemID and not names[itemID] and type(recipe.name) == "string" then
                names[itemID] = recipe.name
            end
        end
    end

    -- A starred item keeps the name it had when it was starred.
    for itemID, name in pairs(ns.Prices.GetFavourites and ns.Prices:GetFavourites() or {}) do
        if not names[itemID] and type(name) == "string" then names[itemID] = name end
    end

    -- And an item given its own price, the name it had then.
    for itemID, entry in pairs(ns.Prices.GetAllMine and ns.Prices:GetAllMine() or {}) do
        if not names[itemID] and type(entry) == "table" and type(entry.name) == "string" then
            names[itemID] = entry.name
        end
    end

    return names
end

local function IsFavourite(itemID)
    return ns.Prices.IsFavourite ~= nil and ns.Prices:IsFavourite(itemID)
end

--- The price the player set on an item (or one suffix of it), its kind,
--- and true when it was the suffix's own; or nil.
local function Mine(itemID, suffix)
    if not ns.Prices.GetMine then return nil end
    return ns.Prices:GetMine(itemID, suffix)
end

--- The item or any of its suffixes has a price the player set.
local function AnyMine(itemID)
    if ns.Prices.HasMine then return ns.Prices:HasMine(itemID) end
    return Mine(itemID) ~= nil
end

local SortRows, SuffixMatcher, AddSuffixRows, Refresh

-- Picking the tab built a row for every priced item (thousands after a
-- scan), read each one's stock history and trend, and sorted them all, in
-- one frame (the owner's report, 2026-11-21, swapping tabs at the auction
-- house). The sorted rows are now kept until something they are built from
-- changes: the prices (Prices.changes, counted for stars, own prices and
-- pruning too), a setting, the day the trend is measured from, or the
-- filters and sort. Kept rows get their suffix count read again,
-- since it moves with the clock. Not kept while names are wanted (a
-- search or a sort by name: names arrive late from the game) or under
-- Reagents Only (it follows the recipes).
--
-- A price or two changing (a search or a post at the auction house) built
-- and sorted every row again on the next pick. When the prices say which
-- items changed (Prices:TouchedSince) and no heading is clicked, only those
-- items' rows are taken out and put back in their sorted place (2026-11-26).
local keptRows = { key = nil, changes = nil, rows = nil }

local function KeptKey(prices, trendDays)
    local sorter = widgets.sorter
    return table.concat({
        tostring(prices),
        tostring(ns.Config and ns.Config.changes or 0),
        tostring(math.floor(time() / 86400)), tostring(trendDays),
        tostring(state.sortBy), tostring(sorter and sorter.key), tostring(sorter and sorter.ascending),
        tostring(state.favouritesOnly), tostring(state.mineOnly), tostring(state.enchantingOnly),
        tostring(Util.Count and Util.Count(ns.Prices.GetFavourites and ns.Prices:GetFavourites() or {})),
        tostring(Util.Count and Util.Count(ns.Prices.GetAllMine and ns.Prices:GetAllMine() or {})),
    }, ":")
end

--- Keep these rows as the list for `key`, as of `changes`.
local function KeepRows(key, changes, rows)
    keptRows.key, keptRows.changes, keptRows.rows = key, changes, rows
    -- The rows with suffixes, picked out on the next draw.
    keptRows.suffixed = nil
end

--- The kept rows with what the clock moves read again, or nil. Only rows
--- with suffixes are looked at: a suffix count is counted again once the
--- first of its suffixes has turned too old. An age is worked out when a
--- row is asked for it. Every row was walked for both on each pick, which
--- was nearly all of it (2026-12-25).
local function KeptRows(key, changes)
    if keptRows.key ~= key or keptRows.changes ~= changes or not keptRows.rows then return nil end
    local rows, suffixed = keptRows.rows, keptRows.suffixed
    if not suffixed then
        suffixed = {}
        for index = 1, #rows do
            local row = rows[index]
            if row.suffixCount > 0 then suffixed[#suffixed + 1] = row end
        end
        keptRows.suffixed = suffixed
    end
    local now = time()
    for index = 1, #suffixed do
        local row = suffixed[index]
        if now > row.suffixHolds then
            local count, holds = ns.Prices:SuffixCount(row.itemID)
            row.suffixCount, row.suffixHolds = count or 0, holds or math.huge
            -- Asked first: clearing a field a row lacks still takes a slot.
            if rawget(row, "open") ~= nil then row.open = nil end
        end
    end
    return rows, suffixed
end

--- Forget the kept rows (for the tests, whose pretend prices change).
function UI._PricesForget() KeepRows(nil, nil, nil) end

--- Pick the menu's sort (for the tests).
function UI._PricesSort(sortBy) state.sortBy = sortBy end

local RowBefore

-- Picked after a change that names no item (a full scan), the tab built and
-- sorted every row in that one frame. Once rows are kept, such a pick leaves
-- the rows it had up and builds a few a frame, then draws the list an
-- at-once build gives. The rows are sorted in runs as they are built and the
-- runs merged two at a time in later frames: the sort has no ties (RowBefore
-- ends on the item), so the order is table.sort's. Any other refresh (a click, a filter, a
-- search) still answers at once and drops a build under way, and so does the
-- first draw, so the list never opens empty. The same way Level Up and
-- Profit build when picked (2026-11-26).
local SLICE_MS = 4
local RUN = 1000
-- A step of the build that merges two runs, where the others add an item.
local MERGE = {}
local spreadNext = false
local building = nil
-- Still on this tab's list; set once the views are made.
local StillShowing = function() return true end

local function StopBuilding()
    local worker = building
    building = nil
    if worker then worker:Cancel() end
end

--- Two sorted runs as one.
local function MergeTwo(a, b, Before)
    local out, x, y, n = {}, 1, 1, 0
    local countA, countB = #a, #b
    while x <= countA and y <= countB do
        n = n + 1
        if Before(b[y], a[x]) then
            out[n] = b[y]
            y = y + 1
        else
            out[n] = a[x]
            x = x + 1
        end
    end
    for i = x, countA do n = n + 1; out[n] = a[i] end
    for i = y, countB do n = n + 1; out[n] = b[i] end
    return out
end

--- Merge the two oldest runs, the smallest there are. False with one left.
local function MergeOnce(runs, Before)
    if #runs < 2 then return false end
    local a, b = table.remove(runs, 1), table.remove(runs, 1)
    runs[#runs + 1] = MergeTwo(a, b, Before)
    return true
end

-- The items the search has ruled out by name, so the next letter does not ask
-- them again: a name without "cop" in it has no "copp" either. Every priced
-- item's name, and every suffix it has, was read on each key. Only an item
-- with its real name is noted (a name can arrive late), with the packed
-- suffixes it had, so new ones are looked at. The notes go when the letters no
-- longer hold the last ones, the prices are another house's, a suffix's name
-- is learned, or the box is emptied.
-- @return { [itemID] = its packed suffixes, or true when it has none }
local ruled = { needle = nil, prices = nil, items = nil, tails = nil }

local function RuledOut(needle, prices)
    if not needle then
        ruled.needle, ruled.prices, ruled.items = nil, nil, nil
        return nil
    end
    local tails = 0
    for _ in pairs(ns.Prices.SuffixTails and ns.Prices:SuffixTails() or {}) do tails = tails + 1 end
    if not (ruled.items and ruled.prices == prices and ruled.tails == tails
        and needle:find(ruled.needle, 1, true)) then
        ruled.items = {}
    end
    ruled.needle, ruled.prices, ruled.tails = needle, prices, tails
    return ruled.items
end

--- The list to draw, or nil when `spread` was asked and the rows are being
--- built over frames: they draw themselves when done.
local function BuildList(spread)
    local rows = {}
    local reagents = state.reagentsOnly and GetReagentSet() or nil
    local favourites = ns.Prices.GetFavourites and ns.Prices:GetFavourites() or {}

    -- Names are only needed to search or sort by; the label itself is read
    -- for the rows on screen, in UpdateRow.
    local wantNames = state.search ~= "" or state.sortBy == "name"
        or (widgets.sorter ~= nil and widgets.sorter.key == "name")
    local stored = wantNames and StoredNames() or {}

    local prices = ns.Prices:GetTable()
    local trendDays = ns.Prices.TrendDays and ns.Prices:TrendDays() or 7

    local keepKey = not wantNames and not reagents and type(time) == "function"
        and Util and Util.Count and KeptKey(prices, trendDays) or nil
    local changes = ns.Prices.changes or 0
    if keepKey then
        local kept, suffixed = KeptRows(keepKey, changes)
        if kept then return AddSuffixRows(kept, suffixed) end
    end

    -- The Enchanting tab's materials list lives here now
    -- (2026-10-07): every enchanting material, priced or not.
    local materials
    if state.enchantingOnly and ns.Disenchant and ns.Disenchant.MATERIALS then
        materials = {}
        for _, material in ipairs(ns.Disenchant.MATERIALS) do
            materials[material.itemID] = material.name or true
            if wantNames and type(material.name) == "string" and not stored[material.itemID] then
                stored[material.itemID] = material.name
            end
        end
    end

    -- A search is settled on the name before the row is built: a row reads
    -- its item's stock history and trend, and each key typed read them for
    -- every priced item only to drop most of the rows.
    local needle = state.search ~= "" and state.search:lower() or nil
    local matcher
    local ruledOut = RuledOut(needle, prices)

    -- How fast an item moves and its trend are read when first asked for:
    -- by the rows on screen, or by every row under a sort on that column.
    -- Reading both for every priced item was most of the tab's first draw
    -- after each scan (2026-11-26).
    local lazy = { __index = function(row, key)
        if key == "liquidity" then
            if rawget(row, "readMoves") then return nil end
            rawset(row, "readMoves", true)
            local value = ns.Prices:GetSalesPerDay(row.itemID)
            if value ~= nil then rawset(row, "liquidity", value) end
            return value
        elseif key == "trend" then
            if rawget(row, "readTrend") then return nil end
            rawset(row, "readTrend", true)
            local value = ns.Prices.GetTrend and (ns.Prices:GetTrend(row.itemID, trendDays)) or nil
            if value ~= nil then rawset(row, "trend", value) end
            return value
        elseif key == "age" then
            -- Never kept: it moves with the clock.
            local seen = row.record.seen
            return seen and time() - seen or math.huge
        elseif key == "name" then
            return ""
        elseif key == "open" then
            return false
        end
        return nil
    end }

    local function Add(itemID, record)
        if ruledOut and ruledOut[itemID] == (record.suffixes or true) then return end
        if reagents and not reagents[itemID] then return end
        if materials and not materials[itemID] then return end
        if state.favouritesOnly and favourites[itemID] == nil then return end
        if state.mineOnly and not AnyMine(itemID) then return end

        local known = wantNames and PlainName(itemID) or nil
        local name = known or wantNames and (stored[itemID]
            or ("~item %d"):format(itemID)) or ""
        local suffixCount, suffixHolds = 0, nil
        if record.suffixes and ns.Prices.SuffixCount then
            suffixCount, suffixHolds = ns.Prices:SuffixCount(itemID)
            suffixCount = suffixCount or 0
        end
        local onlySuffixes
        if needle and not name:lower():find(needle, 1, true) then
            -- "of the Bear" finds the item, showing only its Bear.
            if suffixCount > 0 then
                matcher = matcher or SuffixMatcher(needle)
                onlySuffixes = matcher({ itemID = itemID, record = record, name = name })
            end
            if not onlySuffixes then
                -- Suffixes still in a table can gain one unseen.
                if known and type(record.suffixes) ~= "table" then
                    ruledOut[itemID] = record.suffixes or true
                end
                return
            end
        end

        -- Eight fields and no more: a ninth, or a nil inside the braces,
        -- doubles what each of the thousands of rows kept here takes. A row
        -- built without names reads "" for its own (lazy).
        local row = setmetatable({
            itemID = itemID,
            record = record,
            market = record.market or 0,
            min = record.min or 0,
            quantity = record.quantity or 0,
            suffixCount = suffixCount,
            suffixHolds = suffixHolds or math.huge,
        }, lazy)
        if wantNames then row.name = name end
        if onlySuffixes then row.onlySuffixes = onlySuffixes end
        rows[#rows + 1] = row
    end

    -- Only a few items' prices moved since the kept rows were built: their
    -- rows alone are made again. Each goes back where the sort would put
    -- it, so the list is the one a full build gives.
    local mine = ns.Prices.GetAllMine and ns.Prices:GetAllMine() or {}
    if keepKey and keptRows.key == keepKey and keptRows.rows
        and not (widgets.sorter and widgets.sorter.key) and ns.Prices.TouchedSince then
        local touched = ns.Prices:TouchedSince(keptRows.changes)
        if touched then
            local old, stay = keptRows.rows, {}
            for _, row in ipairs(old) do
                if not touched[row.itemID] then stay[#stay + 1] = row end
            end
            for itemID in pairs(touched) do
                local record = prices[itemID]
                if type(itemID) == "number" and not record and (favourites[itemID] ~= nil
                    or (mine[itemID] ~= nil and AnyMine(itemID))
                    or (materials and materials[itemID])) then
                    record = {}
                end
                if record then Add(itemID, record) end
            end
            local Before = RowBefore(state.sortBy)
            for _, row in ipairs(rows) do
                -- The first row this one goes before.
                local low, high = 1, #stay + 1
                while low < high do
                    local middle = math.floor((low + high) / 2)
                    if Before(row, stay[middle]) then high = middle else low = middle + 1 end
                end
                table.insert(stay, low, row)
            end
            KeepRows(keepKey, changes, stay)
            return AddSuffixRows(KeptRows(keepKey, changes))
        end
    end

    local function AddUnpriced()
        -- A starred item with no price yet (never scanned, or pruned for age)
        -- still shows, with dashes, so it never quietly drops off the list.
        local added = {}
        for itemID in pairs(favourites) do
            if type(itemID) == "number" and not prices[itemID] then
                Add(itemID, {})
                added[itemID] = true
            end
        end

        -- So does an item given its own price.
        for itemID in pairs(mine) do
            if type(itemID) == "number" and not prices[itemID] and not added[itemID] and AnyMine(itemID) then
                Add(itemID, {})
                added[itemID] = true
            end
        end

        -- And, with Enchanting materials ticked, a material never scanned.
        for itemID in pairs(materials or {}) do
            if not prices[itemID] and not added[itemID] then Add(itemID, {}) end
        end
    end

    -- The first build too (2026-12-04): it was at once, a row for every
    -- priced item in the frame the tab was first picked. It says so where
    -- an empty list's words go.
    if spread and keepKey and type(Util.NewWorker) == "function" then
        if not keptRows.rows and widgets.emptyLabel then
            widgets.emptyLabel:SetText(L["Working it out"])
            widgets.emptyLabel:Show()
        end
        -- Every priced item, then a step for each merge its runs can need.
        local ids = {}
        for itemID in pairs(prices) do ids[#ids + 1] = itemID end
        for _ = 1, math.floor(#ids / RUN) + 3 do ids[#ids + 1] = MERGE end

        local Before = RowBefore(state.sortBy)
        local runs = {}
        local function CloseRun()
            if #rows == 0 then return end
            table.sort(rows, Before)
            runs[#runs + 1] = rows
            rows = {}
        end

        local allAdded = false
        local function Merge()
            if not allAdded then
                allAdded = true
                AddUnpriced()
                CloseRun()
            end
            MergeOnce(runs, Before)
        end

        local worker
        worker = Util.NewWorker({
            budgetMs = SLICE_MS,
            onItem = function(itemID)
                if building ~= worker then return end
                -- Another tab or view was picked, or the window shut: the
                -- next time this one shows it builds afresh.
                if not StillShowing() then
                    StopBuilding()
                    return
                end
                if itemID == MERGE then return Merge() end
                local record = prices[itemID]
                if record then Add(itemID, record) end
                if #rows >= RUN then CloseRun() end
            end,
            onDone = function()
                if building ~= worker then return end
                building = nil
                if not StillShowing() then return end

                repeat Merge() until #runs < 2
                local sorted = runs[1] or {}
                -- A clicked heading's order over the menu's.
                if widgets.sorter then sorted = widgets.sorter:Sort(sorted) end

                -- Kept as of when the build began. The draw then mends
                -- whatever moved since, as it does for any kept rows: the
                -- items named, or a fresh build at once.
                KeepRows(keepKey, changes, sorted)
                Refresh()
            end,
        })
        building = worker
        worker:Start(ids)
        return nil
    end

    for itemID, record in pairs(prices) do
        Add(itemID, record)
    end
    AddUnpriced()

    rows = SortRows(rows)
    if keepKey then KeepRows(keepKey, changes, rows) end
    return AddSuffixRows(rows)
end

--- Whether row a goes before row b under the menu's sort.
function RowBefore(sortBy)
    return function(a, b)
        -- Age sorts ascending: freshest first is the useful direction.
        if sortBy == "age" then
            -- One scan prices many items at once; ties go by item so those
            -- rows do not swap places on every redraw.
            -- By when each was seen, not by the age, so a second ticking
            -- over halfway cannot put two rows of one scan out of order.
            local left, right = a.record.seen, b.record.seen
            if left ~= right then
                if not left or not right then return left ~= nil end
                return left > right
            end
            return a.itemID < b.itemID
        end

        if sortBy == "name" then
            if a.name ~= b.name then return a.name < b.name end
            return a.itemID < b.itemID
        end

        local left = a[sortBy] or 0
        local right = b[sortBy] or 0

        if left == right then
            if a.itemID ~= b.itemID then return a.itemID < b.itemID end
            return (tonumber(a.suffix) or 0) < (tonumber(b.suffix) or 0)
        end
        return left > right
    end
end

--- Sort item rows, or one item's suffix rows, by the picked column.
function SortRows(rows)
    table.sort(rows, RowBefore(state.sortBy))

    -- A clicked heading's order over the menu's.
    if widgets.sorter then rows = widgets.sorter:Sort(rows) end

    return rows
end

--------------------------------------------------------------------------------
-- Suffix rows (a player's report, the owner said build it, 2026-11-20): an
-- item whose random suffixes have prices of their own ("of the Bear") opens
-- to show each one as a row under it, sorted the same way. Open while
-- searching, closed otherwise, unless the player opened or closed it.
--------------------------------------------------------------------------------

--- A suffix's name without its item's ("of the Bear"), else "Suffix 14322".
local function ShortSuffixName(itemID, suffix, full, tails)
    local tail = tails and (tails[tonumber(suffix) or suffix] or tails[suffix])
    if type(tail) == "string" then
        tail = tail:gsub("^%s+", "")
        if tail ~= "" then return tail end
    end
    if type(full) == "string" then
        local base = PlainName(itemID)
        if base and full:sub(1, #base) == base and #full > #base then
            local tail = full:sub(#base + 1):gsub("^%s+", "")
            if tail ~= "" then return tail end
        end
        return full
    end
    return L.Format("Suffix %d", tonumber(suffix) or 0)
end

--- Whether the search finds an item by one of its suffixes' names, read
--- from the names the addon keeps (no client calls, so typing stays quick).
--- Gives a function(row) answering the set of suffixes that match, or nil.
function SuffixMatcher(needle)
    local tails = ns.Prices.SuffixTails and ns.Prices:SuffixTails() or {}
    local byTail, spans = {}, {}
    for suffix, tail in pairs(tails) do
        if type(tail) == "string" then
            local lower = tail:lower()
            local key = tonumber(suffix) or suffix
            if lower:find(needle, 1, true) then
                byTail[key] = true
            else
                -- The search runs from the item's name into the suffix's
                -- ("chestpiece of the b"): what must end the item's name.
                for cut = 2, #needle do
                    local rest = needle:sub(cut)
                    if lower:sub(1, #rest) == rest then
                        local list = spans[key] or {}
                        list[#list + 1] = needle:sub(1, cut - 1)
                        spans[key] = list
                    end
                end
            end
        end
    end
    if not next(byTail) and not next(spans) then
        return function() return nil end
    end

    -- Packed suffixes are asked for these few alone, not read through.
    local marks = {}
    for key in pairs(byTail) do marks[key] = "|" .. tostring(key) .. ":" end
    for key in pairs(spans) do marks[key] = "|" .. tostring(key) .. ":" end

    return function(row)
        local record = row.record
        local suffixes = type(record) == "table" and record.suffixes
        if not suffixes then return nil end
        local lowerName = row.name:lower()
        local found
        if type(suffixes) == "string" then
            for key, mark in pairs(marks) do
                if suffixes:find(mark, 1, true) then
                    local hit = byTail[key]
                    for _, head in ipairs(not hit and spans[key] or {}) do
                        if lowerName:sub(-#head) == head then hit = true; break end
                    end
                    if hit then
                        found = found or {}
                        found[key] = true
                    end
                end
            end
            return found
        end
        for suffix in (ns.Prices.EachSuffix or pairs)(suffixes) do
            local key = tonumber(suffix) or suffix
            local hit = byTail[key]
            if not hit and spans[key] then
                for _, head in ipairs(spans[key]) do
                    if lowerName:sub(-#head) == head then hit = true; break end
                end
            end
            if hit then
                found = found or {}
                found[key] = true
            end
        end
        return found
    end
end

--- The item rows with each open item's suffix rows put in under it.
--- `suffixed` is the rows that have any, when the caller knows them.
function AddSuffixRows(rows, suffixed)
    -- A short search ("c") finds hundreds of items: those stay closed, so
    -- the list stays readable and no name is looked up for each suffix.
    local searching = state.search ~= "" and #rows <= AUTO_OPEN_MOST
    local anyOpen = false
    for _, row in ipairs(suffixed or rows) do
        if row.suffixCount and row.suffixCount > 0 then
            local open = state.open[row.itemID]
            if open == nil then open = searching end
            if open or rawget(row, "open") then row.open = open or nil end
            anyOpen = anyOpen or open
        end
    end
    if not anyOpen or not ns.Prices.SuffixRows then return rows end

    local tails = ns.Prices.SuffixTails and ns.Prices:SuffixTails() or nil
    local out = {}
    for _, row in ipairs(rows) do
        out[#out + 1] = row
        if row.open then
            local kids = {}
            for _, suffixRow in ipairs(ns.Prices:SuffixRows(row.itemID)) do
                local key = tonumber(suffixRow.suffix) or suffixRow.suffix
                if not row.onlySuffixes or row.onlySuffixes[key] then
                    kids[#kids + 1] = {
                        kid = true,
                        parent = row,
                        itemID = row.itemID,
                        suffix = suffixRow.suffix,
                        fullName = suffixRow.name,
                        record = { market = suffixRow.market, min = suffixRow.min,
                                   rivalMin = suffixRow.rival, quantity = suffixRow.quantity,
                                   seen = suffixRow.seen },
                        market = suffixRow.market or 0,
                        min = suffixRow.min or 0,
                        quantity = suffixRow.quantity or 0,
                        name = ShortSuffixName(row.itemID, suffixRow.suffix, suffixRow.name, tails),
                    }
                end
            end
            for _, kid in ipairs(SortRows(kids)) do out[#out + 1] = kid end
        end
    end
    return out
end

--- The same row: an item, or one suffix of it.
local function SameEntry(a, b)
    if a == nil or b == nil then return false end
    if a.itemID ~= b.itemID then return false end
    if a.kid or b.kid then return a.kid == b.kid and a.suffix == b.suffix end
    return true
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local BuildMyPrice

--- The favourite star: a gold star when the item is starred, a grey one when
--- not, lit under the mouse with a tooltip saying what a click does, so it
--- reads as a button rather than decoration. `getItemID` names the item the
--- star belongs to when it is clicked.
local function CreateStar(parent, size, getItemID)
    local star = CreateFrame("Button", nil, parent)
    star:SetSize(size + 4, size + 4)

    local file = (Theme.MEDIA or "") .. "SkillUpStar"

    -- A soft gold light behind the star, under the mouse and when starred.
    local glow = star:CreateTexture(nil, "BACKGROUND")
    glow:SetPoint("CENTER")
    glow:SetSize(size + 10, size + 10)
    glow:SetTexture(file)
    pcall(glow.SetBlendMode, glow, "ADD")
    glow:SetAlpha(0)
    star.glow = glow

    local art = star:CreateTexture(nil, "ARTWORK")
    art:SetPoint("CENTER")
    art:SetSize(size, size)
    art:SetTexture(file)
    star.art = art

    local function Paint(hovered)
        local on = star.itemID ~= nil and IsFavourite(star.itemID)
        star.on = on
        pcall(art.SetDesaturated, art, not on)
        if on then
            art:SetVertexColor(1, 1, 1)
            art:SetAlpha(1)
        else
            -- Grey but plain to see, brighter under the mouse.
            art:SetVertexColor(0.85, 0.85, 0.85)
            art:SetAlpha(hovered and 0.95 or 0.5)
        end
        glow:SetAlpha(hovered and 0.55 or on and 0.2 or 0)
    end
    star.Paint = Paint

    function star:SetItem(itemID)
        self.itemID = itemID
        Paint(self.IsMouseOver ~= nil and self:IsMouseOver() == true)
    end

    local function ShowTip()
        GameTooltip:SetOwner(star, "ANCHOR_TOP")
        GameTooltip:SetText(star.on and L["Remove from favourites"] or L["Add to favourites"], 1, 1, 1, 1, true)
        GameTooltip:AddLine(L["Tick Favourites only to hide everything you haven't starred."], 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end

    star:SetScript("OnClick", function(self)
        local itemID = getItemID and getItemID() or self.itemID
        if not itemID then return end

        local on = not IsFavourite(itemID)
        local name = PlainName(itemID)
        ns.Prices:SetFavourite(itemID, on, name)

        -- Starred by hand, the star pops: a little past full size, then settles.
        if on and ns.Motion and ns.Motion.Run then
            ns.Motion:Run(art, "pop", 0.25, function(p)
                local grown = math.max(1, size * p)
                art:SetSize(grown, grown)
            end, { ease = ns.Motion.EaseOutBack })
        end

        if Refresh then Refresh() end
        Paint(true)
        ShowTip()
    end)

    star:SetScript("OnEnter", function()
        Paint(true)
        ShowTip()
    end)
    star:SetScript("OnLeave", function()
        Paint(false)
        GameTooltip:Hide()
    end)

    Paint(false)
    return star
end

--- The shown columns from the right edge; the name has the rest.
local function PlaceRow(row)
    local offset = ns.Columns:Place("prices", COLUMNS, row.cells)
    row.name:SetPoint("RIGHT", row, "RIGHT", offset - 8, 0)
    row.columnsVersion = ns.Columns.version
end

local function CreateRow(row)
    -- The favourite star at the row's left end, before the icon.
    row.star = CreateStar(row, 14, function() return row.data and row.data.itemID end)
    row.star:SetPoint("LEFT", 4, 0)

    -- The item's icon beside its name, as the bags draw it.
    row.icon = Theme.CreateItemIcon(row, 16)
    row.icon:SetPoint("LEFT", 26, 0)

    row.name = Theme.CreateLabel(row, "small", "text")
    row.name:SetPoint("LEFT", 46, 0)

    -- The gold + or - that opens an item's suffix rows, after its icon.
    local fold = CreateFrame("Button", nil, row)
    fold:SetSize(14, 18)
    fold:SetPoint("LEFT", 44, 0)
    fold.text = Theme.CreateLabel(fold, "small", "accent", "CENTER")
    fold.text:SetPoint("CENTER")
    local mark = ns.HouseKit and ns.HouseKit.FoldMark and ns.HouseKit.FoldMark(fold)
    if mark then
        mark:SetPoint("CENTER")
        fold.mark = mark
    end
    fold:SetScript("OnClick", function()
        local entry = row.data
        if not (entry and not entry.kid and (entry.suffixCount or 0) > 0) then return end
        state.open[entry.itemID] = not entry.open
        if Refresh then Refresh() end
        if GameTooltip:IsOwned(fold) then fold:GetScript("OnEnter")(fold) end
    end)
    fold:SetScript("OnEnter", function(self)
        local entry = row.data
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(entry and entry.open and L["Hide the suffixes"] or L["Show each suffix"], 1, 1, 1)
        GameTooltip:Show()
    end)
    fold:SetScript("OnLeave", function() GameTooltip:Hide() end)
    fold:Hide()
    row.fold = fold

    row.cells = {}
    for _, column in ipairs(COLUMNS) do
        row.cells[column.key] = Theme.CreateLabel(row, "small", "muted", column.justify or "RIGHT")
    end

    PlaceRow(row)
end

local function UpdateRow(row, entry)
    if row.columnsVersion ~= ns.Columns.version then PlaceRow(row) end

    entry.label = Util.GetItemLabel(entry.itemID)
    local count = not entry.kid and entry.suffixCount or 0

    -- A suffix row sits under its item, past the + or -, with no star or
    -- icon: the item's colour and the suffix's name ("of the Bear").
    row.star:SetShown(not entry.kid)
    row.icon:SetShown(not entry.kid)
    row.fold:SetShown(count > 0)
    if count > 0 then
        local mark = rawget(row.fold, "mark")
        if mark then
            mark:SetFolded(not entry.open)
        else
            row.fold.text:SetText(entry.open and "-" or "+")
        end
    end
    row.name:SetPoint("LEFT", (entry.kid or count > 0) and 60 or 46, 0)

    if entry.kid then
        row.waitsFor = nil
        local color = type(entry.label) == "string" and entry.label:match("^|c%x%x%x%x%x%x%x%x") or ""
        local label = color .. entry.name .. (color ~= "" and "|r" or "")
        -- A suffix with its own price says so, as its item does.
        if select(3, Mine(entry.itemID, entry.suffix)) then
            label = L.Format("%s  |c%smy price|r", label, ns.COLORS.warn)
        end
        Theme.SetRowName(row.name, label)
    else
        -- An item the game had not loaded yet shows "item 1234". The row
        -- remembers it, so its name is put in once the game sends it.
        row.waitsFor = entry.label == L.Format("item %d", entry.itemID) and entry.itemID or nil
        local label = entry.label
        -- An item with its own price says so, in gold, beside its name.
        if Mine(entry.itemID) then
            label = L.Format("%s  |c%smy price|r", label, ns.COLORS.warn)
        end
        if count > 0 then
            local words = count == 1 and L["1 suffix"] or L.Format("%d suffixes", count)
            label = ("%s  |c%s%s|r"):format(label, ns.COLORS.muted, words)
        end
        Theme.SetRowName(row.name, label)
        Theme.SetItemIcon(row.icon, entry.itemID)
        row.star:SetItem(entry.itemID)
    end

    local stale = ns.Prices:IsStale(entry.itemID)
    row.name:SetTextColor(Theme.Unpack(stale and "muted" or "text"))

    local cells = row.cells

    -- Measured into the cell: "12g 34s 56c" is wider than it, and was cut
    -- off. It drops to the two largest coins, then one, rounded.
    Theme.SetMoneyText(cells.market, entry.record.market, { short = true })
    cells.market:SetTextColor(Theme.Unpack("text"))

    local listedMin = entry.record.min ~= nil
    if listedMin then
        Theme.SetMoneyText(cells.min, entry.record.min, { short = true })
    else
        cells.min:SetText(L["none"])
    end
    cells.min:SetTextColor(Theme.Unpack(listedMin and "text" or "dim"))

    -- Sold out reads as sold out, apart from a thin shelf at a glance.
    local listed = (entry.quantity or 0) > 0
    cells.quantity:SetText(listed and Util.Comma(entry.quantity) or L["none"])
    cells.quantity:SetTextColor(Theme.Unpack(listed and "muted" or "dim"))

    if entry.kid then
        -- Movement and trend are kept for the item as a whole.
        cells.liquidity:SetText("--")
        cells.liquidity:SetTextColor(Theme.Unpack("dim"))
    elseif entry.liquidity then
        cells.liquidity:SetText(("%d%%"):format(math.floor(entry.liquidity * 100)))
        cells.liquidity:SetTextColor(Theme.Unpack(entry.liquidity >= 0.30 and "profit" or "muted"))
    else
        -- One scan cannot show movement; say so rather than implying zero sales.
        cells.liquidity:SetText("--")
        cells.liquidity:SetTextColor(Theme.Unpack("dim"))
    end

    -- Up in green, down in red; "--" until a few days were scanned.
    local trendText, trendColor
    if not entry.kid and ns.Prices.TrendText then trendText, trendColor = ns.Prices.TrendText(entry.trend) end
    cells.trend:SetText(trendText or "--")
    cells.trend:SetTextColor(Theme.Unpack(trendColor or "dim"))

    -- "now" rather than "just now", which is wider than the column.
    local age = Util.FormatAge(entry.record.seen and (time() - entry.record.seen))
    cells.age:SetText(age == L["just now"] and L["now"] or age)
    cells.age:SetTextColor(Theme.Unpack(stale and "warn" or "dim"))
end

--------------------------------------------------------------------------------
-- Detail panel
--------------------------------------------------------------------------------

-- My price (2026-10-06): the player's own price for the item, in
-- gold, silver and copper boxes, and whether it is used instead of the
-- auction price or only as the least it can be. Saved as it is typed;
-- a price of nothing clears it, and so does Clear.

local MY_MODES = {
    { text = L["Use this price"], value = "use" },
    { text = L["Never below"], value = "floor" },
}

local MY_STATUS = {
    use = L["Used instead of the AH price"],
    floor = L["AH price, but never below"],
}

-- When Cheaper (2026-10-28): what a "Never below" price does while others
-- sell under it.
local MY_UNDER = {
    { text = L["List Anyway"], value = "list" },
    { text = L["Wait"], value = "wait" },
}

--- A hover on a frame that may already have one: ours runs after it.
local function AddHover(frame, title, lines)
    local before = frame.GetScript and frame:GetScript("OnEnter")
    local after = frame.GetScript and frame:GetScript("OnLeave")
    frame:SetScript("OnEnter", function(self, ...)
        if before then before(self, ...) end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        for _, line in ipairs(lines) do GameTooltip:AddLine(line, 0.9, 0.9, 0.9, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function(self, ...)
        if after then after(self, ...) end
        GameTooltip:Hide()
    end)
end

local HIGHEST_HOVER = { L["The most it lists for. When the auction house asks more, it lists at this price. Leave it empty for no limit."] }
local UNDER_HOVER = {
    L["What to do when others sell it for less than your price."],
    L["List Anyway: list it at your price."],
    L["Wait: keep it in your bags until the price comes back up."],
}

local function MyPriceTyped(my)
    local gold = my.gold:GetValue() or 0
    local silver = my.silver:GetValue() or 0
    local copper = my.copper:GetValue() or 0
    return gold * 10000 + silver * 100 + copper
end

local function SaveMyPrice()
    -- The item the boxes were filled for: a box left mid-edit by a click on
    -- another row saves to the item it was typed for.
    local my = widgets.detail and widgets.detail.myPrice
    local itemID = my and my.itemID
    if not itemID then return end

    ns.Prices:SetMine(itemID, MyPriceTyped(my), my.mode:GetValue() or "use", PlainName(itemID), my.suffix)
    if Refresh then Refresh() end
end

local function MyHighTyped(my)
    local gold = my.highGold:GetValue() or 0
    local silver = my.highSilver:GetValue() or 0
    local copper = my.highCopper:GetValue() or 0
    return gold * 10000 + silver * 100 + copper
end

local function SaveMyLimits(field)
    local my = widgets.detail and widgets.detail.myPrice
    local itemID = my and my.itemID
    if not itemID or not ns.Prices.SetMyHigh then return end
    if field == "high" then
        ns.Prices:SetMyHigh(itemID, MyHighTyped(my), my.suffix)
    else
        ns.Prices:SetMyWait(itemID, my.under:GetValue() == "wait", my.suffix)
    end
    if Refresh then Refresh() end
end

BuildMyPrice = function(detail, anchor)
    local my = {}
    detail.myPrice = my

    local heading = Theme.CreateLabel(detail, "tiny", "dim")
    heading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
    heading:SetText(L["My Price"])
    Theme.StyleHeading(heading, detail)
    my.heading = heading

    local parts = {}
    local last
    local function Coin(key, width, max, suffix)
        local box = Widgets.CreateNumberBox(detail, {
            width = width, min = 0, max = max,
            onChange = function() SaveMyPrice() end,
        })
        if last then
            box:SetPoint("LEFT", last, "RIGHT", 4, 0)
        else
            box:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
        end

        local mark = Theme.CreateLabel(detail, "small", "text")
        mark:SetPoint("LEFT", box, "RIGHT", 2, 0)
        mark:SetText(suffix)

        my[key] = box
        parts[#parts + 1] = box
        parts[#parts + 1] = mark
        last = mark
    end

    Coin("gold", 44, 214748, "|cffffd700g|r")
    Coin("silver", 28, 99, "|cffc7c7cfs|r")
    Coin("copper", 28, 99, "|cffeda55fc|r")

    my.mode = Widgets.CreateDropdown(detail, MY_MODES, function() SaveMyPrice() end, { width = 118 })
    my.mode:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)
    my.mode:SetPoint("TOP", my.gold, "TOP", 0, 0)
    my.mode:SetValue("use")
    parts[#parts + 1] = my.mode

    my.clear = Widgets.CreateButton(detail, L["Clear"], function()
        if not my.itemID then return end
        ns.Prices:SetMine(my.itemID, nil, nil, nil, my.suffix)
        if Refresh then Refresh() end
    end, { width = 64, height = 22, tooltip = L["Back to the auction house price"] })
    my.clear:SetPoint("TOPRIGHT", my.mode, "BOTTOMRIGHT", 0, -6)
    parts[#parts + 1] = my.clear

    -- Beside Clear, as wide as the pane leaves it.
    local status = Theme.CreateLabel(detail, "small", "muted")
    status:SetPoint("TOPLEFT", my.gold, "BOTTOMLEFT", 0, -11)
    status:SetWidth(DETAIL_WIDTH - 24 - 64 - 8)
    status:SetWordWrap(false)
    my.status = status
    parts[#parts + 1] = status
    -- The status line ("Not set, the AH price is used.") is on the price
    -- boxes' hover (2026-12-04); the drop-down shows how the price is used.
    status:Hide()
    local function ShowStatus(self)
        local text = status:GetText()
        if not text or text == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(Util.Sentences(text), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end
    for _, key in ipairs({ "gold", "silver", "copper" }) do
        local box = my[key]
        local target = box and (box.editBox or box)
        if target and target.HookScript then
            target:HookScript("OnEnter", ShowStatus)
            target:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end

    -- Highest and When Cheaper, under the status line, only with a
    -- "Never below" price.
    local limits = {}
    local highLabel = Theme.CreateLabel(detail, "small", "text")
    highLabel:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -12)
    highLabel:SetWidth(96)
    highLabel:SetText(L["Highest:"])
    limits[#limits + 1] = highLabel

    local lastHigh
    local function HighCoin(key, width, max, suffix)
        local box = Widgets.CreateNumberBox(detail, {
            width = width, min = 0, max = max,
            onChange = function() SaveMyLimits("high") end,
        })
        if lastHigh then
            box:SetPoint("LEFT", lastHigh, "RIGHT", 4, 0)
        else
            box:SetPoint("LEFT", highLabel, "RIGHT", 4, 0)
        end
        local mark = Theme.CreateLabel(detail, "small", "text")
        mark:SetPoint("LEFT", box, "RIGHT", 2, 0)
        mark:SetText(suffix)
        my[key] = box
        limits[#limits + 1] = box
        limits[#limits + 1] = mark
        lastHigh = mark
    end
    HighCoin("highGold", 44, 214748, "|cffffd700g|r")
    HighCoin("highSilver", 28, 99, "|cffc7c7cfs|r")
    HighCoin("highCopper", 28, 99, "|cffeda55fc|r")

    local underLabel = Theme.CreateLabel(detail, "small", "text")
    underLabel:SetPoint("TOPLEFT", highLabel, "BOTTOMLEFT", 0, -14)
    underLabel:SetWidth(96)
    underLabel:SetText(L["When Cheaper:"])
    limits[#limits + 1] = underLabel

    my.under = Widgets.CreateDropdown(detail, MY_UNDER, function() SaveMyLimits("under") end, { width = 118 })
    my.under:SetPoint("LEFT", underLabel, "RIGHT", 4, 0)
    my.under:SetValue("list")
    limits[#limits + 1] = my.under
    AddHover(my.under, L["When Cheaper"], UNDER_HOVER)
    for _, key in ipairs({ "highGold", "highSilver", "highCopper" }) do
        AddHover(my[key].editBox, L["Highest"], HIGHEST_HOVER)
    end

    -- What the price graph hangs from: under the status line, or under
    -- When Cheaper while the limits show.
    local foot = CreateFrame("Frame", nil, detail)
    foot:SetSize(1, 1)
    foot:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, 0)
    my.foot = foot
    my.limits = limits

    local function ShowLimits(shown)
        for _, part in ipairs(limits) do part:SetShown(shown) end
        foot:ClearAllPoints()
        if shown then
            foot:SetPoint("TOPLEFT", underLabel, "BOTTOMLEFT", 0, -8)
        else
            foot:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, 0)
        end
    end
    my.ShowLimits = ShowLimits
    ShowLimits(false)

    -- Tooltips on the boxes, so what they are for is never a guess.
    for _, box in ipairs({ my.gold, my.silver, my.copper }) do
        box.editBox:SetScript("OnEnter", function(self)
            Theme.SetBorderColor(box, "borderLit")
            GameTooltip:SetOwner(box, "ANCHOR_TOP")
            GameTooltip:SetText(L["My price"], 1, 1, 1)
            GameTooltip:AddLine(L["Your own price. Pick whether it replaces the auction house price or is the lowest it can go."], 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        box.editBox:SetScript("OnLeave", function()
            Theme.SetBorderColor(box, "border")
            GameTooltip:Hide()
        end)
    end

    function my:SetShown(shown)
        heading:SetShown(shown)
        for _, part in ipairs(parts) do part:SetShown(shown) end
        if not shown then ShowLimits(false) end
    end

    local function Focused(box)
        local edit = box.editBox
        return type(edit.HasFocus) == "function" and edit:HasFocus() == true
    end

    function my:Show(itemID, suffix)
        -- Another item: a box still being typed in saves first, to its own.
        if self.itemID ~= itemID or self.suffix ~= suffix then
            for _, box in ipairs({ self.gold, self.silver, self.copper }) do
                if Focused(box) then box.editBox:ClearFocus() end
            end
        end
        self.itemID, self.suffix = itemID, suffix

        -- A redraw while typing (the auction house redraws often) leaves
        -- the box being typed in alone. A suffix row shows only its own
        -- price; one it takes from its item is named on the status line.
        local price, mode, own = Mine(itemID, suffix)
        local fromItem = suffix ~= nil and price ~= nil and not own
        if fromItem then price, mode = nil, nil end
        local gold, silver, copper = Util.SplitMoney(price or 0)
        if not Focused(self.gold) then self.gold:SetValue(gold, true) end
        if not Focused(self.silver) then self.silver:SetValue(silver, true) end
        if not Focused(self.copper) then self.copper:SetValue(copper, true) end
        self.mode:SetValue(mode or self.mode:GetValue() or "use")
        self.clear:SetEnabledState(price ~= nil)

        local limited = price ~= nil and mode == "floor" and ns.Prices.GetMyLimits ~= nil
        local high, wait
        if limited then high, wait = ns.Prices:GetMyLimits(itemID, suffix) end
        ShowLimits(limited)
        if limited then
            local hg, hs, hc = Util.SplitMoney(high or 0)
            if not Focused(self.highGold) then self.highGold:SetValue(hg, true) end
            if not Focused(self.highSilver) then self.highSilver:SetValue(hs, true) end
            if not Focused(self.highCopper) then self.highCopper:SetValue(hc, true) end
            self.under:SetValue(wait and "wait" or "list")
        end

        if price then
            status:SetText(MY_STATUS[mode])
            if high then
                status:SetText(L.Format("AH price, but never below. Never above %s.",
                    Util.FormatMoney(high, { noColor = true })))
            end
            status:SetTextColor(Theme.Unpack("warn"))
        elseif fromItem then
            status:SetText(L["Not set, the item's price is used"])
            status:SetTextColor(Theme.Unpack("dim"))
        else
            status:SetText(L["Not set, the AH price is used"])
            status:SetTextColor(Theme.Unpack("dim"))
        end
    end
end

local function BuildDetail(parent)
    local detail = Theme.CreatePanel(parent, "window")
    detail:SetWidth(DETAIL_WIDTH)

    Theme.AccentStripe(detail, 2, 0.6)

    -- The item's icon beside its name, as on the other detail panes.
    local icon = Theme.CreateItemIcon(detail, 30)
    icon:SetPoint("TOPLEFT", 12, -12)
    detail.icon = icon
    if Widgets.ItemHotspot then Widgets.ItemHotspot(icon) end

    -- The same star as the rows', at the pane's top right.
    detail.star = CreateStar(detail, 18, function() return state.selected and state.selected.itemID end)
    detail.star:SetPoint("TOPRIGHT", -8, -10)

    local title = Theme.CreateLabel(detail, "large", "accent")
    title:SetPoint("TOPLEFT", 50, -12)
    title:SetPoint("TOPRIGHT", detail.star, "TOPLEFT", -6, -2)
    title:SetWordWrap(true)
    detail.title = title

    -- Rows start under the icon or the title, whichever is lower, back at
    -- the pane's left edge.
    local titleBlock = CreateFrame("Frame", nil, detail)
    titleBlock:SetPoint("TOPLEFT", 12, -12)
    titleBlock:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    titleBlock:SetHeight(30)
    detail.titleBlock = titleBlock

    local rowsAnchor = titleBlock

    detail.values = {}
    detail.rowOrder = {}

    local function AddRow(key, labelText)
        local label = Theme.CreateLabel(detail, "small", "accent")
        label:SetPoint("TOPLEFT", rowsAnchor, "BOTTOMLEFT", 0, -ROW_GAP)
        detail.rowOrder[#detail.rowOrder + 1] = key

        local value = Theme.CreateLabel(detail, "small", "text", "RIGHT")
        value:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, 0)
        value:SetPoint("TOP", label, "TOP", 0, 0)

        label:SetText(labelText)

        detail.values[key] = value
        detail.labels = detail.labels or {}
        detail.labels[key] = label
        rowsAnchor = label
        return value
    end

    -- Market Value leads, big under the item's name (2026-12-04), with
    -- "Market Value" small after it. The rows start under it.
    AddRow("market", L["Market Value"])
    rowsAnchor = titleBlock
    do
        local value, label = detail.values.market, detail.labels.market
        pcall(value.SetFont, value, Theme.Font(), Theme.sizes.title or 16, "")
        value:ClearAllPoints()
        value:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        label:ClearAllPoints()
        label:SetPoint("BOTTOMLEFT", value, "BOTTOMRIGHT", 10, 1)
        label:SetTextColor(Theme.Unpack("muted"))
    end
    AddRow("min", L["Cheapest Listing:"])
    AddRow("rival", L["Cheapest Rival:"])
    AddRow("own", L["Your Listing:"])
    AddRow("quantity", L["Listed Quantity:"])
    AddRow("scans", L["Times Scanned:"])
    AddRow("confidence", L["Confidence:"])
    AddRow("liquidity", L["Stock Movement:"])
    AddRow("bags", L["In Your Bags:"])
    AddRow("suffixes", L["Random Suffixes:"])

    -- With a suffix row picked, Stock Movement's hover says it is the
    -- whole item's (2026-12-04).
    local liquidityHover = CreateFrame("Frame", nil, detail)
    liquidityHover:SetPoint("TOPLEFT", detail.labels.liquidity, "TOPLEFT", 0, 2)
    liquidityHover:SetPoint("BOTTOMRIGHT", detail.values.liquidity, "BOTTOMRIGHT", 0, -2)
    liquidityHover:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    liquidityHover:EnableMouse(true)
    liquidityHover:SetScript("OnEnter", function(self)
        if not detail.suffixPicked then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Stock movement is for every suffix together."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    liquidityHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Each suffix's own price ("of the Monkey"), listed on hover.
    local suffixHover = CreateFrame("Frame", nil, detail)
    suffixHover:SetPoint("TOPLEFT", detail.labels.suffixes, "TOPLEFT", 0, 2)
    suffixHover:SetPoint("BOTTOMRIGHT", detail.values.suffixes, "BOTTOMRIGHT", 0, -2)
    suffixHover:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
    suffixHover:EnableMouse(true)
    suffixHover:SetScript("OnEnter", function(self)
        local rows = detail.suffixRows
        if not rows or #rows == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Price for each suffix"])
        for _, row in ipairs(rows) do
            GameTooltip:AddDoubleLine(row.name or L.Format("Suffix %d", row.suffix),
                Util.FormatMoney(row.market), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    suffixHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.suffixHover = suffixHover

    -- The rows folded away (FOLDED_ROWS), on the Market value row's hover.
    local marketHover = CreateFrame("Frame", nil, detail)
    marketHover:SetPoint("TOPLEFT", detail.values.market, "TOPLEFT", 0, 2)
    marketHover:SetPoint("BOTTOMRIGHT", detail.labels.market, "BOTTOMRIGHT", 0, -2)
    marketHover:EnableMouse(true)
    marketHover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddDoubleLine(detail.labels.market:GetText(), detail.values.market:GetText(),
            1, 1, 1, 1, 1, 1)
        for _, key in ipairs(detail.rowOrder) do
            if FOLDED_ROWS[key] or (detail.squeezed and detail.squeezed[key]) then
                GameTooltip:AddDoubleLine(detail.labels[key]:GetText(), detail.values[key]:GetText(),
                    0.7, 0.7, 0.7, 1, 1, 1)
            end
        end
        GameTooltip:Show()
    end)
    marketHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.marketHover = marketHover

    BuildMyPrice(detail, rowsAnchor)

    -- The price graph: the cheapest price hour by hour, 24 hours or 7 days,
    -- and when in the day it is cheapest and dearest. It runs down to the
    -- buttons, so it gets whatever room the rows above leave.
    if ns.PriceGraph then
        local graph = ns.PriceGraph.Create(detail, { heading = L["Price History"] })
        graph:SetPoint("TOPLEFT", detail.myPrice.foot, "BOTTOMLEFT", 0, -12)
        graph:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -12, 14 + 24 + 8)
        detail.graph = graph
    end

    -- Actions
    detail.deepScan = Widgets.CreateButton(detail, L["Deep Scan"], function()
        if not state.selected then return end

        local itemID = state.selected.itemID
        ns.Print(L.Format("scanning %s", Util.GetItemLabel(itemID)))

        ns.Scanner:ScanItem(itemID, function()
            UI:RefreshActiveTab()
        end)
    end, { width = 110, height = 24, primary = true,
           tooltip = L["Looks up every listing of this item."] })
    detail.deepScan:SetPoint("BOTTOMLEFT", 12, 14)

    detail.searchAH = Widgets.CreateButton(detail, L["Search AH"], function()
        if not state.selected then return end
        UI:SearchAuctionHouse(state.selected.itemID)
    end, { width = 110, height = 24, tooltip = L["Search the auction house for this item"] })
    detail.searchAH:SetPoint("LEFT", detail.deepScan, "RIGHT", 8, 0)

    local empty = Theme.CreateLabel(detail, "small", "dim", "CENTER")
    empty:SetPoint("CENTER")
    empty:SetWidth(240)
    empty:SetWordWrap(true)
    empty:SetText(L["Pick an item to see its price history."])
    detail.empty = empty

    return detail
end

--- Lay the rows that show one under another, then My price under them,
--- so the price graph below gets the room the hidden ones leave.
local function LayoutRows(detail)
    local previous = detail.titleBlock
    for _, key in ipairs(detail.rowOrder or {}) do
        local label = detail.labels[key]
        if key ~= "market" and label:IsShown() then
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -ROW_GAP)
            previous = label
        end
    end
    local heading = detail.myPrice and detail.myPrice.heading
    if heading then
        heading:ClearAllPoints()
        heading:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -14)
    end
end

--- Which rows to fold so the plot gets GRAPH_MIN, given its height now, the
--- rows shown and how much room each frees. Least needed first.
local function Squeeze(plotHeight, shown, step)
    local fold = {}
    plotHeight = tonumber(plotHeight) or 0
    for _, key in ipairs(SQUEEZE_ORDER) do
        if plotHeight >= GRAPH_MIN then break end
        if shown[key] then
            fold[#fold + 1] = key
            plotHeight = plotHeight + step
        end
    end
    return fold, plotHeight
end

--- Fold rows while the price graph is squeezed. Only once the pane has a
--- size: before that every plot measures nothing.
local function FitGraph(detail)
    detail.squeezed = {}
    local graph = rawget(detail, "graph")
    if type(graph) ~= "table" or type(graph.plot) ~= "table" then return end
    local paneHeight = tonumber(detail:GetHeight()) or 0
    local plotHeight = tonumber(graph.plot:GetHeight())
    if paneHeight < 1 or not plotHeight then return end

    local shown = {}
    for _, key in ipairs(SQUEEZE_ORDER) do shown[key] = detail.labels[key]:IsShown() end
    local rowHeight = tonumber(detail.labels.market:GetHeight()) or 0
    if rowHeight < 1 then rowHeight = 12 end
    local fold = Squeeze(plotHeight, shown, rowHeight + ROW_GAP)
    if #fold == 0 then return end
    for _, key in ipairs(fold) do
        detail.squeezed[key] = true
        detail.labels[key]:Hide()
        detail.values[key]:Hide()
    end
    LayoutRows(detail)
end

local function UpdateDetail(entry)
    local detail = widgets.detail
    local shown = entry ~= nil

    detail.empty:SetShown(not shown)
    detail.title:SetShown(shown)
    detail.icon:SetShown(shown)
    local graph = rawget(detail, "graph")
    if type(graph) == "table" then graph:SetShown(shown) end
    detail.deepScan:SetShown(shown)
    detail.searchAH:SetShown(shown)
    detail.star:SetShown(shown)

    for key, value in pairs(detail.values) do
        value:SetShown(shown and not FOLDED_ROWS[key])
    end

    -- The labels go with their values: left up with nothing selected, they
    -- stood around the "Select an item" line saying nothing.
    for key, label in pairs(detail.labels or {}) do
        label:SetShown(shown and not FOLDED_ROWS[key])
    end
    if detail.marketHover then detail.marketHover:SetShown(shown) end
    detail.myPrice:SetShown(shown)
    if not shown then detail.suffixRows = nil end

    if not shown then
        if detail.suffixHover then detail.suffixHover:Hide() end
        return
    end

    local record = ns.Prices:Get(entry.itemID) or entry.record
    local itemLabel = Util.GetItemLabel(entry.itemID)
    local title = itemLabel

    -- A suffix row picked: its own prices, under its own name.
    if entry.kid then
        local item = record
        record = {}
        for key, value in pairs(entry.record) do record[key] = value end
        record.scans = item.scans
        local color = type(itemLabel) == "string" and itemLabel:match("^|c%x%x%x%x%x%x%x%x") or ""
        local name = entry.fullName or ((PlainName(entry.itemID) or "") .. " " .. entry.name)
        title = color .. name .. (color ~= "" and "|r" or "")
    end

    detail.title:SetText(title)
    Theme.SetItemIcon(detail.icon, entry.itemID)
    detail.star:SetItem(entry.itemID)
    detail.myPrice:Show(entry.itemID, entry.kid and entry.suffix or nil)

    -- A name that wraps to two lines pushes the rows down with it.
    local titleHeight = detail.title.GetStringHeight and detail.title:GetStringHeight() or 0
    -- Room for the Market Value line under it.
    detail.titleBlock:SetHeight(math.max(30, (tonumber(titleHeight) or 0) + 26))

    detail.values.market:SetText(Util.FormatMoney(record.market))
    -- Worded like the Cheapest rival line when there is nothing listed.
    if record.min then
        detail.values.min:SetText(Util.FormatMoney(record.min))
        detail.values.min:SetTextColor(Theme.Unpack("text"))
    else
        detail.values.min:SetText(L["none listed"])
        detail.values.min:SetTextColor(Theme.Unpack("dim"))
    end

    if record.rivalMin then
        detail.values.rival:SetText(Util.FormatMoney(record.rivalMin))
        detail.values.rival:SetTextColor(Theme.Unpack("text"))
    else
        detail.values.rival:SetText(L["none listed"])
        detail.values.rival:SetTextColor(Theme.Unpack("dim"))
    end

    if record.ownMin then
        detail.values.own:SetText(Util.FormatMoney(record.ownMin))
        detail.values.own:SetTextColor(Theme.Unpack(
            ns.Prices:HoldsLowest(entry.itemID) and "profit" or "loss"))
    else
        detail.values.own:SetText(L["none"])
        detail.values.own:SetTextColor(Theme.Unpack("dim"))
    end

    detail.values.quantity:SetText(Util.Comma(record.quantity or 0))
    detail.values.scans:SetText(tostring(record.scans or 0))

    local confidence, reason = ns.Prices:GetConfidence(entry.itemID)
    -- No reason means nothing is holding the number down, so nothing is named.
    detail.values.confidence:SetText(("%d%%%s"):format(math.floor(confidence * 100),
        reason and ("  (" .. reason .. ")") or ""))
    detail.values.confidence:SetTextColor(Theme.Unpack(confidence > 0.6 and "profit" or "warn"))

    local liquidity = ns.Prices:GetSalesPerDay(entry.itemID)
    if liquidity then
        detail.values.liquidity:SetText(L.Format("%d%% a day", math.floor(liquidity * 100)))
        detail.values.liquidity:SetTextColor(Theme.Unpack("text"))
    else
        detail.values.liquidity:SetText(L["not enough history"])
        detail.values.liquidity:SetTextColor(Theme.Unpack("dim"))
    end

    -- How many you carry and what they are worth, as the Enchanting tab's
    -- materials list said.
    local have = ns.Inventory and ns.Inventory.GetBagCount and ns.Inventory:GetBagCount(entry.itemID) or 0
    if have > 0 and record.market then
        detail.values.bags:SetText(L.Format("%d, worth %s", have,
            Util.FormatMoney(record.market * have, { short = true })))
        detail.values.bags:SetTextColor(Theme.Unpack("text"))
    elseif have > 0 then
        detail.values.bags:SetText(tostring(have))
        detail.values.bags:SetTextColor(Theme.Unpack("text"))
    else
        detail.values.bags:SetText(L["none"])
        detail.values.bags:SetTextColor(Theme.Unpack("dim"))
    end

    -- Random suffixes: how many have a price of their own, and the spread.
    local suffixRows = ns.Prices.SuffixRows and ns.Prices:SuffixRows(entry.itemID) or {}
    detail.suffixRows = suffixRows
    if #suffixRows > 0 then
        local high, low = suffixRows[1].market, suffixRows[#suffixRows].market
        if #suffixRows == 1 then
            detail.values.suffixes:SetText(L.Format("1, %s", Util.FormatMoney(high, { short = true })))
        else
            detail.values.suffixes:SetText(L.Format("%d, %s to %s", #suffixRows,
                Util.FormatMoney(low, { short = true }), Util.FormatMoney(high, { short = true })))
        end
        detail.values.suffixes:SetTextColor(Theme.Unpack("text"))
    else
        detail.values.suffixes:SetText(L["none"])
        detail.values.suffixes:SetTextColor(Theme.Unpack("dim"))
    end

    -- Most items have no random suffix, and a row saying "none" took room
    -- the price graph needs.
    local hasSuffixes = #suffixRows > 0
    detail.labels.suffixes:SetShown(hasSuffixes)
    detail.values.suffixes:SetShown(hasSuffixes)
    if detail.suffixHover then detail.suffixHover:SetShown(hasSuffixes) end
    -- Your listing is read by item, so a suffix row leaves it out.
    detail.labels.own:SetShown(not entry.kid)
    detail.values.own:SetShown(not entry.kid)
    detail.suffixPicked = entry.kid == true
    LayoutRows(detail)
    FitGraph(detail)

    detail.deepScan:SetEnabledState(ns.Scanner.isAuctionHouseOpen)
    detail.deepScan.tooltipText = ns.Scanner.isAuctionHouseOpen
        and L["Looks up every listing of this item."]
        or L["The auction house must be open"]

    if type(graph) == "table" then graph:SetItem(ns.PricesUI.Subject(entry)) end
end

--- The list a search would show, for the tests.
function UI._PricesList(search, favouritesOnly, mineOnly)
    state.search = search or ""
    state.favouritesOnly = favouritesOnly and true or false
    state.mineOnly = mineOnly and true or false
    return BuildList()
end

--------------------------------------------------------------------------------
-- Refresh
--------------------------------------------------------------------------------

function Refresh()
    if not widgets.list then return end

    StopBuilding()
    local spread = spreadNext
    spreadNext = false
    local data = BuildList(spread)
    if not data then return end
    widgets.list:SetData(data)

    widgets.emptyLabel:SetShown(#data == 0)
    local starred = ns.Prices.GetFavourites and Util.Count(ns.Prices:GetFavourites()) or 0

    if #data == 0 then
        if state.favouritesOnly and starred == 0 then
            widgets.emptyLabel:SetText(L["No favourites yet. Click the star beside an item to keep it here."])
        elseif state.mineOnly and not next(ns.Prices.GetAllMine and ns.Prices:GetAllMine() or {}) then
            widgets.emptyLabel:SetText(L["No prices of your own yet. Pick an item and type one under My price."])
        else
            widgets.emptyLabel:SetText(ns.Prices:Count() == 0
                and L["No auction data yet. Open the auction house and press Scan."]
                or L["Nothing matches these filters."])
        end
    end

    -- Suffix rows are not counted as items of their own.
    -- The kept rows are items alone.
    local items = #data
    if data ~= keptRows.rows then
        for _, entry in ipairs(data) do
            if entry.kid then items = items - 1 end
        end
    end
    local starredText = starred > 0 and L.Format(", %d starred", starred) or ""
    widgets.countLabel:SetText(items == 1
        and L.Format("%s item priced%s", Util.Comma(items), starredText)
        or L.Format("%s items priced%s", Util.Comma(items), starredText))

    UpdateDetail(state.selected)
end

--------------------------------------------------------------------------------
-- Names that arrive late
--------------------------------------------------------------------------------

-- A player's report (2026-11-19): moving between tabs, mostly during a scan,
-- the rows read "item 1234" until something redrew them. A scan pulls in
-- thousands of items and the game drops older ones from its cache, so a row
-- can be drawn before its name is back. When the game sends the name of an
-- item a row on screen is waiting for, the rows on screen are drawn again
-- (a few dozen, not the whole list), a burst of names in one pass.
local namesQueued = false

local function ListShown()
    local list = widgets.list
    return list ~= nil and (not list.IsVisible or list:IsVisible())
end

local function WaitingOnScreen(itemID)
    local rows = widgets.list and widgets.list.rows
    if type(rows) ~= "table" then return false end
    for index = 1, #rows do
        local row = rows[index]
        if row and row.waitsFor and row.data and (not row.IsShown or row:IsShown())
            and (itemID == nil or row.waitsFor == itemID) then
            return true
        end
    end
    return false
end

local function DrawArrivedNames()
    namesQueued = false
    if not ListShown() then return end
    widgets.list:Refresh()
    local picked = state.selected
    if picked and widgets.detail and widgets.detail.title then
        local title = widgets.detail.title.GetText and widgets.detail.title:GetText()
        if title == L.Format("item %d", picked.itemID) then UpdateDetail(picked) end
    end
end

--- The game sent an item's name (GET_ITEM_INFO_RECEIVED).
function UI._PricesNameArrived(itemID, success)
    if success == false or namesQueued or not ListShown() then return end
    local picked = state.selected
    local forDetail = picked and itemID and picked.itemID == itemID
    if not forDetail and not WaitingOnScreen(itemID) then return end
    namesQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.2, DrawArrivedNames)
    else
        DrawArrivedNames()
    end
end

--- For the tests: the tab's widgets and state.
function UI._PricesWidgets() return widgets, state, UpdateRow end

--- The hover on a row: the item's own card. A suffix row shows that suffix
--- (its link when its bonus is known, else its full name on top); the
--- item's own row stays the plain item.
function UI._PricesRowTooltip(row, entry)
    if not (entry and entry.itemID) then return end
    local link, name = nil, entry.label
    if entry.kid then
        local suffixLink = ns.Prices and ns.Prices.SuffixLink
        if suffixLink then
            local ok, found = pcall(suffixLink, entry.itemID, entry.suffix)
            link = ok and found or nil
        end
        name = entry.fullName
    end
    Widgets.ShowItemTooltip(row, "ANCHOR_RIGHT", entry.itemID, name, link)
    GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

local function BuildDetails(container)
    -- Before any row or heading is laid out: they read these widths.
    if Widgets.FitColumns then Widgets.FitColumns(COLUMNS) end

    local toolbar = CreateFrame("Frame", nil, container)
    toolbar:SetPoint("TOPLEFT", 8, -8)
    toolbar:SetPoint("TOPRIGHT", -8, -8)
    toolbar:SetHeight(24)

    -- A new search, filter or sort is a different list, so it starts at the
    -- top. The list keeps its place on the redraws that bag and auction
    -- events cause, which left a new search showing its results part way
    -- down, with the best of them above the view.
    local function ShowFromTop()
        Refresh()
        if widgets.list then widgets.list:ScrollToTop() end
    end

    -- The trend's period (2026-10-14), shared with the tooltip line.
    local trendPeriod = Widgets.CreateDropdown(toolbar, {
        { text = L["Trend: 7 days"], value = 7 },
        { text = L["Trend: 14 days"], value = 14 },
    }, function(value)
        ns.Config:Set("priceTrendDays", value == 14 and 14 or 7)
        Refresh()
    end, { width = 120 })
    trendPeriod:SetPoint("LEFT", 0, 0)
    trendPeriod:SetValue(ns.Prices.TrendDays and ns.Prices:TrendDays() or 7)
    widgets.trendPeriod = trendPeriod

    local search = Widgets.CreateSearchBox(toolbar, L["Search items"], function(text)
        state.search = text or ""
        ShowFromTop()
    end)
    search:SetPoint("LEFT", trendPeriod, "RIGHT", 8, 0)
    search:SetWidth(Widgets.SEARCH_WIDTH)

    local reagentsOnly = Widgets.CreateSwitch(toolbar, L["Only What I Craft With:"], function(checked)
        state.reagentsOnly = checked
        ShowFromTop()
    end, false)
    reagentsOnly:SetPoint("LEFT", search, "RIGHT", 12, 0)

    -- Only the starred items (2026-10-06). Remembered, so the tab
    -- opens on the watch list for whoever keeps one.
    state.favouritesOnly = ns.Config:Get("pricesFavouritesOnly") == true
    local favouritesOnly = Widgets.CreateSwitch(toolbar, L["Favourites Only:"], function(checked)
        state.favouritesOnly = checked
        ns.Config:Set("pricesFavouritesOnly", checked)
        ShowFromTop()
    end, state.favouritesOnly)
    favouritesOnly:SetPoint("LEFT", reagentsOnly, "RIGHT", 12, 0)

    -- Only the items given their own price (2026-10-06).
    local mineOnly = Widgets.CreateSwitch(toolbar, L["My Prices Only:"], function(checked)
        state.mineOnly = checked
        ShowFromTop()
    end, false)
    mineOnly:SetPoint("LEFT", favouritesOnly, "RIGHT", 12, 0)

    -- Every enchanting material, scanned or not: the Enchanting tab's
    -- materials list, which moved here (2026-10-07).
    local enchantingOnly = Widgets.CreateSwitch(toolbar, L["Enchanting Materials:"], function(checked)
        state.enchantingOnly = checked
        ShowFromTop()
    end, false)
    enchantingOnly:SetPoint("LEFT", mineOnly, "RIGHT", 12, 0)

    -- No sort menu: the headings sort (2026-10-06). The list opens
    -- by market value.

    -- Column headings
    local headings = CreateFrame("Frame", nil, container)
    headings:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -8)
    headings:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", -DETAIL_WIDTH - 8, -8)
    headings:SetHeight(16)

    local nameHeading = Theme.CreateLabel(headings, "tiny", "muted")
    nameHeading:SetPoint("LEFT", 46, 0)
    nameHeading:SetText(Titled(L["ITEM"]))

    local sortLabels, cells = { name = nameHeading }, {}
    for _, column in ipairs(COLUMNS) do
        local heading = Theme.CreateLabel(headings, "tiny", "muted", column.justify or "RIGHT")
        heading:SetText(Titled(column.label))
        sortLabels[column.key] = heading
        cells[column.key] = heading
    end
    ns.Columns:Place("prices", COLUMNS, cells)

    -- Click a heading to sort by it. Unknown ages sort as unknown, not as
    -- the oldest.
    local function Field(key) return function(row) return row[key] end end
    widgets.sorter = Widgets.SortableHeadings and Widgets.SortableHeadings(sortLabels, {
        name = Field("name"), market = Field("market"), min = Field("min"),
        quantity = Field("quantity"), liquidity = Field("liquidity"), trend = Field("trend"),
        age = function(row) return row.record.seen and -row.record.seen end,
    }, function() ShowFromTop() end)
    if widgets.sorter then widgets.sorter:SetText({ "name" }) end

    -- Right-click the headings to choose the columns.
    ns.Columns:Attach(headings, "prices", widgets.sorter)
    ns.Columns:OnChange("prices", function()
        ns.Columns:Place("prices", COLUMNS, cells)
        if widgets.sorter then widgets.sorter:Sync() end
        if widgets.list then widgets.list:Refresh() end
    end)

    local divider = Theme.CreateDivider(container, "borderLit")
    divider:SetPoint("TOPLEFT", headings, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", headings, "BOTTOMRIGHT", 0, -2)

    local list = Widgets.CreateScrollList(container, {
        -- The headings move in with the rows when the scrollbar takes its room.
        onScrollbarShown = function(shown)
            headings:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", -DETAIL_WIDTH - 8 - (shown and 10 or 0), -8)
        end,
        rowHeight = ROW_HEIGHT,
        createRow = CreateRow,
        updateRow = UpdateRow,
        onEnter = function(row, entry) UI._PricesRowTooltip(row, entry) end,
        onLeave = function() GameTooltip:Hide() end,
        -- The row the detail pane is showing stays lit.
        isSelected = function(entry)
            return SameEntry(entry, state.selected)
        end,

        onClick = function(entry)
            state.selected = entry
            UpdateDetail(entry)
        end,
    })
    list:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -DETAIL_WIDTH - 16, 24)
    if ns.GlassLook and ns.GlassLook.Bands then ns.GlassLook.Bands(toolbar, headings, list, divider, true) end
    widgets.list = list

    local emptyLabel = Theme.CreateLabel(container, "small", "dim", "CENTER")
    emptyLabel:SetPoint("CENTER", list, "CENTER")
    emptyLabel:SetWidth(320)
    emptyLabel:SetWordWrap(true)
    widgets.emptyLabel = emptyLabel
    if Widgets.DressEmpty then Widgets.DressEmpty(emptyLabel) end

    local countLabel = Theme.CreateLabel(container, "tiny", "dim")
    countLabel:SetPoint("BOTTOMLEFT", 8, 8)
    widgets.countLabel = countLabel

    local detail = BuildDetail(container)
    detail:SetPoint("TOPRIGHT", container, "TOPRIGHT", -8, -40)
    detail:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -8, 8)
    widgets.detail = detail
    -- A pane resized (the window dragged taller or shorter) fits again.
    detail:SetScript("OnSizeChanged", function()
        if detail.fitSoon then return end
        detail.fitSoon = true
        C_Timer.After(0, function()
            detail.fitSoon = nil
            if state.selected then UpdateDetail(state.selected) end
        end)
    end)

    UpdateDetail(nil)

    if ns.RegisterEvent then
        ns.RegisterEvent(widgets, "GET_ITEM_INFO_RECEIVED", function(_, _, itemID, success)
            UI._PricesNameArrived(itemID, success)
        end)
    end
end

--------------------------------------------------------------------------------
-- Details and Stats (the owner, 2026-10-29): the Stats tab's charts moved
-- in here behind the house's small view tabs, one tab fewer on the strip.
-- UI/Tab_Stats.lua hands over its view as ns.StatsUI.view.
--------------------------------------------------------------------------------

local PricesUI = {}
ns.PricesUI = PricesUI
PricesUI.Squeeze = Squeeze
PricesUI.view = "details"

local VIEW_TOP = 32

--- The Stats view, when UI/Tab_Stats.lua is loaded.
local function StatsView()
    return ns.StatsUI and ns.StatsUI.view
end

local function SelectedItem()
    return state.selected and state.selected.itemID
end

--- What a row stands for: its item, and its random suffix when it is a
--- suffix row, so the graph and Stats show that suffix (a player's report,
--- 2026-11-21: they showed the plain item).
function PricesUI.Subject(entry)
    if type(entry) ~= "table" then return nil end
    return entry.itemID, entry.kid and tonumber(entry.suffix) or nil
end

--- Make what the Stats view holds, the first time it shows: its charts are
--- most of what the tab builds, and Details never needs them.
local function FillStats()
    local stats = StatsView()
    if not widgets.statsView or widgets.statsFilled or not stats then return end
    widgets.statsFilled = true
    stats.build(widgets.statsView)
end

--- Show Details or Stats. Stats opens on the item Details had picked.
function PricesUI:ShowView(key, itemID)
    if key ~= "stats" or not StatsView() then key = "details" end
    self.view = key
    if widgets.viewTabs then widgets.viewTabs:Select(key, true) end
    if widgets.detailsView then widgets.detailsView:SetShown(key == "details") end
    if widgets.statsView then widgets.statsView:SetShown(key == "stats") end
    if key == "stats" then
        FillStats()
        local stats = StatsView()
        if stats.onShow then stats.onShow() end
        if ns.StatsUI.Pick then
            if itemID then
                ns.StatsUI:Pick(itemID)
            else
                ns.StatsUI:Pick(PricesUI.Subject(state.selected))
            end
        end
        if stats.refresh then stats.refresh() end
    else
        Refresh()
    end
end

--- Open the window on the Prices tab's Details, with `itemID` picked: the
--- auction house Sell list's Price History button (2026-11-26, the owner
--- said build it from a mockup). Its row is scrolled into sight when the
--- list shows it; the filters are left as the player set them, and the
--- details still show the item when they hide its row.
---
--- `link` is the copy picked on the Sell list. When it has a random suffix
--- its own row is opened and picked, so the details show "of the Monkey"
--- and that suffix's prices, not the plain item (a player's report,
--- 2026-11-27: it showed the plain item). A suffix with no price of its
--- own still shows under its own name.
function PricesUI:ShowItem(itemID, link)
    if type(itemID) ~= "number" then return end
    local suffix = link ~= nil and Util.LinkSuffix and tonumber((Util.LinkSuffix(link))) or nil
    if suffix == 0 then suffix = nil end
    if suffix then state.open[itemID] = true end
    UI:Show()
    UI:SelectTab("prices")
    self:ShowView("details")
    local list = widgets.list
    if not list then return end
    local found, plain
    for index, entry in ipairs(list:GetData() or {}) do
        if entry.itemID == itemID then
            if entry.kid then
                if suffix and tonumber(entry.suffix) == suffix then found = index break end
            elseif not plain then
                plain = index
                if not suffix then break end
            end
        end
    end
    found = found or (not suffix and plain) or nil
    if found then
        state.selected = list:GetData()[found]
        list.offset = math.max(0, found - 1)
    else
        local record = ns.Prices:Get(itemID) or {}
        state.selected = { itemID = itemID, record = record }
        if suffix then
            local own
            for _, row in ipairs(ns.Prices.SuffixRows and ns.Prices:SuffixRows(itemID) or {}) do
                if tonumber(row.suffix) == suffix then own = row break end
            end
            local name = own and own.name
                or (ns.Prices.SuffixName and ns.Prices.SuffixName(itemID, suffix))
                or (type(link) == "string" and link:match("|h%[(.-)%]|h"))
            own = own or {}
            state.selected = {
                kid = true, itemID = itemID, suffix = suffix, fullName = name, name = name or "",
                record = { market = own.market, min = own.min, rivalMin = own.rival,
                           quantity = own.quantity, seen = own.seen },
                market = own.market or 0, min = own.min or 0, quantity = own.quantity or 0,
            }
        end
        if plain then list.offset = math.max(0, plain - 1) end
    end
    list:Refresh()
    UpdateDetail(state.selected)
end

--- True while the Stats view is the one showing.
function PricesUI:ShowingStats()
    return UI.activeTab == "prices" and self.view == "stats"
end

local function Build(container)
    local stats = StatsView()
    local tabs = { { key = "details", text = L["Details"] } }
    if stats then tabs[#tabs + 1] = { key = "stats", text = L["Stats"] } end
    local viewTabs = Widgets.CreateViewTabs(container, tabs, function(key)
        PricesUI:ShowView(key)
    end)
    viewTabs:SetPoint("TOPLEFT", container, "TOPLEFT", 8, -6)
    viewTabs:SetPoint("RIGHT", container, "RIGHT", -8, 0)
    widgets.viewTabs = viewTabs

    local detailsView = CreateFrame("Frame", nil, container)
    detailsView:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -VIEW_TOP)
    detailsView:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
    widgets.detailsView = detailsView
    BuildDetails(detailsView)

    if stats then
        local statsView = CreateFrame("Frame", nil, container)
        statsView:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -VIEW_TOP)
        statsView:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
        statsView:SetShown(PricesUI.view == "stats")
        widgets.statsView = statsView
        if PricesUI.view == "stats" then FillStats() end
    end

    viewTabs:Select(PricesUI.view, true)
    detailsView:SetShown(PricesUI.view ~= "stats")
end

local function RefreshShown()
    if PricesUI.view == "stats" and StatsView() then
        StatsView().refresh()
    else
        Refresh()
    end
end

StillShowing = function()
    if UI.activeTab ~= "prices" or PricesUI.view == "stats" then return false end
    return not (UI.window and UI.window.IsShown) or UI.window:IsShown() == true
end

--- The tab was picked (UI:SelectTab): a list that must be built whole again
--- builds a few rows a frame.
local function RefreshPicked()
    spreadNext = true
    local ok, err = pcall(RefreshShown)
    spreadNext = false
    if not ok then error(err, 0) end
end

--- Pick the tab, and whether a build is under way (for the tests).
function UI._PricesPicked() RefreshPicked() end
function UI._PricesBuilding() return building ~= nil end

UI:RegisterTab({
    key = "prices",
    text = L["Prices"],
    order = 8,
    build = Build,
    refresh = RefreshShown,
    refreshPicked = RefreshPicked,
    onShow = function()
        if PricesUI.view == "stats" and StatsView() and StatsView().onShow then StatsView().onShow() end
    end,
})
