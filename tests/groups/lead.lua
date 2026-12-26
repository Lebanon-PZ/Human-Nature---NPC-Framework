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
-- second: which of them you have named to stand in for you (a number), or nil: nobody.
local function yourHouse(n, x, pes, second)
    local hh = HN.House.found({ b = "yours", x = x, y = 100, z = 0, q = 20 }, nil)
    HN.Store.houses("hh")[hh].you = { player = true }
    local M = {}
    for i = 1, n do
        M[i] = person(pes ~= nil and pes[i] or nil, false, x, 100)
        HN.House.moveIn(M[i], hh, "love", YOU)
        M[i].home.box = { x = x, y = 100, z = 0 } -- (the cupboard the house keeps its food in)
    end
    HN.Group.sync()
    local gy = HN.Group.side(YOU)
    if second ~= nil then
        HN.Lead.mine(YOU).ways = { say = { v = "strong", at = HN.Group.now() } }
        HN.Lead.mine(YOU).lt = { id = M[second].id, how = "chosen", at = HN.Group.now() }
    end
    return M, gy, hh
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
    M, gy = yourHouse(2, 1000, { { nerve = 95 }, {} })
    local id, how = L.second(gy, G.now())
    H.expect(id == M[1].id and how == "voted" and G.says(gy, G.now()).top == M[1].id, "you named nobody: your people look to the one they listen to most")
    for _ = 1, 30 do HN.Grudge.deed(M[1], M[2].id, "saved") end
    M[2].pe.nerve, M[1].pe.nerve = 95, 5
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
    H.expect(id == G.says(gy, G.now()).top and how == "voted", "a group whose way is to settle it among themselves: your choice does not hold")
    L.waysHook = function() return "chosen" end
    L.mine(YOU).lt = nil
    H.expect(L.second(gy, G.now()) == nil, "a group whose way is that you choose, and you chose nobody: there is none")
    L.waysHook = HN.Ways.second
    T.effects["lead"](talkWith(M[2]), "second")
    local s1 = L.second(gy, G.now())
    H.expect(s1 == M[2].id and HN.Ways.of(gy, "say", G.now()) == "strong" and T.facts["ways.waiting"](talkWith(M[1])) == false, "(you name your second again: by that, yours is a house where the one who leads decides)")
    S.remove(s1)
    H2.touch(); G.touch(); G.sync()
    gy = G.of(YOU)
    H.expect(gy ~= nil and L.second(gy, G.now()) == nil and T.facts["ways.waiting"](talkWith(M[1])) == true, "your second dies: nobody stands in for you until you name another, and one of yours asks you who")
    T.effects["ways"](talkWith(M[1]), "all")
    local s2 = L.second(gy, G.now())
    H.expect(s2 == M[1].id and select(2, L.second(gy, G.now())) == "voted" and T.facts["ways.waiting"](talkWith(M[1])) == false, "you tell them to settle it among themselves: they look to one of their own")
    nothingFailed({ "lead", "recruit", "house", "group" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 3. You die
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    local hh
    M, gy, hh = yourHouse(3, 1000, { { nerve = 95 }, {}, {} }, 2)
    HN.Base.all()["b1"] = { who = YOU, n = "x", at = 1, x = 1000, y = 100, areas = { { 990, 90, 1010, 110 } }, parts = {}, b = { yours = { 995, 95, 1005, 105 } } }
    H.expect(G.says(gy, G.now()).top == M[1].id and L.second(gy, G.now()) == M[2].id, "(another is listened to most; your second is the one you chose)")
    local heir = L.youDied(YOU)
    local g = M[1].grp
    H.expect(heir == M[2].id and S.houses("hh")[hh] ~= nil and S.houses("hh")[hh].you == nil and G.of(YOU) == nil, "you die: the house is not yours any more")
    H.expect(g ~= nil and g == M[2].grp and g == M[3].grp and not G.isYours(g) and G.youLead(g) == false, "your people stay together, and decide for themselves")
    H.expect(L.of(g, G.now()) == M[2].id and G.voice(g, G.now()) == M[2].id and G.says(g, G.now()).top == M[1].id, "your second leads them, though another is listened to more")
    H.expect(HN.Base.all()["b1"].who == M[2].hh and HN.Base.theirs(M[1], HN.Base.all()["b1"]) == true, "your base is their household's")
    H.expect(G.get(g).was ~= nil and G.get(g).was.key == YOU and S.houses("grpLead")[YOU] == nil and L.second(g, G.now()) == nil, "it is kept whose it was; they have no second of yours")
    S.remove(M[2].id)
    H2.touch(); G.touch(); G.sync()
    H.expect(M[1].grp ~= nil and L.of(M[1].grp, G.now()) == nil and G.voice(M[1].grp, G.now()) == M[1].id, "that one dies too: among the rest, whoever is listened to most, as anywhere")
    HN.Base.all()["b1"] = nil
    nothingFailed({ "lead", "recruit", "house", "group", "parley" })
    HN.removeAll()

    -- nobody chosen: whoever they look to
    L, G, R, H2, S, V, P, T = world()
    M, gy, hh = yourHouse(2, 1000, { {}, { nerve = 95 } })
    L.waysHook = function() return "chosen" end
    H.expect(L.second(gy, G.now()) == nil and L.youDied(YOU) == M[2].id and L.of(M[1].grp, G.now()) == M[2].id, "you chose nobody where only your choice holds: somebody has to lead all the same, and it is the one they listen to")
    L.waysHook = HN.Ways.second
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
    M, gy, hh = yourHouse(1, 1000, { { kindness = 90 } }, 1)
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
    M, gy, hh = yourHouse(1, 1000, { { kindness = 10 } }, 1)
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
        M, gy, hh = yourHouse(1, 1000, { { kindness = kind } }, 1)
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
    M, gy, hh = yourHouse(1, 1000, { { nerve = 45 } }, 1)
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
    M, gy, hh = yourHouse(3, 1000, { { nerve = 90 }, { nerve = 90 }, { nerve = 90 } }, 1)
    for _, m in ipairs(M) do give(m, "Base.BaseballBat") end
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
    M, gy, hh = yourHouse(2, 1000, nil, 1)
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
    for _, a in ipairs(A) do a.home.box = { x = 1000, y = 100, z = 0 } end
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
    M, gy, hh = yourHouse(1, 1000, { { kindness = 90 } }, 1)
    V.know(ga, YOU, V.yourHome(YOU))
    fond(M, A, 6)
    local rd = nil
    local set = { ch = 91000, r = 300, x = 100.5, y = 100.5, z = 0 }
    Radio.set = function(rec) if rec == M[1] then return rd end return nil end
    Radio.tune = function(_, d) return d.ch end
    Air.wordHook = function(_, thought) return thought end
    -- (the game: it carries a line to a set that is on, on that channel, inside the sender's
    -- reach; near the edge of it, or in bad weather, what comes out is static)
    local static = false
    Air.toYou = function(m)
        if set == nil or m.ch ~= set.ch or HN.dist2(m.x, m.y, set.x, set.y) >= m.r * m.r then return end
        Air.heard(m.id, static and "kzzt... zzk" or m.text)
    end
    local function again()
        home(V, v)
        local l = P.signs(YOU)
        for i = #l, 1, -1 do l[i] = nil end
        return call(V, ga, "ask", { A[1] }, { kind = "food" })
    end
    v = call(V, ga, "ask", { A[1] }, { kind = "food" })
    H.expect(v.res == "given" and L.last.k == "report" and L.last.sent == false and L.last.heard == false and #signOf(P, "told") == 1, "your second has no set: nothing goes out, and it waits to be told")
    rd = { r = 901, lo = 10000, hi = 500000, ch = 91000, on = true, p = 1 }
    v = again()
    k = P.knowOf(YOU, ga)
    H.expect(L.last.sent == true and L.last.heard == true and Air.last ~= nil and Air.last.by == M[1].id and Air.last.text == "lead.air.given", "with a set, your second says it into it there and then")
    H.expect(Air.last.r == 901 and Air.last.ch == 91000, "as far as their set reaches by its own number (yours has nothing to say in that), on the channel it stands on")
    H.expect(#signOf(P, "told") == 0 and #signOf(P, "owed") == 1 and k.log[1].res == "given" and k.log[1].how == "told", "your set gave it out, whole: you have heard it, and need not be told again")
    rd.r = 899
    v = again()
    H.expect(L.last.sent == true and L.last.heard == false and #signOf(P, "told") == 1, "you are just out of their set's reach: said, and nothing came out of yours; it waits for you")
    rd.r, static = 901, true
    v = again()
    H.expect(L.last.sent == true and L.last.heard == false and #signOf(P, "told") == 1, "static came out of your set, and no words: that is not having been told")
    static = false
    set.ch = 92000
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

-- The ways of a group (ethics-plan.md, E1): HN_Ways.
local function groupsWays()
    local PROUD, MILD = { pride = 80, ambition = 80, loyalty = 30, kindness = 30 }, { pride = 30, ambition = 30, loyalty = 80, kindness = 80 }
    ---------------------------------------------------------------------
    -- 1. Leaning, and a group's way
    ---------------------------------------------------------------------
    local L, G, R, H2, S, V, P, T = world()
    local Wy = HN.Ways
    local A, ga = folk(3, 5000, PROUD)
    local B, gb = folk(3, 5400, MILD)
    local C, gc = folk(3, 5800)
    H.expect(Wy ~= nil and L.waysHook == Wy.second, "the file loads, and HN_Lead asks it")
    H.expect(Wy.lean(A[1], "say") > Wy.MIND and Wy.lean(B[1], "say") < -Wy.MIND and Wy.lean(C[1], "say") == 0, "proud and ambitious people lean to \"the one who leads decides\"; loyal and kind ones to \"everybody has a say\"; most to neither")
    local function only(k) return Wy.lean({ id = "x", pe = { pride = k == "pride" and 80 or 50, ambition = k == "ambition" and 80 or 50, loyalty = k == "loyalty" and 80 or 50, kindness = k == "kindness" and 80 or 50 } }, "say") end
    H.expect(only("pride") > 0 and only("ambition") > 0 and only("loyalty") < 0 and only("kindness") < 0, "each of the four counts by itself: pride and ambition one way, loyalty and kindness the other")
    H.expect(Wy.of(ga, "say", G.now()) == "strong" and Wy.of(gb, "say", G.now()) == "all" and Wy.of(gc, "say", G.now()) == "all", "a group's way is its people's: where nobody leans, everybody has a say")
    H.expect(Wy.of("grp999", "say", G.now()) == nil and Wy.of(ga, "nosuch", G.now()) == nil, "(no such group, no such question: no answer)")
    -- it is kept: a little the other way does not turn it; clearly the other way does
    for _, a in ipairs(A) do a.pe.pride, a.pe.ambition, a.pe.loyalty, a.pe.kindness = 50, 50, 55, 55 end
    hours(1 / 30)
    H.expect(Wy.weigh(ga, "say", G.now()) < 0 and Wy.weigh(ga, "say", G.now()) > -Wy.HOLD and Wy.of(ga, "say", G.now()) == "strong", "its people come to lean a little the other way: the group's way stays what it was")
    for _, a in ipairs(A) do a.pe.loyalty, a.pe.kindness = 90, 90 end
    hours(1 / 30)
    H.expect(Wy.weigh(ga, "say", G.now()) < -Wy.HOLD and Wy.of(ga, "say", G.now()) == "all", "clearly the other way: it turns")
    -- whoever is listened to counts for more; the one who leads for more still
    local D, gd = folk(3, 6200, { pride = 42, ambition = 42, loyalty = 58, kindness = 58 })
    D[1].pe.pride, D[1].pe.ambition, D[1].pe.loyalty, D[1].pe.kindness = 95, 95, 20, 20
    G.touch()
    local plain = Wy.weigh(gd, "say", G.now())
    G.get(gd).lead = D[1].id
    hours(1 / 30)
    H.expect(Wy.weigh(gd, "say", G.now()) > plain, "the one who leads bends it further than the same person would as one of the others (" .. HN.round(plain) .. ")")
    nothingFailed({ "ways", "lead", "group" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 2. Survivors among themselves: the one who leads, and whom they have in mind
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    A, ga = folk(3, 5000, PROUD)
    B, gb = folk(3, 5400, MILD)
    H.expect(L.of(ga, G.now()) == nil, "(before they have thought about it: nobody was left the lead)")
    local top = G.says(ga, G.now()).top
    Wy.think(ga, G.get(ga), G.now())
    Wy.think(gb, G.get(gb), G.now())
    local x, y = nil, nil
    for _, a in ipairs(A) do if a.id ~= top then if x == nil then x = a else y = a end end end
    for _ = 1, 12 do HN.Grudge.deed(S.get(top), x.id, "saved") end
    for _ = 1, 30 do HN.Grudge.deed(x, y.id, "saved") end
    G.touch()
    Wy.think(ga, G.get(ga), G.now())
    H.expect(top ~= nil and G.get(ga).lead == top and L.of(ga, G.now()) == top and G.get(ga).heir == x.id, "where the one who leads decides: one of them leads, and has in mind the one they trust most")
    H.expect(G.get(gb).lead == nil and G.get(gb).heir == nil and L.of(gb, G.now()) == nil and G.voice(gb, G.now()) == G.says(gb, G.now()).top, "among equals: nobody leads; whoever is listened to most speaks, as before")
    S.remove(top)
    H2.touch(); G.touch(); G.sync()
    ga = x.grp
    H.expect(ga ~= nil and G.says(ga, G.now()).top == y.id and L.of(ga, G.now()) == x.id and G.voice(ga, G.now()) == x.id, "the one who led dies: the one they had in mind leads, though another is listened to more")
    H.expect(G.get(ga).heir == nil, "(and nobody is in mind until the new one has thought about it)")
    -- the one in mind is gone too: whoever is listened to
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    A, ga = folk(4, 5000, PROUD)
    Wy.think(ga, G.get(ga), G.now())
    local lead, heir = G.get(ga).lead, G.get(ga).heir
    S.remove(heir)
    S.remove(lead)
    H2.touch(); G.touch(); G.sync()
    local left = nil
    for _, a in ipairs(A) do if a.id ~= lead and a.id ~= heir then left = a end end
    H.expect(lead ~= nil and heir ~= nil and left.grp ~= nil and L.of(left.grp, G.now()) == nil and G.voice(left.grp, G.now()) == G.says(left.grp, G.now()).top, "both gone: nobody is left the lead; the two who remain listen to whoever they listen to")
    -- with you in it, the daily thinking leaves it alone
    local M, gy = yourHouse(2, 1000, { PROUD, PROUD })
    Wy.think(gy, G.get(gy), G.now())
    H.expect(G.get(gy).lead == nil and G.get(gy).heir == nil and L.of(gy, G.now()) == YOU, "a house of yours is not given a leader by anybody's thinking")
    nothingFailed({ "ways", "lead", "group" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 3. Your house: what its ways mean for who stands in for you
    ---------------------------------------------------------------------
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    M, gy = yourHouse(2, 1000)
    local id, how = L.second(gy, G.now())
    H.expect(Wy.second(gy, YOU) == "voted" and id ~= nil and how == "voted" and T.facts["ways.waiting"](talkWith(M[1])) == false, "people who lean neither way: they settle among themselves who stands in for you, and nobody asks")
    HN.removeAll()
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    M, gy = yourHouse(2, 1000, { PROUD, PROUD })
    H.expect(Wy.second(gy, YOU) == "chosen" and L.second(gy, G.now()) == nil and L.mine(YOU).lt == nil, "proud people wait for you to name one: until you do, nobody stands in for you")
    local c = talkWith(M[1])
    H.expect(T.facts["ways.waiting"](c) == true and T.facts["ways.cansettle"](c) == true and T.facts["ways.waiting"](talkWith(person())) == false, "and one of yours brings it up")
    T.effects["ways"](c, "later")
    H.expect(T.facts["ways.waiting"](c) == false and T.facts["ways.waiting"](talkWith(M[2])) == false, "you will say when you have decided: nobody asks again the same day")
    hours(Wy.ASK_AGAIN / 60 + 1)
    H.expect(T.facts["ways.waiting"](talkWith(M[2])) == true, "three days on, and still nobody named: they ask again")
    -- you tell proud people to settle it: they do, and they mind
    for _ = 1, 10 do HN.Grudge.deed(M[1], YOU, "saved") end
    local before = HN.Bond.trust(M[1], YOU, G.now())
    T.effects["ways"](c, "all")
    id, how = L.second(gy, G.now())
    H.expect(Wy.last.side == "all" and Wy.last.minded == 2 and c.st.talk.pres == "sour" and T.facts["ways.glad"](c) == false, "\"settle it among yourselves\", to people who want one to decide: both mind, and this one says so")
    H.expect(HN.Bond.trust(M[1], YOU, G.now()) < before and HN.Grudge.level(M[2], YOU, G.now()) > 0 and HN.Grudge.level(M[2], YOU, G.now()) <= Wy.MOST, "they think a little less of you for it, and no more than a little")
    H.expect(Wy.of(gy, "say", G.now()) == "all" and id ~= nil and how == "voted" and T.facts["ways.cansettle"](c) == false and T.facts["ways.waiting"](c) == false, "it is so by your word, whatever they lean to: they settle on one, and it need not be said again")
    local g1 = HN.Grudge.level(M[2], YOU, G.now())
    T.effects["ways"](talkWith(M[2]), "all")
    H.expect(HN.Grudge.level(M[2], YOU, G.now()) == g1 and Wy.declare(YOU, gy, "say", "all", G.now()) == nil, "said twice, it costs once")
    H.expect(Wy.declare(YOU, gy, "say", "sideways", G.now()) == nil and Wy.declare("somebody", gy, "say", "strong", G.now()) == nil, "(a way that is no way, or somebody who does not lead: nothing)")
    nothingFailed({ "ways", "lead", "group" })
    HN.removeAll()

    -- naming a second is saying "the one who leads decides"
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    M, gy = yourHouse(3, 1000, { {}, MILD, {} })
    for _ = 1, 10 do HN.Grudge.deed(M[1], YOU, "saved") end
    H.expect(Wy.second(gy, YOU) == "voted" and T.facts["lead.can"](talkWith(M[1])) == true, "where everybody has a say, you can still name one yourself")
    c = talkWith(M[1])
    T.effects["lead"](c, "second")
    id, how = L.second(gy, G.now())
    H.expect(c.st.talk.pres == "second" and id == M[1].id and how == "chosen" and Wy.of(gy, "say", G.now()) == "strong" and L.mine(YOU).ways.say.v == "strong", "you name one, and they accept: your word is the way of the house now")
    H.expect(Wy.last.minded == 1 and HN.Grudge.level(M[2], YOU, G.now()) > 0 and HN.Grudge.level(M[3], YOU, G.now()) == 0, "the one who wanted a say minds; who leans neither way does not")
    -- the one you named moves out: they are not your second any more
    H2.leave(M[1], "the test", true)
    H2.touch(); G.touch(); G.sync()
    H.expect(M[1].hh == nil and L.second(G.of(YOU), G.now()) == nil and L.mine(YOU).lt == nil, "your second goes their own way: nobody stands in for you until you name another")
    -- somebody who says no changes nothing
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    M, gy = yourHouse(2, 1000, { {}, MILD })
    HN.Grudge.add(M[1], YOU, 40, nil, { k = "struck", what = "a quarrel" })
    c = talkWith(M[1])
    T.effects["lead"](c, "second")
    H.expect(c.st.talk.pres == "no" and Wy.of(gy, "say", G.now()) == "all" and L.mine(YOU).ways == nil and HN.Grudge.level(M[2], YOU, G.now()) == 0, "the one you ask says no: nothing was decided, and nobody minds")
    nothingFailed({ "ways", "lead", "group" })
    HN.removeAll()

    -- you die: your word dies with you
    L, G, R, H2, S, V, P, T = world()
    Wy = HN.Ways
    M, gy = yourHouse(3, 1000, { MILD, MILD, MILD }, 1)
    H.expect(Wy.of(gy, "say", G.now()) == "strong", "(a house of people who want a say, where you decide: by your word)")
    L.youDied(YOU)
    local g = M[1].grp
    H.expect(g ~= nil and L.of(g, G.now()) == M[1].id and Wy.of(g, "say", G.now()) == "all" and S.houses("grpLead")[YOU] == nil, "you die: your second leads, and how things are decided is your people's to settle again")
    nothingFailed({ "ways", "lead", "group", "recruit", "parley" })
    HN.removeAll()
end

-- What two readers who did not write it found (2026-12-25), each with the check that would have caught it.
local function groupsLeadReview()
    local E, W
    ---------------------------------------------------------------------
    -- Said through the real thread: a yes sounds like a yes
    ---------------------------------------------------------------------
    local L, G, R, H2, S, V, P, T = world()
    local M, gy = yourHouse(2, 1000)
    for _ = 1, 10 do HN.Grudge.deed(M[2], YOU, "saved") end
    local data = dofile(LUA .. "/shared/HumanNature/HN_TalkData.lua")
    for _, n in ipairs({ "groups.second", "groups.whosecond" }) do T.data.threads[n] = data.threads[n] end
    for k, n in pairs(data.count) do if string.find(k, "groups.lead", 1, true) == 1 or string.find(k, "groups.ways", 1, true) == 1 then T.data.count[k] = n end end
    local wording = T.wording
    T.wording = function(_, thought) return thought, {} end
    local function pick(c, picks, to)
        for _, q in ipairs(picks or {}) do if q.to == to then return (T.pick(c, q, nil)) end end
        return "not offered"
    end
    local c = talkWith(M[2])
    local key, _, picks = T.enter(c, "groups.second", nil, nil)
    local key2 = pick(c, picks, "you")
    H.expect(T.data.threads["groups.second"] ~= nil and key == "groups.leadhear" and key2 == "groups.leadyes" and L.second(gy, G.now()) == M[2].id, "you ask one who trusts you, through the talk itself: they say yes, and are your second (" .. tostring(key) .. ", " .. tostring(key2) .. ")")
    HN.Grudge.add(M[1], YOU, 40, nil, { k = "struck", what = "a quarrel" })
    c = talkWith(M[1])
    c.st.talk.pres = "second" -- (what an earlier yes in this talk would have left behind)
    key, _, picks = T.enter(c, "groups.second", nil, nil)
    key2 = pick(c, picks, "you")
    H.expect(key2 == "groups.leadno" and L.second(gy, G.now()) == M[2].id, "one who will not says no, and is not your second (" .. tostring(key2) .. ")")
    c = talkWith(M[2])
    key, _, picks = T.enter(c, "groups.second", nil, nil)
    H.expect(key == "groups.leadis" and pick(c, picks, "you") == "not offered", "your second knows they are; you are not offered to ask them again")
    key2 = pick(c, picks, "all")
    H.expect((key2 == "groups.waysglad" or key2 == "groups.wayssour") and HN.Ways.of(gy, "say", G.now()) == "all" and select(2, L.second(gy, G.now())) == "voted", "you tell them to settle it among themselves: they answer to that, and it is so (" .. tostring(key2) .. ")")
    -- one of yours brings it up
    L.mine(YOU).ways = { say = { v = "strong", at = G.now() } }
    L.mine(YOU).lt = nil
    G.touch()
    c = talkWith(M[2])
    key, _, picks = T.enter(c, "groups.whosecond", nil, nil)
    key2 = pick(c, picks, "you")
    H.expect(key == "groups.waysask" and key2 == "groups.leadyes" and L.second(gy, G.now()) == M[2].id, "nobody named where you name them: one of yours asks, and you can answer \"you\" (" .. tostring(key) .. ", " .. tostring(key2) .. ")")
    T.wording = wording
    nothingFailed({ "lead", "ways", "thread", "talk" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- You die
    ---------------------------------------------------------------------
    -- with people who only went along with you
    L, G, R, H2, S, V, P, T = world()
    local c1, c2, c3 = person(nil, false, 100, 100), person(nil, false, 100, 100), person(nil, false, 100, 100)
    for _, r in ipairs({ c1, c2, c3 }) do r.party = { w = YOU, at = 1, why = "love" } end
    HN.Party.touch(); G.touch(); G.sync()
    gy = G.of(YOU)
    L.mine(YOU).ways = { say = { v = "strong", at = G.now() } }
    L.mine(YOU).lt = { id = c2.id, how = "chosen", at = G.now() }
    H.expect(gy ~= nil and L.of(gy, G.now()) == YOU and L.second(gy, G.now()) == c2.id, "(three who go along with you, and no house: yours to lead, and one of them your second)")
    local heir = L.youDied(YOU)
    H.expect(heir == c2.id and G.of(YOU) == nil and c2.party == nil and c1.party ~= nil and c1.party.w == c2.id and c3.party.w == c2.id, "you die: they go along with your second now, and nobody goes along with the dead")
    H.expect(c1.grp ~= nil and c1.grp == c2.grp and c1.grp == c3.grp and not G.isYours(c1.grp) and L.of(c1.grp, G.now()) == c2.id, "they are one group still, your second leads it, and it is nobody's \"yours\"")
    nothingFailed({ "lead", "group", "party", "recruit", "parley" })
    HN.removeAll()

    -- what stood between your house and others stays with the house
    L, G, R, H2, S, V, P, T = world()
    E, W = HN.Envoy, HN.War
    local A, ga = folk(3, 1400)
    M, gy = yourHouse(2, 1000, nil, 1)
    E.pact("debt", ga, gy, { kind = "food", v = 2, n = 1, due = G.now() + 1440 }, G.now())
    E.makeTruce(ga, gy, G.now())
    P.sideCheck(YOU)
    P.sign(YOU, { k = "told", from = ga, by = M[1].id, what = "warn", at = G.now() })
    local n0 = 0
    for _ in pairs(E.all()) do n0 = n0 + 1 end
    L.youDied(YOU)
    local g = M[1].grp
    local yoursLeft, theirs = 0, 0
    for _, pc in pairs(E.all()) do
        if pc.from == YOU or pc.to == YOU then yoursLeft = yoursLeft + 1 end
        if pc.from == g or pc.to == g then theirs = theirs + 1 end
    end
    H.expect(n0 >= 2 and yoursLeft == 0 and theirs == n0 and E.truce(ga, g, G.now()) ~= nil, "you die: the truce and the debt are the house's still, not your next character's (" .. theirs .. " of " .. n0 .. ")")
    H.expect(P.sideCheck(YOU) == false and #P.signs(YOU) == 0 and S.houses("grpLead")[YOU] == nil, "and nothing waits to be told to whoever you are next")
    nothingFailed({ "lead", "group", "recruit", "parley", "envoy" })
    HN.removeAll()

    -- your people in two houses: one house from then on
    L, G, R, H2, S, V, P, T = world()
    local hh
    M, gy, hh = yourHouse(2, 1000, nil, 1)
    local hh2 = H2.found({ b = "yours2", x = 1010, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh2].you = { player = true }
    local N1 = person(nil, false, 1010, 100)
    H2.moveIn(N1, hh2, "love", YOU)
    G.touch(); G.sync()
    HN.Base.all()["b1"] = { who = YOU, n = "x", at = 1, x = 1000, y = 100, areas = { { 990, 90, 1020, 110 } }, parts = {}, b = { yours = { 995, 95, 1005, 105 }, yours2 = { 1008, 95, 1015, 105 } } }
    H.expect(G.of(YOU) ~= nil and N1.grp == M[1].grp, "(two houses of yours are one group while you live)")
    heir = L.youDied(YOU)
    H.expect(heir == M[1].id and N1.hh == M[1].hh and N1.grp == M[1].grp and M[2].grp == M[1].grp and L.of(M[1].grp, G.now()) == M[1].id, "you die: who lived in your other house lives with your second now, and they are one group that your second leads")
    H.expect(HN.Base.all()["b1"].who == M[1].hh and HN.Base.theirs(N1, HN.Base.all()["b1"]) == true and HN.Base.theirs(M[2], HN.Base.all()["b1"]) == true, "and the base is theirs, all of them")
    HN.Base.all()["b1"] = nil
    nothingFailed({ "lead", "group", "recruit", "parley", "house" })
    HN.removeAll()

    -- a place of your own beside the house you moved into: no mark of yours is left anywhere
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 5000)
    R.youJoin(YOU, ga, G.now())
    hh2 = H2.found({ b = "yours2", x = 1010, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh2].you = { player = true }
    N1 = person(nil, false, 1010, 100)
    H2.moveIn(N1, hh2, "love", YOU)
    G.touch(); G.sync()
    L.youDied(YOU)
    local marks = 0
    for _, o in pairs(S.houses("hh")) do if (o.you ~= nil and o.you[YOU]) or (o.joined ~= nil and o.joined[YOU]) then marks = marks + 1 end end
    H.expect(marks == 0 and G.of(YOU) == nil, "you die with a place of your own beside the house you moved into: neither is yours any more")
    nothingFailed({ "lead", "group", "recruit", "parley", "house" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- Whose house it was
    ---------------------------------------------------------------------
    -- one of theirs comes along with you: their house is not yours to lead
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 5000)
    HN.Party.join(A[2], YOU, "love")
    G.touch(); G.sync()
    g = G.of(YOU)
    H.expect(g ~= nil and g == A[1].grp and L.of(g, G.now()) ~= YOU and S.get(L.of(g, G.now())) ~= nil and G.youLead(g) == false, "one of a house of three comes along with you: the house is theirs still, and one of them leads it")
    H.expect(L.second(g, G.now()) == nil and T.facts["lead.can"](talkWith(A[1])) == false and T.facts["lead.mine"](talkWith(A[2])) == false, "you have no second among them, and cannot name one")
    nothingFailed({ "lead", "group", "party" })
    HN.removeAll()

    -- you move in and bring more people than they are: one of theirs leads; when none of them is left, you do
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(2, 5000)
    M, gy = yourHouse(3, 1000, { { nerve = 95 }, { nerve = 95 }, { nerve = 95 } })
    for _, m in ipairs(M) do for _ = 1, 12 do HN.Grudge.deed(m, YOU, "saved") end end
    for _, a in ipairs(M) do for _, b in ipairs(M) do if a ~= b then for _ = 1, 6 do HN.Grudge.deed(a, b.id, "saved") end end end end
    R.youJoin(YOU, ga, G.now())
    G.sync()
    g = G.of(YOU)
    local lead = L.of(g, G.now())
    local came = 0
    for _, m in ipairs(M) do if m.grp == g then came = came + 1 end end
    H.expect(came >= 2 and (lead == A[1].id or lead == A[2].id) and G.says(g, G.now()).top ~= lead, "you move in with more people than they are: one of those whose house it was leads it, though one of yours is listened to more (" .. came .. " came)")
    S.remove(A[1].id); S.remove(A[2].id)
    H2.touch(); G.touch(); G.sync()
    g = G.of(YOU)
    H.expect(g ~= nil and L.of(g, G.now()) == YOU and G.youLead(g) == true and T.facts["lead.mine"](talkWith(S.get(G.members(g)[1]))) == true, "none of those whose house it was is left: it is yours to lead")
    nothingFailed({ "lead", "group", "recruit", "house" })
    HN.removeAll()

    -- in a house somebody else leads, you have no roof to offer; and it does not walk out on you
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(2, 5000)
    local B, gb = folk(4, 5400, { kindness = 80 })
    HN.Base.all()["b1"] = { who = YOU, n = "x", at = 1, x = 100, y = 100, areas = { { 90, 90, 110, 110 } }, parts = {}, b = { yours = { 95, 95, 105, 105 } } }
    H.expect(T.facts["you.have.roof"](talkWith(B[1])) == true, "(with a base, and living nowhere else, you have a roof to offer)")
    R.youJoin(YOU, ga, G.now())
    G.sync()
    g = G.of(YOU)
    c = talkWith(B[1])
    H.expect(T.facts["you.have.roof"](c) == false and P.words.comelive(c, gb, YOU, G.side(YOU), G.now()) == "no" and B[1].hh ~= A[1].hh, "living in a house somebody else leads, you cannot ask others in: it is not yours to fill")
    know(A, B); fond(A, B, 8); fond(B, A, 8)
    HN.Commons.SHORT.food = function() return 1 end
    hours(1 / 30)
    hours(1)
    H.expect(R.plight(g, G.now()) >= R.PLIGHT and G.standing(g, gb, G.now()).like >= R.ASK_LIKE, "(the house you live in is small, starving, and has friends with room)")
    H.expect(R.think(g, G.get(g), G.now()) ~= "join" and HN.Envoy.busy(g) == nil, "it does not get up and move in with them, and leave you standing in an empty house")
    HN.Base.all()["b1"] = nil
    nothingFailed({ "lead", "group", "recruit", "house", "envoy" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- At the door
    ---------------------------------------------------------------------
    -- answered: they do not come with the same thing again
    L, G, R, H2, S, V, P, T = world()
    E, W = HN.Envoy, HN.War
    A, ga = folk(3, 1400)
    M, gy = yourHouse(1, 1000, { { kindness = 90 } }, 1)
    V.know(ga, YOU, V.yourHome(YOU))
    fond(M, A, 6)
    G.get(ga).intent = { k = "ask", to = gy, d = { kind = "food" }, at = G.now() }
    local v = call(V, ga, "ask", { A[1] }, { kind = "food" })
    H.expect(v.res == "given" and v.ans ~= nil and G.get(ga).intent == nil, "your second has answered them: it is not in their minds to come and ask again")
    V.absent(v, G.now())
    H.expect(#signOf(P, "told") == 1 and signOf(P, "owed")[1].owe == P.GIVE, "(and an answer is given once, whatever brings them before the door again)")
    -- what is owed to one group is one thing; what somebody has to tell you is not pushed out by it
    home(V, v)
    for i = 1, 6 do
        P.sign(YOU, { k = "owed", from = ga, by = M[1].id, owe = 1, who = { A[1].id }, at = G.now() })
        P.sign(YOU, { k = "told", from = ga, by = M[1].id, what = "warn", at = G.now() + i })
    end
    H.expect(#signOf(P, "owed") == 1 and signOf(P, "owed")[1].owe == P.GIVE + 6 and #signOf(P, "told") == 7, "what one group is owed out of your store is one thing, however often it was given")
    for i = 1, 4 do P.sign(YOU, { k = "told", from = ga, by = M[1].id, what = "trade", at = G.now() + 10 + i }) end
    H.expect(#signOf(P, "told") == P.SIGNS and #signOf(P, "owed") == 1, "more to tell than anybody keeps in mind: the oldest goes, never what is owed")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- water, or no store: not theirs to give
    L, G, R, H2, S, V, P, T = world()
    E, W = HN.Envoy, HN.War
    A, ga = folk(4, 1400, { nerve = 85, temper = 85 })
    for _, a in ipairs(A) do give(a, "Base.BaseballBat") end
    M, gy = yourHouse(1, 1000, { { nerve = 30 } }, 1)
    V.know(ga, YOU, V.yourHome(YOU))
    v = call(V, ga, "demand", { A[1], A[2] }, { kind = "water", why = "need" })
    H.expect(v.res == "heard" and #signOf(P, "owed") == 0 and signOf(P, "told")[1].res == nil, "a demand for water: there is no water in the food store to pay with; it is kept for you")
    home(V, v)
    for i = #P.signs(YOU), 1, -1 do P.signs(YOU)[i] = nil end
    M[1].home.box = nil
    v = call(V, ga, "demand", { A[1], A[2] }, { kind = "food", why = "need" })
    H.expect(V.yourStore(YOU) == nil and v.res == "heard" and #signOf(P, "owed") == 0, "a house with no food store: nothing is promised out of it")
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- what is brought goes to the one who answers; a sign nobody can tell any more is told by another of yours
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 1400)
    M, gy = yourHouse(2, 1000, nil, 2)
    V.know(ga, YOU, V.yourHome(YOU))
    v = V.start(ga, "gift", YOU, { A[1] }, { kind = "food" }, G.now())
    give(A[1], "Base.TinnedBeans", 2)
    for _, e in ipairs(A[1].inv) do if e.t == "Base.TinnedBeans" then e.cg = v.id end end
    run(V, v, function() return v.leg ~= "in" end)
    H.expect(v.res == "taken" and has(M[2], "Base.TinnedBeans") == 2 and has(M[1], "Base.TinnedBeans") == 0, "what is brought is in the hands of the one who answered the door")
    H.expect(T.facts["news.callers"](talkWith(M[1])) == false and T.facts["news.callers"](talkWith(M[2])) == true, "(the one who was there has it to tell)")
    S.remove(M[2].id)
    H2.touch(); G.touch(); G.sync()
    H.expect(T.facts["news.callers"](talkWith(M[1])) == true and T.facts["news.took"](talkWith(M[1])) == true and T.facts["news.callers"](talkWith(A[2])) == false, "the one who had it to tell is dead: another of yours tells you; a stranger does not")
    -- what is owed to people who are no more stays in the store
    P.sign(YOU, { k = "owed", from = "grp999", by = M[1].id, owe = 3, who = { "n999" }, at = G.now() })
    local apples = {}
    for i = 1, 5 do apples[i] = instanceItem("Base.Apple") end
    local box = H.java("ItemContainer", { getItems = function() return jlist(apples) end, setDrawDirty = function() end,
        DoRemoveItem = function(_, it) for i = #apples, 1, -1 do if apples[i] == it then table.remove(apples, i) end end end })
    V.yourStore = function() return { x = 1000, y = 100, z = 0 } end
    HN.Places.onSquare = function() return {} end
    HN.Larder.container = function() return box end
    placePlayer(1000.5, 100.5)
    P.seek()
    H.expect(#apples == 5 and #signOf(P, "owed") == 0, "food owed to people who are no more: nobody comes for it, and it is not thrown away")
    placePlayer(100.5, 100.5)
    nothingFailed({ "lead", "visit", "parley", "envoy", "war" })
    HN.removeAll()

    -- in a house somebody else leads, what callers come with is not put to you
    L, G, R, H2, S, V, P, T = world()
    A, ga = folk(3, 1000)
    B, gb = folk(2, 1400)
    V.yourHome = function() return { x = 1000, y = 100, z = 0 } end
    v = V.start(gb, "ask", YOU, { B[1] }, { kind = "food" }, G.now())
    v.leg = "door"
    c = talkWith(B[1])
    H.expect(v ~= nil and P.matter(c) ~= nil, "(living by yourself, what a caller comes with is put to you)")
    V.over(v, "test")
    R.youJoin(YOU, ga, G.now())
    G.sync()
    v = V.start(gb, "ask", YOU, { B[1] }, { kind = "food" }, G.now())
    v.leg = "door"
    c = talkWith(B[1])
    H.expect(v ~= nil and P.matter(c) == nil, "living in a house somebody else leads, it is not: they have come to see the one who leads")
    nothingFailed({ "lead", "visit", "parley", "recruit" })
    HN.removeAll()
end

local ok, err = pcall(groupsLead)
H.expect(ok, "who leads, and your second, ran to the end (" .. tostring(err) .. ")")
ok, err = pcall(groupsWays)
H.expect(ok, "the ways of a group ran to the end (" .. tostring(err) .. ")")
ok, err = pcall(groupsLeadReview)
H.expect(ok, "the readers' checks for who leads ran to the end (" .. tostring(err) .. ")")
end
