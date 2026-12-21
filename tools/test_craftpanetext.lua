-- How the craft pane's words fit the room they have, outside WoW.
--
-- What must hold:
--   1. A row says how many are queued once. At the Keep in stock limit the
--      stock already says "2 queued", and the line said "queued 2" as well.
--   2. A detail line too long for its row drops the queued count first (the
--      box beside the name shows it), then coins off the amount. Its end is
--      never cut off.
--   3. The queue total keeps its warning that some crafts have no price: a *
--      on the line, and what it means on the hover.
--   4. A shopping line names the character holding a material by the short
--      name, and says "on an alt" when even that has no room.
--   5. A shopping line shows the plain name in its rarity colour, and grey
--      once you have it all (no link, whose own colour would show over it).
--   6. Materials waiting in the mailbox read "in mail".

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
local GLOBALS = { "CreateFrame", "C_TradeSkillUI", "C_Item", "ITEM_QUALITY_COLORS" }
local saved = {}
for _, key in ipairs(GLOBALS) do saved[key] = _G[key] end

local function noop() end

-- Six pixels a character, colour codes left out as the game leaves them out.
local function Measure(text)
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
    return #plain * 6
end

-- The words alone, as the player reads them.
local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Frames and labels whose methods do nothing unless named here. A label is
-- `room` wide; 0 is one not laid out yet.
local function NewFrame()
    local f = { text = "", room = 0 }
    setmetatable(f, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
    f.SetText = function(self, text) self.text = text end
    f.GetWidth = function(self) return self.room end
    f.GetStringWidth = function(self) return Measure(self.text) end
    -- The colour's name stands in for the colour (see Theme.Unpack below).
    f.SetTextColor = function(self, colour) self.colour = colour end
    return f
end

CreateFrame = function() return NewFrame() end
C_TradeSkillUI = nil

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.COLORS = setmetatable({ warn = "ffe8c25a" }, { __index = function() return "ffffffff" end })
ns.RegisterCommand, ns.RegisterEvent = noop, noop
ns.Print, ns.Warn, ns.Debug = noop, noop, noop

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
local Util = ns.Util

ns.Theme = { Unpack = function(key) return key end, SetItemIcon = noop, SetMark = noop }
ns.Widgets = {}

local CraftPanel
do
    local realNew = ns.NewModule
    ns.NewModule = function(name) local m = realNew(name); CraftPanel = m; return m end
    assert(loadfile(lfs_cwd .. "/UI/CraftPanel.lua"))("Blackthornes_TS", ns)
    ns.NewModule = realNew
end

ns.Config = { Get = function() return nil end, GetCharacterKey = function() return "Player-1-ME" end }
ns.Crafting = { IsBusy = function() return false end, GetReadiness = function() return true end }

local passed, failed = 0, 0

local function check(label, got, want)
    local ok = got == want
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(string.format("  %-58s %s", label, ok and "ok" or
        ("WRONG\n      got    " .. tostring(got) .. "\n      wanted " .. tostring(want))))
end

local function Count(text, word)
    local _, found = text:gsub(word, "")
    return found
end

print("the detail line under a craft")

local function CraftRow(room)
    local row = NewFrame()
    row.name, row.detail, row.icon, row.mark = NewFrame(), NewFrame(), NewFrame(), NewFrame()
    row.profit = NewFrame()
    row.quantity, row.craft, row.add, row.remove = NewFrame(), NewFrame(), NewFrame(), NewFrame()
    row.quantity.editBox = NewFrame()
    row.detail.room = room
    return row
end

-- 12g 34s 56c a craft.
local function CraftLine(fields)
    local line = { recipeID = 101, name = "Copper Chain Belt", outputItemID = 2853,
        priceable = true, profit = 123456, craftable = 3, queued = 0, stock = 0 }
    for key, value in pairs(fields) do line[key] = value end
    return line
end

-- The profit leads on the name line; the line under it is a short
-- sentence (2026-12-04).
do
    local row = CraftRow(1000)
    CraftPanel._UpdateRow(row, CraftLine({ queued = 2, stock = 3, postLimit = 5,
        atPostLimit = true, queuedElsewhere = 2 }))
    check("at the limit, the queued count is said once",
        Plain(row.detail.text), "Can make 3, have 3, 2 queued, limit 5")
    check("just once", Count(Plain(row.detail.text), "queued"), 1)

    local line = CraftLine({ queued = 3, stock = 2, postLimit = 5 })
    local full = "Can make 3, have 2 of 5, queued 3"
    local noQueued = "Can make 3, have 2 of 5"

    CraftPanel._UpdateRow(row, line)
    check("with room, the whole line", Plain(row.detail.text), full)
    check("no dots between the parts", row.detail.text:find("·", 1, true), nil)
    check("the profit leads beside the name", Plain(row.profit.text), "12g 34s 56c")
    -- Asked 2026-10-18: a craft that makes money shows its amount
    -- in green, and only the amount.
    -- A player asked (2026-12-12): the numbers green, the coin letters in
    -- their own gold, silver and copper, as on the Reagents list.
    check("the profit's numbers are drawn in green",
        row.profit.text:find("|c" .. ns.COLORS.profit .. "12|r", 1, true) ~= nil, true)
    check("the g, s and c keep their coin colours",
        row.profit.text:find("|cffffd700g|r", 1, true) ~= nil
        and row.profit.text:find("|cffc7c7cfs|r", 1, true) ~= nil
        and row.profit.text:find("|cffeda55fc|r", 1, true) ~= nil, true)

    row.detail.room = Measure(noQueued)
    CraftPanel._UpdateRow(row, line)
    check("a little short, the queued count goes first", Plain(row.detail.text), noQueued)

    row.detail.room = 0
    CraftPanel._UpdateRow(row, line)
    check("a row not laid out yet gets the whole line", Plain(row.detail.text), full)

    CraftPanel._UpdateRow(row, CraftLine({ priceable = false, soulbound = true, craftable = 0 }))
    check("no price: the reason starts the sentence", Plain(row.detail.text), "Soulbound, no materials")
    check("and nothing beside the name", row.profit.text, "")
end

-- A craft with some of its materials said "No materials" (2026-12-21):
-- Boiled Clams with 32 Clam Meat and no Spring Water. The row says how many
-- of its materials you have and names what is missing; "No materials" is
-- kept for a craft you hold none of.
do
    local WATER = { itemID = 159, name = "Refreshing Spring Water" }
    local MEAT = { itemID = 7974, name = "Clam Meat" }
    local row = CraftRow(1000)
    local line = CraftLine({ name = "Boiled Clams", craftable = 0, stock = 1,
        materials = { held = 1, total = 2, missing = { WATER } } })

    CraftPanel._UpdateRow(row, line)
    check("some held: how many, and what is missing", Plain(row.detail.text),
        "Have 1, 1 of 2 materials, missing Refreshing Spring Water")
    check("never says no materials", Count(Plain(row.detail.text), "No materials"), 0)

    local short = "Have 1, missing Refreshing Spring Water"
    row.detail.room = Measure(short)
    CraftPanel._UpdateRow(row, line)
    check("a little short, the count goes first", Plain(row.detail.text), short)

    row.detail.room = Measure("Have 1, 1 of 2 materials")
    CraftPanel._UpdateRow(row, line)
    check("shorter still, the count without the name", Plain(row.detail.text), "Have 1, 1 of 2 materials")

    row.detail.room = Measure("1 of 2 materials")
    CraftPanel._UpdateRow(row, line)
    check("narrowest, the stock goes too", Plain(row.detail.text), "1 of 2 materials")

    row.detail.room = 1000
    line.materials = { held = 1, total = 3, missing = { WATER, MEAT } }
    CraftPanel._UpdateRow(row, line)
    check("two missing: the first named, the rest counted", Plain(row.detail.text),
        "Have 1, 1 of 3 materials, missing Refreshing Spring Water and 1 more")

    line.materials = { held = 0, total = 2, missing = { WATER, MEAT } }
    CraftPanel._UpdateRow(row, line)
    check("none held: no materials", Plain(row.detail.text), "No materials, have 1")

    line.materials = { held = 0, total = 2, missing = { { itemID = 159, have = 1, need = 2,
        name = "Refreshing Spring Water" }, MEAT } }
    CraftPanel._UpdateRow(row, line)
    check("some of a short one counts as having some", Plain(row.detail.text),
        "Have 1, 0 of 2 materials, missing Refreshing Spring Water and 1 more")

    line.materials = nil
    CraftPanel._UpdateRow(row, line)
    check("not known: no materials, as before", Plain(row.detail.text), "No materials, have 1")
end

-- Where the profit is counted (AH, vendor, disenchant) is on the hover,
-- not the row.
do
    local savedProfit = ns.Profit
    ns.Profit = { WAY_LABELS = { auction = "AH", vendor = "Vendor", disenchant = "DE" } }
    local row = CraftRow(1000)
    CraftPanel._UpdateRow(row, CraftLine({ via = "disenchant" }))
    check("a disenchant leaves the row alone", Plain(row.detail.text), "Can make 3")
    CraftPanel._UpdateRow(row, CraftLine({ via = "vendor", profit = -300 }))
    check("a loss shows in red beside the name",
        row.profit.text:find("|c" .. ns.COLORS.loss .. "3|r", 1, true) ~= nil, true)
    check("its s keeps the silver colour",
        row.profit.text:find("|cffc7c7cfs|r", 1, true) ~= nil, true)
    ns.Profit = savedProfit
end

print("")
print("the queue total along the bottom")

do
    local totals = { crafts = 4, profit = 123456, priceable = false }
    ns.Queue = { Count = function() return 4 end, GetTotals = function() return totals end }
    CraftPanel.summary = NewFrame()
    CraftPanel.summary.room = 1000

    CraftPanel:UpdateSummary()
    check("some crafts unpriced: a * after the profit",
        Plain(CraftPanel.summary.text), "4 queued. Profit: 12g 34s 56c*")
    check("and the hover says what it means", CraftPanel.summaryNote,
        "Some queued crafts have no price, so this profit leaves them out.")

    CraftPanel.summary.room = Measure("4 queued. Profit: 12g 35s*")
    CraftPanel:UpdateSummary()
    check("too long for the line: coins go, the * stays",
        Plain(CraftPanel.summary.text), "4 queued. Profit: 12g 35s*")

    totals.priceable = true
    CraftPanel.summary.room = 1000
    CraftPanel:UpdateSummary()
    check("every craft priced: no *", Plain(CraftPanel.summary.text), "4 queued. Profit: 12g 34s 56c")
    check("the total's g, s and c keep their coin colours",
        CraftPanel.summary.text:find("|cffffd700g|r", 1, true) ~= nil
        and CraftPanel.summary.text:find("|cffc7c7cfs|r", 1, true) ~= nil
        and CraftPanel.summary.text:find("|cffeda55fc|r", 1, true) ~= nil, true)
    check("and nothing on the hover", CraftPanel.summaryNote, nil)
end

print("")
print("the shopping list")

local CLOTH, BOLT = 2589, 2996
local LINKS = {
    [CLOTH] = "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r",
    [BOLT] = "|cnIQ1:|Hitem:2996::::::::|h[Bolt of Linen Cloth]|h|r",
}
Util.GetItemLabel = function(itemID) return LINKS[itemID] end
local NAMES = { [CLOTH] = "Linen Cloth", [BOLT] = "Bolt of Linen Cloth" }
-- Linen is white, the bolt green, as the client has them.
ITEM_QUALITY_COLORS = { [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.1, g = 1, b = 0 } }
C_Item = { GetItemInfo = function(itemID)
    return NAMES[itemID], LINKS[itemID], itemID == BOLT and 2 or 1
end }

ns.db = { characters = {
    ["Player-1-ME"] = { inventory = {} },
    ["Player-1-ALT"] = { inventory = { [CLOTH] = 40 } },
} }
ns.Recipes = {
    GetCharacterName = function(_, key) return key == "Player-1-ALT" and "Bob Ashbringer" or "Me" end,
    GetShortCharacterName = function(_, key) return key == "Player-1-ALT" and "Bob" or "Me" end,
}

local function ShoppingRow(room)
    local row = NewFrame()
    row.name, row.icon, row.count, row.tag = NewFrame(), NewFrame(), NewFrame(), NewFrame()
    row.bar = NewFrame()
    row.bar.Set = noop
    local function Points(frame)
        frame.points = {}
        frame.SetPoint = function(self, point, _, _, _, y) self.points[point] = y end
    end
    Points(row.bar)
    Points(row.tag)
    row.tag.room = room
    return row
end

do
    check("another character is named by the short name", (CraftPanel:AltHolder(CLOTH)), "Bob")

    local row = ShoppingRow(1000)
    local onAlt = { itemID = CLOTH, needed = 30, have = 0, shortfall = 30, estimatedCost = 300 }
    CraftPanel.UpdateShoppingRow(row, onAlt)
    check("so the tag reads", row.tag.text, "on Bob")

    row.tag.room = Measure("on Bob") - 1
    CraftPanel.UpdateShoppingRow(row, onAlt)
    check("with no room for the name, on an alt", row.tag.text, "on an alt")

    local toBuy = { itemID = BOLT, needed = 3, have = 0, shortfall = 3, estimatedCost = 123456 }
    row.tag.room = 1000
    CraftPanel.UpdateShoppingRow(row, toBuy)
    check("a cost with room for every coin", Util.Uncolored(row.tag.text), "12g 34s 56c")

    row.tag.room = Measure("12g 35s")
    CraftPanel.UpdateShoppingRow(row, toBuy)
    check("and with less room, fewer", Util.Uncolored(row.tag.text), "12g 35s")
    check("still to buy shows the plain name", row.name.text, "Bolt of Linen Cloth")
    check("in its rarity colour", row.name.colour, 0.1)

    CraftPanel.UpdateShoppingRow(row, { itemID = CLOTH, needed = 4, have = 6, shortfall = 0 })
    check("have all reads grey", row.name.colour, "muted")
    check("without the link's own colour over it", row.name.text, "Linen Cloth")

    CraftPanel.UpdateShoppingRow(row, { itemID = BOLT, needed = 4, have = 6, shortfall = 0 })
    check("a green you have all greys too", row.name.colour, "muted")
    check("and keeps its plain name", row.name.text, "Bolt of Linen Cloth")

    local look = CraftPanel:ShoppingLook({ itemID = BOLT, needed = 5, have = 5, shortfall = 0,
        needsMailTrip = true })
    check("enough only counting the mailbox says in mail", look.tag, "in mail")
    check("in amber", look.colour, "warn")

    -- A long name wraps (Theme.SetRowName), and the bar and its words move
    -- down under it rather than running over it, and the row grows.
    check("one line: the bar sits in its place", row.bar.points.TOPLEFT, -19)
    check("and the words beside it", row.tag.points.TOPRIGHT, -15)
    ns.Theme.SetRowName = function(label, text)
        label:SetText(text)
        label.rowNeed, label.rowNeedText = 24, text
    end
    CraftPanel.UpdateShoppingRow(row, toBuy)
    check("a wrapped name pushes the bar down", row.bar.points.TOPLEFT, -30)
    check("and the words with it", row.tag.points.TOPLEFT, -26)
    check("and the row grows to hold them", row.name.rowNeed, 36)
    ns.Theme.SetRowName = function(label, text)
        label:SetText(text)
        label.rowNeed, label.rowNeedText = nil, nil
    end
    CraftPanel.UpdateShoppingRow(row, toBuy)
    check("back on one line, back in place", row.bar.points.TOPLEFT, -19)
    ns.Theme.SetRowName = nil
end

print("")
print("taking colour codes off")

do
    check("text with none is left alone", Util.Uncolored("Linen Cloth"), "Linen Cloth")
    check("nothing to read comes back as it was", Util.Uncolored(nil), nil)
end

ns.Queue, ns.db = nil, nil
for _, key in ipairs(GLOBALS) do _G[key] = saved[key] end

print("")
if failed > 0 then
    error(string.format("FAIL -- %d of %d craft pane wording checks wrong", failed, passed + failed))
end
print(string.format("PASS -- the craft pane's words fit their room (%d checks)", passed))
