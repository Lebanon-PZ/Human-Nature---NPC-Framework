-- Desk checks for who leads, your second, and the house while you are away (groups-near-plan.md,
-- stage 2b): HN_Lead.
-- Not run by itself: tests/test_groups.lua puts it after tests/groups/recruit.lua in the same chunk.

do
local YOU = "player"
local function world()
    getText = getText or function(k) return k end
    session()
    HN.Commons.SHORT.water = function() return 0 end
    HN.Commons.SHORT.arms = function() return 0 end
    HN.Commons.SHORT.food = function() return 0 end
    return HN.Lead, HN.Group, HN.Recruit, HN.House, HN.Store, HN.Visit, HN.Parley, HN.Thread
end
-- n people who live at (x, 100), with faces for you. Returns them and their group.
local function folk(n, x, pe)
    local A = {}
    for i = 1, n do A[i] = person(pe, i == 1, x, 100) end
    if n > 1 then household(A[1], unpack(A, 2)) end
    HN.Group.sync()
    for _, a in ipairs(A) do HN.Meet.face(a, YOU, HN.Places.now()) end
    return A, A[1].grp
end
-- A house of yours at (x, 100) with n people in it. Returns them, your group and the household.
local function yourHouse(n, x, pes)
    local hh = HN.House.found({ b = "yours", x = x, y = 100, z = 0, q = 20 }, nil)
    HN.Store.houses("hh")[hh].you = { player = true }
    local M = {}
    for i = 1, n do
        M[i] = person(pes ~= nil and pes[i] or nil, false, x, 100)
        HN.House.moveIn(M[i], hh, "love", YOU)
    end
    HN.Group.sync()
    return M, HN.Group.side(YOU), hh
end
local function know(A, B)
    local now = HN.Places.now()
    for _, a in ipairs(A) do
        for _, b in ipairs(B) do
            HN.Meet.face(a, b.id, now).h = B[1].home ~= nil and B[1].home.b or nil
            HN.Meet.face(b, a.id, now).h = A[1].home ~= nil and A[1].home.b or nil
        end
    end
end
local function fond(A, B, times)
    for _, a in ipairs(A) do for _, b in ipairs(B) do for _ = 1, times or 4 do HN.Grudge.deed(a, b.id, "saved") end end end
end
local function talkWith(rec) return { id = rec.id, rec = rec, st = { talk = {} }, who = YOU, player = player, known = {} } end
local function run(V, v, stop, most)
    for _ = 1, most or 200 do
        hours(1 / 6)
        V.step(HN.now())
        if stop() then return true end
    end
    return false
end
-- Somebody of gid comes to your door, on paper, until they turn for home. Returns the visit.
local function call(V, gid, kind, who, data)
    local v = V.start(gid, kind, YOU, who, data, HN.Group.now())
    if v ~= nil then run(V, v, function() return v.leg ~= "in" end) end
    return v
end
local function home(V, v) run(V, v, function() return V.all()[v.id] == nil end) end
local function signOf(P, k)
    local out = {}
    for _, s in ipairs(P.signs(YOU)) do if s.k == k then out[#out + 1] = s end end
    return out
end
local function has(rec, t)
    local n = 0
    for _, e in ipairs(rec.inv or {}) do if e.t == t then n = n + 1 end end
    return n
end

local function groupsLead()
    ---------------------------------------------------------------------
    -- 1. Who leads
    ---------------------------------------------------------------------
    local L, G, R, H2, S, V, P, T = world()
    local A, ga = folk(3, 5000)
    H.expect(L ~= nil and T.facts["lead.can"] ~= nil, "the file loads")
    H.expect(L.of(ga, G.now()) == nil and G.voice(ga, G.now()) == G.says(ga, G.now()).top and G.youLead(ga) == false, "survivors among themselves: nobody was left the lead; whoever is listened to most speaks, as before")
    local M, gy = yourHouse(2, 1000)
    H.expect(L.of(gy, G.now()) == YOU and G.youLead(gy) == true and G.voice(gy, G.now()) == YOU and L.theirs(YOU) == false, "a house that formed round you is yours to lead")
    H.expect(R.youJoin(YOU, ga, G.now()) == true, "(you go and live with three others)")
    G.sync()
    local g2 = G.of(YOU)
    local lead = L.of(g2, G.now())
    H.expect(g2 ~= nil and g2 == A[1].grp and lead ~= nil and lead ~= YOU and S.get(lead) ~= nil and S.get(lead).grp == g2, "you moved in with them: one of them leads")
    H.expect(G.isYours(g2) and G.youLead(g2) == false and L.theirs(YOU) == true and G.voice(g2, G.now()) == lead, "you are of the house, and it is not yours to decide for")
    local other = nil
    for _, a in ipairs(A) do if a.id ~= lead then other = a end end
    for _, id in ipairs(G.members(g2)) do if id ~= other.id then for _ = 1, 12 do HN.Grudge.deed(S.get(id), other.id, "saved") end end end
    G.touch()
    H.expect(G.says(g2, G.now()).top == other.id and L.of(g2, G.now()) == lead, "somebody else is listened to more now: the one who leads still leads")
    -- the house goes on deciding for itself: it asks in somebody it likes, with you living there
    local Lo = { person(nil, true, 5300, 100) }
    local all = {}
    for _, id in ipairs(G.members(g2)) do all[#all + 1] = S.get(id) end
    know(all, Lo); fond(all, Lo); fond(Lo, all, 8)
    hours(1)
    R.SIZE = 12
    H.expect(R.think(g2, G.get(g2), G.now()) == "invite" and HN.Envoy.busy(g2) ~= nil and HN.Envoy.busy(g2).to == Lo[1].id, "the house you moved into still sends somebody to ask in a loner it likes")
    S.markHouse("grpTrip", HN.Envoy.busy(g2).id, nil)
    for _, r in pairs(S.records()) do r.pp = nil end
    V.know(g2, YOU, V.yourHome(YOU))
    G.get(g2).intent = { k = "ask", to = YOU, d = { kind = "food" }, at = G.now() }
    H.expect(HN.Envoy.busy(g2) == nil and V.think(g2, G.get(g2), G.now()) == nil and V.from(g2) == nil, "whatever it had in mind for you before: nobody of it sets out for its own door")
    G.get(g2).intent = nil
    -- the one who led dies
    S.remove(lead)
    H2.touch(); G.touch(); G.sync()
    local g3 = G.of(YOU)
    local nxt = g3 ~= nil and L.of(g3, G.now()) or nil
    H.expect(nxt ~= nil and nxt ~= lead and nxt ~= YOU and S.get(nxt) ~= nil, "the one who led is dead: another of them leads")
    nothingFailed({ "lead", "recruit", "house", "group", "envoy", "visit" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 2. Your second
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(2, 5000)
    M, gy = yourHouse(2, 1000, { { ambition = 90, nerve = 90 }, {} })
    local id, how = L.second(gy, G.now())
    H.expect(id == M[1].id and how == "voted" and G.says(gy, G.now()).top == M[1].id, "you named nobody: your people look to the one they listen to most")
    for _ = 1, 30 do HN.Grudge.deed(M[1], M[2].id, "saved") end
    M[2].pe.ambition, M[2].pe.nerve, M[1].pe.ambition, M[1].pe.nerve = 95, 95, 20, 20
    G.touch()
    H.expect(G.says(gy, G.now()).top == M[2].id and L.second(gy, G.now()) == M[1].id, "and that one stays, whoever is listened to more next week")
    local c = talkWith(M[2])
    for _ = 1, 10 do HN.Grudge.deed(M[2], YOU, "saved") end
    H.expect(T.facts["lead.can"](c) == true and T.facts["lead.second"](c) == false and T.facts["lead.second"](talkWith(M[1])) == true, "you can ask another of yours; the one who stands in for you now is known as that")
    T.effects["lead"](c, "second")
    id, how = L.second(gy, G.now())
    H.expect(c.st.talk.pres == "second" and T.facts["lead.yes"](c) == true and id == M[2].id and how == "chosen", "one who trusts you says yes: your second, by your choice")
    H.expect(T.facts["lead.can"](c) == false and T.facts["lead.can"](talkWith(M[1])) == true, "whom you chose is not asked twice; another could still be")
    HN.Grudge.add(M[1], YOU, 40, nil, { k = "struck", what = "a quarrel" })
    c = talkWith(M[1])
    T.effects["lead"](c, "second")
    H.expect(c.st.talk.pres == "no" and T.facts["lead.yes"](c) == false and L.second(gy, G.now()) == M[2].id, "one who holds something against you will not: your second is who it was")
    H.expect(T.facts["lead.can"](talkWith(A[1])) == false and L.second(ga, G.now()) == nil, "nobody of another group can be asked; a group without you has no second of yours")
    -- the group's ways (a hook: nothing in the mod sets them yet)
    L.waysHook = function() return "voted" end
    id, how = L.second(gy, G.now())
    H.expect(id == G.says(gy, G.now()).top and how == "voted" and T.facts["lead.can"](talkWith(M[1])) == false, "a group whose way is to settle it among themselves: your choice does not hold, and you cannot name one")
    L.waysHook = function() return "chosen" end
    G.get(gy).lt = nil
    H.expect(L.second(gy, G.now()) == nil, "a group whose way is that you choose, and you chose nobody: there is none")
    L.waysHook = nil
    local s1 = L.second(gy, G.now())
    S.remove(s1)
    H2.touch(); G.touch(); G.sync()
    local s2 = G.of(YOU) ~= nil and L.second(G.of(YOU), G.now()) or nil
    H.expect(s1 ~= nil and s2 ~= nil and s2 ~= s1 and S.get(s2) ~= nil, "your second dies: your people look to another")
    nothingFailed({ "lead", "recruit", "house", "group" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 3. You die
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    local hh
    M, gy, hh = yourHouse(3, 1000, { { ambition = 95, nerve = 95 }, {}, {} })
    HN.Base.all()["b1"] = { who = YOU, n = "x", at = 1, x = 1000, y = 100, areas = { { 990, 90, 1010, 110 } }, parts = {}, b = { yours = { 995, 95, 1005, 105 } } }
    G.get(gy).lt = { id = M[2].id, how = "chosen", at = G.now() }
    H.expect(G.says(gy, G.now()).top == M[1].id and L.second(gy, G.now()) == M[2].id, "(another is listened to most; your second is the one you chose)")
    local heir = L.youDied(YOU)
    local g = M[1].grp
    H.expect(heir == M[2].id and S.houses("hh")[hh] ~= nil and S.houses("hh")[hh].you == nil and G.of(YOU) == nil, "you die: the house is not yours any more")
    H.expect(g ~= nil and g == M[2].grp and g == M[3].grp and not G.isYours(g) and G.youLead(g) == false, "your people stay together, and decide for themselves")
    H.expect(L.of(g, G.now()) == M[2].id and G.voice(g, G.now()) == M[2].id and G.says(g, G.now()).top == M[1].id, "your second leads them, though another is listened to more")
    H.expect(HN.Base.all()["b1"].who == M[2].hh and HN.Base.theirs(M[1], HN.Base.all()["b1"]) == true, "your base is their household's")
    H.expect(G.get(g).was ~= nil and G.get(g).was.key == YOU and G.get(g).lt == nil and L.second(g, G.now()) == nil, "it is kept whose it was; they have no second of yours")
    S.remove(M[2].id)
    H2.touch(); G.touch(); G.sync()
    H.expect(M[1].grp ~= nil and L.of(M[1].grp, G.now()) == nil and G.voice(M[1].grp, G.now()) == M[1].id, "that one dies too: among the rest, whoever is listened to most, as anywhere")
    HN.Base.all()["b1"] = nil
    nothingFailed({ "lead", "recruit", "house", "group", "parley" })
    HN.removeAll()

    -- nobody chosen: whoever they look to
    L, G, R, H2, S, V, P, T = world()
    M, gy, hh = yourHouse(2, 1000, { {}, { ambition = 95, nerve = 95 } })
    L.waysHook = function() return "chosen" end
    H.expect(L.second(gy, G.now()) == nil and L.youDied(YOU) == M[2].id and L.of(M[1].grp, G.now()) == M[2].id, "you chose nobody where only your choice holds: somebody has to lead all the same, and it is the one they listen to")
    L.waysHook = nil
    HN.removeAll()
    -- in a house somebody else leads; and alone
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 5000)
    H.expect(L.youDied(YOU) == nil, "alone: nothing to pass on")
    R.youJoin(YOU, ga, G.now())
    G.sync()
    lead = L.of(G.of(YOU), G.now())
    H.expect(L.youDied(YOU) == nil and G.of(YOU) == nil and S.houses("hh")[A[1].hh].you == nil and A[1].grp ~= nil and G.voice(A[1].grp, G.now()) == lead, "you die in a house somebody else leads: one of them is dead, and nothing else changes")
    nothingFailed({ "lead", "recruit", "house", "group", "parley" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 4. Somebody at your door while you are out
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    local W, E = HN.War, HN.Envoy
    A, ga = folk(3, 1400)
    M, gy, hh = yourHouse(1, 1000, { { kindness = 90 } })
    V.know(ga, YOU, V.yourHome(YOU))
    fond(M, A, 6)
    local v = call(V, ga, "ask", { A[1] }, { kind = "food" })
    local owed, told = signOf(P, "owed"), signOf(P, "told")
    H.expect(v ~= nil and v.res == "given" and L.last ~= nil and L.last.who == M[1].id, "your second is in, kind, and likes them: they are given food")
    H.expect(#owed == 1 and owed[1].owe == P.GIVE and owed[1].from == ga and #told == 1 and told[1].res == "given" and told[1].by == M[1].id and told[1].what == "ask", "it is owed out of your store, and your second has it to tell you")
    local why = G.reasons(ga, gy)
    H.expect(#why == 1 and why[1].r.k == "gift" and why[1].v > 0 and why[1].r.by == M[1].id and why[1].r.src == A[1].id, "and they have a reason to think better of your house: the one who gave, seen by the one who asked")
    c = talkWith(M[1])
    H.expect(T.facts["news.callers"](c) == true and T.facts["news.given"](c) == true and T.facts["news.sentoff"](c) == false and T.facts["news.paid"](c) == false, "back home, your second says what they did about it")
    T.effects["news"](c, "told")
    local k = P.knowOf(YOU, ga)
    H.expect(#signOf(P, "told") == 0 and k.log[1].k == "ask" and k.log[1].res == "given" and k.log[1].how == "told", "told: it is in what you know of them, with what came of it")
    -- the store, when you stand at it
    home(V, v)
    local apples = {}
    for i = 1, 10 do apples[i] = instanceItem("Base.Apple") end
    local box = H.java("ItemContainer", { getItems = function() return jlist(apples) end, setDrawDirty = function() end,
        DoRemoveItem = function(_, it) for i = #apples, 1, -1 do if apples[i] == it then table.remove(apples, i) end end end })
    V.yourStore = function() return { x = 1000, y = 100, z = 0 } end
    HN.Places.onSquare = function() return {} end
    HN.Larder.container = function() return box end
    P.seek()
    H.expect(#apples == 10 and #signOf(P, "owed") == 1, "(far off, the store is as you left it)")
    placePlayer(1000.5, 100.5)
    P.seek()
    H.expect(#apples == 10 - P.GIVE and #signOf(P, "owed") == 0, "what was given is gone from the store when you look, once")
    placePlayer(100.5, 100.5)
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- unkind, and no friend of theirs: sent away. Water: not theirs to say.
    L, G, R, H2, S, V, P, T = world()
    W, E = HN.War, HN.Envoy
    A, ga = folk(3, 1400)
    M, gy, hh = yourHouse(1, 1000, { { kindness = 10 } })
    V.know(ga, YOU, V.yourHome(YOU))
    HN.Grudge.add(M[1], A[1].id, 30, nil, { k = "struck", what = "a quarrel" })
    v = call(V, ga, "ask", { A[1] }, { kind = "food" })
    told = signOf(P, "told")
    H.expect(v.res == "no" and #signOf(P, "owed") == 0 and #told == 1 and told[1].res == "no" and T.facts["news.sentoff"](talkWith(M[1])) == true, "an unkind second who has a quarrel with them sends them away, and says so")
    why = G.reasons(ga, gy)
    H.expect(#why == 1 and why[1].r.k == "refused" and why[1].v < 0 and why[1].r.by == M[1].id, "which they hold against your house, and against the one who did it")
    home(V, v)
    P.signs(YOU)[1] = nil
    v = call(V, ga, "ask", { A[1] }, { kind = "water" })
    told = signOf(P, "told")
    H.expect(v.res == "heard" and #told == 1 and told[1].res == nil and #signOf(P, "owed") == 0, "asked for water, not food out of the store: that is kept for you")
    home(V, v)
    P.signs(YOU)[1] = nil
    v = call(V, ga, "warn", { A[1] }, nil)
    told = signOf(P, "told")
    H.expect(v.res == "heard" and #told == 1 and told[1].res == nil and told[1].what == "warn" and T.facts["news.warn"](talkWith(M[1])) == true and T.facts["news.given"](talkWith(M[1])) == false, "a warning is yours to answer: heard, and kept for you")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- kindness and what they make of the callers, each by itself
    local function asked(kind, feel)
        L, G, R, H2, S, V, P, T = world()
        A, ga = folk(3, 1400)
        M, gy, hh = yourHouse(1, 1000, { { kindness = kind } })
        V.know(ga, YOU, V.yourHome(YOU))
        if feel == "fond" then fond(M, A, 6) elseif feel == "sore" then HN.Grudge.add(M[1], A[1].id, 30, nil, { k = "struck", what = "a quarrel" }) end
        local res = call(V, ga, "ask", { A[1] }, { kind = "food" }).res
        HN.removeAll()
        return res
    end
    H.expect(asked(95, nil) == "given" and asked(5, nil) == "no", "strangers at the door: a kind second gives, an unkind one does not")
    H.expect(asked(50, "fond") == "given" and asked(50, "sore") == "no", "neither kind nor unkind: friends are given, somebody they have a quarrel with is not")

    -- a demand: paid by the weak, defied by the strong
    L, G, R, H2, S, V, P, T = world()
    W, E = HN.War, HN.Envoy
    A, ga = folk(4, 1400, { nerve = 85, temper = 85, kindness = 20 })
    for _, a in ipairs(A) do give(a, "Base.BaseballBat") end
    M, gy, hh = yourHouse(1, 1000, { { nerve = 45 } })
    V.know(ga, YOU, V.yourHome(YOU))
    W.of(ga, gy, true).step = "demand"
    v = call(V, ga, "demand", { A[1], A[2] }, { kind = "food", why = "need" })
    owed, told = signOf(P, "owed"), signOf(P, "told")
    H.expect(v.res == "gave" and #owed == 1 and owed[1].owe == P.PAY and #told == 1 and told[1].res == "gave" and T.facts["news.paid"](talkWith(M[1])) == true, "one second, no braver than most, against two with bats: they pay, out of your store")
    H.expect(W.of(ga, gy, true).step == nil, "and the matter is settled for those who came")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()
    L, G, R, H2, S, V, P, T = world()
    W, E = HN.War, HN.Envoy
    A, ga = folk(2, 1400, { nerve = 30 })
    M, gy, hh = yourHouse(3, 1000, { { nerve = 90 }, { nerve = 90 }, { nerve = 90 } })
    for _, m in ipairs(M) do give(m, "Base.BaseballBat") end
    G.get(gy).lt = { id = M[1].id, how = "chosen", at = G.now() }
    V.know(ga, YOU, V.yourHome(YOU))
    v = call(V, ga, "demand", { A[1] }, { kind = "food", why = "need" })
    told = signOf(P, "told")
    H.expect(v.res == "refused" and #signOf(P, "owed") == 0 and #told == 1 and told[1].res == "refused" and told[1].by == M[1].id and T.facts["news.defied"](talkWith(M[1])) == true, "three bold ones with bats against one: your second says no")
    H.expect(W.of(ga, gy, true).step == "raid", "and those who came have their answer: what they do about it is theirs to weigh")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- something brought; and a second who is out
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 1400)
    M, gy, hh = yourHouse(2, 1000)
    G.get(gy).lt = { id = M[1].id, how = "chosen", at = G.now() }
    V.know(ga, YOU, V.yourHome(YOU))
    v = V.start(ga, "gift", YOU, { A[1] }, { kind = "food" }, G.now())
    give(A[1], "Base.TinnedBeans", 2)
    for _, e in ipairs(A[1].inv) do if e.t == "Base.TinnedBeans" then e.cg = v.id end end
    run(V, v, function() return v.leg ~= "in" end)
    told = signOf(P, "told")
    H.expect(v.res == "taken" and has(A[1], "Base.TinnedBeans") == 0 and has(M[1], "Base.TinnedBeans") + has(M[2], "Base.TinnedBeans") == 2 and #told == 1 and told[1].res == "taken" and T.facts["news.took"](talkWith(M[1])) == true, "a gift is taken in by those of the house, and your second has it to tell")
    home(V, v)
    P.signs(YOU)[1] = nil
    M[1].pp = { k = "forage", til = G.now() + 600 }
    v = call(V, ga, "ask", { A[1] }, { kind = "food" })
    told = signOf(P, "told")
    H.expect(v.res == "heard" and #told == 1 and told[1].res == nil and told[1].by == M[2].id and #signOf(P, "owed") == 0, "your second is out: whoever is in hears them, decides nothing, and tells you")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- a house somebody else leads: that one answers, and reports to nobody
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 1000, { kindness = 90 })
    local B, gb = folk(2, 1400)
    R.youJoin(YOU, ga, G.now())
    G.sync()
    lead = L.of(G.of(YOU), G.now())
    V.know(gb, YOU, V.yourHome(YOU))
    fond(A, B, 6)
    local spoke = 0
    HN.Air.speak = function() spoke = spoke + 1 return nil end
    v = call(V, gb, "ask", { B[1] }, { kind = "food" })
    told = signOf(P, "told")
    H.expect(lead ~= nil and v.res == "given" and L.last.who == lead and #told == 1 and told[1].by == lead and spoke == 0, "in a house you moved into, the one who leads answers the door, and reports to nobody")
    home(V, v)
    for i = #P.signs(YOU), 1, -1 do P.signs(YOU)[i] = nil end
    S.get(lead).pp = { k = "forage", til = G.now() + 600 }
    v = call(V, gb, "ask", { B[1] }, { kind = "food" })
    told = signOf(P, "told")
    H.expect(v.res == "given" and L.last.who ~= lead and S.get(L.last.who).grp == G.of(YOU) and #told == 1 and told[1].res == "given" and spoke == 0, "the one who leads is out: it is their house all the same, and whoever of them is in answers for it")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war", "recruit" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 5. The report over the air
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    local Air, Radio = HN.Air, HN.Radio
    A, ga = folk(3, 1400)
    M, gy, hh = yourHouse(1, 1000, { { kindness = 90 } })
    V.know(ga, YOU, V.yourHome(YOU))
    fond(M, A, 6)
    local rd = nil
    local set = { ch = 91000, r = 300, x = 100.5, y = 100.5, z = 0 }
    Radio.set = function(rec) if rec == M[1] then return rd end return nil end
    Radio.tune = function(_, d) return d.ch end
    Air.wordHook = function(_, thought) return thought end
    Air.toYou = function() end
    Air.yourSet = function() if set == nil then return nil, "none" end return set end
    local function again()
        home(V, v)
        local l = P.signs(YOU)
        for i = #l, 1, -1 do l[i] = nil end
        return call(V, ga, "ask", { A[1] }, { kind = "food" })
    end
    v = call(V, ga, "ask", { A[1] }, { kind = "food" })
    H.expect(v.res == "given" and L.last.k == "report" and L.last.sent == false and L.last.heard == false and #signOf(P, "told") == 1, "your second has no set: nothing goes out, and it waits to be told")
    rd = { r = 900, lo = 10000, hi = 500000, ch = 91000, on = true, p = 1 }
    v = again()
    k = P.knowOf(YOU, ga)
    H.expect(L.last.sent == true and L.last.heard == true and Air.last ~= nil and Air.last.by == M[1].id and Air.last.text == "lead.air.given", "with a set, your second says it into it there and then")
    H.expect(Air.last.r == 900 and Air.last.ch == 91000, "as far as their set reaches by its own number (yours has nothing to say in that), on the channel it stands on")
    H.expect(#signOf(P, "told") == 0 and #signOf(P, "owed") == 1 and k.log[1].res == "given" and k.log[1].how == "told", "you are 900 tiles off, your set is on that channel: you have heard it, and need not be told again")
    rd.r = 899
    v = again()
    H.expect(L.last.sent == true and L.last.heard == false and #signOf(P, "told") == 1, "one tile further than their set reaches: said, and not heard; it waits for you")
    rd.r, set.ch = 900, 92000
    v = again()
    H.expect(L.last.heard == false and #signOf(P, "told") == 1, "your set on another channel: not heard")
    set = nil
    v = again()
    H.expect(L.last.heard == false and #signOf(P, "told") == 1, "your set off, or none: not heard")
    set = { ch = 91000, r = 300, x = 100.5, y = 100.5, z = 0 }
    local sent = Air.last
    Radio.set = function() return rd end
    H.expect(L.report(A[1], YOU, "given", nil) == false and Air.last == sent, "nobody but your second reports to you: not a caller, not anybody else with a set")
    Radio.set = function(rec) if rec == M[1] then return rd end return nil end
    -- what is not theirs to decide is passed on all the same
    home(V, v)
    for i = #P.signs(YOU), 1, -1 do P.signs(YOU)[i] = nil end
    v = call(V, ga, "truce", { A[1] }, nil)
    H.expect(v.res == "heard" and Air.last.text == "lead.air.truce" and L.last.heard == true and #signOf(P, "told") == 0, "an offer of peace is yours to answer: you hear over the air that it was made")
    -- a raid
    home(V, v)
    for _, a in ipairs(A) do give(a, "Base.BaseballBat") end
    v = call(V, ga, "raid", { A[1], A[2] }, {})
    local raid = signOf(P, "raid")
    H.expect(#raid == 1 and L.last.k == "report" and L.last.heard == true and Air.last.text == (raid[1].won and "lead.air.lost" or "lead.air.held"), "they come to take while you are out: your second calls it in, and says how it went")
    H.expect(raid[1].by == nil, "(heard: nobody needs to tell you again; a gap in the store is still yours to find)")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war", "air" })
    HN.removeAll()
end

local ok, err = pcall(groupsLead)
H.expect(ok, "who leads, and your second, ran to the end (" .. tostring(err) .. ")")
end
