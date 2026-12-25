-- Blackthornes Tradeskills -- Logic/RealmPrices.lua
-- Auction prices shared with players on your realm, over a hidden channel.
--
-- The owner said build it (2026-10-20, from a mockup whose words he
-- approved), after asking for live prices without an app or a server. Guild
-- sharing (Logic/GuildPrices.lua) was chosen over the whole server on
-- 2026-10-07 for fear of made-up prices, so this one asks more before it
-- believes anything. Tradeskills only: Farmer stays guild at most.
--
-- On unless unticked (2026-10-28); Settings, Sharing, YOUR REALM: `realmPrices`. When on:
--   * Tradeskills joins a hidden chat channel named for the realm's side
--     (CHANNEL_BASE plus A, H or N) and keeps its join and leave lines out of
--     chat. The probe of 2026-10-20 found Forever lets addons join one and
--     send to it, but throttles hard: about 8 at once, and one every half
--     second was still too fast. So a scan goes out a message every
--     SEND_GAP seconds, at most once an hour, never in a fight, and not at
--     all when COVERED_BY others already shared a scan from about then.
--   * Only item numbers and prices go out. Senders are kept by a hash of
--     their name, never the name, in `realmPrices[realm][itemID]` (never
--     rename it).
--   * One player's price is used (the owner, 2026-11-18, in place of "3
--     players agree"). Once several have sent one, the middle of the last
--     SENDERS_PER_ITEM is taken. A price under 5% of the one you know (your
--     own, else your guild's) or over 10 times it is not taken at all
--     (RealmPrices.TooFar).
--   * It only fills gaps, after your own scans and your guild's prices
--     (Data/Prices.lua). Used for USE_FOR, kept KEEP, as guild prices are.
--   * When the server refuses what we send (a player's chat filled with
--     "[2. BTSPricesA] That operation is not permitted in this channel.",
--     2026-11-09), the refusal is hidden like the join lines, the rest of the
--     share is dropped and nothing goes out for BACK_OFF seconds, doubled each
--     time, and not again this session after MAX_REFUSALS. Listening goes on,
--     so the player still gets everyone else's prices.

local _, ns = ...
local L = ns.L or setmetatable({ Format = string.format }, { __index = function(_, key) return key end })

local RealmPrices = ns.NewModule("RealmPrices")

local Comm = ns.Comm

local HOUR = 3600
RealmPrices.CHANNEL_BASE = "BTSPrices"
RealmPrices.SHARE_EVERY = HOUR
RealmPrices.SCAN_FRESH = 30 * 60      -- only a scan this recent is shared
RealmPrices.HEARD_COVERS = 30 * 60    -- others' scans this close cover yours
RealmPrices.KEEP = 7 * 24 * HOUR
RealmPrices.USE_FOR = 3 * 24 * HOUR
RealmPrices.MAX_ITEMS = 2000          -- items one share sends
RealmPrices.MIN_SENDERS = 1           -- players needed before a price is used
RealmPrices.COVERED_BY = 3            -- others' shares that make ours not needed
RealmPrices.SENDERS_PER_ITEM = 5      -- the last prices kept for an item
RealmPrices.FAR = 10                  -- over 10x the price you know is refused
RealmPrices.LOW = 20                  -- under 1/20 (5%) of it is refused
RealmPrices.MAX_PER_SENDER_HOUR = 4000
RealmPrices.MAX_ITEM_ID = 10000000
RealmPrices.MAX_STORED = 20000        -- items kept for a realm
RealmPrices.SEND_GAP = 3              -- seconds between messages to the channel
-- Chat Notice (2026-11-18): realm prices trickle in from many players, so
-- they are added up and said once quiet, at most once every NOTICE_EVERY.
RealmPrices.NOTICE_QUIET = 30
RealmPrices.NOTICE_EVERY = 10 * 60
RealmPrices.JOIN_DELAY = 20           -- seconds after login before joining
RealmPrices.REJOIN_DELAY = 5          -- seconds after the player leaves it by hand
-- The game's own channels (General, Trade, LocalDefense) join as you enter
-- the world. Ours waits for them, else it takes /1 (a player's report,
-- 2026-11-21); with none in this long after login it joins anyway.
RealmPrices.GAME_CHANNELS_WAIT = 120
RealmPrices.STEP_RECHECK = 2          -- seconds before looking again after moving ours back
RealmPrices.BACK_OFF = 15 * 60        -- seconds of quiet after the first refusal
RealmPrices.MAX_BACK_OFF = 6 * HOUR
RealmPrices.MAX_REFUSALS = 3          -- refusals before it stops sending this session
RealmPrices.REFUSAL_WINDOW = 10       -- seconds after a send a notice counts against it

-- Notices about our own place in the channel; anything else on our channel
-- just after we sent is the server saying no.
RealmPrices.OWN_NOTICES = {
    YOU_JOINED = true, YOU_CHANGED = true, YOU_LEFT = true, SUSPENDED = true,
}
-- Notices that are a refusal whenever they come.
RealmPrices.REFUSALS = {
    NOT_PERMITTED = true, THROTTLED = true, MUTED = true, BANNED = true,
    TRIAL_RESTRICTED = true, NOT_ALLOWED = true,
}

--------------------------------------------------------------------------------
-- Saved data
--------------------------------------------------------------------------------

function RealmPrices:IsOn()
    return ns.Config and ns.Config:Get("realmPrices") ~= false
end

local function RealmTable(create)
    local db = ns.db
    if not db then return nil end
    if type(db.realmPrices) ~= "table" then
        if not create then return nil end
        db.realmPrices = {}
    end
    local key = ns.Config:GetRealmKey()
    local realm = db.realmPrices[key]
    if type(realm) ~= "table" then
        if not create then return nil end
        realm = {}
        db.realmPrices[key] = realm
    end
    return realm
end

-- An item's entry is a flat list, four values per player:
-- their name's hash, when their scan was, market value, cheapest listing.
local STRIDE = 4

--- Who sent it, as kept: a hash of the name, never the name.
function RealmPrices.SenderKey(sender)
    local key = Comm.NameKey(sender)
    return key and ("h" .. Comm.Hash(key)) or nil
end

--- Keep one player's price for an item: replaces their last one, else the
--- oldest when the item already has SENDERS_PER_ITEM.
function RealmPrices:Store(itemID, sender, at, market, lowest)
    local realm = RealmTable(true)
    if not realm then return end

    local list = realm[itemID]
    if type(list) ~= "table" then
        if type(self.stored) ~= "number" then self.stored = self:Count() end
        if self.stored >= self.MAX_STORED then return end
        self.stored = self.stored + 1
        list = {}
        realm[itemID] = list
    end

    local slot, oldest, oldestAt
    for index = 1, #list, STRIDE do
        if list[index] == sender then slot = index break end
        if not oldestAt or (list[index + 1] or 0) < oldestAt then oldest, oldestAt = index, list[index + 1] or 0 end
    end
    if not slot then
        if #list / STRIDE < self.SENDERS_PER_ITEM then
            slot = #list + 1
        else
            slot = oldest
        end
    end
    if slot ~= #list + 1 and (list[slot + 1] or 0) > at then return end

    list[slot], list[slot + 1], list[slot + 2], list[slot + 3] = sender, at, market, lowest or market
    self.version = (self.version or 0) + 1
end

local function Median(values)
    table.sort(values)
    local count = #values
    if count == 0 then return nil end
    if count % 2 == 1 then return values[(count + 1) / 2] end
    return math.floor((values[count / 2] + values[count / 2 + 1]) / 2 + 0.5)
end

--- What players on the realm say an item is worth: the middle of their last
--- prices, once MIN_SENDERS of them are fresh. `which` as GuildPrices.
-- @return copper, and when the newest of those scans was; nil without
function RealmPrices:GetValue(itemID, which, now)
    if which == "rival" then return nil end
    local realm = RealmTable(false)
    local list = realm and realm[itemID]
    if type(list) ~= "table" then return nil end

    now = now or time()
    local low = (which == "min" or which == "lowest")
    -- One player's price is answered without a table, as GuildPrices does.
    local count, first, values, newest = 0, nil, nil, nil
    for index = 1, #list, STRIDE do
        local at = list[index + 1]
        local value = low and list[index + 3] or list[index + 2]
        if type(at) == "number" and type(value) == "number" and now - at <= self.USE_FOR then
            count = count + 1
            if count == 1 then
                first = value
            else
                values = values or { first }
                values[count] = value
            end
            if not newest or at > newest then newest = at end
        end
    end
    if count == 0 or count < self.MIN_SENDERS then return nil end
    if not values then return first, newest end
    return Median(values), newest
end

--- Does a list hold only prices no older than `keep` seconds?
local function AllRecent(list, now, keep)
    if type(list) ~= "table" then return false end
    local count = #list
    if count == 0 then return false end
    for index = 2, count + 1, STRIDE do
        local at = list[index]
        if type(at) ~= "number" or now - at > keep then return false end
    end
    return true
end

--- Drop prices older than KEEP, and items left with none.
function RealmPrices:Prune(now)
    now = now or time()
    local removed = 0
    self.stored = nil
    for _, realm in pairs((ns.db and ns.db.realmPrices) or {}) do
        if type(realm) == "table" then
            for itemID, list in pairs(realm) do
                -- Looked through first: most lists lose nothing, and this
                -- runs over every item at login.
                if not AllRecent(list, now, self.KEEP) then
                    local kept = {}
                    if type(list) == "table" then
                        for index = 1, #list, STRIDE do
                            if type(list[index + 1]) == "number" and now - list[index + 1] <= self.KEEP then
                                for offset = 0, STRIDE - 1 do kept[#kept + 1] = list[index + offset] end
                            end
                        end
                    end
                    if #kept == 0 then
                        realm[itemID] = nil
                        removed = removed + 1
                    elseif #kept < #list then
                        realm[itemID] = kept
                    end
                end
            end
        end
    end
    self.version = (self.version or 0) + 1
    return removed
end

--- Items kept for this realm, and how many players sent them. The players
--- are counted only when asked (the Settings line), and again only after
--- something new was kept.
function RealmPrices:Count()
    local realm = RealmTable(false)
    local count = 0
    for _ in pairs(realm or {}) do count = count + 1 end
    return count
end

function RealmPrices:Players()
    if self.playersAt == self.version and self.players then return self.players end
    local seen, players = {}, 0
    for _, list in pairs(RealmTable(false) or {}) do
        if type(list) == "table" then
            for index = 1, #list, STRIDE do
                local who = list[index]
                if who ~= nil and not seen[who] then seen[who] = true players = players + 1 end
            end
        end
    end
    self.players, self.playersAt = players, self.version
    return players
end

--------------------------------------------------------------------------------
-- The channel
--------------------------------------------------------------------------------

local function InCombat()
    local ok, inCombat = pcall(InCombatLockdown)
    return ok and inCombat == true
end

local function Uptime()
    local ok, now = pcall(GetTime)
    return ok and type(now) == "number" and now or 0
end

--- The hidden channel's name: one per side, as the auction house is.
function RealmPrices:ChannelName()
    local side = "N"
    local ok, faction = pcall(UnitFactionGroup, "player")
    faction = ok and Comm.Plain(faction) or nil
    if faction == "Alliance" then side = "A" elseif faction == "Horde" then side = "H" end
    return self.CHANNEL_BASE .. side
end

--- Is this channel name (as a message or a notice gives it) ours?
function RealmPrices:IsOurs(text)
    text = Comm.Plain(text)
    if type(text) ~= "string" then return false end
    return text:lower():find(self.CHANNEL_BASE:lower(), 1, true) ~= nil
end

--- Our channel's join and leave lines are kept out of chat.
function RealmPrices.FilterNotice(_, _, _, _, _, channelString, _, _, _, _, channelName)
    return RealmPrices:IsOurs(channelName) or RealmPrices:IsOurs(channelString)
end

--- Hide our channel's notices, those about other players in it too. Done
--- at load, not only on a join: a channel joined by name is still there at
--- the next login, so no join happened and its lines went to chat.
function RealmPrices:Filter()
    if self.filtered or type(ChatFrame_AddMessageEventFilter) ~= "function" then return end
    self.filtered = pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_CHANNEL_NOTICE", RealmPrices.FilterNotice)
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_CHANNEL_NOTICE_USER", RealmPrices.FilterNotice)
end

local function InInstance()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and inside == true
end

--- The other chat channels this character is in, as { id, name } by
--- number, or nil when the client won't say.
function RealmPrices:OtherChannels()
    if type(GetChannelList) ~= "function" then return nil end
    -- Read whole inside a pcall: a value the client hands out may raise.
    local ok, others = pcall(function()
        local list, found = { GetChannelList() }, {}
        for i = 1, #list, 3 do
            local id, name = list[i], Comm.Plain(list[i + 1])
            if type(id) == "number" and id > 0 and name and not self:IsOurs(name) then
                found[#found + 1] = { id = id + 0, name = name }
            end
        end
        table.sort(found, function(a, b) return a.id < b.id end)
        return found
    end)
    return ok and others or nil
end

--- Is this one of the game's own channels (General, Trade and the like)?
--- When the client can't list them, every channel counts as one.
function RealmPrices:IsGameChannel(name)
    if type(EnumerateServerChannels) ~= "function" then return true end
    local ok, list = pcall(function() return { EnumerateServerChannels() } end)
    if not ok or type(list) ~= "table" or #list == 0 then return true end
    name = tostring(name):lower()
    for _, server in ipairs(list) do
        server = Comm.Plain(server)
        if type(server) == "string" and server ~= ""
            and name:sub(1, #server) == server:lower() then
            return true
        end
    end
    return false
end

--- Have the game's own channels had their turn? Never in a dungeon or a
--- battleground, where General is left and its number would be free.
function RealmPrices:GameChannelsReady(now)
    if InInstance() then return false end
    local others = self:OtherChannels()
    if others == nil or #others > 0 then return true end
    return (now or Uptime()) - (self.loginAt or 0) >= self.GAME_CHANNELS_WAIT
end

--- Ours sits in front of a game channel (it joined first, at a login
--- before this fix, or the game remembered it): move it behind them, one
--- place a call. With no way to move it, leave it for this session, so
--- the game's channels keep their numbers. True when it was moved.
function RealmPrices:StepBack()
    local name = self:ChannelName()
    local ours = Comm.ChannelNumber(name)
    if ours <= 0 then return false end
    local others = self:OtherChannels()
    if not others then return false end
    local behind
    for _, other in ipairs(others) do
        if other.id > ours and self:IsGameChannel(other.name) then behind = other.id break end
    end
    if not behind then return false end
    -- The one after ours, whatever it is, so the order of the rest stays.
    for _, other in ipairs(others) do
        if other.id > ours then behind = other.id break end
    end
    local swap = type(C_ChatInfo) == "table" and C_ChatInfo.SwapChatChannelsByChannelIndex
    if type(swap) == "function" and pcall(swap, ours, behind) then
        if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
            C_Timer.After(self.STEP_RECHECK, function() RealmPrices:Join() end)
        end
        return true
    end
    self.stepAside = true
    if type(LeaveChannelByName) == "function" then pcall(LeaveChannelByName, name) end
    return true
end

function RealmPrices:Join()
    if not self:IsOn() or self.stepAside then return false end
    local name = self:ChannelName()
    if Comm.ChannelNumber(name) > 0 then
        self.triedTemporary = nil
        self.waitingForGame = nil
        self:StepBack()
        return Comm.ChannelNumber(name) > 0
    end
    if InCombat() then self.joinAfterFight = true return false end
    if not self:GameChannelsReady() then self.waitingForGame = true return false end
    self.waitingForGame = nil
    self:Filter()
    -- A player left it by hand (2026-11-06) and the temporary join never
    -- took again, so a try that did not land is followed by the other way in.
    local temporary = type(JoinTemporaryChannel) == "function"
    local byName = type(JoinChannelByName) == "function"
    if temporary and (not byName or not self.triedTemporary) then
        self.triedTemporary = true
        pcall(JoinTemporaryChannel, name)
    elseif byName then
        self.triedTemporary = false
        pcall(JoinChannelByName, name)
    end
    return false
end

--- In the channel now?
function RealmPrices:InChannel()
    return Comm.ChannelNumber(self:ChannelName()) > 0
end

--- The player left our channel (by /leave or the chat menu): join it again
--- a few seconds later, while the setting is on.
function RealmPrices:OnNotice(notice, channelString, channelName)
    notice = Comm.Plain(notice)
    if type(notice) ~= "string" or not self:IsOn() then return false end
    if not (self:IsOurs(channelName) or self:IsOurs(channelString)) then
        -- A game channel just came in while ours waited for it: join soon.
        if self.waitingForGame and (notice == "YOU_JOINED" or notice == "YOU_CHANGED")
            and type(C_Timer) == "table" and type(C_Timer.After) == "function" then
            self.waitingForGame = nil
            C_Timer.After(self.STEP_RECHECK, function() RealmPrices:Join() end)
        end
        return false
    end
    if notice ~= "YOU_LEFT" then return self:OnRefused(notice) end
    if self.stepAside then return true end
    self.triedTemporary = nil
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(self.REJOIN_DELAY, function() RealmPrices:Join() end)
    else
        self:Join()
    end
    return true
end

function RealmPrices:Leave()
    self.outbox = nil
    local name = self:ChannelName()
    if Comm.ChannelNumber(name) > 0 and type(LeaveChannelByName) == "function" then
        pcall(LeaveChannelByName, name)
    end
end

--- Is this notice on our channel the server refusing what we sent?
function RealmPrices:IsRefusal(notice, now)
    if self.REFUSALS[notice] then return true end
    if self.OWN_NOTICES[notice] then return false end
    return self.lastSendAt ~= nil and (now or Uptime()) - self.lastSendAt <= self.REFUSAL_WINDOW
end

--- The server said no: drop the rest and keep quiet a while. Receiving goes on.
function RealmPrices:OnRefused(notice, now)
    now = now or Uptime()
    if not self:IsRefusal(notice, now) then return false end
    if self.quietUntil and now < self.quietUntil and self.lastRefusalAt
        and now - self.lastRefusalAt <= self.REFUSAL_WINDOW then
        return true    -- the same send refused again; already counted
    end
    self.outbox = nil
    self.lastSendAt = nil
    self.refusals = (self.refusals or 0) + 1
    self.lastRefusalAt = now
    if self.refusals >= self.MAX_REFUSALS then
        self.quietUntil = math.huge
    else
        local wait = math.min(self.MAX_BACK_OFF, self.BACK_OFF * 2 ^ (self.refusals - 1))
        self.quietUntil = now + wait
    end
    ns.Debug(("realm prices: the channel refused a message (%s), quiet for now"):format(notice))
    return true
end

--- Keeping quiet after a refusal?
function RealmPrices:Quiet(now)
    return self.quietUntil ~= nil and (now or Uptime()) < self.quietUntil
end

--- Turn it on or off: the setting, and the channel with it.
function RealmPrices:SetOn(on)
    ns.Config:Set("realmPrices", on == true)
    if on then self:Join() else self:Leave() end
end

--------------------------------------------------------------------------------
-- Sending
--------------------------------------------------------------------------------
-- Y<scan time>: "I am about to share a scan from then".
-- Z<scan time>:<id>,<market>[,<lowest>];...  as guild prices' P messages.

--- When this realm's prices were last shared: { at, scanAt }, or nil.
function RealmPrices:LastSent()
    local sent = ns.db and ns.db.realmPricesSent
    local mine = type(sent) == "table" and sent[ns.Config:GetRealmKey()]
    return type(mine) == "table" and mine or nil
end

--- How many others shared a scan from about `scanAt`.
function RealmPrices:Covering(scanAt)
    local count = 0
    for _, at in pairs(self.heard or {}) do
        if at >= scanAt - self.HEARD_COVERS then count = count + 1 end
    end
    return count
end

--- Why the last scan is not being shared now, or nil when it should be.
function RealmPrices:WhyNotShare(now)
    now = now or time()
    if not self:IsOn() then return "off" end
    if self.outbox and #self.outbox > 0 then return "still sending" end
    if self:Quiet() then return "channel said no" end

    local scanAt = ns.Prices:GetLastScan()
    if not scanAt or now - scanAt > self.SCAN_FRESH then return "no recent scan" end

    local mine = self:LastSent()
    if mine and mine.scanAt and mine.scanAt >= scanAt then return "already shared" end
    if mine and mine.at and now - mine.at < self.SHARE_EVERY then return "shared within the hour" end
    if self:Covering(scanAt) >= self.COVERED_BY then return "others shared one" end
    if Comm.ChannelNumber(self:ChannelName()) <= 0 then return "not in the channel" end
    return nil, scanAt
end

function RealmPrices:Share(now)
    now = now or time()
    local why, scanAt = self:WhyNotShare(now)
    if why then return false, why end

    -- The guild's batching, with this file's limits.
    return self:SendShare(now, scanAt, ns.GuildPrices.Batches(self, scanAt))
end

--- Share, with the messages made over a few frames (GuildPrices'
--- BatchesSoon). What the once a minute look calls. True when a share was
--- started (or its messages lined up).
function RealmPrices:ShareSoon(now)
    if self.building then return false, "still building" end
    local why, scanAt = self:WhyNotShare(now or time())
    if why then return false, why end

    self.building = ns.GuildPrices.BatchesSoon(self, scanAt, function(batches, head, count)
        RealmPrices.building = nil
        -- Turned off, or the channel said no, in the frames between.
        local sentAt = now or time()
        if RealmPrices:WhyNotShare(sentAt) then return end
        RealmPrices:SendShare(sentAt, scanAt, batches, head, count)
    end)
    return true
end

function RealmPrices:SendShare(now, scanAt, batches, head, count)
    if #batches == 0 then return false, "nothing priced" end

    ns.db.realmPricesSent = type(ns.db.realmPricesSent) == "table" and ns.db.realmPricesSent or {}
    ns.db.realmPricesSent[ns.Config:GetRealmKey()] = { at = now, scanAt = scanAt }

    local outbox = { { kind = "Y", text = Comm.ToBase36(scanAt) } }
    for _, body in ipairs(batches) do
        outbox[#outbox + 1] = { kind = "Z", text = head:sub(2) .. body }
    end
    self.outbox = outbox
    ns.Debug(("realm prices: sharing %d price(s) in %d message(s)"):format(count, #batches))
    return true, count
end

--- One message to the channel, when the last has gone and no fight is on.
function RealmPrices:Drip()
    local outbox = self.outbox
    if not outbox or #outbox == 0 then self.outbox = nil return end
    if not self:IsOn() or self:Quiet() then self.outbox = nil return end
    if InCombat() or Comm:Pending() > 0 then return end
    local id = Comm.ChannelNumber(self:ChannelName())
    if id <= 0 then self:Join() return end
    local message = table.remove(outbox, 1)
    self.lastSendAt = Uptime()
    Comm:Send(message.kind, message.text, "CHANNEL", tostring(id))
end

--------------------------------------------------------------------------------
-- Receiving
--------------------------------------------------------------------------------

local function FromUs(channel, channelName, target)
    return channel == "CHANNEL" and (RealmPrices:IsOurs(channelName) or RealmPrices:IsOurs(target))
end

function RealmPrices:OnAnnounce(sender, body, channel, channelName, target)
    if not FromUs(channel, channelName, target) or Comm.IsMe(sender) or not self:IsOn() then return end
    local who = self.SenderKey(sender)
    local at = Comm.FromBase36(body)
    if not who or not at or at > time() + HOUR then return end
    self.heard = self.heard or {}
    if not self.heard[who] or at > self.heard[who] then self.heard[who] = at end
end

--- Whether a stranger's price is too far from the one you know: your own
--- scan, even an old one, else your guild's. Under 5% of it (LOW) or over
--- 10 times it (FAR) is refused. Nothing known, nothing refused.
function RealmPrices.TooFar(itemID, value)
    local own = (ns.Prices.GetHomeTable and ns.Prices:GetHomeTable() or ns.Prices:GetTable())[itemID]
    local known = type(own) == "table" and type(own.market) == "number" and own.market > 0 and own.market or nil
    if not known and ns.GuildPrices and ns.GuildPrices.GetValue then
        local ok, guild = pcall(ns.GuildPrices.GetValue, ns.GuildPrices, itemID)
        if ok and type(guild) == "number" and guild > 0 then known = guild end
    end
    if not known then return false end
    return value > known * RealmPrices.FAR or value * RealmPrices.LOW < known
end
local TooFar = RealmPrices.TooFar

function RealmPrices:OnPrices(sender, body, channel, channelName, target)
    if not FromUs(channel, channelName, target) or Comm.IsMe(sender) or not self:IsOn() then return end
    local who = self.SenderKey(sender)
    if not who then return end

    local atText, list = body:match("^(%w+):(.*)$")
    local at = Comm.FromBase36(atText)
    local now = time()
    if not at or at > now + HOUR or now - at > self.USE_FOR then return end

    self.counts = self.counts or {}
    local tally = self.counts[who]
    if not tally or now - tally.from > HOUR then
        tally = { from = now, items = 0 }
        self.counts[who] = tally
    end

    local taken, moved = 0, false
    local items = {}
    for idText, marketText, lowestText in list:gmatch("(%w+),(%w+),?(%w*);") do
        if tally.items >= self.MAX_PER_SENDER_HOUR then break end
        tally.items = tally.items + 1

        local itemID, market = Comm.FromBase36(idText), Comm.FromBase36(marketText)
        local lowest = lowestText ~= "" and Comm.FromBase36(lowestText) or market
        if itemID and itemID > 0 and itemID <= self.MAX_ITEM_ID and itemID == math.floor(itemID)
            and ns.Prices.IsCredible(market) and ns.Prices.IsCredible(lowest)
            and not TooFar(itemID, market) then
            -- Counted as a change only when it moves a price a list
            -- reads (Prices:SharedMoved).
            local prices = ns.Prices
            if prices.SharedAnswer and prices.SharedMoved then
                local a, b, c = prices:SharedAnswer(itemID)
                self:Store(itemID, who, at, market, lowest)
                prices:SharedMoved(itemID, a, b, c)
            else
                self:Store(itemID, who, at, market, lowest)
                moved = true
            end
            items[itemID] = true
            taken = taken + 1
        end
    end
    if moved then ns.Prices.changes = (ns.Prices.changes or 0) + 1 end
    if taken > 0 then self:NoteHeard(who, items, now) end
end

--------------------------------------------------------------------------------
-- Chat Notice: one line for many players, off unless ticked
--------------------------------------------------------------------------------

function RealmPrices:NoticeOn()
    return ns.Config and ns.Config:Get("sharedChatNotice") == true
end

--- Prices from a player on the realm were taken. Players are counted by
--- the same hash the save keeps, never named.
function RealmPrices:NoteHeard(who, items, now)
    if not self:NoticeOn() then return end
    now = now or time()
    local batch = self.heard
    if not batch then
        batch = { items = {}, count = 0, players = {}, playerCount = 0 }
        self.heard = batch
    end
    for itemID in pairs(items) do
        if not batch.items[itemID] then
            batch.items[itemID] = true
            batch.count = batch.count + 1
        end
    end
    if not batch.players[who] then
        batch.players[who] = true
        batch.playerCount = batch.playerCount + 1
    end
    batch.last = now
    if batch.waiting then return end
    batch.waiting = true
    local function Check()
        local t = time()
        local wait = math.max(self.NOTICE_QUIET - (t - (batch.last or 0)),
            (self.lastNotice or -math.huge) + self.NOTICE_EVERY - t)
        if wait > 0 then
            C_Timer.After(wait, Check)
            return
        end
        self:SayHeard(t)
    end
    if C_Timer and C_Timer.After then C_Timer.After(self.NOTICE_QUIET, Check) end
end

--- Say what came in from the realm in one line and forget it.
function RealmPrices:SayHeard(now)
    local batch = self.heard
    if not batch then return end
    self.heard = nil
    if batch.count > 0 and self:NoticeOn() then
        self.lastNotice = now or time()
        if batch.playerCount == 1 then
            ns.Print(L.Format(L["Got prices for %d items from 1 player on your realm."], batch.count))
        else
            ns.Print(L.Format(L["Got prices for %d items from %d players on your realm."], batch.count, batch.playerCount))
        end
    end
end

--------------------------------------------------------------------------------
-- Status and lifecycle
--------------------------------------------------------------------------------

function RealmPrices:Describe()
    if not self:IsOn() then return L["Realm prices are off."] end
    local away = not self:InChannel()
        and L["You're not in the price channel right now. Tradeskills tries again every minute."] or nil
    local count = self:Count()
    if count == 0 then
        return away or L["Listening for prices from your realm. They fill in prices you don't have yet."]
    end
    local shown = ns.Util and ns.Util.Comma and ns.Util.Comma(count) or tostring(count)
    local players = self:Players()
    local line
    if count == 1 and players == 1 then
        line = L.Format("%s realm price kept, from %d player.", shown, players)
    elseif count == 1 then
        line = L.Format("%s realm price kept, from %d players.", shown, players)
    elseif players == 1 then
        line = L.Format("%s realm prices kept, from %d player.", shown, players)
    else
        line = L.Format("%s realm prices kept, from %d players.", shown, players)
    end
    local parts = { line }
    local mine = self:LastSent()
    if mine and mine.at and ns.Util and ns.Util.FormatAgeAgo then
        parts[#parts + 1] = L.Format("You last shared %s.", ns.Util.FormatAgeAgo(time() - mine.at))
    end
    if away then parts[#parts + 1] = away end
    return table.concat(parts, "  ")
end

function RealmPrices:OnEnable()
    self.loginAt = Uptime()
    self:Prune()
    self:Filter()
    Comm:On("Y", function(...) RealmPrices:OnAnnounce(...) end)
    Comm:On("Z", function(...) RealmPrices:OnPrices(...) end)

    ns.RegisterEvent(self, "CHAT_MSG_CHANNEL_NOTICE", function(_, _, notice, _, _, channelString, _, _, _, _, channelName)
        RealmPrices:OnNotice(notice, channelString, channelName)
    end)
    ns.RegisterEvent(self, "CHAT_MSG_CHANNEL_NOTICE_USER", function(_, _, notice, _, _, channelString, _, _, _, _, channelName)
        RealmPrices:OnNotice(notice, channelString, channelName)
    end)
    ns.RegisterEvent(self, "PLAYER_REGEN_ENABLED", function()
        if RealmPrices.joinAfterFight then
            RealmPrices.joinAfterFight = nil
            RealmPrices:Join()
        end
    end)
    if type(C_Timer) == "table" then
        C_Timer.After(self.JOIN_DELAY, function() RealmPrices:Join() end)
        -- Looked at once a minute; Share decides whether anything goes.
        self.ticker = C_Timer.NewTicker(60, function()
            if RealmPrices:IsOn() then
                RealmPrices:Join()
                RealmPrices:ShareSoon()
            end
        end)
        self.dripper = C_Timer.NewTicker(self.SEND_GAP, function() RealmPrices:Drip() end)
    end
end
