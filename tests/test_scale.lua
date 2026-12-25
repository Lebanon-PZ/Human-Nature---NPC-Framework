-- What a big world costs (spawning-plan.md): N people made as a new world makes them, then a day
-- of far-away life with every part of the mod switched on, and where the work goes.
-- Plain Lua 5.1 with the pz skill's harness: NOT the game. The times are this desk's and plain
-- Lua's: only the numbers against each other mean anything (does the work grow with the people,
-- or faster), and which job does it.
--
-- Run from the HumanNature folder:  lua5.1 tests/test_scale.lua [people, default 300] [hours, default 24]
-- It is the made-up world of tests/test_bootstrap1.lua, then the map and the loading of every file
-- from tests/all_body.lua (with a bigger map), then tests/scale_body.lua.
local function read(path)
    local f = assert(io.open(path, "rb"), "cannot open " .. path)
    local s = f:read("*a")
    f:close()
    return (string.gsub(s, "\r\n", "\n"))
end
local world = read("tests/test_bootstrap1.lua")
local cut = string.find(world, "\n%-%- 1%. Load and spawn", 1)
assert(cut ~= nil, "the made-up world's end was not found in tests/test_bootstrap1.lua")
local all = read("tests/all_body.lua")
local cut2 = string.find(all, "\nlocal S = HN.Store\nlocal function person", 1, true)
assert(cut2 ~= nil, "the end of the loading was not found in tests/all_body.lua")
SCALE_N = tonumber(arg ~= nil and arg[1] or nil) or 300
SCALE_HOURS = tonumber(arg ~= nil and arg[2] or nil) or 24
ALL_HOUSES = math.max(400, math.ceil(SCALE_N * 1.6 / 40) * 40)
ALL_DAYS = 1
local chunk, err = loadstring(string.sub(world, 1, cut) .. "\n" .. string.sub(all, 1, cut2) .. "\n" .. read("tests/scale_body.lua"), "=world+all+scale")
assert(chunk, err)
chunk()
