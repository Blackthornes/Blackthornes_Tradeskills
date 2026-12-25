-- The Profit tab's queue box, profession dropdown and detail summary, drawn
-- without a game client.
--
-- What must hold:
--   1. After Add to queue the box suggests again from what is now queued. It
--      kept the old amount, because the redraw Queue:Add makes runs before
--      the click handler finishes, and a second click queued it all again
--      over Keep in stock.
--   2. At "room for 0" the box says 0, as Max does, not 1. Add then queues
--      nothing rather than one past the limit.
--   3. The profession dropdown names "All professions" when the tab opens.
--      Its face stayed blank until something was picked.
--   4. A craft valued at what a vendor pays says so: "Vendor pays", no
--      auction cut, no deposit.
--   5. Hidden summary rows ("Your listing" with nothing listed) leave no
--      blank line between the rows shown.
--   6. An unpriced row keeps its STOCK count.

-- Tests share one Lua state, so every global replaced here is put back,
-- including the ones that were not set at all.
Suite.Keep({ "CreateFrame", "UIParent", "GameTooltip", "C_Timer", "GetTime" })

local rig = dofile(lfs_cwd .. "/tools/rig_profit_tab.lua")
local NewFrame, ns, Analysis, tabs = rig.NewFrame, rig.ns, rig.Analysis, rig.tabs

local check = Suite.Same

ns.Config = { Get = function() return nil end }

tabs.profit.build(NewFrame())
-- Opening the tab: onShow, then refresh, as UI:SelectTab does.
tabs.profit.onShow()
tabs.profit.refresh()

local box = rig.detail.quantity
local function Add() rig.buttons["Add to Queue"]() end

print("")
print("the queue box")

rig.list.opts.onClick(Analysis(), 1, "LeftButton")
check("a craft with room for 5 suggests 5", box:GetText(), "5")
Add()
check("Add queues 5", rig.queued, 5)
check("and the box then says 0, the room left", box:GetText(), "0")
Add()
check("a second click queues nothing more", rig.queued, 5)
tabs.profit.refresh()
check("a later redraw keeps 0", box:GetText(), "0")
rig.list.opts.onClick(Analysis(2), 1, "LeftButton")
check("another craft already at its limit starts at 0", box:GetText(), "0")
Add()
check("and Add queues none of it", rig.queued, 5)

rig.queued = 3
rig.list.opts.onClick(Analysis(3), 1, "LeftButton")
check("room for 2 suggests 2", box:GetText(), "2")

print("")
print("the profession dropdown")

local face
for _, label in ipairs(rig.labels) do
    if label.parent == rig.dropdowns[1] then face = label break end
end
check("it names All professions when the tab opens", face and face.text, "All professions")

print("")
print("valued at what a vendor pays")

local function Row(name)
    for _, row in ipairs(rig.detail.summaryRows) do
        if row.label.text == name then return row end
    end
end

rig.extra = { priceBasis = "vendor", unitRevenue = 80, cut = 0, deposit = 0 }
rig.list.opts.onClick(Analysis(4), 1, "LeftButton")
check("the price row says Vendor Pays", Row("Vendor Pays:") ~= nil, true)
check("with the vendor's price", Row("Vendor Pays:") and Row("Vendor Pays:").value.text, "80")
check("no auction cut", Row("Auction Cut:").value.text, "none")
check("no deposit", Row("Deposit:").value.text, "none")

rig.extra = {}
rig.list.opts.onClick(Analysis(5), 1, "LeftButton")
check("a listing says You Post At again", Row("You Post At:") ~= nil, true)
check("with the cut taken", Row("Auction Cut:").value.text, "-35")
check("and the deposit", Row("Deposit:").value.text, "-6")

print("")
print("the summary rows")

-- Rows by index: materials, rival, your listing, price, cut, deposit,
-- profit (hidden: it leads up top since 2026-12-04), then what it makes at
-- the AH, at a vendor and disenchanted; Can Make is 15, drawn first.
local MATERIALS, RIVAL, OWN, PRICE, DEPOSIT, CANMAKE = 1, 2, 3, 4, 6, 15
local function Top(index) return rig.detail.summaryRows[index].label.points.TOPLEFT[2] end

-- Nothing of yours listed and only one way to sell: four rows hidden.
check("Your listing is hidden", rig.detail.summaryRows[OWN].label.shown, false)
check("the rows shown sit together: rival, then price", Top(RIVAL) - Top(PRICE), 17)
check("Can Make comes first", Top(CANMAKE) > Top(RIVAL), true)
check("Materials comes after the deposit", Top(DEPOSIT) - Top(MATERIALS), 17)
check("the profit row is hidden", rig.detail.summaryRows[7].label.shown, false)

rig.extra = { ownListing = 650, disenchantable = true, disenchantValue = 900, via = "disenchant",
    ways = { auction = { profit = 575 }, vendor = { profit = -40 },
             disenchant = { profit = 765, canDisenchant = true } } }
rig.list.opts.onClick(Analysis(6), 1, "LeftButton")
check("with a listing of yours, its row shows", rig.detail.summaryRows[OWN].label.shown, true)
check("between the rival and the price", Top(OWN) - Top(PRICE), 17)
check("and Can Make sits just over the rival", Top(CANMAKE) - Top(RIVAL), 17)
check("each way has its row", Row("If Vendored:") ~= nil and Row("If Vendored:").label.shown, true)
check("with what it makes that way", Row("If Disenchanted:").value.text, "765")
check("a loss that way too", Row("If Vendored:").value.text, "-40")

rig.extra = { disenchantable = true, ways = { auction = { profit = 575 }, vendor = { profit = 10 },
    disenchant = { profit = 900 } } }
rig.list.opts.onClick(Analysis(7), 1, "LeftButton")
check("with no enchanter, the disenchant row says so", Row("If Disenchanted:").value.text, "900  no enchanter")

print("")
print("an unpriced row")

local row = NewFrame()
rig.list.opts.createRow(row)
rig.list.opts.updateRow(row, { recipeID = 7, name = "Odd Kit", outputItemID = 12, priceable = false,
    reason = "output has no price data", stock = 3, postLimit = 5 })
check("keeps its STOCK count", row.cells.posted.text, "3/5")
check("and says why it has no profit", row.cells.profit.text, "no price")

print("")
print("text that would not fit on one line wraps")

check("the subtitle", rig.detail.subtitle.wrap, true)
check("the Keep in stock hint", rig.detail.limitHint.wrap, true)
