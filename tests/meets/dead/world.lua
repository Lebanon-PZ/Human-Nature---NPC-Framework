-- The small world of tests/test_landgraves.lua (its tests left out), as a prelude. Run from the root of the copy.
local D = "tests/meets/dead/"
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local w = read("tests/test_weatherfood.lua")
w = string.sub(w, 1, (string.find(w, "\n%-+\n%-%- W1: the sums")))
local l = read("tests/landgraves_body.lua")
local a = string.sub(l, 1, (string.find(l, "\n%-+\n%-%- clearing\n")))
local b1 = string.find(l, 'W.items["Base.Shovel"] =', 1, true)
local b2 = string.find(l, "\ndo\n", b1, true)
local own = [[

S.houseCount = function(k) local n = 0 for _ in pairs(roots[k] or {}) do n = n + 1 end return n end
S.recount = function() end
getCell = function() return { getGridSquare = function(_, x, y, z) if z ~= 0 then return nil end return sq(x, y, z) end } end
local Z, K, Py, Mi, Tu, Pl = HN.Zone, HN.Work, HN.Pyre, HN.Missed, HN.Turned, HN.Places
local function show(ok, text) io.write((ok and "ok     " or "FAULT  ") .. text .. "\n") end
local function base(dx, dy)
    HN.Base.theirs = function() return true end
    HN.Base.tell = function() end
    roots.base = { b1 = { who = "you", at = 1, x = 102, y = 102, z = 0, b = { h = true, h2 = true }, areas = { { 90, 90, 145, 145, k = "main" } }, parts = { { k = "dump", x = dx, y = dy, z = 0 } } } }
    return roots.base.b1
end
local function look(b) K.supply.b1 = nil for _ = 1, 60 do now = now + 1000 if K.scan("b1", b, now) then return K.supply.b1 end end end
-- one goal, second by second, until it says it is over
local function work(name, b, r, st, most, each)
    local g = { name = name, goal = goal[name] }
    st.goal = g
    for i = 1, most or 200 do
        now = now + 1000
        local text = g.goal.own(b, r, st, g, now)
        for _ = 1, 4 do Z.pull(now) B.pull(now) now = now + 250 end
        if each ~= nil and each(i, g) then return "stopped by the script", g end
        if text ~= nil then G.stopUse(g) st.goal = nil return text, g end
    end
    return nil, g
end
local function errors() for k in pairs(HN.disabled) do io.write("  (switched off: " .. k .. ")\n") end end
]]
local body = read(D .. arg[1])
local chunk, err = loadstring(w .. "\n" .. a .. "\n" .. string.sub(l, b1, b2) .. own .. body, "=" .. arg[1])
assert(chunk, err)
chunk()
