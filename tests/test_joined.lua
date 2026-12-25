-- Desk checks for faults found while joining the night's work (each failed before its fix).
-- Run from the HumanNature folder:  lua5.1 tests/test_joined.lua       NOT the game.
-- It borrows the made-up world of tests/test_bootstrap1.lua and the helpers of tests/groups/checks.lua.
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local w = read("tests/test_bootstrap1.lua")
w = string.sub(w, 1, (string.find(w, "\n%-%- 1%. Load and spawn")))
local c = read("tests/groups/checks.lua")
local a = string.find(c, "-- G1. Who", 1, true) - 1
local b1, b2 = string.find(c, "local function jlist", 1, true), string.find(c, "local function groupsG2()", 1, true)
local f, e = loadstring(w .. "\n" .. string.sub(c, 1, a) .. "\n" .. string.sub(c, b1, b2 - 1) .. "\n" .. read("tests/joined_body.lua"), "=world+joined")
assert(f, e)
f()
