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

local rig = dofile(lfs_cwd .. "/tools/rig_sharing.lua")
local NewClient, Scan = rig.NewClient, rig.Scan
Suite.Keep({ "GetChannelList", "EnumerateServerChannels", "IsInInstance" })

local check = Suite.Same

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
local clients = { ana, bob }
for _, client in ipairs(clients) do
    rig.current = client
    client.ns.RealmPrices:Join()
    Scan(client, prices, rig.clock - 60)
end

-- Bob shares the old way, all at once: what Ana's must come to.
rig.current = bob
check("shared at once", (bob.ns.RealmPrices:Share()), true)
local wanted = bob.ns.RealmPrices.outbox

rig.current = ana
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
rig.current = carl
carl.ns.Util.NewWorker = FakeWorker
carl.ns.RealmPrices:Join()
Scan(carl, prices, rig.clock - 60)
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
rig.current = dora
dora.ns.RealmPrices:Join()
Scan(dora, prices, rig.clock - 60)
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
    rig.current = client
    client.settings.guildPrices = true
    client.settings.realmPrices = false
    Scan(client, prices, rig.clock - 60)
end

rig.current = finn
check("shared with the guild at once", (finn.ns.GuildPrices:Share()), true)
local guildWanted = Queued(finn)

rig.current = eve
eve.ns.Util.NewWorker = FakeWorker
jobs = {}
check("the look starts a guild share", (eve.ns.GuildPrices:ShareSoon()), true)
check("nothing is queued in that frame", eve.ns.Comm:Pending(), 0)
Finish(jobs[1])
check("then the same messages, byte for byte", Queued(eve) == guildWanted and guildWanted ~= "", true)
check("written down as sent", eve.ns.GuildPrices:LastSent() ~= nil, true)
check("the next look sends nothing more", select(2, eve.ns.GuildPrices:ShareSoon()), "already shared")
