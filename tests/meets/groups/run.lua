-- lua5.1 <this> <body.lua>, from the root of the copy. Made-up world of test_bootstrap1 + helpers of checks.lua + a body.
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local w = read("tests/test_bootstrap1.lua")
w = string.sub(w, 1, (string.find(w, "\n%-%- 1%. Load and spawn")))
local c = read("tests/groups/checks.lua")
local a = string.find(c, "-- G1. Who", 1, true) - 1
local b1, b2 = string.find(c, "local function jlist", 1, true), string.find(c, "local function groupsG2()", 1, true)
local d1, d2 = string.find(c, "local function twoGroups", 1, true), string.find(c, "local function groupsG4()", 1, true)
local dir = string.gsub(arg[0], "[^/\\]*$", "")
local f, e = loadstring(w .. "\n" .. string.sub(c, 1, a) .. "\n" .. string.sub(c, b1, b2 - 1) .. "\n" .. string.sub(c, d1, d2 - 1) .. "\n" .. read(dir .. "common.lua") .. "\n" .. read(dir .. arg[1]) .. "\nH.done()", "=world+" .. arg[1])
assert(f, e)
f()
