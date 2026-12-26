-- The body of tests/test_landgraves.lua (see there).
for _, m in ipairs({ "World", "Cull", "Bury", "Pyre" }) do require("HumanNature/HN_" .. m) end
local C, B, Fl, Fi = HN.Cull, HN.Bury, HN.Flee, HN.Fight
for id in pairs(HN.disabled) do expect(false, "nothing is switched off by loading: " .. id) end
local roots = {}
S.houses = function(k) roots[k] = roots[k] or {} return roots[k] end
S.ready = function() return true end
hours = 24 * 10 + 10 -- ten in the morning
W.month = 5

-- a wide lawn with a house at 100,100 (5 x 5)
local grid = {}
local function inn(x, y) return x >= 100 and x <= 104 and y >= 100 and y <= 104 end
local function sq(x, y, z)
    local k = x .. "," .. y
    if grid[k] ~= nil then return grid[k] end
    local s = { dead = {}, special = {}, things = {} }
    grid[k] = s
    s.getX, s.getY, s.getZ = function() return x end, function() return y end, function() return 0 end
    s.isInARoom, s.isOutside = function() return inn(x, y) end, function() return not inn(x, y) end
    s.getRoom, s.getBuilding = function() return nil end, function() return nil end
    s.isFree, s.isBlockedTo, s.isWaterSquare = function() return true end, function() return false end, function() return false end
    s.TreatAsSolidFloor = function() return true end
    s.getFloor = function() return { getTextureName = function() return inn(x, y) and "floors_interior_01" or s.paved and "floors_exterior_street_01_1" or s.floor or "blends_natural_01_16" end } end
    s.getObjects, s.getWorldObjects = function() return list({}) end, function() return list({}) end
    s.getSpecialObjects, s.getDeadBodys = function() return list(s.special) end, function() return list(s.dead) end
    -- (as the game does it: taken off the list of the square it calls "square", whoever is asked)
    s.removeCorpse = function(_, d) local q = d.square for i = #q.dead, 1, -1 do if q.dead[i] == d then table.remove(q.dead, i) end end end
    s.addCorpse = function(_, d) s.dead[#s.dead + 1] = d end
    s.HasTree, s.getGenerator = function() return s.tree == true end, function() return nil end
    s.has, s.stopFire = function(_, f) if f == "burning" then return s.fire == true end return f ~= nil and s[f] == true end, function() s.fire = nil end
    s.isVehicleIntersecting = function() return s.car == true end
    s.AddWorldInventoryItem = function(_, i) s.things[#s.things + 1] = i end
    return s
end
getCell = function() return { getGridSquare = function(_, x, y, z) return sq(x, y, z) end } end
HN.Body.isStandable = function(s) return s ~= nil and (s.special == nil or #s.special == 0) end
HN.Body.freeNear = function(x, y) return sq(x, y) end
local said = {}
HN.Talk.say = function(id, _, k) said[#said + 1] = k return true end
HN.Talk.wording = function(k) return k end
G.go = function(_, rec, _, g, x, y) if W.stuck then rec.goalX = nil return false end rec.x, rec.y = x, y return true end
HN.Walk.halt = function(_, rec) rec.goalX = nil end
local zeds = {}
Fl.zombies = function() local n, x, y, z, o = 0, {}, {}, {}, {} for _, q in ipairs(zeds) do if not q.gone then n = n + 1 x[n], y[n], z[n], o[n] = q.x, q.y, 0, q end end return n, x, y, z, o end
Fl.knows = function() return true end
Fl.dangerOn = function() return nil end
local function zed(x, y) local q = { x = x, y = y } q.getZ = function() return 0 end q.getX, q.getY = function() return q.x end, function() return q.y end q.isDead = function() return q.dead == true end q.getCurrentSquare = function() return sq(q.x, q.y) end zeds[#zeds + 1] = q return q end
G.zombieNear = function(_, _, x, y, r) for _, q in ipairs(zeds) do if not q.gone and HN.dist2(x, y, q.x, q.y) <= (r or 10) ^ 2 then return true end end return false end
HN.Stand.release = function(id, st) st.part = nil end
HN.Weather.ON = false
local weapon = {}
Fi.weapon = function(id) return weapon[id] end
HN.Pressure.carries = function(rec) return rec.can or 3 end
local function someone(t)
    local r = person(t)
    r.x, r.y, r.home = t.x or 102, t.y or 102, t.home or { b = "h", x = 102, y = 102, z = 0, q = 30 }
    if t.home == false then r.home = nil end
    r.nd = { at = 1e9, h = 0, t = 0, f = 0 }
    weapon[r.id] = t.bare == nil and { gun = t.gun } or nil
    local vars = {}
    local b = { vars = vars, getX = function() return r.x + 0.5 end, getY = function() return r.y + 0.5 end, getZ = function() return 0 end, getCurrentSquare = function() return sq(r.x, r.y) end, setVariable = function(_, k, v) vars[k] = v end,
        getVariableBoolean = function() return true end, faceLocationF = function() end, setPrimaryHandItem = function() end, setSecondaryHandItem = function() end, getItemVisuals = function() return list({}) end,
        isOnFire = function() return vars.burning == true end, StopBurning = function() vars.burning = nil end,
        getEmitter = function() return { playSound = function() return 1 end, stopOrTriggerSound = function() end, isPlaying = function() return true end } end }
    if not t.far then HN.RT.bodies[r.id] = b end
    return r, b, HN.RT.walkState(r.id)
end
local function clean() for id in pairs(HN.RT.bodies) do HN.RT.bodies[id] = nil end for id in pairs(recs) do recs[id] = nil end zeds, said = {}, {} C.reset() B.reset() end
local now = 1000000
HN.now = function() return now end
local goal = G.byName
HN.Party.of = function() return nil end

---------------------------------------------------------------------------
-- clearing
---------------------------------------------------------------------------
do
    local r, b, st = someone({ pe = { nerve = 50, caution = 50 } })
    local function score() return C.score(r, st, HN.Places.now(), r.x, r.y) end
    expect(score() == 0, "nothing seen: nobody goes out")
    zed(110, 110) zed(112, 110)
    zed(160, 160)
    C.step(now)
    expect(C.land.h ~= nil and C.land.h.n == 2, "two seen on the land, the one further off is not theirs")
    expect(score() > G.CARRY_ON and score() < 30, "by day an ordinary person goes for them, but eats first (" .. score() .. ")")
    hours = hours + 12
    C.land.h.at = HN.Places.now()
    expect(score() == 0, "not at night")
    hours = hours - 12
    C.land.h.at = HN.Places.now()
    weapon[r.id] = nil
    expect(score() == 0, "not with bare hands")
    weapon[r.id] = { gun = true }
    expect(score() == 0, "nor with only a gun: it would call more")
    weapon[r.id] = {}
    r.pe = { nerve = 20, caution = 80 }
    expect(score() == 0, "a careful, nervous one stays in")
    r.pe = { nerve = 50, caution = 50 }
    r.party = { w = "you" }
    expect(score() == 0, "somebody who travels with you does not go off")
    r.party = nil
    -- the outing
    local g = { name = "cull", goal = goal.cull }
    st.goal = g
    local text = C.own(b, r, st, g, now)
    expect(text == nil and C.out.h ~= nil and #C.out.h.list == 1 and st.part ~= nil and st.part.k == "mates", "one is enough for two: out, and at the nearest")
    expect(HN.Order.guns(r, st) == "no", "no guns out there")
    local first = st.part.z
    now = now + 1000
    C.step(now)
    expect(st.part.seen == now, "they keep at it")
    first.dead = true
    now = now + 1000
    C.step(now)
    expect(st.part == nil and C.out.h.killed == 1, "one down")
    first.gone = true
    C.own(b, r, st, g, now)
    expect(st.part ~= nil and st.part.z ~= first, "the next")
    now = now + C.EACH_MS + 1
    C.step(now)
    local stuck = zeds[2]
    expect(st.part == nil and C.skip[stuck] ~= nil and C.see(r, st, b, now) == 0, "one they can not get at is left alone, and no reason to go out again")
    for _ = 1, 30 do now = now + 1000 text = C.own(b, r, st, g, now) if text ~= nil then break end end
    expect(text ~= nil and C.out.h == nil and C.land.h == nil and r.gNo.cull > HN.Places.now() and said[#said] ~= "culldone", "round the house, nothing left they can do: done, but not called clear (" .. tostring(text) .. ")")
    expect(HN.Order.guns(r, st) == nil, "guns are theirs again")
    clean()
end
do -- together
    local a, ab, as = someone({ can = 1.5 })
    local c, cb, cs = someone({ can = 1.5 })
    local d = someone({ can = 1.5, pe = { nerve = 10, caution = 90 } })
    local s = someone({ can = 9, home = { b = "other", x = 102, y = 102, z = 0 } })
    for i = 1, 4 do zed(112 + i, 110) end
    C.step(now)
    expect(C.land.h.who[c.id] and C.land.h.who[a.id], "who is near is told")
    local g = { name = "cull", goal = goal.cull }
    as.goal = g
    C.own(ab, a, as, g, now)
    local o = C.out.h
    expect(o ~= nil and #o.list == 2 and o.ids[c.id] and not o.ids[d.id] and not o.ids[s.id], "four are too many for one: another who lives there comes; not the timid one, and no stranger")
    expect(C.score(c, cs, HN.Places.now(), c.x, c.y) == C.CALLED and said[1] == "cullus", "asked along")
    local g2 = { name = "cull", goal = goal.cull }
    cs.goal = g2
    C.own(cb, c, cs, g2, now)
    expect(as.part ~= nil and cs.part ~= nil and as.part.z ~= cs.part.z, "each takes another one")
    as.part, cs.part = nil, nil
    for i = 1, 12 do zed(104 + i / 4, 106) end
    local text = C.own(ab, a, as, g, now)
    expect(text ~= nil and C.out.h == nil and string.find(text, "too many", 1, true) ~= nil, "more turn up than they came for: back (" .. tostring(text) .. ")")
    a.gNo, c.gNo = nil, nil
    expect(C.score(c, cs, HN.Places.now(), c.x, c.y) == 0, "and the others do not go out after them one by one")
    C.land.h = nil
    C.notice(a, as, ab, now)
    as.goal = { name = "cull", goal = goal.cull }
    text = C.own(ab, a, as, as.goal, now)
    expect(C.out.h == nil and string.find(tostring(text), "too many", 1, true) ~= nil and said[#said] == "cullmany", "too many for all of them: nobody goes")
    -- the count follows what they see
    zeds = {} zed(112, 110)
    C.land.h.nAt = HN.Places.now() - 61
    C.notice(a, as, ab, now)
    expect(C.land.h.n == 1, "fewer seen for an hour: fewer")
    -- running ends it for all
    zeds = {}
    zed(112, 110)
    C.land.h, a.gNo = nil, nil
    C.notice(a, as, ab, now)
    as.goal = { name = "cull", goal = goal.cull }
    C.own(ab, a, as, as.goal, now)
    as.partNo = now + 8000
    C.step(now)
    expect(C.out.h ~= nil, "to catch their breath is not to run")
    expect(Fl.leaveHook(ab, a, as, now, 9, false) == Fi.STAND_RADIUS, "and one zombie is no reason to leave")
    -- two houses at once
    local q, qb, qs = someone({ home = { b = "h2", x = 102, y = 102, z = 0 } })
    C.land.h2 = { n = 1, x = 110, y = 110, at = HN.Places.now(), nAt = HN.Places.now(), who = { [q.id] = true } }
    qs.goal = { name = "cull", goal = goal.cull }
    C.own(qb, q, qs, qs.goal, now)
    if qs.part == nil then qs.part = { k = "mates", z = zeds[1], seen = now, at = now, cull = true } end
    now = now + 1000
    C.step(now)
    expect(qs.part.seen == now and (as.part == nil or as.part.seen == now), "two houses out at once: both are looked after")
    C.finish("h2", "test")
    -- somebody who left comes back whole
    C.out.h.left[a.id] = true
    as.part = nil
    C.own(ab, a, as, as.goal, now)
    expect(C.at(a) ~= nil, "back from a drink, they are one of them again")
    as.part, as.fleeing = nil, true
    C.step(now)
    expect(C.out.h == nil and C.land.h ~= nil, "one of them runs: it is over, and the dead are still known of")
    as.fleeing = nil
    clean()
end
do -- hurt
    local r, b, st = someone({})
    zed(110, 110)
    C.step(now)
    local g = { name = "cull", goal = goal.cull }
    st.goal = g
    C.own(b, r, st, g, now)
    st.part = nil
    He.overall = function() return 50 end
    expect(string.find(tostring(C.own(b, r, st, g, now)), "can't go on", 1, true) ~= nil and C.out.h == nil, "hurt, they come back")
    He.overall = function() return 100 end
    clean()
end
do -- far away
    local r = someone({ far = true })
    HN.Paper.atHome = function() return true end
    HN.Happen.thick = function() return 1 end
    HN.Happen.might = function() return 5 end
    r.inv = { { t = "b", d = "bat", w = 1, wd = 1 } }
    ZombRand = function(n) return n == 10000 and 5000 or 0 end
    local n = C.paper(r.id)
    expect(n ~= nil and n >= 1 and r.culled ~= nil, "far away, at ten, they clear round the house (" .. tostring(n) .. ")")
    expect(near(HN.Happen.riskHook(r, 102, 102, 0.1), 0.05) and near(HN.Happen.riskHook(r, 300, 102, 0.1), 0.1), "home is half as dangerous for a day; the road is not")
    r.inv = {}
    expect(C.paper(r.id) == nil, "not with bare hands")
    ZombRand = function(a, c) if c ~= nil then return a end return 0 end
    clean()
end

---------------------------------------------------------------------------
-- burying
---------------------------------------------------------------------------
W.items["Base.Shovel"] = { class = "Thing", tag = "DIG_GRAVE", kg = 2 }
W.items["Base.Rifle"] = { class = "Thing", kg = 3 }
ItemTag = setmetatable({}, { __index = function(_, k) return k end })
Fishing, SFarmingSystem = nil, nil
local function half(s, kind, north) local md = { spriteType = kind, corpses = 0, filled = false } return { getName = function() return "EmptyGraves" end, getModData = function() return md end, getSquare = function() return s end, getNorth = function() return north end } end
ISEmptyGraves = { shovelledFloorCanDig = function() return true end }
ISEmptyGraves.isGraveFilledIn = function(g) return g.getModData().filled end
function ISEmptyGraves:new() return { setInfo = function(_, s, north, sprite, _, kind) s.special[#s.special + 1] = half(s, kind, north) s.special[#s.special].sprite = sprite end } end
GraveHelper = { updateGrave = function(g) g.getModData().corpses = g.getModData().corpses + 1 end }
ISFillGrave = { changeSprite = function(_, s) for _, g in ipairs(s.special) do g.getModData().filled = true end end }
W.items["Base.Shovel"].class = "Thing"
getSpecificPlayer = function() return nil end
getWorld = function() return { getCell = function() return {} end, isHydroPowerOn = function() return true end } end
local function corpse(id, x, y, skin)
    local d = { md = {}, items = { W.make("Base.Rifle", W.items["Base.Rifle"]), W.make("Base.Tshirt", W.items["Base.Tshirt"]) }, x = x + 0.5, y = y + 0.5 }
    d.getX, d.getY, d.getSquare, d.isAnimal = function() return d.x end, function() return d.y end, function() return d.current end, function() return false end
    d.setX, d.setY, d.setZ, d.setCurrent, d.setSquare, d.invalidateRenderChunkLevel = function(_, v) d.x = v end, function(_, v) d.y = v end, function() end, function(_, v) d.current = v end, function(_, v) d.square = v end, function() end
    d.hasModData, d.getModData = function() return next(d.md) ~= nil end, function() return d.md end
    d.getHumanVisual = function() return { getSkinTexture = function() return skin end, getHairModel = function() return "Bald" end } end
    d.isZombie, d.getDeathTime = function() return not d.person end, function() return d.died or 0 end
    d.getContainer = function() return { getItems = function() return list(d.items) end, DoRemoveItem = function(_, i) for k = #d.items, 1, -1 do if d.items[k] == i then table.remove(d.items, k) end end end } end
    d.current, d.square = sq(x, y), sq(x, y)
    sq(x, y):addCorpse(d)
    return d
end
do
    local r, b, st = someone({})
    local f, fb, fst = someone({ x = 104, y = 104 })
    local x, xb, xst = someone({ home = { b = "other", x = 102, y = 102, z = 0 } })
    local late = { id = "late", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", hh = "hh1", home = r.home }
    B.fell(late, 130.4, 102.2, 0)
    local dead = corpse("late", 131, 102, "MaleBody01")
    corpse("z", 130, 103, "zombie")
    r.gone = { { id = "late", name = "Tom Hale", close = true } }
    f.gone = { { id = "late", name = "Tom Hale" } }
    f.hh = "hh1"
    x.gone = { { id = "late", name = "Tom Hale" } }
    local e = B.dead()[1]
    expect(B.cares(r, e) and B.cares(f, e) and not B.cares(x, e), "a friend and somebody of the house care; one who only knew the name does not")
    local trust = HN.Bond.trust
    HN.Bond.trust = function(_, who) return who == "late" and -30 or 0 end
    expect(not B.cares(f, e), "nor somebody of the house who could not stand him")
    HN.Bond.trust = trust
    local function score() return B.score(r, st, HN.Places.now(), r.x, r.y) end
    r.inv = {}
    hours = hours + 1
    expect(score() == 0 and St == nil and HN.Stock.have(r).shovel == 0, "without a shovel they can not, and are short of one")
    expect(HN.Carry.wants(r, st, W.make("Base.Shovel", W.items["Base.Shovel"])) and not HN.Carry.wants(x, xst, W.make("Base.Shovel", W.items["Base.Shovel"])), "they would pick one up; the other would not")
    HN.Carry.put(r, HN.Carry.read(W.make("Base.Shovel", W.items["Base.Shovel"])))
    expect(r.inv[1].gv == true and score() > G.CARRY_ON and score() < 30, "with one they go (" .. score() .. ")")
    e.at = HN.Places.now() - 5
    expect(score() == 0, "not at once")
    e.at = HN.Places.now() - 100
    hours = hours + 12
    expect(score() == 0, "not at night")
    hours = hours - 12
    e.at = HN.Places.now() - 100
    expect(B.keeps(dead), "whoever clears bodies away is told to leave this one")
    expect(not B.keeps(sq(130, 103).dead[1]), "and may have the zombie beside it")
    -- all of it
    local g = { name = "bury", goal = goal.bury }
    st.goal = g
    local text, seenDrag, stood = nil, false, false
    local g2 = { name = "mourn", goal = goal.mourn }
    for _ = 1, 200 do
        now = now + 1000
        text = goal.bury.own(b, r, st, g, now)
        for _ = 1, 4 do B.pull(now) now = now + 250 end
        if B.drag[r.id] ~= nil then seenDrag = true end
        if goal.mourn.score(f, fst, HN.Places.now(), f.x, f.y) > 0 then fst.goal = g2 goal.mourn.own(fb, f, fst, g2, now) stood = stood or g2.stood end
        if text ~= nil then break end
    end
    expect(string.find(tostring(text), "has buried Tom Hale", 1, true) ~= nil and seenDrag, "dug, dragged, laid in, filled (" .. tostring(text) .. ")")
    local gr = B.graves()[1]
    expect(gr ~= nil and gr.name == "Tom Hale" and #B.dead() == 0, "it is remembered as his, and he is no longer looked for")
    local h1, h2 = B.half(sq(gr.x, gr.y)), B.half(sq(gr.n and gr.x or gr.x - 1, gr.n and gr.y - 1 or gr.y))
    expect(h1 ~= nil and h2 ~= nil and h1.getModData().corpses == 1 and h1.getModData().filled and h2.getModData().filled, "a real grave, both halves, one in it, filled in")
    local copies = 0
    for _, s in pairs(grid) do for _, d in ipairs(s.dead) do if d == dead then copies = copies + 1 end end end
    expect(copies == 0 and #sq(130, 103).dead == 1, "the body is in it; the zombie still lies where it was")
    local d = math.max(math.abs(gr.x - 102), math.abs(gr.y - 102))
    expect(d >= B.NEAR and d <= B.FAR, "near home, not against the wall (" .. d .. ")")
    local things = 0
    for _, s in pairs(grid) do things = things + #s.things end
    expect(things == 1 and #dead.items == 1, "the rifle lies beside it, the shirt went with him")
    expect(stood and said[#said] ~= nil and r.mo ~= nil and r.mo.buried ~= nil, "somebody came and stood there, and it is remembered")
    goal.mourn.own(fb, f, fst, g2, now)
    -- the next beside it
    B.fell({ id = "late2", first = "Ann", last = "Hale", skin = "F", hair = "Bald", home = r.home }, 130, 102, 0)
    local site = B.site(r, B.dead()[1])
    expect(site ~= nil and HN.dist2(site.x, site.y, gr.x, gr.y) <= 18, "the next one lies beside the first")
    -- gone
    r.gone[2], r.gNo = { id = "late2", close = true }, nil
    B.dead()[1].at = HN.Places.now() - 100
    g = { name = "bury", goal = goal.bury }
    text = goal.bury.own(b, r, st, g, now)
    expect(#B.dead() == 0 and text ~= nil, "a body that is no longer there is let go of (" .. tostring(text) .. ")")
    -- broken off
    local late3 = { id = "late3", first = "Bo", last = "Hale", skin = "S3", hair = "Bald", home = r.home }
    B.fell(late3, 120, 102, 0)
    local d3 = corpse("late3", 120, 102, "S3")
    r.gone[3], r.gNo = { id = "late3", close = true }, nil
    B.dead()[1].at = HN.Places.now() - 100
    g = { name = "bury", goal = goal.bury }
    for _ = 1, 100 do now = now + 1000 goal.bury.own(b, r, st, g, now) if B.drag[r.id] ~= nil then break end end
    local dug = B.count.dug
    G.stopUse(g)
    expect(next(B.drag) == nil and #d3.current.dead == 1, "a fright: they let go, and the body lies there")
    zed(r.x + 3, r.y)
    text = goal.bury.own(b, r, st, g, now)
    expect(string.find(tostring(text), "zombie", 1, true) ~= nil and B.dead()[1].g ~= nil, "a zombie about: later, and the grave stays dug")
    zeds, r.gNo = {}, nil
    g = { name = "bury", goal = goal.bury }
    for _ = 1, 100 do now = now + 1000 text = goal.bury.own(b, r, st, g, now) if text ~= nil then break end end
    expect(string.find(tostring(text), "has buried Bo", 1, true) ~= nil and B.count.dug == dug, "later they go on where they were, with the same grave")
    -- with you
    r.party = { w = "you" }
    HN.Party.moving, HN.Party.front = function() return true end, function() return b end
    expect(G.mayHook(r, st, goal.bury) == false, "you walk on: they come with you")
    HN.Party.moving, HN.Party.front = function() return false end, function() return b end
    expect(G.mayHook(r, st, goal.bury) == true, "you stay: they may")
    r.party = nil
    B.fell({ id = "old", first = "O", last = "O" }, 1, 1, 0)
    B.dead()[1].at = HN.Places.now() - 5 * 1440
    B.tidy()
    expect(#B.dead() == 0, "after four days they let it be")
    -- somebody at the grave when the one who dug is gone
    B.fell({ id = "late4", first = "Cy", last = "Hale", skin = "S4", hair = "Bald", hh = "hh1", home = r.home }, 121, 102, 0)
    f.gone = { { id = "late4", close = true } }
    f.gNo = nil
    st.goal = { name = "bury" }
    B.now.late4 = { x = 121, y = 102, by = r.id }
    expect(goal.mourn.score(f, fst, HN.Places.now(), f.x, f.y) == B.MOURN, "while somebody is at it, they come")
    st.goal = nil
    expect(goal.mourn.score(f, fst, HN.Places.now(), f.x, f.y) == 0 and B.now.late4 == nil, "whoever dug it is gone: nobody stands there for ever")
    -- a car on the lawn, a grave you filled
    for x = 80, 125 do for y = 80, 125 do sq(x, y).car = true end end
    expect(B.site(r, B.dead()[1]) == nil, "no grave under a car")
    clean()
end
do -- far away
    local r = someone({ far = true })
    r.gone = { { id = "gone1", close = true } }
    HN.Trace.add({ k = "body", x = 140, y = 102, z = 0, at = HN.Places.now() - 300, wn = "Lee Hale", rec = { id = "gone1", inv = { { t = "Base.Rifle", d = "rifle", w = 3 } } } })
    expect(B.paper(r.id) == true and #HN.Trace.list() == 1 and HN.Trace.list()[1].k == "grave", "far away the body becomes a grave")
    local n = #B.graves()
    for _, s in pairs(grid) do s.things = {} s.car = nil end
    expect(HN.Trace.MAKE.grave(HN.Trace.list()[1]) and #B.graves() == n + 1 and B.half(sq(B.graves()[n + 1].x, B.graves()[n + 1].y)).getModData().filled, "and is there when you come by")
    local th = 0
    for _, s in pairs(grid) do th = th + #s.things end
    expect(th == 1, "with what they had on them beside it")
    clean()
end
---------------------------------------------------------------------------
-- piling and burning
---------------------------------------------------------------------------
IsoFlagType.burning, IsoFlagType.vegitation, IsoFlagType.burntOut = "burning", "vegitation", "burntOut"
W.items["Base.Jerry"] = { class = "Thing", kg = 1 }
W.items["Base.Pail"] = { class = "Thing", kg = 1 }
W.items["Base.Lighter"] = { class = "Thing", tag = "START_FIRE", uses = 5, kg = 0.1 }
do local cm = getClimateManager() cm.getWindAngleRadians = function() return 0 end getClimateManager = function() return cm end end
local started = {}
IsoFireManager = { StartFire = function(_, s, ignite, e, life) started[#started + 1] = { s = s, ignite = ignite, e = e, life = life } if not W.nofire then s.fire = true end end }
do
    local Y = HN.Pyre
    local pile, burn, watch, away = goal.pile, goal.burn, goal.firewatch, goal.fromfire
    local function wipe() for k in pairs(grid) do grid[k] = nil end roots.pyres, roots.graves, roots.unburied = nil, nil, nil Y.reset() started = {} end
    wipe()
    local h, sent = hours, nil
    HN.Walk.go = function(_, w, _, x, y) if w.x < 130 then sent = { x, y } end return true end
    -- the place
    expect(Y.safe(120, 102), "open grass: safe")
    sq(124, 102).tree = true
    expect(not Y.safe(120, 102), "a tree four tiles off: not")
    sq(124, 102).tree = nil
    sq(122, 104).paved = true
    expect(not Y.safe(120, 102), "paving near it, which fire creeps along: not")
    sq(122, 104).paved = nil
    sq(122, 104).floor = "blends_natural_01_64"
    expect(not Y.safe(120, 102), "nor dirt, which fire runs over just the same")
    sq(122, 104).floor = nil
    sq(122, 104).vegitation = true
    expect(not Y.safe(120, 102), "tall grass or a bush feeds it: not")
    sq(122, 104).vegitation = nil
    sq(123, 104).vegitation, sq(124, 104).paved = true, true
    expect(Y.safe(120, 102), "but three and four tiles off it gets to neither")
    sq(123, 104).vegitation, sq(124, 104).paved = nil, nil
    sq(123, 104).floor = "fencing_burnt_01_24"
    expect(not Y.safe(120, 102), "burnt ground a body was laid on: not")
    sq(123, 104).burntOut, sq(120, 102).floor = true, "fencing_burnt_01_29"
    expect(Y.safe(120, 102), "but burnt out, and the old pile itself: safe again")
    sq(123, 104).floor, sq(120, 102).floor = nil, nil
    sq(126, 102).car = true
    expect(not Y.safe(120, 102), "a car six tiles off: not")
    sq(126, 102).car = nil
    expect(not Y.safe(109, 102), "a house five tiles off: not")
    -- the game's own sums (IsoFire) on gardens laid out by chance: from a place that is called safe, does it ever
    -- get to a floor it runs on over, or to plants? And from those that are not: how often?
    do
        math.randomseed(7)
        local function run(x0, y0)
            local function ask(s) if s.floor ~= nil then return 0 end return 35 end
            local function start(s, e) return { s = s, e = e - ask(s) + (s.vegitation and 50 or 0) } end
            local lit, list = { [sq(x0, y0)] = true }, { start(sq(x0, y0), 100) }
            local i = 1
            while i <= #list and #list < 60 do
                local f = list[i]
                for _ = 1, 24 do
                    local s = sq(f.s.getX() + math.random(-1, 1), f.s.getY() + math.random(-1, 1))
                    if not lit[s] and not s.burntOut and f.e >= ask(s) then
                        f.e = f.e - ask(s)
                        lit[s], list[#list + 1] = true, start(s, f.e)
                        if s.vegitation or s.floor == "blends_natural_01_64" then return true end
                    end
                end
                i = i + 1
            end
            return false
        end
        local safe, bad, other, ran = 0, 0, 0, 0
        for n = 1, 1500 do
            wipe()
            for _ = 1, math.random(1, 4) do
                local s = sq(120 + math.random(-5, 5), 102 + math.random(-5, 5))
                if s ~= sq(120, 102) then if math.random(2) == 1 then s.vegitation = true else s.floor = "blends_natural_01_64" end end
            end
            if n % 2 == 0 then sq(120, 102).floor = "fencing_burnt_01_24" end
            local ok = Y.safe(120, 102)
            local got = run(120, 102)
            if ok then safe = safe + 1 if got then bad = bad + 1 end else other = other + 1 if got then ran = ran + 1 end end
        end
        wipe()
        expect(safe > 100 and bad == 0 and ran > 20, "played out by the game's sums: " .. bad .. " of " .. safe .. " safe places let it get away, " .. ran .. " of the " .. other .. " refused")
    end
    sq(121, 102).getWorldObjects = function() return list({ 1 }) end
    expect(not Y.safe(120, 102), "something lying there: not")
    wipe()
    -- finding them
    local r, b, st = someone({})
    local f, fb, fst = someone({ x = 103, y = 103 })
    local own = corpse("own", 112, 100, "MaleBody01")
    own.md.HNDead = "own"
    local fresh = corpse("fresh", 113, 100, "z")
    fresh.died = hours - 1
    local you = corpse("you", 114, 100, "z")
    you.person = true
    for i = 1, 3 do corpse("z" .. i, 110 + i, 108, "z") end
    corpse("far", 160, 108, "z")
    local scans = 0
    for _ = 1, 40 do now = now + 1000 Y.step(now) scans = scans + 1 if Y.seen.h.at ~= nil then break end end
    expect(#Y.seen.h.list == 3 and scans >= 10 and scans <= 14, "a few squares a second: three found; not a survivor, a player, a fresh one or one far off (" .. #Y.seen.h.list .. " in " .. scans .. " s)")
    local function score(g, who, wst) return g.score(who, wst, HN.Places.now(), who.x, who.y) end
    expect(score(pile, r, st) > G.CARRY_ON and score(pile, r, st) < 30, "by day somebody sees to them")
    st.goal, fst.goal = { name = "pile" }, { name = "pile" }
    local c2, _, c2st = someone({ x = 101, y = 101 })
    expect(score(pile, c2, c2st) == 0, "two are enough")
    fst.goal = nil
    recs[c2.id], HN.RT.bodies[c2.id] = nil, nil
    -- the last one, on its way
    local l0 = Y.seen.h.list
    Y.seen.h.list, st.goal = {}, { name = "pile", q = { x = 1, y = 1 } }
    expect(score(pile, r, st) > G.CARRY_ON, "nothing left on the list, but one they are after: they see it through")
    st.goal, B.drag[r.id] = { name = "pile" }, {}
    expect(score(pile, r, st) > G.CARRY_ON, "or have hold of")
    B.drag[r.id] = nil
    expect(score(pile, r, st) == 0, "neither: it is done")
    Y.seen.h.list = l0
    -- carrying
    local g = { name = "pile", goal = pile }
    st.goal = g
    local text = pile.own(b, r, st, g, now)
    expect(text ~= nil and string.find(text, "thinks about", 1, true) ~= nil and Y.finding.h ~= nil and roots.pyres.h == nil, "no place yet: it is looked for, and they go on with something else meanwhile (" .. tostring(text) .. ")")
    r.gNo = nil
    expect(score(pile, r, st) == 0, "until it is found nobody carries")
    local goes = 0
    while Y.finding.h ~= nil and goes < 400 do Y.search("h") goes = goes + 1 end
    expect(roots.pyres.h ~= nil and roots.pyres.h.x ~= nil and score(pile, r, st) > 0, "found, after " .. goes .. " looks: now they carry")
    text = nil
    for _ = 1, 100 do now = now + 1000 text = pile.own(b, r, st, g, now) for _ = 1, 4 do B.pull(now) now = now + 250 end if text ~= nil then break end end
    local p = roots.pyres.h
    expect(text ~= nil and p.n == 3 and #sq(p.x, p.y).dead == 3, "all three on one square (" .. tostring(text) .. ")")
    local copies = 0
    for _, s in pairs(grid) do copies = copies + #s.dead end
    expect(copies == 7 and Y.safe(p.x, p.y), "and none anywhere else; the place is safe")
    -- lighting it: what it takes
    st.goal, r.inv = nil, { { t = "Base.Lighter", d = "lighter", w = 0.1, lt = true, u = 5 } }
    expect(score(burn, r, st) == 0, "without petrol it lies there")
    C.land.h = nil
    r.inv = { { t = "Base.Jerry", d = "can", w = 1, ft = "Petrol", fl = 0.5, fc = 5 }, { t = "Base.Lighter", d = "lighter", w = 0.1, lt = true, u = 5 } }
    expect(score(burn, r, st) > G.CARRY_ON, "with petrol and a light")
    expect(score(burn, r, st) > HN.Forage.CALM * 0.6 + G.KEEP and score(burn, r, st) < G.SCORES.eat[1], "before going on foraging, not before a meal")
    g = { name = "burn", goal = burn }
    st.goal = g
    now = now + 1000
    text = burn.own(b, r, st, g, now)
    expect(string.find(tostring(text), "water", 1, true) ~= nil and #started == 0, "nobody has water: no fire (" .. tostring(text) .. ")")
    f.inv = { { t = "Base.Pail", d = "pail", w = 1, ft = "Water", fl = 5, fc = 10 } }
    r.gNo = nil
    g = { name = "burn", goal = burn }
    st.goal = g
    text = burn.own(b, r, st, g, now)
    expect(text == nil and Y.watch.h.id == f.id and score(watch, f, fst) == Y.SCORE.ready, "the other has: they are asked to stand by")
    for _ = 1, 20 do now = now + 1000 burn.own(b, r, st, g, now) end
    expect(#started == 0, "and it waits for them")
    local g2 = { name = "firewatch", goal = watch }
    fst.goal = g2
    for _ = 1, 6 do now = now + 1000 watch.own(fb, f, fst, g2, now) end
    expect(Y.watch.h.ready == true and HN.dist2(f.x, f.y, p.x, p.y) >= 9, "at their post, clear of it, water in hand")
    local tree = sq(p.x + 2, p.y)
    tree.tree = true
    r.gNo = nil
    local w0 = Y.watch.h
    text = nil
    for _ = 1, 10 do now = now + 1000 text = burn.own(b, r, st, g, now) if text ~= nil then break end end
    expect(#started == 0 and string.find(tostring(text), "could catch", 1, true) ~= nil, "looked at again before it is lit (" .. tostring(text) .. ")")
    tree.tree = nil
    r.gNo, Y.watch.h = nil, w0
    w0.since = now
    g = { name = "burn", goal = burn }
    st.goal = g
    for _ = 1, 10 do now = now + 1000 text = burn.own(b, r, st, g, now) if g.till ~= nil then break end end
    local ox, oy = f.x, f.y
    f.x, f.y = p.x + 1, p.y
    for _ = 1, 8 do now = now + 1000 text = burn.own(b, r, st, g, now) end
    expect(#started == 0 and text == nil, "somebody stands right by it: it waits")
    f.x, f.y = ox, oy
    for _ = 1, 20 do now = now + 1000 text = burn.own(b, r, st, g, now) if text ~= nil then break end end
    expect(#started == 1 and started[1].ignite == true and started[1].e == 100 and started[1].life == 700 and p.lit ~= nil, "lit as the game lights a body, one fire for all three (" .. tostring(text) .. ")")
    expect(near(r.inv[1].fl, 0.4) and r.inv[2].u == 4, "a tenth of a litre and one use of the lighter")
    Y.seen.h.list, r.gNo = { { x = 111, y = 108 } }, nil
    expect(score(watch, f, fst) == Y.SCORE.watch and score(pile, r, st) == 0, "now the watch comes before all else, and nobody carries more to it")
    -- it catches
    local spark = sq(p.x + 1, p.y)
    spark.fire = true
    for _ = 1, 12 do now = now + 500 watch.own(fb, f, fst, g2, now) end
    expect(not spark.fire and near(f.inv[1].fl, 4) and sq(p.x, p.y).fire, "what catches beside it is put out with a litre; the pile burns on")
    -- too much for one
    -- it got away, with a gap behind it
    sq(p.x + 6, p.y).fire = true
    sq(p.x + 4, p.y).fire = true
    local _, off = Y.look(p)
    sq(p.x + 4, p.y).fire = nil
    local _, off2 = Y.look(p)
    expect(#off == 2 and #off2 == 1, "a fire that got away is still seen when what lay between has burnt out")
    sq(p.x + 6, p.y).fire = nil
    r.inv[3] = { t = "Base.Pail", d = "pail", w = 1, ft = "Water", fl = 3, fc = 10 }
    for i = 2, 4 do sq(p.x + 1, p.y + i - 3).fire = true end
    now = now + 500
    watch.own(fb, f, fst, g2, now)
    expect(Y.watch.h.help == r.id and said[#said] == "firehelp" and score(watch, r, st) == Y.SCORE.watch, "three squares: another with water is called")
    -- the watch falls
    fst.down = true
    now = now + 1000
    Y.step(now)
    expect(Y.watch.h.id == r.id, "the watch is down: somebody else takes over")
    fst.down = nil
    Y.watch.h.id = f.id
    -- out of hand
    for dx = -2, 2 do for dy = 2, 4 do sq(p.x + dx, p.y + dy).fire = true end end
    text = watch.own(fb, f, fst, g2, now)
    expect(string.find(tostring(text), "out of hand", 1, true) ~= nil and score(away, f, fst) == Y.SCORE.away, "too much: they run")
    local ga = { name = "fromfire", goal = away }
    away.own(fb, f, fst, ga, now)
    expect(HN.dist2(f.x, f.y, p.x, p.y) >= 300, "well away from it")
    -- somebody caught fire near it
    Y.lost = {}
    b.vars.burning, r.x, r.y, r.goalX = true, p.x + 1, p.y, nil
    sent = nil
    now = now + 1000
    Y.step(now)
    expect(not b.vars.burning and sent ~= nil and HN.dist2(sent[1], sent[2], p.x, p.y) >= 9, "whoever catches fire is put out, and steps well back")
    -- you go off
    getSpecificPlayer = function() return { getX = function() return p.x + 60 end, getY = function() return p.y end, isDraggingCorpse = function() return false end } end
    now = now + 1000
    Y.step(now)
    local fires = 0
    for _, s in pairs(grid) do if s.fire then fires = fires + 1 end end
    expect(fires == 0 and p.lit == nil, "you go off: it is put out before the ground is put away")
    getSpecificPlayer = function() return nil end
    -- after a save
    Y.light(p, { { p.x, p.y, 1 } })
    Y.reset()
    getTimestampMs = function() return 77 end
    Y.reset()
    f.x, f.y = 103, 103
    p.litMs, p.session = now - 500000, 1 -- (the old game's clock)
    now = now + 5000
    Y.step(now)
    expect(p.lit ~= nil and Y.watch.h ~= nil, "loaded again while it burns: somebody goes to stand by")
    now = now + Y.LONGEST_MS + 1
    Y.step(now)
    expect(p.lit == nil and not sq(p.x, p.y).fire, "and it does not burn for ever")
    -- burnt out
    Y.light(p, { { p.x, p.y, 1 } })
    p.litMs, p.session = now, Y.session
    Y.watch.h = { id = f.id, lighter = r.id, ready = true }
    sq(p.x, p.y).fire, sq(p.x, p.y).dead = nil, {}
    g2 = { name = "firewatch", goal = watch }
    text = watch.own(fb, f, fst, g2, now + 4000)
    expect(string.find(tostring(text), "seen the fire out", 1, true) ~= nil and p.lit == nil and p.n == 0 and Y.watch.h == nil, "burnt out: the watch goes home, and the place is free again")
    -- a world without fire
    W.nofire = true
    expect(Y.light(p, { { p.x, p.y, 1 } }) == false and p.lit == nil, "where the world lets nothing burn, nothing is noted as burning")
    W.nofire = nil
    -- somebody on the pile who is not to be burnt
    for i = 1, 3 do corpse("q" .. i, p.x, p.y, "z") end
    expect(Y.ready(r, p) ~= nil, "three again: ready")
    corpse("beside", p.x + 2, p.y, "z")
    local _, why = Y.ready(r, p)
    expect(string.find(tostring(why), "beside", 1, true) ~= nil, "not while a body lies right beside it")
    sq(p.x + 2, p.y).dead = {}
    corpse("own2", p.x, p.y, "s").md.HNDead = "own2"
    expect(Y.ready(r, p) == nil, "but not with a survivor among them")
    -- a zombie beside it: they look round again at once
    sq(p.x, p.y).dead = {}
    for i = 1, 3 do corpse("v" .. i, p.x, p.y, "z") end
    corpse("beside2", p.x + 2, p.y, "z")
    p.n, r.gNo, Y.watch.h, Y.seen.h = 3, nil, nil, { list = {}, i = 0, at = HN.Places.now() }
    burn.own(b, r, st, { name = "burn", goal = burn }, now)
    expect(Y.seen.h.at == nil and r.gNo.burn - HN.Places.now() <= 60, "a body beside it: looked for at once, and burnt within the hour")
    sq(p.x + 2, p.y).dead, p.bad = {}, nil
    -- a car is parked by the empty place
    sq(p.x, p.y).dead, p.n, p.seen = {}, 0, nil
    sq(p.x + 3, p.y).car = true
    local p2 = Y.place(r)
    while Y.finding.h ~= nil do Y.search("h") p2 = Y.place(r) end
    expect(p2 ~= nil and p2 ~= p and Y.safe(p2.x, p2.y), "something stands by the empty place now: another one")
    -- and by a full one
    sq(p.x + 3, p.y).car = nil
    for i = 1, 3 do corpse("w" .. i, p2.x, p2.y, "z") end
    p2.n = 3
    sq(p2.x, p2.y + 3).car = true
    for i = 1, Y.BAD do
        r.gNo, Y.watch.h = nil, nil
        burn.own(b, r, st, { name = "burn", goal = burn }, now)
    end
    expect(roots.pyres.h == nil, "refused three times for the place: it is given up")
    -- what a reader found (2026-12-25)
    local function round() -- one look round
        Y.seen = {}
        for _ = 1, 30 do now = now + 1000 if Y.scan(r) and Y.seen.h.at ~= nil then break end end
        return #Y.seen.h.list
    end
    wipe()
    roots.pyres = { h = { x = 112, y = 112, n = 9 }, other = { x = 90, y = 100, n = 2 } }
    corpse("t1", 90, 100, "z") corpse("t2", 91, 101, "z")
    expect(round() == 0 and roots.pyres.h.n == 0, "the pile of the house next door is left alone; and one's own is counted again")
    expect(Y.others(95, 104, "h", Y.WIDE) and not Y.others(98, 100, "h", Y.WIDE), "nor is a new one made right by it")
    corpse("t3", 113, 112, "z") corpse("t4", 112, 112, "z")
    expect(round() == 1 and roots.pyres.h.n == 1, "one that lies right beside the pile is fetched too")
    sq(113, 112).fire = true
    expect(round() == 0, "but none out of a fire")
    sq(113, 112).fire = nil
    -- you, as you walked after death
    local yz = { md = {} }
    yz.isReanimatedPlayer, yz.getModData = function() return yz.again == true end, function() return yz.md end
    Y.risen(yz)
    expect(yz.md.HNYou == nil, "any zombie: no note")
    yz.again = true
    Y.risen(yz)
    expect(yz.md.HNYou == true, "you, risen and killed again: a note on it")
    local yc = corpse("yc", 112, 112, "z")
    yc.md.HNYou = true
    expect(not Y.takes(yc) and select(2, Y.pile(roots.pyres.h)) == false, "so you are neither carried there nor burnt")
    sq(112, 112).dead, sq(113, 112).dead = {}, {}
    -- the water, the light
    for i = 1, 3 do corpse("u" .. i, 112, 112, "z") end
    p = roots.pyres.h
    p.n, Y.seen.h, Y.watch.h = 3, nil, nil
    r.gNo, f.gNo, r.x, r.y, f.x, f.y = nil, nil, 102, 102, 103, 103
    f.inv = { { t = "Base.Pail", d = "pail", w = 1, ft = "Water", fl = 1, fc = 1 }, { t = "Base.Pail", d = "pail", w = 1, ft = "Water", fl = 0.9, fc = 1 }, { t = "Base.Lighter", d = "lighter", w = 0.1, lt = true, u = 5 } }
    expect(Y.pick("h", r.id) == f, "a bottle and nine tenths of one are enough to stand by with")
    r.inv = { { t = "Base.Jerry", d = "can", w = 1, ft = "Petrol", fl = 0.5, fc = 5 } }
    st.goal, fst.goal = nil, nil
    expect(score(burn, r, st) > 0, "the petrol with one, the lighter with the other: lent")
    getSpecificPlayer = function() return { getX = function() return 162 end, getY = function() return 112 end, isDraggingCorpse = function() return false end } end
    expect(score(burn, r, st) == 0, "you fifty tiles off: not now, it would be put out at once")
    getSpecificPlayer = function() return nil end
    -- the watch leaves the post
    Y.watch.h = { id = f.id, lighter = r.id, since = now }
    g2 = { name = "firewatch", goal = watch }
    for _ = 1, 6 do now = now + 1000 watch.own(fb, f, fst, g2, now) end
    local was = Y.watch.h.ready
    watch.ownStop(g2)
    expect(was == true and Y.watch.h.ready == nil, "the watch goes to eat: nobody stands by until they are back")
    -- a dump that is gone
    p.dump = true
    round()
    expect(roots.pyres.h == nil, "your dump is gone: they find a place of their own again")
    -- what looking for a place costs where there is none. (A bit at a time: asked again until it is known.)
    local most, times = 0, 0
    local function place(who)
        most, times = 0, 0
        while true do
            local n0 = Y.looked
            local q, why = Y.place(who)
            if why == "looking" then Y.search(who.home.b) end
            most, times = math.max(most, Y.looked - n0), times + 1
            if why ~= "looking" or times > 400 then return q end
        end
    end
    wipe()
    for x = 60, 145, 7 do for y = 60, 145, 7 do sq(x, y).tree = true end end
    local asked, get = 0, getCell
    getCell = function() asked = asked + 1 return get() end
    local none = place(r)
    getCell = get
    expect(none == nil and asked < 8000, "a wood all round: found out without asking every square many times over (" .. asked .. ")")
    expect(most <= Y.LOOK + 220 and times <= 12, "and never much in one go (" .. most .. " squares at most, " .. times .. " times)")
    -- a dead person who is not theirs to burn lies where the pile would go
    wipe()
    local at = place(r)
    wipe()
    corpse("stranger", at.x + 2, at.y + 1, "s").person = true
    local at2 = place(r)
    expect(math.max(math.abs(at2.x - at.x - 2), math.abs(at2.y - at.y - 1)) > 3, "no pile is made beside a body nobody will carry off")
    -- nowhere safe
    wipe()
    for x = 62, 143 do for y = 62, 143 do sq(x, y).paved = true end end
    expect(place(r) == nil and roots.pyres.h.no ~= nil, "a street with no lawn: no pile, no fire")
    -- the nearest that will do, by asking every one of them (forty yards with trees and paving strewn about)
    local same = 0
    for k = 1, 40 do
        wipe()
        math.randomseed(k)
        for _ = 1, 60 do sq(math.random(70, 135), math.random(70, 135)).tree = true end
        for _ = 1, 30 do sq(math.random(70, 135), math.random(70, 135)).paved = true end
        local best, bestD = nil, nil
        for dx = -Y.TO, Y.TO do for dy = -Y.TO, Y.TO do
            local d = dx * dx + dy * dy
            if d >= Y.FROM * Y.FROM and d <= Y.TO * Y.TO and (bestD == nil or d < bestD) and Y.safe(r.home.x + dx, r.home.y + dy) then best, bestD = { x = r.home.x + dx, y = r.home.y + dy }, d end
        end end
        local q = place(r)
        if best == nil and q == nil or best ~= nil and q ~= nil and best.x == q.x and best.y == q.y then same = same + 1 end
    end
    expect(same == 40, "a bit at a time it finds the very place that asking all of them finds (" .. same .. " of 40)")
    hours = h
    wipe() clean()
end
for id in pairs(HN.disabled) do expect(false, "nothing was switched off on the way: " .. id) end
H.done()
