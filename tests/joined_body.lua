-- The body of tests/test_joined.lua.
local function S0()
    session({ Group = true, Commons = true })
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    return HN.Group, HN.Commons, HN.Store, HN.House, HN.Grudge
end
do
    local G, C, S, H2 = S0()
    local q1, q2, q3, q4 = person(nil, true), person(), person(nil, true), person()
    household(q1, q2) household(q3, q4) G.sync()
    for _ = 1, 3 do C.put(q1.grp, entry("Base.Apple")) end
    H2.moveIn(q2, q3.hh, "love", q3.id) G.sync()
    H.expect(q1.home.store ~= nil and #q1.home.store == 3 and #C.of(q3.grp) == 0, "somebody moves out to another house: what was put by stays with the one who stayed")
end
do
    local G, C, S, H2 = S0()
    local q1, q2 = person(nil, true), person()
    household(q1, q2) q1.party = { w = "player", at = 1, why = "love" } HN.Party.touch() G.sync()
    local g = G.get(q1.grp)
    local h1 = g.hh
    g.real = { entry("Base.Bandage"), entry("Base.Plank") } C.use(q1.grp, "Base.Plank", 1)
    hours(5) for _, r in ipairs({ q1, q2 }) do H2.leave(r, "t", true) end
    q1.home = { b = "NEW", x = q1.x, y = 40000, z = 0, q = 30, at = 1 } household(q1, q2) G.sync()
    H.expect(g.hh ~= h1 and #(g.real or {}) == 0 and (g.owe == nil or g.owe["Base.Plank"] == nil), "a new house: the old cupboard's list does not come along")
end
do
    local G, C, S, H2, Gr = S0()
    local a, b, c = person(nil, true), person(), person()
    household(a, b, c) G.sync()
    local x, gid = person(), a.grp
    Gr.add(a, x.id, 30, nil, { k = "struck", what = "blow" }) G.passOn(gid, G.now())
    local v0 = G.memory(gid, x.id)
    for _ = 1, 3 do
        H2.leave(c, "t", true)
        local n = person(nil, true)
        household(n, c) c.x = n.x G.sync() hours(3)
        H2.leave(c, "t", true) H2.moveIn(c, a.hh, "love", a.id) c.x = a.x G.sync() hours(1)
    end
    H.expect(v0 < 0 and G.memory(gid, x.id) >= v0 - 0.5 and #G.reasons(gid, x.id) == 1, "somebody goes and comes back three times: one blow is still one blow")
end
do
    local G, C, S, H2 = S0()
    local a, b = person(nil, true), person()
    household(a, b)
    local t = person(nil, true)
    t.party = { w = a.id, at = 1, why = "need" } HN.Party.touch() G.sync()
    local g = G.get(a.grp)
    g.real = { entry("Base.Plank"), entry("Base.Plank") } t.home.box = { x = 121, y = 100, z = 0, food = 0, w = "counter" }
    local cup = cupboard("counter", 20, 121, 100)
    cup.items[1] = instanceItem("Base.Bandage")
    HN.Larder.count(t, cup.obj)
    H.expect(#g.real == 2 and g.real[1].t == "Base.Plank", "a companion looks into their own cupboard at home: the group's list is left alone")
end
do
    local G, C, S, H2 = S0()
    local p = {}
    for i = 1, 5 do p[i] = person(nil, i == 1) end
    household(p[1], p[2], p[3], p[4], p[5]) G.sync()
    local gid = p[1].grp
    for _ = 1, 4 do C.put(gid, entry("Base.Apple")) end
    for i = 3, 5 do H2.leave(p[i], "t", true) end
    p[4].party = { w = p[3].id, at = 1, why = "love" } p[5].party = { w = p[3].id, at = 1, why = "love" } HN.Party.touch() G.sync()
    H.expect(p[1].grp == gid and p[3].grp ~= gid and #C.of(gid) == 4, "three of five walk out: the two at home keep the stores")
end
do
    local G, C, S, H2 = S0()
    local a, b = person(nil, true), person()
    household(a, b) G.sync() give(a, "Base.WaterBottle", 8)
    H.expect(#C.spare(a, G.get(a.grp)) > 0, "eight full bottles: some of the water is put by")
end
do
    local G, C, S, H2 = S0()
    local hh = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    local m = person()
    H2.moveIn(m, hh, "love", "player") G.sync()
    for _ = 1, 5 do C.put(m.grp, entry("Base.Plank")) end
    S.remove(m.id) G.sync()
    local left = S.houses("grpLeft")
    H.expect(left.yours ~= nil and #left.yours.l == 5, "the last one who lived with you dies: what was put by is kept with the house")
    local n = person()
    hh = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    H2.moveIn(n, hh, "love", "player") G.sync()
    C.hour(G.now())
    H.expect(left.yours == nil and n.grp ~= nil and #C.of(n.grp) == 5, "and the next one to move in finds it")
end
do
    local G, C, S, H2, Gr = S0()
    local a, b, c, d = person(nil, true), person(), person(), person()
    household(a, b, c, d)
    for _, r in ipairs({ b, c, d }) do for _ = 1, 4 do Gr.deed(r, a.id, "saved") end end
    G.sync()
    local x = person()
    Gr.add(a, x.id, 20, nil, { k = "struck", what = "blow" }) G.passOn(a.grp, G.now())
    local v0 = G.memory(a.grp, x.id)
    for _, r in ipairs({ b, c, d }) do HN.Chat.hear(r, a.id, x.id, -20) end
    G.passOn(a.grp, G.now())
    H.expect(math.abs(G.memory(a.grp, x.id) - v0) < 0.5 and #G.reasons(a.grp, x.id) == 1, "told round the house, one blow does not become four")
end
for k in pairs(HN.disabled) do H.expect(false, "went wrong on the way: " .. k) end
H.done()
