-- The Level Up tab's Learn Next and Road to 300 views stalled each time they
-- showed (a player's clip, 2026-12-02): the window opening on them, the tab
-- picked, the view picked. Every recipe asked Logic/VendorPins.lua who
-- sells its recipe item and where a trainer stands, and every ask built a
-- fresh copy of every shipped vendor (VendorPins:Known). About 2,350
-- recipes, several asks each: about 200 ms and 97 MB of junk a show.
--
-- What must hold:
--   1. RecipeSellers and SeenAt give the same answers as before: shipped
--      vendors of the player's side or neither, the account's own vendor
--      over the shipped one of the same NPC, a vendor just seen at once.
--   2. Neither builds Known() to answer.
--   3. A lasting guard, on the real shipped spots: asking for every recipe
--      item's sellers and every vendor's and trainer's spot, as one show of
--      Learn Next or Road to 300 does many times over, makes little junk.

local GLOBALS = { "time", "UnitFactionGroup", "C_Map" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-10s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local function Load(spots)
    local ns = { db = {} }
    ns.NewModule = function(name) local m = {} ns[name] = m return m end
    ns.Debug = function() end
    ns.RegisterCommand = function() end
    ns.Config = { Get = function() end, Set = function() end }
    for key, value in pairs(spots or {}) do ns[key] = value end
    assert(loadfile(lfs_cwd .. "/Logic/VendorPins.lua"))("Blackthornes_TS", ns)
    return ns
end

time = function() return 5000 end
UnitFactionGroup = function() return "Alliance", "Alliance" end
C_Map = nil

--------------------------------------------------------------------------------
print("1. the same answers")
--------------------------------------------------------------------------------

local PATTERN, PLANS, OTHER = 5001, 5002, 5003
local ns = Load({
    FOREVER_VENDOR_SPOTS = {
        [11] = { "Alliance Seller", 1453, 50, 50, "A", {}, { [PATTERN] = { gold = 500 } } },
        [12] = { "Horde Seller", 1454, 40, 40, "H", {}, { [PATTERN] = { gold = 400 } } },
        [13] = { "Goblin Seller", 1434, 30, 30, "", {}, { [PATTERN] = { gold = 600 }, [PLANS] = { gold = 9 } } },
        [14] = { "Plain Vendor", 1453, 60, 60, "A", { [2320] = true } },
    },
    FOREVER_TRAINER_SPOTS = {
        [21] = { "Smith Trainer", 1453, 55, 55, "A" },
    },
})
local pins = ns.VendorPins

local function Ids(list)
    local ids = {}
    for _, seller in ipairs(list) do ids[#ids + 1] = seller.npcID end
    table.sort(ids)
    return table.concat(ids, ",")
end

check("sellers of the player's side or neither", Ids(pins:RecipeSellers(PATTERN)), "11,13")
check("with what each asks", pins:RecipeSellers(PLANS)[1].gold, 9)
check("nobody sells an item no vendor has", #pins:RecipeSellers(OTHER), 0)
check("a vendor of materials alone sells no recipe", Ids(pins:RecipeSellers(2320)), "")

-- The save's own vendors are sorted out once a frame; these tests write
-- straight to the save, so each write starts a frame. (A window read by the
-- addon counts in the same frame: tools/test_vendorpins.lua.)
local frame, realGetTime = 100, GetTime
GetTime = function() return frame end

-- The account's own record of vendor 13 no longer has the plans: it wins.
frame = frame + 1
ns.db.vendorSpots = {
    [13] = { name = "Goblin Seller", mapID = 1434, x = 31, y = 31, side = "", items = {}, at = 4000,
        recipes = { [PATTERN] = { gold = 650 } } },
}
check("the account's own record wins", #pins:RecipeSellers(PLANS), 0)
local goblin
for _, seller in ipairs(pins:RecipeSellers(PATTERN)) do if seller.npcID == 13 then goblin = seller end end
check("with its own price", goblin and goblin.gold, 650)
check("seen most lately goes first", pins:RecipeSellers(PATTERN)[1].npcID, 13)

-- A vendor opened just now counts at once.
frame = frame + 1
ns.db.vendorSpots[30] = { name = "New Seller", mapID = 1453, x = 10, y = 10, side = "A", items = {}, at = 4900,
    recipes = { [OTHER] = { gold = 77 } } }
check("a vendor just seen counts at once", Ids(pins:RecipeSellers(OTHER)), "30")

local spot = pins:SeenAt("Alliance Seller")
check("a shipped vendor's spot", spot and spot.x, 50)
spot = pins:SeenAt("goblin seller")
check("any case, the account's own spot over it", spot and spot.x, 31)
spot = pins:SeenAt("Smith Trainer", nil, "trainer")
check("a trainer's spot", spot and spot.x, 55)
check("a trainer is not a vendor", pins:SeenAt("Smith Trainer"), nil)
frame = frame + 1
ns.db.trainerSpots = { [21] = { name = "Smith Trainer", mapID = 1453, x = 58, y = 59, side = "A", at = 4500 } }
spot = pins:SeenAt("Smith Trainer", nil, "trainer")
check("a trainer seen in game moves it", spot and spot.x, 58)
check("a name nobody has", pins:SeenAt("Nobody"), nil)

--------------------------------------------------------------------------------
print("2. no copy of every vendor to answer")
--------------------------------------------------------------------------------

do
    local own, reads = ns.db.vendorSpots, 0
    ns.db.vendorSpots = setmetatable({}, { __index = own })
    local record = setmetatable({}, { __index = function(_, key)
        if key == "recipes" then reads = reads + 1 return { [OTHER] = { gold = 5 } } end
        return ({ name = "Counted", mapID = 1, x = 1, y = 1, side = "", at = 1 })[key]
    end })
    ns.db.vendorSpots[99] = record
    frame = frame + 1
    for _ = 1, 50 do pins:RecipeSellers(PATTERN) end
    check("50 asks in a frame look through the save's vendors once", reads <= 2, true)
    ns.db.vendorSpots = own
    frame = frame + 1
end

local built = 0
local known = pins.Known
pins.Known = function(...) built = built + 1 return known(...) end
for _ = 1, 50 do
    pins:RecipeSellers(PATTERN)
    pins:SeenAt("Alliance Seller")
    pins:SeenAt("Smith Trainer", nil, "trainer")
end
check("RecipeSellers and SeenAt never build Known()", built, 0)
pins.Known = known

--------------------------------------------------------------------------------
print("3. the guard, on the shipped spots")
--------------------------------------------------------------------------------

do
    local shipped = {}
    assert(loadfile(lfs_cwd .. "/Data/ForeverVendorSpots.lua"))("Blackthornes_TS", shipped)
    local real = Load({ FOREVER_VENDOR_SPOTS = shipped.FOREVER_VENDOR_SPOTS,
        FOREVER_TRAINER_SPOTS = shipped.FOREVER_TRAINER_SPOTS }).VendorPins

    local items, vendors, trainers = {}, {}, {}
    for _, row in pairs(shipped.FOREVER_VENDOR_SPOTS) do
        vendors[#vendors + 1] = row[1]
        for itemID in pairs(row[7] or {}) do items[#items + 1] = itemID end
    end
    for _, row in pairs(shipped.FOREVER_TRAINER_SPOTS or {}) do trainers[#trainers + 1] = row[1] end
    check("the shipped spots list recipe sellers", #items > 100, true)

    -- One pass first, so the kept lookups are made before counting.
    real:RecipeSellers(items[1])
    real:SeenAt(vendors[1])
    real:SeenAt(trainers[1] or "x", nil, "trainer")

    -- Ten times over is about what one show of Learn Next asks.
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 10 do
        for _, itemID in ipairs(items) do real:RecipeSellers(itemID) end
        for _, name in ipairs(vendors) do real:SeenAt(name) end
        for _, name in ipairs(trainers) do real:SeenAt(name, nil, "trainer") end
    end
    local junk = collectgarbage("count") - before
    collectgarbage("restart")
    -- Before the fix this made about 390 MB; now about 3 MB.
    check("ten passes make under 8 MB of junk", junk < 8 * 1024, true)
    print(string.format("  (%.1f MB)", junk / 1024))
end

for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
print(("%d passed, %d failed"):format(passed, failed))
GetTime = realGetTime
assert(failed == 0, "Learn Next speed checks failed")
