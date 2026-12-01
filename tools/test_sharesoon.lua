-- A scan is put into its share messages over frames (2026-12-01).
--
-- Sharing a scan with the guild or the realm made every message in one
-- frame: 13.7 ms for 7,500 priced items in the test runner, a dropped
-- frame each time. The once a minute look now makes them a few items a
-- frame (ShareSoon), and sends the very same messages.
--
-- What must hold:
--   1. Nothing goes out in the frame the share starts.
--   2. Once every item is in, the messages are the ones Share makes, byte
--      for byte, and the share is written down once.
--   3. A second look while one is being made starts nothing.
--   4. Turned off in the frames between, nothing is sent.
--   5. With no worker to be had, it is shared at once, as before.

local saved = {}
for _, name in ipairs({ "time", "GetTime", "UnitName", "C_ChatInfo", "C_Timer", "InCombatLockdown",
                        "IsInGuild", "SendAddonMessage", "ERR_CHAT_PLAYER_NOT_FOUND_S", "GetChannelName",
                        "JoinTemporaryChannel", "JoinChannelByName", "LeaveChannelByName",
                        "ChatFrame_AddMessageEventFilter", "UnitFactionGroup", "GetChannelList",
                        "EnumerateServerChannels", "IsInInstance" }) do
    saved[name] = _G[name]
end

local passed, failed = 0, 0
local function check(label, got, want)
    if got == want then
        passed = passed + 1
        print(("  ok    %-60s %s"):format(label, tostring(got)))
    else
        failed = failed + 1
        print(("  FAIL  %-60s got %s, want %s"):format(label, tostring(got), tostring(want)))
    end
end

local clock, uptime = 1790000000, 1000
time = function() return clock end
GetTime = function() return uptime end
C_Timer = {
    NewTicker = function() return { Cancel = function() end } end,
    After = function() end,
}
local fighting = false
InCombatLockdown = function() return fighting end
IsInGuild = function() return true end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
SendAddonMessage = nil
UnitFactionGroup = function() return "Alliance" end

--------------------------------------------------------------------------------
-- Clients and the channel
--------------------------------------------------------------------------------

local network = {}       -- messages on their way: { from, text, channel, target }
local current            -- the client whose code is running
local filters = 0

C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, text, channel, target)
        assert(#text <= 255, "a message over 255 bytes went out")
        network[#network + 1] = { from = current.name, text = text, channel = channel, target = target }
        return 0
    end,
}
UnitName = function() return current.name end
GetChannelName = function(name)
    local id = current.channels[tostring(name):lower()]
    if id then return id, name end
    return 0, nil
end
JoinTemporaryChannel = function(name) current.channels[name:lower()] = 4 end
JoinChannelByName = JoinTemporaryChannel
LeaveChannelByName = function(name) current.channels[name:lower()] = nil end
ChatFrame_AddMessageEventFilter = function() filters = filters + 1 end

local function NewClient(name, realmKey)
    local ns = {}
    ns.VERSION = "1.0"
    ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
    ns.Util = {
        Comma = function(n) return tostring(n) end,
        FormatAgeAgo = function() return "just now" end,
    }
    ns.NewModule = function(module) local m = {}; ns[module] = m; return m end
    ns.RegisterCommand = function() end
    ns.RegisterEvent = function() end
    ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = function() end, function() end, function() end, function() end

    local settings = { linkNames = "", guildPrices = false }
    local priceTable = {}
    ns.db = { characters = {}, postedAuctions = {}, priceHistory = {} }
    ns.Config = {
        Get = function(_, key) return settings[key] end,
        Set = function(_, key, value) settings[key] = value end,
        GetRealmKey = function() return realmKey end,
        GetCharacterKey = function() return "Player-1-" .. name end,
        GetPriceTable = function() return priceTable end,
        ReadSurname = function() return nil end,
    }
    ns.Recipes = { ForgetCharacter = function() return true end }

    local client = { name = name, ns = ns, settings = settings, channels = {} }
    current = client
    for _, file in ipairs({ "Core/Serialize.lua", "Core/Comm.lua", "Data/Prices.lua",
                            "Data/PriceHistory.lua", "Logic/AccountLink.lua", "Logic/GuildPrices.lua",
                            "Logic/RealmPrices.lua" }) do
        assert(loadfile(lfs_cwd .. "/" .. file))("Blackthornes_TS", ns)
    end

    ns.Comm:OnEnable()
    ns.AccountLink:OnEnable()
    ns.GuildPrices:OnEnable()
    ns.RealmPrices:OnEnable()
    return client
end

local clients = {}
local sentToChannel = 0

--- Drip, send and deliver until everything has gone. A channel message
--- reaches everyone in the channel, the sender too, as the probe saw.
local function Run(rounds)
    for _ = 1, rounds or 600 do
        uptime = uptime + 3
        local busy = false
        for _, client in ipairs(clients) do
            current = client
            client.ns.RealmPrices:Drip()
            client.ns.Comm:Pump()
            if client.ns.Comm:Pending() > 0 or (client.ns.RealmPrices.outbox and #client.ns.RealmPrices.outbox > 0) then
                busy = true
            end
        end
        local batch = network
        network = {}
        for _, message in ipairs(batch) do
            if message.channel == "CHANNEL" then sentToChannel = sentToChannel + 1 end
            for _, client in ipairs(clients) do
                local shown
                for channelName, id in pairs(client.channels) do
                    if message.channel == "CHANNEL" and tostring(id) == message.target then shown = channelName end
                end
                if shown then
                    current = client
                    client.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", message.text, "CHANNEL",
                        message.from .. "-Realm", "4. " .. shown, 0, 4, shown)
                end
            end
        end
        if not busy and #batch == 0 then return end
    end
end

local function Scan(client, prices, at)
    current = client
    local table = client.ns.Prices:GetTable()
    for itemID, price in pairs(prices) do
        table[itemID] = { market = price, min = price - 10, rivalMin = price - 10, seen = at, scans = 1, history = {} }
    end
    client.ns.db.lastFullScanByRealm = { ["Forever-Alliance"] = at }
end

--------------------------------------------------------------------------------

-- A worker stepped by hand, `PER_FRAME` items a frame.
local PER_FRAME = 40
local jobs = {}
local function FakeWorker(opts)
    local worker = { opts = opts, at = 0 }
    function worker:Start(list) self.items, self.at, self.running = list, 0, true; jobs[#jobs + 1] = self end
    function worker:Cancel() self.running = false end
    function worker:Frame()
        for _ = 1, PER_FRAME do
            if not self.running or self.at >= #self.items then break end
            self.at = self.at + 1
            self.opts.onItem(self.items[self.at], self.at, self)
        end
        if self.running and self.at >= #self.items then
            self.running = false
            if self.opts.onDone then self.opts.onDone(self) end
        end
    end
    return worker
end

local function Finish(job)
    local frames = 0
    while job.running and frames < 1000 do job:Frame(); frames = frames + 1 end
    return frames
end

local prices = {}
for i = 1, 600 do prices[i * 3] = 1000 + i end

--------------------------------------------------------------------------------
print("\nto the realm")
--------------------------------------------------------------------------------

local ana = NewClient("Ana", "Forever-Alliance")
local bob = NewClient("Bob", "Forever-Alliance")
clients = { ana, bob }
for _, client in ipairs(clients) do
    current = client
    client.ns.RealmPrices:Join()
    Scan(client, prices, clock - 60)
end

-- Bob shares the old way, all at once: what Ana's must come to.
current = bob
check("shared at once", (bob.ns.RealmPrices:Share()), true)
local wanted = bob.ns.RealmPrices.outbox

current = ana
ana.ns.Util.NewWorker = FakeWorker
local Realm = ana.ns.RealmPrices
check("the look starts a share", (Realm:ShareSoon()), true)
check("with a job of every item", #jobs == 1 and #jobs[1].items, 600)
check("nothing is lined up in that frame", Realm.outbox, nil)
check("nor written down as sent", Realm:LastSent(), nil)
jobs[1]:Frame()
check("nor a frame in", Realm.outbox, nil)
check("a second look starts nothing", select(2, Realm:ShareSoon()), "still building")
check("and no second job", #jobs, 1)
check("it takes several frames", Finish(jobs[1]) >= 10, true)

local same = type(Realm.outbox) == "table" and #Realm.outbox == #wanted
if same then
    for index, message in ipairs(wanted) do
        local got = Realm.outbox[index]
        if got.kind ~= message.kind or got.text ~= message.text then same = false end
    end
end
check("then the same messages, byte for byte", same, true)
check("more than one of them", #wanted > 5, true)
check("written down as sent", Realm:LastSent() ~= nil, true)
check("the next look says so", select(2, Realm:ShareSoon()), "still sending")

-- Turned off while the messages are being made.
local carl = NewClient("Carl", "Forever-Alliance")
current = carl
carl.ns.Util.NewWorker = FakeWorker
carl.ns.RealmPrices:Join()
Scan(carl, prices, clock - 60)
jobs = {}
check("another share starts", (carl.ns.RealmPrices:ShareSoon()), true)
jobs[1]:Frame()
carl.settings.realmPrices = false
Finish(jobs[1])
check("turned off in between: nothing lined up", carl.ns.RealmPrices.outbox, nil)
carl.settings.realmPrices = nil
check("and nothing written down", carl.ns.RealmPrices:LastSent(), nil)

-- No worker: at once.
local dora = NewClient("Dora", "Forever-Alliance")
current = dora
dora.ns.RealmPrices:Join()
Scan(dora, prices, clock - 60)
check("with no worker it is shared at once", (dora.ns.RealmPrices:ShareSoon()), true)
check("the same number of messages", dora.ns.RealmPrices.outbox and #dora.ns.RealmPrices.outbox, #wanted)

--------------------------------------------------------------------------------
print("\nto the guild")
--------------------------------------------------------------------------------

local function Queued(client)
    local texts = {}
    for _, message in ipairs(client.ns.Comm.queue) do texts[#texts + 1] = message.text end
    return table.concat(texts, "\n")
end

local eve = NewClient("Eve", "Forever-Alliance")
local finn = NewClient("Finn", "Forever-Alliance")
for _, client in ipairs({ eve, finn }) do
    current = client
    client.settings.guildPrices = true
    client.settings.realmPrices = false
    Scan(client, prices, clock - 60)
end

current = finn
check("shared with the guild at once", (finn.ns.GuildPrices:Share()), true)
local guildWanted = Queued(finn)

current = eve
eve.ns.Util.NewWorker = FakeWorker
jobs = {}
check("the look starts a guild share", (eve.ns.GuildPrices:ShareSoon()), true)
check("nothing is queued in that frame", eve.ns.Comm:Pending(), 0)
Finish(jobs[1])
check("then the same messages, byte for byte", Queued(eve) == guildWanted and guildWanted ~= "", true)
check("written down as sent", eve.ns.GuildPrices:LastSent() ~= nil, true)
check("the next look sends nothing more", select(2, eve.ns.GuildPrices:ShareSoon()), "already shared")

for name, value in pairs(saved) do _G[name] = value end

print(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then error(("%d share check(s) failed"):format(failed)) end
