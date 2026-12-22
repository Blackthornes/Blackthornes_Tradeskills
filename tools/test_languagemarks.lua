-- The game loads only the player's own translation (2026-12-22): each file in
-- Locale/ is marked in the TOC with its language. A translation left unmarked
-- is read at every login and thrown away; one with the wrong mark leaves its
-- players in English.

local Full = dofile(lfs_cwd .. "/tools/fullgame.lua")
local failures = 0
local function check(label, got, want)
  local ok = got == want
  if not ok then failures = failures + 1 end
  print(string.format("  %-4s  %s%s", ok and "ok" or "FAIL", label,
    ok and "" or ("  got " .. tostring(got) .. ", want " .. tostring(want))))
end

local MARKS = {}
for line in io.lines(lfs_cwd .. "/Blackthornes_TS.toc") do
  local code, rest = line:match("^Locale\\(%a+)%.lua%s*([^\r]*)")
  if code and code ~= "Locale" then MARKS[code] = rest end
end

print("every translation is marked for its own language")
for code, marked in pairs(MARKS) do
  local want = code == "esES" and "esES, esMX" or code
  check(code, marked, "[AllowLoadTextLocale " .. want .. "]")
end

print("\neach game loads its own translation and no other")
local WORDS = { enUS = "Almost There", deDE = "Fast lohnend", frFR = "Presque rentable",
  esES = "Casi rentable", esMX = "Casi rentable", ruRU = "Почти выгодно", zhCN = "快要赚钱", koKR = "Almost There" }
local realLoad = loadfile
for locale, word in pairs(WORDS) do
  local read = {}
  loadfile = function(path, ...)
    local code = path:match("/Locale/(%a+)%.lua$")
    if code and code ~= "Locale" then read[#read + 1] = code end
    return realLoad(path, ...)
  end
  local ok, game = pcall(Full.New, { locale = locale })
  loadfile = realLoad
  assert(ok, game)
  local own = locale == "esMX" and "esES" or locale
  check(locale .. " reads", table.concat(read, " "), MARKS[own] and own or "")
  check(locale .. " says", game.ns.L["Almost There"], word)
  check(locale .. " loads with no error", #game.loadFailed, 0)
end

if failures > 0 then error(failures .. " check(s) failed") end
