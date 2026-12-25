-- tests/test_squads.lua: squads in a fight (tactics-plan.md, T6 on), in a small world where people and
-- the dead really walk (tests/squad_world.lua). Run from the HumanNature folder:
--   lua5.1 tests/test_squads.lua            all of it
--   lua5.1 tests/test_squads.lua back lure  only these (several can run at once, each its own)
-- HN_LUA: another media/lua folder, for break-it checks (tools/mutate.sh NAME FILE OLD NEW tests/test_squads.lua).
local W = dofile("tests/squad_world.lua")
local H, G = W.H, W.G
local only = {}
for i = 1, #arg do only[arg[i]] = true end
local expect = H.expect
local function sound(HN, but)
    local wrong = nil
    for k in pairs(HN.disabled) do if k ~= but then wrong = (wrong and wrong .. ", " or "") .. k end end
    expect(wrong == nil, "nothing failed along the way (" .. tostring(wrong) .. ")")
end
local function count(l, f) local n = 0 for _, p in ipairs(l) do if f(p) then n = n + 1 end end return n end
local function inPlan(p) return p.st.part ~= nil and p.st.part.k == "back" end

local T = {}

---------------------------------------------------------------------------
-- backing off in turns
---------------------------------------------------------------------------
-- four with you, walking east; then n of the dead ahead of them
local function meetThem(seed, n, o)
    o = o or {}
    local HN = W.fresh(seed)
    if o.set then o.set(HN) end
    local l = {}
    for i = 1, 4 do l[i] = W.person{ x = 1000.5 - i, y = 1000.5 + HN.mod(i, 2), with = W.you, old = o.old ~= false, pe = o.pe, item = o.items and o.items[i] } end
    if o.old ~= false then W.befriend() end
    W.you.vx, W.you.vy = 1.5, 0
    W.run(4)
    W.you.vx = nil
    for i = 1, n do W.zombie(W.you.x + 9 + HN.mod(i, 3), W.you.y - n / 2 + i, l[HN.mod(i, 4) + 1]) end
    return HN, l
end

T.back = function()
    -- once through, looked at closely
    local HN, l = meetThem(1, 10)
    local B = HN.Back
    W.you.backs = true
    local went, held, both, swapped, last, stood = false, false, false, 0, nil, true
    W.run(3, function() return B.plans[W.key] ~= nil end)
    local b = B.plans[W.key]
    expect(b ~= nil, "ten of the dead for five of them: somebody calls it, and they back off together")
    expect(W.heard("fallback") ~= nil, "out loud")
    local x0 = {}
    for i, p in ipairs(l) do x0[i] = p.s.x end
    W.you.vx, W.you.vy = -1.4, 0
    W.run(16, function()
        local go, hold = 0, 0
        for _, p in ipairs(l) do
            if inPlan(p) then
                local moving = p.rec.goalX ~= nil and p.st.backing == nil
                if p.st.part.role == "go" and not p.st.part.there then go = go + 1 elseif not moving then hold = hold + 1 if not p.st.stand then stood = false end end
            end
        end
        if go > 0 and hold > 0 then both = true end
        local q = B.plans[W.key]
        if q ~= nil then if last ~= nil and q.goes ~= last then swapped = swapped + 1 end last = q.goes end
    end)
    expect(both, "some go while the others hold")
    expect(stood, "whoever holds has their weapon up")
    expect(swapped >= 2, "and they change over (" .. swapped .. " times)")
    local back = count(l, function(p) return p.s.x < 1000 end)
    expect(back >= 3, "they are getting somewhere (" .. back .. " of 4 behind where they stood)")
    expect(W.living() == 4, "nobody is lost")
    sound(HN)

    -- against the same fights without it: they stay together, and fewer are hurt
    local with, without = { 0, 0 }, { 0, 0 }
    for seed = 1, 5 do
        for k = 1, 2 do
            local H2, m = meetThem(seed, 9 + HN.mod(seed, 3), { set = function(h) h.Back.ON = k == 1 h.Lure.ON = false end })
            W.run(3) W.you.vx, W.you.vy, W.you.backs = -1.4, 0, true W.run(22)
            local t, w = W.tally(m), k == 1 and with or without
            w[1], w[2] = w[1] + t.spread, w[2] + W.wounds(m) + (4 - t.living) * 5
            if H2.Back.count.plans > 0 and k == 2 then expect(false, "(switched off it is off)") end
        end
    end
    expect(with[1] < without[1] * 0.7, "five fights with and without: they keep together (" .. math.floor(with[1] / 5) .. " tiles from their middle, against " .. math.floor(without[1] / 5) .. ")")
    expect(with[2] < without[2], "and fewer are hurt (" .. with[2] .. " against " .. without[2] .. ")")

    -- a few: they stand, as before
    HN, l = meetThem(2, 3)
    W.run(20)
    expect(HN.Back.count.plans == 0 and W.left() <= 1, "three of the dead: nobody goes anywhere (" .. W.left() .. " left)")

    -- you run: so does everybody
    HN, l = meetThem(3, 10)
    W.run(4, function() return HN.Back.plans[W.key] ~= nil end)
    W.you.vx, W.you.vy, W.you.runs, W.you.backs = -3.5, 0, true, nil
    W.run(1.5)
    expect(HN.Back.plans[W.key] == nil and count(l, inPlan) == 0, "you run: no more turns, they are off after you")

    -- a man with nothing in his hands does not hold
    HN, l = meetThem(4, 10, { items = { false } })
    W.run(4, function() return HN.Back.plans[W.key] ~= nil end)
    W.run(1)
    local held2 = false
    W.you.vx, W.you.backs = -1.4, true
    W.run(12, function() if inPlan(l[1]) and l[1].st.part.role == "hold" and l[1].st.part.want == "hold" and HN.now() > l[1].st.part.wantAt then held2 = true end end)
    expect(not held2, "whoever has no weapon goes with both halves, and holds with neither")

    -- the timid
    HN, l = meetThem(5, 11, { old = false, pe = { nerve = 12, loyalty = 20 } })
    W.run(14)
    expect(HN.Back.count.turns <= 3, "strangers without nerve: it comes to nothing much (" .. HN.Back.count.turns .. " turns)")
    expect(count(l, function(p) return p.st.part ~= nil and HN.Back.plans[W.key] == nil end) == 0, "and nobody is left with half a plan")

    -- far too many
    HN, l = meetThem(6, 40, { set = function(h) h.Lure.ON = false end })
    W.run(5)
    expect(HN.Back.plans[W.key] == nil, "forty: nobody takes turns with that")

    -- you stay: they wait for you, not at the far end of town
    HN, l = meetThem(7, 9)
    W.run(6, function() return HN.Back.plans[W.key] ~= nil end)
    for _, z in ipairs(W.dead) do z.v = 0.75 end -- (slower now: there is time)
    local far = 0
    W.run(16, function() for _, p in ipairs(l) do if inPlan(p) then far = math.max(far, W.away(p, W.you)) end end end)
    expect(far <= HN.Back.LEASH + 4, "you stay where you are: they do not go off without you (" .. math.floor(far) .. " tiles)")
    expect(HN.Back.count.plans >= 1 and W.heard("fallcome") ~= nil, "they call you")

    -- a wall behind them: another way, or no plan, but no walking into it
    HN = W.fresh(8)
    l = {}
    for i = 1, 4 do l[i] = W.person{ x = 1000.5 - i, y = 1000.5 + HN.mod(i, 2), with = W.you, old = true } end
    W.befriend()
    for y = 985, 1016 do G.wall(994, y, 995, y) end
    W.you.vx, W.you.vy = 1.5, 0 W.run(4) W.you.vx = nil
    for i = 1, 10 do W.zombie(W.you.x + 9, W.you.y - 5 + i, l[HN.mod(i, 4) + 1]) end
    W.run(16)
    expect(W.living() == 4, "a long wall behind them: all of them live")
    sound(HN)

    -- led by one of them
    HN = W.fresh(9)
    W.you.x, W.you.y = 1040, 1060
    local a = W.person{ x = 1000.5, y = 1000.5, pe = { ambition = 80, nerve = 75 } }
    l = { a }
    for i = 1, 3 do l[i + 1] = W.person{ x = 1000.5 - i, y = 1000.5 + HN.mod(i, 2), with = a, old = true } end
    W.befriend()
    HN.Walk.go(a.body, a.rec, a.st, 1008, 1000, 0)
    W.run(4)
    for i = 1, 9 do W.zombie(a.s.x + 9, a.s.y - 5 + i, l[HN.mod(i, 4) + 1]) end
    W.run(5, function() return HN.Back.plans[a.id] ~= nil end)
    expect(HN.Back.plans[a.id] ~= nil, "a survivor in front: the same")
    W.run(20)
    expect(W.living() == 4, "all of them live")
    sound(HN)
    -- one of them parts with the others in the middle of it
    HN, l = meetThem(1, 10)
    W.run(4, function() return HN.Back.plans[W.key] ~= nil end)
    HN.Party.leave(l[1].rec, "test", true)
    W.run(1.5)
    expect(l[1].st.part == nil and (HN.Back.plans[W.key] == nil or HN.Back.plans[W.key].half[l[1].id] == nil), "one parts with you half way: no part in it any more")
    sound(HN)
end

---------------------------------------------------------------------------
-- on the ground
---------------------------------------------------------------------------
T.down = function()
    local HN = W.fresh(1)
    local l = {}
    for i = 1, 3 do l[i] = W.person{ x = 1000.5 - i * 2, y = 1000.5, with = W.you, old = true } end
    W.befriend()
    W.you.vx, W.you.vy = 1.5, 0 W.run(3) W.you.vx = nil W.run(1)
    -- alone he lies about two seconds and a half
    local function down(p) HN.Bump.fall(p.body, p.rec, p.st, "knockback", "falls", "a test") end
    down(l[3])
    local t0 = W.time
    l[1].s.x, l[1].s.y, l[2].s.x, l[2].s.y = l[3].s.x + 9, l[3].s.y, l[3].s.x + 9, l[3].s.y + 2
    W.you.x = l[3].s.x + 11
    W.run(8, function() return l[3].st.down == nil end)
    local alone = W.time - t0
    W.run(2)
    down(l[3])
    l[1].s.x, l[1].s.y = l[3].s.x + 1, l[3].s.y
    local z = W.zombie(l[3].s.x + 12, l[3].s.y, W.you) -- (one about: HN_Stand looks)
    t0 = W.time
    W.run(8, function() return l[3].st.down == nil end)
    local helped = W.time - t0
    expect(helped < alone - 0.5 and HN.Stand.count.ups == 1, "a friend beside them: up sooner (" .. math.floor(helped * 10) / 10 .. " s, alone " .. math.floor(alone * 10) / 10 .. ")")
    expect(W.heard("getup") ~= nil, "with a word")
    sound(HN)
    -- one lies there, two on them; and one after somebody who stands, nearer to the friend
    HN = W.fresh(2)
    l = {}
    for i = 1, 3 do l[i] = W.person{ x = 1000.5, y = 1000.5 - i * 2, with = W.you, old = true } end
    W.befriend()
    W.you.vx, W.you.vy = 1.5, 0 W.run(3) W.you.vx = nil W.run(1.5)
    l[1].s.x, l[1].s.y, l[2].s.x, l[2].s.y, l[3].s.x, l[3].s.y = 1000.5, 1000.5, 1005.5, 1000.5, 1000.5, 996.5
    W.you.x, W.you.y = 1000.5, 998.5
    down(l[1])
    local a, b, c = W.zombie(1002, 1002.5, l[1]), W.zombie(999, 1002.6, l[1]), W.zombie(1004.5, 1004.2, W.you)
    local first = nil
    W.run(3.5, function() local o = l[2].st.part if o ~= nil and first == nil then first = o end end)
    expect(first ~= nil and (first.z == a.o or first.z == b.o or first.k == "cover" and first.id == l[1].id), "somebody on the ground comes before somebody on their feet")
    W.run(14)
    expect(HN.Store.get(l[1].id) ~= nil, "and lives")
    sound(HN)
    -- you, too
    HN = W.fresh(3)
    l = {}
    for i = 1, 2 do l[i] = W.person{ x = 1000.5 - i * 2, y = 1000.5, with = W.you, old = true } end
    W.befriend()
    W.you.vx, W.you.vy = 1.5, 0 W.run(3) W.you.vx = nil W.run(1)
    W.you.x = l[1].s.x + 9.5
    W.you.down = true
    W.zombie(W.you.x + 2, W.you.y, W.you)
    W.run(2)
    expect(count(l, function(p) return p.st.part ~= nil end) >= 1, "you lie there: they come from further off than they would otherwise")
    sound(HN)
end

---------------------------------------------------------------------------
-- a place to meet
---------------------------------------------------------------------------
-- (joining the night's work; seen in game) told to wait just as you walk off again
T.waits = function()
    local worst = 0
    for seed = 1, 8 do
        local HN = W.fresh(seed)
        local a = W.person{ x = 998.5, y = 1000.5, with = W.you, old = true }
        W.befriend()
        W.you.vx, W.you.vy = 1.6, 0
        W.run(3 + seed * 0.13) -- (they are asked at another moment of their second each time)
        local x, y = a.s.x, a.s.y
        HN.Party.stay(a.rec, x, y, 0)
        W.run(2.5)
        worst = math.max(worst, math.sqrt((a.s.x - x) ^ 2 + (a.s.y - y) ^ 2))
        if seed == 8 then sound(HN) end
    end
    expect(worst < 1.5, "asked to wait while you walk on: they stop there and then (" .. math.floor(worst * 10) / 10 .. " tiles at most)")
end
T.rally = function()
    local HN = W.fresh(1)
    local R = HN.Rally
    local l = {}
    for i = 1, 3 do l[i] = W.person{ x = 1000.5 - i, y = 1000.5, with = W.you, old = true } end
    W.befriend()
    W.you.vx, W.you.vy = 1.5, 0 W.run(3) W.you.vx = nil
    l[3].s.x = l[3].s.x - 40 -- (too far off to hear it, and told to stay there)
    HN.Party.stay(l[3].rec, l[3].s.x, l[3].s.y, 0)
    W.run(20, function() return l[1].rec.party.meet ~= nil end)
    local p = l[1].rec.party.meet
    expect(p ~= nil and l[2].rec.party.meet ~= nil and W.heard("meethere") ~= nil, "at a quiet halt somebody says where to meet")
    expect(R.count.agreed == 1, "once")
    local far3 = l[3].rec.party.meet
    expect(far3 == nil, "whoever is out of earshot does not know it")
    W.run(30)
    expect(R.count.agreed == 1, "not again at the same place")
    if p == nil then return end
    -- one gets lost
    local a = l[1]
    a.s.x, a.s.y = 1030.5, 1020.5
    a.rec.party.lost = HN.Places.now() HN.Goals.news(a.id)
    a.st.pk, a.st.pd = nil, nil
    W.you.x, W.you.y = 1048.5, 975.5
    l[2].s.x, l[2].s.y = 1047.5, 975.5
    l[3].s.x, l[3].s.y = 1046.5, 975.5
    a.st.ppl = {}
    W.run(45, function() return a.st.rally ~= nil end)
    expect(a.st.rally ~= nil and math.abs(a.s.x - p.x) < 5 and math.abs(a.s.y - p.y) < 5, "lost: they go to the place, and wait there (" .. math.floor(a.s.x) .. "," .. math.floor(a.s.y) .. ")")
    expect(W.heard("meetwait", a.id) ~= nil, "and say so")
    W.run(10)
    expect(math.abs(a.s.x - p.x) < 5, "they stay")
    -- you come back
    W.you.x, W.you.y = p.x + 5.5, p.y + 0.5
    a.s.fwd = { 1, 0 }
    W.run(12, function() return a.rec.party.lost == nil end)
    expect(a.rec.party ~= nil and a.rec.party.lost == nil, "you come back there: together again")
    W.run(2)
    expect(a.st.goal == nil or a.st.goal.name ~= "regroup", "and nothing is left of the waiting")
    -- nobody comes
    a.rec.party.lost = HN.Places.now() HN.Goals.news(a.id)
    W.you.x, W.you.y = 1048.5, 975.5
    a.st.pk, a.st.pd = nil, nil
    W.run(20, function() return a.st.rally ~= nil end)
    worldHours = worldHours + 6 HN.Goals.news(a.id)
    W.run(8)
    expect(a.rec.party == nil or a.rec.party.meet.no ~= nil, "six hours and nobody comes: they give it up")
    sound(HN)
    -- a survivor who leads
    HN = W.fresh(2)
    W.you.x, W.you.y = 1040, 1055
    local b = W.person{ x = 1000.5, y = 1000.5, pe = { ambition = 80 } }
    local c = W.person{ x = 999.5, y = 1000.5, with = b, old = true }
    W.befriend()
    HN.Walk.go(b.body, b.rec, b.st, 1006, 1000, 0)
    W.run(24, function() return b.rec.meet ~= nil end)
    expect(b.rec.meet ~= nil and c.rec.party.meet ~= nil and b.rec.meet ~= c.rec.party.meet, "a survivor who leads says it too, and both know it, each for themselves")
    if b.rec.meet ~= nil and c.rec.party.meet ~= nil then
        c.rec.party.lost = HN.Places.now()
        b.s.x, b.s.y, c.s.x, c.s.y = 1045.5, 1000.5, 1000.5, 1045.5
        c.st.ppl, b.st.ppl = {}, {}
        HN.Goals.news(b.id) HN.Goals.news(c.id)
        W.run(50, function() return c.rec.party ~= nil and c.rec.party.lost == nil end)
        expect(c.rec.party ~= nil and c.rec.party.lost == nil, "they lose each other: both go there, and find each other")
    end
    sound(HN)
    -- saved and loaded: nothing that a save can't hold
    local ok = true
    local function plain(v) if type(v) == "table" then if H.is_java(v) then ok = false end for _, x in pairs(v) do if type(x) == "table" and not H.is_java(x) then plain(x) elseif H.is_java(x) or type(x) == "function" then ok = false end end end end
    plain(b.rec) plain(c.rec)
    expect(ok, "it can be saved")
end

---------------------------------------------------------------------------
-- drawing them off
---------------------------------------------------------------------------
T.lure = function()
    local function trap(seed, n, o)
        local HN, l = meetThem(seed, n, { pe = o.pe, set = o.set, old = o.old })
        if o.hurt then for _, i in ipairs({ 14, 15 }) do HN.Health.wound(l[4].rec, i, "dw") end HN.Health.setPartHealth(l[4].rec, 14, 20) end
        return HN, l
    end
    local HN, l = trap(1, 24, { pe = { nerve = 85, kindness = 85 } })
    local L = nil
    W.run(6, function() for _, x in pairs(HN.Lure.on) do L = x end return L ~= nil end)
    expect(L ~= nil and W.heard("drawoff") ~= nil, "far too many, and one with a heart and nerve: they draw them off")
    if L ~= nil then
        local p = nil
        for _, q in ipairs(l) do if q.id == L.id then p = q end end
        local x0, y0, most, mine = p.s.x, p.s.y, 0, 0
        W.run(30, function()
            most = math.max(most, math.sqrt(HN.dist2(p.s.x, p.s.y, x0, y0)))
            local n = 0
            for _, z in ipairs(W.dead) do if z.target == p then n = n + 1 end end
            mine = math.max(mine, n)
            return HN.Lure.on[p.id] == nil
        end)
        expect(HN.Lure.count.turned >= 3 and mine > 6, "the dead turn after them (" .. mine .. ", six were theirs to begin with)")
        expect(most > 15, "away from the others (" .. math.floor(most) .. " tiles)")
        expect(count(l, function(q) return q.st.part ~= nil and q.st.part.k == "lure" end) <= 1, "one does it, not all of them")
        W.run(5)
        expect(p.st.part == nil or p.st.part.k ~= "lure" or HN.Lure.on[p.id] ~= nil, "nothing is left over when it is done")
    end
    sound(HN)
    -- eight, which they could back off from; but one of them can hardly walk
    HN, l = trap(4, 11, { pe = { nerve = 85, kindness = 85 }, hurt = true })
    W.you.backs = true
    W.run(3) W.you.vx = -1.4
    W.run(12)
    expect(HN.Lure.count.offers == 1, "one of them can hardly walk: somebody draws them off, though they are not that many (" .. HN.Lure.count.offers .. ")")
    expect(HN.Back.count.plans >= 1, "and the others back off meanwhile")
    sound(HN)
    HN, l = trap(2, 24, { pe = { nerve = 30, kindness = 30, loyalty = 30 }, old = false })
    W.run(8)
    expect(HN.Lure.count.offers == 0, "ordinary shaky people do not")
    HN, l = trap(3, 3, { pe = { nerve = 85, kindness = 85 } })
    W.run(8)
    expect(HN.Lure.count.offers == 0, "nor does anybody for three of them")
    -- not off a player: the game runs that chase
    local z = W.zombie(1005, 1005, W.you)
    z.o:setTarget(W.player)
    expect(HN.Chase.turn(z.o, l[1].rec, HN.now(), 1, 1, 0) == false and z.s.target == W.player, "one that is after you stays after you")
    sound(HN)
end

---------------------------------------------------------------------------
-- against people
---------------------------------------------------------------------------
-- people who are together: the first leads
local function band(list)
    local l = {}
    for i, o in ipairs(list) do
        if i > 1 then o.with, o.old = l[1], true end
        l[i] = W.person(o)
    end
    for _, a in ipairs(l) do for _, b in ipairs(l) do if a ~= b then for _ = 1, 3 do W.HN.Grudge.deed(a.rec, b.id, "saved") end end end end
    return l
end
local function look(l, x) for _, p in ipairs(l) do p.s.fwd = { x, 0 } end end
local function at(a, b, began) W.HN.Feud.fightOn(a.body, a.rec, a.st, b.id, "a test", W.HN.now(), { began = began }) end
local function stumps(l) for _, w in ipairs(l) do for k = 0, 1 do G.wall(w[1], w[2] + k, w[1] + 1, w[2] + k) end end end
local function far(p, q) return math.sqrt(W.HN.dist2(p.s.x, p.s.y, q.s.x, q.s.y)) end
local BRAVE = { nerve = 95, temper = 60 }

T.guns = function()
    -- two with pistols, stumps of wall about
    local HN = W.fresh(1)
    local K = HN.Skirmish
    W.you.x, W.you.y = 1010, 1045
    stumps({ { 1001, 1003 }, { 1002, 996 }, { 1013, 1003 }, { 1012, 996 } })
    local a, b = W.person{ x = 1000.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }, W.person{ x = 1014.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3)
    at(a, b, true) at(b, a)
    local hid, open9, shotsIn, shotsOut, loads = 0, 0, 0, 0, 0
    local last = { [a] = nil, [b] = nil }
    W.run(35, function()
        for _, p in ipairs({ a, b }) do
            local o = p == a and b or a
            local c = p.st.cov
            if c ~= nil and c.phase == "in" then
                hid = hid + 1
                if not c.car and not W.blocked(o.s.x, o.s.y, p.s.x, p.s.y) then open9 = open9 + 1 end
            end
            if p.st.shotAt ~= last[p] then
                last[p] = p.st.shotAt
                if c ~= nil and (c.phase == "in" or c.phase == "to" and c.shots == nil) then shotsIn = shotsIn + 1 else shotsOut = shotsOut + 1 end
            end
        end
        return HN.Store.get(a.id) == nil or HN.Store.get(b.id) == nil
    end)
    expect(K.count.cover >= 2 and hid > 10, "two with pistols: they get behind something (" .. hid .. " quarter seconds down)")
    expect(open9 <= hid * 0.35, "and are out of each other's sight there (" .. open9 .. " of them seen)")
    expect(K.count.out >= 1 and shotsOut >= 2 and shotsIn == 0, "they step out to shoot, and do not shoot at the wall (" .. shotsOut .. " shots, " .. shotsIn .. " from behind)")
    sound(HN)

    -- the place itself: out of sight of where they were, and a step from where one can shoot
    HN = W.fresh(6)
    a = W.person{ x = 1000.5, y = 1000.5 }
    local found, wrong = 0, 0
    for k = 1, 14 do
        for t in pairs(G.walls) do G.walls[t] = nil end
        for i = 1, 5 do
            local x, y = 996 + HN.mod(k * 5 + i * 7, 9), 996 + HN.mod(k * 3 + i * 5, 9)
            G.wall(x, y, x + 1, y) if HN.mod(i, 2) == 0 then G.wall(x, y, x, y + 1) end
        end
        local fx, fy = 1000.5 + 11 * math.cos(k), 1000.5 + 11 * math.sin(k)
        local c = HN.Cover.find(a.body, a.rec, a.st, { { x = fx, y = fy } }, 10, HN.now())
        if c ~= nil then
            found = found + 1
            if not W.blocked(math.floor(fx) + 0.5, math.floor(fy) + 0.5, c.x, c.y) or c.px ~= nil and W.blocked(c.px, c.py, math.floor(fx) + 0.5, math.floor(fy) + 0.5) then wrong = wrong + 1 end
        end
    end
    expect(found >= 8 and wrong == 0, "fourteen yards with walls: a place in " .. found .. " of them, all out of sight and with a clear step to one side (" .. wrong .. " not)")

    -- loading: not in the open
    HN = W.fresh(2)
    W.you.x, W.you.y = 1010, 1045
    stumps({ { 1001, 1002 }, { 1013, 1003 } })
    a, b = W.person{ x = 1000.5, y = 1000.5, gun = "Base.Pistol", rounds = 2, pe = BRAVE }, W.person{ x = 1012.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3) at(a, b, true) at(b, a)
    local openLoad, load = 0, 0
    W.run(30, function()
        if a.st.gun ~= nil and a.st.gun.doing ~= "rack" then
            load = load + 1
            if a.st.down == nil and not W.blocked(b.s.x, b.s.y, a.s.x, a.s.y) then openLoad = openLoad + 1 end
        end
    end)
    expect(load > 0 and openLoad <= load * 0.5, "the magazine is empty: they load behind the wall (" .. openLoad .. " of " .. load .. " looks in the open)")
    sound(HN)

    -- nothing to hide behind: the fight goes on as ever
    HN = W.fresh(3)
    W.you.x, W.you.y = 1010, 1045
    a, b = W.person{ x = 1000.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }, W.person{ x = 1011.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3) at(a, b, true) at(b, a)
    W.run(8)
    expect(a.st.shotAt ~= nil and b.st.shotAt ~= nil and a.st.cov == nil, "open ground: they stand and shoot")
    sound(HN)

    -- a car
    HN = W.fresh(4)
    W.you.x, W.you.y = 1010, 1045
    for x = 1001, 1002 do for y = 1002, 1005 do cars[G.key(x, y, 0)] = true G.solids[G.key(x, y, 0)] = true end end
    a, b = W.person{ x = 1000.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }, W.person{ x = 1012.5, y = 1002.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3) at(a, b, true) at(b, a)
    local car = false
    W.run(20, function() if a.st.cov ~= nil and a.st.cov.car and a.st.cov.phase ~= "to" then car = true end end)
    expect(car, "a car will do, when there is nothing better")
    local stopped = 0
    a.s.x, a.s.y = 1000.5, 1003.5
    for _ = 1, 200 do if HN.Gun.stopHook(b.body, a.body) ~= nil then stopped = stopped + 1 end end
    expect(stopped > 60 and stopped < 140, "about half the shots at them hit the car (" .. stopped .. " of 200)")
    a.s.x = 1008.5
    expect(HN.Gun.stopHook(b.body, a.body) == nil, "(none when it is not in between)")
    sound(HN)

    -- a gun, and somebody at them with a bat
    HN = W.fresh(5)
    W.you.x, W.you.y = 1010, 1045
    a, b = W.person{ x = 1000.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }, W.person{ x = 1006.5, y = 1000.5, pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(2)
    HN.Skills.level = HN.Skills.level
    at(a, b, true) at(b, a) b.st.feud.rush = true
    local least = 99
    W.run(9, function() least = math.min(least, far(a, b)) return a.st.kite ~= nil and a.st.kite.n >= 2 end)
    expect(HN.Skirmish.count.kites >= 1, "a bat comes at a gun: the one with the gun keeps away from it (" .. HN.Skirmish.count.kites .. " times)")
    W.run(20)
    expect(HN.Skirmish.count.kites <= 6, "not for ever")
    sound(HN)
end

T.bats = function()
    -- a bat against a gun, across the open
    local function charge(seed, pe, walls)
        local HN = W.fresh(seed)
        W.you.x, W.you.y = 1010, 1045
        if walls then stumps(walls) end
        local a, b = W.person{ x = 1000.5, y = 1000.5, pe = pe }, W.person{ x = 1012.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
        look({ a }, 1) look({ b }, -1)
        W.run(2) at(b, a, true) at(a, b)
        W.run(1)
        local straight = false
        W.run(6, function() if a.rec.goalX ~= nil and math.abs(a.rec.goalX - math.floor(b.s.x)) <= 1 and math.abs(a.rec.goalY - math.floor(b.s.y)) <= 1 and a.st.feud ~= nil and a.st.feud.mode == "fight" and far(a, b) > 5 then straight = true end end)
        return HN, a, b, straight
    end
    local n = 0
    for seed = 1, 4 do local _, _, _, s = charge(seed, { nerve = 45, temper = 45 }) if s then n = n + 1 end end
    expect(n <= 1, "a bat against a gun, open ground between: ordinary people do not run at it (" .. n .. " of 4 did)")
    local HN, a, b, s = charge(5, { nerve = 100, temper = 100 })
    n = 0
    for seed = 5, 8 do local _, _, _, s2 = charge(seed, { nerve = 100, temper = 100 }) if s2 then n = n + 1 end end
    expect(n >= 1, "the reckless may (" .. n .. " of 4 did)")
    HN, a, b, s = charge(9, { nerve = 70, temper = 50 }, { { 1004, 1002 }, { 1007, 998 }, { 1010, 1002 } })
    expect(HN.Skirmish.count.cover >= 1 or a.st.feud == nil or a.st.feud.mode == "away", "walls on the way: from one to the next, or out of it")
    sound(HN)

    -- five on one: two at a time
    HN = W.fresh(1)
    W.you.x, W.you.y = 1010, 1045
    local l = band({ { x = 1000.5, y = 1000.5, pe = BRAVE }, { x = 999.5, y = 1002.5, pe = BRAVE }, { x = 999.5, y = 998.5, pe = BRAVE }, { x = 998.5, y = 1001.5, pe = BRAVE }, { x = 998.5, y = 999.5, pe = BRAVE } })
    b = W.person{ x = 1006.5, y = 1000.5, pe = BRAVE }
    look(l, 1) look({ b }, -1)
    W.run(2)
    for i, p in ipairs(l) do at(p, b, i == 1) end
    at(b, l[1])
    local most, sum, k, ring = 0, 0, 0, 0
    W.run(12, function()
        if HN.Store.get(b.id) == nil or b.st.down ~= nil then return end
        local c = 0
        for _, p in ipairs(l) do local d = far(p, b) if d < 1.7 then c = c + 1 elseif d > 2.6 and d < 5.2 and p.st.ring ~= nil then ring = ring + 1 end end
        if W.time > 6 then most, sum, k = math.max(most, c), sum + c, k + 1 end
    end)
    expect(k > 0 and sum / k <= 3 and ring > 10, "five with bats at one: about two are at him, the others stand round (" .. math.floor(sum / math.max(1, k) * 10) / 10 .. " on average, " .. most .. " at the most)")
    sound(HN)
end

T.breaking = function()
    local HN = W.fresh(1)
    local K = HN.Skirmish
    W.you.x, W.you.y = 1010, 1045
    local steady, shaky = W.person{ x = 1000.5, y = 1000.5, pe = { nerve = 90 } }, W.person{ x = 1000.5, y = 1004.5, pe = { nerve = 15 } }
    local now = HN.now()
    for _ = 1, 3 do K.shock(steady.rec, steady.st, "near", now) K.shock(shaky.rec, shaky.st, "near", now) end
    expect(K.shaken(shaky.st, now) > K.shaken(steady.st, now) * 1.5, "three shots close by: it wears more on the shaky one (" .. math.floor(K.shaken(shaky.st, now)) .. " and " .. math.floor(K.shaken(steady.st, now)) .. ")")
    expect(K.shaken(shaky.st, now + 10000) < K.shaken(shaky.st, now) - 20, "it fades")
    expect(shaky.st.panic > 0 and K.underFire(shaky.st, now) and not K.underFire(shaky.st, now + 7000), "they are frightened, and under fire for a while")

    -- the same fight, somebody dies beside them: who leaves?
    local left = {}
    for _, nerve in ipairs({ 90, 20 }) do
        local gone = 0
        for seed = 1, 6 do
            HN = W.fresh(seed)
            W.you.x, W.you.y = 1010, 1045
            local l = band({ { x = 1000.5, y = 1000.5, pe = { nerve = nerve } }, { x = 1000.5, y = 1002.5, pe = { nerve = nerve } }, { x = 1000.5, y = 998.5, pe = { nerve = nerve } } })
            local b = W.person{ x = 1007.5, y = 1000.5, pe = { nerve = 60 } }
            look(l, 1) look({ b }, -1)
            W.run(2.5)
            for i, p in ipairs(l) do at(p, b, i == 1) end
            W.run(1.5)
            if l[3].rec ~= nil and HN.Store.get(l[3].id) ~= nil then HN.RT.die(l[3].rec, "a test") end
            W.run(2)
            gone = gone + count({ l[1], l[2] }, function(p) return p.st.feud == nil or p.st.feud.mode == "away" end)
        end
        left[nerve] = gone
    end
    expect(left[20] > left[90], "a friend dies beside them: the shaky run, the steady mostly stay (" .. left[20] .. " and " .. left[90] .. " of 12)")

    -- one of theirs is down: the others go on with his friends
    HN = W.fresh(3)
    W.you.x, W.you.y = 1010, 1045
    for _, id in ipairs({}) do end
    local A = band({ { x = 1000.5, y = 1000.5, pe = BRAVE }, { x = 1000.5, y = 1002.5, pe = BRAVE } })
    local B = band({ { x = 1005.5, y = 1000.5, pe = BRAVE }, { x = 1005.5, y = 1002.5, pe = BRAVE } })
    look(A, 1) look(B, -1)
    for _, p in ipairs(W.folk) do HN.Feud.testing[p.id] = true end
    W.run(2)
    at(A[1], B[1], true) at(A[2], B[1]) at(B[2], A[1])
    HN.Bump.fall(B[1].body, B[1].rec, B[1].st, "knockback", "falls", "a test")
    W.run(1.5)
    expect(A[1].st.feud ~= nil and A[1].st.feud.w == B[2].id or A[2].st.feud ~= nil and A[2].st.feud.w == B[2].id, "one of theirs is on the ground, the other still at it: on to that one")
    -- a friend in a fight: they do not walk off because of the noise, and they join
    expect(HN.Skirmish.mateFights(A[1].rec, A[1].st, HN.now()) == (A[2].st.feud ~= nil and A[2].st.feud.mode == "fight"), "they know whether friends are at it")
    sound(HN)

    -- going round
    HN = W.fresh(4)
    W.you.x, W.you.y = 1010, 1045
    stumps({ { 1001, 1002 }, { 1012, 1002 }, { 1004, 1007 }, { 1008, 1007 } })
    A = band({ { x = 1000.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }, { x = 999.5, y = 1003.5, gun = "Base.Pistol", pe = BRAVE }, { x = 999.5, y = 998.5, gun = "Base.Pistol", pe = BRAVE } })
    local b = W.person{ x = 1013.5, y = 1001.5, gun = "Base.Pistol", pe = BRAVE }
    look(A, 1) look({ b }, -1)
    W.run(2)
    HN.Gun.PATIENCE = 2 -- (or they would wait for a better shot for ever)
    HN.Gun.chance = function() return -1 end -- (nobody hits anything: it drags on)
    for i, p in ipairs(A) do at(p, b, i == 1) end
    at(b, A[1])
    local who, side = nil, 0
    W.run(40, function()
        for _, p in ipairs(A) do if p.st.goRound ~= nil then who = p end end
        if who ~= nil then
            local dx, dy = b.s.x - (A[1] == who and A[2] or A[1]).s.x, b.s.y - (A[1] == who and A[2] or A[1]).s.y
            local l = math.sqrt(dx * dx + dy * dy)
            side = math.max(side, math.abs(((who.s.x - b.s.x) * -dy + (who.s.y - b.s.y) * dx) / l))
        end
    end)
    expect(who ~= nil and HN.Skirmish.count.rounds >= 1, "three at one, all behind something, and it drags on: somebody goes round")
    expect(side > 4.5, "out to the side of him (" .. math.floor(side * 10) / 10 .. " tiles)")
    expect(count(A, function(p) return p.st.goRound ~= nil end) <= 1, "one, not all")
    sound(HN)
end

T.yours = function()
    -- a hostile one with a gun, and you with one
    local HN = W.fresh(1)
    stumps({ { 1012, 1002 }, { 1013, 997 } })
    local b = W.person{ x = 1013.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ b }, -1)
    playerHand = instanceItem("Base.Pistol") playerAiming = true
    playerHand:setCurrentAmmoCount(10)
    HN.Defend.testAim = nil
    W.you.fx, W.you.fy = 1, 0
    W.run(3)
    b.st.foe = { who = W.key, at = HN.now(), hostile = true, armed = true }
    local hid = 0
    W.run(20, function() if b.st.cov ~= nil and b.st.cov.phase == "in" then hid = hid + 1 end end)
    expect(hid >= 4, "one who fights you with a gun takes cover from yours as well (" .. hid .. ")")
    expect(b.st.shotAt ~= nil, "and shoots back")
    sound(HN)
    -- defending themselves, behind a wall: not "you have backed off" three seconds later
    HN = W.fresh(2)
    b = W.person{ x = 1010.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ b }, -1)
    W.run(3)
    HN.Grudge.add(b.rec, W.key, 60, nil, { k = "struck", what = "a blow" })
    b.st.foe = { who = W.key, at = HN.now(), armed = true }
    b.st.under = HN.now()
    W.run(4)
    expect(b.st.foe ~= nil, "shot at from ten tiles: you have not backed off")
    b.st.under = nil
    playerAiming = false
    W.run(12)
    expect(b.st.foe == nil, "no more of that: it is over, as ever")
    playerHand, playerAiming = nil, nil
    sound(HN)
end

---------------------------------------------------------------------------
-- reading them, and answering
---------------------------------------------------------------------------
-- three with pistols in a yard with walls against somebody ahead of them; o.more(i) = more of theirs
local function stand(seed, o)
    local HN = W.fresh(seed)
    W.you.x, W.you.y = 1010, 1045
    stumps(o.walls or { { 1001, 1002 }, { 1001, 997 }, { 1013, 1001 } })
    local gun = o.bats ~= true and "Base.Pistol" or nil
    local A = band({ { x = 1000.5, y = 1000.5, gun = gun, pe = o.pe or BRAVE }, { x = 999.5, y = 1003.5, gun = gun, pe = o.pe or BRAVE }, { x = 999.5, y = 997.5, gun = gun, pe = o.pe or BRAVE } })
    local l = {}
    for i, q in ipairs(o.foes) do l[i] = { x = q[1], y = q[2], gun = q.gun ~= false and "Base.Pistol" or nil, item = q.item, pe = BRAVE } end
    local B = band(l)
    look(A, 1)
    for _, p in ipairs(B) do local dx, dy = 1000 - p.s.x, 1000 - p.s.y local d = math.sqrt(dx * dx + dy * dy) p.s.fwd = { dx / d, dy / d } end
    HN.Gun.PATIENCE = 2 -- (or they would wait for a better shot for ever)
    HN.Gun.chance = function() return -1 end -- (nobody hits: it is about what they do)
    W.run(2)
    if o.fight ~= false then
        for i, p in ipairs(A) do at(p, B[1], i == 1) end
        for _, p in ipairs(B) do at(p, A[1]) end
    end
    return HN, A, B
end
T.read = function()
    -- one of them comes round the side
    local HN, A, B = stand(1, { foes = { { 1013.5, 1000.5 }, { 1004.5, 1012.5 } } })
    B[2].st.feudHold = true
    W.run(12, function() return HN.Read.count.round > 0 end)
    expect(HN.Read.count.round == 1 and W.heard("readround") ~= nil, "one of them comes round the side: somebody sees it and says so")
    local heard = HN.Read.last ~= nil and HN.Read.last.heard or 0
    W.run(3)
    local turned = count(A, function(p) return p.st.feud ~= nil and p.st.feud.w == B[2].id end)
    expect(turned >= 1 and turned < 3, "one or two turn on that one, not all (" .. turned .. ")")
    expect(heard >= 1, "the others heard it")
    local who = HN.Store.get(HN.Read.last.id)
    expect(who.lived ~= nil and who.lived.round == 1, "it will be sooner next time")
    sound(HN)
    -- nobody can see it: nobody knows
    HN, A, B = stand(1, { foes = { { 1013.5, 1000.5 }, { 1004.5, 1012.5 } } })
    local real = HN.Meet.sees
    for _, p in ipairs(A) do p.body.CanSee = nil end
    G.wall(0, 0, 1, 0)
    for x = 990, 1012 do G.wall(x, 1007, x, 1008) end
    W.run(1)
    for _, p in ipairs(A) do if p.st.ppl ~= nil then p.st.ppl[B[2].id] = nil end end
    W.run(6, function() B[2].s.x, B[2].s.y = 1004.5, 1012.5 for i, p in ipairs(A) do p.s.x, p.s.y = 1000.5, 996.5 + i * 1.5 end end) -- (nobody walks round it to look)
    expect(HN.Read.count.round == 0, "a wall between: nobody saw it, nobody says a thing")
    HN.Meet.sees = real
    -- how fast
    local slow, quick = { pe = { caution = 20 } }, { pe = { caution = 90 }, lived = { round = 3 } }
    expect(HN.Read.quick(quick, "round") > HN.Read.quick(slow, "round") * 1.8, "the careful, and those who have lived through it, catch on sooner")

    -- on three sides
    HN, A, B = stand(2, { foes = { { 1010.5, 1000.5 }, { 1001.5, 1011.5 }, { 1001.5, 989.5 } } })
    W.run(12, function() return HN.Read.count.ring > 0 end)
    expect(HN.Read.count.ring == 1, "on three sides of them: they are closing in")
    local x0 = {}
    for i, p in ipairs(A) do x0[i] = p.s.x end
    W.run(6)
    local out = 0
    for i, p in ipairs(A) do if p.s.x < x0[i] - 3 then out = out + 1 end end
    expect(out >= 2, "out by the side where there is nobody, together (" .. out .. " of 3)")
    sound(HN)

    -- a rush
    HN, A, B = stand(3, { bats = true, foes = { { 1011.5, 1000.5, gun = false }, { 1011.5, 1003.5, gun = false }, { 1011.5, 997.5, gun = false } } })
    for _, p in ipairs(B) do p.st.feud.rush = true end
    W.run(6, function() return HN.Read.count.rush > 0 end)
    W.run(1.5)
    local at9 = {}
    for _, p in ipairs(A) do if p.st.feud ~= nil then at9[p.st.feud.w] = true end end
    local n = 0
    for _ in pairs(at9) do n = n + 1 end
    expect(HN.Read.count.rush >= 1 and n >= 2, "three come running at them: each takes the nearest, not all the same one (" .. HN.Read.count.rush .. " calls, " .. n .. " of them taken on)")
    sound(HN)

    -- (and each for themselves: told of the three, whom does each go for?)
    HN, A, B = stand(3, { bats = true, foes = { { 1008.5, 1000.5, gun = false }, { 1008.5, 1003.5, gun = false }, { 1008.5, 997.5, gun = false } } })
    local right = 0
    for i, p in ipairs(A) do
        p.s.x, p.s.y = 1003.5, ({ 1000.5, 1003.5, 997.5 })[i]
        B[i].s.x, B[i].s.y = 1006.5, p.s.y
        at(p, B[1])
        p.st.readDo = { k = "rush", at = HN.now(), d = { ids = { B[1].id, B[2].id, B[3].id } } }
    end
    for i, p in ipairs(A) do
        HN.Read.act(p.body, p.rec, p.st, B[1].body, p.st.feud, B[1].id, HN.now())
        if p.st.feud ~= nil and p.st.feud.w == B[i].id then right = right + 1 end
    end
    expect(right == 3, "each goes for the one nearest to them (" .. right .. " of 3)")

    -- pinned down
    HN, A, B = stand(4, { foes = { { 1013.5, 1000.5 } } })
    for _ = 1, 25 do for _, p in ipairs(A) do while HN.Skirmish.shaken(p.st, HN.now()) < 22 do HN.Skirmish.shock(p.rec, p.st, "near", HN.now()) end end W.run(1) if HN.Read.count.pinned > 0 then break end end
    expect(HN.Read.count.pinned == 1, "bullets, and nothing gained: somebody says they are pinned down")
    W.run(5)
    expect(HN.Skirmish.count.rounds >= 1 or count(A, function(p) return p.st.feud == nil or p.st.feud.mode == "away" end) > 0, "so somebody goes round, or they leave it")
    sound(HN)

    -- shots, and nobody to be seen
    HN, A, B = stand(5, { fight = false, foes = { { 1016.5, 1000.5 } } })
    for _, p in ipairs(A) do p.st.ppl = {} p.s.fwd = { -1, 0 } end
    HN.Meet.ON = false
    HN.Gun.draw(B[1].body, B[1].rec, B[1].st)
    HN.Gun.firedHook(B[1].body, B[1].rec, A[1].body, false)
    expect(HN.Read.count.shots == 1 and W.heard("readshots") ~= nil, "a bullet goes by, and they do not know whose: out loud")
    W.run(5)
    local hid = count(A, function(p) return p.st.part ~= nil and p.st.part.k == "hide" end)
    expect(hid >= 2, "they get behind something (" .. hid .. " of 3)")
    local clear = count(A, function(p) return p.st.part ~= nil and W.blocked(1016.5, 1000.5, p.s.x, p.s.y) end)
    expect(clear >= 1, "(and most of the time it is the right side of the wall: " .. clear .. ")")
    W.run(16)
    expect(count(A, function(p) return p.st.part ~= nil end) == 0, "nothing more comes: they go on")
    sound(HN)

    -- an ambush
    HN, A, B = stand(6, { fight = false, foes = { { 1010.5, 1003.5 }, { 1010.5, 997.5 } } })
    for _, p in ipairs(A) do p.st.ppl = {} end
    HN.Meet.ON = false
    HN.Gun.firedHook(B[1].body, B[1].rec, A[1].body, false)
    HN.Gun.firedHook(B[2].body, B[2].rec, A[1].body, false)
    expect(HN.Read.count.ambush == 1, "from two places, out of nothing: a trap")
    for i, p in ipairs(A) do x0[i] = p.s.x end
    W.run(6)
    out = 0
    for i, p in ipairs(A) do if p.s.x < x0[i] - 4 then out = out + 1 end end
    expect(out >= 2, "out of it, all one way (" .. out .. " of 3)")
    sound(HN)
    -- both sides can do it: the one who goes round is met by somebody
    HN, A, B = stand(7, { foes = { { 1013.5, 1000.5 }, { 1013.5, 1003.5 }, { 1013.5, 997.5 } } })
    W.run(40)
    expect(HN.Skirmish.count.rounds >= 1, "three against three: somebody goes round (" .. HN.Skirmish.count.rounds .. "), and it is seen " .. HN.Read.count.round .. " times")
    sound(HN)
    -- off
    HN, A, B = stand(1, { foes = { { 1013.5, 1000.5 }, { 1004.5, 1012.5 } } })
    HN.Read.ON = false
    W.run(8)
    expect(HN.Read.count.round == 0, "(switched off it is off)")
end

---------------------------------------------------------------------------
-- what two pairs of fresh eyes found (2026-12-25), so that it stays mended
---------------------------------------------------------------------------
T.eyes = function()
    -- one leads one, and that one dies half way
    local HN = W.fresh(1)
    W.you.x, W.you.y = 1040, 1055
    local a = W.person{ x = 1000.5, y = 1000.5, pe = { ambition = 80, nerve = 75 } }
    local b = W.person{ x = 999.5, y = 1001.5, with = a, old = true }
    W.befriend()
    HN.Walk.go(a.body, a.rec, a.st, 1006, 1000, 0)
    W.run(4)
    for i = 1, 6 do W.zombie(a.s.x + 9, a.s.y - 3 + i, HN.mod(i, 2) == 0 and a or b) end
    W.run(6, function() return HN.Back.plans[a.id] ~= nil end)
    expect(HN.Back.plans[a.id] ~= nil, "(two of them back off in turns)")
    HN.RT.die(b.rec, "a test")
    for _, z in ipairs(W.dead) do z.s.dead = true end
    W.run(7)
    expect(a.st.part == nil and HN.Back.plans[a.id] == nil, "the other one dies: the one who led is not left standing there")

    -- they draw them off, and you run, as told
    local l
    HN, l = meetThem(1, 24, { pe = { nerve = 85, kindness = 85 } })
    local L = nil
    W.run(6, function() for _, x in pairs(HN.Lure.on) do L = x end return L ~= nil end)
    W.you.vx, W.you.vy, W.you.runs = -3.5, 0, true
    W.run(4)
    expect(L ~= nil and HN.Lure.on[L.id] == L and HN.RT.walkState(L.id).part ~= nil, "you run: whoever draws them off goes on with it")

    -- the one in front runs
    HN = W.fresh(2)
    W.you.x, W.you.y = 1040, 1055
    a = W.person{ x = 1000.5, y = 1000.5, pe = { ambition = 80, nerve = 75 } }
    l = {}
    for i = 1, 3 do l[i] = W.person{ x = 1000.5 - i, y = 1000.5 + HN.mod(i, 2), with = a, old = true } end
    W.befriend()
    HN.Walk.go(a.body, a.rec, a.st, 1006, 1000, 0)
    W.run(4)
    for i = 1, 9 do W.zombie(a.s.x + 9, a.s.y - 5 + i, l[HN.mod(i, 3) + 1]) end
    W.run(6, function() return HN.Back.plans[a.id] ~= nil end)
    a.st.fleeing = true
    local x0, turn0 = l[1].s.x + l[2].s.x + l[3].s.x, HN.Back.plans[a.id] ~= nil and HN.Back.plans[a.id].turn or 0
    W.run(6, function() a.st.fleeing = true end)
    expect(l[1].s.x + l[2].s.x + l[3].s.x < x0 - 6, "the one in front has run: the others still get away, in turns (" .. math.floor(x0 - l[1].s.x - l[2].s.x - l[3].s.x) .. " tiles between them)")

    -- you stand and fight, with eight on you
    HN = W.fresh(3)
    l = {}
    for i = 1, 4 do l[i] = W.person{ x = 1000.5 - i, y = 1000.5 + HN.mod(i, 2), with = W.you, old = true } end
    W.befriend()
    W.you.vx, W.you.vy = 1.5, 0 W.run(4) W.you.vx = nil
    for i = 1, 8 do W.zombie(W.you.x + 7 + HN.mod(i, 3), W.you.y - 4 + i, W.you) end
    local sum, n = 0, 0
    W.run(20, function() if W.time > 10 then for _, p in ipairs(l) do sum, n = sum + W.away(p, W.you), n + 1 end end end)
    expect(sum / n < 5, "eight on you, and you stand: your friends are beside you (" .. math.floor(sum / n * 10) / 10 .. " tiles off)")

    -- an order in the middle of it; another floor; a door
    HN, l = meetThem(1, 10)
    W.run(4, function() return HN.Back.plans[W.key] ~= nil end)
    W.run(1)
    local plan, p = HN.Back.plans[W.key], nil
    for _, q in ipairs(l) do if inPlan(q) then p = q end end
    expect(plan ~= nil and p ~= nil, "(they back off)")
    HN.Order.take({ id = p.id, who = W.key, k = "run", way = "shout", x = W.you.x, y = W.you.y, dx = 1, dy = 0, at = 0, miss = {} }, HN.now())
    expect(p.st.part == nil and p.st.ord ~= nil and p.st.ord.k == "run", "\"Run!\" in the middle of it: then they run")
    HN, l = meetThem(1, 10)
    l[1].s.z = 1
    W.run(4, function() return HN.Back.plans[W.key] ~= nil end)
    expect(HN.Back.plans[W.key] ~= nil and l[1].st.part == nil, "one is upstairs: no part in what goes on down here")
    plan = HN.Back.plans[W.key]
    local near, beyond = G.square(990, 1000, 0), G.square(989, 1000, 0)
    W.you.x = 996
    expect(HN.Back.behind(plan, "nobody", near, beyond) == true, "you are still on that side of the door: nobody shuts it")
    W.you.x = 980
    for _, q in ipairs(l) do q.s.x = 980 end
    expect(HN.Back.behind(plan, "nobody", near, beyond) == false, "(all through: shut)")
    HN.Turns.ON = true
    local q = l[2]
    q.st.part = { k = "back", plan = plan }
    q.st.stand = nil
    expect(HN.Turns.step(q.body, q.rec, q.st, HN.now()) == false, "nobody queues at a door while they back off")

    -- a sign that is no longer there, though they had been nearly sure of it
    local A, B
    HN, A, B = stand(1, { foes = { { 1013.5, 1000.5 } } })
    W.run(1.2)
    for _, p2 in ipairs(A) do if p2.st.rd ~= nil then p2.st.rd.ev.round, p2.st.rd.no = 1.4, nil end end
    W.run(1.5)
    sound(HN)
    expect(HN.Read.count.round == 0, "a sign that has gone again is not called")

    -- you and a friend of yours against one with a pistol: he still gets behind something
    HN = W.fresh(4)
    stumps({ { 1012, 1002 }, { 1013, 997 } })
    a = W.person{ x = 1001.5, y = 1002.5, gun = "Base.Pistol", with = W.you, old = true, pe = BRAVE }
    b = W.person{ x = 1013.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3)
    HN.Gun.PATIENCE = 2 HN.Gun.chance = function() return -1 end
    at(a, b, true) at(b, a)
    b.st.foe = { who = W.key, at = HN.now(), hostile = true, armed = true }
    local hid = 0
    W.run(20, function() if b.st.cov ~= nil and b.st.cov.phase == "in" then hid = hid + 1 end end)
    expect(hid >= 4, "one against you and your friend at once: he takes cover all the same (" .. hid .. ")")
    sound(HN)

    -- he has lost you
    HN = W.fresh(5)
    stumps({ { 1012, 1002 }, { 1013, 997 } })
    for y = 985, 1016 do G.wall(1003, y, 1004, y) end
    b = W.person{ x = 1013.5, y = 1000.5, gun = "Base.Pistol", pe = { nerve = 70 } }
    look({ b }, -1)
    W.you.x = 1006.5
    W.run(3)
    b.st.foe = { who = W.key, at = HN.now(), hostile = true, armed = true }
    W.run(3)
    W.you.x, W.you.y = 990.5, 1000.5
    HN.Gun.PATIENCE = 2
    b.st.cov = { x = b.s.x, y = b.s.y, px = b.s.x, py = b.s.y, z = 0, f = b.st.foe, at = HN.now(), phase = "in", inAt = HN.now(), lookAt = HN.now() }
    for _ = 1, 60 do W.run(0.5) if b.st.cov ~= nil then b.st.cov.at = HN.now() end if b.st.foe == nil then break end end -- (always some wall or other)
    expect(b.st.foe == nil, "a hostile one who has lost you gives it up in the end")
    -- going round has an end, on whatever floor
    b.st.foe = { who = W.key, hostile = true, skSeen = HN.now() }
    b.st.cov, b.st.under = nil, nil
    b.st.goRound = { f = b.st.foe, till = HN.now() - 1 }
    expect(HN.Skirmish.stillOn(b.st, b.st.foe, HN.now()) == false, "going round has an end")
    b.st.goRound = nil
    b.st.cov = { f = b.st.foe, at = HN.now(), phase = "in" }
    expect(HN.Skirmish.stillOn(b.st, b.st.foe, HN.now()) == true and HN.Skirmish.stillOn(b.st, b.st.foe, HN.now() + 13000) == false, "behind a wall it is still on, but not for ever unseen")

    -- the noise of their own fight
    HN, A, B = stand(2, { foes = { { 1013.5, 1000.5 }, { 1013.5, 1003.5 }, { 1013.5, 997.5 } } })
    H.clear()
    W.run(15)
    local off = 0
    for _, x in ipairs(H.log) do if string.find(x, "gets away from it: gunfire", 1, true) then off = off + 1 end end
    expect(off == 0, "nobody walks out of a gunfight because of the noise (" .. off .. ")")
    -- nor is an old fight an ambush
    local before = HN.Read.count.ambush
    A[1].st.feud = nil
    A[2].st.feud = { w = B[1].id, mode = "fight", at = HN.now() }
    HN.Gun.firedHook(B[1].body, B[1].rec, A[1].body, false)
    HN.Gun.firedHook(B[2].body, B[2].rec, A[1].body, false)
    expect(HN.Read.count.ambush == before, "their friends have been at it for a while: that is no ambush")

    -- the last round goes out of the barrel at the corner
    HN = W.fresh(6)
    W.you.x, W.you.y = 1010, 1045
    stumps({ { 1001, 1002 }, { 1001, 997 } })
    a = W.person{ x = 1000.5, y = 1000.5, gun = "Base.Pistol", rounds = 1, mags = 0, pe = { nerve = 60 } }
    b = W.person{ x = 1013.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3)
    HN.Gun.PATIENCE = 2 HN.Gun.chance = function() return -1 end
    at(a, b, true) at(b, a)
    local corner = 0
    W.run(20, function() if a.st.shotAt ~= nil and a.st.cov ~= nil and a.st.cov.phase == "out" then corner = corner + 1 end end)
    expect(corner <= 12, "out of rounds: they do not stay out there with it (" .. corner / 4 .. " s)")
    expect(a.st.shotAt == nil or not HN.Gun.out[a.id], "and it goes away")
    sound(HN)

    -- (the same, looked at directly: out at the corner with a bat, against a gun)
    HN = W.fresh(8)
    W.you.x, W.you.y = 1010, 1045
    stumps({ { 1001, 1002 } })
    a = W.person{ x = 1001.5, y = 1001.5, pe = { nerve = 40, temper = 40 } }
    b = W.person{ x = 1013.5, y = 1000.5, gun = "Base.Pistol", pe = BRAVE }
    look({ a }, 1) look({ b }, -1)
    W.run(3)
    HN.Gun.draw(b.body, b.rec, b.st)
    at(a, b, true)
    local f = a.st.feud
    a.st.cov = { x = 1001.5, y = 1002.5, px = 1001.5, py = 1001.5, z = 0, f = f, at = HN.now(), phase = "out", outAt = HN.now(), shots = 0, sk = 0, lookAt = HN.now(), inAt = HN.now() }
    a.st.swinging = nil
    HN.Skirmish.look(a.body, a.rec, a.st, b.body, f, b.id, 12, true, HN.now())
    expect(a.st.cov == nil or a.st.cov.phase ~= "out", "nothing to shoot with: not out there")
    -- (two fights: the nearer one has their feet)
    a.st.foe = { who = W.key, hostile = true, skAt = HN.now(), skD = 3, skSeen = HN.now() }
    expect(HN.Skirmish.look(a.body, a.rec, a.st, b.body, f, b.id, 12, true, HN.now()) == true and a.st.foe.owns ~= true and f.owns == nil, "two fights at once: the nearer one first")

    -- the dead near by come before a friend's quarrel
    HN = W.fresh(7)
    W.you.x, W.you.y = 1010, 1045
    A = band({ { x = 1000.5, y = 1000.5, pe = BRAVE }, { x = 998.5, y = 1002.5, pe = BRAVE } })
    b = W.person{ x = 1004.5, y = 1000.5, pe = BRAVE }
    look(A, 1) look({ b }, -1)
    W.run(3)
    at(A[1], b, true) at(b, A[1])
    A[2].st.zk = { x = { 996 }, y = { 1003 }, z = { 0 }, t = { HN.now() } }
    expect(HN.Feud.think(A[2].body, A[2].rec, A[2].st, HN.now()) == nil and A[2].st.feud == nil, "one with the dead near them does not join in")
    A[2].st.zk = nil
    expect(HN.Feud.think(A[2].body, A[2].rec, A[2].st, HN.now()) == "joins", "(otherwise they do)")
end

---------------------------------------------------------------------------
-- the one-press tests themselves (HN_SquadTest.lua), run here as in the game
---------------------------------------------------------------------------
local function press(what, n, seconds, seed, zombie)
    local HN, pace0 = W.fresh(seed or 3), W.SPEED.zombie
    W.SPEED.zombie = zombie or pace0 -- (0.7 tiles a second: as slow as they came on in the game, 2026-12-25)
    IsoDirections = { S = "S" }
    package.loaded["TimedActions/WalkToTimedAction"], package.loaded["HumanNature/HN_PeopleTest"], package.loaded["HumanNature/HN_SquadTest"] = true, nil, nil
    local to = nil
    ISTimedActionQueue = { clear = function() to = nil W.you.vx = nil end, add = function(a) to = a end }
    ISWalkToTimedAction = { new = function(_, _, sq) return { sq:getX() + 0.5, sq:getY() + 0.5 } end }
    local answer = nil
    local say = HN.RT.say
    HN.RT.say = function(p, text) if string.find(text, "PASS") or string.find(text, "FAIL") or string.find(text, "NOT RUN") then answer = text end return say(p, text) end
    HN.RT.edgeDist = function() return 60 end
    dofile(G.LUA .. "/client/HumanNature/HN_PeopleTest.lua")
    package.loaded["HumanNature/HN_PeopleTest"] = true
    dofile(G.LUA .. "/client/HumanNature/HN_SquadTest.lua")
    local newPerson, make = HN.RT.newPerson, createZombie
    HN.RT.newPerson = function(sq) -- (theirs are ours to walk, too)
        local rec, body = newPerson(sq)
        if body ~= nil then
            W.folk[#W.folk + 1] = { id = rec.id, rec = rec, body = body, st = HN.RT.walkState(rec.id), s = G.st(body) }
            rec.pe = rec.pe or {}
            HN.Pressure.make(rec, function() return 0.5 end)
        end
        return rec, body
    end
    if n == "fight" then HN.Feud.testing = nil stumps({ { 1009, 998 }, { 1010, 1003 }, { 1001, 1003 }, { 1000, 996 }, { 1005, 1008 }, { 1005, 992 }, { 1014, 999 }, { 996, 1000 } }) HN.SquadTest.fight(W.player, what)
    else HN.SquadTest.go(W.player, what, n) end
    local mk = 0
    createZombie = function(x, y, z)
        local o = make(x + 0.5, y + 0.5, z)
        local s = G.st(o)
        s.health = 1.5
        W.dead[#W.dead + 1] = { o = o, s = s }
        s.spotted = true
        rawget(o, "__methods")
        return o
    end
    W.run(seconds, function()
        for _, z in ipairs(W.dead) do
            if z.target == nil and z.s.target == W.player then z.target = W.you end
            local id = HN.Chase.chasing(z.o)
            if z.target == nil and id ~= nil then for _, p in ipairs(W.folk) do if p.id == id then z.target = p end end end
        end
        if to ~= nil then
            local dx, dy = to[1] - W.you.x, to[2] - W.you.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 0.4 then to, W.you.vx = nil, nil else W.you.vx, W.you.vy = dx / d * 2, dy / d * 2 end
        end
        return answer ~= nil
    end)
    createZombie, HN.RT.newPerson, HN.RT.say = make, newPerson, say
    W.SPEED.zombie = pace0
    return answer, HN
end
T.buttons = function()
    for _, b in ipairs({ { "back", 4, 90 }, { "back", 4, 90, 7, 0.7 }, { "back", 4, 90, 9, 0.7 }, { "up", 3, 60 }, { "meet", 3, 150 }, { "lure", 4, 110 }, { "fire", "fight", 70 }, { "gang", "fight", 60 }, { "eyes", "fight", 70 } }) do
        local a, HN = press(b[1], b[2], b[3], b[4], b[5])
        if os.getenv("SHOW") == b[1] then for _, x in ipairs(H.log) do io.stderr:write(string.sub(x, 1, 200), "\n") end end
        expect(a ~= nil and string.find(a, "PASS") ~= nil, "the button \"" .. b[1] .. "\": " .. tostring(a))
        expect(HN.RT.talkTesting == nil and #G.zombieList == 0 or a == nil, "(and it clears up after itself: " .. #G.zombieList .. " bodies left)")
        sound(HN)
    end
end

---------------------------------------------------------------------------
for _, k in ipairs({ "back", "down", "waits", "rally", "lure", "guns", "bats", "breaking", "yours", "read", "eyes", "buttons" }) do
    if next(only) == nil or only[k] then
        local ok, err = pcall(T[k])
        expect(ok, "section " .. k .. " ran to the end (" .. tostring(err) .. ")")
    end
end
H.done()
