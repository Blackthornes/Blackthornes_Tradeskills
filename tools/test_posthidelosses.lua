-- Hide losses on the Ready to sell list at the auction house.
--
-- Asked 2026-10-11: a small box that hides the items not worth selling right
-- now, judged by auction value against what they cost. The rows it hides are
-- the ones already drawn red (atALoss). Off by default, kept in settings.

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
ns.RegisterCommand = function() end
ns.Print, ns.Debug, ns.Warn = function() end, function() end, function() end

ns.Util = { GetItemQualityColor = function() end, FormatMoney = function(c) return tostring(c) end }
assert(loadfile(lfs_cwd .. "/UI/PostPanel.lua"))("Blackthornes_TS", ns)
local PostPanel = ns.PostPanel

local check = Suite.Check

local lines = {
    { itemID = 1, atALoss = false },
    { itemID = 2, atALoss = true },
    { itemID = 3 },
    { itemID = 4, atALoss = true },
}
local kept, hidden = PostPanel.WithoutLosses(lines)
check("rows at a loss are left out", #kept == 2 and kept[1].itemID == 1 and kept[2].itemID == 3)
check("and counted", hidden == 2)
check("the list handed in is untouched", #lines == 4)

kept, hidden = PostPanel.WithoutLosses({})
check("an empty list stays empty", #kept == 0 and hidden == 0)

local settings = {}
ns.Config = { Get = function(_, key) return settings[key] end }
check("off until ticked", PostPanel:HidingLosses() == false)
settings.postHideLosses = true
check("on once ticked", PostPanel:HidingLosses() == true)
settings.postHideLosses = false
check("off again when unticked", PostPanel:HidingLosses() == false)

-- The default is in Config.DEFAULTS, so the CVar mirror keeps it too.
local config = assert(io.open(lfs_cwd .. "/Core/Config.lua")):read("*a")
check("the setting has a default of off", config:find("postHideLosses = false", 1, true) ~= nil)

-- The summary line is never shorter than the tick boxes beside it (a player's
-- report, 2026-10-22): empty, the line under it ran through Overcutting and
-- Hide losses.
local function FakeSummary(height)
    local s = { text = nil, height = nil }
    function s:SetText(v) self.text = v end
    function s:SetHeight(v) self.height = v end
    function s:GetStringHeight() return height end
    return s
end
local panel = setmetatable({ summary = FakeSummary(0),
    hideLosses = { GetHeight = function() return 20 end } }, { __index = PostPanel })
panel:SetSummary("")
check("an empty summary keeps the boxes' height", panel.summary.height == 20 and panel.summary.text == "")
panel.summary = FakeSummary(34)
panel:SetSummary("two lines of words")
check("a taller summary keeps its own height", panel.summary.height == 34)
panel.summary = FakeSummary(0)
panel.hideLosses = nil
panel:SetSummary(nil)
check("with no box it still keeps a line", panel.summary.height == PostPanel.SUMMARY_LEAST)
