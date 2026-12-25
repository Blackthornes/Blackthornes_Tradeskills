-- Shared prices that change nothing redo nothing (2026-12-01).
--
-- Guild, realm and second-account prices come in a message at a time, all
-- day. Each message counted as "prices changed" (Prices.changes), so at the
-- auction house the Sell list was built again, up to once a second, for
-- prices that moved nothing the player sees: your own fresh scan outranks
-- them. Reports of heavy CPU use led here.
--
-- What must hold:
--   1. A shared price for an item you scanned yourself, fresh, counts no
--      change.
--   2. A shared price that fills a gap counts one, and says which item
--      (Prices:TouchedSince), so a list can redo that row alone.
--   3. The same price heard again counts nothing.
--   4. The guild's prices follow the same rule. The other account's are
--      counted the same way (tools/test_linkprices.lua acts those out).
--   5. The price every list reads is the same as before the change.

local rig = dofile(lfs_cwd .. "/tools/rig_sharing.lua")
local NewClient, Scan = rig.NewClient, rig.Scan
Suite.Keep({ "GetChannelList", "EnumerateServerChannels", "IsInInstance" })

local check = Suite.Same

local clients = {}
local sentToChannel = 0

--- Drip, send and deliver until everything has gone. A channel message
--- reaches everyone in the channel, the sender too, as the probe saw.
local function Run(rounds)
    for _ = 1, rounds or 600 do
        rig.uptime = rig.uptime + 3
        local busy = false
        for _, client in ipairs(clients) do
            rig.current = client
            client.ns.RealmPrices:Drip()
            client.ns.Comm:Pump()
            if client.ns.Comm:Pending() > 0 or (client.ns.RealmPrices.outbox and #client.ns.RealmPrices.outbox > 0) then
                busy = true
            end
        end
        local batch = rig.network
        rig.network = {}
        for _, message in ipairs(batch) do
            if message.channel == "CHANNEL" then sentToChannel = sentToChannel + 1 end
            for _, client in ipairs(clients) do
                local shown
                for channelName, id in pairs(client.channels) do
                    if message.channel == "CHANNEL" and tostring(id) == message.target then shown = channelName end
                end
                if shown then
                    rig.current = client
                    client.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", message.text, "CHANNEL",
                        message.from .. "-Realm", "4. " .. shown, 0, 4, shown)
                end
            end
        end
        if not busy and #batch == 0 then return end
    end
end

--------------------------------------------------------------------------------

local ana = NewClient("Ana", "Forever-Alliance")
local bob = NewClient("Bob", "Forever-Alliance")
clients = { ana, bob }
for _, client in ipairs(clients) do
    rig.current = client
    client.ns.RealmPrices:Join()
end

local LINEN, SILK, WOOL = 2589, 4306, 2592

--------------------------------------------------------------------------------
print("\nthe realm's prices")
--------------------------------------------------------------------------------

-- Ana scanned a minute ago. Bob scanned Linen himself just now, and has
-- never seen Silk.
Scan(ana, { [LINEN] = 1200, [SILK] = 5000 }, rig.clock - 60)
Scan(bob, { [LINEN] = 1000 }, rig.clock - 30)

local function Changes() return bob.ns.Prices.changes or 0 end

rig.current = bob
local before = Changes()
check("Bob's own Linen price", bob.ns.Prices:GetValue(LINEN), 1000)
check("Bob has no Silk price", bob.ns.Prices:GetValue(SILK), nil)

rig.current = ana
check("Ana shares her scan", (ana.ns.RealmPrices:Share()), true)
Run()

rig.current = bob
check("Bob took both prices", bob.ns.RealmPrices:Count(), 2)
check("Linen still reads Bob's own price", bob.ns.Prices:GetValue(LINEN), 1000)
check("Silk reads the realm's", bob.ns.Prices:GetValue(SILK), 5000)
check("one change counted, for Silk alone", Changes() - before, 1)
local touched = bob.ns.Prices:TouchedSince(before)
check("the change names Silk", touched and touched[SILK], true)
check("and not Linen", touched and touched[LINEN], nil)

-- The same prices again, from the same scan: nothing new to show.
before = Changes()
local head = "Z" .. bob.ns.Comm.ToBase36(rig.clock - 60) .. ":"
local body = bob.ns.Comm.ToBase36(LINEN) .. "," .. bob.ns.Comm.ToBase36(1200) .. "," .. bob.ns.Comm.ToBase36(1190) .. ";"
    .. bob.ns.Comm.ToBase36(SILK) .. "," .. bob.ns.Comm.ToBase36(5000) .. "," .. bob.ns.Comm.ToBase36(4990) .. ";"
local channel = next(bob.channels)
for _ = 1, 5 do
    bob.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", head .. body, "CHANNEL", "Ana-Realm",
        "4. " .. channel, 0, 4, channel)
end
check("heard five more times: no change counted", Changes() - before, 0)

-- A stream of prices for items Bob scanned himself: none counts.
local own, text = {}, {}
for itemID = 30001, 30020 do
    own[itemID] = 700
    text[#text + 1] = bob.ns.Comm.ToBase36(itemID) .. "," .. bob.ns.Comm.ToBase36(900) .. ";"
end
Scan(bob, own, rig.clock - 30)
before = Changes()
bob.ns.Comm:CHAT_MSG_ADDON("CHAT_MSG_ADDON", "BTSshare", head .. table.concat(text), "CHANNEL", "Ana-Realm",
    "4. " .. channel, 0, 4, channel)
check("the twenty prices were kept", bob.ns.RealmPrices:Count(), 22)
check("twenty prices for items scanned here: no change counted", Changes() - before, 0)
check("and Bob's own price stands", bob.ns.Prices:GetValue(30001), 700)

--------------------------------------------------------------------------------
print("\nthe guild's prices")
--------------------------------------------------------------------------------

bob.settings.guildPrices = true
before = Changes()
local guildHead = bob.ns.Comm.ToBase36(rig.clock - 60) .. ":"
bob.ns.GuildPrices:OnPrices("Ana-Realm", guildHead
    .. bob.ns.Comm.ToBase36(LINEN) .. "," .. bob.ns.Comm.ToBase36(1100) .. ";", "GUILD")
check("a guild price older than Bob's own scan: no change counted", Changes() - before, 0)
check("Linen still reads Bob's own price", bob.ns.Prices:GetValue(LINEN), 1000)

bob.ns.GuildPrices:OnPrices("Ana-Realm", guildHead
    .. bob.ns.Comm.ToBase36(WOOL) .. "," .. bob.ns.Comm.ToBase36(3000) .. ";", "GUILD")
check("a guild price that fills a gap", bob.ns.Prices:GetValue(WOOL), 3000)
check("counts one change", Changes() - before, 1)
touched = bob.ns.Prices:TouchedSince(before)
check("which names Wool", touched and touched[WOOL], true)
