-- My Crafts on a slow market (2026-12-22): the crafts that almost pay fill
-- the room the paying ones leave, under "Almost There", and the tab opens on
-- its top craft. Played out in the whole addon.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")
local failures = 0
local function check(label, ok, note)
  if not ok then failures = failures + 1 end
  print(string.format("  %-4s  %s%s", ok and "ok" or "FAIL", label, (not ok and note ~= nil) and ("  " .. tostring(note)) or ""))
end

local COST = 4000 -- four of one material at 1000 each
local ROW = 22

--- A login with one craft for each price given: { name, sells for }.
local function Start(crafts, opts)
  opts = opts or {}
  local db, items, slots = Full.Save({ recipes = #crafts, items = 90 })
  local realm = next(db.prices)
  local recipes
  for _, character in pairs(db.characters) do recipes = character.recipes end
  for index, craft in ipairs(crafts) do
    local recipe = recipes[50000 + index]
    recipe.name = craft[1]
    recipe.reagents = { { itemID = 1050 + index, quantity = 4 }, { itemID = 1049, quantity = 1 } }
    items[1050 + index].name = "Cloth " .. index
    for _, key in ipairs({ "market", "min", "rivalMin" }) do
      db.prices[realm][1050 + index][key] = 1000
      db.prices[realm][1049][key] = 1
      db.prices[realm][recipe.outputItemID][key] = craft[2]
    end
    recipe.skillLineID = craft[3] or recipe.skillLineID
  end
  local game = Full.New({ db = db, items = items, slots = slots })
  local ns = game.ns
  game:Login()
  for key, value in pairs(opts.config or {}) do ns.Config:Set(key, value) end

  -- The tab's list, its cards and its pane, taken as they are made.
  local made = { labels = {}, buttons = {} }
  local list = ns.Widgets.CreateScrollList
  ns.Widgets.CreateScrollList = function(parent, listOpts)
    local frame = list(parent, listOpts)
    if listOpts.isHeading and not made.list then
      made.list, made.opts = frame, listOpts
      frame._h = ROW * (opts.rows or 20)
      frame._w = 700
    end
    return frame
  end
  local button = ns.Widgets.CreateButton
  ns.Widgets.CreateButton = function(parent, text, onClick, buttonOpts)
    made.buttons[text] = made.buttons[text] or onClick
    return button(parent, text, onClick, buttonOpts)
  end
  local label = ns.Theme.CreateLabel
  ns.Theme.CreateLabel = function(parent, ...)
    local text = label(parent, ...)
    made.labels[#made.labels + 1] = text
    return text
  end
  local dropdown = ns.Widgets.CreateDropdown
  ns.Widgets.CreateDropdown = function(parent, choices, onChange, ...)
    made.profession = made.profession or onChange
    return dropdown(parent, choices, onChange, ...)
  end
  local sortable = ns.Widgets.SortableHeadings
  ns.Widgets.SortableHeadings = function(...)
    local sorter = sortable(...)
    made.sorter = made.sorter or sorter
    return sorter
  end
  local cards = ns.Theme.CreatePanel
  ns.Theme.CreatePanel = function(...)
    local panel = cards(...)
    made.panels = made.panels or {}
    made.panels[#made.panels + 1] = panel
    return panel
  end
  local search = ns.Widgets.CreateSearchBox
  ns.Widgets.CreateSearchBox = function(parent, hint, onChange, ...)
    made.type = made.type or onChange
    return search(parent, hint, onChange, ...)
  end
  ns.UI:Show()
  ns.UI:SelectTab("profit")
  game:Frames(200)
  made.game, made.ns = game, ns
  return made
end

--- The rows on the list, by name, the heading as "#".
local function Rows(made)
  local out = {}
  for _, entry in ipairs(made.list:GetData()) do
    out[#out + 1] = made.opts.isHeading(entry) and "#" or entry.name
  end
  return table.concat(out, ",")
end

--- The words on show that hold `text`.
local function Shown(made, text)
  for _, label in ipairs(made.labels) do
    local words = label._shown ~= false and label:GetText()
    if type(words) == "string" and words:find(text, 1, true) then return words end
  end
end

--- The title in the craft pane.
local function Picked(made)
  for _, row in ipairs(made.list.rows) do
    if row.data and row.selected then return row.data.name end
  end
end

local function Refresh(made)
  made.ns.UI:RefreshActiveTab()
  made.game:Frames(60)
end

local SLOW = { { "Pays B", 6000 }, { "Close B", 4080 }, { "Far", 3000 }, { "Pays A", 7000 },
  { "Close A", 4120 }, { "Close C", 4000 } }

print("a slow market")
local made = Start(SLOW)
check("no errors", #made.game.errors == 0, made.game.errors[1])
check("the close ones sit under the heading, smallest loss first",
  Rows(made) == "Pays A,Pays B,#,Close A,Close B,Close C", Rows(made))
check("the heading's words", Shown(made, "Almost There") ~= nil)
check("Crafts That Pay counts the two that pay", Shown(made, "of 6") ~= nil)
check("the count beside Queue All is hidden", Shown(made, "2 crafts") == nil and Shown(made, "6 crafts") == nil)
do
  local star = false
  for _, row in ipairs(made.list.rows) do
    if row.data and not made.opts.isHeading(row.data) and row.data.profit < 0 and row.data.recommended then star = true end
  end
  check("no star on them", not star)
end

print("Queue All")
local queued
made.ns.Queue.AddUpToLimit = function(_, rows) queued = rows return 0, 0, 0, 0 end
made.buttons["Queue All"]()
check("takes the two that pay and no others", #queued == 2 and queued[1].profit > 0 and queued[2].profit > 0, #queued)

print("the heading row")
do
  local heading
  for _, row in ipairs(made.list.rows) do
    if row.data and made.opts.isHeading(row.data) then heading = row end
  end
  made.game.env.GameTooltip._shown = false
  local before = Picked(made)
  local ok = pcall(function()
    heading._scripts.OnEnter(heading)
    heading._scripts.OnClick(heading, "LeftButton")
    heading._scripts.OnClick(heading, "RightButton")
    heading._scripts.OnLeave(heading)
  end)
  check("a mouse over it or a click does nothing", ok and Picked(made) == before and not heading.hoverEdge._shown)
  check("it has no icon", heading.icon._shown == false)
  check("its cells are empty", (heading.cells.cost:GetText() or "") == "" and (heading.cells.profit:GetText() or "") == "")
end

print("the material price that makes it pay")
do
  local Profit, near = made.ns.Profit, nil
  for _, entry in ipairs(made.list:GetData()) do if entry.name == "Close B" then near = entry end end
  local itemID, each = Profit.PaysWhen(near)
  check("names the costliest material", itemID == 1052, itemID)
  local function At(price)
    local prices = made.ns.db.prices[next(made.ns.db.prices)][1052]
    prices.market, prices.min, prices.rivalMin = price, price, price
    made.ns.Prices.changes = (made.ns.Prices.changes or 0) + 1
    return Profit:Analyse(near.recipeID, nil, Profit:GetMethod())
  end
  check("at that price it breaks even", At(each).profit >= 0, At(each).profit)
  check("at a copper more it does not", At(each + 1).profit < 0, At(each + 1).profit)
  At(1000)
  check("a craft that pays has no such line", Profit.PaysWhen(made.list:GetData()[1]) == nil)
  local shop = { priceable = true, profit = -5, totalCost = 100, cost = { reagents = {
    { itemID = 1, quantity = 1, lineCost = 90, source = "vendor" }, { itemID = 2, quantity = 2, paidFor = 1, lineCost = 10, source = "buy" } } } }
  local item, price = Profit.PaysWhen(shop)
  check("a shop's price is never the one to wait for", item == 2 and price == 5, price)
  shop.cost.reagents[2] = nil
  check("nothing but shop materials: no line", Profit.PaysWhen(shop) == nil)
  check("a tenth of its cost is too much to lose", Profit.AlmostPays({ priceable = true, profit = -10, totalCost = 100 }) == false)
  Refresh(made)
  made.opts.onClick(near, 5, "LeftButton", nil)
  local words = Shown(made, "Pays when")
  check("a click shows the line", words and words:find("Pays when Cloth 2 costs ", 1, true) and words:find(" or less.", 1, true), words)
  local money = words and words:match("costs (.-) or less")
  check("the price has no space to break at", money and not money:find(" ", 1, true), money)
  made.opts.onClick(made.list:GetData()[1], 1, "LeftButton", nil)
  check("a craft that pays hides it", Shown(made, "Pays when") == nil)
end

print("sort, search and profession")
made = Start(SLOW)
do
  local function Sort(key)
    made.sorter.buttons[key]._scripts.OnClick(made.sorter.buttons[key])
    made.game:Frames(60)
  end
  Sort("cost") -- all cost the same, so the names show a sort better
  Sort("name")
  check("a heading sorts the crafts that pay", Rows(made) == "Pays A,Pays B,#,Close A,Close B,Close C", Rows(made))
  Sort("name")
  check("and leaves the close ones smallest loss first",
    Rows(made) == "Pays B,Pays A,#,Close A,Close B,Close C", Rows(made))
end
made = Start(SLOW)
do
  local function Type(words)
    made.type(words)
    made.game:Frames(60)
  end
  Type("close")
  check("a search finds a close craft under the heading", Rows(made) == "#,Close A,Close B,Close C", Rows(made))
  check("and does not say nothing matched", Shown(made, "Nothing matching") == nil)
  Type("pays")
  check("a search for a paying one has no heading", Rows(made) == "Pays A,Pays B", Rows(made))
  check("and the count is back", Shown(made, "2 crafts") ~= nil)
  Type("zzz")
  check("a search that finds nothing says so", Rows(made) == "" and Shown(made, "Nothing matching") ~= nil, Rows(made))
end
made = Start({ { "Pays A", 7000 }, { "Close A", 4120, 2963 }, { "Close B", 4080 } })
made.profession(2948)
made.game:Frames(60)
check("a profession picked narrows both", Rows(made) == "Pays A,#,Close B", Rows(made))
made.profession(nil)
made.game:Frames(60)
check("all of them again", Rows(made) == "Pays A,#,Close A,Close B", Rows(made))
do
  local _, now = made.ns.Profit:GetRanked({ near = true, craftableOnly = true })
  check("Craftable Now leaves out what can't be made", #now == 0, #now)
  made.ns.Profit:SetIgnored(50003, true, "Close B")
  local _, left = made.ns.Profit:GetRanked({ near = true })
  check("an ignored craft is not close either", #left == 1 and left[1].name == "Close A", #left)
  local list, none = made.ns.Profit:GetRanked({})
  check("other lists are not given them", #list == 1 and none == nil)
end

print("room")
local many = { { "Pays A", 7000 } }
for index = 1, 12 do many[#many + 1] = { ("Close %02d"):format(index), 4180 - index * 5 } end
made = Start(many)
check("never more than eight", select(2, Rows(made):gsub("Close", "")) == 8, Rows(made))
check("the eight that lose least", Rows(made):find("Close 08", 1, true) and not Rows(made):find("Close 09", 1, true), Rows(made))
made.list._h = ROW * 5
made.list._scripts.OnSizeChanged(made.list, 700, ROW * 5)
check("a shorter list shows the ones that fit whole", Rows(made) == "Pays A,#,Close 01,Close 02,Close 03", Rows(made))
check("and has nothing to scroll", not made.list.canScroll)
made.list._h = ROW * 2
made.list._scripts.OnSizeChanged(made.list, 700, ROW * 2)
check("no room for a row: no heading", Rows(made) == "Pays A", Rows(made))
check("and the count is back", Shown(made, "1 craft") ~= nil)
made.list._h = ROW * 6
made.list._scripts.OnSizeChanged(made.list, 700, ROW * 6)
check("taller again, they come back", Rows(made):find("#,Close 01,Close 02,Close 03,Close 04", 1, true) ~= nil, Rows(made))
do
  local function Size(rows)
    made.list._h = ROW * rows
    made.list._scripts.OnSizeChanged(made.list, 700, ROW * rows)
  end
  local function Type(words) made.type(words) made.game:Frames(60) end
  Size(10) Type("pays") Size(5) Type("") Size(10)
  check("shrunk during a search and grown back, they fill the room", select(2, Rows(made):gsub("Close", "")) == 8, Rows(made))
  Size(5) Type("pays") Size(10) Type("") Size(5)
  check("grown during a search and shrunk back, nothing scrolls", not made.list.canScroll, Rows(made))
end
do
  -- A name on two lines makes the list scroll, and the bar under it takes a
  -- row's height until fewer rows are shown. The list changes size each time,
  -- while its rows are being drawn; it must come to rest.
  made = Start(many)
  local list, calls, drawing = made.list, 0, false
  local set, sized = list.SetData, list._scripts.OnSizeChanged
  list.IsDrawing = function() return drawing end
  list._h = ROW * 6
  list.SetData = function(self, rows)
    calls = calls + 1
    set(self, rows)
    local scrolls = #rows >= 6
    local height = ROW * (scrolls and 5 or 6)
    if height ~= self._h and calls < 500 then
      self._h = height
      drawing = true
      sized(self, 700, height)
      drawing = false
    end
    self.canScroll = scrolls
  end
  sized(list, 700, ROW * 6)
  made.game:Frames(60)
  check("a list that changes size as it fills comes to rest", calls < 20, calls)
  check("with the rows that fit", Rows(made) == "Pays A,#,Close 01,Close 02,Close 03", Rows(made))
end
made = Start({ { "Pays A", 7000 }, { "Far", 3000 } })
check("nothing close: the list as before", Rows(made) == "Pays A", Rows(made))
check("with its count", Shown(made, "1 craft") ~= nil)

print("nothing pays")
made = Start({ { "Close A", 4120 }, { "Far", 3000 } })
check("the close ones show", Rows(made) == "#,Close A", Rows(made))
check("and nothing is picked", Picked(made) == nil, Picked(made))
check("the pane still says to pick one", Shown(made, "Pick a craft to see the breakdown.") ~= nil)
made = Start({ { "Close A", 4120 }, { "Small", 4600 } }, { config = { minProfit = 5000 } })
check("minimums that hide a paying craft are said instead", Rows(made) == ""
  and Shown(made, "hidden by your minimums") ~= nil, Rows(made))

print("opens on the best craft")
made = Start(SLOW)
check("the top craft is picked", Picked(made) == "Pays A", Picked(made))
check("the pane shows it", Shown(made, "Pick a craft to see the breakdown.") == nil)
made.opts.onClick(made.list:GetData()[2], 2, "LeftButton", nil)
made.list:Refresh()
check("a click picks another", Picked(made) == "Pays B", Picked(made))
Refresh(made)
check("a price change keeps the player's pick", Picked(made) == "Pays B", Picked(made))
made.ns.UI:SelectTab("queue")
made.game:Frames(60)
made.ns.UI:SelectTab("profit")
made.game:Frames(200)
check("so does coming back to the tab", Picked(made) == "Pays B", Picked(made))
local best
for _, panel in ipairs(made.panels) do best = best or rawget(panel, "pick") and panel end
check("the best craft's name can be clicked", best and best.pick._shown == true)
local colors = {}
best.value.SetTextColor = function(_, ...) colors[#colors + 1] = table.concat({ ... }, ",") end
local gold = table.concat({ made.ns.Theme.Unpack("accentHi") }, ",")
best.pick._scripts.OnEnter(best.pick)
check("it lights up gold under the mouse", colors[#colors] == gold, colors[#colors])
Refresh(made)
check("and stays gold when prices change", colors[#colors] == gold, colors[#colors])
best.pick._scripts.OnLeave(best.pick)
check("and goes back after", colors[#colors] ~= gold)
best.pick._scripts.OnClick(best.pick)
check("a click on it picks it", Picked(made) == "Pays A", Picked(made))
made.buttons["Ignore"]()
made.game:Frames(60)
check("a craft ignored is not swapped for another", Picked(made) == nil, Picked(made))
check("no errors", #made.game.errors == 0, made.game.errors[1])

if failures > 0 then error(failures .. " check(s) failed") end
