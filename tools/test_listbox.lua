-- The LIST box on the Ready to sell list, outside WoW.
--
-- What must hold:
--   1. A number typed and not yet entered counts when List is clicked.
--      Clicking a button leaves the box focused, so the old amount (often
--      the whole stack) was listed with the new one on screen.
--   2. A half-typed number does not move to another item when the list
--      scrolls: the reused row drops it rather than setting that many of
--      whatever it shows now.

local rig = dofile(lfs_cwd .. "/tools/rig_list_window.lua")
local noop, NewFrame, NewNamespace = rig.noop, rig.NewFrame, rig.NewNamespace
local Load = rig.Load

local function Lines()
    local lines = {}
    for i = 1, 14 do
        lines[i] = { itemID = 1000 + i, label = "item" .. i, count = 20, maxQuantity = 20,
            postQuantity = 20, unitPrice = 300, postTotal = 6000, total = 6000 }
    end
    return lines
end

local check = Suite.Same

--- Type 5 into the first row's box, click List, then scroll and press Enter.
local function Exercise(list, Posting, requested)
    local row = list.rows[1]
    row.quantity.editBox:SetFocus()
    row.quantity.editBox:SetText("5")
    row.post.scripts.OnClick(row.post, "LeftButton")

    check("List lists the 5 typed, not the whole stack", requested.quantity, 5)
    check("of the item typed for", requested.itemID, 1001)
    check("and the box no longer holds the keyboard", row.quantity.editBox:HasFocus(), false)

    -- Typed again, not entered, and then the list scrolls under it.
    row.quantity.editBox:SetFocus()
    row.quantity.editBox:SetText("7")
    list.scripts.OnMouseWheel(list, -1)
    check("the row now shows another item", row.data.itemID ~= 1001, true)
    check("its box shows that item's amount", row.quantity.editBox:GetText(), "20")
    check("and lets go of the keyboard", row.quantity.editBox:HasFocus(), false)
    row.quantity.editBox.scripts.OnEnterPressed(row.quantity.editBox)
    check("Enter sets nothing on the item that scrolled in", Posting.chosenQuantity[row.data.itemID], nil)
    check("and the first item keeps its 5", Posting.chosenQuantity[1001], 5)
end

print("")
print("Ready to sell, beside the auction house")

do
    local ns = NewNamespace()
    ns.Collapse = {
        CONTENT_TOP = -46,
        CreateHeader = function() return NewFrame(), NewFrame() end,
        Attach = noop,
        IsCollapsed = function() return false end,
        Height = function(_, full) return full end,
    }
    ns.UI = { ApplyWaitLabel = noop, FindAuctionFrame = function() return nil end,
        GetAuctionBar = function()
            local bar = CreateFrame("Frame")
            bar.title = CreateFrame("Frame")
            return bar
        end }
    ns.Titanforged = { Dress = noop }
    ns.AHQueue = { PRIORITY = {}, SecondsUntilReady = function() return 0, nil end,
        WhyNotReady = noop }

    Load(ns, "/Core/Util.lua")
    Load(ns, "/Logic/Posting.lua")
    Load(ns, "/UI/Widgets.lua")
    Load(ns, "/UI/HouseKit.lua")
    Load(ns, "/UI/PostPanel.lua")

    local requested = {}
    ns.Posting.Request = function(_, itemID, quantity)
        requested.itemID, requested.quantity = itemID, quantity
    end

    ns.PostPanel:Build()
    ns.PostPanel.list.height = 300
    ns.PostPanel.list:SetData(Lines())

    Exercise(ns.PostPanel.list, ns.Posting, requested)

    -- The line under the name is shortened to fit, never cut off.
    local row = ns.PostPanel.list.rows[2]
    row.detail.width = 400
    ns.PostPanel.list:Refresh()
    check("with room, the line has the total", row.detail.text, "20 @ 3s 00c  =  60s 00c")
    row.detail.width = 60
    ns.PostPanel.list:Refresh()
    check("short of room, it keeps the amount and price", row.detail.text, "20 @ 3s 00c")

    -- A label's own GetStringWidth can stop at the label's width. Measured
    -- unbounded, the line is still shortened.
    row.detail.GetUnboundedStringWidth = function(self) return #tostring(self.text or "") * 6 end
    row.detail.GetStringWidth = function(self) return math.min(#tostring(self.text or "") * 6, self.width) end
    row.detail.width = 400
    ns.PostPanel.list:Refresh()
    row.detail.width = 60
    ns.PostPanel.list:Refresh()
    check("measured past a capped width, it is still shortened", row.detail.text, "20 @ 3s 00c")

    -- A List button showing a countdown says what it is waiting for.
    local button = ns.PostPanel.list.rows[1].post
    button.waitingLabel, button.waitTip = true, "spacing out requests to the auction house"
    button.scripts.OnEnter(button)
    check("hovering a waiting List says why first",
        GameTooltip.text:find("^|c%x+Waiting: spacing out requests") ~= nil, true)
    check("then what it will list", GameTooltip.text:find("List 20 of 20", 1, true) ~= nil, true)
end
