-- Desk check of everything together: every file the game would load, in the order the game takes
-- them, all of it switched on, some people near you and more far away, and a few days go by.
-- The other test files look at one part each, mostly with the rest switched off; this one only
-- asks whether the parts put up with each other. NOT the game.
-- Run from the HumanNature folder:  lua5.1 tests/test_all.lua [days, default 4]
-- Set HN_LUA to point at another copy of common/media/lua.
local function read(path)
    local f = assert(io.open(path, "rb"), "cannot open " .. path)
    local s = f:read("*a")
    f:close()
    return (string.gsub(s, "\r\n", "\n"))
end
local world = read("tests/test_bootstrap1.lua")
local cut = string.find(world, "\n%-%- 1%. Load and spawn", 1)
assert(cut ~= nil, "the made-up world's end was not found in tests/test_bootstrap1.lua")
ALL_DAYS = tonumber(arg ~= nil and arg[1] or nil) or 4
ALL_LOUD = arg ~= nil and arg[2] == "loud"
local chunk, err = loadstring(string.sub(world, 1, cut) .. "\n" .. read("tests/all_body.lua"), "=world+all")
assert(chunk, err)
chunk()
