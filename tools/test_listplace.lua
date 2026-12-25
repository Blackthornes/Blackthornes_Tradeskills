-- A list's rows stay where they are when a redraw moves nothing.
--
-- Every redraw of every list took each row off the list and pinned it back
-- where it already was, and painted its band again. In the game that lays
-- the row and everything on it out again, for every row on show, on every
-- refresh. Now a row is placed only when it moved and painted only when its
-- band or the look changed. What must hold:
--   1. A second draw of the same list places and paints nothing.
--   2. Scrolling keeps each row frame where it is and still shows new data.
--   3. A scrollbar coming or going places the rows again (they give it room).
--   4. Picking a row paints that row and the one let go, no others.
--   5. New colours in the table (the Blizzard window style) paint every row.

local rig = dofile(lfs_cwd .. "/tools/rig_list_window.lua")
local NewFrame, NewNamespace, Load = rig.NewFrame, rig.NewNamespace, rig.Load

local check = Suite.Same

print("")
print("Rows stay put when nothing moved")

do
    local ns = NewNamespace()
    ns.Theme.colors = { glass = { 0, 0, 0 }, glassAlt = { 0.1, 0.1, 0.1 }, glassActive = { 0.2, 0.2, 0.2 } }
    Load(ns, "/Core/Util.lua")
    Load(ns, "/UI/Widgets.lua")

    local places, paints, updates = 0, 0, 0
    local picked
    local list = ns.Widgets.CreateScrollList(NewFrame(), {
        rowHeight = 20,
        isSelected = function(entry) return entry == picked end,
        createRow = function(row)
            local clear = row.ClearAllPoints
            row.ClearAllPoints = function(self) places = places + 1; clear(self) end
            row.background.SetColorTexture = function() paints = paints + 1 end
        end,
        updateRow = function() updates = updates + 1 end,
    })
    list.height = 100

    local data = {}
    for i = 1, 5 do data[i] = { id = i } end
    list:SetData(data)
    check("five rows fit and are placed once each", places, 5)
    check("and painted once each", paints, 5)
    check("each row is pinned by two points", list.rows[3]:GetNumPoints(), 2)

    places, paints, updates = 0, 0, 0
    list:Refresh()
    check("a second draw places nothing", places, 0)
    check("and paints nothing", paints, 0)
    check("but every row is still filled in", updates, 5)

    -- 4. Picking a row.
    picked = data[2]
    list:Refresh()
    check("picking a row paints only that row", paints, 1)
    picked = data[4]
    paints = 0
    list:Refresh()
    check("picking another paints the two that changed", paints, 2)
    check("and still places nothing", places, 0)

    -- 5. The look changed: new colour tables under the same names.
    paints = 0
    ns.Theme.colors.glass = { 0.3, 0.3, 0.3 }
    ns.Theme.colors.glassAlt = { 0.4, 0.4, 0.4 }
    list:Refresh()
    check("new colours paint the rows that wear them", paints, 4)

    -- 3 and 2. More entries than fit: a scrollbar shows, then scrolling.
    for i = 6, 30 do data[i] = { id = i } end
    places = 0
    list:SetData(data)
    check("a scrollbar coming places the rows again", places, 5)

    places = 0
    list.scrollbar:SetValue(3)
    check("scrolled, the first row shows the fourth entry", list.rows[1].data, data[4])
    check("and no row frame was placed again", places, 0)

    places = 0
    list:SetData({ data[1], data[2] })
    check("the scrollbar going places the rows again", places, 2)
    check("and the spare rows are hidden", list.rows[3]:IsShown(), false)
end
