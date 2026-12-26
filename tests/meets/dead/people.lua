-- The world of tests/test_people.lua, its tests left out. Run from the root of the copy: lua5.1 people.lua <body>
local D = "tests/meets/dead/"
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local t = read("tests/test_people.lua")
local i = string.find(t, "\nlocal TESTS = {}", 1, true)
local which = arg[1]
local a1, a2 = string.find(t, "\nlocal function talk(p)", 1, true)
local talk = "" if a1 ~= nil and a1 > i then local e = string.find(t, "\nend\n", a1, true) talk = string.sub(t, a1, e + 4) end
local b1 = string.find(t, "\nlocal function bite(", 1, true)
local bite = "" if b1 ~= nil then bite = string.sub(t, b1, (string.find(t, "\n", b1 + 1, true))) if not string.find(bite, " end%s*$") then bite = string.sub(t, b1, string.find(t, "\nend\n", b1, true) + 4) end end
local own = 'local function show(ok, text) io.write((ok and "ok     " or "FAULT  ") .. text .. "\\n") end\n'
arg = {}
local c, e = loadstring(string.sub(t, 1, i) .. talk .. bite .. "\n" .. own .. read(D .. which), "=" .. which)
assert(c, e)
c()
