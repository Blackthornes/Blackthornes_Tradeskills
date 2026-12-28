-- Blackthornes Tradeskills -- Logic/Legacy.lua
-- The character's Legacy perks, read only.
--
-- Forever's Legacy is a trait config (the spell "Legacy System - Create
-- Trait Config"), the same C_Traits system class talents use. Points are
-- spent by the player in the game's own window; this file only reads what
-- is spent. It never buys a rank, never commits a config and never
-- suggests a build (the owner, 2026-10-22).
--
-- Used for four perks, each only for the ranks the player has spent
-- (none spent means no change anywhere):
--   Master Chef: cooking gives extra results, so a cooking recipe's yield
--     on the Profit tab follows it (Cost:GetCraftCost).
--   Working Overtime: a better chance at a skill point from a craft, so
--     the road to the cap counts fewer crafts (RoadPlan.Chance).
--   Performance Bonus: a chance a crate turn-in gives double Merchant's
--     Favor, so gold a favor point counts the expected favor
--     (MerchantsFavor:GetRows).
--   Bartering: vendors charge 5% less a rank (2 ranks, 10%), so the shop
--     price of a material follows it (Vendor:GetUnitPrice). A price seen at
--     a merchant already has the discount of that moment; Vendor keeps
--     which discount that was and moves the price to today's.
-- Perks are found by their spell ID first, then their node ID, then their
-- English name, so every language works.
--
-- Every client call is inside a pcall. When nothing can be read, every
-- answer is the plain one (no bonus), so the addon works as before.
-- `/bts probe` prints what was found ("legacy" lines).

local _, ns = ...

local Legacy = ns.NewModule("Legacy")

--- Tell the Characters tab's notes the ranks may have moved.
local function NoteCharacter()
    local notes = ns.CharacterNotes
    if notes and type(notes.NoteSoon) == "function" then pcall(notes.NoteSoon, notes) end
end

-- Where the Legacy trees' nodes sit in the client's numbering. The Forever
-- client's game tables put them in trees 1187 to 1189 (trait system 45):
-- 110284 to 110319, and the later perks 113506 to 113513. Used to tell the
-- Legacy config from other trait configs, and to read the nodes when the
-- client gives no tree list.
Legacy.NODE_RANGES = { { 110284, 110319 }, { 113506, 113513 } }
Legacy.NODE_FIRST = Legacy.NODE_RANGES[1][1]

-- Currencies in the client's tables: Legacy Track renown and the reset
-- charges.
Legacy.CURRENCIES = { 3485, 3499 }

-- Master Chef: "cooking gives an extra result", 10% a rank, 50% at its
-- last rank (the probe, 2026-11-10). MASTER_CHEF_NODE can pin another node
-- by hand; the perk table below finds it otherwise.
Legacy.MASTER_CHEF_NODE = nil
Legacy.MASTER_CHEF_MOST = 0.5

-- The perks read for numbers, from the probe of the live client
-- (2026-11-10): spell and node IDs, English name as the last fallback, and
-- what one rank gives.
--   Working Overtime: skill up chance +4% a rank (5 ranks, 20%).
--   Performance Bonus: 5% a rank chance of 100% more Merchant's Favor from
--     a crate turn-in (3 ranks, 15%).
--   Bartering: the gold price of items from all vendors 5% less a rank
--     (2 ranks, 10%; the game tables, 2026-11-26). Vendors' payouts for
--     what you sell are not changed. Its node ID is not pinned: found by
--     spell ID or name.
Legacy.PERKS = {
    masterChef = { spell = 1225457, node = 110289, name = "master chef" },
    workingOvertime = { spell = 1225451, node = 110290, name = "working overtime", per = 0.04 },
    performanceBonus = { spell = 1225456, node = 110292, name = "performance bonus", per = 0.05 },
    -- Well Rested: rested XP builds 4% faster a rank and its cap grows 4% a
    -- rank (the probe, 2026-11-10), so 150% of a level up to 180% at rank 5.
    wellRested = { spell = 1225478, name = "well rested", per = 0.04 },
    bartering = { spell = 1225459, name = "bartering", per = 0.05, most = 0.10 },
}

-- Every Legacy perk by its spell ID, from the Forever client's game tables
-- (build 70862). The probe reads each one's words from the game, so how
-- much a rank gives can be checked without spending a point. Names here are
-- only labels for the probe; nothing compares them.
Legacy.PERK_SPELLS = {
    { 1225451, "Working Overtime" }, { 1225459, "Bartering" },
    { 1225457, "Master Chef" }, { 1225435, "Bountiful Harvest" },
    { 1225456, "Performance Bonus" }, { 1225469, "Dedicated Study" },
    { 1225455, "Luremaster" }, { 1225478, "Well Rested" },
    { 1225474, "Talented" }, { 1225477, "High Alert" },
    { 1225472, "Thrill of Adventure" }, { 1225479, "Field Guide" },
    { 1225490, "Frequent Flier" }, { 1225475, "Field Medicine" },
    { 1225499, "Gourmand" }, { 1225502, "Permanence" },
    { 1225500, "The Quick and the Dead" }, { 1225503, "Reagent Economy" },
    { 1225497, "Reinforce" }, { 1225485, "Diplomat" },
    { 1225501, "For Great Honor" },
}

-- Systems and trees tried when looking for the config. The search runs a
-- slice a frame, once a session (and again after a trait event).
Legacy.SYSTEMS_LAST = 100
Legacy.TREES_LAST = 1500
Legacy.SLICE = 150

local function Call(path, ...)
    local fn = _G
    for part in path:gmatch("[^.]+") do
        if type(fn) ~= "table" then return nil end
        fn = fn[part]
    end
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

local function Number(value)
    local ok, result = pcall(function() return type(value) == "number" and value or nil end)
    return ok and result or nil
end

--- True when a node ID is in one of the Legacy ranges.
function Legacy:InRange(nodeID)
    if not Number(nodeID) then return false end
    for _, range in ipairs(self.NODE_RANGES) do
        if nodeID >= range[1] and nodeID <= range[2] then return true end
    end
    return false
end

--- Every node ID in the Legacy ranges.
function Legacy:RangeNodes()
    local ids = {}
    for _, range in ipairs(self.NODE_RANGES) do
        for id = range[1], range[2] do ids[#ids + 1] = id end
    end
    return ids
end

--------------------------------------------------------------------------------
-- Finding the config
--------------------------------------------------------------------------------

--- The class talent config, never mistaken for Legacy's.
local function ClassConfig()
    return Number(Call("C_ClassTalents.GetActiveConfigID"))
end

--- The node IDs of a config's trees, or nil.
function Legacy:ConfigNodes(configID)
    local info = Call("C_Traits.GetConfigInfo", configID)
    if type(info) ~= "table" or type(info.treeIDs) ~= "table" then return nil end
    local nodes, trees = {}, {}
    for _, treeID in ipairs(info.treeIDs) do
        trees[#trees + 1] = treeID
        local ids = Call("C_Traits.GetTreeNodes", treeID)
        if type(ids) == "table" then
            for _, nodeID in ipairs(ids) do nodes[#nodes + 1] = nodeID end
        end
    end
    return nodes, trees, info
end

--- True when this config is the Legacy one: its name says so, or it holds
--- a node in Legacy's range.
function Legacy:IsLegacy(configID)
    if not Number(configID) or configID == ClassConfig() then return false end
    local nodes, _, info = self:ConfigNodes(configID)
    local okName, named = pcall(function()
        return type(info.name) == "string" and info.name:lower():find("legacy", 1, true) ~= nil
    end)
    if okName and named then return true end
    for _, nodeID in ipairs(nodes or {}) do
        if self:InRange(nodeID) then return true end
    end
    -- No tree list: ask for one of the nodes directly.
    local node = Call("C_Traits.GetNodeInfo", configID, self.NODE_FIRST)
    local ok, found = pcall(function()
        return type(node) == "table" and node.ID == self.NODE_FIRST and (node.maxRanks or 0) > 0
    end)
    return ok and found or false
end

--- The places to look, in order: every trait system ID the client names,
--- then system IDs, then tree IDs.
local function Candidates(self)
    local list = {}
    if type(Enum) == "table" then
        for enumName, values in pairs(Enum) do
            if type(enumName) == "string" and enumName:find("TraitSystem") and type(values) == "table" then
                for _, id in pairs(values) do
                    if Number(id) then list[#list + 1] = { "system", id } end
                end
            end
        end
    end
    for id = 1, self.SYSTEMS_LAST do list[#list + 1] = { "system", id } end
    for id = 1, self.TREES_LAST do list[#list + 1] = { "tree", id } end
    return list
end

local function ConfigFor(kind, id)
    if kind == "system" then
        return Number(Call("C_Traits.GetConfigIDBySystemID", id))
    end
    return Number(Call("C_Traits.GetConfigIDByTreeID", id))
end

--- Look for the config a slice a frame. `done` runs when it ends.
function Legacy:Search(done)
    if self.searching then return end
    if not (C_Traits and type(C_Traits.GetConfigInfo) == "function") then
        self.searched = true
        if done then done() end
        return
    end
    self.searching = true
    local list, index, tried = Candidates(self), 1, {}

    local function Step()
        local stop = math.min(#list, index + self.SLICE - 1)
        for i = index, stop do
            local kind, id = list[i][1], list[i][2]
            local configID = ConfigFor(kind, id)
            if configID and not tried[configID] then
                tried[configID] = true
                if self:IsLegacy(configID) then
                    self.configID, self.foundBy = configID, kind .. " " .. id
                    break
                end
            end
        end
        index = stop + 1
        if self.configID or index > #list then
            self.searching, self.searched = false, true
            self:Forget()
            if self.configID then NoteCharacter() end
            self:CheckDiscount()
            self:CheckYield()
            if done then done() end
            return
        end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0, Step)
        else
            Step()
        end
    end
    Step()
end

--------------------------------------------------------------------------------
-- Reading the nodes
--------------------------------------------------------------------------------

local function SpellName(spellID)
    if not Number(spellID) then return nil end
    local name = Call("C_Spell.GetSpellName", spellID)
    if type(name) ~= "string" then name = Call("GetSpellInfo", spellID) end
    return type(name) == "string" and name or nil
end

--- One node: { nodeID, name, spellID, entryID, rank, maxRanks }, or nil.
function Legacy:Node(nodeID)
    local configID = self.configID
    if not configID then return nil end
    local info = Call("C_Traits.GetNodeInfo", configID, nodeID)
    if type(info) ~= "table" then return nil end
    local okSame, same = pcall(function() return info.ID == nodeID end)
    if not (okSame and same) then return nil end
    -- The most of the three: a rank the game grants rather than sells shows
    -- in currentRank and activeRank with ranksPurchased at 0, and 0 is a
    -- number, so taking the first one read hid it (a player's Master Chef
    -- at 5 ranks counted as none, 2026-12-10).
    local purchased, current, active = Number(info.ranksPurchased), Number(info.currentRank),
        Number(info.activeRank)
    local rank = math.max(purchased or 0, current or 0, active or 0)
    local maxRanks = Number(info.maxRanks) or 0
    local name, spellID
    local entryID = type(info.activeEntry) == "table" and info.activeEntry.entryID
        or (type(info.entryIDs) == "table" and info.entryIDs[1])
    if Number(entryID) then
        local entry = Call("C_Traits.GetEntryInfo", configID, entryID)
        local definitionID = type(entry) == "table" and Number(entry.definitionID)
        if definitionID then
            local definition = Call("C_Traits.GetDefinitionInfo", definitionID)
            if type(definition) == "table" then
                spellID = Number(definition.spellID) or Number(definition.overriddenSpellID)
                name = type(definition.overrideName) == "string" and definition.overrideName ~= ""
                    and definition.overrideName or SpellName(spellID)
            end
        end
    end
    return { nodeID = nodeID, name = name, spellID = spellID, entryID = Number(entryID),
        rank = rank, maxRanks = maxRanks, purchased = purchased, current = current, active = active }
end

--- Every node of the config, in node ID order.
function Legacy:Nodes()
    local nodes = {}
    if not self.configID then return nodes end
    local ids = self:ConfigNodes(self.configID)
    if not ids or #ids == 0 then
        ids = self:RangeNodes()
    end
    table.sort(ids, function(a, b) return (Number(a) or 0) < (Number(b) or 0) end)
    for _, nodeID in ipairs(ids) do
        local node = self:Node(nodeID)
        if node then nodes[#nodes + 1] = node end
    end
    return nodes
end

--- Points left to spend, from the trees' currency: { { id, left, spent } }.
function Legacy:PointsLeft()
    local out = {}
    if not self.configID then return out end
    local _, trees = self:ConfigNodes(self.configID)
    for _, treeID in ipairs(trees or {}) do
        local currencies = Call("C_Traits.GetTreeCurrencyInfo", self.configID, treeID, false)
        if type(currencies) == "table" then
            for _, currency in ipairs(currencies) do
                if type(currency) == "table" then
                    out[#out + 1] = { tree = treeID, id = currency.traitCurrencyID,
                        left = Number(currency.quantity), spent = Number(currency.spent) }
                end
            end
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- Perks read for numbers
--------------------------------------------------------------------------------

--- A perk's node ID, found once: by its spell ID in the config, then its
--- pinned node ID, then its English name. nil when the config is not read
--- or the perk is not in it.
function Legacy:PerkNode(key)
    local perk = self.PERKS[key]
    if not (perk and self.configID) then return nil end
    self.perkNodes = self.perkNodes or {}
    if self.perkNodes[key] then return self.perkNodes[key] end
    local nodes = self:Nodes()
    local found
    for _, node in ipairs(nodes) do
        if node.spellID and node.spellID == perk.spell then found = node.nodeID break end
    end
    if not found then
        for _, node in ipairs(nodes) do
            if node.nodeID == perk.node then found = node.nodeID break end
        end
    end
    if not found and perk.name then
        for _, node in ipairs(nodes) do
            local ok, match = pcall(function() return node.name and node.name:lower() == perk.name end)
            if ok and match then found = node.nodeID break end
        end
    end
    self.perkNodes[key] = found
    return found
end

-- How long a read of no ranks is kept before the perk is read again. The
-- game can hand the config over before its ranks are filled in, and no
-- trait event follows when they arrive, so a 0 kept for good hid a perk
-- the player has for the whole session (Master Chef, 2026-12-10).
Legacy.RECHECK_NONE = 30

local function Now()
    local now = Call("GetTime")
    return Number(now) or 0
end

--- The ranks spent in a perk and its most ranks: 0 when none are spent or
--- nothing can be read. Ranks found are kept until a trait event or the
--- config is found; no ranks found is read again after RECHECK_NONE.
function Legacy:Rank(key)
    self.perkRanks = self.perkRanks or {}
    local kept = self.perkRanks[key]
    if kept and (kept[1] > 0 or Now() - (kept[3] or 0) < self.RECHECK_NONE) then
        return kept[1], kept[2]
    end
    local rank, most = 0, 0
    local nodeID = key == "masterChef" and self:MasterChefNode() or self:PerkNode(key)
    local node = nodeID and self:Node(nodeID)
    if node and (node.rank or 0) > 0 then
        rank, most = node.rank, node.maxRanks or 0
        if most > 0 then rank = math.min(rank, most) end
    end
    -- A read before the config is found is not kept, so it is read again.
    if self.configID then self.perkRanks[key] = { rank, most, Now() } end
    -- Ranks that came in late move what they feed, as a trait event would.
    if kept and kept[1] ~= rank then
        if key == "masterChef" then self:CheckYield() end
        if key == "bartering" then self:CheckDiscount() end
    end
    return rank, most
end

--- Master Chef's node, found once by ID or name.
function Legacy:MasterChefNode()
    if self.masterChefNode then return self.masterChefNode end
    local nodeID = self.MASTER_CHEF_NODE or self:PerkNode("masterChef")
    self.masterChefNode = nodeID
    return nodeID
end

--- How many cooking results one craft gives, as a multiplier: 1 with no
--- Master Chef (or nothing read), up to 1.5 at its last rank. Always 1
--- with "Count Master Chef:" off in Settings (`countMasterChef`).
function Legacy:CookingYield()
    if ns.Config and ns.Config:Get("countMasterChef") == false then return 1 end
    local rank, most = self:Rank("masterChef")
    if rank <= 0 then return 1 end
    if most <= 0 then most = 5 end
    return 1 + self.MASTER_CHEF_MOST * math.min(rank, most) / most
end

--- Working Overtime: what it adds to the chance of a skill point from a
--- craft, 0 to 0.2 (0 with no ranks spent).
function Legacy:SkillUpBonus()
    return self:Rank("workingOvertime") * self.PERKS.workingOvertime.per
end

--- Performance Bonus: the chance a crate turn-in gives double favor, 0 to
--- 0.15 (0 with no ranks spent).
function Legacy:FavorBonus()
    return self:Rank("performanceBonus") * self.PERKS.performanceBonus.per
end

--- Well Rested: the ranks spent, 0 to 5, or nil while the Legacy tree has
--- not been found, so an unknown rank is never taken for none.
function Legacy:WellRested()
    if not self.configID then return nil end
    return (self:Rank("wellRested"))
end

--- Bartering: how much less vendors charge, 0 to 0.1 (0 with no ranks
--- spent or nothing read).
function Legacy:VendorDiscount()
    local perk = self.PERKS.bartering
    return math.min(self:Rank("bartering") * perk.per, perk.most)
end

--- True once the perks can be trusted: the config is read, or the search
--- ended and found none (no Legacy points at all).
function Legacy:Known()
    if self.configID then return true end
    return self.searched == true and not self.searching
end

--------------------------------------------------------------------------------
-- The probe
--------------------------------------------------------------------------------

--- Text in one line, or nil: secret or odd values are left out.
local function Plain(text)
    local ok, out = pcall(function()
        if type(text) ~= "string" then return nil end
        local flat = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
        flat = flat:match("^%s*(.-)%s*$")
        return flat ~= "" and flat or nil
    end)
    return ok and out or nil
end

--- What the game's tooltip says for a perk at one rank, read through
--- C_TooltipInfo (the same words the Legacy window shows), the name line
--- left off. Works for a rank not bought. Nil when the client won't say.
function Legacy:RankText(entryID, rank)
    if not Number(entryID) then return nil end
    local data = Call("C_TooltipInfo.GetTraitEntry", entryID, rank, self.configID)
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local parts = {}
    for i, line in ipairs(data.lines) do
        if i > 1 and type(line) == "table" then
            local left = Plain(line.leftText)
            if left then parts[#parts + 1] = left end
        end
    end
    return #parts > 0 and table.concat(parts, " / ") or nil
end

--- A spell's own description, or nil. Asks the client to load it when it
--- has not yet, so a second probe can read it.
function Legacy:SpellText(spellID)
    if not Number(spellID) then return nil end
    local text = Plain(Call("C_Spell.GetSpellDescription", spellID))
        or Plain(Call("GetSpellDescription", spellID))
    if not text then Call("C_Spell.RequestLoadSpellData", spellID) end
    return text
end

--- Probe lines for every perk: what rank 1 and the last rank give, from
--- the tooltip, and the spell's own words. Perks the config did not show
--- are read by spell ID alone.
function Legacy:PerkLines(Add)
    local seen = {}
    for _, node in ipairs(self.configID and self:Nodes() or {}) do
        local label = ("legacy perk %d"):format(node.nodeID)
        local name = tostring(node.name or "?")
        if node.spellID then seen[node.spellID] = true end
        Add(label, ("%s, spell %s, entry %s, %d/%d"):format(name, tostring(node.spellID),
            tostring(node.entryID), node.rank, node.maxRanks))
        local most = node.maxRanks > 0 and node.maxRanks or 1
        local ranks = most > 1 and { 1, most } or { 1 }
        if most > 2 then table.insert(ranks, 2, 2) end
        for _, rank in ipairs(ranks) do
            Add(label .. " rank " .. rank, self:RankText(node.entryID, rank) or "tooltip not given")
        end
        Add(label .. " spell", self:SpellText(node.spellID) or "no words yet, run the probe again")
    end
    for _, perk in ipairs(self.PERK_SPELLS) do
        if not seen[perk[1]] then
            Add("legacy spell " .. perk[1], ("%s: %s"):format(perk[2],
                self:SpellText(perk[1]) or "no words yet, run the probe again"))
        end
    end
end

local function Currency(id)
    local info = Call("C_CurrencyInfo.GetCurrencyInfo", id)
    if type(info) ~= "table" then return "none" end
    return ("%s %s/%s"):format(tostring(info.name or "?"), tostring(info.quantity),
        tostring(info.maxQuantity))
end

--- Lines for `/bts probe`, as { label, value }.
function Legacy:ProbeLines()
    local lines = {}
    local function Add(label, value) lines[#lines + 1] = { label, value } end
    if not self.configID and not self.searched then self:Search() end
    if not self.configID then
        Add("legacy", self.searched and "no config found" or "still looking, run the probe again in a moment")
    else
        Add("legacy", ("config %s (found by %s)"):format(tostring(self.configID), tostring(self.foundBy)))
        for _, points in ipairs(self:PointsLeft()) do
            Add("legacy points", ("tree %s, currency %s: %s left, %s spent"):format(
                tostring(points.tree), tostring(points.id), tostring(points.left), tostring(points.spent)))
        end
        for _, node in ipairs(self:Nodes()) do
            Add("legacy node", ("%d %s (spell %s): %d/%d"):format(node.nodeID,
                tostring(node.name or "?"), tostring(node.spellID), node.rank, node.maxRanks))
        end
        local chefID = self:MasterChefNode()
        local chef = chefID and self:Node(chefID)
        Add("legacy cooking", ("Master Chef node %s, yield x%.2f (purchased %s, current %s, active %s)"):format(
            tostring(chefID), self:CookingYield(), tostring(chef and chef.purchased),
            tostring(chef and chef.current), tostring(chef and chef.active)))
        Add("legacy skill up", ("Working Overtime node %s, chance +%d%%"):format(
            tostring(self:PerkNode("workingOvertime")), math.floor(self:SkillUpBonus() * 100 + 0.5)))
        Add("legacy favor", ("Performance Bonus node %s, double favor %d%%"):format(
            tostring(self:PerkNode("performanceBonus")), math.floor(self:FavorBonus() * 100 + 0.5)))
        Add("legacy vendor", ("Bartering node %s, vendors %d%% less"):format(
            tostring(self:PerkNode("bartering")), math.floor(self:VendorDiscount() * 100 + 0.5)))
    end
    self:PerkLines(Add)
    for _, id in ipairs(self.CURRENCIES) do
        Add("legacy currency " .. id, Currency(id))
    end
    return lines
end

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------

--- Drops every kept answer, so the next ask reads the config again.
function Legacy:Forget()
    self.masterChefNode, self.perkNodes, self.perkRanks = nil, nil, nil
end

--- Costs priced at vendors are kept; when Bartering's discount changes
--- they are worked out again.
function Legacy:CheckDiscount()
    if not self:Known() then return end
    local now = self:VendorDiscount()
    if now == self.lastDiscount then return end
    local first = self.lastDiscount == nil
    self.lastDiscount = now
    if first and now == 0 then return end
    if ns.Cost and ns.Cost.InvalidateIndex then pcall(ns.Cost.InvalidateIndex, ns.Cost) end
end

--- Cooking yields moved: costs are worked out again and the tab showing
--- them redrawn over frames (nobody clicked), a frame later so a list
--- being ranked is not cut short.
function Legacy:YieldMoved()
    if self.yieldRedraw then return end
    self.yieldRedraw = true
    local function Redraw()
        self.yieldRedraw = nil
        if ns.Cost and ns.Cost.InvalidateIndex then pcall(ns.Cost.InvalidateIndex, ns.Cost) end
        local redraw = ns.UI and (ns.UI.RefreshActiveTabOverFrames or ns.UI.RefreshActiveTab)
        if redraw then pcall(redraw, ns.UI) end
        -- The other places a cooking craft's numbers show.
        local tooltip = ns.ItemTooltip
        if tooltip and tooltip.ForgetLines then pcall(tooltip.ForgetLines, tooltip) end
        for _, shows in ipairs({ ns.RecipeValue or false, ns.CraftProfitCard or false, ns.PostPanel or false }) do
            if shows and shows.Refresh then pcall(shows.Refresh, shows) end
        end
        local pane = ns.CraftPanel
        if pane and pane.RequestRefresh then pcall(pane.RequestRefresh, pane) end
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, Redraw)
    else
        Redraw()
    end
end

--- Master Chef found, changed or taken back, or its switch in Settings
--- moved: everything showing a cooking craft's yield follows it.
function Legacy:CheckYield()
    if not self.configID then return end
    local now = self:CookingYield()
    local first = self.lastYield == nil
    if now == self.lastYield then return end
    self.lastYield = now
    if first and now == 1 then return end
    self:YieldMoved()
end

function Legacy:Changed()
    self:Forget()
    if self.configID then NoteCharacter() end
    self:CheckDiscount()
    self:CheckYield()
    if not self.configID and self.searched and not self.searching then
        self.searched = false
        self:Search()
    end
end

function Legacy:OnEnable()
    ns.RegisterEvent(self, "TRAIT_CONFIG_UPDATED", self.Changed)
    ns.RegisterEvent(self, "TRAIT_CONFIG_CREATED", self.Changed)
    ns.RegisterEvent(self, "TRAIT_NODE_CHANGED", self.Changed)
    -- After the game has settled, so the login stays smooth.
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(10, function() self:Search() end)
    end
end
