-- Standalone from the repository root: lua5.1 UI/Tests/test_profit_scroll.lua
local game = dofile("tools/fullgame.lua").New({ root = ".", db = {} })
game:Login()
local ns, env = game.ns, game.env
local widgets = ns.Widgets
local headings, sorter, list
local shift, vertical = false, 0
env.IsShiftKeyDown = function() return shift end

-- Observe the real heading buttons and the wheel handler installed by My Crafts.
local makeSorter = widgets.SortableHeadings
widgets.SortableHeadings = function(labels, ...)
    local result = makeSorter(labels, ...)
    if labels.cost and labels.trend and labels.profit then
        headings, sorter = labels, result
    end
    return result
end
local makeList = widgets.CreateScrollList
widgets.CreateScrollList = function(...)
    local frame = makeList(...)
    if headings and not list then
        list = frame
        list:SetScript("OnMouseWheel", function(_, delta) vertical = vertical + delta end)
    end
    return frame
end
ns.UI.tabs.profit.build(env.CreateFrame("Frame"))
assert(list and sorter, "My Crafts did not build")
ns.Columns:ShowAll("profit")
local header = headings.name:GetParent()
local function resize(width)
    header:SetWidth(width)
    header:GetScript("OnSizeChanged")(header, width, 16)
end
local function wheel(delta)
    list:GetScript("OnMouseWheel")(list, delta)
end

resize(2400)
local expected, seen, steps = {}, {}, 0
for key, label in pairs(headings) do
    expected[key] = label:IsShown()
    if expected[key] then steps = steps + 1 end
end
assert(expected.cost and expected.age, "missing columns at full width")
resize(480)
assert(headings.cost:IsShown() and not headings.age:IsShown(), "expected overflow")
local cost = sorter.buttons.cost
cost:GetScript("OnClick")(cost, "LeftButton")
assert(sorter.key == "cost")
wheel(-1)
assert(vertical == -1 and headings.cost:IsShown(), "ordinary wheel should scroll rows")

shift = true
for step = 1, steps do
    assert(headings.name:IsShown(), "craft heading disappeared")
    for key, label in pairs(headings) do
        if label:IsShown() then seen[key] = true end
    end
    wheel(-1)
end
for key, shown in pairs(expected) do
    assert(shown == (seen[key] == true), "wrong column visibility for " .. key)
end
assert(headings.age:IsShown() and not cost:IsShown(), "did not reach the right edge")
assert(sorter.key == "cost" and vertical == -1, "lost sort or scrolled rows")
local rows = sorter:Sort({ { priceable = true, totalCost = 1 }, { priceable = true, totalCost = 2 } })
assert(rows[1].totalCost == 2, "offscreen cost sort did not order the rows")
for step = 1, steps do wheel(1) end
assert(cost:IsShown() and sorter.key == "cost", "sort lost on return")
resize(2400)
wheel(1)
assert(vertical == 0, "wheel should pass through when everything fits")
print("Profit column scrolling passed")
