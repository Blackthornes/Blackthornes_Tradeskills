-- What the suites that are the same in every Blackthornes addon share, so
-- each runs the same under any addon's runner. The same file in all five.
--
--     local kit = dofile(lfs_cwd .. "/tools/sharedkit.lua")
--     local check = kit.check          -- check(label, condition, detail)
--     kit.Keep("GetTime", "C_Timer")   -- the globals the suite sets
--     kit.Done("travelways")           -- puts them back, raises on a miss

local kit = {}
local failures, kept = 0, {}

function kit.check(label, ok, detail)
    if ok then return end
    failures = failures + 1
    print(("  FAIL %s%s"):format(label, detail and ("  -> " .. tostring(detail)) or ""))
end

function kit.Keep(...)
    for _, name in ipairs({ ... }) do kept[#kept + 1] = { name, _G[name] } end
end

function kit.Done(name)
    for _, was in ipairs(kept) do _G[was[1]] = was[2] end
    if failures > 0 then error(("%s: %d check(s) failed"):format(name, failures), 0) end
    print(("  %s: all checks passed"):format(name))
end

--- Logic/Travel.lua by itself, in the small world `ns` gives it.
function kit.Travel(ns)
    kit.Keep("BlackthornesTravel")
    _G.BlackthornesTravel = nil
    ns.NewModule = function(name) local m = {} ns[name] = m return m end
    ns.RegisterEvent = function() end
    assert(loadfile(lfs_cwd .. "/Logic/Travel.lua"))("Blackthornes_Test", ns)
    return ns.Travel
end

--- A frame that answers any call; the few that matter are real.
function kit.Frame()
    local o = { shown = true, scripts = {}, scale = 1, left = 100, top = 600 }
    function o:Show() self.shown = true end
    function o:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function o:IsShown() return self.shown end
    function o:SetScript(name, fn) self.scripts[name] = fn end
    function o:HookScript(name, fn)
        self.hooks = rawget(self, "hooks") or {}
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], fn)
    end
    function o:Fire(name)
        for _, fn in ipairs((rawget(self, "hooks") or {})[name] or {}) do fn(self) end
    end
    function o:SetText(text) self.text = text end
    function o:SetTexture(texture) self.texture = texture end
    function o:SetScale(scale) self.scale = scale end
    function o:GetScale() return self.scale end
    function o:GetLeft() return self.left end
    function o:GetTop() return self.top end
    function o:GetEffectiveScale() return 1 end
    function o:GetFrameLevel() return 1 end
    function o:IsMouseOver() return false end
    function o:CreateTexture() return kit.Frame() end
    function o:CreateFontString() return kit.Frame() end
    function o:SetSize(w, h) self.width, self.height = w, h end
    function o:SetWidth(w) self.width = w end
    function o:SetHeight(h) self.height = h end
    function o:GetWidth() return self.width or 0 end
    function o:GetHeight() return self.height or 0 end
    function o:GetRight() return self.right end
    function o:ClearAllPoints() self.point = nil end
    function o:SetPoint(...) self.point = { ... } end
    function o:GetPoint() if self.point then return unpack(self.point) end end
    return setmetatable(o, { __index = function() return function() end end })
end

return kit
