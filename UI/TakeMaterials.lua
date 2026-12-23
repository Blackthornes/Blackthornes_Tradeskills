-- Blackthornes Tradeskills -- UI/TakeMaterials.lua
-- The bank window's Take Materials button (a player's request, 2026-12-21).
--
-- Buy Materials' twin at the bank: one click takes out what the queued
-- crafts still need (Butler:FromBank says what). It is for players without
-- Blackthornes Butler, whose own windows have the same button, so it never
-- shows while Butler is loaded. It shows only when the bank holds something
-- the queue wants, and it goes when that is in the bags.
--
-- Whole stacks move, one a step, smallest first, with
-- C_Container.UseContainerItem, as Butler's Take from bank does (it works
-- from addon code on Forever). With the bank shut that call would eat, wear
-- or open an item, so each slot is read again just before it moves: a shut
-- bank reads as empty slots, and nothing is used.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local TakeMaterials = ns.NewModule("TakeMaterials")

local Util = ns.Util

-- Seconds between looks at a stack on its way to the bags.
TakeMaterials.STEP = 0.2
-- Looks before a stack that stays put means there is no room for it: a few
-- when the game has let go of it, more while it is still locked in a move.
TakeMaterials.LOOKS = 3
TakeMaterials.LOCKED_LOOKS = 15
-- Bank and queue changes come in bursts; one look serves them all.
TakeMaterials.WAIT = 0.2
-- Lines in the hover before "and N more", as on Buy Materials.
TakeMaterials.HOVER_LINES = 10

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
end

--- Does the game's bank window show? A bank addon may keep it hidden.
local function FrameShown()
    local frame = rawget(_G, "BankFrame")
    if type(frame) ~= "table" or type(frame.IsVisible) ~= "function" then return false end
    local ok, shown = pcall(frame.IsVisible, frame)
    return ok and shown == true
end

--- Is the bank open? A bank window seen this visit and gone since means it
--- shut, even if the game never said so.
function TakeMaterials:BankOpen()
    if not (ns.Inventory and ns.Inventory.bankOpen) then return false end
    if FrameShown() then
        self.frameSeen = true
        return true
    end
    return not self.frameSeen
end

--- What a container slot holds now: itemID, count, locked. nil when empty.
local function ReadSlot(bag, slot)
    local ok, itemID, count, locked = pcall(function()
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if type(info) ~= "table" or not info.itemID then return nil end
        return info.itemID + 0, (tonumber(info.stackCount) or 1) + 0, info.isLocked == true
    end)
    if not ok then return nil end
    return itemID, count, locked
end

--- The bank stacks one click takes, and what they add up to by item.
-- @return { { bag, slot, itemID, count } }, { { itemID, count } }
function TakeMaterials:Plan()
    local wants = ns.Butler and ns.Butler.FromBank and ns.Butler:FromBank()
    if type(wants) ~= "table" or next(wants) == nil then return {}, {} end

    local stacks = {}
    for _, bag in ipairs(ns.Inventory:GetBankBags()) do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        for slot = 1, (ok and tonumber(slots)) or 0 do
            local itemID, count, locked = ReadSlot(bag, slot)
            if itemID and wants[itemID] and not locked then
                stacks[#stacks + 1] = { bag = bag, slot = slot, itemID = itemID, count = count }
            end
        end
    end
    table.sort(stacks, function(a, b)
        if a.count ~= b.count then return a.count < b.count end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)

    local steps, taken = {}, {}
    for _, stack in ipairs(stacks) do
        local have = taken[stack.itemID] or 0
        if have < wants[stack.itemID] then
            steps[#steps + 1] = stack
            taken[stack.itemID] = have + stack.count
        end
    end

    local items = {}
    for itemID, count in pairs(taken) do items[#items + 1] = { itemID = itemID, count = count } end
    table.sort(items, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.itemID < b.itemID
    end)
    return steps, items
end

--- Free slots in the bags, 0 when the game won't say.
function TakeMaterials.FreeSlots()
    return ns.BagsFull and ns.BagsFull:CountFree() or 0
end

--- Take them out, one stack a step, from the player's click.
function TakeMaterials:Take()
    if self.taking or InCombat() or not self:BankOpen() then return end
    if not Util.HasFunction("C_Container.UseContainerItem") then return end

    local steps = self:Plan()
    if #steps == 0 then
        self:Update()
        return
    end

    self.taking, self.full = true, nil
    self:Update()
    local visit, index = self.visit, 0

    local function Finish(full)
        -- A later visit has started afresh; leave it alone.
        if TakeMaterials.visit ~= visit then return end
        TakeMaterials.taking = false
        TakeMaterials.full = full and TakeMaterials.FreeSlots() or nil
        ns.Inventory:InvalidateBagCounts()
        TakeMaterials:Update()
    end

    local function Stopped()
        return TakeMaterials.visit ~= visit or InCombat() or not TakeMaterials:BankOpen()
    end

    local Next

    local function Look(step, looks)
        C_Timer.After(TakeMaterials.STEP, function()
            if Stopped() then return Finish() end
            local itemID, _, locked = ReadSlot(step.bag, step.slot)
            if itemID ~= step.itemID then return Next() end
            if looks >= (locked and TakeMaterials.LOCKED_LOOKS or TakeMaterials.LOOKS) then
                return Finish(true)
            end
            Look(step, looks + 1)
        end)
    end

    function Next()
        if Stopped() then return Finish() end
        index = index + 1
        local step = steps[index]
        if not step then return Finish() end
        if ReadSlot(step.bag, step.slot) ~= step.itemID then return Next() end
        pcall(C_Container.UseContainerItem, step.bag, step.slot)
        Look(step, 1)
    end

    Next()
end

function TakeMaterials:Create()
    if self.button then return self.button end
    local button = ns.UI.MerchantPlaque(function() TakeMaterials:Take() end)
    -- A bank addon may park the game's window off the screen.
    button:SetClampedToScreen(true)
    button:Hide()
    self.button = button
    return button
end

function TakeMaterials:Hide()
    if self.button then self.button:Hide() end
end

--- "Take Materials Button:" in Settings.
function TakeMaterials:IsOn()
    return not (ns.Config and ns.Config:Get("takeMaterialsButton") == false)
end

--- Show, hide and word the button for what the bank holds now.
function TakeMaterials:Update()
    if not self:IsOn() or not self:BankOpen() or InCombat() or ns.UI.ButlerLoaded() then return self:Hide() end

    local items
    if not self.taking then
        items = select(2, self:Plan())
        if #items == 0 then return self:Hide() end
    end

    local button = self:Create()
    button:ClearAllPoints()
    if FrameShown() then
        button:SetPoint("BOTTOMRIGHT", _G.BankFrame, "TOPRIGHT", -4, 4)
    else
        button:SetPoint("TOP", UIParent, "TOP", 0, -180)
    end

    if self.taking then
        button:SetLines(L["Taking"])
        button:SetSecondColor()
        button:SetEnabledState(false)
        button.tooltipText = nil
        button:Show()
        return
    end

    -- `full` is how many slots were free when a stack found no room (a
    -- reagent bag may have some it can't use). It holds until one more is
    -- free; a click tries again all the same.
    if self.full and self.FreeSlots() > self.full then self.full = nil end

    button:SetLines(L["Take Materials"], self.full and L["No room in your bags"]
        or L.Format(#items == 1 and "%d item" or "%d items", #items))
    if self.full then
        button:SetSecondColor(ns.Theme.Unpack("loss"))
    else
        button:SetSecondColor()
    end
    button:SetEnabledState(true)
    button:SetGlowing(not self.full)

    local lines = {}
    for index = 1, math.min(#items, self.HOVER_LINES) do
        lines[index] = ("%dx %s"):format(items[index].count, Util.GetItemLabel(items[index].itemID))
    end
    if #items > self.HOVER_LINES then
        lines[#lines + 1] = L.Format("and %d more", #items - self.HOVER_LINES)
    end
    button.tooltipText = table.concat(lines, "\n")
    button:Show()
end

--- The bank, the bags or the queue changed: look again in a moment. Only at
--- the bank, and never with Butler loaded.
function TakeMaterials:Changed()
    if self.waiting or not self:IsOn() or not (ns.Inventory and ns.Inventory.bankOpen) or ns.UI.ButlerLoaded() then return end
    self.waiting = true
    C_Timer.After(self.WAIT, function()
        TakeMaterials.waiting = false
        TakeMaterials:Update()
    end)
end

function TakeMaterials:OnEnable()
    self.visit = 0

    ns.RegisterEvent(self, "BANKFRAME_OPENED", function()
        TakeMaterials.visit = TakeMaterials.visit + 1
        TakeMaterials.taking, TakeMaterials.full, TakeMaterials.frameSeen = false, nil, nil
        TakeMaterials:Changed()
    end)
    ns.RegisterEvent(self, "BANKFRAME_CLOSED", function()
        TakeMaterials.visit = TakeMaterials.visit + 1
        TakeMaterials.taking = false
        TakeMaterials:Hide()
    end)
    ns.RegisterEvent(self, "PLAYER_REGEN_DISABLED", function() TakeMaterials:Hide() end)
    ns.RegisterEvent(self, "PLAYER_REGEN_ENABLED", function() TakeMaterials:Changed() end)
end
