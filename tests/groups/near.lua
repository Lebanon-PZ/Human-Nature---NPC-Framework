-- Desk checks for groups near you (groups-near-plan.md, stage 1): HN_Visit, HN_Parley.
-- Not run by itself: tests/test_groups.lua puts it after tests/groups/checks.lua in the same
-- chunk, so the helpers there (session, person, household, hours, entry, give, stock) are these.

do
local YOU = "player"

-- A group of n who live at (hx, 100), with faces for you. Your home is wherever `home` says.
local function nearWorld(n, pa, hx)
    getText = getText or function(k) return k end
    session()
    HN.Commons.SHORT.water = function() return 0 end -- (water and weapons are not what these checks are about)
    HN.Commons.SHORT.arms = function() return 0 end
    local A = {}
    for i = 1, n or 3 do A[i] = person(pa, i == 1, hx or 1400, 100) end
    household(A[1], unpack(A, 2))
    HN.Group.sync()
    for _, a in ipairs(A) do HN.Meet.face(a, YOU, HN.Places.now()) end
    return A, A[1].grp
end
-- What you carry: a pack that the mod can look through and take from.
local function yourPack(types)
    local t = {}
    for _, name in ipairs(types) do
        local it = instanceItem(name)
        it.__methods.IsInventoryContainer = function() return false end
        it.__methods.isEquipped = function() return false end
        t[#t + 1] = it
    end
    local box = H.java("ItemContainer", {
        getItems = function() return jlist(t) end,
        Remove = function(_, it) for i = #t, 1, -1 do if t[i] == it then table.remove(t, i) end end end,
        AddItem = function(_, it) t[#t + 1] = it; return it end })
    player.__methods.getInventory = function() return box end
    return t
end
local function has(rec, t)
    local n = 0
    for _, e in ipairs(rec.inv or {}) do if e.t == t then n = n + 1 end end
    return n
end
local function run(V, v, stop, most)
    for _ = 1, most or 200 do
        hours(1 / 6)
        V.step(HN.now())
        if stop() then return true end
    end
    return false
end
local function talkWith(rec) return { id = rec.id, rec = rec, st = { talk = {} }, who = YOU, player = player, known = {} } end

local function groupsNear()
    ---------------------------------------------------------------------
    -- 1. They have to know where you live; the walk; an empty door; home
    ---------------------------------------------------------------------
    REAL_TALK = true -- (once: with the mod's real talk, to see that these threads are in it)
    local A, ga = nearWorld()
    REAL_TALK = nil
    local V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    H.expect(V ~= nil and P ~= nil and T.data.threads["groups.ask"] ~= nil and T.data.threads["groups.demand"] ~= nil and T.data.threads["groups.call"] ~= nil, "the files load, and the talk about it is there though it was read first")
    local home = { x = 1000, y = 100, z = 0 }
    V.yourHome = function() return home end
    V.yourStore = function() return nil end
    H.expect(E.intend(ga, "warn", YOU, nil, G.now()) == true and V.from(ga) == nil, "they have a warning for you in mind and do not know where you live: nobody sets out")
    local none, why = V.plan(ga, G.now())
    H.expect(none == nil and why == "where", "(the plan says so)")
    V.know(ga, YOU, home)
    H.expect(V.knowsYou(ga, YOU) ~= nil, "one of them has seen where you live")
    home.x = 1040
    H.expect(V.knowsYou(ga, YOU) == nil, "you move: what they knew is no good any more")
    home.x = 1000
    H.expect(S.houseCount("grpVisit") == 0, "(the store has counted: no visits)")
    local v = V.plan(ga, G.now())
    H.expect(S.houseCount("grpVisit") == 1, "the store is told of a visit as it begins: after a load, too, they are seen to")
    H.expect(v ~= nil and v.k == "warn" and #v.who == 1 and v.leg == "in" and v.to == YOU, "knowing it, one of them sets out with the warning")
    local r = S.get(v.who[1])
    H.expect(r.vis ~= nil and r.vis.id == v.id and r.pp ~= nil and r.pp.k == "visit" and E.busy(ga) == v, "whoever went is out, and their people send nobody else meanwhile")
    H.expect(select(2, V.start(ga, "ask", YOU, { A[2] }, { kind = "food" }, G.now())) == "busy" and A[2].vis == nil, "(a second visit is refused, and nobody is marked for it)")
    local x0, t0 = r.x, G.now()
    V.step(HN.now()); hours(0.5); V.step(HN.now())
    H.expect(r.x < x0 and math.abs((x0 - r.x) - 30 / HN.Paper.walkMinutes(1)) < 3, "half an hour on they are on the way, at a walk (" .. x0 .. " to " .. r.x .. ")")
    H.expect(pcall(serialize, live), "a visit under way can be saved")
    H.expect(run(V, v, function() return v.leg ~= "in" end) and v.leg == "out" and v.res == "nobody" and math.abs(r.x - 1000) <= V.STOP + 1, "outside your house, nobody to be seen for an hour: they turn for home")
    H.expect(G.now() - t0 >= HN.Paper.walkMinutes(400) + V.WAIT - 15, "(the walk, and then the hour: " .. HN.round(G.now() - t0) .. " minutes)")
    local signs = P.signs(YOU)
    H.expect(#signs == 1 and signs[1].k == "note" and signs[1].what == "warn" and signs[1].from == ga and signs[1].put == nil, "they leave a note, to be laid there when the ground is next there")
    H.expect(((G.get(ga).mem or {})[YOU] or {}).warned == nil, "a note nobody has read is no warning yet")
    H.expect(run(V, v, function() return V.all()[v.id] == nil end) and r.vis == nil and r.pp == nil and r.x == A[1].home.x and V.last.res == "nobody" and E.busy(ga) == nil, "home again: their own life goes on")
    H.expect(S.houseCount("grpVisit") == 0, "and the store knows there is none now: nothing is looked at every second for nothing")
    H.expect(V.plan(ga, G.now()) == nil, "(what they had in mind is not sent twice: they called a day ago)")
    -- you come home and find the note
    local laid = nil
    V.note = function(x, y, z, text) laid = { x = x, y = y, text = text } return true end
    P.seek()
    H.expect(laid == nil, "far from home, nothing is laid anywhere")
    placePlayer(1010.5, 100.5)
    P.seek()
    H.expect(laid ~= nil and laid.x == signs[1].x and type(laid.text) == "string" and #P.signs(YOU) == 1, "the ground is there again: the note lies at the door")
    P.seek()
    H.expect(#P.signs(YOU) == 1 and P.knowOf(YOU, ga) == nil, "from ten steps off you have not found it")
    placePlayer(signs[1].x + 0.5, signs[1].y + 0.5)
    P.seek()
    local k = P.knowOf(YOU, ga)
    H.expect(#P.signs(YOU) == 0 and k ~= nil and k.log[1].k == "warn" and k.log[1].res == "note" and G.get(ga).mem[YOU].warned ~= nil, "you stand by it: now you have read it, and the warning stands")
    placePlayer(100.5, 100.5)
    local w1 = V.start(ga, "warn", YOU, { A[3] }, nil, G.now())
    w1.leg = "door"
    V.step(HN.now())
    H.expect(w1.leg == "in" and #P.signs(YOU) == 0 and V.all()[w1.id] ~= nil, "they stood before your house in person and are not there any more (you left, or the game was loaded): they begin again, and nothing is settled behind your back")
    w1.leg, w1.res = "loot", "won"
    V.step(HN.now())
    signs = P.signs(YOU)
    H.expect(w1.leg == "out" and #signs == 1 and signs[1].k == "raid" and signs[1].owe == V.BAGS, "raiders who had the house when you ran: what they could carry is owed to them, once")
    P.signs(YOU)[1] = nil
    V.over(w1, "test")
    local d1 = V.start(ga, "demand", YOU, { A[1], A[2] }, { kind = "food", why = "need" }, G.now())
    H.expect(d1 ~= nil and run(V, d1, function() return d1.leg ~= "in" end) and d1.res == "nobody" and #P.signs(YOU) == 0, "people with a demand who find nobody leave no note")
    nothingFailed({ "visit", "parley", "envoy", "war" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 2. Somebody of yours is in, and tells you
    ---------------------------------------------------------------------
    A, ga = nearWorld()
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    local hh = HN.House.found({ b = "yours", x = 1000, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    local mine = person(nil, false, 1000, 100)
    HN.House.moveIn(mine, hh, "love", YOU)
    mine.home.box = { x = 1000, y = 100, z = 0 }
    G.sync()
    local gy = G.side(YOU)
    H.expect(G.isYours(gy) and V.yourHome(YOU) ~= nil and V.yourHome(YOU).x == 1000 and V.yourHome(YOU).b == "yours", "your home is the house you share")
    V.know(ga, YOU, V.yourHome(YOU))
    C.SHORT.food = function() return 1 end
    H.expect(E.intend(ga, "ask", gy, { kind = "food" }, G.now()) == true and V.from(ga) ~= nil and V.from(ga).k == "ask", "they mean to ask you for food, and know the way: somebody sets out the same hour")
    v = V.from(ga)
    H.expect(run(V, v, function() return v.leg ~= "in" end) and (v.res == "given" or v.res == "no"), "you are far off, and one of yours is in: the one who stands in for you answers them (tests/groups/lead.lua)")
    signs = {}
    for _, s in ipairs(P.signs(YOU)) do if s.k == "told" then signs[#signs + 1] = s end end
    H.expect(#signs == 1 and signs[1].by == mine.id and signs[1].what == "ask" and signs[1].res == v.res, "and that one has it to tell you")
    local c = talkWith(mine)
    H.expect(T.facts["news.callers"](c) == true and T.facts["news.ask"](c) == true and T.facts["news.warn"](c) == false and T.facts["news.callers"](talkWith(A[2])) == false, "only the one who was there brings it up, and says what it was")
    T.effects["news"](c, "told")
    k = P.knowOf(YOU, ga)
    H.expect(k.log[1].k == "ask" and k.log[1].res == v.res and k.log[1].how == "told" and T.facts["news.callers"](c) == false, "told once: it is in what you know of them, and not brought up again")
    nothingFailed({ "visit", "parley", "envoy", "war" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 3. A raid while you are out: what they could carry is owed, and taken when you stand there
    ---------------------------------------------------------------------
    A, ga = nearWorld(4, { nerve = 85, temper = 85, kindness = 20 })
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    home = { x = 1000, y = 100, z = 0 }
    V.yourHome = function() return home end
    V.yourStore = function() return nil end
    for _, a in ipairs(A) do give(a, "Base.BaseballBat") end
    G.note(ga, YOU, { k = "before", v = -60, what = "what went before" })
    hours(1)
    H.expect(W.onRaid(ga, YOU, {}) == false, "they would come at you, and do not know where you live: nobody goes")
    V.know(ga, YOU, home)
    H.expect(W.onRaid(ga, YOU, {}) == true and V.from(ga) ~= nil and V.from(ga).k == "raid", "knowing it, they set out")
    v = V.from(ga)
    H.expect(#v.who == 2, "half of them at most: somebody keeps the house (" .. #v.who .. ")")
    H.expect(run(V, v, function() return v.leg ~= "in" end) and v.res == "won", "nobody home: the house is theirs for the taking")
    signs = P.signs(YOU)
    H.expect(#signs == 1 and signs[1].k == "raid" and signs[1].owe == 2 * V.BAGS and #signs[1].who == 2, "what they could carry is owed to them: nothing has left your store on paper")
    H.expect(#G.reasons(ga, YOU) >= 2, "(and some of their anger is spent)")
    run(V, v, function() return V.all()[v.id] == nil end)
    H.expect(V.all()[v.id] == nil and S.get(signs[1].who[1]).vis == nil, "they are home")
    -- you come home: the store
    local apples = {}
    for i = 1, 10 do apples[i] = instanceItem("Base.Apple") end
    local box = H.java("ItemContainer", { getItems = function() return jlist(apples) end, setDrawDirty = function() end,
        DoRemoveItem = function(_, it) for i = #apples, 1, -1 do if apples[i] == it then table.remove(apples, i) end end end })
    V.yourStore = function() return { x = 1000, y = 100, z = 0 } end
    HN.Places.onSquare = function() return {} end
    HN.Larder.container = function() return box end
    P.seek()
    H.expect(#apples == 10 and #P.signs(YOU) == 1, "while you are away the store is as you left it")
    placePlayer(1000.5, 100.5)
    P.seek()
    local got = 0
    for _, id in ipairs(signs[1] ~= nil and signs[1].who or v.who) do got = got + has(S.get(id), "Base.Apple") end
    H.expect(#apples == 2 and got == 8 and #P.signs(YOU) == 0, "you stand before it: eight apples are gone, what two could carry, and are in the packs of those who came (" .. got .. ")")
    k = P.knowOf(YOU, ga)
    H.expect(k.log[1].k == "raid" and k.log[1].res == "looted", "and you know what happened here")
    V.AWAY = false
    hours(24 * 4)
    V.memo(ga, YOU).calledAt = nil
    W.onRaid(ga, YOU, {})
    v = V.from(ga)
    H.expect(v ~= nil and run(V, v, function() return v.leg ~= "in" end) and v.res == "nobody" and #P.signs(YOU) == 0, "with raids on an empty house switched off they find nobody, and nothing is owed")
    V.AWAY = true
    nothingFailed({ "visit", "parley", "envoy", "war" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 4. At your door: what they say counts when said, what you answer when answered
    ---------------------------------------------------------------------
    local function door(kind, who, data, n, pa)
        local B, gb = nearWorld(n or 3, pa, 140)
        V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
        V.yourHome = function() return { x = 100, y = 100, z = 0 } end
        V.yourStore = function() return nil end
        V.attack = function(x) x.attacked = true end
        local list = {}
        for i = 1, who do list[i] = B[i] end
        local x = V.start(gb, kind, YOU, list, data, G.now())
        x.leg = "door"
        return B, gb, x, talkWith(B[1])
    end
    local B, gb, c2
    -- asking
    B, gb, v, c2 = door("ask", 1, { kind = "food" })
    C.SHORT.food = function() return 1 end
    yourPack({})
    H.expect(T.facts["envoy.ask"](c2) == true and T.facts["envoy.warn"](c2) == false and T.facts["envoy.answered"](c2) == false and T.facts["you.have.asked"](c2) == false, "whoever speaks has an asking for you; with nothing on you there is nothing to give")
    H.expect(T.facts["envoy.ask"](talkWith(B[2])) == false, "somebody of theirs who stayed home has nothing to bring up")
    local pack = yourPack({ "Base.Apple", "Base.Apple", "Base.Apple", "Base.Apple", "Base.Bandage" })
    c2.known = {}
    H.expect(T.facts["you.have.asked"](c2) == true and HN.Talk.cameHook(B[1], c2.st) == true and HN.Talk.cameHook(B[2], {}) == false, "with apples on you there is; and one who came to say something will talk, grudge or not")
    T.effects["envoy"](c2, "said")
    H.expect(v.said == true and c2.st.talk.parley == v and P.knowOf(YOU, gb).w ~= nil, "it is said: from now on it counts, and you have seen how they take you")
    T.effects["envoy"](c2, "give")
    H.expect(#pack == 2 and has(B[1], "Base.Apple") == 3 and v.res == "given" and v.ans == "give", "you give: three apples are theirs, the bandage and one apple are still yours")
    local rs = G.reasons(gb, YOU)
    H.expect(#rs == 1 and rs[1].r.k == "gift" and rs[1].v > 0 and rs[1].r.by == YOU and rs[1].r.src == B[1].id and rs[1].r.told ~= true, "it is remembered for you: by the one who was there, until they are home")
    T.effects["envoy"](c2, "no")
    H.expect(v.res == "given" and #G.reasons(gb, YOU) == 1 and T.facts["envoy.answered"](c2) == true, "an answer is given once")
    H.expect(P.knowOf(YOU, gb).log[1].k == "ask" and P.knowOf(YOU, gb).log[1].res == "given", "and it is in what you know of them")
    HN.removeAll()
    B, gb, v, c2 = door("ask", 1, { kind = "food" })
    pack = yourPack({ "Base.Apple", "Base.Apple" })
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "lend")
    local debts = E.pacts(gb, YOU, "debt")
    H.expect(v.res == "lent" and #pack == 0 and #debts == 1 and debts[1].kind == "food" and debts[1].v > 0 and debts[1].n == 2, "lent: they owe you what they took")
    HN.removeAll()
    B, gb, v, c2 = door("ask", 1, { kind = "food" })
    yourPack({})
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "none")
    H.expect(v.res == "none" and #G.reasons(gb, YOU) == 0 and G.slot(gb, YOU).has.food == false, "none to spare: nobody holds that against you, and they know not to ask again soon")
    HN.removeAll()
    B, gb, v, c2 = door("ask", 1, { kind = "food" })
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "no")
    rs = G.reasons(gb, YOU)
    H.expect(v.res == "no" and #rs == 1 and rs[1].v < 0 and rs[1].r.k == "refused", "sent off: that they hold against you")
    HN.removeAll()

    -- a warning
    B, gb, v, c2 = door("warn", 1, nil)
    H.expect(T.facts["envoy.warn"](c2) == true and ((G.get(gb).mem or {})[YOU] or {}).warned == nil, "a warning on its way is not a warning yet")
    T.effects["envoy"](c2, "said")
    H.expect(G.slot(gb, YOU).warned ~= nil, "said to your face: now you are warned")
    T.effects["envoy"](c2, "promise")
    H.expect(v.res == "promised" and #E.pacts(YOU, gb, "promise") == 1, "you say it will not happen again: a promise they hold you to")
    HN.removeAll()
    B, gb, v, c2 = door("warn", 1, nil)
    P.yourMight = function() return 400 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "threat")
    rs = G.reasons(gb, YOU)
    H.expect(v.res == "cowed" and T.facts["envoy.cowed"](c2) == true and #rs == 1 and rs[1].f > 0 and rs[1].v == 0, "you threaten them and look it: they are afraid, and go")
    HN.removeAll()
    B, gb, v, c2 = door("warn", 1, nil)
    P.yourMight = function() return 5 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "threat")
    rs = G.reasons(gb, YOU)
    H.expect(v.res == "angered" and T.facts["envoy.cowed"](c2) == false and #rs == 1 and rs[1].v < 0, "you threaten them and do not look it: it is one more thing against you")
    HN.removeAll()

    -- a demand
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" })
    pack = yourPack({ "Base.Apple", "Base.Apple", "Base.Apple", "Base.Apple" })
    H.expect(T.facts["envoy.demand"](c2) == true and T.facts["you.have.toll"](c2) == true and W.of(gb, YOU) == nil, "two of them with a demand; you carry enough to settle it; nothing stands until it is said")
    H.expect(T.facts["envoy.demand"](talkWith(B[2])) == false and HN.Talk.cameHook(B[2], {}) == false, "the one who came along is not the one to talk to")
    T.effects["envoy"](c2, "said")
    H.expect(W.of(gb, YOU) ~= nil and W.of(gb, YOU).asked ~= nil, "said: the demand stands")
    T.effects["envoy"](c2, "pay")
    H.expect(v.res == "gave" and #pack == 1 and has(B[1], "Base.Apple") == 3 and W.of(gb, YOU).step == nil and T.facts["envoy.settled"](c2) == true and V.takeHook(v) == false, "you pay: three things, and it ends there")
    HN.removeAll()
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" })
    P.yourMight = function() return 1000 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "no")
    H.expect(v.res == "refused" and W.of(gb, YOU).step == "raid" and v.take == nil and V.takeHook(v) == false, "you refuse, and look too strong for the two of them: they go, and will come another day")
    HN.removeAll()
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" }, 4, { temper = 80, kindness = 30 })
    P.yourMight = function() return 5 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "no")
    H.expect(v.res == "refused" and v.take == true and T.facts["envoy.takes"](c2) == true, "you refuse, alone and unarmed before two with a temper: they will take it now")
    H.expect(V.takeHook(v) == true and V.takeHook(v) == false, "(the door hears that once)")
    HN.removeAll()
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" })
    pack = yourPack({ "Base.Apple", "Base.Apple" })
    C.SHORT.food = function() return 0 end
    P.yourMight = function() return 1000 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "less")
    H.expect(v.res == "gave" and #pack == 1 and has(B[1], "Base.Apple") == 1, "less than they asked, and they are not badly off: they settle for it")
    HN.removeAll()
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" })
    pack = yourPack({ "Base.Apple", "Base.Apple" })
    C.SHORT.food = function() return 1 end
    P.yourMight = function() return 1000 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "less")
    H.expect(v.res == "refused" and #pack == 1 and W.of(gb, YOU).step == "raid", "less than they asked, and they are starving: they keep it, and it is not enough")
    HN.removeAll()
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" })
    P.yourMight = function() return 1000 end
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "threat")
    H.expect(v.res == "cowed" and W.of(gb, YOU).step == nil and W.cost(gb, YOU) >= W.COST.lost * 0.9, "you face them down: they back off, and it has cost them")
    HN.removeAll()
    B, gb, v, c2 = door("demand", 2, { kind = "food", why = "need" }, 4, { temper = 80, kindness = 30 })
    P.yourMight = function() return 5 end
    T.effects["envoy"](c2, "said")
    P.unanswered(v, B[1], HN.now())
    H.expect(v.ans == "no" and v.res == "refused" and v.attacked == true, "a demand you walk away from is a no, and they will not have it")
    HN.removeAll()

    -- peace
    B, gb, v, c2 = door("truce", 1, nil)
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "yes")
    H.expect(v.res == "truce" and E.truce(gb, YOU, G.now()) ~= nil, "you take their peace: a truce")
    HN.removeAll()
    B, gb, v, c2 = door("truce", 1, nil)
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "no")
    rs = G.reasons(gb, YOU)
    H.expect(v.res == "no" and E.truce(gb, YOU, G.now()) == nil and #rs == 1 and rs[1].v < 0 and W.of(gb, YOU).suedAt ~= nil, "you send them off: no truce, and it is held against you a little")
    HN.removeAll()

    -- they pay back what they owe, with real things
    B, gb = nearWorld(3, nil, 140)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    V.yourHome = function() return { x = 100, y = 100, z = 0 } end
    C.SHORT.food = function() return 0 end
    stock(gb, "Base.Apple", 6)
    local debt = E.pact("debt", gb, YOU, { kind = "food", v = 0.5, n = 2, due = G.now() + 1440 }, G.now())
    H.expect(V.think(gb, G.get(gb), G.now()) == nil, "they owe you, and do not know where you live: nothing")
    V.know(gb, YOU, V.yourHome())
    H.expect(V.think(gb, G.get(gb), G.now()) == "pay", "they know where: somebody sets out with it")
    v = V.from(gb)
    local cargo = V.cargo(v)
    H.expect(v ~= nil and v.k == "pay" and #cargo >= 1 and C.count(gb, { "Base.Apple" }) == 6 - #cargo, "what they bring is out of their stores and in the carrier's pack")
    v.leg = "door"
    c2 = talkWith(S.get(v.who[1]))
    pack = yourPack({})
    H.expect(T.facts["envoy.pay"](c2) == true and T.facts["envoy.cargo"](c2) == true, "at the door: it is for you")
    T.effects["envoy"](c2, "said"); T.effects["envoy"](c2, "take")
    H.expect(#pack == #cargo and has(S.get(v.who[1]), "Base.Apple") == 0 and #V.cargo(v) == 0, "you take it: it is in your hands, and in nobody else's")
    H.expect((v.res == "paid" and #E.pacts(gb, YOU, "debt") == 0) or (v.res == "part" and #E.pacts(gb, YOU, "debt") == 1), "the debt is less by what they brought (" .. tostring(v.res) .. ")")
    HN.removeAll()

    -- met by chance: what their people have in mind
    B, gb = nearWorld(3, nil, 140)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    V.yourHome = function() return nil end
    E.intend(gb, "warn", YOU, nil, G.now())
    c2 = talkWith(B[2])
    H.expect(V.from(gb) == nil and T.facts["envoy.warn"](c2) == true and HN.Talk.cameHook(B[2], {}) == true, "you have no home they could come to: any of them you meet brings it up")
    T.effects["envoy"](c2, "said")
    H.expect(G.get(gb).intent == nil and G.slot(gb, YOU).warned ~= nil and c2.st.talk.parley ~= nil, "said: it is off their minds, and you are warned")
    T.effects["envoy"](c2, "promise")
    H.expect(#E.pacts(YOU, gb, "promise") == 1 and T.facts["envoy.answered"](c2) == true, "and your answer counts as at the door")
    E.intend(gb, "demand", YOU, { kind = "food" }, G.now() + 5 * 1440)
    H.expect(T.facts["envoy.demand"](talkWith(B[3])) == false, "a demand is not made by one of them alone in passing")
    nothingFailed({ "visit", "parley", "envoy", "war" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 5. You, to one of them
    ---------------------------------------------------------------------
    B, gb = nearWorld(3, { kindness = 80 }, 140)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    C.SHORT.food = function() return 0 end
    stock(gb, "Base.Apple", 6)
    G.note(gb, YOU, { k = "before", v = 60, what = "what went before" })
    hours(1)
    c2 = talkWith(B[2])
    pack = yourPack({})
    H.expect(T.facts["parley.group"](c2) == true and T.facts["parley.odds"](c2) == false, "one of a group that is not yours can be spoken to for it; there is no bad blood to end")
    T.effects["parley"](c2, "askfood")
    H.expect(c2.st.talk.pres == "gave" and T.facts["parley.gave"](c2) == true and #pack >= 1 and C.count(gb, { "Base.Apple" }) == 6 - #pack and #E.pacts(YOU, gb, "debt") == 0, "you ask friends for food: they give it, out of their stores into your hands (" .. #pack .. ")")
    H.expect(P.knowOf(YOU, gb).log[1].how == "out" and P.knowOf(YOU, gb).log[1].res == "gave", "(you know you asked, and what came of it)")
    local n0 = #pack
    c2.st.talk.pres = nil
    T.effects["parley"](c2, "askfood")
    H.expect(c2.st.talk.pres == "again" and T.facts["parley.again"](c2) == true and #pack == n0, "not twice in a day, and they say so")
    HN.removeAll()
    B, gb = nearWorld(3, { kindness = 20 }, 140)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    C.SHORT.food = function() return 0 end
    stock(gb, "Base.Apple", 6)
    G.note(gb, YOU, { k = "before", v = -40, what = "what went before" })
    hours(1)
    c2 = talkWith(B[2])
    pack = yourPack({})
    T.effects["parley"](c2, "askfood")
    H.expect(c2.st.talk.pres == "no" and #pack == 0 and C.count(gb, { "Base.Apple" }) == 6, "people who think little of you give you nothing")
    H.expect(T.facts["parley.odds"](c2) == true, "there is bad blood: you can offer to end it")
    T.effects["parley"](c2, "truce")
    H.expect(c2.st.talk.pres == "no" and E.truce(gb, YOU, G.now()) == nil, "they are not tired of it: no")
    P.yourMight = function() return 2000 end
    T.effects["parley"](c2, "warn")
    rs = G.reasons(gb, YOU)
    local fear = 0
    for _, x in ipairs(rs) do fear = fear + (x.f or 0) end
    H.expect(fear > 0 and (c2.st.talk.pres == "cowed" or c2.st.talk.pres == "promised"), "you warn them, and look it: they are afraid of you (" .. tostring(c2.st.talk.pres) .. ")")
    HN.removeAll()
    -- what you hand over while you owe them pays it off
    B, gb = nearWorld(3, nil, 140)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    E.pact("debt", YOU, gb, { kind = "food", v = 0.4, n = 1, due = G.now() + 1440 }, G.now())
    H.expect(P.paid(B[1], player, entry("Base.Bandage")) == false and #E.pacts(YOU, gb, "debt") == 1, "a bandage does not pay off food")

    local paid = false
    for _ = 1, 6 do if not paid then paid = P.paid(B[1], player, entry("Base.Apple")) end end
    H.expect(paid == true and #E.pacts(YOU, gb, "debt") == 0 and G.slot(gb, YOU).kept == 1 and P.knowOf(YOU, gb).log[1].res == "paid", "apples do: the debt is gone, and your word is worth more to them")
    local care = E.pact("debt", YOU, gb, { kind = "care", v = 1, n = 1, due = G.now() + 1440 }, G.now())
    H.expect(P.paid(B[1], player, entry("Base.Apple")) == false and #E.pacts(YOU, gb, "debt") == 1, "an apple does not pay off a bandage")
    E.drop(care)

    ---------------------------------------------------------------------
    -- 6. What you know
    ---------------------------------------------------------------------
    E.makeTruce(gb, YOU, G.now())
    E.pact("debt", gb, YOU, { kind = "water", v = 1, n = 1, due = G.now() + 1440 }, G.now())
    local stranger = person(nil, true, 3000, 100)
    household(stranger, person(nil, false, 3000, 100))
    G.sync()
    H.expect(#P.known(YOU) == 1 and P.known(YOU)[1].n == 0, "people who remember your face, and whom you have dealt with only through others: you know of them, and have seen none")
    for _, b in ipairs(B) do P.met(YOU, b) end
    local l = P.known(YOU)
    H.expect(#l == 1 and l[1].gid == gb and l[1].n == 3 and l[1].first ~= nil and l[1].truce ~= nil and l[1].owed == "water" and l[1].owe == nil and #l[1].log >= 1 and l[1].at == nil, "you know the group whose people you have met, what stands between you, and not where they live; a group you never met is not there")
    H.expect(pcall(serialize, live), "all of it can be saved")
    nothingFailed({ "visit", "parley", "envoy", "war", "group" })
    HN.removeAll()
end

---------------------------------------------------------------------------
-- 7. In person: the walk in, the door, the talk, a raid, the way home (HN_Visit's goal, driven
-- by hand: the walking itself is HN_Walk's, and is stood in for)
---------------------------------------------------------------------------
local function groupsNearDoor()
    local realPlayer, realNow = getSpecificPlayer, nil
    local A, ga, V, P, E, G, W, S, T, RT
    local clock, said, you, px, asleep, floor, woke
    local function world(n, pa)
        A, ga = nearWorld(n or 3, pa, 130)
        V, P, E, G, W, S, T, RT = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Store, HN.Thread, HN.RT
        px, asleep, floor, woke, said = 100.5, false, false, false, {}
        you = H.java("IsoPlayer", { getUsername = function() return "" end, getX = function() return px end, getY = function() return 100.5 end, getZ = function() return 0 end,
            isDead = function() return false end, isOnFloor = function() return floor end, isAsleep = function() return asleep end, forceAwake = function() woke = true asleep = false end,
            getVehicle = function() return nil end, isRunning = function() return false end, isSprinting = function() return false end, isAiming = function() return false end })
        getSpecificPlayer = function() return you end
        realNow = realNow or HN.now
        clock = HN.now() + 1000
        V.yourHome = function() return { x = 100, y = 100, z = 0 } end
        V.yourStore = function() return nil end
        HN.Talk.say = function(id, _, key) said[#said + 1] = key return true end
        HN.Goals.go = function(_, r, _, _, x, y) r.goalX, r.goalY = x, y return false end
        HN.Walk.halt = function(_, r) r.goalX = nil end
        local function sq(x, y, z) return { getX = function() return x end, getY = function() return y end, getZ = function() return z or 0 end, getRoom = function() return nil end } end
        HN.Body.findFreeSquare = function(x, y, z) return sq(x, y, z) end
        HN.Body.freeNear = function(x, y, z) return sq(x, y, z) end
        HN.Places.buildingOf = function() return nil end
        HN.Defend.yield = function(_, _, st) st.foe = nil end
        HN.Feud.fightOn = function(_, _, st, w) st.feud = { w = w, mode = "fight" } end
        HN.Feud.away = function(_, _, st) st.feud = nil end
        HN.Feud.finish = function(_, _, st) st.feud = nil end
    end
    -- somebody of theirs, in person
    local function inPerson(rec)
        local body = RT.buildBody(rec, true)
        return { rec = rec, body = body, st = RT.walkState(rec.id), s = rawget(body, "__state"), g = {} }
    end
    local function at(q, x, y) q.s.x, q.s.y, q.rec.goalX = x + 0.5, y + 0.5, nil end
    local function own(q, ms) clock = clock + (ms or 3000) return V.own(q.body, q.rec, q.st, q.g, clock) end
    local function lastSaid() return said[#said] or "" end

    -- a warning, said and answered
    world()
    local q = inPerson(A[1])
    local v = V.start(ga, "warn", "player", { A[1] }, nil, G.now())
    H.expect(V.score(A[1], q.st) == V.SCORE and V.score(A[2], {}) == 0 and A[1].pp == nil, "in person it is a goal like any other, for the one who goes")
    -- (found in the game: another file had a goal of the same name, and this one was never picked)
    local names, mineIn, doorIn = {}, false, false
    local twice = nil
    for _, goal in ipairs(HN.Goals.list) do
        if names[goal.name] then twice = goal.name end
        names[goal.name] = true
        if goal.score == V.score then mineIn = true end
        if goal.name == "door" and goal.kind == "door" then doorIn = true end
        if HN.Goals.byName[goal.name] ~= goal then twice = goal.name end
    end
    H.expect(mineIn and doorIn and twice == nil, "the goal is on the list they pick from, under a name nobody else has (" .. tostring(twice) .. ")")
    q.st.gThinkAt = nil
    HN.Goals.think(q.body, A[1], q.st, clock)
    H.expect(q.st.goal ~= nil and q.st.goal.goal.score == V.score, "and when they think what to do next, it is what they pick (" .. tostring(q.st.goal and q.st.goal.name) .. ")")
    q.st.goal = nil
    H.expect(own(q) == nil and A[1].goalX == 102 and A[1].goalY == 100 and v.leg == "in", "they walk to a spot before your house, on the side they come from")
    at(q, 102, 100)
    H.expect(own(q) == nil and v.leg == "door" and V.knowsYou(ga, "player") ~= nil, "there: they are at your door, and know the way from now on")
    HN.WalkUp.last = nil
    H.expect(own(q) == nil and q.st.toYou ~= nil and q.st.toYou.thread == "groups.warn" and q.st.toYou.player == you, "you are in: whoever speaks comes over to you with it")
    H.expect(HN.WalkUp.last ~= nil and HN.WalkUp.last.id == A[1].id, "(and the walk-up has its note of who is coming: it writes to it as they arrive)")
    local c = { id = A[1].id, rec = A[1], st = q.st, who = "player", player = you, known = {} }
    H.expect(T.facts["envoy.warn"](c) == true, "(and the talk knows what they came for)")
    q.st.talk = {}
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "promise")
    q.st.toYou, q.st.talk = nil, nil
    H.expect(own(q) == nil and v.leg == "out" and v.res == "promised", "you have answered: they turn for home")
    H.expect(own(q) == nil and A[1].goalX ~= nil and A[1].goalX > 102, "and walk it")
    at(q, 130, 100)
    H.expect(own(q) == "is home from your place" and A[1].vis == nil and V.all()[v.id] == nil and V.last.res == "promised", "home: it is over")
    HN.removeAll()

    -- you do not answer
    world()
    q = inPerson(A[1])
    v = V.start(ga, "ask", "player", { A[1] }, { kind = "food" }, G.now())
    at(q, 102, 100); own(q); own(q)
    local tries = 0
    for _ = 1, 12 do
        if v.leg == "door" then
            if q.st.toYou ~= nil then tries = tries + 1 q.st.toYou = nil end
            own(q, 31000)
        end
    end
    H.expect(tries == V.UPS and v.leg == "out" and v.res == "no answer" and (#G.reasons(ga, "player") == 0), "three times they try to speak to you, then they go: nothing is held against you for that")
    HN.removeAll()

    -- a demand that was never said is no demand
    world(4)
    q = inPerson(A[1])
    local qb = inPerson(A[2])
    v = V.start(ga, "demand", "player", { A[1], A[2] }, { kind = "food", why = "need" }, G.now())
    at(q, 102, 100); at(qb, 103, 100); own(q); own(q)
    for _ = 1, 12 do
        if v.leg == "door" then
            q.st.toYou = nil
            own(q, 31000)
        end
    end
    H.expect(v.k == "demand" and v.leg == "out" and v.res == "no answer" and v.ans == "none" and (W.of(ga, "player") == nil or W.of(ga, "player").step == nil) and #G.reasons(ga, "player") == 0 and qb.st.foe == nil,
        "armed people who never got to say what they wanted go home: nothing was said, so nothing was refused")
    HN.removeAll()

    -- a demand said, and the talk ends before you can answer: they put it to you again
    world(4)
    q = inPerson(A[1])
    qb = inPerson(A[2])
    v = V.start(ga, "demand", "player", { A[1], A[2] }, { kind = "food", why = "need" }, G.now())
    at(q, 102, 100); at(qb, 103, 100); own(q); own(q)
    local c0 = { id = A[1].id, rec = A[1], st = q.st, who = "player", player = you, known = {} }
    q.st.talk = {}
    T.effects["envoy"](c0, "said")
    q.st.toYou, q.st.talk = nil, nil
    own(q)
    H.expect(v.leg == "door" and v.k == "demand" and v.ans == nil and qb.st.foe == nil, "the talk was cut short (a zombie, or they had enough): nothing is taken for an answer yet")
    own(q, 31000)
    H.expect(q.st.toYou ~= nil and T.facts["envoy.demand"](c0) == true, "they come up to you again with it")
    P.yourMight = function() return 1000 end
    q.st.talk = {}
    T.effects["envoy"](c0, "no")
    q.st.toYou, q.st.talk = nil, nil
    own(q)
    H.expect(v.leg == "out" and v.res == "refused", "this time you answer")
    HN.removeAll()

    -- you are asleep: they call, and you wake
    world()
    q = inPerson(A[1])
    v = V.start(ga, "ask", "player", { A[1] }, { kind = "food" }, G.now())
    at(q, 102, 100); own(q)
    asleep = true
    own(q)
    H.expect(v.leg == "door" and lastSaid() == "said.groupcall" or lastSaid() == "groupcall" or string.find(lastSaid(), "groupcall", 1, true) ~= nil, "you are asleep: they call before your house (" .. lastSaid() .. ")")
    H.expect(woke == true and q.st.toYou == nil, "and you wake")
    own(q)
    H.expect(q.st.toYou ~= nil, "awake, you are spoken to")
    HN.removeAll()

    -- you are out; somebody of yours comes to the door
    world()
    q = inPerson(A[1])
    local mine = person(nil, false, 112, 100)
    mine.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    local m = inPerson(mine)
    px = 190.5
    v = V.start(ga, "warn", "player", { A[1] }, nil, G.now())
    at(q, 102, 100); own(q)
    own(q)
    H.expect(v.leg == "door" and V.live[v.id].host == mine.id and string.find(lastSaid(), "groupcall", 1, true) ~= nil, "you are out: they call, and one of yours hears it")
    own(q)
    H.expect(#said == 1, "(until that one is at the door, nothing more is said)")
    at(m, 103, 100)
    own(q)
    H.expect(string.find(lastSaid(), "doorwarn", 1, true) ~= nil, "face to face: they say what they came for")
    own(q, 4000)
    local signs = P.signs("player")
    H.expect(string.find(lastSaid(), "doortell", 1, true) ~= nil and #signs == 1 and signs[1].k == "told" and signs[1].by == mine.id and signs[1].what == "warn", "yours says they will tell you, and has it to tell")
    own(q, 4000)
    H.expect(v.leg == "out" and v.res == "heard" and ((G.get(ga).mem or {})["player"] or {}).warned == nil, "they go home; you are not warned until you are told")
    HN.removeAll()

    -- what one of the house can answer, the one who stands in for you answers at the door (HN_Lead)
    world()
    q = inPerson(A[1])
    mine = person({ kindness = 95 }, false, 112, 100)
    mine.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    local nearer = person(nil, false, 104, 100)
    nearer.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    G.touch(); G.sync()
    HN.Lead.mine("player").lt = { id = mine.id, how = "chosen", at = G.now() }
    HN.Lead.mine("player").ways = { say = { v = "strong", at = G.now() } }
    V.yourStore = function() return { x = 100, y = 100, z = 0 } end
    for _ = 1, 6 do HN.Grudge.deed(mine, A[1].id, "saved") end
    m = inPerson(mine)
    inPerson(nearer)
    px = 190.5
    v = V.start(ga, "ask", "player", { A[1] }, { kind = "food" }, G.now())
    at(q, 102, 100); own(q)
    own(q)
    at(m, 103, 100)
    own(q)
    own(q, 4000)
    signs = P.signs("player")
    H.expect(HN.Lead.second(G.of("player"), G.now()) == mine.id and V.live[v.id].host == mine.id, "(the one you chose stands in for you, and comes to the door, though another of yours stands nearer)")
    H.expect(string.find(lastSaid(), "lead_given", 1, true) ~= nil and #signs == 2 and signs[2].k == "told" and signs[2].res == "given" and signs[2].by == mine.id, "asked for food, your second says yes at the door, and has it to tell you")
    own(q, 4000)
    H.expect(v.leg == "out" and v.res == "given", "they go home with that answer")
    HN.removeAll()

    -- the one who stands in for you is in the middle of a talk: whoever else is in hears them out
    world()
    q = inPerson(A[1])
    mine = person(nil, false, 112, 100)
    mine.party = { w = "player", at = 1, why = "love" }
    local free = person(nil, false, 108, 100)
    free.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    G.touch(); G.sync()
    HN.Lead.mine("player").lt = { id = mine.id, how = "chosen", at = G.now() }
    HN.Lead.mine("player").ways = { say = { v = "strong", at = G.now() } }
    V.yourStore = function() return { x = 100, y = 100, z = 0 } end
    m = inPerson(mine)
    m.st.talk = { with = "somebody" }
    local fq = inPerson(free)
    px = 190.5
    v = V.start(ga, "ask", "player", { A[1] }, { kind = "food" }, G.now())
    at(q, 102, 100); own(q)
    own(q)
    H.expect(V.live[v.id].host == free.id, "your second is busy: they call, and another of yours comes to the door")
    at(fq, 103, 100)
    own(q)
    own(q, 4000)
    signs = P.signs("player")
    H.expect(string.find(lastSaid(), "doortell", 1, true) ~= nil and #signs == 1 and signs[1].k == "told" and signs[1].res == nil and signs[1].by == free.id, "that one decides nothing, and has it to tell you")
    HN.removeAll()

    -- a house somebody else leads, and you are in: it is not you they speak to
    world()
    local B = { person(nil, true, 150, 100), person(nil, false, 150, 100) }
    household(B[1], B[2])
    G.sync()
    for _, b in ipairs(B) do HN.Meet.face(b, "player", HN.Places.now()) end
    HN.Recruit.youJoin("player", ga, G.now())
    G.sync()
    local lead = HN.Lead.of(G.of("player"), G.now())
    q = inPerson(B[1])
    m = inPerson(S.get(lead))
    at(m, 110, 100)
    v = V.start(B[1].grp, "warn", "player", { B[1] }, nil, G.now())
    at(q, 102, 100); own(q)
    own(q)
    H.expect(lead ~= nil and lead ~= "player" and v.leg == "door" and q.st.toYou == nil and V.live[v.id].host == lead, "you are in, in a house somebody else leads: they call for the one who leads, and do not walk up to you")
    at(m, 103, 100)
    own(q)
    own(q, 4000)
    signs = P.signs("player")
    local kn = P.knowOf("player", B[1].grp)
    H.expect(q.st.toYou == nil and string.find(lastSaid(), "doortell", 1, true) ~= nil and #signs == 0 and kn ~= nil and kn.log[1] ~= nil and kn.log[1].k == "warn", "the two of them speak, and you stood there: you know of it, and nobody has to tell you")
    HN.removeAll()

    -- you are out, and nobody comes: a note
    world()
    q = inPerson(A[1])
    px = 190.5
    v = V.start(ga, "ask", "player", { A[1] }, { kind = "food" }, G.now())
    at(q, 102, 100); own(q)
    own(q)
    own(q, V.STAY_MS + 1000)
    signs = P.signs("player")
    H.expect(v.leg == "out" and v.res == "nobody" and #signs == 1 and signs[1].k == "note" and signs[1].x == 102 and signs[1].what == "ask", "nobody comes to the door for an hour: a note where they stood, and home")
    HN.removeAll()

    -- a demand turned down by somebody who looks weak: they take it now; you go down; the store; home
    world(4, { temper = 80, kindness = 30, nerve = 80 })
    local q1, q2 = inPerson(A[1]), inPerson(A[2])
    v = V.start(ga, "demand", "player", { A[1], A[2] }, { kind = "food", why = "need" }, G.now())
    at(q1, 102, 100); at(q2, 103, 100)
    own(q1); own(q1)
    H.expect(v.leg == "door" and q1.st.toYou ~= nil, "two with a demand: the one who speaks comes to you")
    own(q2)
    H.expect(q2.st.toYou == nil and q2.st.foe == nil, "the other keeps behind")
    P.yourMight = function() return 5 end
    c = { id = A[1].id, rec = A[1], st = q1.st, who = "player", player = you, known = {} }
    q1.st.talk = {}
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "no")
    q1.st.toYou, q1.st.talk = nil, nil
    q1.st.seesPlayer, q2.st.seesPlayer = true, true
    own(q1)
    local L = V.live[v.id]
    H.expect(v.k == "raid" and v.was == "demand" and L.fight ~= nil and q1.st.foe ~= nil and q2.st.foe ~= nil and q1.st.foe.hostile == true and string.find(lastSaid(), "groupraid", 1, true) ~= nil, "you said no and looked weak: they come at you, both")
    H.expect(W.of(ga, "player").n == 1, "(it is counted as a raid)")
    V.watch(v, L, clock + 1000)
    H.expect(v.leg == "door" and q1.st.foe ~= nil, "while you stand, it goes on")
    floor = true
    V.watch(v, L, clock + 2000)
    H.expect(v.leg == "loot" and v.res == "won" and q1.st.foe == nil and q2.st.foe == nil, "you go down: they let you lie, and go for the store")
    H.expect(W.of(ga, "player").raidAt ~= nil and P.knowOf("player", ga).log[1].k == "raid" and P.knowOf("player", ga).log[1].res == "won", "it is booked, and you know what happened")
    q2.st.down = { phase = "down", at = clock }
    own(q1); own(q2)
    V.looted(v, clock)
    H.expect(v.leg == "out", "no store to be found, and one of them is in no state to look: they go home all the same")
    q2.st.down = nil
    at(q1, 130, 100); at(q2, 130, 100)
    own(q1)
    H.expect(V.all()[v.id] ~= nil and A[1].vis == nil, "one is home, the other still on the way")
    own(q2)
    H.expect(V.all()[v.id] == nil and V.last.res == "won", "both home: over")
    HN.removeAll()

    -- a raid beaten off: one in three of them out of it
    world(6, { temper = 80, kindness = 30, nerve = 80 })
    local pal = person(nil, false, 106, 100)
    pal.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    local palQ = inPerson(pal)
    local qs = { inPerson(A[1]), inPerson(A[2]), inPerson(A[3]) }
    v = V.start(ga, "raid", "player", { A[1], A[2], A[3] }, { kind = "food", why = "grudge" }, G.now())
    for i = 1, 3 do at(qs[i], 101 + i, 100) qs[i].st.seesPlayer = true end
    own(qs[1]); own(qs[2]); own(qs[3])
    own(qs[1], 26000)
    own(qs[1])
    L = V.live[v.id]
    local onYou, onPal = 0, 0
    for i = 1, 3 do
        if qs[i].st.foe ~= nil then onYou = onYou + 1 end
        if qs[i].st.feud ~= nil and qs[i].st.feud.w == pal.id then onPal = onPal + 1 end
    end
    H.expect(v.leg == "door" and L ~= nil and L.fight ~= nil and onYou + onPal == 3 and onYou >= 1, "a raid: they gather before the house, and each goes for whoever of the house is nearest (" .. onYou .. " you, " .. onPal .. " yours)")
    floor = true
    V.watch(v, L, clock + 500)
    local still = 0
    for i = 1, 3 do if qs[i].st.foe ~= nil then still = still + 1 end end
    H.expect(v.leg == "door" and still == 0, "you go down while one of yours still stands: nobody goes on at you, and it is not over")
    floor = false
    qs[2].st.down = { phase = "down", at = clock }
    V.watch(v, L, clock + 1000)
    H.expect(v.leg == "out" and v.res == "lost" and qs[1].st.foe == nil and qs[1].st.feud == nil and W.cost(ga, "player") >= W.COST.lost and W.cost(ga, "player") <= W.COST.lost + W.COST.wound + 0.01 and P.knowOf("player", ga).log[1].res == "beaten", "one of the three goes down: they have lost it, let go and run for home; it has cost them")
    HN.removeAll()
    world(6, { temper = 80, kindness = 30, nerve = 80 })
    pal = person(nil, false, 106, 100)
    pal.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    palQ = inPerson(pal)
    qs = { inPerson(A[1]), inPerson(A[2]), inPerson(A[3]) }
    px = 190.5
    v = V.start(ga, "raid", "player", { A[1], A[2], A[3] }, { kind = "food", why = "grudge" }, G.now())
    for i = 1, 3 do at(qs[i], 101 + i, 100) end
    own(qs[1]); own(qs[2]); own(qs[3]); own(qs[1], 26000); own(qs[1])
    L = V.live[v.id]
    H.expect(L ~= nil and L.fight ~= nil and L.you == false and qs[1].st.feud ~= nil, "a raid while you are out: they go for the one of yours who is in")
    px = 100.5
    palQ.st.down = { phase = "down", at = clock }
    V.watch(v, L, clock + 1000)
    H.expect(v.leg == "door" and L.you == true, "you come home as yours goes down: it is not over, you are of the house")
    palQ.st.down = nil
    V.watch(v, L, clock + V.FIGHT_MS + 5000)
    H.expect(v.leg == "door" or v.res == "won", "(while somebody is being fought, time alone ends nothing they are winning)")
    HN.removeAll()
    -- a raid fought while you stay out: you know of it when you are told, not before
    world(6, { temper = 80, kindness = 30, nerve = 80 })
    pal = person(nil, false, 106, 100)
    pal.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    G.touch(); G.sync()
    palQ = inPerson(pal)
    qs = { inPerson(A[1]), inPerson(A[2]), inPerson(A[3]) }
    px = 190.5
    v = V.start(ga, "raid", "player", { A[1], A[2], A[3] }, { kind = "food", why = "grudge" }, G.now())
    for i = 1, 3 do at(qs[i], 101 + i, 100) end
    own(qs[1]); own(qs[2]); own(qs[3]); own(qs[1], 26000); own(qs[1])
    L = V.live[v.id]
    qs[2].st.down = { phase = "down", at = clock }
    V.watch(v, L, clock + 1000)
    local rs = P.signs("player")
    local kn2 = P.knowOf("player", ga)
    H.expect(v.res == "lost" and L.you == false and #rs == 1 and rs[1].k == "raid" and rs[1].won == false and rs[1].by == pal.id, "yours beat them off while you were out: the one who was there has it to tell you")
    H.expect(kn2 == nil or kn2.log[1] == nil, "and you know nothing of it until you are told")
    H.expect(HN.Lead.last ~= nil and HN.Lead.last.k == "report" and HN.Lead.last.who == pal.id and HN.Lead.last.sent == false, "(the one who stands in for you would call it in, with a set to call on)")
    HN.removeAll()
    world(6, { temper = 80, kindness = 30, nerve = 80 })
    qs = { inPerson(A[1]), inPerson(A[2]), inPerson(A[3]) }
    v = V.start(ga, "raid", "player", { A[1], A[2], A[3] }, { kind = "food", why = "grudge" }, G.now())
    for i = 1, 3 do at(qs[i], 101 + i, 100) end
    own(qs[1]); own(qs[2]); own(qs[3]); own(qs[1], 26000); own(qs[1])
    L = V.live[v.id]
    V.watch(v, L, clock + V.FIGHT_MS + 5000)
    H.expect(v.leg == "loot" and v.res == "won" and W.cost(ga, "player") < W.COST.lost, "two minutes on, none of them hurt and you still out of their reach: hiding does not beat them, they go for the store")
    -- somebody on watch sees them come
    local guard = inPerson(person(nil, false, 105, 100))
    guard.body.__methods = guard.body.__methods or {}
    H.expect(V.coming(guard.body, { who = "player" }) == false, "going home, they are no threat to shout about")
    nothingFailed({ "visit", "parley", "envoy", "war" })
    HN.removeAll()
    getSpecificPlayer = realPlayer
end

---------------------------------------------------------------------------
-- 8. What two readers who had not written it found (each a fault a player would have met)
---------------------------------------------------------------------------
local function groupsNearReview()
    local function hard() return nearWorld(4, { nerve = 85, temper = 85, kindness = 20 }, 140) end
    -- nobody comes asking you for weapons; a demand is for food or water
    local A, ga = nearWorld(3, nil, 140)
    local V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    local home = { x = 100, y = 100, z = 0 }
    V.yourHome = function() return home end
    V.know(ga, YOU, home)
    E.intend(ga, "ask", YOU, { kind = "arms" }, G.now())
    H.expect(V.from(ga) == nil and T.facts["envoy.ask"](talkWith(A[1])) == false, "a group short of weapons does not come asking you for yours, at the door or in passing")
    G.get(ga).intent = nil
    HN.removeAll()
    A, ga = hard()
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    V.yourHome = function() return home end
    V.know(ga, YOU, home)
    for _, a in ipairs(A) do give(a, "Base.BaseballBat") end
    G.note(ga, YOU, { k = "before", v = -60, what = "what went before" })
    hours(1)
    E.intend(ga, "demand", YOU, { kind = "care", why = "need" }, G.now())
    local v = V.from(ga)
    H.expect(v ~= nil and v.k == "demand" and v.d.kind == "food" and G.get(ga).intent.d.kind == "care", "what they demand of you is food or water: that is what they have words for, and what is taken is what was asked")
    -- their hands are full: what you hand over is taken all the same
    v.leg = "door"
    local c = talkWith(S.get(v.who[1]))
    local pack = yourPack({ "Base.Apple", "Base.Apple", "Base.Apple", "Base.Apple" })
    local second = S.get(v.who[2])
    HN.Carry.fits = function(r) return r == second end
    HN.RT.bodies[second.id] = {} -- (the one who came along stands there too)
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "pay")
    HN.RT.bodies[second.id] = nil
    H.expect(v.res == "gave" and #pack == 1 and has(second, "Base.Apple") == 3, "whoever speaks cannot carry it: the one who came along takes it, and you have paid")
    HN.removeAll()
    A, ga = hard()
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    V.yourHome = function() return home end
    v = V.start(ga, "demand", YOU, { A[1], A[2] }, { kind = "food", why = "need" }, G.now())
    v.leg = "door"
    c = talkWith(A[1])
    pack = yourPack({ "Base.Apple", "Base.Apple", "Base.Apple" })
    HN.Carry.fits = function() return false end
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "pay")
    H.expect(v.res == "gave" and #pack == 0 and has(A[1], "Base.Apple") == 3 and W.of(ga, YOU).step == nil, "nobody of them can carry it: they take it all the same. You said take it, and it is not a refusal")
    HN.removeAll()

    -- your side changes: what is owed and agreed goes with you, both ways
    A, ga = nearWorld(3, nil, 1400)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    P.sideCheck(YOU)
    E.pact("debt", YOU, ga, { kind = "food", v = 5, n = 2, due = G.now() + 5 * 1440 }, G.now())
    E.makeTruce(ga, YOU, G.now())
    V.know(ga, YOU, { x = 1000, y = 100, z = 0 })
    local hh = HN.House.found({ b = "yours", x = 1000, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    local mine = person(nil, false, 1000, 100)
    HN.House.moveIn(mine, hh, "love", YOU)
    mine.home.box = { x = 1000, y = 100, z = 0 }
    G.sync()
    local gy = G.side(YOU)
    H.expect(G.isId(gy) and #E.pacts(gy, ga, "debt") == 1 and #E.pacts(YOU, ga, "debt") == 0 and E.truce(ga, gy, G.now()) ~= nil, "somebody moves in with you: your debt and your truce are your household's now")
    H.expect(V.knowsYou(ga, YOU) ~= nil, "and they still know where you live")
    H.expect(P.paid(A[1], player, entry("Base.Apple")) == false and E.pacts(gy, ga, "debt")[1].v < 5, "what you hand them still pays it off")
    S.remove(mine.id)
    HN.House.touch()
    G.sync()
    E.hour(G.now())
    H.expect(G.side(YOU) == YOU and #E.pacts(YOU, ga, "debt") == 1 and E.truce(ga, YOU, G.now()) ~= nil, "alone again: the debt and the truce are still there, and yours")
    HN.removeAll()

    -- two groups you know become one: what you know goes with the one that is left
    A, ga = nearWorld(3, nil, 1400)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    local D = { person(nil, true, 1600, 100), person(nil, false, 1600, 100) }
    household(D[1], D[2])
    G.sync()
    local gd = D[1].grp
    P.mark(YOU, gd, "ask", "given", "in", G.now())
    V.know(gd, YOU, { x = 1000, y = 100, z = 0 })
    for _, r in ipairs(D) do HN.House.moveIn(r, A[1].hh, "love", A[1].id) r.x, r.y = A[1].x, A[1].y end
    G.sync()
    H.expect(G.get(gd) == nil and D[1].grp == ga, "(the two households are one group now)")
    H.expect(P.knowOf(YOU, ga) ~= nil and P.knowOf(YOU, ga).log[1].res == "given" and P.knowOf(YOU, gd) == nil, "what you knew of the ones who moved is known of the group they are in")
    V.yourHome = function() return { x = 1000, y = 100, z = 0 } end
    H.expect(V.knowsYou(ga, YOU) ~= nil, "and what they knew of where you live, the group knows")
    -- somebody you met alone, who has joined others since: you do not know them to be of those
    local loner = person(nil, false, 3000, 100)
    P.met(YOU, loner)
    local F = { person(nil, true, 3000, 100) }
    household(F[1], loner)
    G.sync()
    local n = 0
    for _, q in ipairs(P.known(YOU)) do if q.gid == loner.grp then n = n + 1 end end
    H.expect(loner.grp ~= nil and n == 0, "somebody you met alone joins people far away: the window does not know that")
    HN.removeAll()

    -- at their door, near you: their things are in the real cupboard, and still they can give
    A, ga = nearWorld(3, { kindness = 80 }, 140)
    V, P, E, G, W, C, S, T = HN.Visit, HN.Parley, HN.Envoy, HN.Group, HN.War, HN.Commons, HN.Store, HN.Thread
    C.SHORT.food = function() return 0 end
    G.note(ga, YOU, { k = "before", v = 60, what = "what went before" })
    hours(1)
    local g = G.get(ga)
    g.real = {}
    for i = 1, 6 do g.real[i] = entry("Base.Apple") end
    c = talkWith(A[2])
    pack = yourPack({})
    T.effects["parley"](c, "askfood")
    H.expect(c.st.talk.pres == "gave" and #pack >= 1 and #g.real == 6 - #pack and (g.owe or {})["Base.Apple"] == #pack, "their food is in a real cupboard: you are given some of it, and it is owed out of that cupboard (" .. #pack .. ")")
    -- a promise is given once; and while it stands they do not come calling
    P.yourMight = function() return 2000 end
    T.effects["parley"](c, "warn")
    V.memo(ga, YOU).youWarned = nil
    T.effects["parley"](c, "warn")
    H.expect(#E.pacts(ga, YOU, "promise") <= 1, "warned twice, they promise once")
    if #E.pacts(ga, YOU, "promise") == 0 then E.pact("promise", ga, YOU, { til = G.now() + 1440 }, G.now()) end
    V.yourHome = function() return home end
    V.know(ga, YOU, home)
    C.SHORT.food = function() return 1 end
    E.intend(ga, "ask", YOU, { kind = "food" }, G.now() + 3 * 1440)
    H.expect(V.from(ga) == nil and select(2, V.plan(ga, G.now())) == "promised", "they said they would keep away: nobody comes asking while that stands")
    nothingFailed({ "visit", "parley", "envoy", "war", "group" })
    HN.removeAll()
end

local ok, err = pcall(groupsNear)
H.expect(ok, "groups near you ran to the end (" .. tostring(err) .. ")")
ok, err = pcall(groupsNearReview)
H.expect(ok, "the readers' checks for groups near you ran to the end (" .. tostring(err) .. ")")
ok, err = pcall(groupsNearDoor)
H.expect(ok, "groups near you, in person, ran to the end (" .. tostring(err) .. ")")
end
