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
--      The end of a fight did it twice (2026-12-30). Now once, over frames.
--      The craft and Disenchant buttons still come back after it.
--   4. Level Up built Learn next's rows in one frame at the end of each
--      redraw. Now with the rest, a few a frame.
--   5. At the mailbox every paid sale walked the whole ledger on every
--      reading, the names were folded again after, and each sale not yet
--      named walked every recipe. Now only while a sale's gold is held,
--      and the crafted names are read once a frame.
--   6. Every draw of the Settings tab sized the whole save, a few ms of
--      every frame for seconds. Now only with the Data page up.
--   7. The first pick of Prices built a row for every priced item in one
--      frame. Now over frames (tools/test_tabstall.lua counts the rows).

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

-- A ledger of old sales, and twenty paid sales in the box that no item
-- the client holds is named for.
local MAILS = 20
local entries, inbox = {}, {}
for index = 1, 400 do
    entries[index] = { t = 1796300000 - index * 60, kind = "sold", who = "Player-1-00000001",
        name = "Thing " .. (index % 50 + 1), itemID = 1001 + index % 50, net = 100 + index, gross = 110 + index }
end
db.mailLedger = { ["Test Realm-Horde"] = { entries = entries, seen = {} } }
for index = 1, MAILS do
    inbox[index] = { sender = "Horde Auction House", subject = "Auction successful: Mystery " .. index,
        money = 900 + index, invoice = { name = "Mystery " .. index, bid = 1000 + index, cut = 100 } }
end

local game = Full.New({ db = db, items = items, slots = slots, inbox = inbox })
local ns = game.ns

-- The lists as the tabs make them, with the rows each was last given, so a
-- row can be clicked below.
local lists = {}
do
    local Create = ns.Widgets.CreateScrollList
    ns.Widgets.CreateScrollList = function(parent, config, ...)
        local list = Create(parent, config, ...)
        local made = { list = list, config = config, rows = {} }
        lists[#lists + 1] = made
        local SetData = list.SetData
        list.SetData = function(self, rows, ...)
            made.rows = rows
            return SetData(self, rows, ...)
        end
        return list
    end
end
check("every file loads", #game.loadFailed, 0)

-- How often the whole save is sized.
local measures = 0
do
    local Measure = ns.TidyUp.Measure
    ns.TidyUp.Measure = function(...)
        measures = measures + 1
        return Measure(...)
    end
end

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
    -- Two modules each redrew the tab as a fight ended (2026-12-30).
    local once = total
    worst, total = After(function() game:Fire("PLAYER_REGEN_ENABLED") end)
    atMost(key .. ": a fight ends (was 240 and more)", worst, FRAME)
    check(key .. ": and the list is worked out once", total, once)
end

print("3b. the buttons a fight takes away come back after it")
do
    local fighting = false
    game.env.InCombatLockdown = function() return fighting end
    game.env.IsPlayerSpell = function() return true end
    local IsDisenchantable = ns.Disenchant.IsDisenchantable
    ns.Disenchant.IsDisenchantable = function() return true end

    --- Click the row of this recipe in the list on screen.
    local function Click(recipeID)
        for _, made in ipairs(lists) do
            if made.config.onClick and made.list:IsVisible() then
                for _, row in ipairs(made.rows) do
                    if row.recipeID == recipeID then
                        made.config.onClick(row, nil, "LeftButton")
                        return true
                    end
                end
            end
        end
        return false
    end
    --- A fight with loot in it, which redraws the tab while it is locked.
    local function Fight()
        game:Fire("PLAYER_REGEN_DISABLED")
        fighting = true
        After(Loot)
        fighting = false
    end

    -- Craft 1 is made from Thing 1, which the bags hold.
    local opener, opens = ns.ProfessionOpener, { name = "Tailoring", spell = "Tailoring" }
    local ProfessionFor, WindowShowsRecipe = opener.ProfessionFor, opener.WindowShowsRecipe
    opener.ProfessionFor = function() return opens end
    opener.WindowShowsRecipe = function() return false end
    After(function() UI:SelectTab("levelup") end)
    check("a Level Up row is picked", Click(50001), true)
    check("its Open button is set", opener:IsArmed(), true)
    Fight()
    check("gone in the fight", opener:IsArmed(), false)
    game:Fire("PLAYER_REGEN_ENABLED")
    check("back as the fight ends, before the list is done", opener:IsArmed(), true)
    After()
    check("and still there after", opener:IsArmed(), true)
    opener.ProfessionFor, opener.WindowShowsRecipe = ProfessionFor, WindowShowsRecipe

    -- What Craft 1 makes, in the bags to be disenchanted.
    local held = game.slots[2].itemID
    game.slots[2].itemID = 1000 + ITEMS - 1
    local disenchanter = ns.Disenchanter
    local function Set() return disenchanter.overlay ~= nil and disenchanter.overlay:IsShown() end
    After(function() UI:SelectTab("profit") end)
    check("a Profit row is picked", Click(50001), true)
    check("its Disenchant button is set", Set(), true)
    Fight()
    check("gone in the fight", Set(), false)
    After(function() game:Fire("PLAYER_REGEN_ENABLED") end)
    check("back once the list is worked out", Set(), true)

    game.slots[2].itemID = held
    ns.Disenchant.IsDisenchantable = IsDisenchantable
    game.env.IsPlayerSpell = nil
    After(Loot)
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

print("5. the mailbox")
game:Cost(ns.Mail, "SettleHeldSale", 1)
game:Cost(ns.Mail, "FoldNamedSales", 1)
game:Cost(ns.Recipes, "GetAccountWideOutputs", 1)
UI:Hide()
worst, total = After(function()
    game.env.MailFrame:Show()
    game:Fire("MAIL_SHOW")
    game:Fire("MAIL_INBOX_UPDATE")
end)
check("every sale in the box is written down", #ns.Mail:GetLedger().entries, 400 + MAILS)
atMost("the recipes walked once for their names, and one fold (was 82)", total, 2)
worst, total = After(function() game:Fire("MAIL_INBOX_UPDATE") end)
check("the box read again, nothing new: no ledger walk, no fold (was 41)", total, 0)
check("nothing written twice", #ns.Mail:GetLedger().entries, 400 + MAILS)
local ledger = ns.Mail:GetLedger()
check("no sale is held", ns.Mail.AnyHeldSale(ledger, {}), false)
ledger.entries[#ledger.entries].estimated = true
check("one held is seen, so it can be settled", ns.Mail.AnyHeldSale(ledger, {}), true)
ledger.entries[#ledger.entries].estimated = nil
-- The kept name index reads only what was added, and gives what a fresh
-- one gives.
local kept = ns.Mail:NameIndex()
check("the name index is kept", ns.Mail:NameIndex() == kept, true)
ledger.entries[#ledger.entries + 1] = { t = 1796300000, kind = "sold", name = "Brand New", itemID = 1234, net = 1 }
check("a sale added at the end is in it", ns.Mail:NameIndex()["Brand New"], 1234)
check("with the ones before", ns.Mail:NameIndex()["Thing 7"] ~= nil, true)
table.remove(ledger.entries, 1)
check("a ledger trimmed at the front starts it afresh", ns.Mail:NameIndex() ~= kept, true)
check("still naming the new sale", ns.Mail:NameIndex()["Brand New"], 1234)

print("6. Settings sizes the save only on its Data page")
game.env.MailFrame:Hide()
game:Fire("MAIL_CLOSED")
check("not at login, nor on any tab so far (was at every draw)", measures, 0)
-- Settings is the one Settings window (UI/OneSettings.lua, 2026-12-04).
After(function() UI:Show(); UI:OpenSettings("pricing") end)
check("not with Settings up on another page", measures, 0)
After(function() UI:OpenSettings("data") end)
check("with the Data page up, once", measures, 1)
check("and the size is worked out", type(ns.TidyUp.bytes), "number")

check("no error on the way", #game.errors, 0)
if game.errors[1] then print("  " .. tostring(game.errors[1])) end

print("")
print(("smooth play: %d passed, %d failed"):format(passed, failed))
if failed > 0 then error(failed .. " smooth play check(s) failed", 0) end
