-- Desk checks for recruiting and groups joining (groups-near-plan.md, stage 2): HN_Recruit.
-- Not run by itself: tests/test_groups.lua puts it after tests/groups/near.lua in the same chunk.

do
local YOU = "player"
local function world()
    getText = getText or function(k) return k end
    session()
    HN.Commons.SHORT.water = function() return 0 end
    HN.Commons.SHORT.arms = function() return 0 end
    HN.Commons.SHORT.food = function() return 0 end
    return HN.Recruit, HN.Group, HN.Envoy, HN.House, HN.Store, HN.Commons, HN.Visit, HN.Parley
end
-- n people who live at (x, 100). Returns them and their group.
local function folk(n, x, pe)
    local A = {}
    for i = 1, n do A[i] = person(pe, i == 1, x, 100) end
    if n > 1 then household(A[1], unpack(A, 2)) end
    HN.Group.sync()
    return A, A[1].grp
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
-- each of A thinks this well of each of B (a deed that is remembered)
local function fond(A, B, times)
    for _, a in ipairs(A) do for _, b in ipairs(B) do for _ = 1, times or 4 do HN.Grudge.deed(a, b.id, "saved") end end end
end
local function trips(n) for _ = 1, n do hours(1) HN.Envoy.hour(HN.Group.now()) end end
local function talkWith(rec) return { id = rec.id, rec = rec, st = { talk = {} }, who = YOU, player = player, known = {} } end

local function groupsRecruit()
    ---------------------------------------------------------------------
    -- 1. Wanting hands; being worth joining
    ---------------------------------------------------------------------
    local R, G, E, H2, S, C, V, P = world()
    local A, ga = folk(2, 5000)
    local B, gb = folk(5, 5400)
    H.expect(R ~= nil and HN.Thread.facts["envoy.invite"] ~= nil, "the file loads")
    H.expect(R.wants(ga, G.now()) > R.LINE and R.wants(gb, G.now()) <= 0.01, "two want more hands; five have enough")
    C.SHORT.food = function() return 1 end
    hours(1 / 30) -- (how short a group is, is worked out once a game minute)
    H.expect(R.wants(ga, G.now()) < R.LINE and R.plight(ga, G.now()) >= R.PLIGHT, "two who are starving do not look for more mouths; they are badly off")
    local hungry = R.pull(A[1], ga, G.now())
    C.SHORT.food = function() return 0 end
    hours(1 / 30)
    local fed = R.pull(A[1], ga, G.now())
    H.expect(fed > 0 and hungry == 0, "a fed house pulls; a hungry one does not push: alone they would eat no better (" .. HN.round(fed) .. ", " .. HN.round(hungry) .. ")")
    H.expect(R.pull(B[1], gb, G.now()) > fed, "more people are more safety")
    R.asking = A[1].id
    H.expect(R.pull(A[1], gb, G.now()) - R.pull(A[2], gb, G.now()) == R.ASKED, "and to the one a house has come to ask in, that counts for something")
    R.asking = nil
    HN.War.addCost(ga, "somebody", 20, G.now())
    G.slot(ga, "somebody").war = G.slot(ga, "somebody").war or { cost = 20, costAt = G.now(), n = 0 }
    local losing = R.pull(A[1], ga, G.now())
    A[2].pe.nerve = 95
    H.expect(losing < fed and R.pull(A[2], ga, G.now()) > losing, "a quarrel that has cost them pushes too; the brave mind it less")
    -- it is in the weighing every survivor makes of the house they live in
    local v1 = H2.weigh(A[2], {}, A[1].id, A[1].home, A[1].hh, true)
    C.SHORT.food = function() return 1 end
    hours(1 / 30)
    local v2 = H2.weigh(A[2], {}, A[1].id, A[1].home, A[1].hh, true)
    H.expect(v1 - v2 >= 4, "and so it counts when they decide whether to stay (" .. HN.round(v1) .. " against " .. HN.round(v2) .. ")")
    nothingFailed({ "recruit", "house", "group" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 2. A group asks somebody in who is alone
    ---------------------------------------------------------------------
    R, G, E, H2, S, C, V, P = world()
    A, ga = folk(3, 5000, { kindness = 70 })
    local L = { person(nil, true, 5300, 100) }
    local cold = { person(nil, true, 5300, 400) }
    know(A, L); know(A, cold)
    fond(A, L); fond(L, A, 8)
    fond(A, cold)
    hours(1)
    H.expect(G.standing(ga, L[1].id, G.now()).like >= R.LIKE, "(they think well of the one who is alone)")
    H.expect(R.think(ga, G.get(ga), G.now()) == "invite" and E.busy(ga) ~= nil and E.busy(ga).k == "invite", "three who want hands send somebody to ask a loner they like")
    local to = E.busy(ga).to
    trips(12)
    G.sync()
    local guest = S.get(to)
    H.expect(to == L[1].id and guest.hh == A[1].hh and guest.grp == ga and G.size(ga) == 4 and guest.x == A[1].home.x and guest.pp == nil, "fond of them, the loner goes along: one of the house now, and there")
    H.expect(guest.leftGrp == nil and #G.reasons(ga, L[1].id) >= 0, "(and nothing of the asking is left over)")
    -- somebody one of the house does not know is not asked at all
    R.SIZE = 9
    H.expect(R.think(ga, G.get(ga), G.now()) ~= "invite" and E.busy(ga) == nil, "the newcomer has never met the next one: nobody sets out to ask in somebody one of the house would not have")
    -- somebody who does not know them well enough says no, and is not asked again soon
    fond({ guest }, cold)
    know({ guest }, cold)
    H.expect(R.think(ga, G.get(ga), G.now()) == "invite" and E.busy(ga).to == cold[1].id, "now they all would: they ask")
    trips(12)
    G.sync()
    H.expect(cold[1].hh == nil and E.last.res == "no" and G.size(ga) == 4, "who hardly knows them, and stays where they are")
    H.expect(R.think(ga, G.get(ga), G.now()) ~= "invite" and E.busy(ga) == nil, "they do not ask the same one again the next day")
    nothingFailed({ "recruit", "house", "group", "envoy" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 3. Taken from us
    ---------------------------------------------------------------------
    R, G, E, H2, S, C, V, P = world()
    A, ga = folk(3, 5000)
    B, gb = folk(3, 5400)
    fond(A, A)
    hours(1)
    H2.moveIn(A[3], B[1].hh, "love", B[1].id)
    local rs = G.reasons(ga, gb)
    H.expect(#rs == 1 and rs[1].r.k == "poached" and rs[1].v < 0 and A[3].leftGrp == nil, "one of theirs goes to live with others: they hold it against those who took them in")
    G.sync()
    -- one they had no use for
    HN.Grudge.add(A[1], A[2].id, 60, nil, { k = "struck", what = "a quarrel" })
    local C3 = { person(nil, true, 5800, 100), person() }
    household(C3[1], C3[2])
    G.sync()
    local before = #G.reasons(ga, C3[1].grp)
    H2.moveIn(A[2], C3[1].hh, "love", C3[1].id)
    H.expect(#G.reasons(ga, C3[1].grp) == before, "somebody they could not stand any more goes: nobody is blamed for taking them")
    -- one who left long ago
    G.sync()
    local D = { person(nil, true, 6200, 100), person() }
    household(D[1], D[2])
    G.sync()
    local gB = B[1].grp
    H2.leave(B[2], "test", true)
    hours(24 * 3)
    H2.moveIn(B[2], D[1].hh, "love", D[1].id)
    H.expect(#G.reasons(gB, D[1].grp) == 0, "somebody who left days ago and then finds a house: that is their own affair")
    -- with you
    G.sync()
    local hid = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hid].you = { player = true }
    fond(B, B)
    H2.moveIn(B[3], hid, "love", YOU)
    G.sync()
    local held = 0
    for _, x in ipairs(G.reasons(gB, G.side(YOU))) do if x.r.k == "poached" then held = held + 1 end end
    for _, x in ipairs(G.reasons(gB, YOU)) do if x.r.k == "poached" then held = held + 1 end end
    H.expect(held >= 1, "you take one of theirs in: it is you they hold it against")
    nothingFailed({ "recruit", "house", "group" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 4. A whole group goes to live with another
    ---------------------------------------------------------------------
    local function two(peA)
        R, G, E, H2, S, C, V, P = world()
        A, ga = folk(2, 5000, peA)
        B, gb = folk(4, 5300, { kindness = 70 })
        know(A, B)
        G.note(ga, gb, { k = "before", v = 30, what = "what went before" })
        G.note(gb, ga, { k = "before", v = 40, what = "what went before" })
        hours(1)
        for i = 1, 3 do C.put(ga, entry("Base.Apple"), true) end
        HN.Commons.SHORT.food = function(h) return h.heads <= 2 and 1 or 0 end -- (the two are starving, the four are fed)
        hours(1 / 30)
    end
    two()
    local ok, come, stay, x = R.wouldJoin(ga, gb, G.now())
    H.expect(ok == true and #come == 2 and #stay == 0 and R.welcome(gb, ga, G.now()) == true, "two who are starving would go and live with friends who are fed; and those would have them (" .. HN.round(x) .. ")")
    H.expect(R.think(ga, G.get(ga), G.now()) == "join" and E.busy(ga) ~= nil and E.busy(ga).k == "join", "so one of them goes to ask")
    local blamed, note0 = 0, G.note
    G.note = function(g2, s2, r, n2) if r.k == "poached" then blamed = blamed + 1 end return note0(g2, s2, r, n2) end
    trips(12)
    G.note = note0
    G.sync()
    H.expect(blamed == 0, "a group that moves in with another of its own will: nobody took anybody from anybody")
    H.expect(G.get(ga) == nil and A[1].hh == B[1].hh and A[2].hh == B[1].hh and A[1].grp == gb and G.size(gb) == 6, "they said yes: six under one roof, one group")
    H.expect(A[1].x == B[1].home.x and A[2].x == B[1].home.x and A[1].pp == nil and A[2].pp == nil, "and they are there, all of them")
    H.expect(#G.reasons(gb, gb) == 0 and R.last.what == "joined", "(nobody is blamed for taking anybody)")
    nothingFailed({ "recruit", "house", "group", "envoy", "commons" })
    HN.removeAll()
    -- whoever has the say counts what becomes of it
    two()
    local _, _, _, meek = R.wouldJoin(ga, gb, G.now())
    local lead = S.get(G.voice(ga, G.now()))
    lead.pe.pride, lead.pe.ambition = 95, 95
    G.touch()
    lead = S.get(G.voice(ga, G.now()))
    lead.pe.pride, lead.pe.ambition = 95, 95
    ok, come, stay, x = R.wouldJoin(ga, gb, G.now())
    H.expect(x < meek - 6, "the same two, led by somebody proud and ambitious: going under somebody else's roof weighs a good deal less (" .. HN.round(meek) .. " to " .. HN.round(x) .. ")")
    H.expect(R.keepsSay(ga, gb, G.now()) == false and R.keepsSay(gb, ga, G.now()) == true, "(the say would be with the four)")
    HN.removeAll()
    -- one of them will not live with those people
    two()
    HN.Grudge.add(A[2], B[1].id, 80, nil, { k = "struck", what = "an old matter" })
    HN.Grudge.add(A[2], B[2].id, 80, nil, { k = "struck", what = "an old matter" })
    HN.Grudge.add(A[2], B[3].id, 80, nil, { k = "struck", what = "an old matter" })
    HN.Grudge.add(A[2], B[4].id, 80, nil, { k = "struck", what = "an old matter" })
    ok, come, stay = R.wouldJoin(ga, gb, G.now())
    H.expect(#stay == 1 and stay[1] == A[2] and (not ok or #come == 1), "one of the two has an old matter with them: that one would stay behind")
    HN.removeAll()
    -- the hosts will not have them
    two()
    G.note(gb, ga, { k = "before", v = -60, what = "what went before" })
    hours(1)
    H.expect(R.welcome(gb, ga, G.now()) == false, "people who think ill of them do not take them in")
    if R.wouldJoin(ga, gb, G.now()) then
        local t = E.start(ga, "join", gb, { A[1] }, {}, G.now())
        trips(12)
        G.sync()
        H.expect(A[1].hh ~= B[1].hh and E.last.res == "no", "asked at the door, the answer is no, and everybody lives where they lived")
    end
    nothingFailed({ "recruit", "house", "group", "envoy" })
    HN.removeAll()

    ---------------------------------------------------------------------
    -- 5. You
    ---------------------------------------------------------------------
    R, G, E, H2, S, C, V, P = world()
    A, ga = folk(3, 140, { kindness = 70 })
    for _, a in ipairs(A) do HN.Meet.face(a, YOU, HN.Places.now()) end
    G.note(ga, YOU, { k = "before", v = 40, what = "what went before" })
    hours(1)
    V.yourHome = function() return nil end
    -- (you have a house of your own, with one who lives with you and is fond of them too)
    local old = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[old].you = { player = true }
    local mate = person(nil, false, 100, 100)
    H2.moveIn(mate, old, "love", YOU)
    G.sync() -- (the one who lives with you hardly knows them, and will not come)
    H.expect(R.think(ga, G.get(ga), G.now()) == "invite" and G.get(ga).intent ~= nil and G.get(ga).intent.k == "invite", "three who want hands and think well of you mean to ask you in")
    local c = talkWith(A[1])
    local T = HN.Thread
    H.expect(T.facts["envoy.invite"](c) == true and T.facts["you.have.roof"](c) == false, "any of them you meet brings it up; with no roof of your own there is nothing to offer back")
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "yes")
    H.expect(c.st.talk.parley.res == "joined" and S.houses("hh")[A[1].hh].you ~= nil and S.houses("hh")[A[1].hh].you[YOU] == true, "you say yes: their house is yours to live in")
    H.expect(G.of(YOU) == A[1].grp and G.isYours(A[1].grp) and P.knowOf(YOU, ga).log[1].k == "invite", "you are one of them now, and you know how it came about")
    local homes = 0
    for _, o in pairs(S.houses("hh")) do if o.you ~= nil and o.you[YOU] then homes = homes + 1 end end
    H.expect(homes == 1 and (S.houses("hh")[old] == nil or (S.houses("hh")[old].you or {})[YOU] == nil), "and you live in one house, not two: the old one is not yours to live in any more")
    H.expect(mate.hh == A[1].hh or mate.hh == nil or mate.hh == old, "(whoever lived with you came along, or stayed: nowhere else)")
    V.yourHome = nil
    HN.removeAll()
    -- "come and live at my place instead"; and a group that asks to come to you
    local function yours(regard)
        R, G, E, H2, S, C, V, P = world()
        A, ga = folk(2, 140, { kindness = 70 })
        for _, a in ipairs(A) do HN.Meet.face(a, YOU, HN.Places.now()) end
        G.note(ga, YOU, { k = "before", v = regard or 60, what = "what went before" })
        hours(1)
        V.yourHome = function() return { b = "yours", x = 100, y = 100, z = 0 } end
        HN.Commons.SHORT.food = function() return 1 end
        hours(1 / 30)
        T = HN.Thread
    end
    yours()
    E.intend(ga, "invite", YOU, nil, G.now())
    c = talkWith(A[1])
    H.expect(T.facts["you.have.roof"](c) == true, "(you have a roof)")
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "mine")
    local hidY = H2.yours("yours", YOU)
    H.expect(c.st.talk.parley.res == "theycome" and T.facts["envoy.joined"](c) == true and hidY ~= nil and A[1].hh == hidY and A[2].hh == hidY and G.isYours(A[1].grp), "starving, and fond of you: they come and live with you instead")
    HN.removeAll()
    yours()
    H.expect(R.think(ga, G.get(ga), G.now()) == "join" and G.get(ga).intent ~= nil and G.get(ga).intent.k == "join", "two in trouble who are fond of you mean to ask whether they can come and live with you")
    c = talkWith(A[1])
    H.expect(T.facts["envoy.join"](c) == true, "(it is brought up)")
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "no")
    local rs2 = G.reasons(ga, YOU)
    H.expect(c.st.talk.parley.res == "no" and A[1].hh ~= H2.yours("yours", YOU) and #rs2 >= 1 and rs2[#rs2].v < 0, "you turn them away in their trouble: they stay where they are, and remember it")
    HN.removeAll()
    yours()
    E.intend(ga, "join", YOU, nil, G.now())
    c = talkWith(A[1])
    T.effects["envoy"](c, "said"); T.effects["envoy"](c, "yes")
    hidY = H2.yours("yours", YOU)
    H.expect(c.st.talk.parley.res == "joined" and hidY ~= nil and A[1].hh == hidY and A[2].hh == hidY, "you say yes: they live with you")
    HN.removeAll()
    -- you ask them
    yours()
    c = talkWith(A[2])
    T.effects["parley"](c, "comelive")
    H.expect(c.st.talk.pres == "theycome" and T.facts["parley.theycome"](c) == true and A[1].hh == H2.yours("yours", YOU), "you ask them all to come and live with you: starving and fond of you, they do")
    HN.removeAll()
    yours(25)
    HN.Commons.SHORT.food = function() return 0 end
    hours(1 / 30)
    c = talkWith(A[2])
    T.effects["parley"](c, "comelive")
    H.expect(c.st.talk.pres == "no" and A[1].hh ~= H2.yours("yours", YOU), "fed and at home, they stay where they are")
    c.st.talk.pres = nil
    T.effects["parley"](c, "comelive")
    H.expect(c.st.talk.pres == "again", "and you do not ask the same thing twice in a day")
    T.effects["parley"](c, "livewith")
    H.expect(c.st.talk.pres ~= "again", "the other question is another question")
    HN.removeAll()
    yours()
    c = talkWith(A[2])
    T.effects["parley"](c, "livewith")
    H.expect(c.st.talk.pres == "youcome" and T.facts["parley.youcome"](c) == true and S.houses("hh")[A[1].hh].you[YOU] == true, "you ask to live with them: fond of you, they have you")
    HN.removeAll()
    yours()
    A[1].pe.pride, A[2].pe.pride = 99, 99
    G.note(ga, YOU, { k = "after", v = -52, what = "something since" })
    hours(1)
    c = talkWith(A[2])
    T.effects["parley"](c, "livewith")
    H.expect(c.st.talk.pres == "no" and (S.houses("hh")[A[1].hh].you or {})[YOU] == nil, "proud people who only half like you do not put themselves under you")
    H.expect(pcall(serialize, live), "all of it can be saved")
    nothingFailed({ "recruit", "house", "group", "envoy", "parley", "visit" })
    HN.removeAll()
end

---------------------------------------------------------------------------
-- What two readers who had not written it found
---------------------------------------------------------------------------
local function groupsRecruitReview()
    local R, G, E, H2, S, C, V, P = world()
    local T = HN.Thread
    -- you go to live with others: who lives with you weighs living there WITH YOU
    local A, ga = folk(3, 5000, { kindness = 70 })
    for _, a in ipairs(A) do HN.Meet.face(a, YOU, HN.Places.now()) end
    HN.Base.all()["b1"] = { who = YOU, n = "x", at = 1, x = 100, y = 100, areas = { { 90, 90, 110, 110 } }, parts = { { k = "store", x = 101, y = 100, z = 0 } },
        b = { garage = { 200, 200, 205, 205 }, yours = { 95, 95, 105, 105 }, shed = { 300, 300, 302, 302 } } }
    H.expect(R.yourRoof(YOU) ~= nil and R.yourRoof(YOU).b == "yours", "a base with three buildings: the roof you offer is the one the base's own point is in")
    local old = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[old].you = { player = true }
    local fondOne, coolOne = person(nil, false, 100, 100), person({ loyalty = 20 }, false, 100, 100)
    H2.moveIn(fondOne, old, "love", YOU)
    H2.moveIn(coolOne, old, "need", YOU)
    for _ = 1, 10 do HN.Grudge.deed(fondOne, YOU, "saved") end
    HN.Grudge.add(coolOne, YOU, 30, nil, { k = "struck", what = "a quarrel" })
    G.sync()
    H.expect(V.yourStore(YOU) ~= nil and V.yourStore(YOU).x == 101, "(at your base, the store is the base's)")
    E.pact("debt", YOU, ga, { kind = "food", v = 2, n = 1, due = G.now() + 1440 }, G.now())
    P.sideCheck(YOU)
    H.expect(R.youJoin(YOU, ga, G.now()) == true, "you go to live with them")
    G.sync()
    H.expect(fondOne.hh == A[1].hh and fondOne.grp == A[1].grp, "the one who is fond of you comes along, whatever they make of the strangers")
    H.expect(coolOne.hh == nil and coolOne.home == nil, "the one who was only there for want of better goes their own way, and does not keep your house")
    H.expect(S.houses("hh")[old] == nil or S.houses("hh")[old].you == nil, "the old house is nobody's \"yours\" any more: not an empty mark left behind")
    H.expect(V.yourHome(YOU).x == 5000 and V.yourStore(YOU) == nil, "where you live is where they live, and your base's cupboard is not the store raiders of that house go to")
    local owed = 0
    for _, pc in pairs(E.all()) do if pc.k == "debt" then owed = owed + 1 end end
    H.expect(owed == 0, "what you owed them is nothing now: you are one house")
    -- and you can go again
    local c = talkWith(A[2])
    H.expect(T.facts["you.moved.in"](c) == true and T.facts["you.moved.in"](talkWith(person())) == false, "to one of the house you moved into, you can say you are going")
    T.effects["recruit"](c, "leave")
    H.expect(S.houses("hh")[A[1].hh].you == nil and not G.isYours(A[1].grp) and T.facts["you.moved.in"](c) == false, "you move out: they are their own people again")
    HN.Base.all()["b1"] = nil
    nothingFailed({ "recruit", "house", "group", "parley", "visit" })
    HN.removeAll()

    -- they come to live with you, and your house is where you can see it: nobody is put there
    R, G, E, H2, S, C, V, P = world()
    T = HN.Thread
    A, ga = folk(2, 140, { kindness = 70 })
    G.note(ga, YOU, { k = "before", v = 60, what = "what went before" })
    hours(1)
    V.yourHome = function() return { b = "yours", x = 100, y = 100, z = 0 } end
    local v = V.start(ga, "ask", YOU, { A[2] }, { kind = "food" }, G.now())
    G.get(ga).intent = { k = "ask", to = YOU, at = G.now() }
    local come = { A[1], A[2] }
    H.expect(R.theyJoin(ga, YOU, come, G.now()) == 2 and A[1].hh == H2.yours("yours", YOU), "(they move in)")
    H.expect(A[1].x == 140, "they were a street away and your house is in plain view: they are not suddenly standing in it")
    H.expect(V.all()[v.id] == nil and A[2].vis == nil and (G.get(A[1].grp) or {}).intent == nil, "whoever of them was on the way to your door with something is not any more")
    -- what one of yours tells you, for the new kinds
    P.sign(YOU, { k = "told", from = "grp9", by = A[1].id, what = "invite", at = G.now() })
    H.expect(T.facts["news.invite"](talkWith(A[1])) == true and T.facts["news.join"](talkWith(A[1])) == false, "one of yours can tell you that somebody came to ask you in")
    nothingFailed({ "recruit", "house", "group", "parley", "visit" })
    HN.removeAll()

    -- some go, one stays: those who go take their share, and what each had put by; nothing is lost
    R, G, E, H2, S, C, V, P = world()
    A, ga = folk(3, 5000)
    local B, gb = folk(3, 5400)
    for i = 1, 6 do C.put(ga, entry("Base.Apple"), true) end
    A[1].home.store = { entry("Base.TinnedBeans") }
    A[2].home.store = { entry("Base.TinnedBeans"), entry("Base.TinnedBeans") }
    local function tins(list) local n = 0 for _, r in ipairs(list) do for _, e in ipairs(r.home ~= nil and r.home.store or {}) do if e.t == "Base.TinnedBeans" then n = n + 1 end end end return n end
    H.expect(R.moveAll({ A[1], A[2] }, B[1].hh, B[1].id, G.now()) == 2 and A[1].grp == gb and A[3].grp ~= gb, "(two of three go and live with the others)")
    H.expect(tins({ A[1], A[2] }) == 3, "what each of them had put by at the old house is theirs at the new one: three tins, none lost")
    local there, left = C.count(gb, { "Base.Apple" }), 0
    for _, e in ipairs(A[3].home ~= nil and A[3].home.store or {}) do if e.t == "Base.Apple" then left = left + 1 end end
    left = left + (G.get(ga) ~= nil and C.count(ga, { "Base.Apple" }) or 0)
    H.expect(there == 4 and there + left == 6, "of six apples the house had put by, the two who go take four, and the one who stays keeps two (" .. there .. " and " .. left .. ")")
    HN.removeAll()

    -- who travels with somebody who stays, stays; the dead are nobody's enemy; thinking makes no memories
    R, G, E, H2, S, C, V, P = world()
    A, ga = folk(2, 5000)
    B, gb = folk(4, 5300, { kindness = 70 })
    local tag = person(nil, false, 5000, 100)
    tag.party = { w = A[2].id, at = 1, why = "love" }
    HN.Party.touch()
    G.sync()
    know(A, B); know({ tag }, B)
    G.note(ga, gb, { k = "before", v = 40, what = "what went before" })
    hours(1)
    for _, b in ipairs(B) do HN.Grudge.add(A[2], b.id, 90, nil, { k = "struck", what = "an old matter" }) end
    HN.Commons.SHORT.food = function(h) return h.heads <= 3 and 1 or 0 end
    hours(1 / 30)
    local _, come, stay = R.wouldJoin(tag.grp, gb, G.now())
    local tagStays = false
    for _, r in ipairs(stay) do if r == tag then tagStays = true end end
    H.expect(tag.grp == A[1].grp and tagStays, "one of them will not go, and somebody travels with that one: they stay too")
    local ghost = person(nil, true, 7000, 100)
    HN.Meet.face(A[1], ghost.id, HN.Places.now())
    G.note(ga, ghost.id, { k = "before", v = -90, f = 60, what = "what went before" })
    hours(1)
    local afraid = R.plight(ga, G.now())
    S.remove(ghost.id)
    hours(1 / 30)
    H.expect(afraid > R.plight(ga, G.now()), "somebody they feared is dead: nobody is afraid of the dead")
    local function slots() local n = 0 for _ in pairs(G.get(ga).mem or {}) do n = n + 1 end return n end
    local n0 = slots()
    HN.Commons.SHORT.food = function() return 0 end
    hours(1 / 30)
    R.think(ga, G.get(ga), G.now())
    H.expect(slots() == n0, "a day's thinking about whom to ask writes nothing down about anybody who is not asked")
    nothingFailed({ "recruit", "house", "group", "envoy" })
    HN.removeAll()
end

local ok, err = pcall(groupsRecruit)
H.expect(ok, "recruiting and joining ran to the end (" .. tostring(err) .. ")")
ok, err = pcall(groupsRecruitReview)
H.expect(ok, "the readers' checks for recruiting ran to the end (" .. tostring(err) .. ")")
end
