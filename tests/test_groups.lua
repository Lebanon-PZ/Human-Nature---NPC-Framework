-- Desk checks for groups (groups-plan.md): HN_Group, HN_Commons, HN_Envoy, HN_Barter, HN_War.
-- Plain Lua 5.1 with the pz skill harness. NOT the game. Run from the HumanNature folder:
--   lua5.1 tests/test_groups.lua
-- It borrows the made-up world of tests/test_bootstrap1.lua (everything above its section 1:
-- the fake squares, clock, save and the way a session is started), so the checks here run
-- against the mod's real files and not against stand-ins. The checks themselves are in
-- tests/groups/checks.lua, which is run as the rest of that same chunk.
-- Set HN_LUA to point at another copy of common/media/lua (mutation checks).
local function read(path)
    local f = assert(io.open(path, "rb"), "cannot open " .. path)
    local s = f:read("*a")
    f:close()
    return s
end
local world = read("tests/test_bootstrap1.lua")
local cut = string.find(world, "\n%-%- 1%. Load and spawn", 1)
assert(cut ~= nil, "the made-up world's end was not found in tests/test_bootstrap1.lua")
world = string.sub(world, 1, cut)
local _, lines = string.gsub(world, "\n", "\n")
GROUPS_LINE0 = lines + 1 -- (a line number in an error, less this, is the line in checks.lua)
-- (tests/groups/near.lua, groups-near-plan.md, goes in before the tally: it uses the same helpers)
local checks = read("tests/groups/checks.lua")
local tally = string.find(checks, "\nH%.done%(%)%s*$")
assert(tally ~= nil, "the tally at the end of tests/groups/checks.lua was not found")
checks = string.sub(checks, 1, tally) .. "\n" .. read("tests/groups/near.lua") .. "\n" .. read("tests/groups/recruit.lua") .. "\n" .. read("tests/groups/lead.lua") .. "\nH.done()\n"
local chunk, err = loadstring(world .. "\n" .. checks, "=world+checks")
assert(chunk, err)
chunk()
