-- A scan whose saving is stepped by hand.

local rig = {}
local function noop() end

local function Blank()
    return setmetatable({}, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return noop end
    end })
end

CreateFrame = function() return Blank() end
GetTime = function() return 1000 end
time = function() return 100000 end
C_Timer = {
    After = noop,
    NewTimer = function() return { Cancel = noop } end,
    NewTicker = function() return { Cancel = noop } end,
}

local ns = {}
ns.COLORS = setmetatable({}, { __index = function() return "ffffffff" end })
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = noop
ns.RegisterEvent = function() return true end
ns.Print, ns.PrintRaw, ns.Debug, ns.Warn = noop, noop, noop, noop

-- Prices are kept per realm and faction.
rig.realm = "TestRealm-Alliance"
local priceTables = {}
ns.db = { commodity = {} }
ns.Config = {
    Get = function() return nil end,
    GetRealmKey = function() return rig.realm end,
    GetPriceTable = function()
        priceTables[rig.realm] = priceTables[rig.realm] or {}
        return priceTables[rig.realm]
    end,
}

assert(loadfile(lfs_cwd .. "/Core/Util.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Prices.lua"))("Blackthornes_TS", ns)
assert(loadfile(lfs_cwd .. "/Data/Scanner.lua"))("Blackthornes_TS", ns)

local Prices, Scanner = ns.Prices, ns.Scanner

-- A worker that runs only when stepped, as the frame worker does.
rig.workers = {}
ns.Util.NewWorker = function(opts)
    local worker = { index = 0, running = false }
    function worker:Start(items)
        self.items, self.index, self.running = items, 0, true
        rig.workers[#rig.workers + 1] = self
        return self
    end
    function worker:IsRunning() return self.running end
    function worker:GetProgress() return #self.items == 0 and 1 or self.index / #self.items end
    function worker:Step(count)
        while self.running and count > 0 and self.index < #self.items do
            self.index = self.index + 1
            opts.onItem(self.items[self.index], self.index, self)
            count = count - 1
        end
        if self.running and self.index >= #self.items then
            self.running = false
            if opts.onDone then opts.onDone(self) end
        end
    end
    function worker:Cancel()
        if not self.running then return end
        self.running = false
        if opts.onCancel then opts.onCancel(self) end
    end
    return worker
end

rig.finished = {}
ns.UI = { OnScanComplete = function(_, result) rig.finished[#rig.finished + 1] = result or false end }
ns.Posting = { NoteScanned = function(_, items, whole) rig.noted = { items = items, whole = whole } end }

local function Count(table_)
    local n = 0
    for _ in pairs(table_) do n = n + 1 end
    return n
end

rig.ns, rig.priceTables, rig.Prices, rig.Scanner = ns, priceTables, Prices, Scanner
rig.Count = Count
return rig
