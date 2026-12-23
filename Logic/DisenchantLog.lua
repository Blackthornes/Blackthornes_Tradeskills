-- Blackthornes Tradeskills -- Logic/DisenchantLog.lua
-- What your own disenchants actually gave.
--
-- The built-in table in Logic/Disenchant.lua is the published Classic one,
-- and nothing guarantees Forever matches it. So every disenchant you do is
-- recorded here: which item went in, and what came out. Results are pooled
-- by row of the table (quality, item level band, armor or weapon), and once
-- a row has enough of them, Disenchant:GetOutcomes uses yours instead. They
-- are kept per item too, and an item's own results win once it has a few,
-- since Forever does not break every item the way its row says.
--
-- Knowing what came out is easy: it is the loot window that opens after the
-- cast. Knowing what went in is the hard part, because the game does not say
-- which item a Disenchant was cast on. Three ways are tried, best first:
--
--   * the loot window's source, which on a modern client names the item the
--     loot came from;
--   * the bag item the game locks for the spell (or, when the game turns it
--     down, the bag button under the mouse);
--   * the item name the game passes with the cast, matched against the bags.
--
-- Each record notes which one found the item, and `/bts delog` shows it, so
-- the first disenchant in game says which of these this client supports.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local DisenchantLog = ns.NewModule("DisenchantLog")

local Util = ns.Util

-- Disenchant's spell ID on Classic. The name is checked too, in case Forever
-- numbers it differently: the English one, and the one this client gives
-- that spell ID ("Entzaubern" on a German client).
local DISENCHANT_SPELL = 13262
local DISENCHANT_NAME = "Disenchant"

-- How long after the cast finishes the loot window may take to open.
local LOOT_WINDOW = 5

-- How long a clicked bag slot stays the likely target.
local AIM_WINDOW = 30

-- Recent disenchants kept for /bts delog.
local RECENT_KEPT = 20

local aimed        -- { itemID, from, at, lock, sent }: the item the spell was pointed at
local sentAt       -- when a Disenchant last went out
local cast         -- { itemID, from, at }: a Disenchant that just finished

--------------------------------------------------------------------------------
-- Storage
--------------------------------------------------------------------------------

--- Account wide: what an item breaks into does not depend on who breaks it.
function DisenchantLog:GetTable()
    if not ns.db then return { bands = {}, recent = {}, missed = 0 } end

    local log = ns.db.disenchantLog or {}
    ns.db.disenchantLog = log

    log.bands = log.bands or {}
    log.recent = log.recent or {}
    log.missed = log.missed or 0

    -- Per item results came later (2026-10-07). The first time, the recent
    -- list fills them in, so those disenchants are not lost.
    if not log.items then
        log.items = {}
        for _, entry in ipairs(log.recent) do
            if entry.itemID and type(entry.results) == "table" then
                DisenchantLog.Add(log.items, entry.itemID, entry.results)
            end
        end
    end

    return log
end

--- Count one disenchant into a { casts, got } record.
local function AddTo(record, results)
    record.casts = record.casts + 1

    local newFinds = {}
    for materialID, count in pairs(results) do
        local got = record.got[materialID] or { times = 0, total = 0 }
        record.got[materialID] = got
        if got.times == 0 and record.casts > 1 then newFinds[#newFinds + 1] = materialID end

        got.times = got.times + 1
        got.total = got.total + count
        got.min = got.min and math.min(got.min, count) or count
        got.max = got.max and math.max(got.max, count) or count
    end

    return newFinds
end

--- Count one disenchant into a table of records by key.
function DisenchantLog.Add(records, key, results)
    local record = records[key] or { casts = 0, got = {} }
    records[key] = record
    return record, AddTo(record, results)
end

--- One item's own results, or nil when it has never been disenchanted.
function DisenchantLog:GetItem(itemID)
    if not itemID then return nil end
    return self:GetTable().items[itemID]
end

--- The pooled results for one row of the table, or nil when there are none.
function DisenchantLog:GetBand(key)
    if not key then return nil end
    return self:GetTable().bands[key]
end

--- Add one disenchant: the item that went in and what came out.
--
-- @param results { [materialID] = count }
-- @return true when it was recorded
function DisenchantLog:Record(itemID, results, from, atSalvager)
    local _, facts = ns.Disenchant:GetOutcomes(itemID)
    if not facts or not facts.key then return false, L["that item cannot be disenchanted"] end

    -- At an Arcane Salvager, with Keep Salvager Results Apart ticked, it
    -- goes in its own record and the plain one is left alone.
    if atSalvager then return self:RecordSalvager(itemID, results, from, facts) end

    -- What one of these was expected to give, before this one counts.
    local usual = ns.Disenchant:GetValue(itemID)

    -- One bought to disenchant has been (Logic/DisenchantBuys.lua).
    local buys = ns.DisenchantBuys
    if buys and buys.Used then pcall(buys.Used, buys, itemID, 1, results, false) end

    local log = self:GetTable()
    local band, newFinds = DisenchantLog.Add(log.bands, facts.key, results)
    local item = DisenchantLog.Add(log.items, itemID, results)

    -- Did this one show the item breaks differently from its row?
    local _, now = ns.Disenchant:GetOutcomes(itemID)
    local itemLearned = now and now.byItem and not facts.byItem and item or nil

    table.insert(log.recent, 1, {
        itemID = itemID, results = results, from = from,
        at = time and time() or 0,
    })
    while #log.recent > RECENT_KEPT do table.remove(log.recent) end

    if ns.MethodProfit then pcall(ns.MethodProfit.NoteDisenchant, ns.MethodProfit, itemID, results) end

    self:Announce(itemID, results, facts.key, band, usual, newFinds, itemLearned)
    self:AddToSession(results)

    -- Lists built from these results know to rebuild.
    self.version = (self.version or 0) + 1

    if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end

    return true
end

--------------------------------------------------------------------------------
-- Telling you what was learnt
--------------------------------------------------------------------------------

-- A disenchant counts as lucky when it gave this much more than usual.
local LUCKY = 1.5

local function Colour(key, text)
    return ("|c%s%s|r"):format(ns.COLORS[key], text)
end

local function MaterialLabel(materialID)
    return ns.Disenchant:MaterialName(materialID) or Util.GetItemLabel(materialID)
end

--- What the materials would sell for, or nil when none has a price.
local function Worth(results)
    local total, priced = 0, false
    for materialID, count in pairs(results) do
        local price = ns.Disenchant:GetMaterialPrice(materialID)
        if price then
            total = total + price * count
            priced = true
        end
    end
    return priced and total or nil
end

--- A note on screen, in the shared note slot so it never lands on another
--- addon's; the game's quest update line when the slot isn't loaded.
local function Flash(text)
    -- "Disenchants on Screen:" in Settings.
    if ns.Config and ns.Config:Get("disenchantNotes") == false then return end
    if ns.Notice and ns.Notice.Show then
        pcall(ns.Notice.Show, ns.Notice, text, { key = "disenchant" })
        return
    end
    local frame = _G.UIErrorsFrame
    if type(frame) == "table" and type(frame.AddMessage) == "function" then
        pcall(frame.AddMessage, frame, text, 0.31, 0.82, 0.55, 1)
    end
end

--- A sound: the level up fanfare for a kind of item learnt, a softer one for
--- anything else worth noticing.
local function Chime(big)
    if type(PlaySound) ~= "function" then return end
    -- Settings: SOUNDS, Disenchant finds.
    if ns.Config and ns.Config:Get("disenchantSound") == false then return end
    local kits = type(_G.SOUNDKIT) == "table" and _G.SOUNDKIT or {}
    local kit = big and (kits.LEVELUPSOUND or 888) or kits.UI_EPICLOOT_TOAST
    if kit then pcall(ns.PlaySound or PlaySound, kit, "Master") end
end

DisenchantLog._Flash, DisenchantLog._Chime = Flash, Chime

--- Whether disenchant results go to chat ("Disenchant Results:" in
-- Settings, `disenchantChat`; on unless unticked, a player asked
-- 2026-11-13). Off, the chat lines stop; recording, the notes on screen
-- and the chime go on as before.
function DisenchantLog:ChatOn()
    return not (ns.Config and ns.Config:Get("disenchantChat") == false)
end

function DisenchantLog:SetChat(on)
    if ns.Config then ns.Config:Set("disenchantChat", on and true or false) end
end

local function Say(text)
    if DisenchantLog:ChatOn() then ns.Print(text) end
end

--- A disenchant worth well over the usual: say so in chat, and on screen
--- unless another note is showing. True when it was lucky.
local function TellLucky(worth, usual, flash)
    local lucky = worth and usual and usual > 0 and worth >= usual * LUCKY
    if not lucky then return false end
    Say(L.Format("%s That one was worth %s; about %s is usual.",
        Colour("accent", L["Lucky:"]), Util.FormatMoney(worth), Util.FormatMoney(usual)))
    if flash then
        Flash(L.Format("Lucky disenchant: %s", Util.FormatMoney(worth, { noColor = true })))
    end
    return true
end

--- Say what that disenchant gave and what it taught.
function DisenchantLog:Announce(itemID, results, key, band, usual, newFinds, item)
    local Disenchant = ns.Disenchant
    local learnAfter = Disenchant.LEARN_AFTER
    local kind = Disenchant:DescribeKey(key)

    local parts = {}
    for materialID, count in pairs(results) do
        parts[#parts + 1] = ("%d %s"):format(count, MaterialLabel(materialID))
    end
    table.sort(parts)

    local worth = Worth(results)
    local progress
    if band.casts < learnAfter then
        progress = L.Format("learning %s: %d of %d", kind, band.casts, learnAfter)
    else
        progress = L.Format("%s: %d recorded", kind, band.casts)
    end

    Say(L.Format("%s %s: %s%s. %s.",
        Colour("profit", L["Disenchanted"]), Util.GetItemLabel(itemID), table.concat(parts, ", "),
            worth and L.Format(", worth %s", Util.FormatMoney(worth)) or "", Colour("muted", progress)))

    local big = false

    if band.casts == learnAfter then
        local odds = {}
        for materialID, got in pairs(band.got) do
            odds[#odds + 1] = { name = MaterialLabel(materialID), chance = got.times / band.casts }
        end
        table.sort(odds, function(a, b)
            if a.chance ~= b.chance then return a.chance > b.chance end
            return a.name < b.name
        end)
        for index, odd in ipairs(odds) do
            odds[index] = ("%s %d%%"):format(odd.name, math.floor(odd.chance * 100 + 0.5))
        end

        Say(L.Format("%s %s now uses your own results: %s. From now on, its value follows what you actually get.",
            Colour("accent", L["Learned:"]), kind, table.concat(odds, ", ")))
        Flash(L.Format("Learned: %s", kind))
        big = true
    end

    -- An item that breaks differently from its row now uses its own results.
    if item then
        local odds = {}
        for materialID, got in pairs(item.got) do
            odds[#odds + 1] = { name = MaterialLabel(materialID), chance = got.times / item.casts }
        end
        table.sort(odds, function(a, b)
            if a.chance ~= b.chance then return a.chance > b.chance end
            return a.name < b.name
        end)
        for index, odd in ipairs(odds) do
            odds[index] = ("%s %d%%"):format(odd.name, math.floor(odd.chance * 100 + 0.5))
        end

        Say(L.Format("%s %s does not break the way the table says for %s, so it now uses your own results: %s.",
            Colour("accent", L["Learned:"]), Util.GetItemLabel(itemID), kind, table.concat(odds, ", ")))
        Flash(L.Format("Learned: %s", Util.GetItemLabel(itemID)))
        big = true
    end

    for _, materialID in ipairs(newFinds or {}) do
        Say(L.Format("%s %s can come from %s.", Colour("accent", L["New find:"]),
            MaterialLabel(materialID), kind))
        Flash(L.Format("New find: %s", MaterialLabel(materialID)))
    end

    local lucky = TellLucky(worth, usual, #(newFinds or {}) == 0)

    if big then
        Chime(true)
    elseif lucky or #(newFinds or {}) > 0 then
        Chime(false)
    end
end

--- "Salvager: Dire Wand gave Greater Magic Essence x2, Soul Dust x2, worth 1g 20s."
--- A lucky one says so too, with its sound (a Discord report, 2026-11-26:
--- at a Salvager the lucky line and sound had stopped).
function DisenchantLog:AnnounceSalvager(itemID, results, usual)
    local parts = {}
    for materialID, count in pairs(results) do
        parts[#parts + 1] = L.Format("%s x%d", MaterialLabel(materialID), count)
    end
    table.sort(parts)

    -- Its worth too, like the plain line (a Discord report, 2026-12-01:
    -- only a lucky one said what it was worth).
    local worth = Worth(results)
    Say(L.Format("%s %s gave %s.", Colour("accent", L["Salvager:"]), Util.GetItemLabel(itemID),
        table.concat(parts, ", ") .. (worth and L.Format(", worth %s", Util.FormatMoney(worth)) or "")))

    if TellLucky(worth, usual, true) then Chime(false) end
end

--- This session's running total, for the Disenchanting tab's bags list.
-- Kept in memory only: it starts again at zero after a /reload.
function DisenchantLog:AddToSession(results)
    local session = self.session or { count = 0, worth = 0 }
    self.session = session

    session.count = session.count + 1
    session.worth = session.worth + (Worth(results) or 0)
end

--- How many disenchants this session and what their materials are worth.
function DisenchantLog:GetSession()
    local session = self.session
    if not session then return 0, 0 end
    return session.count, session.worth
end

--- A disenchant that finished but could not be recorded, and why.
function DisenchantLog:Miss(reason)
    local log = self:GetTable()
    log.missed = log.missed + 1
    log.lastMiss = reason

    Say(L.Format("could not record that disenchant: %s. /bts delog has more.", reason))
end

--------------------------------------------------------------------------------
-- Watching
--------------------------------------------------------------------------------

local function Now()
    return GetTime and GetTime() or 0
end

--- Is this the player? Read inside a pcall: in an instance the game can hand
--- over a value that refuses to be compared.
local function IsPlayer(unit)
    local ok, yes = pcall(function() return unit == "player" end)
    return ok and yes == true
end

local function SpellName(spellID)
    local name
    if Util.HasFunction("C_Spell.GetSpellName") then
        local gotName, value = pcall(C_Spell.GetSpellName, spellID)
        if gotName then name = value end
    elseif type(GetSpellInfo) == "function" then
        local gotName, value = pcall(GetSpellInfo, spellID)
        if gotName then name = value end
    end
    return name
end

-- The client's own name for Disenchant, read once it answers.
local clientName

local function ClientName()
    if clientName then return clientName end
    local ok, name = pcall(function()
        local value = SpellName(DISENCHANT_SPELL)
        if type(value) == "string" and value ~= "" then return value .. "" end
    end)
    if ok and name then clientName = name end
    return clientName
end

local function IsDisenchant(spellID)
    local ok, yes = pcall(function() return spellID == DISENCHANT_SPELL end)
    if ok and yes then return true end

    local name = SpellName(spellID)
    local own = ClientName()
    local same, match = pcall(function()
        return name == DISENCHANT_NAME or (own ~= nil and name == own)
    end)
    return same and match == true
end

DisenchantLog._IsDisenchant = IsDisenchant

--------------------------------------------------------------------------------
-- Arcane Salvager
--------------------------------------------------------------------------------

-- The Arcane Salvager is a Forever camp item (item 279985) that makes
-- disenchanting give more; the game does not say how much (the owner asked
-- 2026-11-24 to keep its results apart, so the two can be compared).
--
-- Salvager mode turns on from the player's own cast that places one, or
-- from a buff on the player at a disenchant, if the game gives one near a
-- Salvager. Nobody knows that buff's name yet, so `/bts delog` prints the
-- player's buffs at the last disenchants. A mode started by the cast ends
-- after SALVAGER_IDLE seconds with no disenchant, on a zone change, at
-- logout (it is never saved), or from the Stop button on the tab. One
-- started by a buff ends when the buff is gone.
--
-- Its record is `salvagerLog` (never rename it), shaped like
-- `disenchantLog`: bands, items, recent. Nothing reads it for prices; the
-- plain record is never moved, mixed or cleared.
local SALVAGER_SPELL = 1263056
DisenchantLog.SALVAGER_SPELL = SALVAGER_SPELL
-- The buff a Salvager puts on you nearby, "Boosted Disenchanting" (seen in
-- game 2026-11-24 with /bts delog).
local SALVAGER_BUFF = 1283701
local SALVAGER_BUFF_NAME = "boosted disenchanting"
DisenchantLog.SALVAGER_BUFF = SALVAGER_BUFF
DisenchantLog.SALVAGER_ITEM = 279985
DisenchantLog.SALVAGER_IDLE = 600

-- Buffs kept with each recent disenchant, for /bts delog.
local AURAS_KEPT = 12

local salvager      -- { from = "cast" | "buff", last = time of the last use }
local salvagerTimer -- bumped so only the newest idle check acts

--- Keep Salvager Results Apart: (Settings, `salvagerApart`, on to start with).
function DisenchantLog:SalvagerApart()
    return ns.Config ~= nil and ns.Config:Get("salvagerApart") == true
end

--- Account wide, like the plain record.
function DisenchantLog:GetSalvagerTable()
    if not ns.db then return { bands = {}, items = {}, recent = {} } end

    local log = ns.db.salvagerLog or {}
    ns.db.salvagerLog = log

    log.bands = log.bands or {}
    log.items = log.items or {}
    log.recent = log.recent or {}

    return log
end

--- Salvager results for one item, or nil when there are none.
function DisenchantLog:GetSalvagerItem(itemID)
    if not itemID or not ns.db or not ns.db.salvagerLog then return nil end
    return self:GetSalvagerTable().items[itemID]
end

--- Salvager results for one row of the table, or nil when there are none.
function DisenchantLog:GetSalvagerBand(key)
    if not key or not ns.db or not ns.db.salvagerLog then return nil end
    return self:GetSalvagerTable().bands[key]
end

local function Refresh()
    if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
end

--------------------------------------------------------------------------------
-- Old plain results (a player asked, the owner said build it, 2026-11-25)
--------------------------------------------------------------------------------
-- Before Keep Salvager Results Apart came in, every disenchant went in the
-- plain record, Salvager ones too. The record keeps a tally per item and
-- row, not a dated list, so only the player knows which were which. The
-- Settings row "Plain Disenchant Results:" lets them move the whole plain
-- record into the Salvager one, or clear it, each after a Confirm. The
-- Salvager record is only ever added to.

--- How many disenchants the plain record holds.
function DisenchantLog:PlainCount()
    local log = ns.db and ns.db.disenchantLog
    if type(log) ~= "table" or type(log.bands) ~= "table" then return 0 end
    local total = 0
    for _, band in pairs(log.bands) do total = total + (tonumber(band.casts) or 0) end
    return total
end

--- Add one { casts, got } record into another.
local function MergeRecord(into, from)
    into.casts = (into.casts or 0) + (tonumber(from.casts) or 0)
    into.got = into.got or {}
    for materialID, got in pairs(from.got or {}) do
        local mine = into.got[materialID]
        if not mine then
            into.got[materialID] = { times = got.times or 0, total = got.total or 0, min = got.min, max = got.max }
        else
            mine.times = (mine.times or 0) + (got.times or 0)
            mine.total = (mine.total or 0) + (got.total or 0)
            if got.min then mine.min = mine.min and math.min(mine.min, got.min) or got.min end
            if got.max then mine.max = mine.max and math.max(mine.max, got.max) or got.max end
        end
    end
end

local function MergeRecords(into, from)
    for key, record in pairs(from or {}) do
        if type(record) == "table" then
            into[key] = into[key] or { casts = 0, got = {} }
            MergeRecord(into[key], record)
        end
    end
end

local function Changed()
    DisenchantLog.version = (DisenchantLog.version or 0) + 1
    Refresh()
end

--- Move every plain result into the Salvager record. Returns how many.
function DisenchantLog:MovePlainToSalvager()
    local count = self:PlainCount()
    if count == 0 then return 0 end

    local plain = self:GetTable()
    local log = self:GetSalvagerTable()
    MergeRecords(log.bands, plain.bands)
    MergeRecords(log.items, plain.items)

    for _, entry in ipairs(plain.recent) do log.recent[#log.recent + 1] = entry end
    table.sort(log.recent, function(a, b) return (a.at or 0) > (b.at or 0) end)
    while #log.recent > RECENT_KEPT do table.remove(log.recent) end

    ns.db.disenchantLog = nil
    Changed()
    return count
end

--- Clear the plain record. The Salvager one stays. Returns how many.
function DisenchantLog:ClearPlain()
    local count = self:PlainCount()
    if count == 0 then return 0 end
    ns.db.disenchantLog = nil
    Changed()
    return count
end

--- One check a little after the idle time, so the purple line goes away by
--- itself. A single timer, not a ticker.
local function WatchIdle()
    if not (C_Timer and C_Timer.After) then return end
    salvagerTimer = (salvagerTimer or 0) + 1
    local mine = salvagerTimer
    C_Timer.After(DisenchantLog.SALVAGER_IDLE + 1, function()
        if mine ~= salvagerTimer or not salvager then return end
        if DisenchantLog:SalvagerUp() then return end
        Refresh()
    end)
end

--- Is Salvager mode on? And did a buff turn it on?
function DisenchantLog:SalvagerUp()
    if not salvager or not self:SalvagerApart() then return false, false end
    -- The buff lasts only near the Salvager: once it is gone, so is the mode.
    if salvager.from == "buff" and not self:SalvagerBuffOn() then
        salvager = nil
        return false, false
    end
    if salvager.from ~= "buff" and Now() - (salvager.last or 0) > self.SALVAGER_IDLE then
        salvager = nil
        return false, false
    end
    return true, salvager.from == "buff"
end

function DisenchantLog:StartSalvager(from)
    salvager = { from = from or "cast", last = Now() }
    WatchIdle()
    Refresh()
end

function DisenchantLog:StopSalvager()
    local was = salvager ~= nil
    salvager = nil
    if was then Refresh() end
end

--- The player's buffs as { name, spellID } pairs, each read inside a
--- pcall: in an instance the client can hand out values that raise.
function DisenchantLog:ReadAuras()
    local auras = {}

    local function Add(name, spellID)
        local ok, copy = pcall(function()
            return { name = type(name) == "string" and (name .. "") or nil,
                     spellID = type(spellID) == "number" and (spellID + 0) or nil }
        end)
        if ok and copy and (copy.name or copy.spellID) then auras[#auras + 1] = copy end
    end

    for index = 1, 40 do
        local name, spellID
        if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
            if not ok or type(data) ~= "table" then break end
            pcall(function() name, spellID = data.name, data.spellId end)
        elseif type(UnitAura) == "function" then
            local ok, a, _, _, _, _, _, _, _, _, id = pcall(UnitAura, "player", index, "HELPFUL")
            if not ok or a == nil then break end
            name, spellID = a, id
        else
            break
        end
        Add(name, spellID)
        if #auras >= AURAS_KEPT then break end
    end

    return auras
end

--- Is one of these buffs a Salvager's? By its spell, or a name that holds
--- the client's name for the Salvager, or the English word.
local function SalvagerBuff(auras)
    local own = SpellName(SALVAGER_SPELL)
    for _, aura in ipairs(auras) do
        local ok, yes = pcall(function()
            if aura.spellID == SALVAGER_BUFF or aura.spellID == SALVAGER_SPELL then return true end
            local name = aura.name and aura.name:lower() or ""
            if name:find("salvager", 1, true) or name == SALVAGER_BUFF_NAME then return true end
            return type(own) == "string" and own ~= "" and name:find(own:lower(), 1, true) ~= nil
        end)
        if ok and yes then return true end
    end
    return false
end

DisenchantLog._SalvagerBuff = SalvagerBuff

--- Is the Salvager's buff on you right now?
function DisenchantLog:SalvagerBuffOn()
    return SalvagerBuff(self:ReadAuras())
end

--- Your buffs changed. While the buff is what turned Salvager mode on, a
--- lost buff ends it and the purple line goes. Nothing is read otherwise.
function DisenchantLog:OnAurasChanged(_, unit)
    if unit and unit ~= "player" then return end
    if not salvager or salvager.from ~= "buff" then return end
    if self:SalvagerBuffOn() then return end
    self:StopSalvager()
end

--- At each disenchant: read the buffs, and say whether it was at a Salvager.
function DisenchantLog:CheckSalvager()
    if not self:SalvagerApart() then return false, nil end

    local auras = self:ReadAuras()
    if SalvagerBuff(auras) then
        if not salvager or salvager.from ~= "buff" then
            salvager = { from = "buff" }
        end
        salvager.last = Now()
        return true, auras
    end

    -- The buff was what told us, and it is gone: walked away.
    if salvager and salvager.from == "buff" then
        salvager = nil
        return false, auras
    end

    return (self:SalvagerUp()), auras
end

--- Are you at a Salvager right now? Salvager mode on, or its buff on you
--- before the first disenchant there. Kept for the rest of the frame, so
--- Butler asking about a whole bag reads your buffs only once.
local here = { at = nil, yes = false }
function DisenchantLog:AtSalvager()
    if not self:SalvagerApart() then return false end
    local now = Now()
    if here.at == now then return here.yes end
    local yes = (self:SalvagerUp()) == true
    if not yes then yes = self:SalvagerBuffOn() == true end
    here.at, here.yes = now, yes
    return yes
end

--- "Butter 60%, Dust 40%", most likely first, from a tally.
local function Odds(tally)
    local odds = {}
    for materialID, got in pairs(tally.got or {}) do
        odds[#odds + 1] = { name = MaterialLabel(materialID), chance = got.times / tally.casts }
    end
    table.sort(odds, function(a, b)
        if a.chance ~= b.chance then return a.chance > b.chance end
        return a.name < b.name
    end)
    for index, odd in ipairs(odds) do
        odds[index] = ("%s %d%%"):format(odd.name, math.floor(odd.chance * 100 + 0.5))
    end
    return table.concat(odds, ", ")
end

--- Say so when a Salvager disenchant was the one that taught its chances
--- (a player asked, 2026-12-02: the Salvager line never said when the odds
--- changed). The same words as the plain "Learned:" line.
function DisenchantLog:AnnounceSalvagerLearned(itemID, key, band, item)
    local Disenchant = ns.Disenchant
    local text = "%s %s now uses your own results: %s. From now on, its value follows what you actually get."
    local learned = false
    if item and item.casts == Disenchant.SALVAGER_LEARN_AFTER then
        Say(L.Format(text, Colour("accent", L["Learned:"]), Util.GetItemLabel(itemID), Odds(item)))
        Flash(L.Format("Learned: %s", Util.GetItemLabel(itemID)))
        learned = true
    elseif band and band.casts == Disenchant.LEARN_AFTER
        and not (item and item.casts >= Disenchant.SALVAGER_LEARN_AFTER) then
        local kind = Disenchant:DescribeKey(key)
        Say(L.Format(text, Colour("accent", L["Learned:"]), kind, Odds(band)))
        Flash(L.Format("Learned: %s", kind))
        learned = true
    end
    return learned
end

--- Add one Salvager disenchant to its own record.
function DisenchantLog:RecordSalvager(itemID, results, from, facts)
    -- What one was expected to give here, before this one counts: the
    -- Salvager's own value once there are enough, else the plain one.
    local usual = ns.Disenchant:GetSalvagerValue(itemID) or ns.Disenchant:GetValue(itemID)

    local buys = ns.DisenchantBuys
    if buys and buys.Used then pcall(buys.Used, buys, itemID, 1, results, true) end

    local log = self:GetSalvagerTable()
    local band = DisenchantLog.Add(log.bands, facts.key, results)
    local item = DisenchantLog.Add(log.items, itemID, results)

    table.insert(log.recent, 1, {
        itemID = itemID, results = results, from = from,
        at = time and time() or 0, auras = self.lastAuras,
    })
    while #log.recent > RECENT_KEPT do table.remove(log.recent) end

    if salvager then
        salvager.last = Now()
        if salvager.from ~= "buff" then WatchIdle() end
    end

    if ns.MethodProfit then pcall(ns.MethodProfit.NoteDisenchant, ns.MethodProfit, itemID, results) end

    self:AnnounceSalvager(itemID, results, usual)
    if self:AnnounceSalvagerLearned(itemID, facts.key, band, item) then Chime(true) end
    self:AddToSession(results)

    self.version = (self.version or 0) + 1
    Refresh()

    return true
end

local function ItemAt(bag, slot)
    if not Util.HasFunction("C_Container.GetContainerItemID") then return nil end
    local ok, itemID = pcall(C_Container.GetContainerItemID, bag, slot)
    if ok and type(itemID) == "number" then return itemID end
    return nil
end

--- A bag slot was picked while a spell waited for a target: that slot's
--- item is what it was pointed at. In game the item lock tells this
--- (OnItemLock); the tests call it straight.
function DisenchantLog:OnBagClick(bag, slot)
    if type(SpellIsTargeting) ~= "function" then return end

    local ok, targeting = pcall(SpellIsTargeting)
    if not ok or not targeting then return end

    local itemID = ItemAt(bag, slot)
    if itemID then
        aimed = { itemID = itemID, from = "click", at = Now() }
    end
end

--- The game locked or freed a bag slot. A slot locked with nothing on the
--- cursor is the item a spell was just pointed at. The game locks an item
--- for a move, a sale or a letter too, so a lock alone (`lock` without
--- `sent`) never says the game refused the item: only a Disenchant that
--- went out at it does.
function DisenchantLog:OnItemLock(_, bag, slot)
    if type(bag) ~= "number" or type(slot) ~= "number" then return end
    if type(GetCursorInfo) == "function" then
        local ok, held = pcall(GetCursorInfo)
        if not ok or held then return end
    end
    if not Util.HasFunction("C_Container.GetContainerItemInfo") then return end
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if not ok or type(info) ~= "table" or not info.isLocked then return end
    local itemID = ItemAt(bag, slot)
    if itemID then
        local now = Now()
        aimed = { itemID = itemID, from = "click", at = now, lock = true,
                  sent = sentAt ~= nil and now - sentAt <= 1 or nil }
    end
end

--- The bag slot under the mouse, read from the button there. Read only:
--- nothing on the button is changed.
local function SlotUnderMouse()
    local focus
    if type(GetMouseFoci) == "function" then
        local ok, foci = pcall(GetMouseFoci)
        focus = ok and type(foci) == "table" and foci[1] or nil
    elseif type(GetMouseFocus) == "function" then
        local ok, found = pcall(GetMouseFocus)
        focus = ok and found or nil
    end
    if type(focus) ~= "table" then return nil end
    local ok, bag, slot = pcall(function()
        if type(focus.GetBagID) ~= "function" or type(focus.GetID) ~= "function" then return nil end
        return focus:GetBagID() + 0, focus:GetID() + 0
    end)
    if ok and type(bag) == "number" and type(slot) == "number" and slot > 0 then return bag, slot end
    return nil
end

--- What the record thinks the spell is pointed at, for the tests.
function DisenchantLog:_Aimed() return aimed end

-- How soon after a click the game's "cannot be disenchanted" answer still
-- belongs to that item.
local REFUSE_WINDOW = 5

-- The answer to a click on the tab's own Disenchant button comes with the
-- click.
local OUR_CLICK_WINDOW = 1

--- The item the tab's own Disenchant button (UI/Disenchanter.lua) was just
--- clicked for. The mouse is on that button then, not on a bag button.
local function OurButtonItem()
    local button = ns.Disenchanter
    if type(button) ~= "table" or type(button.lastClick) ~= "number" then return nil end
    local since = Now() - button.lastClick
    if since < 0 or since > OUR_CLICK_WINDOW then return nil end
    return type(button.lastItem) == "number" and button.lastItem or nil
end

--- Is this the game's own answer for an item it will not disenchant, in
--- the client's language? Every error the game shows passes through here,
--- so nothing is built to tell.
local function IsRefusal(text)
    if type(text) ~= "string" or text == "" then return false end
    return text == _G.SPELL_FAILED_CANT_BE_DISENCHANTED or text == _G.ERR_CANT_BE_DISENCHANTED
end

--- The game said the item just clicked cannot be disenchanted: remember it,
--- so it is never offered for disenchanting again.
function DisenchantLog:OnUIError(_, _, message)
    local ok, text = pcall(function() return message .. "" end)
    if not ok or not IsRefusal(text) then return end

    -- A refused item is not locked, so the spell still waits for a target
    -- and the mouse is still on what was clicked: a bag button, or the
    -- tab's own Disenchant button.
    local itemID
    local targeting = type(SpellIsTargeting) == "function" and select(2, pcall(SpellIsTargeting))
    if targeting == true then
        local bag, slot = SlotUnderMouse()
        itemID = bag and ItemAt(bag, slot) or nil
    end
    itemID = itemID or OurButtonItem()

    -- Or the item a Disenchant went out at moments ago. An item the game
    -- locked for anything else is not it.
    if not itemID and aimed and Now() - aimed.at <= REFUSE_WINDOW and (aimed.sent or not aimed.lock) then
        itemID = aimed.itemID
    end
    if not itemID then return end

    aimed = nil
    if ns.Disenchant and ns.Disenchant:NoteRefused(itemID) then
        if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
    end
end

--- The disenchantable item in the bags with this name, if there is one.
function DisenchantLog:FindInBags(name)
    if type(name) ~= "string" or name == "" then return nil end

    local counts = ns.Inventory and ns.Inventory:GetBagCounts() or {}

    for itemID in pairs(counts) do
        if ns.Disenchant:IsDisenchantable(itemID) then
            local itemName = ns.Disenchant:ItemName(itemID)
            -- Random-suffix items carry "of the Bear" after the base name.
            if itemName == name or name:sub(1, #itemName + 1) == itemName .. " " then
                return itemID
            end
        end
    end

    return nil
end

function DisenchantLog:OnCastSent(_, unit, target, _, spellID)
    if not IsPlayer(unit) then return end

    -- A click that aimed some other spell, an enchant say, is not this one.
    if not IsDisenchant(spellID) then
        aimed = nil
        return
    end

    sentAt = Now()

    local ok, name = pcall(function() return target .. "" end)
    local named = ok and self:FindInBags(name) or nil

    -- The click is the better witness, unless the name the game sends says
    -- it was some other item.
    local clicked = aimed and Now() - aimed.at < AIM_WINDOW and aimed.itemID or nil
    if clicked and (not named or named == clicked) then
        -- The lock was this cast's only when the two came together. An
        -- older one may be a move.
        if sentAt - aimed.at <= 1 then aimed.sent = true end
        return
    end

    if named then
        aimed = { itemID = named, from = "name", at = Now(), sent = true }
    end
end

function DisenchantLog:OnCastSucceeded(_, unit, _, spellID)
    if not IsPlayer(unit) then return end

    -- Placing an Arcane Salvager yourself turns Salvager mode on. Known by
    -- its spell, or by a spell name with "Salvager" in it, in case Forever
    -- numbers the placing cast differently (2026-11-24: placed in game, and
    -- the mode did not start).
    if self:SalvagerApart() and not IsDisenchant(spellID) then
        local name = SpellName(spellID)
        local ok, placed = pcall(function()
            if spellID == SALVAGER_SPELL then return true end
            return type(name) == "string" and name:lower():find("salvager", 1, true) ~= nil
        end)
        -- Kept for /bts delog, so the real spell can be named.
        pcall(function()
            self.lastSpell = { id = type(spellID) == "number" and (spellID + 0) or nil,
                               name = type(name) == "string" and (name .. "") or nil }
        end)
        if ok and placed then
            self:StartSalvager("cast")
            return
        end
    end

    if not IsDisenchant(spellID) then return end

    local atSalvager, auras = self:CheckSalvager()
    self.lastAuras = auras

    local fresh = aimed and Now() - aimed.at < AIM_WINDOW
    cast = {
        itemID = fresh and aimed.itemID or nil,
        from = fresh and aimed.from or nil,
        at = Now(),
        salvager = atSalvager or nil,
    }
    aimed = nil
end

--- A new zone ends a Salvager mode the cast started.
function DisenchantLog:OnZoneChanged()
    if salvager and salvager.from ~= "buff" then self:StopSalvager() end
end

--- The item a loot slot came from, when the game says.
local function LootSourceItem(slot)
    if type(GetLootSourceInfo) ~= "function" then return nil end
    if not Util.HasFunction("C_Item.GetItemIDByGUID") then return nil end

    local ok, guid = pcall(GetLootSourceInfo, slot)
    if not ok or type(guid) ~= "string" then return nil end

    local checked, isItem = pcall(function() return guid:sub(1, 5) == "Item-" end)
    if not checked or not isItem then return nil end

    local gotID, itemID = pcall(C_Item.GetItemIDByGUID, guid)
    if gotID and type(itemID) == "number" then return itemID end

    return nil
end

--- Read the loot window, if it belongs to the Disenchant that just finished.
function DisenchantLog:OnLootReady()
    if not cast then return end

    local pending = cast
    if Now() - pending.at > LOOT_WINDOW then
        cast = nil
        return
    end

    if type(GetNumLootItems) ~= "function" then return end
    local gotCount, slots = pcall(GetNumLootItems)
    if not gotCount or type(slots) ~= "number" or slots < 1 then return end

    -- Read once: LOOT_READY and LOOT_OPENED both fire.
    cast = nil

    local results, itemID, from = {}, pending.itemID, pending.from
    local any = false

    for slot = 1, slots do
        -- Matched and counted inside the pcall too: in an instance the client
        -- can hand out a link or a count that raises when it is read. The ID
        -- is copied in there (the `+ 0`), so it is a plain number after.
        local gotLink, materialID = pcall(function()
            local link = GetLootSlotLink(slot)
            local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
            return id and id + 0
        end)
        if not gotLink then materialID = nil end

        if not materialID or not ns.Disenchant:IsMaterial(materialID) then
            self:Miss(L["the loot was not enchanting materials"])
            return
        end

        local gotInfo, quantity = pcall(function()
            local _, _, count = GetLootSlotInfo(slot)
            return math.max(1, tonumber(count) or 1)
        end)
        if not gotInfo then quantity = 1 end

        results[materialID] = (results[materialID] or 0) + quantity
        any = true

        local source = LootSourceItem(slot)
        if source then itemID, from = source, "loot" end
    end

    if not any then return end

    if not itemID then
        self:Miss(L["the game did not say which item was disenchanted"])
        return
    end

    local recorded, why = self:Record(itemID, results, from, pending.salvager)
    if not recorded then self:Miss(why or L["unknown"]) end
end

--------------------------------------------------------------------------------
-- Command
--------------------------------------------------------------------------------

local FROM = {
    loot = L["loot window"],
    click = L["bag click"],
    name = L["cast name"],
}

local function Describe(results)
    local parts = {}
    for materialID, count in pairs(results or {}) do
        parts[#parts + 1] = ("%dx %s"):format(count,
            ns.Disenchant:MaterialName(materialID) or Util.GetItemLabel(materialID))
    end
    table.sort(parts)
    return table.concat(parts, ", ")
end

local function Report(input)
    local log = DisenchantLog:GetTable()

    if (input or ""):lower() == "reset" then
        ns.db.disenchantLog = nil
        DisenchantLog.version = (DisenchantLog.version or 0) + 1
        ns.Print(L["your recorded disenchants are cleared, so values come from the built-in table again"])
        if ns.UI and ns.UI.RefreshActiveTab then ns.UI:RefreshActiveTab() end
        return
    end

    local total, groups, trusted = 0, 0, 0
    for _, band in pairs(log.bands) do
        total = total + (band.casts or 0)
        groups = groups + 1
        if (band.casts or 0) >= ns.Disenchant.LEARN_AFTER then trusted = trusted + 1 end
    end

    ns.Print(L.Format("%s recorded across %s; %s your results (after %d each)",
        total == 1 and L.Format("%d disenchant", total) or L.Format("%d disenchants", total),
        groups == 1 and L.Format("%d kind of item", groups) or L.Format("%d kinds of item", groups),
        trusted == 1 and L.Format("%d kind uses", trusted) or L.Format("%d kinds use", trusted),
        ns.Disenchant.LEARN_AFTER))

    local items = {}
    for itemID in pairs(log.items) do
        local _, facts = ns.Disenchant:GetOutcomes(itemID)
        if facts and facts.byItem then items[#items + 1] = Util.GetItemLabel(itemID) end
    end
    if #items > 0 then
        table.sort(items)
        ns.Print(L.Format("breaking differently from the table, so using their own results: %s",
            table.concat(items, ", ")))
    end

    if log.missed > 0 then
        ns.Print(L.Format("%d could not be recorded; the last because %s", log.missed, log.lastMiss or "?"))
    end

    for index = 1, math.min(5, #log.recent) do
        local entry = log.recent[index]
        ns.Print(L.Format("  %s gave %s (item found by %s)", Util.GetItemLabel(entry.itemID),
            Describe(entry.results), FROM[entry.from] or entry.from or "?"))
    end

    -- Salvager disenchants, and the buffs on you at the last ones, so the
    -- Salvager's buff can be named once someone disenchants beside one.
    if DisenchantLog:SalvagerApart() or (ns.db and ns.db.salvagerLog) then
        local salvagerLog = DisenchantLog:GetSalvagerTable()
        local count = 0
        for _, band in pairs(salvagerLog.bands) do count = count + (band.casts or 0) end
        local up, byBuff = DisenchantLog:SalvagerUp()
        ns.Print(L.Format("Salvager: %d recorded apart. Salvager mode is %s.", count,
            up and (byBuff and L["on, from its buff"] or L["on, from placing it"]) or L["off"]))

        for index = 1, math.min(3, #salvagerLog.recent) do
            local entry = salvagerLog.recent[index]
            ns.Print(L.Format("  Salvager: %s gave %s", Util.GetItemLabel(entry.itemID), Describe(entry.results)))
        end
    end

    local spell = DisenchantLog.lastSpell
    if spell and DisenchantLog:SalvagerApart() then
        ns.Print(L.Format("Your last spell: %s (%s)", tostring(spell.name or "?"), tostring(spell.id or "?")))
    end

    local auras = DisenchantLog.lastAuras
    if auras then
        local names = {}
        for _, aura in ipairs(auras) do
            names[#names + 1] = ("%s (%s)"):format(tostring(aura.name or "?"), tostring(aura.spellID or "?"))
        end
        ns.Print(L.Format("Your buffs at the last disenchant: %s",
            #names > 0 and table.concat(names, ", ") or L["none"]))
    end

    if total == 0 and log.missed == 0 then
        ns.Print(L["disenchant something, then run /bts delog again to see it recorded"])
    end
end

DisenchantLog._Report = Report

ns.RegisterCommand("delog", L["your recorded disenchants; /bts delog reset clears them"], Report)

-- Start or stop Salvager mode by hand, for a Salvager the addon did not
-- see placed (one already up after a /reload, or a cast it missed).
ns.RegisterCommand("salvager", L["turn Salvager mode on or off by hand: /bts salvager on|off"], function(args)
    local word = tostring(args or ""):lower():match("^(%S*)")
    if not DisenchantLog:SalvagerApart() then
        ns.Print(L["Tick Keep Salvager Results Apart in Settings first."])
        return
    end
    if word == "on" then
        DisenchantLog:StartSalvager("cast")
    elseif word == "off" then
        DisenchantLog:StopSalvager()
    end
    ns.Print((DisenchantLog:SalvagerUp()) and L["Salvager mode is on."] or L["Salvager mode is off."])
end)

ns.RegisterCommand("dechat", L["show what each disenchant gave in chat: /bts dechat on|off"], function(args)
    local word = tostring(args or ""):lower():match("^(%S*)")
    if word == "on" or word == "off" then DisenchantLog:SetChat(word == "on") end
    ns.Print(DisenchantLog:ChatOn() and L["Disenchant results show in chat."]
        or L["Disenchant results no longer show in chat."])
    if ns.UI and ns.UI.RefreshActiveTab then pcall(ns.UI.RefreshActiveTab, ns.UI) end
end)

--------------------------------------------------------------------------------
-- Setup
--------------------------------------------------------------------------------

function DisenchantLog:OnEnable()
    -- Only the player's casts are wanted (ns.RegisterPlayerEvent).
    local RegisterForPlayer = ns.RegisterPlayerEvent or ns.RegisterEvent
    RegisterForPlayer(self, "UNIT_SPELLCAST_SENT", self.OnCastSent)
    RegisterForPlayer(self, "UNIT_SPELLCAST_SUCCEEDED", self.OnCastSucceeded)
    RegisterForPlayer(self, "UNIT_AURA", self.OnAurasChanged)
    ns.RegisterEvent(self, "LOOT_READY", self.OnLootReady)
    ns.RegisterEvent(self, "LOOT_OPENED", self.OnLootReady)
    ns.RegisterEvent(self, "ZONE_CHANGED_NEW_AREA", self.OnZoneChanged)
    ns.RegisterEvent(self, "UI_ERROR_MESSAGE", self.OnUIError)

    -- The item a spell is pointed at is locked by the game. Never hook
    -- C_Container: every bag click runs through it, and a hook there got
    -- the addon blamed for blocking a Scroll of Spirit (2026-12-12).
    ns.RegisterEvent(self, "ITEM_LOCK_CHANGED", self.OnItemLock)
end
