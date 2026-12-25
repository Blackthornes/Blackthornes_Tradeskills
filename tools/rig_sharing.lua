-- Players on one realm who share prices with each other.

local rig = {}
Suite.Keep({ "time", "GetTime", "UnitName", "C_ChatInfo", "C_Timer", "InCombatLockdown",
    "IsInGuild", "SendAddonMessage", "ERR_CHAT_PLAYER_NOT_FOUND_S", "GetChannelName",
    "JoinTemporaryChannel", "JoinChannelByName", "LeaveChannelByName",
    "ChatFrame_AddMessageEventFilter", "UnitFactionGroup" })

rig.clock, rig.uptime = 1790000000, 1000
time = function() return rig.clock end
GetTime = function() return rig.uptime end
C_Timer = {
    NewTicker = function() return { Cancel = function() end } end,
    After = function() end,
}
rig.fighting = false
InCombatLockdown = function() return rig.fighting end
IsInGuild = function() return true end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
SendAddonMessage = nil
UnitFactionGroup = function() return "Alliance" end

--------------------------------------------------------------------------------
-- Clients and the channel
--------------------------------------------------------------------------------

-- `rig.current` is the client whose code is running; `rig.network` holds the
-- messages on their way: { from, text, channel, target }.
rig.network = {}
rig.filters = 0

C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, text, channel, target)
        assert(#text <= 255, "a message over 255 bytes went out")
        rig.network[#rig.network + 1] = { from = rig.current.name, text = text, channel = channel, target = target }
        return 0
    end,
}
UnitName = function() return rig.current.name end
GetChannelName = function(name)
    local id = rig.current.channels[tostring(name):lower()]
    if id then return id, name end
    return 0, nil
end
JoinTemporaryChannel = function(name) rig.current.channels[name:lower()] = 4 end
JoinChannelByName = JoinTemporaryChannel
LeaveChannelByName = function(name) rig.current.channels[name:lower()] = nil end
ChatFrame_AddMessageEventFilter = function() rig.filters = rig.filters + 1 end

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
    rig.current = client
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

local function Scan(client, prices, at)
    rig.current = client
    local table = client.ns.Prices:GetTable()
    for itemID, price in pairs(prices) do
        table[itemID] = { market = price, min = price - 10, rivalMin = price - 10, seen = at, scans = 1, history = {} }
    end
    client.ns.db.lastFullScanByRealm = { ["Forever-Alliance"] = at }
end

rig.NewClient, rig.Scan = NewClient, Scan
return rig
