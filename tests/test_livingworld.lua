-- Desk checks for the living world (living-world-plan.md): roads, travel, things that happen,
-- traces, news. Plain Lua 5.1 with the pz skill's harness: NOT the game.
--
-- Run from the HumanNature folder:  lua5.1 tests/test_livingworld.lua
-- Set HN_LUA to point at a different copy of common/media/lua (mutation checks).
--
-- It uses the same fake game as tests/test_bootstrap1.lua: everything in that file above its first
-- section ("1. Load and spawn") is run first, then tests/livingworld_body.lua, as one chunk, so the
-- body sees that file's helpers (startSession, placePlayer, worldHours ...). A line number in an
-- error is counted from the top of that chunk: take off the number printed below for the body's own.

local function slurp(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return (string.gsub(s, "\r\n", "\n"))
end

local main = slurp("tests/test_bootstrap1.lua")
local cut = string.find(main, "\n%-%-%-+\n%-%- 1%. Load and spawn", 1)
assert(cut ~= nil, "tests/test_bootstrap1.lua: its first section was not found")
local head = string.sub(main, 1, cut)
local lines = select(2, string.gsub(head, "\n", "\n"))
io.write("livingworld: the body starts at line " .. (lines + 1) .. " of the chunk\n")
local chunk = assert(loadstring(head .. slurp("tests/livingworld_body.lua"), "=livingworld"))
chunk()
