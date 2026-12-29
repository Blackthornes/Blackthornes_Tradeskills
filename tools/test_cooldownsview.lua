-- The Characters tab's Cooldowns page, walked in the whole addon
-- (tools/fullgame.lua) with a made-up save.
--
-- What must hold:
--   1. Ready ones come first, the character playing ahead of the rest, then
--      the shortest wait. A forgotten character and another account's are
--      not listed. Crafts that share a cooldown are one row.
--   2. Search finds a cooldown or a character; a search with no match says
--      so, and Clear Search brings the list back.
--   3. Headings sort; ready ones keep their own order in Time Left.
--   4. The times count down by themselves, writing only the time cells. One
--      that comes ready moves to the top. Nothing runs while it is hidden.
--   5. A cast while the page shows draws it again, once for a burst.
--   6. A cooldown the game won't give (in a dungeon) keeps its saved time.
--   7. With nothing saved the page says what to do, with no search box.
--   8. Dedicated Study, a Legacy perk, has a row by its own spell icon for a
--      character that has it. Opening the page finds one just learned.
--   9. The words are translated, and long times fit before the icon.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")

local passed, failed = 0, 0
local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-66s %-8s %s", label, tostring(got), ok and "ok" or
        ("WRONG, wanted " .. tostring(want))))
end

local ME, ANA, BEN, GONE, LINKED = "Player-1-00000001", "Player-1-0000000A", "Player-1-0000000B",
    "Player-1-0000000C", "Player-1-0000000D"
local HOUR, DAY = 3600, 86400
-- The fake clock at login.
local START = 1796300000 + 1000

local function Start(opts)
    opts = opts or {}
    local db, items, slots = Full.Save({ recipes = 5, items = 20 })
    local characters = db.characters
    characters[ANA] = { guid = ANA, name = "Ana Oakley", realm = "Test Realm", faction = "Horde",
        classFile = "MAGE", recipes = {} }
    characters[BEN] = { guid = BEN, name = "Ben Ashford", realm = "Test Realm", faction = "Horde", recipes = {} }
    characters[LINKED] = { guid = LINKED, name = "Lin Ked", realm = "Test Realm", linkedFrom = "x", recipes = {} }
    if not opts.none then
        local function Wait(id, name, left)
            return { name = name, recipeID = id, readyAt = START + left, told = START + left, seen = true }
        end
        db.professionCooldowns = {
            [ME] = { ["spell:18560"] = Wait(18560, "Mooncloth", -HOUR),
                ["spell:11479"] = Wait(11479, "Transmute: Iron to Gold", 40 * 60 + 30) },
            [ANA] = { ["spell:17187"] = Wait(17187, "Transmute: Arcanite", -5 * HOUR),
                ["spell:17559"] = Wait(17559, "Transmute: Air to Fire", -6 * HOUR),
                ["item:15846"] = { name = "Salt Shaker", itemID = 15846, readyAt = START + 2 * HOUR + 60,
                    told = START + 2 * HOUR + 60 } },
            [BEN] = { ["spell:18560"] = Wait(18560, "Mooncloth", DAY + 9 * HOUR) },
            [GONE] = { ["spell:18560"] = Wait(18560, "Mooncloth", -1) },
            [LINKED] = { ["spell:18560"] = Wait(18560, "Mooncloth", -1) },
        }
    end
    db.whatsNewPopup, db.welcomeSeen = false, true
    local game = Full.New({ db = db, items = items, slots = slots, locale = opts.locale })
    -- Seconds left on each spell; "secret" raises when touched, as in a dungeon.
    game.cooling = {}
    game.env.C_Spell = {
        GetSpellCooldown = function(id)
            local left = game.cooling[id]
            if left == "secret" then
                local function Raise() error("secret value") end
                local secret = setmetatable({}, { __eq = Raise, __lt = Raise, __le = Raise, __sub = Raise, __add = Raise })
                return { startTime = secret, duration = secret }
            end
            if not left then return { startTime = 0, duration = 0 } end
            return { startTime = game.now, duration = left }
        end,
        GetSpellTexture = function(id) return id end,
    }
    game:Login()
    game.ns.UI:Show()
    game.ns.UI:SelectTab("characters")
    game.ns.CharactersTab.ShowView("cooldowns")
    game.view = game.ns.CooldownsView
    -- The list is as tall as the window makes it, which this fake can't lay out.
    game.view._widgets.list:SetHeight(26 * 12)
    game.view.Refresh()
    return game, game.ns
end

local function Rows(view, field)
    local out = {}
    for _, row in ipairs(view._widgets.list.rows) do
        if row.data then out[#out + 1] = row[field]:GetText() end
    end
    return table.concat(out, ", ")
end

print("1. the order")
local game, ns = Start()
local View = game.view
local widgets = View._widgets
check("every file loads", #game.loadFailed, 0)
check("who", Rows(View, "who"), "Tester (you), Ana Oakley, Tester (you), Ana Oakley, Ben Ashford")
check("what", Rows(View, "name"), "Mooncloth, Transmute, Transmute: Iron to Gold, Salt Shaker, Mooncloth")
check("how long", Rows(View, "time"), "Ready, Ready, 40m, 2h 0m, 1d 8h")
check("shared transmutes wear one icon, the lowest spell's", widgets.list.data[2].spell, 17187)
check("no message over a full list", widgets.empty:IsShown(), false)

print("2. search")
widgets.search:SetText("ana")
View._state.search = "ana"
View.Refresh()
check("a character", Rows(View, "name"), "Transmute, Salt Shaker")
View._state.search = "moon"
View.Refresh()
check("a cooldown", Rows(View, "who"), "Tester (you), Ben Ashford")
View._state.search = "zzz"
View.Refresh()
check("no match says so", widgets.empty:IsShown() and widgets.empty:GetText(), "Nothing matches that search.")
check("with a button to clear it", widgets.empty.emptyButton:IsShown(), true)
check("and the box stays", widgets.search:IsShown(), true)
View._state.search = ""
View.Refresh()
check("cleared, the list is back", #widgets.list.data, 5)
check("and the button gone", widgets.empty.emptyButton:IsShown(), false)

print("3. headings")
local function Click(key)
    local button = widgets.sorter.buttons[key]
    button:GetScript("OnClick")(button)
end
Click("who")
check("by character, A to Z", Rows(View, "who"), "Ana Oakley, Ana Oakley, Ben Ashford, Tester (you), Tester (you)")
Click("time")
check("by time, longest first, ready in their own order", Rows(View, "who"),
    "Ben Ashford, Ana Oakley, Tester (you), Tester (you), Ana Oakley")
Click("time")
Click("time")
check("a third click goes back", Rows(View, "time"), "Ready, Ready, 40m, 2h 0m, 1d 8h")

print("4. counting down")
local placed = 0
local SetData = widgets.list.SetData
widgets.list.SetData = function(...) placed = placed + 1 return SetData(...) end
game:Frames(60, 1)
check("a minute on, the times moved", Rows(View, "time"), "Ready, Ready, 39m, 1h 59m, 1d 8h")
check("and the list was not drawn again", placed, 0)
game:Frames(38 * 60 + 50, 1)
check("the last minute", Rows(View, "time"), "Ready, Ready, under a minute, 1h 21m, 1d 8h")
check("still no list drawn", placed, 0)
game:Frames(40, 1)
check("ready, it joins the top", Rows(View, "name"), "Mooncloth, Transmute: Iron to Gold, Transmute, Salt Shaker, Mooncloth")
check("drawn once for it", placed, 1)

ns.CharactersTab.ShowView("bank")
placed = 0
local ticks, Tick = 0, View.Tick
View.Tick = function(...) ticks = ticks + 1 return Tick(...) end
game:Frames(600, 1)
check("on another page it stops after one look", ticks, 1)
check("and draws nothing", placed, 0)
View.Tick = Tick
ns.CharactersTab.ShowView("cooldowns")
check("and is right when shown again", Rows(View, "time"), "Ready, Ready, Ready, 1h 10m, 1d 8h")
-- The window shut and shown again. The game then runs the page's OnShow;
-- this fake runs only the window's own.
ns.UI.window:Hide()
game:Frames(600, 1)
ns.UI.window:Show()
widgets.list:GetParent():GetScript("OnShow")(widgets.list:GetParent())
check("a window shown again counts on", Rows(View, "time"), "Ready, Ready, Ready, 1h 0m, 1d 7h")

print("5. a cast")
placed = 0
game.cooling[18560] = 4 * DAY
ns.db.characters[ME].recipes[18560] = { recipeID = 18560, name = "Mooncloth" }
ns.Cooldowns:OnCast(18560)
ns.Cooldowns:OnCast(18560)
game:Frames(4, 0.5)
check("a used one goes to its place", Rows(View, "who"),
    "Tester (you), Ana Oakley, Ana Oakley, Ben Ashford, Tester (you)")
check("drawn once", placed, 1)

print("6. a dungeon")
local kept = ns.db.professionCooldowns[ME]["spell:18560"].readyAt
game.cooling[18560] = "secret"
ns.Cooldowns:Read()
View.Refresh()
check("the saved time stays", ns.db.professionCooldowns[ME]["spell:18560"].readyAt, kept)
check("and shows", Rows(View, "time"), "Ready, Ready, 1h 0m, 1d 7h, 3d 23h")
check("nothing raised along the way", #game.errors, 0)
for _, err in ipairs(game.errors) do print(err) end

print("7. nothing saved")
local bare = Start({ none = true })
local empty = bare.view._widgets
check("it says what to do", empty.empty:IsShown() and empty.empty:GetText(),
    "No cooldowns saved yet. Open each character's professions once.")
check("no box or headings over nothing", empty.search:IsShown() or empty.headings:IsShown(), false)
check("and no button", rawget(empty.empty, "emptyButton") ~= nil and empty.empty.emptyButton:IsShown(), false)
check("no errors", #bare.errors, 0)

print("8. Dedicated Study")
local study = Start()
study.cooling[1225469] = 82800
check("no row without the perk", Rows(study.view, "name"):find("Dedicated Study", 1, true), nil)
rawset(study.env, "IsPlayerSpell", function(id) return id == 1225469 end)
local page = study.view._widgets.list:GetParent()
page:GetScript("OnShow")(page)
study:Frames(4, 0.5)
check("a row with it", Rows(study.view, "name"),
    "Mooncloth, Transmute, Transmute: Iron to Gold, Salt Shaker, Dedicated Study, Mooncloth")
check("counting down", study.view._widgets.list.data[5].spell == 1225469 and Rows(study.view, "time"),
    "Ready, Ready, 40m, 2h 0m, 22h 59m, 1d 8h")
check("no errors", #study.errors, 0)

print("9. other languages")
for _, locale in ipairs({ "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    local there, tns = Start({ locale = locale })
    local L, state = tns.L, there.view._state
    local english = 0
    for _, key in ipairs({ "TIME LEFT", "COOLDOWN", "No cooldowns saved yet. Open each character's professions once." }) do
        if L[key] == key then english = english + 1 end
    end
    check(locale .. ": every word translated", english, 0)
    -- The fake game counts six points a byte.
    check(locale .. ": the longest time ends before the icon",
        14 + #L["under a minute"] * 6 < state.iconX and state.iconX < state.nameX and state.nameX < state.whoX, true)
    check(locale .. ": no errors", #there.errors, 0)
end

print(string.format("%d passed, %d failed", passed, failed))
assert(failed == 0, failed .. " check(s) failed")
