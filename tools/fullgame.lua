-- The whole addon in a loose fake game, for tests that walk a player's
-- steps through every module at once (tools/test_smoothplay.lua).
--
--     local game = dofile(lfs_cwd .. "/tools/fullgame.lua").New({ db = save })
--     game:Login()
--     game.ns.UI:Show()
--     game:Fire("PLAYER_MONEY")
--     game:Frames(120)
--
-- Every TOC file is loaded into its own table of globals (`game.env`), so
-- nothing leaks into the other suites, which share one Lua state. Anything
-- the game would have and this does not answers as a callable, indexable
-- nothing. `opts.db` is the account save; make one up, never use a real one.
--
-- Time is counted, not measured, so a run is the same on every machine:
--   * `game:Cost(owner, "Name", units)` makes each call of that function
--     take `units` ms on the game's clock (debugprofilestop), which is the
--     clock the frame workers budget by.
--   * `game:Frames(n)` runs n frames of timers and OnUpdates and notes
--     what each frame cost; `game:Worst()` is the dearest frame since
--     `game:Mark()`, and `game.spent` what the last direct call cost.

local M = {}

local BASE = { "string", "table", "math", "pairs", "ipairs", "next", "type", "tostring",
    "tonumber", "select", "unpack", "pcall", "xpcall", "error", "assert", "setmetatable",
    "getmetatable", "rawget", "rawset", "rawequal", "loadstring", "setfenv", "getfenv",
    "collectgarbage", "debug", "os" }

function M.New(opts)
    opts = opts or {}
    local root = opts.root or lfs_cwd
    local guid = opts.guid or "Player-1-00000001"
    local game = { cpu = 0, now = 1000, frames = {}, errors = {}, items = opts.items or {},
        slots = opts.slots or {}, money = opts.money or 1550000, guid = guid }

    local env = {}
    for _, name in ipairs(BASE) do env[name] = _G[name] end
    env._G = env
    env.print = function() end
    game.env = env

    local Auto
    local autoMeta = {}
    autoMeta.__index = function() return Auto() end
    autoMeta.__call = function() return nil end
    Auto = function() return setmetatable({}, autoMeta) end

    local frames = {}
    local function Stub(fields)
        local f = fields or {}
        f._shown = f._shown or false
        f._scripts = {}
        f._events = {}
        function f:Show() if not self._shown then self._shown = true; local s = self._scripts.OnShow; if s then s(self) end end end
        function f:Hide() if self._shown then self._shown = false; local s = self._scripts.OnHide; if s then s(self) end end end
        function f:IsShown() return self._shown end
        function f:IsVisible()
            local p = self
            while p do
                if not p._shown then return false end
                p = rawget(p, "_parent")
            end
            return true
        end
        function f:SetShown(v) if v then self:Show() else self:Hide() end end
        function f:SetHeight(v) self._h = v end
        function f:GetHeight() return self._h or 20 end
        function f:SetWidth(v) self._w = v end
        function f:GetWidth() return self._w or 200 end
        function f:SetSize(w, h) self._w, self._h = w, h end
        function f:GetSize() return self._w or 200, self._h or 20 end
        function f:SetText(v) self._text = v end
        function f:GetText() return self._text end
        function f:GetStringWidth() return #(tostring(self._text or "")) * 6 end
        function f:GetStringHeight() return 12 end
        function f:SetScript(s, fn) self._scripts[s] = fn end
        function f:GetScript(s) return self._scripts[s] end
        function f:HookScript(s, fn)
            local before = self._scripts[s]
            self._scripts[s] = function(...) if before then before(...) end return fn(...) end
        end
        function f:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
        function f:GetNumPoints() return 1 end
        function f:GetLeft() return 100 end
        function f:GetRight() return 300 end
        function f:GetTop() return 600 end
        function f:GetBottom() return 400 end
        function f:GetCenter() return 200, 500 end
        function f:GetRect() return 100, 400, 200, 200 end
        function f:GetScale() return 1 end
        function f:GetEffectiveScale() return 1 end
        function f:GetFrameLevel() return 1 end
        function f:GetFrameStrata() return "MEDIUM" end
        function f:GetParent() return self._parent or env.UIParent end
        function f:SetParent(p) self._parent = p end
        function f:RegisterEvent(e) self._events[e] = true end
        function f:UnregisterEvent(e) self._events[e] = nil end
        function f:IsEventRegistered(e) return self._events[e] end
        function f:CreateTexture() return Stub({ _parent = self, _shown = true }) end
        function f:CreateFontString() return Stub({ _parent = self, _shown = true }) end
        function f:CreateAnimationGroup() return Stub({ _parent = self }) end
        function f:CreateMaskTexture() return Stub({ _parent = self }) end
        function f:GetFontString() self._fs = self._fs or Stub(); return self._fs end
        function f:GetChildren() return end
        function f:GetRegions() return end
        function f:GetNumChildren() return 0 end
        function f:GetValue() return self._value or 0 end
        function f:SetValue(v) self._value = v end
        function f:GetMinMaxValues() return 0, 100 end
        function f:GetVerticalScroll() return 0 end
        function f:GetVerticalScrollRange() return 0 end
        function f:GetName() return self._name end
        function f:GetObjectType() return self._type or "Frame" end
        function f:IsObjectType() return false end
        function f:IsMouseOver() return false end
        function f:IsForbidden() return false end
        function f:IsProtected() return false end
        function f:GetAlpha() return 1 end
        function f:GetAttribute(k) return self._attr and self._attr[k] end
        function f:SetAttribute(k, v) self._attr = self._attr or {}; self._attr[k] = v end
        function f:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
        function f:GetTextColor() return 1, 1, 1, 1 end
        function f:GetVertexColor() return 1, 1, 1, 1 end
        function f:GetTexture() return nil end
        function f:GetNumLines() return 0 end
        function f:NumLines() return 0 end
        function f:GetID() return self._id or 0 end
        function f:SetID(v) self._id = v end
        function f:IsEnabled() return true end
        function f:GetChecked() return self._checked end
        function f:SetChecked(v) self._checked = v end
        function f:GetCursorPosition() return 0 end
        function f:HasFocus() return false end
        function f:IsDragging() return false end
        function f:IsMovable() return true end
        function f:GetDataProvider() return nil end
        return setmetatable(f, { __index = function(self, k)
            if type(k) ~= "string" or k:sub(1, 1) == "_" or not k:match("^%u") then return nil end
            local noop = function() end
            rawset(self, k, noop)
            return noop
        end })
    end
    game.Stub = Stub

    ----------------------------------------------------------------------------
    -- The clock, timers and frames
    ----------------------------------------------------------------------------

    local timers = {}
    env.debugprofilestop = function() return game.cpu end
    env.GetTime = function() return game.now end
    env.GetTimePreciseSec = function() return game.now end
    env.time = function(t) if t then return os.time(t) end return 1796300000 + math.floor(game.now) end
    env.date = os.date
    local function Timer(delay, fn, period, left)
        local t = { at = game.now + (delay or 0), fn = fn, period = period, left = left }
        function t:Cancel() self.dead = true end
        function t:IsCancelled() return self.dead end
        timers[#timers + 1] = t
        return t
    end
    env.C_Timer = {
        After = function(d, fn) Timer(d, fn) end,
        NewTimer = function(d, fn) return Timer(d, fn) end,
        NewTicker = function(p, fn, n) return Timer(p, fn, p, n) end,
    }

    local function Call(fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then game.errors[#game.errors + 1] = tostring(err) end
    end

    --- Make each call of owner[name] take `units` ms on the game's clock.
    function game:Cost(owner, name, units)
        local inner = owner[name]
        owner[name] = function(...)
            game.cpu = game.cpu + (units or 1)
            return inner(...)
        end
    end

    --- Run fn now, as a click or a call would; game.spent is what it cost.
    function game:Do(fn, ...)
        local before = game.cpu
        Call(fn, ...)
        game.spent = game.cpu - before
        return game.spent
    end

    --- One frame: the timers that are due, then every shown frame's OnUpdate.
    function game:Frame(step)
        step = step or (1 / 60)
        game.now = game.now + step
        local before = game.cpu
        local due, keep = {}, {}
        for _, t in ipairs(timers) do
            if t.dead then
            elseif t.at <= game.now then due[#due + 1] = t
            else keep[#keep + 1] = t end
        end
        timers = keep
        for _, t in ipairs(due) do
            Call(t.fn, t)
            if t.period and not t.dead then
                if t.left then t.left = t.left - 1 end
                if not t.left or t.left > 0 then t.at = game.now + t.period; timers[#timers + 1] = t end
            end
        end
        for index = 1, #frames do
            local f = frames[index]
            local update = f._shown and f._scripts.OnUpdate
            if update then Call(update, f, step) end
        end
        game.frames[#game.frames + 1] = game.cpu - before
    end

    function game:Frames(count, step)
        for _ = 1, count do game:Frame(step) end
    end

    --- Forget the frames run so far.
    function game:Mark() game.frames = {} end

    --- The dearest frame since Mark, and how many frames cost anything.
    function game:Worst()
        local worst, busy = 0, 0
        for _, cost in ipairs(game.frames) do
            if cost > worst then worst = cost end
            if cost > 0 then busy = busy + 1 end
        end
        return worst, busy
    end

    --- Fire a game event at every frame that asked for it.
    function game:Fire(event, ...)
        local list = {}
        for _, f in ipairs(frames) do
            if f._events[event] and f._scripts.OnEvent then list[#list + 1] = f end
        end
        local before = game.cpu
        for _, f in ipairs(list) do Call(f._scripts.OnEvent, f, event, ...) end
        game.spent = game.cpu - before
        return game.spent
    end

    ----------------------------------------------------------------------------
    -- The client
    ----------------------------------------------------------------------------

    env.CreateFrame = function(kind, name, parent)
        -- A new frame is shown, as the game's are, until the addon hides it.
        local f = Stub({ _parent = parent, _name = name, _type = kind, _shown = true })
        if name then env[name] = f end
        frames[#frames + 1] = f
        return f
    end
    env.UIParent = Stub({ _shown = true })
    env.UIParent.GetWidth = function() return 1920 end
    env.UIParent.GetHeight = function() return 1080 end
    env.UIParent.GetRight = function() return 1920 end
    env.UIParent.GetLeft = function() return 0 end
    env.UIParent.GetTop = function() return 1080 end
    env.UIParent.GetBottom = function() return 0 end
    env.WorldFrame = Stub({ _shown = true })
    env.Minimap = Stub({ _shown = true })
    env.GameTooltip = Stub()
    env.ProfessionsFrame = Stub({ _name = "ProfessionsFrame" })
    env.DEFAULT_CHAT_FRAME = { AddMessage = function() end }
    env.SlashCmdList = {}
    env.UISpecialFrames = {}
    env.StaticPopupDialogs = {}
    env.geterrorhandler = function() return function(err) game.errors[#game.errors + 1] = tostring(err) end end
    env.GetLocale = function() return opts.locale or "enUS" end
    env.GetBuildInfo = function() return "1.60.1", "70959", "Dec 1 2026", 16001 end
    env.UnitGUID = function(unit) if unit == "player" then return guid end end
    env.UnitName = function(unit) if unit == "player" then return "Tester" end end
    env.UnitFullName = function(unit) if unit == "player" then return "Tester", "TestRealm" end end
    env.GetRealmName = function() return "Test Realm" end
    env.GetNormalizedRealmName = function() return "TestRealm" end
    env.UnitFactionGroup = function() return "Horde", "Horde" end
    env.UnitLevel = function() return 47 end
    env.UnitClass = function() return "Warlock", "WARLOCK", 9 end
    env.UnitRace = function() return "Orc", "Orc", 2 end
    env.GetMoney = function() return game.money end
    env.InCombatLockdown = function() return false end
    env.IsLoggedIn = function() return true end
    env.IsShiftKeyDown = function() return false end
    env.IsControlKeyDown = function() return false end
    env.IsAltKeyDown = function() return false end
    env.hooksecurefunc = function(a, b, c)
        local owner, name, hook = env, a, b
        if type(a) == "table" then owner, name, hook = a, b, c end
        local orig = rawget(owner, name)
        if type(orig) ~= "function" then return end
        owner[name] = function(...) local r = { orig(...) }; hook(...); return unpack(r) end
    end
    env.strsplit = function(sep, s, n)
        local out = {}
        for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = piece end
        return unpack(out)
    end
    env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    env.strjoin = function(sep, ...) return table.concat({ ... }, sep) end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.tinsert, env.tremove = table.insert, table.remove
    env.format = string.format
    env.strlower, env.strupper, env.strfind, env.strsub = string.lower, string.upper, string.find, string.sub
    env.gsub, env.strlen, env.strrep, env.strmatch = string.gsub, string.len, string.rep, string.match
    env.floor, env.ceil, env.max, env.min, env.abs = math.floor, math.ceil, math.max, math.min, math.abs
    env.mod = math.fmod
    env.tContains = function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
    local function Copy(t)
        local c = {}
        for k, v in pairs(t) do c[k] = type(v) == "table" and Copy(v) or v end
        return c
    end
    env.CopyTable = Copy
    env.Mixin = function(o, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do o[k] = v end end return o end
    env.CreateFromMixins = function(...) return env.Mixin({}, ...) end
    env.securecallfunction = function(fn, ...) return fn(...) end
    env.issecretvalue = function() return false end
    env.Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2 } }

    -- Items: game.items[itemID] = { name, quality, class, vendor, stack }.
    local function IdOf(x)
        if type(x) == "number" then return x end
        if type(x) == "string" then return tonumber(x:match("item:(%d+)")) or tonumber(x) end
    end
    local function Link(id)
        local item = game.items[id]
        return ("|cffffffff|Hitem:%d::::::::47:::::|h[%s]|h|r"):format(id, item and item.name or ("Item " .. id))
    end
    game.Link = Link
    local function Info(x)
        local id = IdOf(x)
        local item = id and game.items[id]
        if not item then return nil end
        local class = item.class or 7
        return item.name, Link(id), item.quality or 1, item.level or 1, 0, "Trade Goods", "Other",
            item.stack or 20, item.equip or "", 134400, item.vendor or 0, class, 0, 0, 0
    end
    local function Instant(x)
        local id = IdOf(x)
        if not id then return nil end
        local item = game.items[id] or {}
        return id, "Trade Goods", "Other", item.equip or "", 134400, item.class or 7, 0
    end
    env.GetItemInfo, env.GetItemInfoInstant = Info, Instant
    env.GetItemQualityColor = function() return 1, 1, 1, "ffffffff" end

    -- Bags: game.slots[index] = { itemID, stackCount }, twenty to a bag.
    local function Slot(bag, slot)
        if bag < 0 or bag > 4 then return nil end
        local held = game.slots[bag * 20 + slot]
        if not held then return nil end
        held.hyperlink = held.hyperlink or Link(held.itemID)
        held.iconFileID, held.quality = 134400, (game.items[held.itemID] or {}).quality or 1
        return held
    end
    local function Count(x)
        local id, total = IdOf(x), 0
        for _, held in pairs(game.slots) do
            if held.itemID == id then total = total + (held.stackCount or 1) end
        end
        return total
    end
    env.GetItemCount = Count
    env.NUM_BAG_SLOTS = 4
    env.C_Container = {
        GetContainerNumSlots = function(bag) return (bag >= 0 and bag <= 4) and 20 or 0 end,
        GetContainerItemInfo = function(bag, slot) return Slot(bag, slot) end,
        GetContainerItemID = function(bag, slot) local held = Slot(bag, slot) return held and held.itemID end,
        GetContainerItemLink = function(bag, slot) local held = Slot(bag, slot) return held and held.hyperlink end,
        GetContainerNumFreeSlots = function() return 2, 0 end,
    }
    env.C_Item = {
        GetItemInfo = Info,
        GetItemInfoInstant = Instant,
        GetItemCount = Count,
        GetItemNameByID = function(id) local item = game.items[IdOf(id)] return item and item.name end,
        GetItemQualityByID = function(id) local item = game.items[IdOf(id)] return item and item.quality or 1 end,
        GetItemIconByID = function() return 134400 end,
        RequestLoadItemDataByID = function() end,
        DoesItemExistByID = function() return true end,
        IsItemDataCachedByID = function() return true end,
    }

    -- The mailbox: game.inbox = { { sender, subject, money, items = { { id,
    -- count } }, invoice = { name, buyer, bid, deposit, cut } } }.
    game.inbox = opts.inbox or {}
    env.AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
    env.AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
    env.GetInboxNumItems = function() return #game.inbox, #game.inbox end
    env.GetInboxHeaderInfo = function(index)
        local mail = game.inbox[index]
        if not mail then return nil end
        return nil, nil, mail.sender, mail.subject, mail.money or 0, 0, 29.5, #(mail.items or {}),
            false, false, false, false, false, 1
    end
    env.GetInboxItem = function(index, slot)
        local held = game.inbox[index] and game.inbox[index].items and game.inbox[index].items[slot]
        if not held then return nil end
        return (game.items[held.id] or {}).name, held.id, 134400, held.count or 1, 1, true
    end
    env.GetInboxItemLink = function(index, slot)
        local held = game.inbox[index] and game.inbox[index].items and game.inbox[index].items[slot]
        return held and Link(held.id)
    end
    env.GetInboxInvoiceInfo = function(index)
        local invoice = game.inbox[index] and game.inbox[index].invoice
        if not invoice then return nil end
        return "seller", invoice.name, invoice.buyer or "Buyer", invoice.bid, invoice.bid,
            invoice.deposit or 0, invoice.cut or 0, 0, 0, 0, 1
    end
    env.GetInboxText = function() return "" end
    env.ATTACHMENTS_MAX_RECEIVE = 16

    -- Tooltips: game:Hover(itemID) shows an item's tooltip the way the
    -- game does, through the data processor.
    local tooltipCalls = {}
    env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
        tooltipCalls[#tooltipCalls + 1] = { kind = kind, fn = fn }
    end }
    function game:Hover(itemID)
        local tip = env.GameTooltip
        tip._shown, tip._lines = true, 0
        tip.GetItem = function() return (game.items[itemID] or {}).name, Link(itemID), itemID end
        tip.AddLine = function(self) self._lines = self._lines + 1 end
        tip.AddDoubleLine = tip.AddLine
        tip.NumLines = function(self) return self._lines end
        local data = { type = 0, id = itemID, hyperlink = Link(itemID) }
        return game:Do(function()
            for _, call in ipairs(tooltipCalls) do
                if call.kind == 0 then call.fn(tip, data) end
            end
        end)
    end

    -- The profession window, shut. game.skills[skill line] = { level, max }.
    game.skills = opts.skills or { [2948] = { 200, 300 } }
    env.C_TradeSkillUI = {
        GetProfessionInfoBySkillLineID = function(skillLineID)
            local skill = game.skills[skillLineID]
            if not skill then return { professionID = skillLineID, skillLevel = 0, maxSkillLevel = 0 } end
            return { professionID = skillLineID, professionName = "Tailoring",
                skillLevel = skill[1], maxSkillLevel = skill[2] }
        end,
        GetAllRecipeIDs = function() return {} end,
        GetAllProfessionTradeSkillLines = function() return { 171, 164, 333, 202, 182, 165, 186, 393, 197 } end,
        IsTradeSkillReady = function() return false end,
        IsTradeSkillLinked = function() return false end,
        IsTradeSkillGuild = function() return false end,
        IsNPCCrafting = function() return false end,
        GetRecipesTracked = function() return {} end,
        GetCategories = function() return {} end,
    }

    -- Every other global: a loose nothing, so the files load.
    setmetatable(env, { __index = function(t, k)
        if type(k) == "string" and (k:match("^C_") or k:match("Frame$")) then
            local a = Auto()
            rawset(t, k, a)
            return a
        end
        return nil
    end })

    ----------------------------------------------------------------------------
    -- The addon
    ----------------------------------------------------------------------------

    env.BlackthornesTSDB = opts.db
    env.BlackthornesTSCharDB = opts.charDB

    local ns = {}
    game.ns = ns
    game.loadFailed = {}
    for line in io.lines(root .. "/Blackthornes_TS.toc") do
        line = line:gsub("\r$", "")
        -- "Locale\deDE.lua [AllowLoadTextLocale deDE]" loads in that language
        -- alone, as in the game.
        local only = line:match("%[AllowLoadTextLocale ([^%]]+)%]")
        if only then
            line = (", " .. only .. ","):find(" " .. env.GetLocale() .. ",", 1, true)
                and line:gsub("%s*%[.*$", "") or ""
        end
        if line ~= "" and not line:find("^#") and line:find("%.lua$") then
            local file = line:gsub("\\", "/")
            local chunk, err = loadfile(root .. "/" .. file)
            if chunk then
                setfenv(chunk, env)
                local ok, failed = pcall(chunk, "Blackthornes_TS", ns)
                if not ok then err = failed end
            end
            if err then game.loadFailed[#game.loadFailed + 1] = file .. ": " .. tostring(err) end
        end
    end

    --- Log in and let the first seconds pass.
    function game:Login(seconds)
        game:Fire("ADDON_LOADED", "Blackthornes_TS")
        game.loginCost = game:Fire("PLAYER_LOGIN")
        game:Fire("PLAYER_ENTERING_WORLD", true, false)
        game:Frames(math.floor((seconds or 10) * 20), 0.05)
        game:Mark()
    end

    return game
end

--- A made-up account save: `recipes` crafts for the character playing and
--- `items` priced items, scanned an hour ago. Nothing from a real save.
function M.Save(opts)
    opts = opts or {}
    local guid = opts.guid or "Player-1-00000001"
    local realm = "Test Realm-Horde"
    local seen = 1796300000 + 1000 - 3600
    local items, prices = {}, {}
    local priced = opts.items or 600
    for index = 1, priced do
        local itemID = 1000 + index
        items[itemID] = { name = "Thing " .. index, quality = 1 + index % 3, vendor = 5 + index % 40 }
        prices[itemID] = { market = 200 + index * 7, min = 180 + index * 7, rivalMin = 180 + index * 7,
            quantity = 5 + index % 30, scans = 20, seen = seen }
    end
    local recipes = {}
    for index = 1, opts.recipes or 120 do
        local recipeID = 50000 + index
        recipes[recipeID] = {
            recipeID = recipeID, name = "Craft " .. index, skillLineID = 2948,
            -- Sells for well over its materials, so the lists have rows.
            outputItemID = 1000 + priced - index,
            quantityMin = 1, quantityMax = 1, cachedAt = seen,
            reagents = { { itemID = 1000 + index, quantity = 1 } },
            skillUp = { at = seen, skill = 200, source = "relativeDifficulty",
                tier = index % 2 == 0 and "optimal" or "medium" },
        }
    end
    local slots = {}
    for index = 1, 30 do slots[index] = { itemID = 1000 + index, stackCount = 5 } end
    local db = {
        schema = 1,
        prices = { [realm] = prices },
        lastFullScanByRealm = { [realm] = seen },
        characters = { [guid] = {
            guid = guid, name = "Tester", realm = "Test Realm", faction = "Horde", class = "Warlock",
            classFile = "WARLOCK", level = 47, gold = 1550000, recipes = recipes, inventory = {},
            professions = { { name = "Tailoring", skillLineID = 2948, learned = true,
                skillLevel = 200, maxSkillLevel = 300 } },
            professionLines = { [2948] = true }, lastSkillLine = 2948,
        } },
    }
    return db, items, slots
end

return M
