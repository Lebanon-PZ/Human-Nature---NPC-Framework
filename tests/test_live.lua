-- Desk check of the living world stress test (HN_LiveTest.lua) on the made-up big map of tests/test_scale.lua. NOT the game.
-- Run from the HumanNature folder:  lua5.1 tests/test_live.lua   (four worlds, one after the other)
LIVE_CASE = tonumber(arg ~= nil and arg[1] or nil)
if LIVE_CASE == nil then
    local good, bad = 0, 0
    for k = 1, 4 do
        local p = assert(io.popen('"' .. (arg ~= nil and arg[-1] or "lua5.1") .. '" tests/test_live.lua ' .. k .. " 2>&1"))
        local s = p:read("*a")
        p:close()
        local a, b = string.match(s, "(%d+) passed, (%d+) failed")
        good, bad = good + (tonumber(a) or 0), bad + (tonumber(b) or 1)
        for l in string.gmatch(s, "[^\r\n]+") do if string.find(l, "FAIL  ", 1, true) or k == 1 and string.find(l, "LIVING WORLD 300 PASS", 1, true) then print(string.sub(l, 1, 900)) end end
        if a == nil then print("  FAIL  world " .. k .. " did not come to its end: " .. string.sub(s, -400)) end
    end
    print(good .. " passed, " .. bad .. " failed")
    os.exit(bad == 0 and 0 or 1)
end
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
SCALE_N = 300
SCALE_HOURS = 24
ALL_HOUSES = math.max(400, math.ceil(SCALE_N * 1.6 / 40) * 40)
ALL_DAYS = 1
local chunk, err = loadstring(string.sub(world, 1, cut) .. "\n" .. string.sub(all, 1, cut2) .. "\n" .. read("tests/live_body.lua"), "=world+all+live")
assert(chunk, err)
chunk()
