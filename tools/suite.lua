-- What every suite shares: its checks, and the globals put back after it.
-- tools/runtests.py loads this once and runs each suite through Suite.Run,
-- which fails the suite when a check missed. So a suite needs no counter and
-- no closing lines of its own:
--
--     local check = Suite.Check        -- check(label, condition, detail)
--     local same = Suite.Same          -- same(label, got, wanted)
--     Suite.Keep({ "GetTime", "time" }) -- the globals it sets
--
-- A suite whose file is the same in every addon keeps its own copies.

Suite = {}

local failures, kept = 0, {}

function Suite.Check(label, ok, detail)
    if not ok then failures = failures + 1 end
    print(("  %s  %s%s"):format(ok and "ok  " or "FAIL", tostring(label),
        not ok and detail ~= nil and (": " .. tostring(detail)) or ""))
end

function Suite.Same(label, got, want)
    Suite.Check(label, got == want, ("got %s, wanted %s"):format(tostring(got), tostring(want)))
end

--- The globals this suite sets, put back as they were when it ends.
function Suite.Keep(names)
    for _, name in ipairs(names) do kept[#kept + 1] = { name, _G[name] } end
end

--- Run one suite, raising when it stops on an error or a check missed.
function Suite.Run(path)
    failures, kept = 0, {}
    local ran, why = xpcall(function() dofile(path) end, debug.traceback)
    for index = #kept, 1, -1 do _G[kept[index][1]] = kept[index][2] end
    if not ran then error(why, 0) end
    if failures > 0 then error(("%d check(s) failed"):format(failures), 0) end
end
