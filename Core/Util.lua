-- Blackthornes Tradeskills -- Core/Util.lua
-- Money formatting, table helpers, and a frame-budgeted worker used to grind
-- through thousands of recipes or auction rows without stuttering the client.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local Util = {}
ns.Util = Util

local COPPER_PER_SILVER = 100
local COPPER_PER_GOLD   = 100 * 100

--------------------------------------------------------------------------------
-- Money
--------------------------------------------------------------------------------

local GOLD_SUFFIX   = "|cffffd700g|r"
local SILVER_SUFFIX = "|cffc7c7cfs|r"
local COPPER_SUFFIX = "|cffeda55fc|r"

--- Format a copper amount as gold/silver/copper.
-- @param copper  amount in copper; nil renders as a muted dash
-- Every coin below the largest shows, zero-padded: "1g 05s 00c", "8s 00c".
-- @param opts    { short = true } drops trailing silver/copper once gold is large,
--                { noColor = true } strips the colour escapes,
--                { parts = 1 or 2 } at most that many coins, counted from the
--                largest, rounded to the last one shown ("12g 35s" for
--                12g 34s 56c): for a narrow cell, see Theme.SetMoneyText,
--                { tint = "ffRRGGBB" } colours the numbers and the minus sign,
--                leaving the coin letters their own colours (Util.ProfitMoney)
function Util.FormatMoney(copper, opts)
    if copper == nil then
        return "|c" .. ns.COLORS.muted .. "--|r"
    end

    opts = opts or {}

    local amount = math.floor(math.abs(copper) + 0.5)

    if opts.parts then
        -- The smallest coin shown, from the largest the amount has.
        local largest = amount >= COPPER_PER_GOLD and 3 or amount >= COPPER_PER_SILVER and 2 or 1
        local smallest = largest - opts.parts + 1
        local unit = smallest >= 3 and COPPER_PER_GOLD or smallest == 2 and COPPER_PER_SILVER or 1
        amount = math.floor(amount / unit + 0.5) * unit
    end

    -- Signed after rounding: a loss of a fraction of a copper rounds to
    -- nothing, and "-0c" in red read as a loss that was not there.
    local negative = copper < 0 and amount > 0

    local gold   = math.floor(amount / COPPER_PER_GOLD)
    local silver = math.floor((amount % COPPER_PER_GOLD) / COPPER_PER_SILVER)
    local copperPart = amount % COPPER_PER_SILVER

    local g, s, c = GOLD_SUFFIX, SILVER_SUFFIX, COPPER_SUFFIX
    if opts.noColor then
        g, s, c = "g", "s", "c"
    else
        -- In the glass look the coins are pictures (UI/GlassLook.lua).
        local glass = ns.GlassLook
        if glass and glass.Coin and glass.On and glass.On() == true then
            g, s, c = glass.Coin("gold"), glass.Coin("silver"), glass.Coin("copper")
        end
    end

    local tint = not opts.noColor and opts.tint or nil
    local function N(number)
        if tint then return "|c" .. tint .. number .. "|r" end
        return number
    end

    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = N(Util.Comma(gold)) .. g
    end

    -- Past a few hundred gold the copper column is noise, not precision.
    local suppressMinor = opts.short and gold >= 100

    -- Coins left out by `parts` are rounded away above, and stay out even
    -- when they come to zero ("12g", not "12g 0s").
    local showSilver = not suppressMinor and not (opts.parts and gold > 0 and opts.parts < 2)
    local showCopper = not suppressMinor and not (opts.parts and
        ((gold > 0 and opts.parts < 3) or (silver > 0 and opts.parts < 2)))

    -- Once a larger coin shows, every smaller one shows too, two digits wide
    -- ("1g 05s 00c", "8s 00c", "45c"): one shape for every amount, so a
    -- right-aligned column lines its coins up (a player's request, 2026-10-07).
    if showSilver and (silver > 0 or gold > 0) then
        parts[#parts + 1] = N(gold > 0 and ("%02d"):format(silver) or tostring(silver)) .. s
    end
    if showCopper then
        if #parts > 0 then
            parts[#parts + 1] = N(("%02d"):format(copperPart)) .. c
        else
            parts[#parts + 1] = N(tostring(copperPart)) .. c
        end
    end

    local text = table.concat(parts, " ")
    if negative then
        text = N("-") .. text
    end
    return text
end

--- A profit with its numbers green above zero and red below; zero as it is.
-- The coin letters keep their own colours. Takes FormatMoney's options.
function Util.ProfitMoney(copper, opts)
    if type(copper) ~= "number" then return Util.FormatMoney(copper, opts) end
    local options = {}
    for key, value in pairs(opts or {}) do options[key] = value end
    if math.floor(math.abs(copper) + 0.5) > 0 then
        options.tint = ns.COLORS and ns.COLORS[copper > 0 and "profit" or "loss"] or nil
    end
    return Util.FormatMoney(copper, options)
end

--- Split copper into the three fields Blizzard's auction price box wants.
-- @return gold, silver, copper
function Util.SplitMoney(amount)
    amount = math.floor(math.max(0, amount or 0))

    return math.floor(amount / COPPER_PER_GOLD),
        math.floor((amount % COPPER_PER_GOLD) / COPPER_PER_SILVER),
        amount % COPPER_PER_SILVER
end

--- Insert thousands separators into a non-negative integer.
--- Pieces of a line as short sentences (2026-12-04), in place of
--- "a · b · c": each starts with a capital and ends with a full stop.
--- Empty pieces are left out.
function Util.Sentences(...)
    local out = {}
    for index = 1, select("#", ...) do
        local piece = select(index, ...)
        if type(piece) == "string" and piece ~= "" then
            piece = piece:gsub("^%l", string.upper)
            local last = piece:sub(-1)
            if last ~= "." and last ~= "!" and last ~= "?" and piece:sub(-3) ~= "\227\128\130" then
                piece = piece .. "."
            end
            out[#out + 1] = piece
        end
    end
    return table.concat(out, " ")
end

function Util.Comma(number)
    local text = tostring(math.floor(number))
    local result = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (result:gsub("^,", ""))
end

function Util.Round(value, decimals)
    local mult = 10 ^ (decimals or 0)
    return math.floor(value * mult + 0.5) / mult
end

--- Clamp helper; the client provides Clamp() on mainline but we do not rely on it.
function Util.Clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

--------------------------------------------------------------------------------
-- Tables
--------------------------------------------------------------------------------

function Util.CopyDeep(source)
    if type(source) ~= "table" then return source end

    local copy = {}
    for key, value in pairs(source) do
        copy[key] = Util.CopyDeep(value)
    end
    return copy
end

--- Fill in any keys present in defaults but missing from target, recursively.
-- Existing values are never overwritten, so user settings survive upgrades.
function Util.ApplyDefaults(target, defaults)
    if type(target) ~= "table" then target = {} end

    for key, value in pairs(defaults) do
        if type(value) == "table" then
            target[key] = Util.ApplyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

function Util.Count(tbl)
    local n = 0
    for _ in pairs(tbl) do n = n + 1 end
    return n
end

--- Sorted array of a table's keys, for stable output in reports.
function Util.SortedKeys(tbl)
    local keys = {}
    for key in pairs(tbl) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

--------------------------------------------------------------------------------
-- Frame-budgeted worker
--------------------------------------------------------------------------------

-- Processing several thousand recipes in one go visibly hitches the client.
-- A worker spreads the same work across frames, spending at most `budgetMs` of
-- each frame and reporting progress so the UI can show a bar.

local workerFrame = CreateFrame("Frame", "BlackthornesTSWorkerFrame")
local activeWorkers = {}
local stepList = {}
local startCount = 0
-- Which of the running workers takes the first turn this frame.
local firstTurn = 0

local workerProto = {}
workerProto.__index = workerProto

--- Begin processing a list. Any in-flight run is discarded.
function workerProto:Start(items)
    self.items = items or {}
    self.index = 0
    self.running = true
    self.startedAt = GetTime()
    -- Its place in the round the frame steps the running workers in.
    startCount = startCount + 1
    self.startOrder = startCount
    activeWorkers[self] = true
    workerFrame:Show()
    return self
end

function workerProto:Cancel()
    if not self.running then return end
    self.running = false
    activeWorkers[self] = nil
    if self.onCancel then
        self.onCancel(self)
    end
end

function workerProto:IsRunning()
    return self.running == true
end

--- 0..1 completion, for progress bars.
function workerProto:GetProgress()
    local total = #(self.items or {})
    if total == 0 then return 1 end
    return Util.Clamp(self.index / total, 0, 1)
end

-- `frameDeadline`: when the frame's time for every worker together is up.
-- A worker stops at its own limit or the frame's, whichever comes first,
-- and always handles at least one item, so none sits a frame out.
local function StepWorker(worker, frameDeadline)
    local deadline = debugprofilestop() + worker.budgetMs
    if frameDeadline and frameDeadline < deadline then deadline = frameDeadline end
    local items = worker.items
    local total = #items
    local before = worker.index

    while worker.index < total do
        worker.index = worker.index + 1

        local ok, err = pcall(worker.onItem, items[worker.index], worker.index, worker)
        if not ok then
            geterrorhandler()(err)
        end

        -- Not worker.running: onItem may have cancelled us mid-batch.
        if not worker.running then return end

        if debugprofilestop() >= deadline then break end
    end

    if worker.onProgress then
        worker.onProgress(worker:GetProgress(), worker.index, total, worker)
    end

    -- A finish with much to do waits for a frame that did no items. Stopped
    -- in between, the worker is still running and onCancel is told.
    if worker.doneAlone and worker.index > before then return end

    if worker.index >= total then
        worker.running = false
        activeWorkers[worker] = nil
        if worker.onDone then
            worker.onDone(worker)
        end
    end
end

local function ByStart(a, b)
    return (a.startOrder or 0) < (b.startOrder or 0)
end

workerFrame:SetScript("OnUpdate", function()
    if not next(activeWorkers) then
        workerFrame:Hide()
        return
    end

    -- Step a copy of the list. A worker's handlers may start or cancel
    -- workers (itself too), and adding a key to a table while pairs() walks
    -- it raises "invalid key to 'next'".
    local n = 0
    for worker in pairs(activeWorkers) do
        n = n + 1
        stepList[n] = worker
    end

    -- One frame's time for all of them together: the largest limit among
    -- those running. Each used to spend its own whole limit in the same
    -- frame, a scan's 8 ms and a list's 4 on top of each other. One worker
    -- alone spends what it always did.
    local limit = 0
    for i = 1, n do
        local budget = stepList[i].budgetMs or 0
        if budget > limit then limit = budget end
    end
    local frameDeadline = n > 1 and (debugprofilestop() + limit) or nil

    -- In the order they started, a different one first each frame, so the
    -- first turn's larger share goes round.
    if n > 1 then
        table.sort(stepList, ByStart)
        firstTurn = firstTurn % n + 1
    else
        firstTurn = 1
    end

    for turn = 0, n - 1 do
        local worker = stepList[(firstTurn - 1 + turn) % n + 1]
        if activeWorkers[worker] then
            StepWorker(worker, frameDeadline)
        end
    end
    for i = 1, n do stepList[i] = nil end
end)

workerFrame:Hide()

--- Create a worker.
-- @param opts { onItem = function(item, index, worker),
--               onProgress = function(fraction, index, total, worker),
--               onDone = function(worker),
--               onCancel = function(worker),
--               doneAlone = true to call onDone in a frame of its own,
--               budgetMs = milliseconds of each frame to spend (default 8) }
function Util.NewWorker(opts)
    assert(type(opts) == "table" and type(opts.onItem) == "function",
        "NewWorker requires an onItem handler")

    return setmetatable({
        onItem     = opts.onItem,
        onProgress = opts.onProgress,
        onDone     = opts.onDone,
        onCancel   = opts.onCancel,
        budgetMs   = opts.budgetMs or 8,
        doneAlone  = opts.doneAlone,
        items      = {},
        index      = 0,
        running    = false,
    }, workerProto)
end

--------------------------------------------------------------------------------
-- Misc
--------------------------------------------------------------------------------

--- Existence check for a dotted API path, e.g. "C_AuctionHouse.SendBrowseQuery".
-- Returns the value and true when every segment resolves.
local function Index(tbl, key) return tbl[key] end

-- The names in each path asked for, split once. A full scan asks for the
-- same few paths for every listing. What a path finds is never kept.
local pathNames = {}

function Util.ResolvePath(path)
    local names = pathNames[path]
    if not names then
        names = {}
        for segment in path:gmatch("[^%.]+") do names[#names + 1] = segment end
        pathNames[path] = names
    end

    local current = _G
    for at = 1, #names do
        local segment = names[at]
        if type(current) ~= "table" then return nil, false end

        -- No function made for each segment: lists ask this for every row.
        local ok, value = pcall(Index, current, segment)
        if not ok or value == nil then return nil, false end

        current = value
    end
    return current, true
end

function Util.HasFunction(path)
    local value, found = Util.ResolvePath(path)
    return found and type(value) == "function"
end

--- What a vendor pays for one unit, or nil if the client has not cached it.
--
-- This is the floor under any listing. An auction below it is worse than
-- walking to a vendor, and that is true before the auction house takes its cut
-- or keeps the deposit, so it is a floor rather than a break-even point.
--
-- Not to be confused with Vendor:GetUnitPrice, which is what a merchant
-- *charges* for the item and is several times larger. That one answers "can I
-- buy this reagent"; this one answers "is listing this worth doing at all".
-- Answers kept for the session: neither a vendor price nor a binding ever
-- changes, and the Profit list asks about every recipe's output on every
-- redraw. Asking the client again each time pulls those items back into its
-- small item cache, which pushes bag items out (Ready to sell then flickers).
local sellPriceMemo, bindTypeMemo, maxStackMemo = {}, {}, {}

--- Forget the kept answers (for tests, whose pretend items change).
function Util._ForgetItemMemo()
    sellPriceMemo, bindTypeMemo, maxStackMemo = {}, {}, {}
end

-- The tooltip line type retail gives "Sell Price:". 11 on every retail build
-- that has the enum; read from the client when it says.
local function SellPriceLineType()
    local enum = _G.Enum and _G.Enum.TooltipDataLineType
    return (type(enum) == "table" and enum.SellPrice) or 11
end

-- "5 Charges" as Lua patterns: the English line, then the client's own
-- ITEM_SPELL_CHARGES ("%d |4Aufladung:Aufladungen;" on a German client),
-- once with each word of its |4one:many; choice. Built once.
local chargesPatterns

local function ChargesPatterns()
    if chargesPatterns then return chargesPatterns end
    local patterns = { "^(%d+) Charges?$" }

    local format = _G.ITEM_SPELL_CHARGES
    if type(format) == "string" and format:find("%d", 1, true) then
        for _, pick in ipairs({ "%1", "%2" }) do
            local ok, pattern = pcall(function()
                local text = format:gsub("|4([^:;]*):([^;]*);", pick)
                text = text:gsub("%%d", "\1")
                text = text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
                return "^" .. text:gsub("\1", "(%%d+)") .. "$"
            end)
            if ok and type(pattern) == "string" then patterns[#patterns + 1] = pattern end
        end
    end

    chargesPatterns = patterns
    return patterns
end

--- What the item's own tooltip says a vendor pays for one, or nil when the
--- client has no tooltip data for it or the tooltip shows no sell price.
--
-- Forever's server changed some sell prices from Classic's, and only the
-- tooltip has the new one: Greater Magic Wand's tooltip says 1c while
-- GetItemInfo still answers Classic's 15s 35c (2026-10-03). So the
-- tooltip wins. Read by item ID, so it is the price of one, never a stack.
-- Only ask for an item the client already holds.
--
-- @return copper, then true when the tooltip was there to read at all
--
-- Also says whether the item has charges ("5 Charges"): a vendor on Forever
-- can pay a charged item's price split across its charges while both the
-- item info and the tooltip show the whole of it (Minor Wizard Oil, 2026-10-09).
-- @return copper or nil, whether the tooltip was read, charges or nil
function Util.GetTooltipSellPrice(itemID)
    if not itemID or not Util.HasFunction("C_TooltipInfo.GetItemByID") then return nil, false end

    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines == 0 then
        return nil, false
    end

    local sellType = SellPriceLineType()
    local found, charges
    for _, line in ipairs(data.lines) do
        if type(line) == "table" then
            local price, kind, text = line.price, line.type, line.leftText

            if found == nil and kind == sellType and type(price) == "number" and price >= 0 then
                found = price
            end

            if charges == nil and type(text) == "string" then
                for _, pattern in ipairs(ChargesPatterns()) do
                    local read, count = pcall(string.match, text, pattern)
                    charges = read and tonumber(count) or nil
                    if charges then break end
                end
            end
        end
    end

    return found, true, charges
end

function Util.GetVendorSellPrice(itemID)
    if not itemID then return nil end

    -- What a vendor on Forever was seen paying beats what the client says.
    local paid = ns.Vendor and ns.Vendor.GetPaid and ns.Vendor:GetPaid(itemID)
    if paid then return paid > 0 and paid or nil end

    local known = sellPriceMemo[itemID]
    if known ~= nil then return known or nil end

    if not Util.HasFunction("C_Item.GetItemInfo") then return nil end

    -- sellPrice is the eleventh return. Items the client has not cached yet
    -- return nothing at all, which reads the same as "no vendor value" here;
    -- GetItemLabel already asks the client to cache anything it renders, so a
    -- second look once the list refreshes has it.
    local ok, name, _, _, _, _, _, _, _, _, _, sellPrice = pcall(C_Item.GetItemInfo, itemID)

    -- The tooltip's price wins where it shows one (see GetTooltipSellPrice).
    if ok and name then
        local fromTooltip = Util.GetTooltipSellPrice(itemID)
        if fromTooltip then sellPrice = fromTooltip end
    end

    -- Only a real answer is kept: an item not cached yet returns no name.
    if ok and name and type(sellPrice) == "number" then
        sellPriceMemo[itemID] = sellPrice > 0 and sellPrice or false
    end

    if not ok or type(sellPrice) ~= "number" or sellPrice <= 0 then return nil end

    return sellPrice
end

--- The most of an item that can sit in one stack, or nil if uncached.
--
-- Used to tell a stack count apart from something that is not one. An auction
-- house that reports 241 of an item whose stack size is 1 is not describing a
-- stack, and a price divided by that number is not a unit price.
function Util.GetMaxStackSize(itemID)
    if not itemID then return nil end

    -- Kept, like the vendor price: a full scan asks this for nearly every
    -- row, and most items appear in many rows.
    if maxStackMemo[itemID] then return maxStackMemo[itemID] end

    if not Util.HasFunction("C_Item.GetItemInfo") then return nil end

    -- maxStack is the eighth return.
    local ok, _, _, _, _, _, _, _, maxStack = pcall(C_Item.GetItemInfo, itemID)

    if not ok or type(maxStack) ~= "number" or maxStack < 1 then return nil end

    maxStackMemo[itemID] = maxStack
    return maxStack
end

-- Kinds of item that never stack, by class ID: bags, weapons, armor, recipes
-- and quivers.
local ONE_EACH_CLASSES = { [1] = true, [2] = true, [4] = true, [9] = true, [11] = true }
local WEAPON_CLASS, THROWN_SUBCLASS = 2, 16

--- Is this a kind of item that never stacks (gear, a bag, a recipe)?
--
-- The client knows an item's kind before it has loaded the rest of it, so
-- this answers when GetMaxStackSize can't. Thrown weapons do stack.
local function IsOneEach(itemID)
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if classID == WEAPON_CLASS and subclassID == THROWN_SUBCLASS then return false end
    return ONE_EACH_CLASSES[classID] == true
end

function Util.NeverStacks(itemID)
    if not itemID or not Util.HasFunction("C_Item.GetItemInfoInstant") then return false end
    local ok, never = pcall(IsOneEach, itemID)
    return ok and never or false
end

-- Enum.ItemBind values that bind an item the moment it exists: 1 is bind on
-- pickup, 4 is a quest item. Written out rather than read from Enum.ItemBind,
-- the same as Logic/Posting.lua, because this client's Enum tables have been
-- patchy. Bind on equip (2) and bind on use (3) still sell, so they are not
-- here.
local BINDS_ON_PICKUP = { [1] = true, [4] = true }

--- Does this item bind to whoever makes or loots it, so it can never be
--- auctioned?
--
-- @return true, false, or nil when the client has not cached the item yet.
--   Callers decide what unknown means; the Profit list keeps an unknown craft
--   rather than quietly dropping one that may well sell.
-- @return bindType, the raw number, for /bts soulbound to report.
function Util.IsBoundOnPickup(itemID)
    if not itemID then return nil end

    local known = bindTypeMemo[itemID]
    if known then return BINDS_ON_PICKUP[known] == true, known end

    if not Util.HasFunction("C_Item.GetItemInfo") then return nil end

    -- bindType is the fourteenth return.
    local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, bindType =
        pcall(C_Item.GetItemInfo, itemID)

    if not ok or type(bindType) ~= "number" then return nil end
    bindTypeMemo[itemID] = bindType

    return BINDS_ON_PICKUP[bindType] == true, bindType
end

--- The price of one, given what a whole listing costs and how many it holds.
--
-- Item auctions quote the price of the stack, so a unit price is a division.
-- The trap is that the quantity is not always a stack count. This client has
-- been seen reporting the total available across every listing of the item
-- instead: 241 Linen Bags on offer, one 3s listing, 300 / 241 = 1, and the
-- sell list offered a bag for a copper.
--
-- Three things prove a quantity is not a stack count, and any one means the
-- price is already per unit:
--
--   * it is more than the item can stack to at all -- a Linen Bag stacks to 1,
--     so 241 of them is a market, not a stack;
--   * the whole listing costs less than the number of items in it, so the
--     division would round to nothing;
--   * the stack size is not cached, but the item is a kind that never stacks
--     (NeverStacks). A belt at 84s in a row that said 120 came out under a
--     silver each, so the sell list offered it at 1s.
--
-- When the stack size is not cached for any other item the old behaviour stands and the division
-- happens. That is the case worth watching, which is why `/bts listings`
-- prints the stack size it managed to read.
--
-- @param maxStack optional stack size the caller already read; false for
--   one it asked about and the client didn't know.
function Util.UnitPriceFromStack(itemID, totalPrice, quantity, maxStack)
    if not quantity or quantity <= 1 then return totalPrice end
    if totalPrice < quantity then return totalPrice end

    if maxStack == nil then maxStack = Util.GetMaxStackSize(itemID) end
    maxStack = maxStack or nil
    if maxStack and quantity > maxStack then return totalPrice end
    if not maxStack and Util.NeverStacks(itemID) then return totalPrice end

    return math.floor(totalPrice / quantity)
end

--- The random suffix in an item link ("of the Wolf"), or nil for none.
--
-- The eighth field of item:ID:enchant:gem1:gem2:gem3:gem4:suffix:... in the
-- link. Negative numbers are suffixes too, so anything but 0 counts.
--
-- Forever leaves that field empty and names the suffix with a bonus ID
-- further along (item:15012::::::::18:1485:::1:12722, "of the Bear"), after
-- unique, level, spec, modifiers, context and the count of bonuses.
-- Read in place with patterns, with no table of fields: a full scan reads
-- the link of every piece of green or better gear listed.
local SUFFIX_FIELD = "^" .. ("[%-%d]*:"):rep(6) .. "([%-%d]*)"
local BONUS_COUNT = "^" .. ("[%-%d]*:"):rep(12) .. "([%-%d]*)()"

-- Where the fields after "item:" start, or nil.
local function FieldsAt(link)
    if type(link) ~= "string" then return nil end
    local _, last = link:find("item:[%-%d:]")
    return last
end

local function ParseSuffix(link)
    local at = FieldsAt(link)
    local suffix = at and tonumber(link:match(SUFFIX_FIELD, at) or "")
    if not suffix or suffix == 0 then return nil end
    return suffix
end

-- No link has needed more bonuses than this; a wild count reads no further.
local BONUS_MOST = 16

local function ParseBonuses(link)
    local bonuses = {}
    local at = FieldsAt(link)
    if not at then return bonuses end
    local text, position = link:match(BONUS_COUNT, at)
    for _ = 1, math.min(tonumber(text or "") or 0, BONUS_MOST) do
        text, position = link:match("^:([%-%d]*)()", position)
        if not text then break end
        local bonus = tonumber(text)
        if bonus and bonus ~= 0 then bonuses[#bonuses + 1] = bonus end
    end
    return bonuses
end

--- The bonus IDs an item link carries, as a list (empty for none).
function Util.LinkBonuses(link)
    local ok, bonuses = pcall(ParseBonuses, link)
    return ok and bonuses or {}
end

--- The random suffix a link names, or nil for none. On Forever it is the
--- number the auction house keeps that suffix under (Prices.ResolveSuffix,
--- set as Util.ResolveSuffix), and the second value says whether it could
--- be placed: false means "a suffix copy, which one not known yet", and the
--- first value is then only a stand-in, never one to save a price under.
function Util.LinkSuffix(link)
    -- Inside a pcall: a link read in an instance can be a secret value that
    -- raises when it is matched.
    local ok, suffix = pcall(ParseSuffix, link)
    if ok and suffix then return suffix, true end

    local resolve = Util.ResolveSuffix
    if type(resolve) ~= "function" then return nil end
    local resolved, found, sure = pcall(resolve, link)
    if resolved and found then return found, sure == true end
    return nil
end

--- A player-readable label for an item: its clickable link when the client has
-- the item cached, its name otherwise, and only as a last resort the raw ID.
--
-- Item data is loaded lazily, so an uncached item genuinely has no name to show
-- until something requests it.
function Util.GetItemLabel(itemID)
    if not itemID then return "?" end

    if Util.HasFunction("C_Item.GetItemInfo") then
        local ok, name, link, quality = pcall(C_Item.GetItemInfo, itemID)
        if ok then
            if link then return link end
            if name then return Util.ColorItemName(itemID, name, quality) end
        end
    end

    return Util.GetItemName(itemID)
end

--- Text without its colour codes, so a label's own colour shows. An item
--- link carries its quality colour inside it, which wins over SetTextColor:
--- a row greyed out as done, or green for a cheaper craft on another
--- character, still showed in the item's colour. Both colour codes go: the
--- "|cff1eff00" kind and the named "|cnIQ2:" kind newer clients put in item
--- links. Text that cannot be read (a value the game keeps from addons) comes
--- back as it was.
function Util.Uncolored(text)
    if type(text) ~= "string" then return text end

    local ok, plain = pcall(function()
        return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""))
    end)
    if ok and type(plain) == "string" then return plain end
    return text
end

--- A character's name for display from a saved key, or "" when unknown.
--- Keys are now the character's GUID ("Player-..."), where the text before
--- the first dash is just "Player"; the name then comes from the character's
--- record. Old "Name-Realm" keys still read as the name.
function Util.CharacterName(key)
    if type(key) ~= "string" or key == "" then return "" end

    local record = ns.db and ns.db.characters and ns.db.characters[key]
    if type(record) == "table" and ns.Recipes and ns.Recipes.GetCharacterName then
        local name = ns.Recipes:GetCharacterName(key)
        if type(name) == "string" and name ~= "?" then return name end
    end

    if key:match("^Player%-") then return "" end
    return key:match("^([^%-]+)") or ""
end

--- The item's icon texture, or nil when the game has not got the item yet.
--
-- GetItemIconByID answers from the item's static data, so it usually works
-- before the item is fully cached; GetItemInfoInstant is the fallback. A miss
-- is not cached, so a later redraw picks the icon up.
local itemIcons = {}

function Util.GetItemIcon(itemID)
    if not itemID then return end

    local cached = itemIcons[itemID]
    if cached then return cached end

    local icon

    if Util.HasFunction("C_Item.GetItemIconByID") then
        local ok, value = pcall(C_Item.GetItemIconByID, itemID)
        if ok and value then icon = value end
    end

    if not icon and Util.HasFunction("C_Item.GetItemInfoInstant") then
        local ok, _, _, _, _, value = pcall(C_Item.GetItemInfoInstant, itemID)
        if ok and value then icon = value end
    end

    if icon then itemIcons[itemID] = icon end
    return icon
end

--- A rarity's colour (0 grey to 5 legendary), as the game itself draws it,
--- or nothing for a rarity it does not know.
function Util.GetQualityColor(quality)
    if type(quality) ~= "number" then return end

    -- ITEM_QUALITY_COLORS is the table the default UI itself reads, so the
    -- shades match Blizzard's exactly rather than being approximated here.
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then return color.r, color.g, color.b end

    if Util.HasFunction("C_Item.GetItemQualityColor") then
        local gotColor, r, g, b = pcall(C_Item.GetItemQualityColor, quality)
        if gotColor and r then return r, g, b end
    end
end

--- The item's rarity colour, as the game itself draws it.
--
-- Returns nothing when the item is not in the client's cache yet, so callers
-- fall back to their own colour rather than flashing white for one frame. The
-- request below means the next render usually has it.
--
-- `knownQuality`, when the caller already has the item's rarity (the
-- disenchant facts kept in the saved data), colours from that without asking
-- the client at all. The Disenchanting tab lists items read in earlier
-- sessions that the client's small cache no longer holds, and asking for
-- each of them is what pushed bag items out of it (Logic/Disenchant.lua).
--
-- Cached only once a colour is actually found: a miss must stay a miss, or an
-- item looked at before it loaded would be stuck uncoloured for the session.
local qualityColors = {}

function Util.GetItemQualityColor(itemID, knownQuality)
    if not itemID then return end

    local cached = qualityColors[itemID]
    if cached then return cached[1], cached[2], cached[3] end

    local quality = type(knownQuality) == "number" and knownQuality or nil

    if not quality then
        if not Util.HasFunction("C_Item.GetItemInfo") then return end

        local ok, _, _, fromClient = pcall(C_Item.GetItemInfo, itemID)
        if not ok or not fromClient then
            if Util.HasFunction("C_Item.RequestLoadItemDataByID") then
                pcall(C_Item.RequestLoadItemDataByID, itemID)
            end
            return
        end
        quality = fromClient
    end

    local r, g, b = Util.GetQualityColor(quality)
    if not r then return end

    qualityColors[itemID] = { r, g, b }
    return r, g, b
end

--- An item's plain name, never a link: the client's name, else the one the
--- caller already has, else "item 1234". For a label whose colour is set
--- with SetTextColor, which a link's own colour code would cover.
function Util.GetItemName(itemID, fallback)
    if itemID and Util.HasFunction("C_Item.GetItemInfo") then
        local ok, name = pcall(C_Item.GetItemInfo, itemID)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    if type(fallback) == "string" and fallback ~= "" then return Util.Uncolored(fallback) end
    if not itemID then return "?" end
    if Util.HasFunction("C_Item.RequestLoadItemDataByID") then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
    return L.Format("item %d", itemID)
end

--- A name in its item's rarity colour, for a name inside a sentence: only the
--- name is coloured, the words around it keep their own. Text that already
--- carries a colour (an item link) and an item whose rarity is not known yet
--- come back as they are.
function Util.ColorItemName(itemID, name, knownQuality)
    if type(name) ~= "string" or name == "" or name:find("|c", 1, true) then return name end
    local r, g, b = Util.GetItemQualityColor(itemID, knownQuality)
    if not r then return name end
    return ("|cff%02x%02x%02x%s|r"):format(
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
end

--- An item's name in its rarity colour, for a label that also carries words
--- in other colours: Util.GetItemName, coloured once the rarity is known.
function Util.ColoredItemName(itemID, fallback)
    return Util.ColorItemName(itemID, Util.GetItemName(itemID, fallback))
end

--- Run something only when the auction house is ready for another request.
--
-- The auction house throttles addon traffic, and exceeding it does not just
-- drop our request: it puts the whole auction house into "You're doing that
-- too fast", which blocks the player's own manual posting too. Ours is not
-- the only traffic that matters, so every throttled call waits its turn here
-- rather than firing and hoping.
--
-- This used to poll IsThrottledMessageSystemReady on its own half-second timer
-- and call the action the first time it said yes. That check reserves nothing,
-- so two callers polling independently both saw yes in the same frame and both
-- sent -- which is how a paced-looking addon still spent the player's
-- allowance. The wait now happens in one shared queue instead.
--
-- @param action   called when it is our turn to send
-- @param onGiveUp called if that turn never comes
-- @param opts     { name, key, priority, expires }, passed to AHQueue
function Util.WhenAuctionReady(action, onGiveUp, opts)
    opts = opts or {}

    if not ns.AHQueue then
        -- Only reachable if this file is loaded on its own, as the tests do.
        action()
        return
    end

    ns.AHQueue:Request({
        name = opts.name or "auction request",
        key = opts.key,
        priority = opts.priority,
        expires = opts.expires,
        onGiveUp = onGiveUp,
        send = function()
            action()
            return true
        end,
    })
end

--- Is this table field a secure value, and therefore uncallable by addons?
--
-- Returns nil when the client cannot answer, which is different from false:
-- "not protected" and "unknown" should not be confused when comparing two
-- client builds.
function Util.IsSecure(container, field)
    if type(issecurevariable) ~= "function" or type(container) ~= "table" then
        return nil
    end

    local ok, secure = pcall(issecurevariable, container, field)
    if not ok then return nil end

    return secure == true
end

--- Seconds elapsed rendered as a compact age, e.g. "3h", "12m", "just now".
function Util.FormatAge(seconds)
    if not seconds then return L["never"] end
    if seconds < 60 then return L["just now"] end
    if seconds < 3600 then return L.Format("%dm", math.floor(seconds / 60)) end
    if seconds < 86400 then return L.Format("%dh", math.floor(seconds / 3600)) end
    return L.Format("%dd", math.floor(seconds / 86400))
end

--- The same age, phrased to sit in a sentence: "seen %s".
--
-- FormatAge returns "just now" and "never", which are already complete
-- phrases, so callers that appended " ago" to it produced "just now ago".
function Util.FormatAgeAgo(seconds)
    local age = Util.FormatAge(seconds)
    if age == L["just now"] or age == L["never"] then return age end
    return L.Format("%s ago", age)
end

--- Item auctions (gear, bags, wands) are listed one at a time.
--
-- Forever takes copper in their price, down to a floor of one silver (tried
-- in game 2026-11-16, after a player's report), so a 0c undercut can match a
-- rival to the copper. Older versions rounded to whole silver because the
-- server once refused copper there. `wholeSilverOnly` brings that back for the
-- tests only: nothing in play sets it (the owner, 2026-11-19, after a missed
-- listing had turned it on and gear went up a silver over the cheapest).
Util.wholeSilverOnly = false

-- What the auction house keeps of a sale: 5% at your own side's house, 15%
-- at the goblin ones.
Util.HOME_CUT = 0.05
Util.GOBLIN_CUT = 0.15

--- The share of a sale the auction house keeps, as "Auction House Cut:" has
--- it. Left at the usual 5%, a goblin auction house's own cut counts there.
--- Any other number the player typed counts at both. Every profit sum asks
--- this, never the setting itself.
-- @param house "home" or "neutral"; nil for the auction house open now
function Util.AuctionCut(house)
    local config = ns.Config
    local cut = config and tonumber(config:Get("auctionCut")) or Util.HOME_CUT
    if math.abs(cut - Util.HOME_CUT) > 0.00001 then return cut end
    local goblin
    if house then
        goblin = house == "neutral"
    else
        goblin = config and config.AtNeutralHouse and config:AtNeutralHouse()
    end
    return goblin and Util.GOBLIN_CUT or cut
end

--- A price an item auction will take, rounded down.
--
-- Below a silver there is nothing to round down to, so the floor is one
-- silver. That can land above market value on a near-worthless item, but it
-- is the lowest price the server will take.
function Util.ItemAuctionPrice(price)
    if type(price) ~= "number" then return nil end
    if price < COPPER_PER_SILVER then return COPPER_PER_SILVER end
    if Util.wholeSilverOnly then
        return math.floor(price / COPPER_PER_SILVER) * COPPER_PER_SILVER
    end
    return math.floor(price)
end

--- A price an item auction will take, rounded UP.
--
-- Rounding down is right when there is a rival to get beneath. With no rival,
-- or when matching one, rounding down would only give gold away.
function Util.ItemAuctionPriceUp(price)
    if type(price) ~= "number" then return nil end
    if price <= COPPER_PER_SILVER then return COPPER_PER_SILVER end
    if Util.wholeSilverOnly then
        return math.ceil(price / COPPER_PER_SILVER) * COPPER_PER_SILVER
    end
    return math.ceil(price)
end

--- Is this price one an item auction will accept?
function Util.IsItemAuctionPrice(price)
    if type(price) ~= "number" or price < COPPER_PER_SILVER or price % 1 ~= 0 then
        return false
    end
    return not Util.wholeSilverOnly or price % COPPER_PER_SILVER == 0
end

--- A copy of a recipe's materials with the costliest line first, so a list
--- cut short only ever hides the cheapest (a player asked, 2026-11-25).
--- Lines with no price go last; ties keep the recipe's own order.
function Util.CostliestFirst(list, key)
    key = key or "lineCost"
    local copy, order = {}, {}
    for index, entry in ipairs(list or {}) do
        copy[index] = entry
        order[entry] = index
    end
    table.sort(copy, function(a, b)
        local ca, cb = a[key], b[key]
        if ca and cb and ca ~= cb then return ca > cb end
        if (ca ~= nil) ~= (cb ~= nil) then return ca ~= nil end
        return order[a] < order[b]
    end)
    return copy
end


--------------------------------------------------------------------------------
-- Title Case headings (the glass look)
--------------------------------------------------------------------------------

-- The glass look writes column headings and tab words in Title Case, not
-- ALL CAPS. Each language's own words are ns.TitleWords in its Locale file,
-- keyed by the English key; this table is the English. A word a language
-- leaves out keeps its usual translation.
local TITLE_ENGLISH = {
    ["30d"] = "30 Days",
    ["3m"] = "3 Months",
    ["7 DAYS"] = "7 Days",
    ["7d"] = "7 Days",
    ["A DAY"] = "A Day",
    ["AGE"] = "Age",
    ["All characters"] = "All Characters",
    ["BEST"] = "Best",
    ["BOUGHT"] = "Bought",
    ["BROKEN"] = "Broken",
    ["BUNDLE"] = "Bundle",
    ["BUY"] = "Buy",
    ["BUY AT"] = "Buy At",
    ["By item"] = "By Item",
    ["CHARACTER"] = "Character",
    ["CHEAPEST"] = "Cheapest",
    ["COOLDOWN"] = "Cooldown",
    ["COST"] = "Cost",
    ["COST EACH"] = "Cost Each",
    ["CRAFT"] = "Craft",
    ["CRATE"] = "Crate",
    ["DEMAND"] = "Demand",
    ["DIFFERENCE"] = "Difference",
    ["DISENCHANT"] = "Disenchant",
    ["EACH"] = "Each",
    ["FAVOR"] = "Favor",
    ["GAIN"] = "Gain",
    ["GAVE"] = "Gave",
    ["GETS"] = "Gets",
    ["GETS BACK"] = "Gets Back",
    ["GOLD"] = "Gold",
    ["GOLD/HR"] = "Gold/Hr",
    ["GOT"] = "Got",
    ["Gold in and out"] = "Gold In and Out",
    ["HAVE"] = "Have",
    ["HAVE / NEED"] = "Have / Need",
    ["IGNORE"] = "Ignore",
    ["ITEM"] = "Item",
    ["KEEP"] = "Keep",
    ["LAST SEEN"] = "Last Seen",
    ["LAST SOLD"] = "Last Sold",
    ["LEARN"] = "Learn",
    ["LEARN FROM"] = "Learn From",
    ["LEFT"] = "Left",
    ["LEVEL"] = "Level",
    ["LISTED"] = "Listed",
    ["MAIL"] = "Mail",
    ["MAKE"] = "Make",
    ["MARGIN"] = "Margin",
    ["MARKET"] = "Market",
    ["MATERIAL"] = "Material",
    ["MOVES"] = "Moves",
    ["Mailbox visits"] = "Mailbox Visits",
    ["NEED"] = "Need",
    ["ODDS"] = "Odds",
    ["ON AH"] = "On AH",
    ["PAID"] = "Paid",
    ["PAID EACH"] = "Paid Each",
    ["PER FAVOR"] = "Per Favor",
    ["PER REP"] = "Per Rep",
    ["PLAYED"] = "Played",
    ["PRICE"] = "Price",
    ["PROFESSION"] = "Profession",
    ["PROFESSIONS"] = "Professions",
    ["PROFIT"] = "Profit",
    ["Pick dates"] = "Pick Dates",
    ["Profit by method"] = "Profit by Method",
    ["QTY"] = "Qty",
    ["REAL COST"] = "Real Cost",
    ["RECIPE"] = "Recipe",
    ["REP"] = "Rep",
    ["RESTED"] = "Rested",
    ["Recent sales"] = "Recent Sales",
    ["Recent, all"] = "Recent, All",
    ["SALES"] = "Sales",
    ["SELLS"] = "Sells",
    ["SKILL"] = "Skill",
    ["SKILL UP"] = "Skill Up",
    ["SOLD"] = "Sold",
    ["SPENT"] = "Spent",
    ["STEPS"] = "Steps",
    ["STOCK"] = "Stock",
    ["SUB-CRAFT"] = "Sub-Craft",
    ["Still listed"] = "Still Listed",
    ["TAKEN IN"] = "Taken In",
    ["TIME"] = "Time",
    ["TIME LEFT"] = "Time Left",
    ["TOTAL"] = "Total",
    ["TREND"] = "Trend",
    ["This character"] = "This Character",
    ["Total gold"] = "Total Gold",
    ["UNDERCUT"] = "Undercut",
    ["VIA"] = "Via",
    ["WAY"] = "Way",
    ["WHEN"] = "When",
    ["WHERE"] = "Where",
    ["WHO"] = "Who",
    ["WORTH"] = "Worth",
    ["WRIT"] = "Writ",
    ["YOU GET BACK"] = "You Get Back",
    ["YOU PUT IN"] = "You Put In",
    ["ZONE"] = "Zone",
}

local titled

--- The word as the glass look writes it: Title Case for a heading or tab
--- word, and the word as it is in every other look.
-- @param text  the word as shown today (already translated)
function Util.Titled(text)
    if type(text) ~= "string" then return text end
    local glass = ns.GlassLook
    if not (glass and glass.On and glass.On()) then return text end
    if not titled then
        titled = {}
        local own = ns.TitleWords
        for key, english in pairs(TITLE_ENGLISH) do
            local word = (own and own[key]) or (not own and english) or nil
            if word then titled[L[key]] = word end
        end
    end
    return titled[text] or text
end

--- A heading that every other look writes in capitals: Title Case in the
--- glass look, and capitals as before in the rest.
function Util.Heading(text)
    local glass = ns.GlassLook
    if glass and glass.On and glass.On() then return Util.Titled(text) end
    return tostring(text):upper()
end
