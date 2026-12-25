-- Crafted Only on the Sell tab at the auction house.
--
-- A player asked (2026-11-08) to sell only crafted items. A tick box beside
-- Overcutting keeps only the lines a recipe makes (isCrafted), and List Next
-- and List All read the same shown lines. Off by default, kept in settings.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Print, ns.Debug, ns.Warn = function() end, function() end, function() end

ns.Util = { GetItemQualityColor = function() end, FormatMoney = function(c) return tostring(c) end }
assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)
local PostPanel = ns.PostPanel

local check = Suite.Check

local lines = {
    { itemID = 1, isCrafted = true },
    { itemID = 2, isCrafted = false },
    { itemID = 3 },
    { itemID = 4, isCrafted = true },
}
local kept = PostPanel.CraftedLines(lines)
check("only crafted rows are kept", #kept == 2 and kept[1].itemID == 1 and kept[2].itemID == 4)
check("the list handed in is untouched", #lines == 4)
check("an empty list stays empty", #PostPanel.CraftedLines({}) == 0)
check("no list gives an empty one", #PostPanel.CraftedLines(nil) == 0)

local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end }
check("off until ticked", PostPanel:CraftedOnly() == false)
settings.postCraftedOnly = true
check("on once ticked", PostPanel:CraftedOnly() == true)

-- What Sell shows, and so what List Next and List All work through.
local function Postable()
    return {
        { itemID = 1, isCrafted = true, atALoss = true },
        { itemID = 2, isCrafted = false },
        { itemID = 3, isCrafted = true },
    }, 5
end
ns.Posting = { GetPostable = Postable }
local shown, _, toVendor = PostPanel:ShownLines()
check("ticked, Sell shows only crafted items", #shown == 2 and shown[1].itemID == 1 and shown[2].itemID == 3)
check("the vendor count is kept", toVendor == 5)
settings.postHideLosses = true
shown = PostPanel:ShownLines()
check("with Hide losses too, both apply", #shown == 1 and shown[1].itemID == 3)
settings.postHideLosses, settings.postCraftedOnly = false, false
shown = PostPanel:ShownLines()
check("unticked, every item shows", #shown == 3)

local config = assert(io.open(lfs_cwd .. "/Core/Config.lua")):read("*a")
check("the setting has a default of off", config:find("postCraftedOnly = false", 1, true) ~= nil)
