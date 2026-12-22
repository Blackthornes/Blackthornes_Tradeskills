-- /bts probe says whether the game heeds the language marks in the TOC
-- (2026-12-22): one tiny file is marked for English, one for German.

local function noop() end
local savedLocale = GetLocale
local failures = 0
local function check(label, ok, note)
  if not ok then failures = failures + 1 end
  print(string.format("  %-4s  %s%s", ok and "ok" or "FAIL", label, (not ok and note) and ("  " .. tostring(note)) or ""))
end

--- The probe's words with the files given loaded, in a game in `locale`.
local function Say(files, locale)
  GetLocale = function() return locale end
  local ns = { COLORS = setmetatable({}, { __index = function() return "ffffffff" end }), Util = {},
    RegisterCommand = noop, RegisterEvent = noop, RegisterHiddenCommand = noop }
  ns.NewModule = function(name) ns[name] = ns[name] or {} return ns[name] end
  for _, file in ipairs(files) do
    assert(loadfile(lfs_cwd .. "/Probe/" .. file .. ".lua"))("Blackthornes_TS", ns)
  end
  assert(loadfile(lfs_cwd .. "/Probe/Probe.lua"))("Blackthornes_TS", ns)
  return ns.Probe.LanguageMarks()
end
local function Works(words) return words:find("|rWORK", 1, true) or words:find("WORK|r", 1, true) and not words:find("DO NOT", 1, true) end

local EN, DE = "LoadTestEnglish", "LoadTestGerman"
check("only the English file, English game: they work", Works(Say({ EN }, "enUS")), Say({ EN }, "enUS"))
check("only the German file, German game: they work", Works(Say({ DE }, "deDE")), Say({ DE }, "deDE"))
check("both files: they do not", not Works(Say({ EN, DE }, "enUS")))
check("neither file: they do not", not Works(Say({}, "enUS")))
check("only the German file in an English game: they do not", not Works(Say({ DE }, "enUS")))
check("neither file in a French game: can't tell", Say({}, "frFR"):find("can't tell", 1, true))
check("both files in a French game: they do not", Say({ EN, DE }, "frFR"):find("DO NOT WORK", 1, true))

local toc = assert(io.open(lfs_cwd .. "/Blackthornes_TS.toc")):read("*a")
check("the TOC marks each file for its language",
  toc:find("Probe\\LoadTestEnglish.lua [AllowLoadTextLocale enUS]", 1, true)
  and toc:find("Probe\\LoadTestGerman.lua [AllowLoadTextLocale deDE]", 1, true))

GetLocale = savedLocale
if failures > 0 then error(failures .. " check(s) failed") end
