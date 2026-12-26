-- The checks of tests/test_groups.lua. This file is not run by itself: it is the tail of one
-- chunk whose head is the made-up world of tests/test_bootstrap1.lua (H, live, zombieList,
-- worldHours, timeOfDay, placePlayer, startSession and the fake game are that world's).
-- New checks go in a function of their own, called at the end.

local HN
local GROUP_MODS = { "Group", "Commons", "Envoy", "Barter", "War", "GroupCheck", "Deal", "Visit", "Parley", "Recruit", "Lead", "Ways" }
ONLY_GROUP = ONLY_GROUP -- (a check may ask for fewer of the files: { Group = true })

-- A fresh session with the group files on top of the mod.
local function session(only)
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    worldHours, timeOfDay = 12, 12
    placePlayer(100.5, 100.5)
    for _, m in ipairs(GROUP_MODS) do package.loaded["HumanNature/HN_" .. m] = nil end
    HN = startSession()
    HN.Grey.exact = true
    farLand = function(x, y) return math.abs(x - player:getX()) > 60 or math.abs(y - player:getY()) > 60 end -- (far away is not loaded)
    for _, m in ipairs(GROUP_MODS) do
        if only == nil or only[m] then
            local f = io.open(LUA .. "/shared/HumanNature/HN_" .. m .. ".lua", "rb")
            if f ~= nil then
                f:close()
                require("HumanNature/HN_" .. m)
            end
        end
    end
    return HN
end

local nextX = 40000
-- Somebody far away (on paper). pe: their nature; home: true for a house of their own.
local function person(pe, home, x, y)
    local S = HN.Store
    local rec = { id = S.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    nextX = nextX + 200
    x = x or nextX
    rec.x, rec.y, rec.z, rec.born, rec.prof, rec.tr, rec.inv = x, y or 40000, 0, 7, "none", {}, {}
    rec.pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }
    for k, v in pairs(pe or {}) do rec.pe[k] = v end
    if home then rec.home = { b = "f" .. x, x = x, y = y or 40000, z = 0, q = 30, at = 1 } end
    S.add(rec)
    return rec
end
-- These live together, in the first one's house. Returns the household's id.
local function household(first, ...)
    local H2 = HN.House
    if first.home == nil then first.home = { b = "f" .. first.x, x = first.x, y = first.y, z = 0, q = 30, at = 1 } end
    local hid = first.hh or H2.found(first.home, first)
    for _, r in ipairs({ ... }) do
        H2.moveIn(r, hid, "love", first.id)
        r.x, r.y = first.x, first.y
    end
    return hid
end
local function hours(n) worldHours = worldHours + n end
local function nothingFailed(what)
    local wrong = nil
    for k in pairs(HN.disabled) do
        for _, w in ipairs(what) do if string.find(k, w, 1, true) then wrong = k end end
    end
    H.expect(wrong == nil, "nothing failed along the way (" .. tostring(wrong) .. ")")
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 0.01) end

---------------------------------------------------------------------------
-- G1. Who is a group, and what a group remembers (HN_Group)
---------------------------------------------------------------------------
local function groupsG1()
    session({ Group = true })
    local G, S, Gr, B, M, P, H2 = HN.Group, HN.Store, HN.Grudge, HN.Bond, HN.Meet, HN.Party, HN.House
    H.expect(G ~= nil and G.sync() == false, "nobody about: no groups, and nothing changes")

    -- two who live together are a group; one alone is not
    local a, b, lone = person(nil, true), person(), person(nil, true)
    household(a, b)
    H.expect(G.sync() == true and a.grp ~= nil and a.grp == b.grp and lone.grp == nil, "two under one roof are a group; somebody alone is nobody's")
    local gid = a.grp
    H.expect(G.isId(gid) and G.size(gid) == 2 and G.members(gid)[1] == a.id and G.of(b.id) == gid and G.of(lone.id) == nil, "the group knows who is in it")
    H.expect(G.side(a.id) == gid and G.side(lone.id) == lone.id and G.home(gid) ~= nil and G.home(gid).b == a.home.b, "a side is a group, or one alone; the group lives where the household does")
    H.expect(G.sync() == false, "an hour later nothing has changed: nothing is done")
    H.expect(G.name(gid) == S.fullName(a) .. " and " .. S.fullName(b), "two people are called by both names")

    -- a third who travels with one of them
    local c = person()
    c.party = { w = b.id, at = 1, why = "need" }
    P.touch()
    H.expect(G.sync() == true and c.grp == gid and G.size(gid) == 3, "somebody who goes along with one of them is of the group")
    H.expect(G.last ~= nil, "the change is told to whoever listens")

    -- you
    local f = person()
    f.party = { w = "player", at = 1, why = "love" }
    P.touch()
    G.sync()
    H.expect(f.grp ~= nil and f.grp ~= gid and G.isYours(f.grp) and G.of("player") == f.grp and G.voice(f.grp) == "player" and G.name(f.grp) == "your people", "you and somebody who goes with you are one more group, and you speak for it")
    H.expect(G.side("player") == f.grp and G.side("somebody else") == "somebody else", "your side is your group; a player with nobody is a side of one")

    -- a reason: something done to one of them, known to the others once they are told
    local x = person({ temper = 90 })
    M.face(b, x.id, HN.Places.now()); M.face(a, x.id, HN.Places.now())
    local t0 = B.trust(a, x.id)
    b.x = a.x + 500 -- (b is away from the others)
    Gr.add(b, x.id, 20, nil, { k = "struck", what = "a blow in the street" })
    local rs = G.reasons(gid, x.id)
    H.expect(#rs == 1 and near(rs[1].v, -20 * G.SHARE) and rs[1].r.by == x.id and rs[1].r.src == b.id and rs[1].r.told ~= true and rs[1].r.what == "a blow in the street", "a blow at one of them is the group's reason too: who did it, who saw it, in words")
    G.passOn(gid, G.now())
    H.expect(G.heard(a, x.id) == 0 and near(B.trust(a, x.id), t0), "the others have not heard it yet: they think of him what they did")
    b.x = a.x + 5
    G.passOn(gid, G.now())
    hours(1) -- (what was heard is worked out once an hour)
    H.expect(near(G.heard(a, x.id), -20 * G.SHARE * G.HEARD, 0.1) and B.trust(a, x.id) < t0 - 5, "back among them, it is told: now they all think less of him")
    H.expect(G.heard(b, x.id) == 0, "the one it happened to holds it themselves: it is not counted twice")
    local like, fear, known = G.view(a, x.id)
    H.expect(known == true and like < 0, "what one of them makes of him: they know him, and it is not good")

    -- one who knows nobody of that side goes by what was heard
    local like2, _, known2 = G.view(c, x.id)
    H.expect(known2 == false and near(like2, B.rest(c) + G.heard(c, x.id), 0.01) and like2 < 0, "somebody who never met him goes by what they were told")

    -- seen by one who never gets back: the group never learns it
    local y = person()
    c.x = a.x + 900
    Gr.add(c, y.id, 30, nil, { k = "struck", what = "robbed on the road" })
    H.expect(#G.reasons(gid, y.id) == 1, "(it is there, untold)")
    c.party = nil
    P.touch()
    G.sync()
    G.passOn(gid, G.now())
    H.expect(c.grp == nil and #G.reasons(gid, y.id) == 0, "they went their own way before telling anybody: the group never learns it")

    -- it fades
    hours(24 * 40)
    G.passOn(gid, G.now())
    H.expect(#G.reasons(gid, x.id) == 0 and G.heard(a, x.id) == 0, "weeks on, a blow like that is forgotten")

    -- the same thing again within a day is one reason; a good turn counts for them
    Gr.add(a, x.id, 5, nil, { k = "struck", what = "words" })
    Gr.add(a, x.id, 5, nil, { k = "struck", what = "words" })
    H.expect(#G.reasons(gid, x.id) == 1 and G.reasons(gid, x.id)[1].r.n == 2 and near(G.reasons(gid, x.id)[1].v, -10 * G.SHARE), "twice the same thing on one day is one reason, twice as heavy")
    local z = person()
    Gr.deed(a, z.id, "saved")
    local rz = G.reasons(gid, z.id)
    H.expect(#rz == 1 and rz[1].v > 5 and rz[1].r.k == "saved" and rz[1].r.what == Gr.DEEDS.saved.words, "a life saved is a reason for somebody")
    Gr.scare(a, z.id, 10)
    local _, fz = G.memory(gid, z.id)
    b.x = a.x
    G.passOn(gid, G.now())
    hours(1)
    _, fz = G.memory(gid, z.id)
    H.expect(fz > 2, "and a fright is remembered as fear")
    -- a fright goes with the deed, and frights do not crowd out what was done
    local bully = person()
    for i = 1, 30 do
        Gr.add(a, bully.id, 3, nil, { k = "k" .. i, what = "thing " .. i })
        Gr.scare(a, bully.id, 30)
    end
    local kinds, fears = 0, 0
    for _, r in ipairs(G.reasons(gid, bully.id)) do if r.r.k == "fear" then fears = fears + 1 else kinds = kinds + 1 end end
    H.expect(fears == 0 and kinds == G.REASONS, "a fright is kept with what was done, so thirty frights do not push out what they were for")
    G.passOn(gid, G.now()); hours(1)
    local _, fb = G.memory(gid, bully.id)
    H.expect(fb < 30 * G.SHARE * 16 * 0.5 and fb >= 30 * G.SHARE, "and fear does not add up like deeds: the worst fright, and a share of the rest (" .. HN.round(fb) .. ")")
    -- inside the group nothing is noted
    Gr.add(a, b.id, 10, nil, { k = "struck", what = "a quarrel at home" })
    H.expect(#G.reasons(gid, b.id) == 0 and #G.reasons(gid, gid) == 0, "a quarrel among themselves is their own affair")
    Gr.mend(a, b.id, 100)

    -- no more than so many reasons about one side
    for i = 1, G.REASONS + 6 do Gr.add(a, x.id, 2 + i, nil, { k = "k" .. i, what = "thing " .. i }) end
    H.expect(#G.reasons(gid, x.id) == G.REASONS, "only so many reasons are kept about one side: the slightest go")

    -- the say: who the others think most of, or fear
    for _ = 1, 4 do Gr.deed(a, b.id, "saved") end
    G.hour()
    H.expect(G.says(gid).v[b.id] > G.says(gid).v[a.id] and G.voice(gid) == b.id, "whoever the others think most of has the most say, and speaks for them")
    Gr.scare(b, a.id, 60)
    G.hour()
    hours(1); G.hour()
    H.expect(G.voice(gid) == a.id, "somebody feared enough has more say still")
    H.expect(G.name(gid) == S.fullName(a) .. " and " .. S.fullName(b), "(a name)")

    -- standing, in words
    local foe, pal, nobody = person(), person(), person()
    for _, r in ipairs({ a, b }) do
        M.face(r, foe.id, HN.Places.now()); M.face(r, pal.id, HN.Places.now())
        Gr.add(r, foe.id, 60, nil, { k = "struck", what = "shot at them" })
        for _ = 1, 3 do Gr.deed(r, pal.id, "saved") end
    end
    hours(1); G.hour()
    local sf, sp, sn = G.standing(gid, foe.id), G.standing(gid, pal.id), G.standing(gid, nobody.id)
    H.expect(sf.word == "enemies" and sf.known == true and sp.word == "friends" and sn.word == "nothing" and sn.known == false, "enemies, friends, and somebody they have nothing with either way")
    H.expect(G.WORDS[sf.word] ~= nil and G.describe(a, "player") ~= nil and #G.describe(a, "player") == 2, "it can be said in words")
    Gr.scare(a, nobody.id, 80); Gr.scare(b, nobody.id, 80)
    M.face(a, nobody.id, HN.Places.now()); M.face(b, nobody.id, HN.Places.now())
    hours(1); G.hour()
    H.expect(G.standing(gid, nobody.id).word == "afraid", "somebody feared and not liked: afraid of them")

    -- how strong a side looks, as far as it was seen
    foe.inv = { { t = "Base.Bat", d = "Bat", w = 1, wd = 1.1 } }; HN.Carry.touch(foe)
    local all1, n1 = G.strength(foe.id)
    local seen1, n2 = G.strength(foe.id, gid)
    local unseen = person()
    local _, n3 = G.strength(unseen.id, gid)
    H.expect(n1 == 1 and n2 == 1 and seen1 == all1 and all1 > G.might(pal) and n3 == 0, "strength is weapons, health and nerve; a side nobody has seen has none that they know of")

    nothingFailed({ "group" })
    HN.removeAll()
end

---------------------------------------------------------------------------
-- G1, second half: splitting, joining, and where what others hold goes
---------------------------------------------------------------------------
local function groupsG1b()
    session({ Group = true })
    local G, S, Gr, B, M, P, H2 = HN.Group, HN.Store, HN.Grudge, HN.Bond, HN.Meet, HN.Party, HN.House
    local a, b, c = person(nil, true), person(), person()
    local hid = household(a, b, c)
    local d, e = person(nil, true), person()
    household(d, e)
    G.sync()
    local g1, g2 = a.grp, d.grp
    H.expect(g1 ~= nil and g2 ~= nil and g1 ~= g2 and c.grp == g1 and e.grp == g2, "two households, two groups")

    -- g2 remembers something c did, and something nobody in particular did
    local out = person()
    Gr.add(d, c.id, 20, nil, { k = "struck", what = "took their water" })
    G.note(g2, g1, { k = "raid", v = -15, what = "came at night" })
    Gr.add(d, out.id, 10, nil, { k = "struck", what = "threw stones" })
    H.expect(#G.reasons(g2, g1) == 2 and #G.reasons(g2, out.id) == 1, "what one of them did is held against their group; so is what the group did")
    -- g1 knows something, told
    Gr.add(a, out.id, 12, nil, { k = "struck", what = "lied to them" })
    G.passOn(g1, G.now())
    H.expect(G.reasons(g1, out.id)[1].r.told == true, "(all of them at home: told)")

    -- c moves out and lives with a newcomer: a new group that knows what the old one knew
    local n = person(nil, true)
    H2.leave(c, "test", true)
    household(n, c)
    c.x = n.x
    H.expect(G.sync() == true and c.grp ~= g1 and c.grp == n.grp and a.grp == g1 and b.grp == g1, "one moves out and in with somebody else: a new group; the house keeps the old one")
    local g3 = c.grp
    H.expect(#G.reasons(g3, out.id) == 1 and #G.reasons(g1, out.id) == 1, "those who leave take what the group knew with them")
    local r21, r23 = G.reasons(g2, g1), G.reasons(g2, g3)
    H.expect(#r21 == 1 and r21[1].r.k == "raid" and #r23 == 1 and r23[1].r.by == c.id, "what others hold against the one who left follows him; what the group did stays with the group")

    -- somebody alone joins a group: what was held against them alone is held against their side
    H2.moveIn(out, d.hh, "need", d.id)
    G.sync()
    H.expect(out.grp == g2 and #G.reasons(g1, out.id) == 0 and #G.reasons(g1, g2) == 1 and #G.reasons(g2, out.id) == 0, "a loner joins: what others held against them is now about their group; their own group lets it lie")

    -- a group that is no more: what it did, each of them answers for
    G.note(g3, g1, { k = "raid", v = -10, what = "an old quarrel" })
    G.note(g1, g3, { k = "raid", v = -18, what = "burned the shed" })
    H2.leave(c, "test", true)
    G.sync()
    H.expect(G.get(g3) == nil and c.grp == nil and n.grp == nil, "two fall apart: no group")
    local rc, rn = G.reasons(g1, c.id), G.reasons(g1, n.id)
    H.expect(#rc == 1 and #rn == 1 and rc[1].r.what == "burned the shed" and #G.reasons(g1, g3) == 0, "what the group did, each of the two answers for")

    -- two households become one
    local s1, s2 = G.size(g1), G.size(g2)
    G.note(g2, lone ~= nil and lone.id or "nobody", { k = "x", v = 0 })
    for _, r in ipairs({ d, e, out }) do
        H2.leave(r, "test", true)
    end
    for _, r in ipairs({ d, e, out }) do H2.moveIn(r, a.hh, "love", a.id) end
    G.sync()
    H.expect(d.grp == g1 and e.grp == g1 and out.grp == g1 and G.get(g2) == nil and G.size(g1) == s1 + s2, "one household moves in with another: one group, the one whose house it is")
    H.expect(#G.reasons(g1, g1) == 0 and G.get(g1).mem[g2] == nil, "and nothing is held against themselves")
    H.expect(#G.reasons(g1, c.id) >= 1, "what both knew, they all know now")

    -- you take somebody in: your group
    local hh = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    local m1 = person()
    H2.moveIn(m1, hh, "love", "player")
    G.sync()
    H.expect(m1.grp ~= nil and G.isYours(m1.grp) and G.size(m1.grp) == 2 and G.home(m1.grp).b == "yours", "somebody who lives with you is of your group, and it lives in your house")

    -- the hour: each group thinks once a day
    local thought, hoursSeen = {}, 0
    G.onThink(function(gid) thought[gid] = (thought[gid] or 0) + 1 end)
    G.onHour(function() hoursSeen = hoursSeen + 1 end)
    worldHours = math.floor(worldHours / 24) * 24 + 24 -- (midnight)
    timeOfDay = nil
    for _ = 1, 48 do
        hours(1)
        HN.Paper.onHour(a.id)
        HN.Paper.onHour(b.id)
        for _ = 1, 40 do G.thinkStep() end -- (v0.3.47: they think one after the other, a little at a time)
    end
    H.expect(hoursSeen == 48, "the world's hour is done once, whoever asks first (" .. hoursSeen .. ")")
    H.expect(thought[g1] == 2 and thought[m1.grp] == 2, "each group thinks once a day (" .. tostring(thought[g1]) .. ")")

    -- somebody dies: no group of one
    S.remove(m1.id)
    G.sync()
    H.expect(G.of("player") == nil, "the last one with you is gone: you are alone again")

    nothingFailed({ "group" })
    HN.removeAll()
end

---------------------------------------------------------------------------
-- G2. What a group has put by together (HN_Commons)
---------------------------------------------------------------------------
local function jlist(t) return H.java("ArrayList", { size = function() return #t end, get = function(_, i) return t[i + 1] end }) end
-- A cupboard on a square, as the game has them. Returns { items, cap, obj }.
local function cupboard(kind, cap, x, y)
    local t = { items = {}, cap = cap }
    local box = H.java("ItemContainer", {
        getType = function() return kind end, isExplored = function() return true end, setDrawDirty = function() end,
        getCapacity = function() return t.cap end, getCapacityWeight = function() local w = 0; for _, it in ipairs(t.items) do w = w + it:getActualWeight() end return w end,
        isItemAllowed = function() return t.allowed ~= false end, AddItem = function(_, it) t.items[#t.items + 1] = it; return it end,
        getItems = function() return jlist(t.items) end,
        getItemsFromCategory = function() local out = {}; for _, it in ipairs(t.items) do if instanceof(it, "Food") then out[#out + 1] = it end end return jlist(out) end,
        contains = function(_, it) for _, o in ipairs(t.items) do if o == it then return true end end return false end,
        DoRemoveItem = function(_, it) for i = #t.items, 1, -1 do if t.items[i] == it then table.remove(t.items, i) end end end })
    t.obj = H.java("IsoObject", { getX = function() return x end, getY = function() return y end, getZ = function() return 0 end, getSprite = function() return nil end,
        hasWater = function() return false end, isTaintedWater = function() return false end, getFluidAmount = function() return 0 end, getContainerCount = function() return 1 end, getContainerByIndex = function() return box end,
        getProperties = function() return H.java("PropertyContainer", { has = function() return false end, get = function(_, k) if k == "CustomName" then return kind end return nil end }) end })
    squareObjs[key(x, y, 0)], solids[key(x, y, 0)] = { t.obj }, true
    t.count = function(ty) local n = 0; for _, it in ipairs(t.items) do if it:getFullType() == ty then n = n + 1 end end return n end
    return t
end
local function entry(t) return HN.Carry.read(instanceItem(t)) end
local function give(rec, t, n)
    for _ = 1, n or 1 do rec.inv[#rec.inv + 1] = entry(t) end
    HN.Carry.touch(rec)
end

local function groupsG2()
    session({ Group = true, Commons = true })
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    itemDefs["Base.Nails"] = { class = "InventoryItem", name = "Nails", w = 0.01, cmax = 0 }
    local G, C, S, N, Ca, Gv, L, Pk = HN.Group, HN.Commons, HN.Store, HN.Needs, HN.Carry, HN.Give, HN.Larder, HN.Pack
    local a, b = person(nil, true), person()
    household(a, b)
    G.sync()
    local gid, g = a.grp, G.get(a.grp)
    H.expect(C ~= nil and gid ~= nil and #C.of(gid) == 0 and C.count(gid, "Base.Plank") == 0, "a group starts with nothing put by")

    -- what kind of thing
    local apple, bottle, bandage, bat, plank, round = entry("Base.Apple"), entry("Base.WaterBottle"), entry("Base.Bandage"), entry("Base.BaseballBat"), entry("Base.Plank"), entry("Base.Bullets9mm")
    local pistol = { t = "Base.Pistol", d = "Pistol", w = 1.5, g = true, at = "Base.Bullets9mm", mt = "Base.9mmClip", am = 0 }
    local ammo = { ["Base.Bullets9mm"] = true }
    if os.getenv("DBG") then for _, e in ipairs({ apple, bottle, bandage, bat, plank, round }) do local o = {} for k, v in pairs(e) do o[#o + 1] = k .. "=" .. tostring(v) end table.sort(o) io.stderr:write(table.concat(o, " "), "\n") end end
    H.expect(C.kind(apple) == "food" and C.kind(bottle) == "water" and C.kind(bandage) == "care" and C.kind(bat) == "arms" and C.kind(pistol) == "arms" and C.kind(plank) == "stuff", "food, water, things for wounds, weapons, and the rest")
    H.expect(C.kind(round) == "stuff" and C.kind(round, ammo) == "rounds" and C.kind(entry("Base.BandageDirty")) == "stuff", "rounds are rounds when somebody has the gun for them; a dirty bandage is no bandage")
    H.expect(near(C.amount(apple, "food", N.now()), 0.15) and near(C.amount(bottle, "water", N.now()), 0.8) and C.amount(round, "rounds") == 1, "how much of its kind a thing is")

    -- in, out, how many
    H.expect(C.put(gid, plank) and C.put(gid, entry("Base.Plank")) and C.put(gid, entry("Base.Nails")) and C.count(gid, "Base.Plank") == 2 and C.count(gid, { "Base.Plank", "Base.Nails" }) == 3, "things put by are counted by type")
    local used = C.use(gid, "Base.Plank", 5)
    H.expect(#used == 2 and C.count(gid, "Base.Plank") == 0 and C.count(gid, "Base.Nails") == 1, "used up: as many as there are, and no more")
    H.expect(C.put(gid, { t = "Base.Anvil", d = "Anvil", w = 500 }) == false, "what there is no room for is not put by")
    H.expect(C.take(gid, C.of(gid)[1]) == true and #C.of(gid) == 0, "(taken off again)")

    -- the shopping list
    H.expect(C.wanted(gid, "Base.Plank") == false, "(nothing asked for)")
    C.ask(gid, "wall1", "Base.Plank", 2, "a wall")
    H.expect(C.missing(gid, "wall1") == 2 and C.wanted(gid, "Base.Plank") == true and near(C.short(gid, "stuff"), 1), "the builder asks for two planks: they are wanted, and all of it is missing")
    local hook = Ca.wantHooks[#Ca.wantHooks]
    local stt = { ppl = {} }
    H.expect(hook(a, stt, instanceItem("Base.Plank")) == true and hook(a, stt, instanceItem("Base.Nails")) == false and hook(person(), stt, instanceItem("Base.Plank")) == false, "one of them out looking takes a plank now; nobody else does")
    H.expect(Ca.wants(a, stt, instanceItem("Base.Plank")) == true, "(through the mod's own question)")
    give(a, "Base.Plank", 1)
    local sp = C.spare(a, g)
    H.expect(#sp == 1 and sp[1].t == "Base.Plank", "what was asked for is what they would put by")
    C.putBy(a, g)
    H.expect(C.count(gid, "Base.Plank") == 1 and Ca.count(a, "Base.Plank") == 0 and C.missing(gid, "wall1") == 1 and near(C.short(gid, "stuff"), 0.5), "brought home and put by: one still missing")
    C.put(gid, entry("Base.Plank"))
    H.expect(C.missing(gid, "wall1") == 0 and C.wanted(gid, "Base.Plank") == false and C.short(gid, "stuff") == 0, "two are there: no more are wanted")
    C.unask(gid, "wall1")
    H.expect(g.asks == nil, "the wish is taken back")
    C.use(gid, "Base.Plank", 2)

    -- how short they are
    local s0 = C.short(gid, "food")
    H.expect(s0 > 0.9, "nothing to eat anywhere: as short as can be")
    local alone = person()
    N.set(a, "hunger", 0); N.set(alone, "hunger", 0)
    H.expect(Gv.short(a, "food") > Gv.short(alone, "food") + 0.2, "one of a hungry house values food more than somebody alone with the same pockets")
    for _ = 1, 40 do C.put(gid, entry("Base.Apple"), true) end
    hours(1 / 30)
    local s1 = C.short(gid, "food")
    H.expect(s1 < 0.45 and s1 > 0.1, "forty apples between two: a good deal less short, and never quite at nothing (" .. s1 .. ")")
    H.expect(near(L.stored(a, N.now()), 40 * 0.15 / 2, 0.05), "each one's share of it counts as food at home")
    H.expect(C.worst(gid) ~= "food", "food is not what they miss most any more")
    H.expect(C.short(gid, "arms") == 1 and C.short(gid, "rounds") == 0, "nobody has a weapon; nobody has a gun to want rounds for")

    -- a meal out of the stores
    N.set(a, "hunger", 0.3)
    C.serve(a, g)
    H.expect(a.home.store ~= nil and #a.home.store == C.MEAL and #C.of(gid) == 40 - C.MEAL and C.last.what == "took", "Peckish at home: a meal's worth comes out of the stores")
    C.putBy(a, g)
    H.expect(a.home.store == nil and #C.of(gid) == 40, "what is not eaten goes back")
    -- (while food is tight: one thing)
    local keep = {}
    for i = #C.of(gid), 4, -1 do keep[#keep + 1] = table.remove(C.of(gid), i) end
    hours(1 / 30)
    C.serve(a, g)
    H.expect(#a.home.store == 1 and #C.of(gid) == 2, "with next to nothing left, one thing a meal")
    C.putBy(a, g)
    for i = 1, #keep do C.of(gid)[#C.of(gid) + 1] = keep[i] end
    -- what has gone off is thrown out
    local old = entry("Base.Apple")
    old.a = 100
    C.put(gid, old)
    N.set(a, "hunger", 0.3)
    C.serve(a, g)
    local has = false
    for _, e in ipairs(C.of(gid)) do if e == old then has = true end end
    H.expect(not has and #a.home.store == C.MEAL and a.home.store[1] ~= old and a.home.store[2] ~= old, "what has gone off is thrown out, not served")
    C.putBy(a, g)
    N.set(a, "hunger", 0)

    -- a bandage, a weapon, rounds
    C.put(gid, entry("Base.Bandage")); C.put(gid, entry("Base.BaseballBat")); C.put(gid, entry("Base.KitchenKnife"))
    for _ = 1, 30 do C.put(gid, entry("Base.Bullets9mm"), true) end
    HN.Health.wound(b, 1, "dw", HN.Health.now(), nil, "a test")
    H.expect(HN.Health.wantsBandage(b) ~= nil, "(wounded)")
    C.serve(b, g)
    H.expect(Ca.count(b, "Base.Bandage") == 1 and Ca.count(b, "Base.BaseballBat") == 1 and Ca.count(b, "Base.KitchenKnife") == 0 and C.count(gid, "Base.Bandage") == 0, "wounded and unarmed: a bandage, and the better weapon")
    H.expect(Ca.count(b, "Base.Bullets9mm") == 0, "no gun: no rounds")
    b.inv[#b.inv + 1] = pistol; Ca.touch(b)
    C.serve(b, g)
    H.expect(Ca.count(b, "Base.Bullets9mm") == C.ROUNDS and C.count(gid, "Base.Bullets9mm") == 30 - C.ROUNDS, "a gun: rounds for it, as many as they keep on them")
    C.serve(b, g)
    H.expect(Ca.count(b, "Base.Bullets9mm") == C.ROUNDS, "(and no more the next hour)")
    hours(1 / 30)
    H.expect(C.short(gid, "arms") == 0 and C.short(gid, "rounds") > 0 and C.short(gid, "rounds") < 0.5, "one unarmed, one weapon put by: not short of weapons; rounds, a little")

    -- what they can spare goes in
    local c = person({ honesty = 90 })
    household(a, c)
    G.sync()
    give(c, "Base.Apple", 12); give(c, "Base.BaseballBat", 1); give(c, "Base.KitchenKnife", 1); give(c, "Base.Bandage", 4); give(c, "Base.Bullets9mm", 6)
    local before = #C.of(gid)
    C.putBy(c, g)
    H.expect(Ca.count(c, "Base.BaseballBat") == 1 and Ca.count(c, "Base.KitchenKnife") == 0, "the better weapon stays on them, the other is put by")
    H.expect(Ca.count(c, "Base.Bandage") == C.BANDAGES and Ca.count(c, "Base.Bullets9mm") == 0, "a couple of bandages stay; rounds for a gun somebody else has go in")
    local kept = Ca.count(c, "Base.Apple")
    H.expect(kept >= 3 and kept <= 8 and #C.of(gid) > before + 6, "about a day's food stays on them, the rest goes in (" .. kept .. " apples kept)")
    -- held by fear, or not honest: more is kept back
    local d = person({ honesty = 10 })
    household(a, d)
    G.sync()
    give(d, "Base.Apple", 12)
    C.putBy(d, g)
    H.expect(C.keepsBack(d) and not C.keepsBack(c) and Ca.count(d, "Base.Apple") > kept + 3, "somebody not honest keeps more back (" .. Ca.count(d, "Base.Apple") .. " apples)")
    c.hhWhy = "fear"
    H.expect(C.keepsBack(c), "so does somebody who is only there out of fear")
    c.hhWhy = "love"

    -- with the hour itself: somebody hungry at home eats out of the stores
    HN.Home.ON = true
    local e2 = person()
    household(a, e2)
    G.sync()
    N.set(e2, "hunger", 0.35); N.set(e2, "thirst", 0); N.set(e2, "fatigue", 0)
    local n0, h0 = C.have(gid).food, N.value(e2, "hunger", N.now())
    HN.Paper.onHour(e2.id)
    H.expect(N.value(e2, "hunger", N.now()) < h0 - 0.1 and C.have(gid).food < n0 and (e2.home.store == nil), "the hour far away: hungry at home, they eat what was put by, and nothing is left lying about")
    -- away from home, or out, nothing is touched
    local n1 = #C.of(gid)
    e2.x = e2.x + 500
    N.set(e2, "hunger", 0.35)
    H.expect(C.atStores(e2, g) == false, "away from the house the stores are out of reach")
    e2.x = a.x

    -- near you: the list becomes real things in the cupboard
    session({ Group = true, Commons = true })
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    G, C, S, N, Ca, L = HN.Group, HN.Commons, HN.Store, HN.Needs, HN.Carry, HN.Larder
    local p1, p2 = person(nil, false, 120, 100), person(nil, false, 120, 100)
    p1.home = { b = "hnear", x = 120, y = 100, z = 0, q = 30, at = 1 }
    household(p1, p2)
    G.sync()
    gid, g = p1.grp, G.get(p1.grp)
    local cup = cupboard("counter", 20, 121, 100)
    for _, r in ipairs({ p1, p2 }) do r.home.box = { x = 121, y = 100, z = 0, sx = 121, sy = 101, food = 0, w = "counter" } end
    C.put(gid, entry("Base.Plank")); C.put(gid, entry("Base.Plank")); C.put(gid, entry("Base.Bandage")); C.put(gid, entry("Base.Apple"))
    farLand = function() return true end
    C.hour(G.now())
    H.expect(#cup.items == 0 and #C.of(gid) == 4, "while their house is not loaded nothing is put anywhere")
    farLand = function(x, y) return math.abs(x - player:getX()) > 60 or math.abs(y - player:getY()) > 60 end
    C.hour(G.now())
    H.expect(#cup.items == 4 and cup.count("Base.Plank") == 2 and #C.of(gid) == 0 and C.last.what == "settled", "you come near: what they put by is in their cupboard, thing for thing")
    H.expect(g.real ~= nil and #g.real == 3 and C.count(gid, "Base.Plank") == 2 and near(p1.home.box.food, 0.15), "and they know what is in it: the food as food, the rest as things")
    -- you take a plank out of it; they notice the next time one of them stands at it
    for i = #cup.items, 1, -1 do if cup.items[i]:getFullType() == "Base.Plank" then table.remove(cup.items, i) break end end
    H.expect(C.count(gid, "Base.Plank") == 2, "(they have not looked yet)")
    L.count(p2, cup.obj)
    H.expect(C.count(gid, "Base.Plank") == 1, "one of them looks in the cupboard: a plank is gone, and they know")
    -- far away again: used up out of the real cupboard, and owed to it
    farLand = function() return true end
    local got = C.use(gid, { "Base.Plank" }, 1)
    H.expect(#got == 1 and C.count(gid, "Base.Plank") == 0 and g.owe["Base.Plank"] == 1 and cup.count("Base.Plank") == 1, "far away a plank is used for building: it is owed to the cupboard")
    HN.Health.wound(p1, 1, "dw", HN.Health.now(), nil, "a test")
    C.serve(p1, g)
    H.expect(Ca.count(p1, "Base.Bandage") == 1 and g.owe["Base.Bandage"] == 1, "so is a bandage somebody needed")
    C.put(gid, entry("Base.KitchenKnife"))
    farLand = function(x, y) return math.abs(x - player:getX()) > 60 or math.abs(y - player:getY()) > 60 end
    C.hour(G.now())
    H.expect(cup.count("Base.Plank") == 0 and cup.count("Base.Bandage") == 0 and cup.count("Base.KitchenKnife") == 1 and g.owe == nil, "you come back: what was used is out of the cupboard, what was put by is in it")
    -- a weapon in a real cupboard is not taken on paper: it can't be in two places
    farLand = function() return true end
    local p3 = person()
    household(p1, p3)
    G.sync()
    C.serve(p3, g)
    H.expect(Ca.count(p3, "Base.KitchenKnife") == 0 and cup.count("Base.KitchenKnife") == 1 and g.owe == nil, "a weapon lying in a real cupboard is left there until somebody fetches it in person")
    -- a cupboard that is full: the rest stays on the list, and is tried again a day later
    farLand = function(x, y) return math.abs(x - player:getX()) > 60 or math.abs(y - player:getY()) > 60 end
    cup.cap = 0.5
    C.put(gid, entry("Base.Plank"))
    C.hour(G.now())
    H.expect(#C.of(gid) == 1 and g.full ~= nil and cup.count("Base.Plank") == 0, "no room in the cupboard: it stays on the list")
    cup.cap = 20
    C.hour(G.now())
    H.expect(#C.of(gid) == 1, "(not tried again the same day)")
    hours(25)
    C.hour(G.now())
    H.expect(#C.of(gid) == 0 and cup.count("Base.Plank") == 1, "a day later it goes in")

    -- groups come and go: what is put by stays with the house
    session({ Group = true, Commons = true })
    G, C, S, H2 = HN.Group, HN.Commons, HN.Store, HN.House
    local q1, q2, q3, q4 = person(nil, true), person(), person(nil, true), person()
    household(q1, q2); household(q3, q4)
    G.sync()
    local ga, gb = q1.grp, q3.grp
    C.put(ga, entry("Base.Apple")); C.put(gb, entry("Base.Bandage")); C.put(gb, entry("Base.Bandage"))
    C.ask(gb, "x", "Base.Nails", 3)
    for _, r in ipairs({ q3, q4 }) do H2.leave(r, "test", true) end
    for _, r in ipairs({ q3, q4 }) do H2.moveIn(r, q1.hh, "love", q1.id) end
    G.sync()
    H.expect(G.get(gb) == nil and #C.of(ga) == 3 and G.get(ga).asks ~= nil and G.get(ga).asks.x ~= nil, "two households become one: one store, and one shopping list")
    for _, r in ipairs({ q2, q3, q4 }) do H2.leave(r, "test", true) end
    G.sync()
    H.expect(G.get(ga) == nil and q1.grp == nil and q1.home ~= nil and q1.home.store ~= nil and #q1.home.store == 3, "everybody else moves out: the one who stays keeps what is in the house")

    nothingFailed({ "group", "commons" })
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- G4. Diplomacy (HN_Envoy)
---------------------------------------------------------------------------
-- Two households far away, n people each, who know each other's faces and where they live.
local function twoGroups(xa, xb, n, pa, pb, nb)
    local G, M = HN.Group, HN.Meet
    local A, B = {}, {}
    for i = 1, n or 3 do A[i] = person(pa, i == 1, xa, 40000) end
    for i = 1, nb or n or 3 do B[i] = person(pb, i == 1, xb, 40000) end
    household(A[1], unpack(A, 2))
    household(B[1], unpack(B, 2))
    G.sync()
    local now = HN.Places.now()
    for _, a in ipairs(A) do
        for _, b in ipairs(B) do
            M.face(a, b.id, now).h = B[1].home.b
            M.face(b, a.id, now).h = A[1].home.b
        end
    end
    return A, B, A[1].grp, B[1].grp
end
-- (what the two think of each other, to start from: 0.6 of this is each one's regard)
local function regard(ga, gb, pts)
    HN.Group.note(ga, gb, { k = "before", v = pts, what = "what went before" })
    HN.Group.note(gb, ga, { k = "before", v = pts, what = "what went before" })
    hours(1)
end
-- Hour by hour, the errands only.
local function errands(n)
    for _ = 1, n do
        hours(1)
        HN.Envoy.hour(HN.Group.now())
    end
end

local function groupsG4()
    session({ Group = true, Commons = true, Envoy = true })
    local G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    local A, B, ga, gb = twoGroups(40000, 40100)
    H.expect(E ~= nil and G.knowsHome(ga, gb) ~= nil and E.busy(ga) == nil, "two households that know where the other lives")

    -- asking: A has nothing, B has plenty, they are on good terms
    regard(ga, gb, 20)
    for _ = 1, 60 do C.put(gb, entry("Base.Apple"), true) end
    hours(1 / 30)
    H.expect(G.standing(ga, gb).word == "good" and C.short(ga, "food") >= E.ASK and C.short(gb, "food") < E.SPARE, "(one is hungry, the other well off, and they get on)")
    local v, gift = E.wouldGive(gb, ga, "food")
    H.expect(v > 0 and gift == false, "the others would give: as a loan, between people on good terms")
    H.expect(E.think(ga, G.get(ga), G.now()) == "ask", "a hungry group sends somebody to ask")
    local t = E.busy(ga)
    H.expect(t ~= nil and t.k == "ask" and t.to == gb and #t.who == 2 and S.get(t.who[1]).pp ~= nil and E.atHome(S.get(t.who[1])) == false, "two of them are on the road: out, not at home")
    H.expect(E.think(ga, G.get(ga), G.now()) == nil, "one errand at a time")
    local stayed = 0
    for _, a in ipairs(A) do if a.pp == nil then stayed = stayed + 1 end end
    H.expect(stayed == 1, "somebody stays home")
    local before = #C.of(gb)
    errands(1)
    if os.getenv("DBG") then io.stderr:write("walk ", tostring(t.walk), " stage ", tostring(t.stage), " res ", tostring(E.last and E.last.res), " now ", G.now(), " arrive ", t.arrive, " hosts ", #E.hosts(gb), " carriers ", #E.carriers(t), "\n") for k in pairs(HN.disabled) do io.stderr:write("disabled ", k, "\n") end end
    H.expect(t.stage == "back" and E.last.res == "lent" and #C.of(gb) < before and Ca.count(S.get(t.who[1]), "Base.Apple") + Ca.count(S.get(t.who[2]), "Base.Apple") == before - #C.of(gb), "they are given real things out of the others' stores, into their own pockets")
    H.expect(S.get(t.who[1]).x == 40100, "(they stand at the others' door)")
    local debts = E.pacts(ga, gb, "debt")
    H.expect(#debts == 1 and debts[1].kind == "food" and debts[1].v > 0.5 and debts[1].due > G.now(), "and it is a debt, due in a week")
    local rs = G.reasons(ga, gb)
    H.expect(rs[1].r.k == "lent" or rs[2].r.k == "lent", "the askers remember it for them")
    errands(1)
    H.expect(E.busy(ga) == nil and A[2].pp == nil and A[3].pp == nil and S.get(t.who[1]).x == 40000, "an hour on they are home again")
    C.putBy(S.get(t.who[1]), G.get(ga)); C.putBy(S.get(t.who[2]), G.get(ga))
    H.expect(#C.of(ga) >= 1, "and what they can spare of it goes into their own stores")
    H.expect(E.think(ga, G.get(ga), G.now()) ~= "ask", "they do not come asking again the next day")

    -- paying back
    for _ = 1, 60 do C.put(ga, entry("Base.Apple"), true) end
    hours(1 / 30)
    H.expect(E.think(ga, G.get(ga), G.now()) == "pay", "with enough of their own, they take back what they owe")
    t = E.busy(ga)
    H.expect(t ~= nil and #E.cargo(t) >= 1 and t.d.cargo == #E.cargo(t), "(the things are in the carrier's pockets)")
    -- (the game is saved and loaded while they are on the road: every table comes back as a copy)
    for _, id in ipairs(t.who) do S.get(id).inv = serialize(S.get(id).inv) Ca.touch(S.get(id)) end
    H.expect(#E.cargo(t) >= 1, "saved and loaded on the way: they still know what they are carrying")
    before = #C.of(gb)
    errands(1)
    H.expect(E.last.res == "paid" and #C.of(gb) > before and #E.pacts(ga, gb, "debt") == 0 and E.word(gb, ga) == 1, "paid: nothing is owed any more, and their word is worth more")
    local marked = 0
    for _, e in ipairs(C.of(gb)) do if e.cg ~= nil then marked = marked + 1 end end
    H.expect(marked == 0, "what was handed over is nobody's cargo any more")
    local paid = false
    for _, r in ipairs(G.reasons(gb, ga)) do if r.r.k == "paid" then paid = true end end
    H.expect(paid, "the others remember that they paid")
    errands(1)

    -- a debt that is not paid; and a kind creditor
    local p = E.pact("debt", ga, gb, { kind = "food", v = 3, n = 4, due = G.now() - 10 })
    local l0 = G.memory(gb, ga)
    E.dues(gb, G.now())
    hours(1)
    H.expect(G.memory(gb, ga) < l0 - 1 and E.word(gb, ga) == 0 and p.late ~= nil, "a debt past its day is held against them, and their word is worth less")
    local l1 = G.memory(gb, ga)
    E.dues(gb, G.now())
    hours(1)
    H.expect(near(G.memory(gb, ga), l1, 0.2), "(not again the next hour)")
    E.drop(p)
    for _, b in ipairs(B) do b.pe.kindness = 90 end
    p = E.pact("debt", ga, gb, { kind = "food", v = 0.3, n = 2, due = G.now() - 10 })
    E.dues(gb, G.now())
    H.expect(#E.pacts(ga, gb, "debt") == 0, "kind people let a small debt go")
    for _, b in ipairs(B) do b.pe.kindness = 50 end

    -- nobody would give to people they think little of, or when they are short themselves
    local s2 = session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(41000, 41100)
    regard(ga, gb, 20)
    for _ = 1, 4 do C.put(gb, entry("Base.Apple"), true) end
    hours(1 / 30)
    H.expect(E.wouldGive(gb, ga, "food") < 0, "people short of food themselves do not give it away")
    H.expect(E.think(ga, G.get(ga), G.now()) == "ask", "(they ask all the same)")
    errands(1)
    H.expect(E.last.res == "none" and #E.pacts(ga, gb, "debt") == 0 and #C.of(gb) == 4, "they have none to spare: nothing changes hands")
    errands(1)
    hours(1); G.passOn(ga, G.now()); hours(1)
    H.expect(#G.reasons(ga, gb) == 1 and G.get(ga).mem[gb].has.food == false, "nobody holds that against them; and now it is known that they have none")
    hours(E.ASK_AGAIN / 60 + 1)
    H.expect(E.think(ga, G.get(ga), G.now()) == nil, "so nobody walks over there again that week")
    hours(E.KNOWN_MIN / 60)
    H.expect(E.think(ga, G.get(ga), G.now()) == "ask", "(later they try again: things change)")
    errands(2)
    -- people with plenty who think little of the askers: that is held against them
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(41500, 41600)
    G.note(ga, gb, { k = "before", v = 20, what = "what went before" })
    G.note(gb, ga, { k = "before", v = -40, what = "what went before" })
    hours(1)
    for _ = 1, 60 do C.put(gb, entry("Base.Apple"), true) end
    hours(1 / 30)
    H.expect(E.think(ga, G.get(ga), G.now()) == "ask", "(they ask)")
    errands(1)
    H.expect(E.last.res == "no" and #C.of(gb) == 60, "turned away by people with plenty")
    errands(1)
    hours(1); G.passOn(ga, G.now()); hours(1)
    local refused = false
    for _, r in ipairs(G.reasons(ga, gb)) do if r.r.k == "refused" and r.v < -2 then refused = true end end
    H.expect(refused, "and being turned away in need, by people who had it, is remembered")

    -- a warning
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(42000, 42100, 3, nil, { honesty = 80 })
    H.expect(E.think(ga, G.get(ga), G.now()) == nil, "nothing between them: nothing to do")
    Gr.add(A[1], B[1].id, 18, nil, { k = "struck", what = "took their water at the pump" })
    G.passOn(ga, G.now()); hours(1)
    H.expect(G.standing(ga, gb).word == "wary" or G.standing(ga, gb).word == "odds", "(one of them was robbed: they think less of the others)")
    H.expect(E.think(ga, G.get(ga), G.now()) == "warn", "they send somebody to say so")
    errands(1)
    H.expect(E.last.res == "promised" and G.get(ga).mem[gb].warned ~= nil and #E.pacts(gb, ga, "promise") == 1, "the others are warned, and say it will not happen again")
    G.passOn(gb, G.now()); hours(1)
    local _, fear = G.memory(gb, ga)
    H.expect(fear > 1, "a warning at the door frightens a little")
    errands(1)
    H.expect(E.think(ga, G.get(ga), G.now()) == nil, "said once: not again for days")
    -- the same again after a warning: double, and against their word
    hours(2)
    Gr.add(A[2], B[2].id, 10, nil, { k = "struck", what = "took their bucket" })
    local worst = G.reasons(ga, gb)[1]
    H.expect(near(worst.r.v, -(10 * G.SHARE * E.DOUBLE + E.KEPT), 0.01) and string.find(worst.r.what, "after being warned", 1, true) ~= nil and #E.pacts(gb, ga, "promise") == 0 and E.word(ga, gb) == -1, "the same again after a warning counts double, and their word is broken")
    -- a promise that is kept
    local pr = E.pact("promise", gb, ga, { til = G.now() - 1 })
    E.dues(ga, G.now())
    H.expect(#E.pacts(gb, ga, "promise") == 0 and E.word(ga, gb) == 0, "a promise kept to its day counts for them")
    -- proud and stronger: they hold the warning against the ones who came
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(43000, 43100, 3, nil, { pride = 90, honesty = 20 })
    for _, b in ipairs(B) do give(b, "Base.Axe", 1) end
    Gr.add(A[1], B[1].id, 18, nil, { k = "struck", what = "took their water" })
    G.passOn(ga, G.now()); hours(1)
    H.expect(E.think(ga, G.get(ga), G.now()) == "warn", "(a warning)")
    errands(1)
    G.passOn(gb, G.now()); hours(1)
    H.expect(E.last.res == "warned" and #E.pacts(gb, ga, "promise") == 0 and G.memory(gb, ga) < 0, "proud people who are the stronger promise nothing, and hold it against them")
    errands(1)

    -- a truce
    H.expect(E.truce(ga, gb) == nil, "(no truce)")
    E.makeTruce(ga, gb, G.now())
    H.expect(E.truce(ga, gb) ~= nil and E.truce(gb, ga) ~= nil, "a truce holds both ways")
    hours(1)
    Gr.add(B[2], A[2].id, 6, nil, { k = "struck", what = "words that nearly came to blows" })
    G.passOn(gb, G.now())
    H.expect(E.truce(ga, gb) ~= nil, "hard words do not break a truce")
    B[1].x = B[1].x + 500 -- (away from the others when it happens)
    Gr.add(B[1], A[1].id, 12, nil, { k = "struck", what = "a blow" })
    G.passOn(gb, G.now())
    H.expect(E.truce(ga, gb) ~= nil, "a blow does: but not before the others know of it")
    B[1].x = B[1].x - 500
    G.passOn(gb, G.now())
    local wr = G.reasons(gb, ga)[1]
    H.expect(E.truce(ga, gb) == nil and wr.r.v < -(E.BROKE) and string.find(wr.r.what, "under a truce", 1, true) ~= nil and E.word(gb, ga) == -1, "a blow under a truce breaks it, and is one of the worst things there is")
    E.makeTruce(ga, gb, G.now())
    hours(E.TRUCE_MIN / 60 + 1)
    H.expect(E.truce(ga, gb) == nil, "after its time a truce is just peace")
    E.dues(ga, G.now())
    H.expect(#E.pacts(nil, nil, "truce") == 0, "(and is cleared away)")
    -- asked for by an errand: both must want it
    E.truceHook = function(gid) return gid == gb and 50 or 0 end
    local who = E.pick(ga, 1, gb, G.now())
    H.expect(who ~= nil, "(somebody would go)")
    H.expect(E.start(ga, "truce", gb, who, {}, G.now()) ~= nil, "(sent)")
    errands(1)
    H.expect(E.last.res == "truce" and E.truce(ga, gb) ~= nil, "they ask for peace and the others want it too: a truce")
    errands(1)
    E.truceHook = function() return -200 end
    for _, pp in ipairs(E.pacts(nil, nil, "truce")) do E.drop(pp) end
    who = E.pick(ga, 1, gb, G.now())
    E.start(ga, "truce", gb, who, {}, G.now())
    errands(1)
    H.expect(E.last.res == "no" and E.truce(ga, gb) == nil, "the others do not want it: none")
    errands(1)
    E.truceHook = nil

    -- who goes: the hurt and the frightened stay home; ground you are near; somebody who never comes back
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(44000, 44100)
    H.expect(#E.pick(ga, 5, gb, G.now()) == 2, "of three, two go at most")
    for _, a in ipairs(A) do for _, b in ipairs(B) do Gr.scare(a, b.id, 80) end end
    H.expect(E.pick(ga, 2, gb, G.now()) == nil, "nobody goes to people they are that afraid of")
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(44000, 44100)
    for i = 1, 2 do A[i].pe.nerve = 100 for part = 1, HN.Health.N do HN.Health.setPartHealth(A[i], part, 5) end end
    local pk = E.pick(ga, 2, gb, G.now())
    H.expect(HN.Health.overall(A[1]) < E.HP and pk ~= nil and #pk == 1 and pk[1] == A[3], "the badly hurt stay home, however brave (" .. HN.Health.overall(A[1]) .. ")")
    A[3].nd = A[3].nd or {}
    local t3, why = E.start(ga, "warn", gb, pk, nil, G.now())
    H.expect(t3 ~= nil, "(sent)")
    S.remove(A[3].id)
    errands(1)
    H.expect(E.last.res == "lost" and E.busy(ga) == nil and G.get(ga).mem == nil, "the one who went dies on the way: nobody comes back, and nobody learns how it went")
    -- loaded ground
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(45000, 45100)
    local realFar = farLand
    farLand = function(x, y) return x < 45050 end
    local _, why2 = E.start(ga, "warn", gb, E.pick(ga, 1, gb, G.now()), nil, G.now())
    H.expect(why2 == "near", "nobody sets out for a place you are standing at")
    farLand = realFar
    local t4 = E.start(ga, "warn", gb, E.pick(ga, 1, gb, G.now()), nil, G.now())
    farLand = function(x, y) return x < 45050 end
    errands(2)
    H.expect(t4.stage == "out" and t4.held ~= nil and S.get(t4.who[1]).x == 45000, "you turn up there while they are on the way: they wait out of your sight")
    local took = 0
    E.inPerson = function(tr) took = took + 1 return false end
    errands(E.HOLD_MIN / 60)
    H.expect(took > 0 and t4.stage == "back" and t4.res == "held" and G.get(ga).mem == nil, "half a day of that and they give it up; whoever plays arrivals near you was asked each hour")
    E.inPerson = nil
    farLand = realFar
    errands(2)
    H.expect(E.busy(ga) == nil, "(home)")
    -- nobody in
    for _, b in ipairs(B) do b.x = b.x + 30 end
    local t5 = E.start(ga, "warn", gb, E.pick(ga, 1, gb, G.now()), nil, G.now())
    errands(2)
    H.expect(t5.stage == "out" and t5.waited == 2 and S.get(t5.who[1]).x == 45100, "nobody in: they wait at the door")
    errands(E.WAIT_H)
    H.expect(E.last.res == "nobody" and G.get(ga).mem == nil and t5.stage == "back", "nobody comes home for hours: they go, and nothing was said")
    errands(1)
    -- ... and when somebody comes home while they wait
    for _, b in ipairs(B) do b.x = b.x - 30 end
    B[1].x = B[1].x + 30
    local t6 = E.start(ga, "warn", gb, E.pick(ga, 1, gb, G.now()), nil, G.now())
    for _, b in ipairs(B) do b.x = b.x + 30 end
    errands(2)
    for _, b in ipairs(B) do b.x = 45100 end
    errands(1)
    H.expect(E.last.res ~= "nobody" and G.get(ga).mem ~= nil and G.get(ga).mem[gb].warned ~= nil, "somebody comes home while they wait: it is said after all")
    errands(1)

    -- you: nothing is sent to you or decided for you
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    A, B, ga, gb = twoGroups(46000, 46100)
    local mine = person()
    mine.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    G.sync()
    local gy = mine.grp
    for _, a in ipairs(A) do M.face(a, "player", HN.Places.now()); M.face(a, mine.id, HN.Places.now()) end
    G.note(ga, gy, { k = "before", v = 30, what = "you helped them once" })
    hours(1)
    H.expect(G.standing(ga, gy).word == "good", "(they are on good terms with you and yours)")
    H.expect(E.think(ga, G.get(ga), G.now()) == "ask" and E.busy(ga) == nil, "hungry, and you are who they would ask: nobody is sent")
    local ints = E.intents("player")
    H.expect(#ints == 1 and ints[1].gid == ga and ints[1].k == "ask" and ints[1].d.kind == "food", "it is what they have in mind for the next time they see you")
    H.expect(E.think(gy, G.get(gy), G.now()) == nil and E.busy(gy) == nil, "your own people set out on nothing by themselves")
    hours(E.INTENT_MIN / 60 + 1)
    H.expect(#E.intents("player") == 0, "after three days it is let go")
    -- you send somebody
    local hh = HN.House.found({ b = "yours", x = 46400, y = 40000, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    mine.party = nil
    mine.x, mine.y = 46400, 40000
    HN.House.moveIn(mine, hh, "love", "player")
    local m2 = person(nil, false, 46400, 40000)
    HN.House.moveIn(m2, hh, "love", "player")
    G.sync()
    gy = mine.grp
    for _, r in ipairs({ mine, m2 }) do for _, a in ipairs(A) do M.face(r, a.id, HN.Places.now()).h = A[1].home.b end end
    farLand = function(x, y) return true end
    G.note(gy, ga, { k = "before", v = 30, what = "old friends" })
    hours(1)
    H.expect(G.get(gy).hh ~= nil and C.short(gy, "food") >= E.ASK and G.standing(gy, ga).word == "good" and E.think(gy, G.get(gy), G.now()) == nil and E.busy(gy) == nil and G.get(gy).intent == nil, "your people are hungry and have friends to ask: still nobody goes unless you say so")
    local ty, whyY = E.send(gy, "warn", ga, { mine }, nil, G.now())
    H.expect(ty ~= nil and mine.pp ~= nil, "you send one of yours: they go (" .. tostring(whyY) .. ")")
    errands(6)
    H.expect(E.busy(gy) == nil and G.get(gy).mem[ga].warned ~= nil and mine.x == 46400, "and it is done: a walk there, a word at the door, a walk back")
    for _, a in ipairs(A) do Gr.scare(mine, a.id, 90) end
    H.expect(select(2, E.send(gy, "warn", ga, { mine }, nil, G.now())) == "unwilling", "somebody too afraid of them says no")

    -- a meeting on the road: they tell each other where they live and what they are short of
    session({ Group = true, Commons = true, Envoy = true })
    G, C, E, S, N, Ca, Gr, M = HN.Group, HN.Commons, HN.Envoy, HN.Store, HN.Needs, HN.Carry, HN.Grudge, HN.Meet
    local X, Y = {}, {}
    for i = 1, 2 do X[i] = person({ kindness = 85, trust = 80 }, i == 1, 48000, 40000); Y[i] = person({ kindness = 85, trust = 80 }, i == 1, 48100, 40000) end
    household(X[1], X[2]); household(Y[1], Y[2])
    G.sync()
    local gx, gy2 = X[1].grp, Y[1].grp
    for _ = 1, 30 do C.put(gy2, entry("Base.Apple"), true) end
    H.expect(G.knowsHome(gx, gy2) == nil, "(strangers)")
    HN.FarFolk.well(X[2], Y[2])
    local mx = G.get(gx).mem[gy2]
    H.expect(G.knowsHome(gx, gy2) ~= nil and mx ~= nil and mx.has ~= nil and mx.has.food == true and G.get(gy2).mem[gx].wants == "food", "two of them meet and get on: each group knows where the other lives, what it has and what it is short of")

    nothingFailed({ "group", "commons", "envoy" })
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- G5. Trade between groups (HN_Barter)
---------------------------------------------------------------------------
local function stock(gid, t, n) for _ = 1, n do HN.Commons.put(gid, entry(t), true) end hours(1 / 30) end

local function groupsG5()
    local price
    local function fresh(xa, pb)
        session({ Group = true, Commons = true, Envoy = true, Barter = true })
        HN.Commons.SHORT.water = function() return 0 end -- (water and weapons are not what these checks are about)
        HN.Commons.SHORT.arms = function() return 0 end
        return twoGroups(xa, xa + 100, 3, nil, pb)
    end
    local A, B, ga, gb = fresh(50000)
    local G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    H.expect(Bt ~= nil and Bt.wares(ga, G.now()) == nil, "people with nothing have nothing to sell")
    -- A has apples and no bandages; B has bandages and nothing to eat
    stock(ga, "Base.Apple", 60); stock(gb, "Base.Bandage", 12)
    local have, want = Bt.wares(ga, G.now())
    H.expect(have == "food" and want == "care", "plenty of food and nothing for wounds: food to sell, bandages wanted")
    local apple, bandage = entry("Base.Apple"), entry("Base.Bandage")
    H.expect(Bt.worth(gb, apple, "food", G.now()) > Bt.worth(ga, apple, "food", G.now()) * 2 and Bt.worth(ga, bandage, "care", G.now()) > Bt.worth(gb, bandage, "care", G.now()) * 2, "an apple is worth more to the hungry, a bandage more to those with none")
    H.expect(G.standing(ga, gb).word == "nothing" and near(Bt.edge(ga, gb, G.now()), HN.Trade.EDGE), "strangers want a bit more than even")
    H.expect(Bt.partner(ga, have, want, G.now()) == gb, "they know one house to take it to")
    H.expect(E.think(ga, G.get(ga), G.now()) == nil and Bt.think(ga, G.get(ga), G.now()) == "trade", "nothing else to see to: they set out to trade")
    local t = E.busy(ga)
    local carried = 0
    for _, id in ipairs(t.who) do carried = carried + Ca.count(S.get(id), "Base.Apple") end
    H.expect(t.k == "trade" and #E.cargo(t) == Bt.MOST and carried == Bt.MOST and #C.of(ga) == 60 - Bt.MOST, "the goods are in the carriers' packs, out of the stores")
    errands(1)
    local bandages = 0
    for _, id in ipairs(t.who) do bandages = bandages + Ca.count(S.get(id), "Base.Bandage") end
    H.expect(Bt.last.res == "swap" and Bt.last.give >= 1 and bandages == Bt.last.get and bandages >= 2 and C.count(gb, "Base.Bandage") == 12 - bandages and C.count(gb, "Base.Apple") == Bt.last.give, "at the door: apples into their stores, bandages into the callers' packs (" .. tostring(Bt.last.give) .. " for " .. tostring(Bt.last.get) .. ")")
    H.expect(Bt.last.get <= 6, "however good the offer, never more than half of what they have of it")
    local total = 0
    for _, id in ipairs(t.who) do total = total + Ca.count(S.get(id), "Base.Apple") end
    H.expect(total + C.count(gb, "Base.Apple") + #C.of(ga) == 60 and bandages + C.count(gb, "Base.Bandage") == 12, "nothing is made and nothing is lost")
    local ma, mb = G.get(ga).mem[gb], G.get(gb).mem[ga]
    H.expect(ma.deals == 1 and mb.deals == 1 and ma.got.care ~= nil and mb.got.food ~= nil, "both remember the swap, and what they had by it")
    price = Bt.last.give / Bt.last.get
    errands(1)
    hours(1); G.passOn(ga, G.now()); G.passOn(gb, G.now()); hours(1)
    H.expect(G.memory(ga, gb) > 0.5 and G.memory(gb, ga) > 0.5, "a fair swap counts a little for both")
    C.use(gb, "Base.Apple", 100)
    hours(1 / 30)
    H.expect(G.standing(gb, ga).need > 0.2, "the hungry house needs the people who bring it food")
    H.expect(Bt.think(ga, G.get(ga), G.now()) == nil, "not again the next day")

    -- not worth it to people who have plenty themselves; and none to spare
    A, B, ga, gb = fresh(51000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    stock(ga, "Base.Apple", 60); stock(gb, "Base.Bandage", 12); stock(gb, "Base.Apple", 120)
    H.expect(Bt.think(ga, G.get(ga), G.now()) == "trade", "(they set out)")
    errands(1)
    H.expect(Bt.last.res == "swap" and Bt.last.give / Bt.last.get >= 2.5 and price < 1.6, "a house full of food wants a good many more apples for a bandage than a hungry one did (" .. Bt.last.give .. " for " .. Bt.last.get .. ")")
    -- ... and with nothing they want at all, there is no swap
    A, B, ga, gb = fresh(51500)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    stock(ga, "Base.Apple", 60); stock(gb, "Base.Bandage", 2); stock(gb, "Base.Apple", 400)
    HN.Commons.ROOM = 1000
    stock(gb, "Base.Apple", 400)
    local c9 = { entry("Base.Apple") }
    H.expect(select(4, Bt.offer(ga, gb, c9, "food", "care", G.now())) == "worth", "one apple, to people with a cellar full: not worth a bandage to them")
    errands(1)
    A, B, ga, gb = fresh(52000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    stock(ga, "Base.Apple", 60)
    H.expect(Bt.think(ga, G.get(ga), G.now()) == "trade", "(they set out)")
    errands(1)
    H.expect(Bt.last.res == "none" and G.get(ga).mem[gb].has.care == false, "the others have none of it themselves: no swap, and now that is known")
    hours(Bt.AGAIN / 60 + 1)
    H.expect(Bt.partner(ga, "food", "care", G.now()) == nil, "so nobody carries goods there again that week")
    errands(1)

    -- the callers have to think it worth it too
    A, B, ga, gb = fresh(52500)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    stock(ga, "Base.Bandage", 12); stock(gb, "Base.Bandage", 12)
    local c8 = { entry("Base.Apple"), entry("Base.Apple") }
    H.expect(select(4, Bt.offer(ga, gb, c8, "food", "care", G.now())) == "dear", "their last apples for bandages they have plenty of: the callers would not, whatever the hosts put down")

    -- friends give a better price; a feared side gets one too, and it is held against it
    A, B, ga, gb = fresh(53000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    local e0 = Bt.edge(gb, ga, G.now())
    regard(ga, gb, 50)
    local e1 = Bt.edge(gb, ga, G.now())
    H.expect(e1 < e0 - 0.1, "friends ask less of each other")
    A, B, ga, gb = fresh(54000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    for _, b in ipairs(B) do for _, a in ipairs(A) do Gr.scare(b, a.id, 40) end end
    G.passOn(gb, G.now()); hours(1)
    local e2, forced = Bt.edge(gb, ga, G.now())
    H.expect(forced == true and e2 < 0, "people who are afraid of the callers settle for less than even")
    stock(ga, "Base.Apple", 60); stock(gb, "Base.Bandage", 12); stock(gb, "Base.Apple", 20)
    local who = { A[2], A[3] }
    local cargo = {}
    for i = 1, 2 do cargo[i] = entry("Base.Apple") Ca.put(A[2], cargo[i]) end
    local give, get, leaned = Bt.offer(ga, gb, cargo, "food", "care", G.now())
    H.expect(give ~= nil and leaned == true, "a swap they would not have made with anybody else")
    Bt.done(ga, gb, "food", "care", give, get, leaned, who, B, G.now())
    G.passOn(gb, G.now()); hours(1)
    local leanedNoted = false
    for _, r in ipairs(G.reasons(gb, ga)) do if r.r.k == "leaned" then leanedNoted = true end end
    H.expect(leanedNoted and G.get(gb).mem[ga].std == nil, "and it is held against the ones who leaned on them")

    -- shut out, and let in again
    A, B, ga, gb = fresh(55000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    stock(ga, "Base.Apple", 60); stock(gb, "Base.Bandage", 12)
    H.expect(Bt.shut(gb, ga) == false, "(dealing)")
    Gr.add(B[1], A[1].id, 20, nil, { k = "struck", what = "robbed on the road" })
    H.expect(Bt.shut(gb, ga) == true and Bt.shut(ga, gb) == false, "robbed by one of them: no more dealings with that side")
    H.expect(Bt.partner(ga, "food", "care", G.now()) == nil, "nobody carries goods to people who have shut them out")
    local c2 = { entry("Base.Apple"), entry("Base.Apple") }
    H.expect(select(4, Bt.offer(ga, gb, c2, "food", "care", G.now())) == "shut", "and at the door they are turned away")
    hours(24)
    G.note(gb, ga, { k = "gift", v = 5, what = "brought them food unasked" })
    H.expect(Bt.shut(gb, ga) == false, "made good: they deal again")
    Gr.add(B[1], A[1].id, 20, nil, { k = "struck", what = "robbed again" })
    hours(Bt.SHUT_MIN / 60 + 1)
    H.expect(Bt.shut(gb, ga) == false, "or it wears off in about three weeks")

    -- people who come regularly are expected
    A, B, ga, gb = fresh(56000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    for i = 1, Bt.STANDING do
        H.expect((G.get(gb).mem or {})[ga] == nil or G.get(gb).mem[ga].std == nil, "(not yet regulars, swap " .. i .. ")")
        Bt.done(ga, gb, "food", "care", { entry("Base.Apple") }, { entry("Base.Bandage") }, false, { A[2] }, B, G.now())
        hours(30)
    end
    local m2 = G.get(gb).mem[ga]
    H.expect(m2.std == true and m2.expect ~= nil and m2.deals == Bt.STANDING, "three good swaps: they expect them again")
    local l0 = G.memory(gb, ga)
    hours(Bt.EXPECT / 60 + 1)
    Bt.think(gb, G.get(gb), G.now())
    hours(1)
    H.expect(m2.missed == 1 and m2.std == true and G.memory(gb, ga) < l0, "they do not come: it cools")
    for _ = 1, Bt.MISSES - 1 do
        hours(Bt.EXPECT / 60 + 1)
        Bt.think(gb, G.get(gb), G.now())
    end
    H.expect(m2.std == nil and m2.expect == nil, "three times: they are not expected any more")

    -- taken off the carriers on the way: less to swap
    A, B, ga, gb = fresh(57000)
    G, C, E, Bt, S, Ca, Gr, Gv = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Grudge, HN.Give
    stock(ga, "Base.Apple", 60); stock(gb, "Base.Bandage", 12)
    Bt.think(ga, G.get(ga), G.now())
    t = E.busy(ga)
    local cg = E.cargo(t)
    for i = 1, Bt.MOST - 2 do
        for _, id in ipairs(t.who) do if Ca.drop(S.get(id), cg[i]) then break end end
    end
    errands(1)
    H.expect(Bt.last.res == "swap" and Bt.last.give <= 2 and C.count(gb, "Base.Apple") == Bt.last.give, "what was taken off them on the way cannot be swapped")
    errands(1)

    -- a thing has a least worth of its own, when one is set
    local w0 = Bt.worth(ga, apple, "food", G.now())
    HN.Trade.base["Base.Apple"] = 5
    H.expect(Bt.worth(ga, apple, "food", G.now()) == 5 and w0 < 1, "an item's own weight is the least it is worth to anybody")
    HN.Trade.base["Base.Apple"] = nil

    -- you: a member wants what their group asked for; your people trade only when sent
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    local plank = entry("Base.Plank")
    local st = { ppl = {} }
    H.expect(Gv.worth(A[1], st, plank, nil) == 0, "(a plank is nothing to them)")
    C.ask(ga, "wall", "Base.Plank", 4, "a wall")
    local wv = Gv.worth(A[1], st, plank, nil)
    H.expect(wv > 0.5, "their group has asked for planks: now a plank is worth something to each of them")
    local mine = person(nil, false, 57400, 40000)
    local hh = HN.House.found({ b = "yours", x = 57400, y = 40000, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    HN.House.moveIn(mine, hh, "love", "player")
    local m3 = person(nil, false, 57400, 40000)
    HN.House.moveIn(m3, hh, "love", "player")
    G.sync()
    local gy = mine.grp
    for _, r in ipairs({ mine, m3 }) do for _, a in ipairs(A) do HN.Meet.face(r, a.id, HN.Places.now()).h = A[1].home.b end end
    stock(gy, "Base.Bandage", 12)
    H.expect(Bt.wares(gy, G.now()) ~= nil and Bt.think(gy, G.get(gy), G.now()) == nil and E.busy(gy) == nil, "your people have goods and wants: still nobody sets out unless you say so")
    local ty = Bt.send(gy, ga, { mine }, "care", "food", G.now())
    H.expect(ty ~= nil and ty.k == "trade" and #E.cargo(ty) >= 1 and Ca.count(mine, "Base.Bandage") == #E.cargo(ty), "you send one of yours with bandages")

    nothingFailed({ "group", "commons", "envoy", "barter" })
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- G6. Warfare: choices, and what comes of them far away (HN_War)
---------------------------------------------------------------------------
local function groupsG6()
    local G, C, E, W, S, Ca, Gr, N, Hl
    local realRand = ZombRand
    local function fresh(xa, na, nb, pa, pb)
        session({ Group = true, Commons = true, Envoy = true, Barter = true, War = true })
        G, C, E, W, S, Ca, Gr, N, Hl = HN.Group, HN.Commons, HN.Envoy, HN.War, HN.Store, HN.Carry, HN.Grudge, HN.Needs, HN.Health
        C.SHORT.water = function() return 0 end -- (water is not what these checks are about)
        ZombRand = function(n) return math.floor((n or 1) / 2) end -- (middling luck)
        return twoGroups(xa, xa + 100, na, pa, pb, nb)
    end
    local function arm(list, t) for _, r in ipairs(list) do give(r, t or "Base.Axe", 1) end end
    local function day() hours(24) end

    -- a fight far away: real people, real wounds
    local A, B, ga, gb = fresh(60000, 3, 3)
    arm(A)
    local res = W.fight(A, B, true, A[1].id, B[1].id, G.now())
    local wounded = 0
    for _, r in ipairs(B) do if r.hp ~= nil then wounded = wounded + 1 end end
    H.expect(res.won == "att" and res.hurtD >= 1 and wounded >= 1 and res.rounds <= W.ROUNDS, "three with axes against three with bare hands: those at home break, and the wounds are real ones")
    local held = false
    for _, r in ipairs(B) do for _, a in ipairs(A) do if Gr.level(r, a.id) > 5 then held = true end end end
    H.expect(held and #G.reasons(gb, ga) >= 1, "whoever was wounded holds it against the one who did it, and so does their group")
    H.expect(#res.outD >= 1 and #res.outD / #B >= W.BREAK, "a side breaks when a third of it is out of the fight")
    A, B, ga, gb = fresh(60500, 2, 4)
    arm(B)
    res = W.fight(A, B, true, A[1].id, B[1].id, G.now())
    H.expect(res.won == "def" and res.hurtA >= 1, "two with bare hands against four with axes at home: beaten off")
    -- it is over when a third are out, not when everybody is
    A, B, ga, gb = fresh(60600, 4, 6)
    arm(A)
    res = W.fight(A, B, false, "nobody", "nobody", G.now())
    H.expect(res.won == "att" and #res.outD == 2 and res.rounds < W.ROUNDS, "four with axes against six: it is over when two of the six are out of it (a third), not when all are (" .. #res.outD .. ")")
    -- fighting for their own house counts
    A, B, ga, gb = fresh(60650, 3, 3)
    arm(A, "Base.KitchenKnife"); arm(B, "Base.KitchenKnife")
    H.expect(W.fight(A, B, true, "nobody", "nobody", G.now()).won == "def", "three against three, knives all round: those who fight for their own house hold it")
    A, B, ga, gb = fresh(60680, 3, 3)
    arm(A, "Base.KitchenKnife"); arm(B, "Base.KitchenKnife")
    H.expect(W.fight(A, B, false, "nobody", "nobody", G.now()).won == "att", "the same people met in the open: those who came have the better of it")
    -- luck: the weaker side can win, now and then
    fresh(60700, 2, 2)
    local seed, wins, trials = 12345, 0, 60
    ZombRand = function(n) seed = HN.mod(seed * 1103515245 + 12345, 2147483648); return math.floor(seed / 2147483648 * n) end
    for i = 1, trials do
        local X, Y = {}, {}
        for j = 1, 3 do X[j] = person(nil, false, 60700, 41000 + i); Y[j] = person(nil, false, 60700, 41000 + i); give(Y[j], "Base.KitchenKnife", 1) end
        if W.fight(X, Y, false, X[1].id, Y[1].id, G.now()).won == "att" then wins = wins + 1 end
    end
    ZombRand = function(n) return math.floor((n or 1) / 2) end
    H.expect(wins >= 1 and wins <= trials * 0.45, "bare hands against knives, sixty times over: the weaker side wins now and then, not mostly (" .. wins .. " of " .. trials .. ")")
    -- caught asleep
    A, B, ga, gb = fresh(60900, 3, 3)
    for _, r in ipairs(B) do N.sleep(r, N.BED.averageBed, N.now()) end
    res = W.fight(A, B, true, A[1].id, B[1].id, G.now())
    H.expect(res.won == "att", "people caught asleep are half as much use")

    -- who gives way at the door
    A, B, ga, gb = fresh(61000, 4, 1)
    arm(A)
    H.expect(W.folds(B[1].id, ga, { A[1], A[2] }, { B[1] }, G.now()) == true, "two with axes at the door of somebody alone: they give way")
    A, B, ga, gb = fresh(61200, 4, 4)
    arm(B)
    H.expect(W.folds(gb, ga, { A[1], A[2] }, B, G.now()) == false, "two with bare hands at the door of four with axes: they do not")

    -- a grudge: warning, demand, raid, in that order
    A, B, ga, gb = fresh(62000, 8, 3, { nerve = 70, temper = 70 }, { nerve = 80, pride = 80, honesty = 20 })
    arm(A); arm(B, "Base.KitchenKnife")
    stock(gb, "Base.Apple", 30)
    H.expect(W.think(ga, G.get(ga), G.now()) == nil, "no quarrel: nothing")
    for i = 1, 3 do Gr.add(A[i], B[1].id, 40, nil, { k = "struck", what = "beat them and took their things" }) end
    G.passOn(ga, G.now()); hours(1)
    local mv, why = W.motive(ga, gb, G.now())
    H.expect(G.standing(ga, gb).word == "enemies" and why == "grudge" and mv > W.RAID, "(enemies, and reason enough)")
    H.expect(W.think(ga, G.get(ga), G.now()) == nil and E.busy(ga) == nil, "people with a complaint say so before anything else: no demand without a warning")
    H.expect(E.think(ga, G.get(ga), G.now()) == "warn", "the warning")
    errands(2)
    day()
    E.makeTruce(ga, gb, G.now())
    H.expect(W.motive(ga, gb, G.now()) > W.MOTIVE and W.think(ga, G.get(ga), G.now()) == nil, "(while a truce holds, reason enough is not enough)")
    for _, pp in ipairs(E.pacts(nil, nil, "truce")) do E.drop(pp) end
    H.expect(W.think(ga, G.get(ga), G.now()) == "demand", "warned, and nothing made good: they go with a demand")
    local t = E.busy(ga)
    H.expect(t.k == "demand" and #t.who >= 2 and #t.who <= 4, "a demand is a show of strength: two or more, never more than half of them (" .. #t.who .. ")")
    H.expect(W.think(ga, G.get(ga), G.now()) == nil, "(one thing at a time)")
    errands(1)
    H.expect(E.last.res == "refused" and W.of(ga, gb).step == "raid" and C.count(gb, "Base.Apple") == 30, "proud people with knives at home send them away with nothing")
    errands(1)
    H.expect(W.think(ga, G.get(ga), G.now()) == nil, "not two steps in one day")
    day()
    H.expect(W.think(ga, G.get(ga), G.now()) == "raid", "refused: now they come")
    t = E.busy(ga)
    H.expect(t.k == "raid" and #t.who == 4, "four of eight go: never more than four, never more than half")
    local stay = 0
    for _, a in ipairs(A) do if a.pp == nil then stay = stay + 1 end end
    H.expect(stay == 4, "(the others stay home)")
    errands(1)
    H.expect(W.last.what == "won" and W.last.more.loot >= 1 and C.count(gb, "Base.Apple") == 30 - W.last.more.loot, "axes against knives: they carry off what they can (" .. tostring(W.last.more.loot) .. " things)")
    local carried = 0
    for _, id in ipairs(t.who) do carried = carried + Ca.count(S.get(id), "Base.Apple") end
    H.expect(carried == W.last.more.loot and W.of(ga, gb).step == nil, "real things in real packs; and the quarrel is settled as far as they are concerned")
    H.expect(W.cost(ga, gb) >= W.COST.raid and W.cost(gb, ga) >= W.COST.lost, "it has cost both sides")
    G.passOn(gb, G.now()); hours(1)
    local raided = false
    for _, r in ipairs(G.reasons(gb, ga)) do if r.r.k == "raid" then raided = true end end
    H.expect(raided and G.standing(gb, ga).like < -10 and W.of(gb, ga).hit ~= nil, "the people who were raided remember it")
    errands(1)
    H.expect(E.busy(ga) == nil, "(home)")
    G.passOn(ga, G.now()); hours(1)
    local settled = false
    for _, r in ipairs(G.reasons(ga, gb)) do if r.r.k == "settled" and r.v > 5 then settled = true end end
    H.expect(settled, "having taken it, they are less angry than they were")
    day()
    H.expect(W.motive(ga, gb, G.now()) > W.MOTIVE and W.think(ga, G.get(ga), G.now()) == nil, "still enemies, but nobody goes again the day after a raid")
    hours(W.REST / 60)
    H.expect(W.think(ga, G.get(ga), G.now()) ~= nil, "(some days on, they might)")
    errands(3)

    -- need: no warning, straight to the door; weak people give way
    A, B, ga, gb = fresh(63000, 4, 2, { kindness = 20, honesty = 20, nerve = 70 })
    arm(A)
    stock(gb, "Base.Apple", 30)
    G.slot(ga, gb).has = { food = true }
    mv, why = W.motive(ga, gb, G.now())
    H.expect(why == "need" and mv > W.MOTIVE, "starving, hard people who know who has food: reason enough")
    H.expect(W.think(ga, G.get(ga), G.now()) == "demand", "they have no complaint to make: straight to the door")
    errands(1)
    local got = 0
    for _, a in ipairs(A) do got = got + Ca.count(a, "Base.Apple") end
    H.expect(E.last.res == "gave" and got == 15 and C.count(gb, "Base.Apple") == 15 and W.of(ga, gb).step == nil, "two at home against armed callers give way: half of what they have changes hands")
    G.passOn(gb, G.now()); hours(1)
    local _, fear = G.memory(gb, ga)
    H.expect(G.memory(gb, ga) <= -W.ROBBED + 1 and fear > 5, "and they hold it against them, and fear them")
    errands(1)
    -- kind people do not do that
    A, B, ga, gb = fresh(63500, 4, 2, { kindness = 70, honesty = 70 })
    G.slot(ga, gb).has = { food = true }
    H.expect(select(2, W.motive(ga, gb, G.now())) == nil and W.think(ga, G.get(ga), G.now()) == nil, "kind people, just as hungry, do not")
    -- nor do people rob whoever keeps them supplied
    A, B, ga, gb = fresh(63700, 4, 2, { kindness = 20, honesty = 20, nerve = 70 })
    G.slot(ga, gb).has = { food = true }
    local m0 = W.motive(ga, gb, G.now())
    HN.Barter.got(ga, gb, "food", 6, G.now())
    H.expect(W.motive(ga, gb, G.now()) < m0 - 10, "what they get from a side counts against going for it")

    -- nobody willing; and what it has cost
    A, B, ga, gb = fresh(64000, 6, 3, { nerve = 10 })
    for i = 1, 6 do Gr.add(A[i], B[1].id, 40, nil, { k = "struck", what = "beat them" }) for _, b in ipairs(B) do Gr.scare(A[i], b.id, 60) end end
    G.passOn(ga, G.now()); hours(1)
    G.slot(ga, gb).warned = G.now() - 60
    W.of(ga, gb, true).step = "raid"
    H.expect(W.pick(ga, gb, G.now(), 0, 0) == nil, "timid people who are afraid of the others: nobody would go")
    local c0 = W.cost(ga, gb)
    G.get(ga).mem[gb].war.at = nil
    local did6 = W.think(ga, G.get(ga), G.now())
    H.expect(did6 == nil and E.busy(ga) == nil and (W.cost(ga, gb) > c0 or W.last == nil or W.last.what ~= "won"), "so nobody goes")
    A, B, ga, gb = fresh(64300, 6, 3, { nerve = 70, temper = 70 })
    arm(A)
    for i = 1, 3 do Gr.add(A[i], B[1].id, 40, nil, { k = "struck", what = "beat them" }) end
    G.passOn(ga, G.now()); hours(1)
    local m1 = W.motive(ga, gb, G.now())
    local w1 = W.wouldGo(A[1], gb, G.now(), 0)
    W.addCost(ga, gb, 30, G.now())
    H.expect(W.motive(ga, gb, G.now()) < m1 - 25 and W.wouldGo(A[1], gb, G.now(), 0) < w1 - 10, "what a quarrel has cost counts against the next round: for the group, and for each one asked to go")
    hours(W.COST_HALF / 60)
    H.expect(near(W.cost(ga, gb), 15, 0.5), "and it fades: half in ten days")

    -- nobody home: taken, and nobody knows by whom
    A, B, ga, gb = fresh(65000, 6, 3, { nerve = 70 })
    arm(A)
    stock(gb, "Base.Apple", 30)
    for _, b in ipairs(B) do b.x = b.x + 40 end
    local t2 = E.start(ga, "raid", gb, { A[2], A[3] }, { kind = "food" }, G.now())
    errands(1)
    H.expect(W.last.what == "empty" and W.last.more >= 1 and C.count(gb, "Base.Apple") == 30 - W.last.more and (G.get(gb).mem or {})[ga] == nil, "nobody home: they take what they find, and the others never know who it was")
    errands(1)

    -- raided: ask for peace, or go
    A, B, ga, gb = fresh(66000, 6, 3, { nerve = 70 }, { nerve = 30 })
    arm(A)
    stock(gb, "Base.Apple", 60)
    hours(1)
    local t3 = E.start(ga, "raid", gb, { A[2], A[3], A[4] }, { kind = "food" }, G.now())
    errands(2)
    G.passOn(gb, G.now()); hours(1)
    H.expect(W.of(gb, ga) ~= nil and W.of(gb, ga).hit ~= nil and W.cost(gb, ga) > 5, "(they were raided, and it cost them)")
    for _, b in ipairs(B) do Hl.setPartHealth(b, 1, 100) b.hp = nil end -- (on their feet again)
    W.FLEE = 100 -- (leaving has its own check below)
    local did3 = W.think(gb, G.get(gb), G.now())
    H.expect(did3 == "truce" and E.busy(gb) ~= nil and E.busy(gb).k == "truce", "worn down and frightened: one of them goes to ask for peace (" .. tostring(did3) .. ")")
    local t4 = E.busy(gb)
    H.expect(#E.cargo(t4) >= 1, "with something in hand")
    errands(1)
    H.expect(E.last.res == "truce" and E.truce(ga, gb) ~= nil and W.of(gb, ga).step == nil, "the others have what they wanted and it cost them too: a truce")
    errands(1)
    day()
    H.expect(W.think(ga, G.get(ga), G.now()) == nil and W.think(gb, G.get(gb), G.now()) == nil, "under a truce nobody sets out")
    -- a blow under the truce: no more words are owed
    Gr.add(B[1], A[1].id, 12, nil, { k = "struck", what = "a blow" })
    G.passOn(gb, G.now())
    H.expect(E.truce(ga, gb) == nil and W.of(gb, ga).step == "raid", "a truce broken: the next thing is not a warning")

    -- far too strong for them: they pack up and move
    A, B, ga, gb = fresh(67000, 6, 2, { nerve = 70 }, { nerve = 20 })
    arm(A)
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    C.ROOM = 200
    stock(gb, "Base.Apple", 20); stock(gb, "Base.Plank", 30)
    local hhB, oldB = B[1].hh, B[1].home.b
    G.note(gb, ga, { k = "raid", v = -15, f = 20, what = "raided their house" })
    G.slot(gb, ga).war = { cost = 8, costAt = G.now(), n = 0, hit = G.now() }
    hours(1)
    W.SUE = 1000 -- (peace has its own check above)
    H.expect(W.think(gb, G.get(gb), G.now()) == nil and B[1].home.b == oldB, "nowhere to go that the map knows of: they stay")
    local asked = nil
    HN.Paper.house = function(r, k) asked = { x = r.x, y = r.y } return { b = "refuge", x = r.x, y = r.y, z = 0, n = 3, wet = true } end
    G.slot(gb, ga).war.fledAt = nil
    HN.Paper.bodies[B[2].id] = {}
    H.expect(W.flee(gb, ga, G.now()) == false and B[1].home.b == oldB, "not while one of them is where you could see it")
    HN.Paper.bodies[B[2].id] = nil
    B[2].party = { w = B[1].id, at = 1, why = "need" }; B[1].party = { w = B[2].id, at = 1, why = "need" } -- (as badly tangled as it could be)
    HN.Party.touch()
    H.expect(W.think(gb, G.get(gb), G.now()) == "flee", "two against six who have been at their house: they go")
    H.expect(asked ~= nil and asked.x > 67100 + 150, "(a house is looked for well away from those people, on the far side)")
    H.expect(B[1].home ~= nil and B[1].home.b == "refuge" and B[2].home ~= nil and B[2].home.b == "refuge" and B[1].x == B[2].x and B[1].x > 67100 + 150 and B[1].home.far == true, "all of them, to a real house the map knows, away from those people")
    H.expect(B[1].party == nil and B[2].party == nil and B[1].hh ~= nil and B[1].hh == B[2].hh and B[1].hh ~= hhB, "they live there together: nobody is left walking behind anybody")
    local left = S.houses("grpLeft")[oldB]
    H.expect(Ca.count(B[1], "Base.Apple") + Ca.count(B[2], "Base.Apple") >= 10 and #(C.of(gb) or {}) == 0 and left ~= nil and #left.l >= 20, "with what they could carry; the rest stays in the old house (" .. tostring(left ~= nil and #left.l) .. " things)")
    G.sync()
    H.expect(B[1].grp == gb and B[2].grp == gb and G.get(gb).hh == B[1].hh and G.get(gb).b == "refuge" and S.houses("hh")[hhB] == nil, "still the same group, in its new house")
    local planksLeft = #left.l
    C.hour(G.now())
    H.expect(#(C.of(gb) or {}) == 0 and #S.houses("grpLeft")[oldB].l == planksLeft, "(what stayed behind is not theirs in the new house)")

    -- friends stand with them
    A, B, ga, gb = fresh(68000, 6, 3, { nerve = 70, temper = 70 })
    arm(A)
    local F = {}
    for i = 1, 3 do F[i] = person({ nerve = 70, loyalty = 80 }, i == 1, 68050, 40000) end
    household(F[1], F[2], F[3])
    G.sync()
    local gf = F[1].grp
    for _, f in ipairs(F) do
        for _, a in ipairs(A) do HN.Meet.face(f, a.id, HN.Places.now()).h = A[1].home.b; HN.Meet.face(a, f.id, HN.Places.now()).h = F[1].home.b end
        for _, b in ipairs(B) do HN.Meet.face(f, b.id, HN.Places.now()) end
    end
    regard(ga, gf, 60)
    for i = 1, 3 do Gr.add(A[i], B[1].id, 40, nil, { k = "struck", what = "beat them" }) end
    G.passOn(ga, G.now()); hours(1)
    local friends, ally = W.allies(ga, gb, G.now())
    H.expect(friends ~= nil and ally == gf and #friends >= 1 and #friends <= 2, "good friends will send one or two along")
    G.slot(ga, gb).warned = G.now() - 60
    W.of(ga, gb, true).step = "raid"
    H.expect(W.think(ga, G.get(ga), G.now()) == "raid", "(a raid)")
    t = E.busy(ga)
    H.expect(#t.who == 3 + #friends and t.d.ally == gf and F[1].pp ~= nil or F[2].pp ~= nil or F[3].pp ~= nil, "they are on the same errand: real people, away from their own house")
    errands(1)
    local stood = false
    for _, r in ipairs(G.reasons(ga, gf)) do if r.r.k == "stood" then stood = true end end
    G.passOn(gb, G.now()); hours(1)
    H.expect(stood and G.memory(gb, gf) < -3, "it is remembered, by both sides")
    errands(2)
    local homeAgain = true
    for _, f in ipairs(F) do if f.x ~= 68050 or f.pp ~= nil then homeAgain = false end end
    for _, a in ipairs(A) do if a.x ~= 68000 or a.pp ~= nil then homeAgain = false end end
    H.expect(E.busy(ga) == nil and homeAgain, "afterwards each goes to their own house: the friends are not left at the raiders' door")
    -- people who are no friends do not
    A, B, ga, gb = fresh(68500, 6, 3)
    H.expect(W.allies(ga, gb, G.now()) == nil, "nobody comes along for people they hardly know")

    -- you: nothing comes at you far away, and your people start nothing
    A, B, ga, gb = fresh(69000, 6, 3, { nerve = 70, temper = 70 })
    arm(A)
    local mine = person(nil, false, 69400, 40000)
    local hh = HN.House.found({ b = "yours", x = 69400, y = 40000, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    HN.House.moveIn(mine, hh, "love", "player")
    local m2 = person(nil, false, 69400, 40000)
    HN.House.moveIn(m2, hh, "love", "player")
    G.sync()
    local gy = mine.grp
    for _, a in ipairs(A) do HN.Meet.face(a, "player", HN.Places.now()).h = "yours"; HN.Meet.face(a, mine.id, HN.Places.now()).h = "yours" end
    for i = 1, 3 do Gr.add(A[i], "player", 40, nil, { k = "struck", what = "shot at them" }) end
    G.passOn(ga, G.now()); hours(1)
    H.expect(W.think(ga, G.get(ga), G.now()) == nil and E.think(ga, G.get(ga), G.now()) == "warn" and E.busy(ga) == nil and E.intents("player")[1].k == "warn", "people with a grudge against you: first a warning, and that is something they have in mind for you; nobody is sent")
    H.expect(G.get(ga).mem[gy].warned == nil, "you are not warned until one of them has said it to you")
    day()
    H.expect(W.think(ga, G.get(ga), G.now()) == nil and E.think(ga, G.get(ga), G.now()) ~= "warn" and E.intents("player")[1].k == "warn", "meanwhile nothing more happens in their heads: no demand, and not the same thought every day")
    local said = E.told(ga)
    H.expect(said ~= nil and said.k == "warn" and G.get(ga).mem[gy].warned ~= nil and #E.intents("player") == 0, "one of them tells you: now you are warned")
    day()
    H.expect(W.think(ga, G.get(ga), G.now()) == "demand" and E.busy(ga) == nil and E.intents("player")[1].k == "demand" and (W.of(ga, gy) == nil or W.of(ga, gy).step == nil), "nothing made good: a demand, again as what they have in mind; no step is taken behind your back")
    G.get(ga).mem[gy].asked = nil
    hours(1)
    C.SHORT.food = function() return 1 end
    H.expect(E.intend(ga, "ask", gy, { kind = "food" }, G.now()) == false and E.intents("player")[1].k == "demand", "(a demand is not put aside for a question)")
    day(); day(); day(); day()
    local told = nil
    local goes = false -- (whoever plays it near you says whether anybody really sets out)
    W.onRaid = function(gid, side, ids) told = { gid = gid, side = side, n = #ids } return goes end
    W.think(ga, G.get(ga), G.now())
    H.expect(told == nil and (W.of(ga, gy) == nil or W.of(ga, gy).step == nil), "days go by and nobody has said it to you: still nothing comes of it")
    said = E.told(ga)
    H.expect(said ~= nil and said.k == "demand" and W.of(ga, gy).asked ~= nil, "one of them makes the demand to your face")
    E.refused(ga, gy)
    day()
    H.expect(W.think(ga, G.get(ga), G.now()) == nil and told ~= nil and W.of(ga, gy).raidAt == nil and W.cost(ga, gy) < W.COST.raid * 0.5, "you said no, and nobody can get to you: nothing is booked, and it has cost them nothing")
    told, goes = nil, true
    day()
    H.expect(W.think(ga, G.get(ga), G.now()) == "raid" and E.busy(ga) == nil and told ~= nil and told.gid == ga and told.side == gy and told.n >= 1, "you said no: now they would come. Whoever plays that near you is told who; nothing happens on paper")
    told = nil
    day()
    W.think(ga, G.get(ga), G.now())
    H.expect(told == nil and W.cost(ga, gy) >= W.COST.raid * 0.9, "and not again the next day: it rests, and it has cost them")
    W.onRaid = nil
    -- they would ask you for peace to your face, too
    G.slot(ga, gy).war.hit = G.now()
    W.addCost(ga, gy, 20, G.now())
    H.expect(W.sue(ga, G.get(ga), gy, G.now()) == "truce" and E.busy(ga) == nil and E.intents("player")[1].k == "truce", "worn down by a quarrel with you: peace is something they mean to ask of you, not something your people answer for you")
    H.expect(select(2, E.start(ga, "truce", gy, { A[1] }, {}, G.now())) == "you" and select(2, E.start(ga, "raid", mine.id, { A[1] }, {}, G.now())) == "you", "nothing can be sent to you or yours far away, whatever asks for it")
    for _, r in ipairs({ mine, m2 }) do for _, a in ipairs(A) do HN.Meet.face(r, a.id, HN.Places.now()).h = A[1].home.b; Gr.add(r, a.id, 40, nil, { k = "struck", what = "beat them" }) end end
    hours(1)
    G.slot(gy, ga).warned = G.now() - 60
    H.expect(G.standing(gy, ga).word == "enemies" and W.think(gy, G.get(gy), G.now()) == nil and E.busy(gy) == nil, "your people may hate them: they still start nothing by themselves")
    local ty, whyY = W.send(gy, "demand", ga, { mine }, nil, G.now())
    H.expect(ty ~= nil and ty.k == "demand", "you send one with a demand (" .. tostring(whyY) .. ")")

    ZombRand = realRand
    nothingFailed({ "group", "commons", "envoy", "barter", "war" })
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- A made-up month: six households and a few loners live far away, hour by hour, with everything
-- switched on. Nothing may fail, nothing may be in two places, nobody may be left "out" for ever.
---------------------------------------------------------------------------
local function groupsMonth()
    session()
    local G, C, E, Bt, W, S, Ca, N, Gr = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.War, HN.Store, HN.Carry, HN.Needs, HN.Grudge
    HN.FarFolk.ON, HN.Home.ON, HN.Stock.ON, HN.Grey.exact = true, true, true, false
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    local realRand = ZombRand
    local seed = 20261225
    ZombRand = function(n) seed = HN.mod(seed * 1103515245 + 12345, 2147483648); return math.floor(seed / 2147483648 * (n or 1)) end
    local function r100() return 20 + ZombRand(61) end
    local houses, everybody = {}, {}
    local goods = { "Base.Apple", "Base.Bandage", "Base.KitchenKnife", "Base.BaseballBat", "Base.WaterBottle", "Base.Axe" }
    for h = 1, 6 do
        local x, y = 70000 + HN.mod(h, 3) * 110, 40000 + math.floor((h - 1) / 3) * 120
        local list = {}
        for i = 1, 3 + HN.mod(h, 3) do
            local pe = {}
            for _, k in ipairs({ "trust", "kindness", "caution", "loner", "nerve", "temper", "pride", "loyalty", "ambition", "honesty" }) do pe[k] = r100() end
            if h == 2 then pe.kindness, pe.honesty, pe.nerve = 15, 15, 80 end -- (one hard household)
            list[i] = person(pe, i == 1, x, y)
            everybody[#everybody + 1] = list[i]
            if ZombRand(2) == 0 then give(list[i], goods[3 + ZombRand(2)], 1) end
        end
        household(list[1], unpack(list, 2))
        houses[h] = list
    end
    for i = 1, 4 do everybody[#everybody + 1] = person(nil, true, 70050 + i * 60, 40060) end
    G.sync()
    -- what each house has to begin with: one has food, one bandages, one both, some nothing
    local start = { { "Base.TinnedBeans", 160 }, { "Base.Bandage", 3 }, { "Base.TinnedBeans", 40 }, { "Base.Bandage", 30 }, { "Base.TinnedBeans", 25 }, { "Base.TinnedBeans", 120 } }
    C.SHORT.water = function() return 0 end -- (the taps run)
    for _, r in ipairs(everybody) do give(r, "Base.TinOpener", 1) end
    if os.getenv("DBG") then local e = entry("Base.TinnedBeans") io.stderr:write("BEANS kind ", C.kind(e), " amount ", C.amount(e, "food", N.now()), "\n") end
    for h = 1, 6 do
        local gid = houses[h][1].grp
        C.ROOM = 200
        for _ = 1, start[h][2] do C.put(gid, entry(start[h][1]), true) end
        if h == 3 then C.ask(gid, "wall", "Base.Plank", 4, "a wall") end
    end
    -- they have all seen each other about
    local now0 = HN.Places.now()
    for _, a in ipairs(everybody) do for _, b in ipairs(everybody) do
        if a ~= b and ZombRand(3) > 0 then HN.Meet.face(a, b.id, now0).h = b.home ~= nil and b.home.b or nil end
    end end
    local tally = { trips = {}, res = {}, born = 0, gone = 0, merged = 0, split = 0, left = 0, joined = 0 }
    G.onChange(function(what) tally[what] = (tally[what] or 0) + 1 end)
    local realStart = E.start
    E.start = function(gid, kind, ...) local t, why = realStart(gid, kind, ...) if t ~= nil then tally.trips[kind] = (tally.trips[kind] or 0) + 1 end return t, why end
    local lastSeen = nil
    local function twice()
        local seen, dup = {}, nil
        local function look(list, where)
            for i = 1, list ~= nil and #list or 0 do
                local e = list[i]
                if seen[e] ~= nil then dup = tostring(e.d) .. " in " .. seen[e] .. " and " .. where end
                seen[e] = where
                if e.n ~= nil then look(e.n, where .. "'s bag") end
            end
        end
        for id, r in pairs(S.records()) do
            look(r.inv, id)
            if r.home ~= nil then look(r.home.store, id .. "'s home") end
        end
        for gid, g in pairs(G.all()) do look(g.stock, gid) end
        return dup
    end
    local dup, stuck = nil, nil
    worldHours, timeOfDay = 24 * 10, nil
    for hour = 1, 24 * 30 do
        hours(1)
        local ids = {}
        for id in pairs(S.records()) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do if S.get(id) ~= nil then HN.Paper.onHour(id) end end
        for _ = 1, 40 do G.thinkStep() end
        if E.last ~= nil and E.last ~= lastSeen then
            lastSeen = E.last
            local k = tostring(E.last.k) .. ":" .. tostring(E.last.res)
            tally.res[k] = (tally.res[k] or 0) + 1
        end
        if HN.mod(hour, 24) == 0 then
            dup = dup or twice()
            for id, r in pairs(S.records()) do
                if r.pp ~= nil and r.pp.trip ~= nil and E.trips()[r.pp.trip] == nil then stuck = id end
                if r.grp ~= nil and (G.get(r.grp) == nil or G.size(r.grp) < 2) then stuck = "group of " .. id end
            end
        end
    end
    E.start = realStart
    local alive, groups, trips = 0, 0, 0
    for _ in pairs(S.records()) do alive = alive + 1 end
    for _ in pairs(G.all()) do groups = groups + 1 end
    for _ in pairs(E.trips()) do trips = trips + 1 end
    if os.getenv("DBG") then
        local function show(t) local o = {} for k, v in pairs(t) do if type(v) ~= "table" then o[#o + 1] = k .. "=" .. tostring(v) end end table.sort(o) return table.concat(o, " ") end
        io.stderr:write("MONTH alive ", alive, " of ", #everybody, " groups ", groups, " trips now ", trips, "\n  set out: ", show(tally.trips), "\n  how it went: ", show(tally.res), "\n  groups: ", show(tally), "\n")
        for gid, g in pairs(G.all()) do
            local o = {}
            for side in pairs(g.mem or {}) do o[#o + 1] = G.sideName(side) .. ": " .. G.standing(gid, side).word end
            io.stderr:write("  ", G.name(gid), " (", G.size(gid), ") ", tostring(C.describe(gid)), " | ", table.concat(o, "; "), "\n")
        end
        for k in pairs(HN.disabled) do io.stderr:write("  disabled: ", k, "\n") end
    end
    local wrong = nil
    for k in pairs(HN.disabled) do wrong = k end
    H.expect(wrong == nil, "a month of it, far away, with everything on: nothing failed (" .. tostring(wrong) .. ")")
    H.expect(dup == nil, "nothing is ever in two places (" .. tostring(dup) .. ")")
    H.expect(pcall(serialize, live), "and everything in the save is plain data: no functions, nothing of the game's")
    H.expect(stuck == nil, "nobody is left marked as out on an errand that is over, and no group is one person (" .. tostring(stuck) .. ")")
    local set = 0
    for _, n in pairs(tally.trips) do set = set + n end
    H.expect(set >= 3 and groups >= 3, "and things happened: people set out on errands (" .. set .. "), and there are still groups (" .. groups .. ")")
    ZombRand = realRand
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- G7. The Groups self-test (HN_GroupCheck), as it would be pressed in the game
---------------------------------------------------------------------------
local function groupsG7()
    session()
    itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
    local G, C, S = HN.Group, HN.Commons, HN.Store
    local A, B, ga, gb = twoGroups(72000, 72100)
    for _ = 1, 5 do C.put(ga, entry("Base.Apple"), true) end
    HN.Grudge.add(A[1], B[1].id, 12, nil, { k = "struck", what = "a blow" })
    local people, mem = S.count(), #G.reasons(ga, gb)
    local nextId = live.HumanNature ~= nil and live.HumanNature.nextId or nil
    H.clear()
    local lines, ok, n = HN.groupsTest()
    local bad = nil
    for i = 1, #lines do if string.find(lines[i], "FAIL", 1, true) or string.find(lines[i], "ERROR", 1, true) then bad = lines[i] end end
    H.expect(bad == nil and ok == n and n >= 12 and lines[#lines] == "GROUPS SELF-TEST: " .. n .. " of " .. n .. " OK", "the Groups self-test: every step right (" .. tostring(bad or lines[#lines]) .. ")")
    H.expect(H.logged("GROUPS SELF%-TEST: " .. n .. " of " .. n .. " OK"), "and it says so in the console")
    local groups = 0
    for _ in pairs(G.all()) do groups = groups + 1 end
    local hhs = 0
    for _ in pairs(S.houses("hh")) do hhs = hhs + 1 end
    H.expect(S.count() == people and groups == 2 and hhs == 2 and A[1].grp == ga and #C.of(ga) == 5 and #G.reasons(ga, gb) == mem, "nobody real is changed by it: the same people, groups, houses, stores and memories as before")
    local stray = nil
    for _, g in pairs(G.all()) do for side in pairs(g.mem or {}) do if side ~= ga and side ~= gb then stray = side end end end
    H.expect(stray == nil, "and nothing of the made-up people is left in anybody's memory (" .. tostring(stray) .. ")")
    H.expect(G.sync() == false, "(an hour later nothing has to be put right)")
    -- a step that goes wrong is said, and still everything is tidied away
    local realWalk = HN.Paper.walkMinutes
    HN.Paper.walkMinutes = function() error("no such call") end
    local l2, ok2, n2 = HN.groupsTest()
    HN.Paper.walkMinutes = realWalk
    local said = false
    for i = 1, #l2 do if string.find(l2[i], "ERROR", 1, true) then said = true end end
    H.expect(said and ok2 == n2 - 1 and S.count() == people, "a game call that is gone shows as one ERROR line, and the rest still runs and is tidied away")
    nothingFailed({ "group", "commons", "envoy", "barter", "war" })
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- What two pairs of fresh eyes found: one check for each fault
---------------------------------------------------------------------------
local function groupsReview()
    local G, C, E, Bt, W, S, Ca, Gr, N, L, H2, M
    local function fresh()
        session()
        G, C, E, Bt, W, S, Ca, Gr, N, L, H2, M = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.War, HN.Store, HN.Carry, HN.Grudge, HN.Needs, HN.Larder, HN.House, HN.Meet
        C.SHORT.water = function() return 0 end
        itemDefs["Base.Plank"] = { class = "InventoryItem", name = "Plank", w = 3, cmax = 0 }
        ZombRand = function(n) return math.floor((n or 1) / 2) end
    end
    local realRand = ZombRand
    fresh()

    -- the house keeps the stores, whoever leaves and however low their numbers
    local p1, p2, p3, p4 = person(), person(), person(nil, true), person()
    household(p3, p1, p2, p4)
    G.sync()
    local gid = p3.grp
    for _ = 1, 5 do C.put(gid, entry("Base.Apple"), true) end
    H2.leave(p1, "test", true); H2.leave(p2, "test", true)
    p1.home, p1.x = nil, p1.x + 500
    household(p1, p2)
    G.sync()
    H.expect(p3.grp == gid and p4.grp == gid and #C.of(gid) == 5 and p1.grp ~= gid and p1.grp == p2.grp and #(C.of(p1.grp) or {}) == 0 and G.home(gid).b == p3.home.b, "two of four move out together: those who stay in the house are the group, and keep its stores")
    -- one of a pair moves in with three: what the pair had put by stays with the one who kept the house
    local q1, q2 = person(nil, true), person()
    household(q1, q2)
    local r1, r2, r3 = person(nil, true), person(), person()
    household(r1, r2, r3)
    G.sync()
    local gq, gr = q1.grp, r1.grp
    for _ = 1, 4 do C.put(gq, entry("Base.Bandage"), true) end
    H2.leave(q2, "test", true)
    H2.moveIn(q2, r1.hh, "love", r1.id)
    G.sync()
    H.expect(q2.grp == gr and q1.grp == nil and G.get(gq) == nil and #(C.of(gr) or {}) == 0 and q1.home ~= nil and q1.home.store ~= nil and #q1.home.store == 4, "one of a pair moves in with three: the pair's stores stay with the one who kept the house")
    -- you take in one of a pair: your group is not theirs, and has none of their things
    local s1, s2 = person(nil, true), person()
    household(s1, s2)
    G.sync()
    local gs = s1.grp
    for _ = 1, 3 do C.put(gs, entry("Base.Apple"), true) end
    local hy = H2.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hy].you = { player = true }
    H2.leave(s2, "test", true)
    H2.moveIn(s2, hy, "love", "player")
    G.sync()
    H.expect(s2.grp ~= nil and s2.grp ~= gs and G.isYours(s2.grp) and #(C.of(s2.grp) or {}) == 0 and s1.home.store ~= nil and #s1.home.store == 3, "you take in one of a pair: your group is a new one, and their things stay where they were")

    -- nobody left in the house: what was put by stays in it, for whoever lives there next
    local u1, u2 = person(nil, true), person()
    household(u1, u2)
    G.sync()
    local gu, ub = u1.grp, u1.home.b
    for _ = 1, 3 do C.put(gu, entry("Base.Bandage"), true) end
    H2.leave(u2, "test", true)
    u1.home = nil
    G.sync()
    local left = S.houses("grpLeft")[ub]
    H.expect(G.get(gu) == nil and left ~= nil and #left.l == 3 and u1.home == nil, "everybody goes: what was put by stays in the house")
    local v1, v2 = person(), person()
    v1.home = { b = ub, x = u1.x, y = u1.y, z = 0, q = 30, at = 1 }
    v1.x, v1.y = u1.x, u1.y
    household(v1, v2)
    G.sync()
    farLand = function() return true end
    C.hour(G.now())
    H.expect(#C.of(v1.grp) == 3 and S.houses("grpLeft")[ub] == nil, "new people move in there: it is theirs now")

    -- what they fight with is never put by, asked for or not
    local w1, w2 = person(nil, true), person()
    household(w1, w2)
    G.sync()
    local gw = w1.grp
    give(w1, "Base.Hammer", 1)
    C.ask(gw, "wall", "Base.Hammer", 2, "a wall")
    H.expect(#C.spare(w1, G.get(gw)) == 0, "the builder wants hammers, and a hammer is all they have to fight with: it stays in their hand")
    give(w1, "Base.Hammer", 1)
    H.expect(#C.spare(w1, G.get(gw)) == 1, "(a second one they put by)")

    -- a blow, and others of theirs seeing it, is one thing that happened; two people struck are two
    local x = person()
    Gr.add(w1, x.id, 20, nil, { k = "struck", what = "a blow" })
    Gr.add(w2, x.id, 10, nil, { k = "saw", what = "saw him strike one of theirs" })
    local rs = G.reasons(gw, x.id)
    H.expect(#rs == 1 and near(rs[1].v, -20 * G.SHARE) and rs[1].r.src == w1.id and rs[1].r.k == "struck", "one of them struck and another watching: the group remembers one blow, not two")
    local y = person()
    Gr.add(w2, y.id, 10, nil, { k = "saw", what = "saw her strike a stranger" })
    Gr.add(w1, y.id, 14, nil, { k = "saw", what = "saw her strike a stranger" })
    rs = G.reasons(gw, y.id)
    H.expect(#rs == 1 and near(rs[1].v, -14 * G.SHARE), "two of them watching the same thing: one reason, as heavy as whoever took it hardest")
    local z = person()
    Gr.add(w1, z.id, 10, nil, { k = "struck", what = "a blow" })
    Gr.add(w2, z.id, 10, nil, { k = "struck", what = "a blow" })
    H.expect(#G.reasons(gw, z.id) == 2, "two of them struck: two things that happened")

    -- the cupboard near you: what was used up far away is not counted again; all of the house know what is in it
    fresh()
    local n1, n2 = person(nil, false, 120, 100), person(nil, false, 120, 100)
    n1.home = { b = "hnear", x = 120, y = 100, z = 0, q = 30, at = 1 }
    household(n1, n2)
    G.sync()
    gid = n1.grp
    local g = G.get(gid)
    local cup = cupboard("counter", 40, 121, 100)
    for _, r in ipairs({ n1, n2 }) do r.home.box = { x = 121, y = 100, z = 0, sx = 121, sy = 101, food = 0, w = "counter" } end
    for _ = 1, 3 do C.put(gid, entry("Base.Plank")) end
    for _ = 1, 4 do C.put(gid, entry("Base.Apple")) end
    C.hour(G.now())
    H.expect(cup.count("Base.Plank") == 3 and near(n1.home.box.food, 0.6) and near(n2.home.box.food, 0.6), "what is settled into the cupboard, everybody of the house knows of: not only the one who put it there")
    farLand = function() return true end
    H.expect(#C.use(gid, "Base.Plank", 2) == 2 and C.count(gid, "Base.Plank") == 1, "(two planks used far away)")
    farLand = function(xx, yy) return math.abs(xx - player:getX()) > 60 or math.abs(yy - player:getY()) > 60 end
    L.count(n2, cup.obj)
    H.expect(C.count(gid, "Base.Plank") == 1 and cup.count("Base.Plank") == 3, "one of them looks into the cupboard before it is settled: the two planks that are spoken for are not counted again")
    H.expect(#C.use(gid, "Base.Plank", 5) == 1, "so three planks can be used three times, not six")
    C.hour(G.now())
    H.expect(cup.count("Base.Plank") == 0 and g.owe == nil, "(and then they are out of the cupboard)")
    -- somebody eats out of it far away: there is less for all of them
    n1.home.box.food = n1.home.box.food - 0.3
    C.tell(n1, g, true)
    H.expect(near(n2.home.box.food, n1.home.box.food), "one of them eats out of the cupboard far away: the others know there is less")
    -- a larder that is not the group's house is somebody's own business
    local before = #g.real
    cup.items[#cup.items + 1] = instanceItem("Base.Bandage")
    n2.home.b = "elsewhere"
    L.count(n2, cup.obj)
    H.expect(#g.real == before, "somebody's own larder elsewhere is not the group's cupboard")
    n2.home.b = "hnear"
    -- another house: what they knew of the old cupboard is no use
    H.expect(g.real ~= nil, "(they know the cupboard)")
    g.owe = { ["Base.Plank"] = 1 }
    local nh = H2.found({ b = "newplace", x = 5000, y = 5000, z = 0, q = 20 }, nil)
    for _, r in ipairs({ n1, n2 }) do H2.leave(r, "test", true) end
    n1.home = { b = "newplace", x = 5000, y = 5000, z = 0, q = 20, at = 1 }
    S.houses("hh")[nh] = nil
    household(n1, n2)
    G.sync()
    H.expect(n1.grp == gid and G.get(gid).b == n1.home.b and g.real == nil and g.owe == nil, "they move house together: the same group, and what they knew of the old cupboard is forgotten")

    -- a debt cannot be paid with empty hands
    fresh()
    local A, B, ga, gb = twoGroups(80000, 80100)
    E.pact("debt", ga, gb, { kind = "food", v = 1, n = 4, due = G.now() + 1440 })
    give(A[1], "Base.TinnedBeans", 40); give(A[1], "Base.TinOpener", 1)
    hours(1 / 30)
    H.expect(C.short(ga, "food") < E.SPARE and E.think(ga, G.get(ga), G.now()) ~= "pay" and E.busy(ga) == nil, "food enough, but all of it in their pockets and none put by: nobody walks over to pay with empty hands")
    for _ = 1, 10 do C.put(ga, entry("Base.TinnedBeans"), true) end
    hours(1 / 30)
    local didPay = E.think(ga, G.get(ga), G.now())
    H.expect(didPay == "pay" and #E.cargo(E.busy(ga)) >= 1, "with some put by, they pay")
    errands(2)

    -- willing friends with nothing they can hand over far away are not remembered as refusing
    fresh()
    A, B, ga, gb = twoGroups(81000, 81100)
    regard(ga, gb, 20)
    for _, b in ipairs(B) do give(b, "Base.TinnedBeans", 20); give(b, "Base.TinOpener", 1) end
    hours(1 / 30)
    H.expect(E.wouldGive(gb, ga, "food") > 0 and #(C.of(gb) or {}) == 0, "(they would give, and have nothing on their list)")
    H.expect(E.think(ga, G.get(ga), G.now()) == "ask", "(asked)")
    errands(1)
    H.expect(E.last.res == "none" and (G.get(ga).mem[gb].l[2] == nil), "willing, but nothing to hand: nobody remembers that as being turned away")
    errands(1)

    -- a swap does not lose things when the hosts' stores are full
    fresh()
    A, B, ga, gb = twoGroups(82000, 82100)
    C.SHORT.arms = function() return 0 end
    for _ = 1, 60 do C.put(ga, entry("Base.Apple"), true) end
    for _ = 1, 12 do C.put(gb, entry("Base.Bandage"), true) end
    hours(1 / 30)
    H.expect(Bt.think(ga, G.get(ga), G.now()) == "trade", "(they set out)")
    local t = E.busy(ga)
    C.ROOM = 0.5
    errands(1)
    local apples = #C.of(ga)
    for _, id in ipairs(t.who) do apples = apples + Ca.count(S.get(id), "Base.Apple") end
    for _, e in ipairs(C.of(gb)) do if e.t == "Base.Apple" then apples = apples + 1 end end
    H.expect(Bt.last.res == "full" and apples == 60 and C.count(gb, "Base.Bandage") == 12, "no room in the hosts' stores: no swap, and every apple is still somewhere")
    C.ROOM = 25
    errands(1)

    -- giving way with empty hands is not being robbed
    fresh()
    A, B, ga, gb = twoGroups(82500, 82600, 4, { nerve = 70 }, nil, 2)
    for _, a in ipairs(A) do give(a, "Base.Axe", 1) end
    local td = E.start(ga, "demand", gb, { A[2], A[3] }, { kind = "food", why = "need" }, G.now())
    errands(1)
    G.passOn(gb, G.now()); hours(1)
    local robbed = false
    for _, r in ipairs(G.reasons(gb, ga)) do if r.r.k == "robbed" then robbed = true end end
    H.expect(E.last.res == "nothing" and not robbed and G.memory(gb, ga) > -W.ROBBED and W.of(ga, gb).step == nil and G.get(ga).mem[gb].has.food == false, "they give way, and have nothing to hand over: nobody was robbed, the callers know there is nothing there, and nobody comes back for it")
    errands(1)

    -- a group that is no more when the raiders get there: they turn round, and raids go on working
    fresh()
    A, B, ga, gb = twoGroups(83000, 83100, 6, { nerve = 70 }, nil, 2)
    local t2 = E.start(ga, "raid", gb, { A[2], A[3] }, { kind = "food" }, G.now())
    H2.leave(B[2], "test", true)
    G.sync()
    H.expect(G.get(gb) == nil, "(the people they set out against are no group any more)")
    errands(1)
    local off = nil
    for k in pairs(HN.disabled) do if string.find(k, "envoy", 1, true) then off = k end end
    H.expect(E.last.res == "gone" and off == nil and B[1].hp == nil, "they turn round at the door, and nothing breaks")
    errands(1)

    -- somebody alone they had a quarrel with goes along with you: nothing comes at them on paper
    fresh()
    A, B, ga, gb = twoGroups(84000, 84100, 6, { nerve = 70, temper = 70 }, nil, 2)
    for _, a in ipairs(A) do give(a, "Base.Axe", 1) end
    local tom = person(nil, true, 84050, 40000)
    tom.home.store = { entry("Base.Apple"), entry("Base.Apple") }
    for _, a in ipairs(A) do M.face(a, tom.id, HN.Places.now()).h = tom.home.b; M.face(a, "player", HN.Places.now()) end
    for i = 1, 3 do Gr.add(A[i], tom.id, 40, nil, { k = "struck", what = "beat them" }) end
    G.passOn(ga, G.now()); hours(1)
    G.slot(ga, tom.id).warned = G.now() - 60
    W.of(ga, tom.id, true).step = "raid"
    tom.party = { w = "player", at = 1, why = "love" }
    HN.Party.touch()
    G.sync()
    local gy = tom.grp
    H.expect(G.isYours(gy) and E.known(ga)[tom.id] == nil and E.known(ga)[gy] == true, "he goes along with you now: what they know of him is known of your side")
    hours(24)
    W.think(ga, G.get(ga), G.now())
    H.expect(E.busy(ga) == nil and tom.hp == nil and #tom.home.store == 2, "and nobody sets out for his house: he is with you, and nothing comes at you far away")

    ZombRand = realRand
    nothingFailed({ "group", "commons", "envoy", "barter", "war" })
    farLand = nil
    HN.removeAll()
end

---------------------------------------------------------------------------
-- v0.3.40: you deal with other groups, out of the base you stand in (HN_Deal)
---------------------------------------------------------------------------
local function groupsDeal()
    session()
    farLand = function(x, y) return math.abs(x - player:getX()) > 76 or math.abs(y - player:getY()) > 76 end -- (as far as a big screen loads)
    local G, C, E, Bt, S, Ca, B, Z, D, RT, Go, W = HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Store, HN.Carry, HN.Base, HN.Zone, HN.Deal, HN.RT, HN.Goals, HN.War
    HN.Commons.SHORT.water = function() return 0 end
    HN.Commons.SHORT.arms = function() return 0 end
    H.expect(D ~= nil, "(it is there)")
    local sm = ScriptManager; ScriptManager = { instance = { getItem = function(_, t) return { getDisplayCategory = function() return t == "Base.Apple" and "Food" or t == "Base.Bandage" and "Bandage" or "Tool" end } end } }
    local you = "player"
    HN.Grudge.key = function(p) return you end
    -- your house, two who live with you, a base with a trade stall and a drop box
    local hh = HN.House.found({ b = "yours", x = 100, y = 100, z = 0, q = 20 }, nil)
    S.houses("hh")[hh].you = { player = true }
    local m1, m2 = person({ nerve = 70 }, nil, 101, 101), person({ nerve = 60 }, nil, 102, 101)
    for _, r in ipairs({ m1, m2 }) do r.home = { b = "yours", x = 100, y = 100, z = 0, q = 20 } HN.House.moveIn(r, hh, "love", you) r.home = { b = "yours", x = 100, y = 100, z = 0, q = 20 } end
    G.sync()
    local gy = G.of(you)
    H.expect(gy ~= nil and G.isYours(gy) and m1.grp == gy, "you and those who live with you are a group")
    B.all().b1 = { who = you, n = "Mill", at = 0, x = 100, y = 100, areas = { { 90, 90, 115, 115 } }, b = { yours = { 95, 95, 105, 105, k = "house" } }, parts = {} }
    B.touch("b1")
    local base = B.get("b1")
    -- people down the road
    local A = { person(nil, true, 400, 100), person(nil, nil, 400, 100) }
    household(A[1], A[2])
    G.sync()
    local ga = A[1].grp
    local now = HN.Places.now()
    H.expect(#D.known(you, 100, 100) == 0 and D.no("b1", you, ga, "trade") == "nohome", "nobody knows of them yet")
    HN.Meet.face(m1, A[1].id, now); HN.Meet.face(A[1], m1.id, now)
    H.expect(#D.known(you, 100, 100) == 1 and D.known(you, 100, 100)[1].home == nil and D.no("b1", you, ga, "gift") == "nohome", "a face is known, but not where they live")
    HN.Meet.face(m1, A[1].id, now).h = A[1].home.b
    H.expect(D.home(you, ga) ~= nil and D.known(you, 100, 100)[1].d2 == 90000 and D.word(you, ga) == "nothing", "now it is: three hundred steps away, strangers")
    H.expect(D.no("b1", you, ga, "trade") == "nostall", "no trade stall")
    local stall, box = cupboard("crate", 100, 98, 110), cupboard("crate", 100, 94, 110)
    local at = {}
    for i, r in ipairs({ m1, m2 }) do
        at[r.id] = { x = 100.5 + i, y = 108.5 }
        local q = at[r.id]
        RT.bodies[r.id] = { getX = function() return q.x end, getY = function() return q.y end, getZ = function() return 0 end, faceLocationF = function() end, getCurrentSquare = function() return getCell():getGridSquare(math.floor(q.x), math.floor(q.y), 0) end }
        HN.Paper.bodies = RT.bodies
    end
    H.expect(B.set("b1", "store", 98, 110, 0, "trade") == true and B.set("b1", "store", 94, 110, 0, "drop") == true, "a stall and a drop box")
    H.expect(D.no("b1", you, ga, "trade") == "stallempty" and D.no("b1", you, ga, "gift") == "stallempty" and D.no("b1", you, ga, "ask") == nil, "nothing in the stall: nothing to trade, but they can ask")
    for _ = 1, 12 do stall.items[#stall.items + 1] = instanceItem("Base.Apple") end
    stock(ga, "Base.Bandage", 12)
    H.expect(D.no("b1", you, ga, "trade") == nil, "apples in it: they can go")
    local l = D.goers(base, ga, "trade"); H.expect(#l == 2 and l[1].no == nil and l[1].r == m1, "who would go, the readiest first")
    m2.party = { w = you, at = 1, why = "love" }; H.expect(D.goers(base, ga, "trade")[2].no == "party" and D.no("b1", you, ga, "raid") == "few", "who goes with you does not go there; and one alone raids nobody"); m2.party = nil
    -- off they go
    local clock = HN.now() + 1000
    local realNow, realGo, realStand, realMeal, realStop, realHalt = HN.now, Go.go, HN.Places.standBeside, HN.Meal.start, HN.Meal.stop, HN.Walk.halt
    HN.now = function() return clock end
    Go.go = function(body, rec, st, g, x, y) at[rec.id].x, at[rec.id].y = x + 0.5, y + 0.5 end
    HN.Places.standBeside = function(x, y) return x, y + 1 end
    HN.Meal.start, HN.Meal.stop, HN.Walk.halt = function() end, function() end, function() end
    give(m1, "Base.Hammer", 1) -- (something of their own)
    local ok, why = D.send("b1", you, ga, "trade", nil, "care")
    H.expect(ok == true and m1.trek ~= nil and m2.trek ~= nil and base.news[1].k == "sent_trade" and D.no("b1", you, ga, "trade") == "out", "sent: both, and nobody else meanwhile (" .. tostring(why) .. ")")
    local goal = Go.byName.trek
    H.expect(goal.score(m1, RT.walkState(m1.id)) == D.SCORE, "it comes before all work")
    local g = { [m1.id] = { name = "trek", goal = goal }, [m2.id] = { name = "trek", goal = goal } }
    for _ = 1, 40 do
        clock = clock + 1000
        for _, r in ipairs({ m1, m2 }) do if RT.bodies[r.id] ~= nil and r.trek ~= nil then goal.own(RT.bodies[r.id], r, RT.walkState(r.id), g[r.id], clock) r.x, r.y = math.floor(at[r.id].x), math.floor(at[r.id].y) end end
        for _, r in ipairs({ m1, m2 }) do if at[r.id].x > 163 then RT.bodies[r.id] = nil if r.trek ~= nil then r.goalX, r.goalY, r.goalZ = 190, 100, 0 end end end
        D.step(clock)
    end
    H.expect(#stall.items == 12 - D.THINGS and Ca.count(m1, "Base.Apple") == 4 and Ca.count(m2, "Base.Apple") == 4, "each took a share out of the stall (" .. #stall.items .. " left)")
    local t = E.busy(gy)
    H.expect(m1.trek == nil and t ~= nil and t.k == "trade" and #t.who == 2 and #E.cargo(t) == 8 and t.d.kind == "food" and t.d.want == "care", "out of sight: an errand now, with the goods marked")
    H.expect(m1.pp ~= nil and m1.pp.trip == t.id, "and they are on the road"); H.expect(m1.goalX == nil and m2.goalX == nil, "their walk off your land is over: they do not go on with it when they are home again")
    errands(12)
    H.expect(E.busy(gy) == nil and Bt.last.res == "swap" and C.count(ga, "Base.Apple") == Bt.last.give, "they swapped, and are on their way home (" .. tostring(Bt.last ~= nil and Bt.last.res) .. ")")
    H.expect(base.news[#base.news].k == "res_swap" and G.slot(gy, ga).log[1].res == "swap" and D.wares(you, ga).has.care == true, "that is news at home, and it is known now what they have")
    local bs, own = 0, 0 for _, r in ipairs({ m1, m2 }) do Ca.best(r, function(x) if x.bs then bs = bs + 1 elseif x.t == "Base.Hammer" then own = own + 1 end return nil end) end
    H.expect(bs == Bt.last.get + 8 - Bt.last.give and own == 1, "what they bring is the base's, what was theirs is theirs (" .. bs .. ")")
    -- home
    H.expect(m1.trek ~= nil and m1.trek.stage == "back" and m1.pp == nil and m1.x > 170, "over: they are on their way back, not home yet (" .. m1.x .. ")")
    D.step(clock); hours(0.2); D.step(clock); local x1 = m1.x; H.expect(x1 < 400 and x1 > 100, "nearer by the minute (" .. x1 .. ")")
    hours(6) D.step(clock) D.step(clock)
    H.expect(m1.x < 170 and D.ground(m1.x, m1.y) and m1.trek ~= nil, "as far as the land round you, and no further by themselves: from here on you see them (" .. m1.x .. ")")
    for i, r in ipairs({ m1, m2 }) do at[r.id].x, at[r.id].y = r.x + 0.5, r.y + 0.5; HN.Paper.arrive(r); local q = at[r.id]; RT.bodies[r.id] = { getX = function() return q.x end, getY = function() return q.y end, getZ = function() return 0 end, faceLocationF = function() end, getCurrentSquare = function() return getCell():getGridSquare(math.floor(q.x), math.floor(q.y), 0) end } end
    for _, r in ipairs({ m1, m2 }) do local gb9 = { name = "trek", goal = goal } H.expect(goal.score(r, RT.walkState(r.id)) == D.SCORE, "they walk in") for _ = 1, 6 do clock = clock + 3000 if r.trek ~= nil then goal.own(RT.bodies[r.id], r, RT.walkState(r.id), gb9, clock) end end H.expect(r.trek == nil and B.kindAt("b1", at[r.id].x, at[r.id].y) == "main", "home") r.x, r.y = math.floor(at[r.id].x), math.floor(at[r.id].y) end
    clock = clock + 1000; D.step(clock)
    H.expect(m1.haul ~= nil and Ca.count(m1, "Base.Bandage") == 0, "back on your land: it is in their arms, for the stores")
    for _, r in ipairs({ m1, m2 }) do local gs = { name = "sort", goal = Go.byName.sort } for _ = 1, 30 do clock = clock + 1000 if r.haul ~= nil then Go.byName.sort.own(RT.bodies[r.id], r, RT.walkState(r.id), gs, clock) end end end
    H.expect(box.count("Base.Bandage") == Bt.last.get and box.count("Base.Apple") == 8 - Bt.last.give, "into the drop box with it (" .. box.count("Base.Bandage") .. " bandages, " .. box.count("Base.Apple") .. " apples)")
    H.expect(#stall.items + box.count("Base.Apple") + C.count(ga, "Base.Apple") == 12 and box.count("Base.Bandage") + C.count(ga, "Base.Bandage") == 12, "nothing is made and nothing is lost")

    -- (what the second reader found) goods of one kind
    stall.items[#stall.items + 1] = instanceItem("Base.Hammer"); for _ = 1, 6 do stall.items[#stall.items + 1] = instanceItem("Base.Apple") end
    H.expect(D.goods(base, ga) == "food", "of a mixed stall they take one kind")
    -- a sleeper is not sent, and what is in the stall is nobody's dinner
    local as = HN.Needs.asleep; HN.Needs.asleep = function(r) return r == m2 end; local sl = nil for _, q in ipairs(D.goers(base, ga, "trade")) do if q.r == m2 then sl = q.no end end; H.expect(sl == "asleep", "somebody asleep is not sent"); HN.Needs.asleep = as
    H.expect(Z.may(m1, "food", 98, 110, 0) == false and Z.may(m1, "food", 94, 110, 0) == true, "nobody eats out of the trade stall")
    -- you go after them: they are there, and go on
    D.send("b1", you, ga, "trade", nil, "care"); g[m1.id], g[m2.id] = { name = "trek", goal = goal }, { name = "trek", goal = goal }
    local kept = { [m1.id] = RT.bodies[m1.id], [m2.id] = RT.bodies[m2.id] }
    for _ = 1, 60 do clock = clock + 1000 for _, r in ipairs({ m1, m2 }) do if RT.bodies[r.id] ~= nil and r.trek ~= nil then goal.own(RT.bodies[r.id], r, RT.walkState(r.id), g[r.id], clock) r.x, r.y = math.floor(at[r.id].x), math.floor(at[r.id].y) end end for _, r in ipairs({ m1, m2 }) do if at[r.id].x > 163 then RT.bodies[r.id] = nil end end D.step(clock) end
    local t2 = E.busy(gy); H.expect(t2 ~= nil and getCell():getGridSquare(m1.x, m1.y, 0) == nil and Ca.count(m1, "Base.Hammer") + Ca.count(m2, "Base.Hammer") == 1, "(on the road again, out of the world round you; only apples and the one hammer of their own)")
    local had = #E.cargo(t2); HN.Paper.arrive(m1); H.expect(E.busy(gy) == nil and m1.trek ~= nil and m2.trek ~= nil and m1.trek.stage == "out" and m2.pp == nil and base.news[#base.news].k == "sent_trade", "you come up behind them: they go on in person, nothing is broken off")
    for _ = 1, 3 do clock = clock + 10000 D.step(clock) end; t2 = E.busy(gy); H.expect(t2 ~= nil and #E.cargo(t2) == had, "and out of sight again it is the same errand, with the same goods (" .. had .. ")")
    errands(12); for _ = 1, 40 do hours(0.5) D.step(clock) end; for _, r in ipairs({ m1, m2 }) do r.trek, r.pp, r.haul = nil, nil, nil; Ca.best(r, function(x) x.bs = nil return nil end) RT.bodies[r.id] = kept[r.id] at[r.id].x, at[r.id].y = 101.5, 108.5 end
    -- nothing in the stall any more when they come to it
    D.send("b1", you, ga, "gift", { m1.id }); local was = stall.items; stall.items = {}; g[m1.id] = { name = "trek", goal = goal }; for _ = 1, 4 do clock = clock + 1000 if m1.trek ~= nil then goal.own(RT.bodies[m1.id], m1, RT.walkState(m1.id), g[m1.id], clock) end end; H.expect(m1.trek == nil and base.news[#base.news].k == "empty", "emptied meanwhile: they do not go with empty hands"); for i = 1, #was do stall.items[i] = was[i] end
    -- a truce broken
    E.makeTruce(gy, ga, G.now()); H.expect(D.no("b1", you, ga, "demand") == nil, "(a truce does not hold your hand)"); D.done({ id = "tx", k = "demand", from = gy, to = ga, who = { m1.id }, d = { you = "b1" }, x = 1, y = 1 }, "gave"); H.expect(E.truce(gy, ga) == nil and D.word(you, ga) ~= "good", "taking from them under a truce ends it"); m1.trek = nil
    D.done({ id = "ty", k = "raid", from = gy, to = ga, who = { m1.id }, d = { you = "b1" }, x = 1, y = 1 }, "lost"); H.expect(base.news[#base.news].k == "res_beaten", "a raid that failed: beaten off, not dead"); m1.trek = nil
    -- hurt, or with no marks at all in the base: what is in their arms is put away all the same
    m1.haul = { { e = entry("Base.Apple"), s = "food" } }; local pt = base.parts; base.parts = nil; H.expect(Go.byName.sort.score(m1, RT.walkState(m1.id), 0, 100, 100) > 0, "nothing marked in the base: they still put it down"); base.parts, m1.haul = pt, nil

    -- called back in time
    D.send("b1", you, ga, "gift", { m1.id }); g[m1.id] = { name = "trek", goal = goal }
    for _ = 1, 4 do clock = clock + 1000 goal.own(RT.bodies[m1.id], m1, RT.walkState(m1.id), g[m1.id], clock) end
    H.expect(Ca.count(m1, "Base.Apple") > 0 and m2.trek == nil, "(one with a gift)"); H.expect(D.callBack("b1") == 1 and m1.trek == nil and m1.haul ~= nil and Ca.count(m1, "Base.Apple") == 0, "called back: the apples go back into the stores"); m1.haul = nil
    -- taken along by you
    D.send("b1", you, ga, "ask", { m1.id }, "food"); m1.party = { w = you, at = 1, why = "love" }; D.step(clock); H.expect(m1.trek == nil, "you take them along: they do not go there"); m1.party = nil
    -- you have seen where they live
    H.expect(D.home(you, ga) ~= nil, "(known)"); for _, r in ipairs({ m1, m2 }) do for _, f in pairs(r.met or {}) do f.h = nil end end; H.expect(D.home(you, ga) == nil, "(not any more)")
    A[1].x, A[1].y = 400, 100; RT.bodies[A[1].id] = { getX = function() return 401 end, getY = function() return 101 end, getZ = function() return 0 end }
    HN.Meet.face(A[1], you, now); D.look({ getX = function() return 395 end, getY = function() return 100 end }); H.expect(D.home(you, ga) ~= nil, "you saw one of them at their door: now you know"); RT.bodies[A[1].id] = nil

    HN.now, Go.go, HN.Places.standBeside, HN.Meal.start, HN.Meal.stop, HN.Walk.halt = realNow, realGo, realStand, realMeal, realStop, realHalt
    nothingFailed({ "group", "commons", "envoy", "barter", "war", "deal", "zone" })
    farLand = nil
    B.giveUp("b1"); ScriptManager = sm
    HN.removeAll()
end

do
    local ok, err = pcall(groupsG1)
    H.expect(ok, "groups G1 ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsG1b)
    H.expect(ok, "groups G1 (splitting and joining) ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsG2)
    H.expect(ok, "groups G2 (the stores) ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsG4)
    H.expect(ok, "groups G4 (diplomacy) ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsG5)
    H.expect(ok, "groups G5 (trade) ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsG6)
    H.expect(ok, "groups G6 (warfare) ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsReview)
    H.expect(ok, "the review's checks ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsG7)
    H.expect(ok, "groups G7 (the self-test) ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsDeal)
    H.expect(ok, "dealing with groups ran to the end (" .. tostring(err) .. ")")
    ok, err = pcall(groupsMonth)
    H.expect(ok, "the made-up month ran to the end (" .. tostring(err) .. ")")
end

H.done()
