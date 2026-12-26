-- A game that ends without a save after a drive (HN_Left is there for that): who stands there next time?
-- arg "foot": the same, 60 tiles on foot instead of 500 by car.
local R = dofile("tests/meets/ride/world.lua")
local W, G = R.W, R.G
local files = {}
getModStorage = function() return {
    exists = function(_, f) return files[f] ~= nil end,
    reader = function(_, f) local i, l = 0, {} for s in string.gmatch(files[f] or "", "([^\r\n]+)") do l[#l + 1] = s end return { readLine = function() i = i + 1 return l[i] end, close = function() end } end,
    writer = function(_, f) files[f] = "" return { write = function(_, s) files[f] = files[f] .. s end, close = function() end } end,
    appender = function(_, f) return { write = function(_, s) files[f] = (files[f] or "") .. s end, close = function() end } end } end
local saveOf
for i = 1, 20 do local n, v = debug.getupvalue(G.clearSave, i) if n == "live" then saveOf = v end end
if saveOf == nil then saveOf = live end
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local HN = R.fresh(1)
getWorld = function() return R.H.java("IsoWorld", { getWorld = function() return "TestWorld" end, getMetaGrid = function() return nil end }) end
local c = R.car(1006.5, 1000.5, 4)
local a = W.person{ x = 1002.5, y = 1003.5, with = W.you, old = true }
local id = a.id
W.run(5)
G.fire("OnSave") local saved = copy(saveOf) G.fire("OnPostSave")
W.run(5)
local function body() local b = HN.RT.bodies[id] return b, G.st(b) end
local b, s = body()
W.folk = { { id = id, rec = HN.Store.get(id), body = b, st = HN.RT.walkState(id), s = s } }
if arg[1] == "foot" then W.you.vx, W.you.vy = 2, 0 W.run(30) W.you.vx = nil W.run(3)
else R.sit(c) W.run(12) io.write("rides ", tostring(HN.Store.get(id).ride ~= nil), "\n") R.drive(c, 20, 25) W.run(2) R.out(c) W.run(4) end
b, s = body()
io.write("the friend is at ", math.floor(s.x), ", you at ", math.floor(W.you.x), "; lines in the file: ", select(2, string.gsub(files["HumanNature_out.txt"], "\n", "")), "\n")
-- the game crashes. The map keeps the body, a zombie in their clothes; the save is the old one.
local outfit = s.outfit
for k in pairs(s.vars) do s.vars[k] = nil end
s.useless = false
for k in pairs(saveOf) do saveOf[k] = nil end
for k, v in pairs(saved) do saveOf[k] = v end
W.folk = {}
HN = G.startSession() W.HN, R.HN = HN, HN
for i = 1, 13 do W.run(10) end
local n = 0
for _, z in ipairs(G.zombieList) do if G.st(z).outfit == outfit and HN.RT.idOf(z) == nil then n = n + 1 io.write("  a zombie in ", HN.Store.fullName(HN.Store.get(id)), "'s clothes stands at ", math.floor(G.st(z).x), "\n") end end
local r = HN.Store.get(id)
io.write("zombies in their clothes after two minutes: ", n, "; the friend on record is alive at ", r.x, "\n")
