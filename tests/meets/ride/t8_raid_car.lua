-- A raid arrives while you sit in your car before the house, a friend beside you. Whom do they go for?
local R = dofile("tests/meets/ride/world.lua")
local W = R.W
local HN = R.fresh(1)
local V, G = HN.Visit, HN.Group
local c = R.car(1006.5, 1000.5, 4)
for dx = -1, 1 do for dy = -2, 2 do R.G.solids[R.G.key(1006 + dx, 1000 + dy, 0)] = true end end
local a = W.person{ x = 1002.5, y = 1003.5, with = W.you, old = true }
W.run(2) R.sit(c) W.run(12)
local e = W.person{ x = 1006.5, y = 1008.5, pe = { nerve = 90, temper = 90 } }
e.rec.home = { b = "far", x = 1300, y = 1300, z = 0, q = 30, at = 1 }
local hid = HN.House.found(e.rec.home, e.rec)
local e2 = W.person{ x = 1009.5, y = 1009.5 }
HN.House.moveIn(e2.rec, hid, "love", e.id) G.sync()
HN.Feud.testing[a.id], HN.Feud.testing[e.id] = true, true
V.yourHome = function() return { x = 1006, y = 1002, z = 0, b = "yours" } end
local v, why = V.start(e.rec.grp, "raid", W.key, { e.rec }, { kind = "food" }, G.now())

io.write("riding ", tostring(R.riding(a)), "\n") assert(v, "no raid: " .. tostring(why))
v.x, v.y, v.z, v.leg = 1006, 1002, 0, "door"
V.attack(v, HN.now())
io.write("they go for: ", e.st.feud ~= nil and ("the friend in the car (" .. e.st.feud.mode .. ")") or e.st.foe ~= nil and "you" or "nobody", "\n")
local hp = 0
W.run(60)
io.write("a minute on: raider ", math.floor(e.s.x), ",", math.floor(e.s.y), " feud ", tostring(e.st.feud and e.st.feud.w == a.id), " foe ", tostring(e.st.foe ~= nil), "; friend riding ", tostring(R.riding(a)), "\n")
R.errors()
