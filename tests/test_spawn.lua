-- Desk checks for spawning (spawning-plan.md): the people of a new world, newcomers, balance.
-- Plain Lua 5.1 with the pz skill's harness: NOT the game.
--
-- Run from the HumanNature folder:  lua5.1 tests/test_spawn.lua
-- Set HN_LUA to point at a different copy of common/media/lua (mutation checks).
--
-- One chunk of three parts: the fake game of tests/test_bootstrap1.lua (everything above its first
-- section), the fake map of tests/livingworld_body.lua (everything above its section 0), and
-- tests/spawn_body.lua.

local function slurp(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return (string.gsub(s, "\r\n", "\n"))
end
local main = slurp("tests/test_bootstrap1.lua")
local cut = string.find(main, "\n%-%-%-+\n%-%- 1%. Load and spawn", 1)
assert(cut ~= nil, "tests/test_bootstrap1.lua: its first section was not found")
local map = slurp("tests/livingworld_body.lua")
local cut2 = string.find(map, "\n%-%-%-+\n%-%- 0%. The new files keep", 1)
assert(cut2 ~= nil, "tests/livingworld_body.lua: its section 0 was not found")
local head = string.sub(main, 1, cut) .. string.sub(map, 1, cut2)
io.write("spawn: the body starts at line " .. (select(2, string.gsub(head, "\n", "\n")) + 1) .. " of the chunk\n")
local chunk = assert(loadstring(head .. slurp("tests/spawn_body.lua"), "=spawn"))
chunk()
