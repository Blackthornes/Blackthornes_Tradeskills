-- A list that draws again while it draws, outside WoW.
--
-- On the Level Up tab (2026-10-13) the list's Refresh read its height,
-- the game settled its layout right there and ran OnSizeChanged, which
-- called Refresh again, whose rows laid their columns out again, and so on
-- until "C stack overflow". What must hold:
--   1. A Refresh that comes while one is drawing does not draw inside it;
--      it gets one more pass after, a few at most, and the rows are drawn.
--   2. An error while drawing still lets the next Refresh draw.
--   3. OnSizeChanged for the size already drawn does nothing.

local rig = dofile(lfs_cwd .. "/tools/rig_list_window.lua")
local NewFrame, NewNamespace, Load = rig.NewFrame, rig.NewNamespace, rig.Load

local check = Suite.Same

print("")
print("A list that draws again while it draws")

do
    local ns = NewNamespace()
    Load(ns, "/Core/Util.lua")
    Load(ns, "/UI/Widgets.lua")

    local list
    local updates, raise = 0, false
    list = ns.Widgets.CreateScrollList(NewFrame(), {
        rowHeight = 20,
        -- Each row's mouse check settles the layout, as IsMouseOver does.
        createRow = function(row)
            row.IsMouseOver = function() list:GetHeight(); return false end
        end,
        updateRow = function(row, entry)
            updates = updates + 1
            if raise then error("broken row") end
            -- Laying a row out leaves the list's layout to settle again,
            -- as anchoring did in the game, and the next row's mouse check
            -- settles it.
            list.dirty = true
        end,
    })

    -- The game's way: reading the height of a list whose layout moved
    -- runs OnSizeChanged there and then, before the read returns, and a
    -- layout that keeps moving gives a slightly different size each time.
    local depth, deepest, flip = 0, 0, false
    list.height = 200
    list.GetHeight = function(self)
        if self.dirty then
            depth = depth + 1
            if depth > deepest then deepest = depth end
            flip = not flip
            self.scripts.OnSizeChanged(self, 300, flip and 200 or 201)
            self.dirty = false
            depth = depth - 1
        end
        return self.height
    end

    local data = {}
    for i = 1, 30 do data[i] = { id = i } end
    local ok, err = pcall(list.SetData, list, data)
    check("SetData finishes without running out of stack", ok, true)
    if not ok then print("    " .. tostring(err)) end
    check("drawing never starts inside a draw", deepest <= 1, true)
    check("a few passes at most", updates <= 10 * 3, true)
    check("the first row is drawn", list.rows[1] and list.rows[1].data == data[1], true)
    check("and not left marked as drawing", list:IsDrawing(), false)

    -- 2. A row that raises: the error comes out, and the next draw runs.
    raise = true
    list.dirty = false
    local raised = not pcall(list.Refresh, list)
    check("an error while drawing comes out", raised, true)
    check("and leaves the list free to draw", list:IsDrawing(), false)
    raise = false
    updates = 0
    list.dirty = false
    list:Refresh()
    check("so the next Refresh draws the rows", updates > 0, true)

    -- 3. The same size twice: drawn once.
    list.GetHeight = function(self) return self.height end
    list.scripts.OnSizeChanged(list, 300, 200)
    updates = 0
    list.scripts.OnSizeChanged(list, 300, 200)
    check("the same size again draws nothing", updates, 0)
    list.scripts.OnSizeChanged(list, 310, 200)
    check("a new size draws", updates > 0, true)
end

-- 4. A player's recording (2026-11-19): resizing the one window, which
-- scales it, made the one queued craft vanish from the Crafting tab while
-- the title still said "(1)". The list was exactly one row tall, and at
-- most sizes the game reads 30 back as a hair under it.
print("")
print("A list one row tall in a scaled window")
do
    local ns = NewNamespace()
    Load(ns, "/Core/Util.lua")
    Load(ns, "/UI/Widgets.lua")

    local list = ns.Widgets.CreateScrollList(NewFrame(), { rowHeight = 30 })
    local data = { { id = 1 } }
    for _, tall in ipairs({ 30, 29.99997, 30.00003, 29.6 }) do
        list.height = tall
        list.scripts.OnSizeChanged(list, 250 + tall, tall)
        list:SetData(data)
        local row = list.rows[1]
        check(("the queued craft shows at %s tall"):format(tall),
            row ~= nil and row.data == data[1] and row:IsShown(), true)
    end

    -- Two rows in a list a hair under two rows tall: both show, no scrollbar.
    list.height = 59.9999
    list:SetData({ { id = 1 }, { id = 2 } })
    check("two rows a hair short both show", list.rows[2] ~= nil and list.rows[2]:IsShown(), true)
    check("and need no scrollbar", list.canScroll, false)

    -- A list clearly too short still leaves the row out, so nothing hangs
    -- over the footer.
    list.height = 25
    list:SetData(data)
    check("a list too short for a row draws none",
        list.rows[1].data == nil and not list.rows[1]:IsShown(), true)
end
