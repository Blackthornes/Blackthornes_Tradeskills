-- Blackthornes Tradeskills -- UI/EnchantSheet.lua
-- Enchant by the Sheet (the owner picked it, 2026-12-08, mockup 5 in the
-- project files, Docs/mockups/ts-enchant-fit/): with the character sheet
-- and the game's Enchanting window both open, the Enchanting window, the
-- sheet and our main window did not fit on his screen. So while both are
-- open, and never in a fight, our own small Enchanting panel sits right of
-- the character sheet: Search, the queued enchants under "Next:", every
-- enchant you know, then the item picked (Replaces:, Cost:) and Enchant.
--
-- The game's Enchanting window goes out of sight under `ns.Veil` (faded, no
-- mouse; never its own Hide or Show) and stays open, so the trade skill is
-- still open and casting works as it does from the enchant strip. It comes
-- back when the sheet closes, a fight starts, the panel's close gem is
-- clicked or the switch is turned off. Gear slots on the sheet that take
-- the picked enchant glow, and clicking one picks it. The main window and
-- the craft pane fold into their round buttons while the panel shows, and
-- open again after.
--
-- What it reads and casts is Logic/EnchantWindow.lua, the same as the strip:
-- one click, or Put It On (a secure /use, set only out of a fight), or the
-- item's own slot clicked while the spell waits. Off unless ticked
-- (`enchantBySheet`, never rename it).

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local EnchantSheet = ns.NewModule("EnchantSheet")

local Theme = ns.Theme
local Widgets = ns.Widgets

EnchantSheet.WIDTH = 340
EnchantSheet.MIN_HEIGHT = 520
EnchantSheet.GAP = 4
EnchantSheet.ROW = 26
EnchantSheet.HEADING = 22
EnchantSheet.INSET = 10
EnchantSheet.FOOT = 104
EnchantSheet.SETTLE = 0.2

-- The game's windows the panel stands in for, first that exists wins.
EnchantSheet.GAME_WINDOWS = { "ProfessionsFrame", "TradeSkillFrame" }

local function InCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, value = pcall(InCombatLockdown)
    return ok and value == true
end

local function Logic() return ns.EnchantWindow end

local function Visible(frame)
    if type(frame) ~= "table" or type(frame.IsVisible) ~= "function" then return false end
    local ok, shown = pcall(frame.IsVisible, frame)
    return ok and shown and true or false
end

local function ItemIDOf(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function NameOf(link)
    return type(link) == "string" and link:match("|h%[(.-)%]|h") or link
end

--------------------------------------------------------------------------------
-- When it shows (pure parts first)
--------------------------------------------------------------------------------

function EnchantSheet:IsOn()
    return ns.Config and ns.Config:Get("enchantBySheet") == true or false
end

function EnchantSheet:SetOn(on)
    ns.Config:Set("enchantBySheet", on and true or false)
    self:Update()
end

--- Should the panel be up? Pure on what it is given.
function EnchantSheet.ShouldShow(state)
    return state.on and state.open and state.enchanting and state.sheet
        and not state.combat and not state.dismissed and true or false
end

--- The character sheet with its gear slots showing.
function EnchantSheet.SheetUp()
    local sheet = _G.CharacterFrame
    if not Visible(sheet) then return false end
    local doll = _G.PaperDollFrame
    if type(doll) == "table" and type(doll.IsVisible) == "function" then return Visible(doll) end
    return true
end

--- The game's profession window, read only, or nil.
function EnchantSheet.GameWindow()
    for _, name in ipairs(EnchantSheet.GAME_WINDOWS) do
        local frame = _G[name]
        if type(frame) == "table" then return frame end
    end
    return nil
end

--- The queued enchants this character makes, in queue order:
--- { { recipeID, count, enchant } }. Pure on the queue and the enchants.
function EnchantSheet.QueuedEnchants(queue, find, isMine)
    local rows, seen = {}, {}
    for _, entry in ipairs(queue or {}) do
        local enchant = find(entry.recipeID)
        if enchant and not seen[entry.recipeID] and (not isMine or isMine(entry))
            and (tonumber(entry.quantity) or 0) > 0 then
            seen[entry.recipeID] = true
            rows[#rows + 1] = { recipeID = entry.recipeID, count = entry.quantity, enchant = enchant }
        end
    end
    return rows
end

--- The list's rows: "Next:" and the queued enchants, a gap, then every
--- enchant that matches the search (plain words, any case). Pure.
function EnchantSheet.Rows(queued, enchants, search)
    local words = type(search) == "string" and search:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    local function Matches(enchant)
        if words == "" then return true end
        return tostring(enchant.name or ""):lower():find(words, 1, true) ~= nil
    end
    local rows = {}
    local next = {}
    for _, data in ipairs(queued or {}) do
        if Matches(data.enchant) then next[#next + 1] = data end
    end
    if #next > 0 then
        rows[#rows + 1] = { heading = L["Next:"] }
        for _, data in ipairs(next) do
            rows[#rows + 1] = { enchant = data.enchant, count = data.count, queued = true }
        end
        rows[#rows + 1] = { gap = true }
    end
    for _, enchant in ipairs(enchants or {}) do
        if Matches(enchant) then rows[#rows + 1] = { enchant = enchant } end
    end
    return rows
end

--- The enchant to start on: the first queued, else the game's pick or the
--- last used (EnchantWindow:StartPick).
function EnchantSheet.StartRecipe(queued, startPick)
    if queued and queued[1] then return queued[1].recipeID end
    return startPick
end

--- The item to start on: Equipment's best pick or the one picked before,
--- else the first (worn first).
function EnchantSheet.StartItem(items, keep)
    local logic = Logic()
    local start = logic and logic.StartItem(items, keep)
    return start or (items and items[1]) or nil
end

--- "Replaces: +1 Spirit   Cost: 1s 40c". Pure, given the money words.
function EnchantSheet.InfoLine(entry, cost, money)
    local parts = {}
    if entry then
        parts[#parts + 1] = L["Replaces:"] .. " " .. (entry.current or L["Nothing"])
    end
    if cost and cost > 0 and money then
        parts[#parts + 1] = L["Cost:"] .. " " .. money(cost)
    end
    return table.concat(parts, "   ")
end

--------------------------------------------------------------------------------
-- Building
--------------------------------------------------------------------------------

function EnchantSheet:Build()
    if self.frame then return self.frame end
    local INSET = EnchantSheet.INSET

    local frame = CreateFrame("Frame", "BlackthornesTSEnchantSheet", UIParent)
    frame:SetSize(EnchantSheet.WIDTH, EnchantSheet.MIN_HEIGHT)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetClampedToScreen(true)
    frame:Hide()
    self.frame = frame

    Theme.Fill(frame, "window")
    if ns.Titanforged then
        ns.Titanforged:Dress(frame, { close = function() EnchantSheet:Dismiss() end })
    else
        Theme.Border(frame, "accentHi")
    end

    self.title = Theme.CreateLabel(frame, "normal", "accent")
    self.title:SetPoint("TOPLEFT", INSET + 4, -INSET)
    self.title:SetPoint("RIGHT", frame, "RIGHT", -40, 0)
    self.title:SetJustifyH("LEFT")

    self.search = Widgets.CreateSearchBox(frame, L["Search"], function(text)
        EnchantSheet.searchText = text
        EnchantSheet.first = 1
        EnchantSheet:DrawList()
    end)
    self.search:SetPoint("TOPLEFT", INSET, -(INSET + 22))
    self.search:SetPoint("TOPRIGHT", -INSET, -(INSET + 22))

    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", self.search, "BOTTOMLEFT", -4, -8)
    list:SetPoint("TOPRIGHT", self.search, "BOTTOMRIGHT", 4, -8)
    list:SetPoint("BOTTOM", frame, "BOTTOM", 0, EnchantSheet.FOOT)
    list.lines = {}
    self.list = list
    frame:SetScript("OnMouseWheel", function(_, delta)
        EnchantSheet.first = math.max(1, (EnchantSheet.first or 1) - delta * 3)
        EnchantSheet:DrawList()
    end)

    -- The foot: a rule, the item and the Enchant button.
    local rule = frame:CreateTexture(nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT", INSET, EnchantSheet.FOOT - 4)
    rule:SetPoint("BOTTOMRIGHT", -INSET, EnchantSheet.FOOT - 4)
    rule:SetHeight(1)
    rule:SetColorTexture(Theme.Unpack("border", 0.6))

    self.button = Widgets.CreateButton(frame, L["Enchant"], function()
        EnchantSheet:EnchantClicked()
    end, { primary = true, height = 26 })
    self.button:SetPoint("BOTTOMLEFT", INSET, INSET)
    self.button:SetPoint("BOTTOMRIGHT", -INSET, INSET)

    local slot = CreateFrame("Button", nil, frame)
    slot:SetSize(46, 46)
    slot:SetPoint("BOTTOMLEFT", self.button, "TOPLEFT", 0, 10)
    slot.fill = slot:CreateTexture(nil, "BACKGROUND")
    slot.fill:SetAllPoints()
    slot.fill:SetColorTexture(Theme.Unpack("glassActive", 0.95))
    Theme.Border(slot, "accent")
    slot.edge = slot:CreateTexture(nil, "BORDER")
    slot.edge:SetPoint("TOPLEFT")
    slot.edge:SetPoint("BOTTOMLEFT")
    slot.edge:SetWidth(3)
    slot.edge:SetColorTexture(Theme.Unpack("accentHi"))
    slot.icon = Theme.CreateItemIcon(slot, 40)
    slot.icon:SetPoint("CENTER")
    slot:SetScript("OnEnter", function(self)
        local entry = EnchantSheet.item
        if not (entry and entry.link) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, entry.link)
        GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.slot = slot

    self.name = Theme.CreateLabel(frame, "normal", "text")
    self.name:SetPoint("TOPLEFT", slot, "TOPRIGHT", 10, -4)
    self.name:SetPoint("RIGHT", frame, "RIGHT", -INSET, 0)
    self.name:SetJustifyH("LEFT")
    self.name:SetWordWrap(true)
    self.info = Theme.CreateLabel(frame, "small", "muted")
    self.info:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -4)
    self.info:SetPoint("RIGHT", frame, "RIGHT", -INSET, 0)
    self.info:SetJustifyH("LEFT")
    self.info:SetWordWrap(true)

    -- Nothing you have can take it: one line where the item would be.
    self.empty = Theme.CreateLabel(frame, "normal", "muted", "CENTER")
    self.empty:SetPoint("BOTTOMLEFT", self.button, "TOPLEFT", 0, 22)
    self.empty:SetPoint("BOTTOMRIGHT", self.button, "TOPRIGHT", 0, 22)
    self.empty:SetWordWrap(true)
    self.empty:SetText(L["Nothing you have can take this enchant."])
    self.empty:Hide()

    frame:SetScript("OnHide", function()
        EnchantSheet:Disarm()
        EnchantSheet:HideGlows()
    end)
    return frame
end

local function ListLine(list, index)
    local line = list.lines[index]
    if line then return line end
    line = CreateFrame("Button", nil, list)
    line.fill = line:CreateTexture(nil, "BACKGROUND")
    line.fill:SetAllPoints()
    line.edge = line:CreateTexture(nil, "BORDER")
    line.edge:SetPoint("TOPLEFT")
    line.edge:SetPoint("BOTTOMLEFT")
    line.edge:SetWidth(3)
    line.edge:SetColorTexture(Theme.Unpack("accentHi"))
    line.rule = line:CreateTexture(nil, "BORDER")
    line.rule:SetPoint("BOTTOMLEFT")
    line.rule:SetPoint("BOTTOMRIGHT")
    line.rule:SetHeight(1)
    line.rule:SetColorTexture(Theme.Unpack("border", 0.6))
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(18, 18)
    line.icon:SetPoint("LEFT", 8, 0)
    line.right = Theme.CreateLabel(line, "small", "text", "RIGHT")
    line.right:SetPoint("RIGHT", -8, 0)
    line.name = Theme.CreateLabel(line, "normal", "text")
    line.name:SetPoint("LEFT", line.icon, "RIGHT", 8, 0)
    line.name:SetPoint("RIGHT", line.right, "LEFT", -6, 0)
    line.name:SetJustifyH("LEFT")
    line.name:SetWordWrap(true)
    line:SetScript("OnEnter", function(self)
        if not self.enchant then return end
        self.fill:SetColorTexture(Theme.Unpack("glassHover", 0.95))
        self.edge:Show()
    end)
    line:SetScript("OnLeave", function(self)
        if self.paint then self.paint() end
    end)
    line:SetScript("OnClick", function(self)
        if self.enchant then EnchantSheet:Pick(self.enchant.recipeID) end
    end)
    list.lines[index] = line
    return line
end

--- Draw the rows that fit, from `first`. Only this list is redrawn.
function EnchantSheet:DrawList()
    local list = self.list
    if not list then return end
    local logic = Logic()
    local rows = EnchantSheet.Rows(self.queued, logic and logic.enchants or {}, self.searchText)
    local room = list:GetHeight() or 0
    if room <= 0 then room = EnchantSheet.MIN_HEIGHT - 160 end
    local most = math.max(1, math.floor(room / EnchantSheet.ROW))
    local first = math.max(1, math.min(self.first or 1, #rows - most + 1))
    self.first = first

    local y, shown, band = 0, 0, 0
    for index = first, #rows do
        local data = rows[index]
        local height = data.heading and EnchantSheet.HEADING or (data.gap and 10) or EnchantSheet.ROW
        if y + height > room then break end
        shown = shown + 1
        local line = ListLine(list, shown)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetPoint("TOPRIGHT", 0, -y)
        line:SetHeight(height)
        line.enchant = data.enchant
        line.edge:Hide()
        if data.heading or data.gap then
            line.icon:Hide()
            line.name:SetText(data.heading or "")
            line.name:SetTextColor(Theme.Unpack("accent"))
            line.right:SetText("")
            line.fill:SetColorTexture(Theme.Unpack("glassAlt", 0))
            line.rule:SetShown(data.gap == true)
            line.paint = nil
            band = 0
        else
            band = band + 1
            local enchant = data.enchant
            line.icon:SetTexture(enchant.icon or [[Interface\Icons\Trade_Engraving]])
            line.icon:Show()
            line.name:SetText(enchant.name or "")
            line.name:SetTextColor(Theme.Unpack("text"))
            line.right:SetText(data.count and ("x%d"):format(data.count) or "")
            local picked = enchant.recipeID == self.recipeID and (data.queued or not self.pickedQueued)
            local glass = picked and "glassActive" or (band % 2 == 0 and "glassAlt" or "glass")
            line.paint = function()
                line.fill:SetColorTexture(Theme.Unpack(glass, 0.95))
                line.edge:SetShown(picked)
            end
            line.paint()
            line.rule:Show()
        end
        line:Show()
        y = y + height
    end
    for index = shown + 1, #list.lines do list.lines[index]:Hide() end
end

--------------------------------------------------------------------------------
-- Showing and hiding
--------------------------------------------------------------------------------

--- Lay the panel right of the character sheet, as tall as the sheet.
function EnchantSheet:Place()
    local frame, sheet = self.frame, _G.CharacterFrame
    if not (frame and sheet) then return false end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", sheet, "TOPRIGHT", EnchantSheet.GAP, 0)
    local okHeight, height = pcall(sheet.GetHeight, sheet)
    local okScale, scale = pcall(sheet.GetEffectiveScale, sheet)
    local mine = frame:GetEffectiveScale()
    if okHeight and okScale and type(height) == "number" and type(scale) == "number" and mine > 0 then
        height = height * scale / mine
    else
        height = 0
    end
    frame:SetHeight(math.max(EnchantSheet.MIN_HEIGHT, height))
    local okStrata, strata = pcall(sheet.GetFrameStrata, sheet)
    local okLevel, level = pcall(sheet.GetFrameLevel, sheet)
    if okStrata and strata then pcall(frame.SetFrameStrata, frame, strata) end
    if okLevel and type(level) == "number" then pcall(frame.SetFrameLevel, frame, level + 30) end
    return true
end

--- What stands now, for ShouldShow.
function EnchantSheet:State()
    local logic = Logic()
    local on = self:IsOn()
    local open = self.open and true or false
    return {
        on = on,
        open = open,
        enchanting = on and open and logic and logic:EnchantingOpen() or false,
        sheet = on and open and EnchantSheet.SheetUp() or false,
        combat = InCombat(),
        dismissed = self.dismissed,
    }
end

--- Is the panel up?
function EnchantSheet:IsUp()
    return self.frame ~= nil and self.frame:IsShown() and true or false
end

--- Show, hide or redraw for how things stand.
function EnchantSheet:Update()
    local logic = Logic()
    if not logic then return end
    local state = self:State()
    if not EnchantSheet.ShouldShow(state) then
        self:Leave()
        return
    end
    if not logic.enchants and not logic.worker then
        logic:ReadEnchants(function() EnchantSheet:Update() end)
    end
    local frame = self:Build()
    if not self:Place() then
        self:Leave()
        return
    end
    local coming = not frame:IsShown()
    frame:Show()
    if coming then self:Enter() else self:FoldMain() end
    self:Refresh(coming)
end

--- The panel just came up: the game's window steps out of sight, our main
--- window folds and the strips under the game's recipe step away.
function EnchantSheet:Enter()
    local game = EnchantSheet.GameWindow()
    if game and ns.Veil and not InCombat() then
        ns.Veil:Cover(game)
        self.veiled = game
    end
    self.folded, self.tried = {}, {}
    self:FoldMain()
    if ns.EnchantWindowUI and ns.EnchantWindowUI.frame then ns.EnchantWindowUI.frame:Hide() end
    if ns.CraftStrip and ns.CraftStrip.frame then ns.CraftStrip.frame:Hide() end
end

--- Fold our windows that show, each once while the panel is up: one the
--- player opens again from its button stays open.
function EnchantSheet:FoldMain()
    local FoldWindow = ns.FoldWindow
    if not (FoldWindow and FoldWindow.Fold and self.tried) then return end
    for _, frame in ipairs(EnchantSheet.MainWindows()) do
        if not self.tried[frame] and Visible(frame) and not FoldWindow:IsFolded(frame) then
            self.tried[frame] = true
            local ok, done = pcall(FoldWindow.Fold, FoldWindow, frame)
            if ok and done then self.folded[#self.folded + 1] = frame end
        end
    end
end

--- The panel goes: the game's window comes back, and what we folded opens.
function EnchantSheet:Leave()
    local was = self.frame and self.frame:IsShown()
    if self.frame then self.frame:Hide() end
    if self.veiled and ns.Veil then
        if ns.Veil:Uncover(self.veiled) then self.veiled = nil end
    end
    local FoldWindow = ns.FoldWindow
    for _, frame in ipairs(self.folded or {}) do
        if FoldWindow and FoldWindow:IsFolded(frame) then pcall(FoldWindow.Unfold, FoldWindow, frame) end
    end
    self.folded, self.tried = nil, nil
    if was then
        if ns.EnchantWindowUI and ns.EnchantWindowUI.Update then ns.EnchantWindowUI:Update() end
        local panel = ns.CraftPanel
        if panel and panel.stripMode and ns.CraftStrip then ns.CraftStrip:Show() end
    end
end

--- Our windows that fold while the panel shows: the one window, the
--- Tradeskills window and the craft pane.
function EnchantSheet.MainWindows()
    local list = {}
    local one = rawget(_G, "BlackthornesOneWindow")
    if type(one) == "table" then list[#list + 1] = one end
    if ns.UI and type(ns.UI.window) == "table" then list[#list + 1] = ns.UI.window end
    if ns.CraftPanel and type(ns.CraftPanel.frame) == "table" then list[#list + 1] = ns.CraftPanel.frame end
    return list
end

--- The close gem: the game's window comes back until the sheet or the
--- Enchanting window is opened again.
function EnchantSheet:Dismiss()
    self.dismissed = true
    self:Update()
end

--------------------------------------------------------------------------------
-- Picking and drawing
--------------------------------------------------------------------------------

function EnchantSheet:ReadQueue()
    local logic, queue = Logic(), ns.Queue
    local find = function(recipeID) return logic:Find(recipeID) end
    local isMine = queue and queue.IsMine and function(entry) return queue:IsMine(entry) end
    self.queued = EnchantSheet.QueuedEnchants(queue and queue:GetAll() or {}, find, isMine)
end

function EnchantSheet:Pick(recipeID)
    if recipeID == self.recipeID then return end
    self.recipeID = recipeID
    self.item, self.itemsKey = nil, nil
    Logic():Remember(recipeID)
    self:Refresh()
end

--- The items the picked enchant fits, read again only when something moved.
function EnchantSheet:ReadItems()
    local key = tostring(self.recipeID) .. ":" .. tostring(self.bagsVersion or 0)
    if key == self.itemsKey and self.items then return self.items end
    self.itemsKey = key
    local logic = Logic()
    self.items = self.recipeID and logic:Items(self.recipeID) or {}
    local keep = self.item and logic.Key(self.item)
    self.item = EnchantSheet.StartItem(self.items, keep)
    if self.item and not logic:StillThere(self.item) then self.item = nil end
    return self.items
end

function EnchantSheet:Refresh(fresh)
    local frame = self.frame
    if not (frame and frame:IsShown()) then return end
    local logic = Logic()
    if fresh then self.itemsKey = nil end
    self:ReadQueue()
    if not (self.recipeID and logic:Find(self.recipeID)) then
        self.recipeID = EnchantSheet.StartRecipe(self.queued, logic:StartPick())
        self.item, self.itemsKey = nil, nil
    end

    local okName, name = pcall(function()
        local info = C_TradeSkillUI.GetBaseProfessionInfo()
        return info and info.professionName
    end)
    self.title:SetText(okName and type(name) == "string" and name or "")

    local enchant = self.recipeID and logic:Find(self.recipeID)
    local items = enchant and self:ReadItems() or {}
    local entry = self.item
    self.pickedQueued = false
    for _, data in ipairs(self.queued or {}) do
        if data.recipeID == self.recipeID then self.pickedQueued = true end
    end
    self:DrawList()

    local nothing = enchant ~= nil and #items == 0 and not logic.worker
    self.empty:SetShown(nothing)
    self.slot:SetShown(not nothing)
    self.name:SetShown(not nothing)
    self.info:SetShown(not nothing)
    if entry then
        Theme.SetItemIcon(self.slot.icon, ItemIDOf(entry.link), entry.link)
        self.name:SetText(NameOf(entry.link) or "")
        Theme.SetItemNameColor(self.name, ItemIDOf(entry.link))
    else
        Theme.SetItemIcon(self.slot.icon, nil)
        self.name:SetText(L["Pick an Item"])
        self.name:SetTextColor(Theme.Unpack("muted"))
    end
    local _, _, _, cost = logic:MaterialState(enchant)
    self.info:SetText(EnchantSheet.InfoLine(entry, cost, ns.Util and ns.Util.FormatMoney))

    self:PaintButton(enchant, entry)
    self:ShowGlows(items)
end

function EnchantSheet:PaintButton(enchant, entry)
    local logic = Logic()
    local button = self.button
    if logic:PutOnTarget() and logic.pending and logic.pending.way == "two" then
        button:SetText(L["Put It On"])
        button.tooltipText = nil
        button:SetEnabledState(true)
        self:Arm(logic:PutOnTarget())
        return
    end
    self:Disarm()
    button:SetText(L["Enchant"])
    local why = enchant and logic:Blocked(enchant, entry) or (not enchant and L["Pick an item first."]) or nil
    local waiting = logic.pending and logic.pending.glow
    button.tooltipText = not waiting and why or nil
    button:SetEnabledState(why == nil and not waiting)
end

function EnchantSheet:EnchantClicked()
    local logic = Logic()
    local enchant = self.recipeID and logic:Find(self.recipeID)
    if not enchant then return end
    local result, why = logic:Cast(enchant, self.item)
    if not result then
        if why then ns.Print(why) end
        self:Refresh()
        return
    end
    -- Neither way puts it on: the item's own slot is clicked while the
    -- spell waits, and its glow says which.
    if result == "target" and logic.pending and logic.pending.way == "glow" then
        logic.pending.putOn, logic.pending.glow = true, true
    end
    if C_Timer then C_Timer.After(0.2, function() EnchantSheet:Refresh() end) end
    self:Refresh()
end

--------------------------------------------------------------------------------
-- Put It On (a secure button over Enchant, set only out of a fight)
--------------------------------------------------------------------------------

function EnchantSheet:BuildOverlay()
    if self.overlay then return self.overlay end
    local overlay = CreateFrame("Button", "BlackthornesTSEnchantSheetPutOn", UIParent, "SecureActionButtonTemplate")
    overlay:Hide()
    overlay:RegisterForClicks("AnyUp")
    overlay:SetAttribute("useOnKeyDown", false)
    overlay:SetScript("PreClick", function(button)
        if InCombat() then return end
        local entry = Logic():PutOnTarget()
        if not entry then
            button:SetAttribute("type", nil)
            return
        end
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", Logic().PutOnMacro(entry))
        if Logic().pending then Logic().pending.putOn = true end
    end)
    overlay:SetScript("PostClick", function()
        if C_Timer then C_Timer.After(0.2, function() EnchantSheet:Refresh() end) end
    end)
    self.overlay = overlay
    return overlay
end

function EnchantSheet:Arm(entry)
    if InCombat() or not entry then return end
    local overlay, anchor = self:BuildOverlay(), self.button
    overlay:SetAttribute("type", "macro")
    overlay:SetAttribute("macrotext", Logic().PutOnMacro(entry))
    overlay:SetFrameStrata(self.frame:GetFrameStrata())
    overlay:SetFrameLevel(anchor:GetFrameLevel() + 5)
    overlay:ClearAllPoints()
    overlay:SetAllPoints(anchor)
    overlay:Show()
    anchor:EnableMouse(false)
end

function EnchantSheet:Disarm()
    if self.button then self.button:EnableMouse(true) end
    local overlay = self.overlay
    if not overlay or InCombat() then return end
    overlay:SetAttribute("type", nil)
    overlay:SetAttribute("macrotext", nil)
    overlay:Hide()
end

--------------------------------------------------------------------------------
-- Glows on the character sheet's slots
--------------------------------------------------------------------------------

local function Glow(index)
    EnchantSheet.glows = EnchantSheet.glows or {}
    local glow = EnchantSheet.glows[index]
    if glow then return glow end
    glow = CreateFrame("Button", nil, UIParent)
    glow:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    glow.edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = glow:CreateTexture(nil, "OVERLAY")
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(2)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(2)
        end
        glow.edges[#glow.edges + 1] = edge
    end
    if Theme.Halo then glow.halo = Theme.Halo(glow, 8, 0.5, "accent") end
    glow:SetScript("OnClick", function(self)
        if self.entry then
            EnchantSheet.item = self.entry
            EnchantSheet:Refresh()
        end
    end)
    glow:SetScript("OnEnter", function(self)
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self.entry.slot)
        GameTooltip:Show()
    end)
    glow:SetScript("OnLeave", function() GameTooltip:Hide() end)
    EnchantSheet.glows[index] = glow
    return glow
end

--- Each worn item the enchant fits gets a gold ring on its sheet slot; the
--- picked one brighter. A click on a ring picks it. While a spell waits for
--- its item, the rings let clicks through to the game's own slot.
function EnchantSheet:ShowGlows(items)
    local Window = ns.EnchantWindowUI
    local slots = Window and Window.SHEET_SLOTS or {}
    local waiting = Logic().Targeting()
    local pickedKey = self.item and Logic().Key(self.item)
    local used = 0
    for _, entry in ipairs(items or {}) do
        local button = entry.worn and _G[slots[entry.slot] or ""]
        if type(button) == "table" and Visible(button) then
            used = used + 1
            local glow = Glow(used)
            glow.entry = entry
            local picked = Logic().Key(entry) == pickedKey
            for _, edge in ipairs(glow.edges) do
                edge:SetColorTexture(Theme.Unpack(picked and "accentHi" or "accent", picked and 1 or 0.7))
            end
            glow:ClearAllPoints()
            glow:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
            glow:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
            local okStrata, strata = pcall(button.GetFrameStrata, button)
            local okLevel, level = pcall(button.GetFrameLevel, button)
            if okStrata and strata then glow:SetFrameStrata(strata) end
            if okLevel and type(level) == "number" then glow:SetFrameLevel(level + 5) end
            glow:EnableMouse(not waiting)
            glow:Show()
        end
    end
    for index = used + 1, #(self.glows or {}) do
        self.glows[index]:Hide()
        self.glows[index].entry = nil
    end
end

function EnchantSheet:HideGlows()
    for _, glow in ipairs(self.glows or {}) do
        glow:Hide()
        glow.entry = nil
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

--- Bags, gear and the queue come in bursts: one look after they settle.
function EnchantSheet:Soon(bagsMoved)
    if bagsMoved then self.bagsVersion = (self.bagsVersion or 0) + 1 end
    if self.waiting or not C_Timer then return end
    self.waiting = true
    C_Timer.After(EnchantSheet.SETTLE, function()
        EnchantSheet.waiting = nil
        EnchantSheet:Update()
    end)
end

--- The queue moved (Queue:Notify): redraw only when up.
function EnchantSheet:QueueChanged()
    if self:IsUp() then self:Soon() end
end

--- Hook the sheet once, as soon as it exists.
function EnchantSheet:WatchSheet()
    self.watched = self.watched or {}
    for _, name in ipairs({ "CharacterFrame", "PaperDollFrame" }) do
        local sheet = _G[name]
        if not self.watched[name] and type(sheet) == "table" and type(sheet.HookScript) == "function" then
            self.watched[name] = true
            local moved = function()
                if name == "CharacterFrame" and not Visible(_G.CharacterFrame) then
                    EnchantSheet.dismissed = nil
                end
                EnchantSheet:Update()
            end
            pcall(sheet.HookScript, sheet, "OnShow", moved)
            pcall(sheet.HookScript, sheet, "OnHide", moved)
        end
    end
end

function EnchantSheet:OnEnable()
    ns.RegisterEvent(self, "TRADE_SKILL_SHOW", function()
        EnchantSheet.open = true
        EnchantSheet.dismissed = nil
        EnchantSheet:WatchSheet()
        EnchantSheet:Update()
        -- The game's window can arrive a moment after the event.
        if C_Timer then C_Timer.After(0.5, function() EnchantSheet:Update() end) end
    end)
    ns.RegisterEvent(self, "TRADE_SKILL_CLOSE", function()
        EnchantSheet.open = nil
        EnchantSheet.dismissed = nil
        EnchantSheet:Update()
    end)
    ns.RegisterEvent(self, "BAG_UPDATE_DELAYED", function()
        if EnchantSheet:IsUp() then EnchantSheet:Soon(true) end
    end)
    ns.RegisterEvent(self, "PLAYER_EQUIPMENT_CHANGED", function()
        if EnchantSheet:IsUp() then EnchantSheet:Soon(true) end
    end)
    ns.RegisterEvent(self, "PLAYER_REGEN_DISABLED", function()
        -- Put It On goes before the fight locks it, and the game's window
        -- comes back at once.
        local overlay = EnchantSheet.overlay
        if overlay then
            overlay:SetAttribute("type", nil)
            overlay:SetAttribute("macrotext", nil)
            overlay:Hide()
        end
        EnchantSheet:Leave()
    end)
    ns.RegisterEvent(self, "PLAYER_REGEN_ENABLED", function()
        if EnchantSheet.veiled and ns.Veil and ns.Veil:Uncover(EnchantSheet.veiled) then
            EnchantSheet.veiled = nil
        end
        EnchantSheet:Update()
    end)
    self:WatchSheet()
end

--- For /bts probe.
function EnchantSheet:ProbeLines()
    local state = self:State()
    local game = EnchantSheet.GameWindow()
    return {
        { "enchant by the sheet", (self:IsUp() and "showing" or "hidden")
            .. (", on %s, sheet %s, enchanting %s, game window %s"):format(tostring(state.on),
                tostring(state.sheet), tostring(state.enchanting),
                game and (ns.Veil and ns.Veil:Covers(game) and "veiled" or "showing") or "none") },
    }
end
