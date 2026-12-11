-- UI/Veil.lua and the mouse wheel. A frame put out of sight takes no click
-- and no mouse-over, and no turn of the wheel either: the wheel is a switch
-- of its own, and a faded list that kept it took the turn, scrolled out of
-- sight. Blackthornes UI found it under its auction house (a turn meant for
-- the Mouse Wheel listing scrolled the faded game window's list). Veil is
-- the same file in Tradeskills, Butler, Equipment and Blackthornes UI.

local checks = 0
local function check(label, condition)
    checks = checks + 1
    if not condition then error(("FAILED: %s"):format(label), 2) end
    print(("  ok  %s"):format(label))
end

local savedCombat = _G.InCombatLockdown
local fighting = false
_G.InCombatLockdown = function() return fighting end

-- A plain frame with the mouse and wheel switches Veil reads and sets.
local Frame = {}
Frame.__index = Frame
local function New(parent)
    local f = setmetatable({ alpha = 1, click = false, motion = false, wheel = false, children = {}, calls = {} }, Frame)
    if parent then parent.children[#parent.children + 1] = f end
    return f
end
local function Guard(self, name)
    self.calls[name] = (self.calls[name] or 0) + 1
    if fighting and self.protected then error(name .. " on a protected frame in a fight") end
end
function Frame:GetAlpha() return self.alpha end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:IsMouseClickEnabled() return self.click end
function Frame:IsMouseMotionEnabled() return self.motion end
function Frame:SetMouseClickEnabled(on) Guard(self, "SetMouseClickEnabled") self.click = on end
function Frame:SetMouseMotionEnabled(on) Guard(self, "SetMouseMotionEnabled") self.motion = on end
function Frame:IsMouseWheelEnabled() return self.wheel end
function Frame:EnableMouseWheel(on) Guard(self, "EnableMouseWheel") self.wheel = on and true or false end
function Frame:IsProtected() return self.protected == true end
function Frame:GetChildren() return unpack(self.children) end
function Frame:Hide() Guard(self, "Hide") end
function Frame:Show() Guard(self, "Show") end

local ns = {}
ns.NewModule = function(name) local m = {}; ns[name] = m; return m end
assert(loadfile(lfs_cwd .. "/UI/Veil.lua"))("Blackthornes", ns)
local Veil = ns.Veil

local game = New()
game.click, game.motion = true, true
local button = New(game)
button.click, button.motion = true, true
local list = New(game)
list.wheel = true                 -- a list: no clicks of its own, takes the wheel
local plain = New(game)

check("covering says done", Veil:Cover(game) == true)
check("the frame is see-through", game.alpha == 0)
check("its button takes no clicks", not button.click and not button.motion)
check("its list takes no turn of the wheel", not list.wheel)
check("the list's clicks stay as they were", not list.click and not list.motion)
list.wheel = true                 -- the game turns it on again
Veil:Cover(game)
check("turned on again, covering again turns it off", not list.wheel)
check("uncovering says done", Veil:Uncover(game) == true)
check("the list takes the wheel again", list.wheel)
check("the button takes clicks again", button.click and button.motion)
check("a piece that never took the wheel still doesn't", not plain.wheel)
check("alpha back", game.alpha == 1)

-- In a fight a protected list keeps its wheel until the end.
list.protected = true
fighting = true
check("in a fight a protected list has to wait", Veil:Cover(game) == false)
check("the protected list kept its wheel", list.wheel)
fighting = false
check("after the fight it finishes", Veil:Cover(game) == true and not list.wheel)
fighting = true
check("uncovering in a fight waits for it", Veil:Uncover(game) == false)
check("its wheel stays off till then", not list.wheel)
fighting = false
check("after the fight all is back", Veil:Uncover(game) == true and list.wheel)
check("never hidden or shown", (game.calls.Hide or 0) == 0 and (game.calls.Show or 0) == 0)

_G.InCombatLockdown = savedCombat
print(("veil wheel: %d checks passed"):format(checks))
