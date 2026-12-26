-- as tests/test_prices.lua, with another body
OUT = print
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local w = read("tests/test_bootstrap1.lua")
w = string.sub(w, 1, (string.find(w, "\n%-%- 1%. Load and spawn")))
local c = read("tests/groups/checks.lua")
local function part(from, to) local a, b = string.find(c, from, 1, true), string.find(c, to, 1, true) return string.sub(c, a, b - 1) .. "\n" end
c = string.sub(c, 1, string.find(c, "-- G1. Who", 1, true) - 1) .. "\n" .. part("local function entry(t)", "local function groupsG2()") .. part("local function twoGroups(", "local function groupsG4()") .. part("local function stock(gid", "local function groupsG5()")
local b = read("tests/prices_body.lua")
local dir = string.gsub(arg[0], "[^/\\]*$", "")
local cut = string.find(b, "\n%-%- A household of its own") 
local e2 = string.find(b, "\nend\n", cut, true)
local f, e = loadstring(w .. "\nH_java = H.java\n" .. c .. string.sub(b, 1, e2 + 4) .. "\n" .. read(dir .. arg[1]) .. "\nH.done()", "=w+" .. arg[1])
assert(f, e) f()
