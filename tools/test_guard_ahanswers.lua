-- Guard: an auction house answer may be someone else's (2026-12-14).
--
-- The game has one throttled channel for every addon and its own window.
-- The events below answer a search, a quote or a buy without naming the
-- request they answer. The same kind of bug kept coming back: an answer
-- taken by the wrong request, lost, or late.
--   * PR 1781: the quiet whole-list check swapped the Buy tab's favourites.
--   * PR 1790: two quick buys mixed their prices ("Bought For:").
--   * PRs 1792 and 1797: a list's Search All showed nothing (another search
--     took its answer, a dropped request was never sent again).
--   * The 2026-12-14 panel pass: a buyout went uncounted when another item's
--     search answered first; an error dropped the newest buy, not the one
--     it was about; a list's search sent again took the place of the
--     player's newer click.
--
-- So every file that listens to one of these events is on the list below,
-- with the suite that tests its answers. A new listener fails this guard
-- until it is added, with a test where another request's answer comes
-- first, late, twice or never. A listener taken out must leave the list
-- too, so the list stays true.

local ANSWERS = {
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_SHOW_ERROR",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
}

-- [file] = { events = { ... }, test = the suite that tests its answers }.
-- `test = false` only for a listener read in the 2026-12-14 pass that has
-- no suite yet; a new one never goes in that way.
local LISTENERS = {
    ["Core/AHQueue.lua"] = { events = { "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" },
        test = "test_searchallwaits.lua" },
    ["Data/Scanner.lua"] = { events = { "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
        "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }, test = "test_otherquickscan.lua" },
    ["Logic/AHBuys.lua"] = { events = { "AUCTION_HOUSE_SHOW_ERROR", "COMMODITY_PRICE_UPDATED",
        "COMMODITY_PURCHASE_FAILED", "COMMODITY_PURCHASE_SUCCEEDED", "ITEM_SEARCH_RESULTS_UPDATED" },
        test = "test_ahbuys.lua" },
    ["Logic/DisenchantQuickBuy.lua"] = { events = { "AUCTION_HOUSE_SHOW_ERROR", "ITEM_SEARCH_RESULTS_UPDATED" },
        test = "test_disenchantquickbuy.lua" },
    ["Logic/ListSets.lua"] = { events = { "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_FAILED",
        "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" },
        test = "test_listsets.lua" },
    ["Logic/ShoppingLists.lua"] = { events = { "AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
        "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" }, test = "test_searchallwaits.lua" },
    ["Logic/Snipe.lua"] = { events = { "AUCTION_HOUSE_SHOW_ERROR", "COMMODITY_PRICE_UPDATED",
        "COMMODITY_PURCHASE_FAILED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_SEARCH_RESULTS_UPDATED",
        "ITEM_SEARCH_RESULTS_UPDATED" }, test = "test_snipeevents.lua" },
    ["UI/BuyQuantity.lua"] = { events = { "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED",
        "COMMODITY_SEARCH_RESULTS_UPDATED" }, test = "test_buyquantity.lua" },
    ["UI/FavorsView.lua"] = { events = { "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_FAILED",
        "COMMODITY_PURCHASE_SUCCEEDED" }, test = "test_favorgoal.lua" },
}

-- Files that name these events without listening to them.
local NAMES_ONLY = {
    ["Probe/Probe.lua"] = true, -- /bts probe says whether the client knows each event
}

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local root = lfs_cwd .. "/"
local function Exists(path)
    local file = io.open(root .. path, "r")
    if file then file:close() return true end
    return false
end

-- Every Lua file the game loads, from the TOC.
local files = {}
local toc = assert(io.open(root .. "Blackthornes_TS.toc", "r"))
for line in toc:lines() do
    local path = line:match("^%s*([^#%s][^\r\n]-%.lua)%s*$")
    if path then files[#files + 1] = path:gsub("\\", "/") end
end
toc:close()
check("the TOC lists the addon's files", #files > 50)

-- What each file listens to, comments left out.
local found = {}
for _, path in ipairs(files) do
    local file = not NAMES_ONLY[path] and io.open(root .. path, "r")
    if file then
        local text = file:read("*a")
        file:close()
        for row in (text .. "\n"):gmatch("([^\n]*)\n") do
            local code = row:gsub("%-%-.*$", "")
            for _, event in ipairs(ANSWERS) do
                if code:find('"' .. event .. '"', 1, true) then
                    found[path] = found[path] or {}
                    found[path][event] = true
                end
            end
        end
    end
end

print("\nevery listener is on the list")
local missing = {}
for path, events in pairs(found) do
    local listed = {}
    for _, event in ipairs(LISTENERS[path] and LISTENERS[path].events or {}) do listed[event] = true end
    for event in pairs(events) do
        if not listed[event] then missing[#missing + 1] = path .. " listens to " .. event end
    end
end
table.sort(missing)
if #missing > 0 then
    print("  " .. table.concat(missing, "\n  "))
    print("  That event answers every addon's and the game's own requests and names none, so the")
    print("  answer may be someone else's. Write a test where another request's answer comes")
    print("  first, late, twice or never, then add the file here with that test.")
end
check("no listener off the list", #missing == 0)

print("\nthe list stays true")
local stale = {}
for path, entry in pairs(LISTENERS) do
    for _, event in ipairs(entry.events) do
        if not (found[path] and found[path][event]) then stale[#stale + 1] = path .. " no longer listens to " .. event end
    end
    if entry.test ~= false and not Exists("tools/" .. entry.test) then
        stale[#stale + 1] = path .. ": no tools/" .. tostring(entry.test)
    end
end
table.sort(stale)
if #stale > 0 then print("  " .. table.concat(stale, "\n  ")) end
check("every entry still listens, and its suite is there", #stale == 0)

print(("\n%d checks passed"):format(checks))
