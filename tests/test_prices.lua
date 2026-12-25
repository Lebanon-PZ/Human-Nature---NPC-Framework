-- Desk checks for prices (prices-plan.md): HN_Value, HN_Price. NOT the game. Run from the HumanNature folder:
--   lua5.1 tests/test_prices.lua            the checks
--   lua5.1 tests/test_prices.lua table      what everyday things are worth to three groups, in July and January
-- It borrows the made-up world of tests/test_bootstrap1.lua, the helpers of tests/groups/checks.lua and the real
-- things of the game (tests/game_items.lua). HN_LUA points at another copy of common/media/lua (mutation checks).
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
OUT = print -- (the harness keeps what is printed to itself)
WHAT = arg ~= nil and arg[1] or nil
local w = read("tests/test_bootstrap1.lua")
w = string.sub(w, 1, (string.find(w, "\n%-%- 1%. Load and spawn")))
local c = read("tests/groups/checks.lua")
local function part(from, to)
    local a, b = string.find(c, from, 1, true), string.find(c, to, 1, true)
    assert(a ~= nil and b ~= nil and a < b, "tests/groups/checks.lua has changed: " .. from)
    return string.sub(c, a, b - 1) .. "\n"
end
c = string.sub(c, 1, string.find(c, "-- G1. Who", 1, true) - 1) .. "\n" .. part("local function entry(t)", "local function groupsG2()") .. part("local function twoGroups(", "local function groupsG4()") .. part("local function stock(gid", "local function groupsG5()")
local f, e = loadstring(w .. "\nH_java = H.java\n" .. c .. read("tests/prices_body.lua"), "=world+prices")
assert(f, e)
f()
