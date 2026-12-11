-- UI/BuyQuantity.lua: a Buy list search fills the auction house's quantity
-- box with what the queue still needs, and nothing else does.
--
-- Blizzard's commodity buy window is faked with the parts retail has
-- (CommoditiesBuyFrame.BuyDisplay, SetQuantitySelected, QuantityInput).

local ns = {}
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.RegisterEvent = function() end

local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end }

local shortfalls = { [2589] = 20 }
ns.Queue = {
    GetShoppingList = function()
        local lines = {}
        for itemID, shortfall in pairs(shortfalls) do
            lines[#lines + 1] = { itemID = itemID, shortfall = shortfall }
        end
        return lines
    end,
}

local savedFrame, savedHook, savedTimer = AuctionHouseFrame, hooksecurefunc, C_Timer

local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function RunTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end

-- hooksecurefunc on a table: run the hook after the original.
hooksecurefunc = function(t, method, hook)
    local original = t[method]
    t[method] = function(...)
        local a, b, c = original(...)
        hook(...)
        return a, b, c
    end
end

local function MakeBuyWindow(opts)
    opts = opts or {}
    local display = { quantity = 1 }
    function display:GetItemID() return self.itemID end
    if not opts.noSetter then
        function display:GetQuantitySelected() return self.quantity end
        function display:SetQuantitySelected(n) self.quantity = n end
    end
    if opts.inputOnly then
        display.QuantityInput = {
            InputBox = {
                GetNumber = function() return display.quantity end,
                SetNumber = function(_, n) display.quantity = n end,
            },
        }
    end

    local frame = { BuyDisplay = display, onShow = {} }
    function frame:SetItemIDAndPrice(itemID)
        -- Blizzard opens at 1 for each item it is set to.
        self.BuyDisplay.itemID = itemID
        self.BuyDisplay.quantity = 1
    end
    function frame:HookScript(script, fn) self.onShow[#self.onShow + 1] = fn end
    function frame:Show() for _, fn in ipairs(self.onShow) do fn(self) end end

    AuctionHouseFrame = { CommoditiesBuyFrame = frame }
    return frame, display
end

assert(loadfile(lfs_cwd .. "/UI/BuyQuantity.lua"))("Blackthornes_TS", ns)
local BQ = ns.BuyQuantity

-- Before the auction UI exists: nothing to hook, the probe says so.
AuctionHouseFrame = nil
assert(BQ:Hook() == false)
assert(BQ:ProbeText():find("open the auction house"), BQ:ProbeText())

local frame, display = MakeBuyWindow()
assert(BQ:Hook() == true)
assert(BQ:Hook() == false, "a frame is hooked once")
assert(BQ:ProbeText() == "yes", BQ:ProbeText())

-- A Buy list search for Copper Ore (20 short), then picking it: filled.
BQ:Want(2589, 20)
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 20, "filled with the shortfall, got " .. tostring(display.quantity))
assert(BQ:ProbeText() == "yes, last: filled 20", BQ:ProbeText())

-- Blizzard puts it back to 1 as its results arrive: the second look fills again.
display.quantity = 1
RunTimers()
assert(display.quantity == 20)

-- A number the player typed is left alone.
display.quantity = 7
RunTimers()
BQ:Fill()
assert(display.quantity == 7, "never write over the player's number")

-- Another item picked in the results: not the one searched for, left at 1.
frame:SetItemIDAndPrice(2770, 50)
assert(display.quantity == 1)

-- Bought 12 since: picking it again asks the queue now, and says 8.
shortfalls[2589] = 8
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 8, "the live shortfall, got " .. tostring(display.quantity))

-- Off the list now (bought it all): nothing still needed, nothing filled.
shortfalls[2589] = 0
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 1)
shortfalls[2589] = 20

-- Not on the list at all: the number the search had stands in.
BQ:Want(4306, 15)
frame:SetItemIDAndPrice(4306, 100)
assert(display.quantity == 15)

-- A search from anywhere else (no quantity) forgets: nothing filled.
BQ:Want(2589, nil)
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 1)
assert(BQ.want == nil)

-- A whole list searched at once (2026-10-14, the craft queue list's
-- Search): whichever item is picked fills with its own number.
BQ:WantMany({ [2589] = 20, [4306] = 15, [2770] = 0 })
assert(BQ.want == nil)
frame:SetItemIDAndPrice(4306, 100)
assert(display.quantity == 15, "the list's count, got " .. tostring(display.quantity))
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 20, "the live shortfall, got " .. tostring(display.quantity))
frame:SetItemIDAndPrice(2770, 50)
assert(display.quantity == 1, "a count under 1 fills nothing")
frame:SetItemIDAndPrice(2771, 50)
assert(display.quantity == 1, "an item not searched for fills nothing")
-- A single search after it forgets the list's.
BQ:Want(2589, 20)
assert(BQ.wants == nil)
frame:SetItemIDAndPrice(4306, 100)
assert(display.quantity == 1)
-- No counts at all forgets too.
BQ:WantMany(nil)
assert(BQ.want == nil and BQ.wants == nil)
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 1)

-- Turned off in Settings: nothing filled.
settings.fillBuyQuantity = false
BQ:Want(2589, 20)
frame:SetItemIDAndPrice(2589, 100)
assert(display.quantity == 1)
settings.fillBuyQuantity = nil

-- Shown some other way than SetItemIDAndPrice: the OnShow hook fills it.
display.itemID, display.quantity = 2589, 1
frame:Show()
assert(display.quantity == 20)

-- A client with only the input box still gets the number.
local frame2, display2 = MakeBuyWindow({ noSetter = true, inputOnly = true })
assert(BQ:Hook() == true)
assert(BQ:HasQuantityBox())
BQ:Want(2589, 20)
frame2:SetItemIDAndPrice(2589, 100)
assert(display2.quantity == 20, "set through the input box, got " .. tostring(display2.quantity))

-- No quantity box at all: nothing raises, the probe says so.
local frame3 = MakeBuyWindow({ noSetter = true })
BQ:Hook()
BQ:Want(2589, 20)
frame3:SetItemIDAndPrice(2589, 100)
assert(not BQ:HasQuantityBox())
assert(BQ:ProbeText():find("no quantity box"), BQ:ProbeText())

-- The bug seen in game (2026-10-10): Blizzard's buy window keeps a second
-- quantity in its list of listings, set to 1 for each new item, and every
-- redraw of that list tells the box its number. Written into the box alone,
-- the fill flashed up and went back to 1. Modelled the way retail has it.
do
    local savedMixin = AuctionHouseFrameMixin
    AuctionHouseFrameMixin = { Event = { CommoditiesQuantitySelectionChanged = "QtyChanged" } }

    local listeners = {}
    local house = {}
    function house:TriggerEvent(event, ...)
        for _, fn in ipairs(listeners[event] or {}) do fn(...) end
    end

    local display = { quantity = 1 }
    function display:GetItemID() return self.itemID end
    function display:GetQuantitySelected() return self.quantity end
    function display:SetQuantitySelected(n) self.quantity = n end

    local list = { quantitySelected = 1, onShow = {} }
    function list:SetItemID(itemID) self.itemID = itemID; self.quantitySelected = 1 end
    function list:Refresh()
        house:TriggerEvent("QtyChanged", self.quantitySelected)
    end
    function list:HookScript(_, fn) self.onShow[#self.onShow + 1] = fn end

    listeners.QtyChanged = {
        function(n) display:SetQuantitySelected(n) end,
        function(n) list.quantitySelected = n end,
    }

    local frame = { BuyDisplay = display, ItemList = list }
    function frame:SetItemIDAndPrice(itemID)
        display.itemID, display.quantity = itemID, 1
        list:SetItemID(itemID)
    end
    function frame:HookScript() end
    house.CommoditiesBuyFrame = frame
    AuctionHouseFrame = house

    assert(BQ:Hook() == true)
    BQ:Want(2589, 20)
    frame:SetItemIDAndPrice(2589, 100)
    assert(display.quantity == 20, "filled, got " .. tostring(display.quantity))
    -- Results arrive and the list redraws: the number stays.
    list:Refresh()
    assert(display.quantity == 20, "the list put the box back to " .. tostring(display.quantity))
    assert(list.quantitySelected == 20)
    RunTimers()
    list:Refresh()
    assert(display.quantity == 20)

    -- The player types 5: the list redraws and 5 stays, the fill keeps out.
    house:TriggerEvent("QtyChanged", 5)
    RunTimers()
    BQ:Fill()
    list:Refresh()
    assert(display.quantity == 5, "never write over the player's number")

    -- The list shows after the window: its own OnShow fills it again.
    display.quantity, list.quantitySelected = 1, 1
    for _, fn in ipairs(list.onShow) do fn(list) end
    list:Refresh()
    assert(display.quantity == 20)

    AuctionHouseFrameMixin = savedMixin
end

-- The bug seen in game (2026-12-04): Search all on the Buy tab sums what
-- the crates in the bags need with what the queue needs, but picking the
-- item asked only the queue again. Wool Cloth the queue already had enough
-- of, for a crate short 20, opened at 1.
do
    local frame = MakeBuyWindow()
    BQ:Hook()
    settings.crateShoppingList = true
    local crateLines = { { kind = "crate", itemID = 2592, shortfall = 20 } }
    ns.MerchantsFavor = { CrateShoppingLines = function() return crateLines, 1 end }
    ns.PostPanel = { ShowsCrates = function() return settings.crateShoppingList == true end }

    shortfalls[2592] = 0
    BQ:WantMany({ [2592] = 20 })
    frame:SetItemIDAndPrice(2592, 100)
    assert(frame.BuyDisplay.quantity == 20, "the crates' 20, got " .. tostring(frame.BuyDisplay.quantity))

    -- Both short: the queue's 5 and the crates' 20.
    shortfalls[2592] = 5
    BQ:WantMany({ [2592] = 25 })
    frame:SetItemIDAndPrice(2592, 100)
    assert(frame.BuyDisplay.quantity == 25, "both, got " .. tostring(frame.BuyDisplay.quantity))

    -- A crate line bought from a vendor is not searched, so not counted.
    crateLines[1].fromVendor = true
    frame:SetItemIDAndPrice(2592, 100)
    assert(frame.BuyDisplay.quantity == 5, "the queue's 5 only, got " .. tostring(frame.BuyDisplay.quantity))
    crateLines[1].fromVendor = nil

    -- Crates off the Buy tab: only the queue counts.
    settings.crateShoppingList = nil
    frame:SetItemIDAndPrice(2592, 100)
    assert(frame.BuyDisplay.quantity == 5, "crates hidden, got " .. tostring(frame.BuyDisplay.quantity))

    shortfalls[2592] = nil
    ns.MerchantsFavor, ns.PostPanel = nil, nil
end

-- The bug seen in game (2026-12-11): Search all, then picking Wool Cloth or
-- Medium Leather, opened at 1 every time. Modelled the way retail orders
-- it: the buy window is still hidden when its item is set, so neither half
-- hears the quantity message and the number goes in the box alone. The
-- listings of a material with a great many of them arrive after the second
-- look, and the list's redraw puts its own 1 back in the box.
do
    local savedMixin = AuctionHouseFrameMixin
    AuctionHouseFrameMixin = { Event = { CommoditiesQuantitySelectionChanged = "QtyChanged" } }

    local listeners = {}
    local house = {}
    function house:TriggerEvent(event, ...)
        for _, fn in pairs(listeners[event] or {}) do fn(...) end
    end

    local typing = {}
    local box = { HookScript = function(_, script, fn) typing[script] = fn end }
    local display = { quantity = 1, QuantityInput = { InputBox = box } }
    function display:GetItemID() return self.itemID end
    function display:GetQuantitySelected() return self.quantity end
    function display:SetQuantitySelected(n) self.quantity = n end

    local list = { quantitySelected = 1 }
    function list:SetItemID(itemID) self.itemID = itemID; self.quantitySelected = 1 end
    function list:RefreshScrollFrame()
        house:TriggerEvent("QtyChanged", self.quantitySelected)
    end
    function list:HookScript() end

    local frame = { BuyDisplay = display, ItemList = list, shown = false, onShow = {} }
    function frame:SetItemIDAndPrice(itemID)
        display.itemID, display.quantity = itemID, 1
        list:SetItemID(itemID)
    end
    function frame:HookScript(script, fn) if script == "OnShow" then self.onShow[#self.onShow + 1] = fn end end
    -- Shown: both halves start to listen. Hidden: they stop.
    function frame:Show()
        self.shown = true
        listeners.QtyChanged = {
            function(n) display:SetQuantitySelected(n) end,
            function(n) list.quantitySelected = n end,
        }
        for _, fn in ipairs(self.onShow) do fn(self) end
    end
    function frame:Hide() self.shown = false; listeners.QtyChanged = nil end
    house.CommoditiesBuyFrame = frame
    AuctionHouseFrame = house

    assert(BQ:Hook() == true)
    shortfalls[2592] = 25
    BQ:WantMany({ [2592] = 25, [2318] = 10 })

    -- Picked in the results: item set while hidden, then shown.
    frame:SetItemIDAndPrice(2592, 100)
    frame:Show()
    RunTimers()
    -- The listings arrive late; the list redraws with its 1.
    list:RefreshScrollFrame()
    assert(display.quantity == 25, "the list put the box back to " .. tostring(display.quantity))
    assert(list.quantitySelected == 25)
    list:RefreshScrollFrame()
    assert(display.quantity == 25)

    -- The player types 1 themselves: it stays 1 as the list redraws.
    if typing.OnChar then typing.OnChar(box) end
    house:TriggerEvent("QtyChanged", 1)
    list:RefreshScrollFrame()
    assert(display.quantity == 1, "never write over the player's number, got " .. tostring(display.quantity))

    -- Back to the results and Medium Leather picked: filled again.
    frame:Hide()
    shortfalls[2318] = 10
    frame:SetItemIDAndPrice(2318, 100)
    frame:Show()
    RunTimers()
    list:RefreshScrollFrame()
    assert(display.quantity == 10, "the next pick, got " .. tostring(display.quantity))

    -- Bought: Blizzard puts 1 back and the list redraws; that 1 stays.
    BQ:Bought()
    house:TriggerEvent("QtyChanged", 1)
    list:RefreshScrollFrame()
    assert(display.quantity == 1, "not filled again after a buy, got " .. tostring(display.quantity))

    shortfalls[2592], shortfalls[2318] = nil, nil
    AuctionHouseFrameMixin = savedMixin
end

-- A frame whose parts raise when touched: still no error.
AuctionHouseFrame = setmetatable({}, { __index = function() error("secret") end })
assert(BQ:Fill(2589) == false)
assert(BQ:Hook() == false)

AuctionHouseFrame, hooksecurefunc, C_Timer = savedFrame, savedHook, savedTimer
print("test_buyquantity: ok")
