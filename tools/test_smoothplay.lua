-- Hitches found with the whole addon loaded and a big save (2026-12-04).
-- Each was a list worked out whole in one frame for something the player
-- did not click. Walked here in the whole addon (tools/fullgame.lua) with a
-- made-up save, counting work instead of timing it: each recipe ranked,
-- row built or item looked at takes 1 ms on the game's clock, and the
-- frame workers stop at 4. The old code's numbers are beside each check.
--
--   1. Logging in ranked the Profit and Level Up lists with the window
--      shut. Now nothing is ranked until a tab shows.
--   2. The first pick of Profit, Level Up or Disenchanting worked the list
--      out in one frame. Now over frames, under "Working it out...".
--   3. With Profit or Level Up up, every loot or coin picked up ranked
--      the whole list again in one frame. Now over frames, old rows kept.
--   4. Level Up built Learn next's rows in one frame at the end of each
--      redraw. Now with the rest, a few a frame.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end
local function atMost(label, got, limit)
    local ok = type(got) == "number" and got <= limit
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-62s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(limit) .. " or less")))
end

local RECIPES, ITEMS = 120, 600
-- A worker's limit is 4 ms and it finishes the item it is on.
local FRAME = 5

local db, items, slots = Full.Save({ recipes = RECIPES, items = ITEMS })
local game = Full.New({ db = db, items = items, slots = slots })
local ns = game.ns
check("every file loads", #game.loadFailed, 0)

game:Cost(ns.Profit, "RankOne", 1)
game:Cost(ns.LevelUp, "RankOne", 1)
game:Cost(ns.LearnNext, "BuildRow", 1)
game:Cost(ns.Disenchant, "AuctionRowStep", 1)

local function Loot()
    game.slots[1].stackCount = game.slots[1].stackCount + 1
    game:Fire("BAG_UPDATE", 0)
    game:Fire("BAG_UPDATE_DELAYED")
end
local function Coins()
    game.money = game.money + 300
    game:Fire("PLAYER_MONEY")
end
--- Run what follows fn for four seconds: the dearest frame, and the work.
local function After(fn)
    game:Mark()
    local spent = fn and game:Do(fn) or 0
    game:Frames(240)
    local worst = game:Worst()
    local total = spent
    for _, cost in ipairs(game.frames) do total = total + cost end
    return math.max(spent, worst), total
end

print("1. logging in works no list out")
game:Login()
check("no recipe ranked with the window shut (was 240)", game.loginCost, 0)
atMost("nor in the seconds after", (After()), 0)

print("2. the first pick of a tab builds over frames")
local UI = ns.UI
local worst, total = After(function() UI:Show(); UI:SelectTab("profit") end)
atMost("Profit's first pick, the dearest frame (was 120)", worst, FRAME)
check("every recipe ranked all the same", total >= RECIPES, true)
check("and listed", #ns.Profit:GetRanked({}) > 0, true)

worst, total = After(function() UI:SelectTab("levelup") end)
atMost("Level Up's first pick (was 120 and more)", worst, FRAME)
check("every recipe ranked all the same", total >= RECIPES, true)

worst, total = After(function() UI:SelectTab("disenchanting") end)
atMost("Disenchanting's first pick (was 600)", worst, FRAME)
check("every priced item looked at all the same", total >= ITEMS, true)

print("3. loot and coins with a list up")
for _, key in ipairs({ "profit", "levelup" }) do
    After(function() UI:SelectTab(key) end)
    worst, total = After(Coins)
    atMost(key .. ": coins picked up (was 120 and more)", worst, FRAME)
    worst, total = After(Loot)
    atMost(key .. ": an item looted (was 120 and more)", worst, FRAME)
    check(key .. ": and the list is worked out again", total >= RECIPES, true)
end

print("4. Learn next's rows on the Level Up tab")
local learnRows = #ns.LearnNext:GetRows({ skills = { [197] = 200 }, anyWay = true })
check("the made-up tailor has recipes to learn", learnRows > 20, true)
After(function() UI:SelectTab("levelup") end)
worst, total = After(Loot)
atMost("built a few a frame (was " .. learnRows .. " in the last frame)", worst, FRAME)
check("every one of them built", total >= RECIPES + learnRows, true)
-- In steps or at once, the same rows in the same order.
local function Names(rows)
    local names = {}
    for index, row in ipairs(rows) do names[index] = tostring(row.recipeID) end
    return table.concat(names, ",")
end
local opts = { skills = { [197] = 200 }, anyWay = true }
local steps = ns.LearnNext:BeginRows(opts)
for _, record in ipairs(steps.items) do ns.LearnNext:RowOne(steps, record) end
check("in steps or at once, the same rows",
    Names(ns.LearnNext:FinishRows(steps)) == Names(ns.LearnNext:GetRows(opts)), true)

check("no error on the way", #game.errors, 0)
if game.errors[1] then print("  " .. tostring(game.errors[1])) end

print("")
print(("smooth play: %d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " smooth play check(s) failed", 0) end
