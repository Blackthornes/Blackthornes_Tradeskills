-- The way arrow's pill in the glass look: it wears the glass body (cut
-- corners in the gold rim) in place of the round pill art, its shadow
-- follows the cut corners, and an arrived or faint arrow tints the rim.

local ns = {}
ns.L = setmetatable({}, { __index = function(_, key) return key end })
ns.NewModule = function(name) local m = {} ns[name] = m return m end
ns.db = {}
assert(loadfile(lfs_cwd .. "/UI/WayArrow.lua"))("Blackthornes_TS", ns)
local ArrowUI = ns.WayArrowUI

local failures = 0
local function check(label, ok)
    if not ok then
        failures = failures + 1
        print("  FAIL way arrow glass: " .. label)
    end
end

local function Tex()
    return {
        alpha = 1,
        SetAlpha = function(self, a) self.alpha = a end,
        SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
        SetVertexColor = function(self, r, g, b, a) self.vertex = { r, g, b, a } end,
        Hide = function(self) self.hidden = true end,
    }
end

local on, bodyAtShadow = false, "unset"
ns.GlassLook = {
    On = function() return on end,
    Quiet = function(tex) tex.hidden = true end,
    Body = function() return { seeEdges = { Tex(), Tex(), Tex(), Tex(), Tex() } } end,
    Shadow = function(frame) bodyAtShadow = rawget(frame, "glassBody") return {} end,
}

local art = { Tex(), Tex() }
check("outside glass the pill keeps its art", ArrowUI.GlassBody({}, art) == nil and not art[1].hidden)

on = true
local frame = {}
local body = ArrowUI.GlassBody(frame, art, { Tex() })
check("in glass the pill wears the glass body", type(body) == "table" and frame.glassBody == body)
check("the pill art is put out", art[1].hidden and art[2].hidden)
check("the shadow sees the body, so it follows the cut corners", bodyAtShadow == body)
check("the body keeps its shadow", body.shadow ~= nil)

ArrowUI.TintGlassRim(body, { 0.2, 0.8, 0.3 })
check("arrived: the rim line shows in the color", body.seeEdges[1].alpha == 1
    and body.seeEdges[1].color[2] == 0.8 and body.seeEdges[5].vertex[2] == 0.8)
ArrowUI.TintGlassRim(body, nil)
check("back to plain: the line is put out", body.seeEdges[1].alpha == 0 and body.seeEdges[5].alpha == 0)

if failures == 0 then print("  way arrow glass: all checks passed") end
assert(failures == 0, "way arrow glass checks failed")
