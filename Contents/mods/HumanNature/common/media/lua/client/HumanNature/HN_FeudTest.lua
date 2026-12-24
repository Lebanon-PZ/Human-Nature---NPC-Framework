-- HN_FeudTest.lua (v0.2.114): the one-press tests of survivors falling out (test window, Company
-- page). Debug tools: a player never runs this. The people in them are made for it and really get
-- hurt; they are taken away at the end.
--
-- Feud test.
--   1. One holds a heavy grudge against another; both have a bat, and the other has a friend by.
--      * the first faces them before any blow; blows land and wound by a survivor's own rules; the
--        one struck holds it against the right person; the friend comes to their side.
--   2. A starving one with a bat meets somebody with bread and empty hands.
--      * a demand first, no blow; the bread is put down, and picked up.
--  * FAIL: which did not happen. NOT RUN: no open ground beside you.
-- Trespass test (stand near a building). Somebody is made in their home, and a stranger in the
--   same room.
--  * PASS: told to go before anything else, then faced; the stranger left, and nobody was struck.
--
-- Call rate: on command only; a look every quarter second for at most a minute and a half.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Feud, Party, Grudge, Carry, Needs, Health, Places, Body = HN.RT, HN.Store, HN.Feud, HN.Party, HN.Grudge, HN.Carry, HN.Needs, HN.Health, HN.Places, HN.Body
local PT = HN.PeopleTest

local FT = {}
HN.FeudTest = FT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Feud.testing, Feud.log, RT.inPlay = nil, nil, nil
    if c.inv then c.player:setInvisible(false) end
    PT.finish(c, text)
end
local function plain(rec, pe, things)
    for k, v in pairs({ trust = 50, kindness = 50, caution = 45, loner = 45, nerve = 60, temper = 55, pride = 50, honesty = 50, loyalty = 50, ambition = 50 }) do rec.pe[k] = v end
    for k, v in pairs(pe or {}) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.tk, rec.party, rec.partyNo, rec.fell, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, nil, nil, {}
    for i = 1, #(things or {}) do Carry.put(rec, Carry.read(instanceItem(things[i]))) end
    Carry.touch(rec)
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do Needs.set(rec, k, 0) end
end
-- One more, about so far from (x, y), facing that spot.
local function add(c, x, y, z, near, far)
    for _ = 1, 20 do
        local sq = Body.findFreeSquare(math.floor(x), math.floor(y), z, near, far)
        if sq ~= nil and tostring(LosUtil.lineClear(getCell(), math.floor(x), math.floor(y), z, sq:getX(), sq:getY(), z, false)) == "Clear" then
            local rec, body = PT.stand(c, sq, x, y)
            if body ~= nil then return rec, body end
        end
    end
    return nil
end
local function watch(c, a, b) c.player:faceLocationF((a:getX() + b:getX()) / 2, (a:getY() + b:getY()) / 2) end
local function said(id, w, what) for i, l in ipairs(Feud.log) do if l.id == id and (w == nil or l.w == w) and l.what == what then return i, l end end return nil end
local function story() local t = {} for i = math.max(1, #Feud.log - 7), #Feud.log do local l = Feud.log[i] t[#t + 1] = l.what end return table.concat(t, ", ") end

local function setUp(c)
    RT.dropPeople(c.made)
    c.made = {}
    local p = c.player
    local x, y, z = p:getX(), p:getY(), math.floor(p:getZ())
    local a, ab = add(c, x, y, z, 2, 4)
    if a == nil then return false end
    local b, bb = add(c, ab:getX(), ab:getY(), z, 2, 4)
    if b == nil then return false end
    c.a, c.b, c.ab, c.bb = a, b, ab, bb
    ab:faceLocationF(bb:getX(), bb:getY())
    Feud.log = {}
    c.at, c.pic = HN.now(), nil
    return true
end

local function feudStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "feud" then return end
    local now = HN.now()
    local function so() return #c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "" end
    local function fail(text) shot("feud_fail") return done(c, "FEUD TEST FAIL: " .. text .. " [" .. story() .. "]" .. so()) end
    local since = (now - c.at) / 1000
    if c.part == 1 then
        watch(c, c.ab, c.bb)
        local w, h = said(c.a.id, c.b.id, "warns"), said(c.a.id, c.b.id, "hits")
        if h ~= nil and (w == nil or h < w) then return fail("a blow before any warning") end
        if w ~= nil and c.pic == nil then c.pic = 1 shot("feud1") end
        if h ~= nil and c.pic == 1 then c.pic = 2 shot("feud2") end
        local dead = Store.get(c.b.id) == nil
        local wounded = dead or c.b.hp ~= nil or c.a.hp ~= nil
        local any = h ~= nil or said(c.b.id, c.a.id, "hits") ~= nil
        local side = said(c.c.id, c.a.id, "fights") ~= nil
        if w ~= nil and any and side and wounded and (dead or Grudge.level(c.b, c.a.id) > 0 or Grudge.level(c.a, c.b.id) > 60) then
            c.did[#c.did + 1] = "one with a grudge faced the other first, then it came to blows and wounds, and a friend stood by the one struck"
            c.part = 2
            if not setUp(c) then return done(c, "FEUD TEST NOT RUN: no room for the second pair" .. so()) end
            plain(c.a, { nerve = 70, temper = 55, kindness = 40, honesty = 35 }, { "Base.BaseballBat" })
            plain(c.b, { nerve = 35, temper = 40 }, { "Base.Bread", "Base.Bread", "Base.Crisps", "Base.Crisps" })
            Needs.set(c.a, "hunger", 0.75)
            Feud.testing = { [c.a.id] = true, [c.b.id] = true }
            return RT.after(0.25, feudStep)
        end
        if since > 50 then return fail(w == nil and "a grudge of 60, both armed, and nothing came of it" or not any and "it never came to blows" or not side and "the friend did nothing" or "blows, and no wound or no memory of it") end
    else
        if c.ab:getCurrentSquare() ~= nil and c.bb:getCurrentSquare() ~= nil then watch(c, c.ab, c.bb) end
        if said(c.a.id, nil, "hits") ~= nil then return fail("a blow, where a demand was enough") end
        if said(c.a.id, c.b.id, "warns") ~= nil and c.pic == nil then c.pic = 1 shot("feud3") end
        local food = Carry.count(c.a, "Base.Bread") + Carry.count(c.a, "Base.Crisps")
        if said(c.b.id, c.a.id, "folds") ~= nil and (food > 0 or c.a.nd ~= nil and Needs.value(c.a, "hunger", Needs.now()) < 0.6) then
            c.did[#c.did + 1] = "a starving one with a bat asked for food first; it was put down and picked up"
            return done(c, "FEUD TEST PASS: " .. table.concat(c.did, "; "))
        end
        if since > 45 then return fail(said(c.a.id, c.b.id, "warns") == nil and "starving and armed, and no demand" or said(c.b.id, c.a.id, "folds") == nil and "empty hands against a bat, and nothing was put down" or "the food was left lying") end
    end
    RT.after(0.25, feudStep)
end

local function begin(kind, player, name)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return nil end
    if RT.testBusy() then RT.say(player, name .. ": a test is already running") return nil end
    HN.Defend.testHostile = false
    local c = { kind0 = kind, player = player, made = {}, did = {}, start = HN.now(), at = HN.now() }
    RT.talkTesting = c
    if not player:isInvisible() then -- (it is about them, not you)
        c.inv = true
        player:setInvisible(true)
    end
    return c
end

function FT.feud(player)
    local c = begin("feud", player, "Feud test")
    if c == nil then return end
    if not setUp(c) then return done(c, "FEUD TEST NOT RUN: no open ground beside you") end
    local d = add(c, c.bb:getX(), c.bb:getY(), math.floor(c.bb:getZ()), 2, 4)
    if d == nil then return done(c, "FEUD TEST NOT RUN: no room for the third") end
    c.c = d
    plain(c.a, { nerve = 85, temper = 85 }, { "Base.BaseballBat" })
    plain(c.b, { nerve = 85, temper = 85 }, { "Base.BaseballBat" })
    plain(d, { nerve = 90, temper = 75, kindness = 70 }, { "Base.BaseballBat" })
    Party.join(d, c.b.id, "love")
    Grudge.add(c.a, c.b.id, 60, nil, { k = "struck", what = "killing somebody they knew" })
    Feud.testing = { [c.a.id] = true, [c.b.id] = true, [d.id] = true }
    c.part = 1
    RT.say(c.player, "Feud test: stand back and watch; about a minute")
    RT.after(0.5, feudStep)
end

---------------------------------------------------------------------------

local function homeStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "trespass" then return end
    local now = HN.now()
    local function fail(text) shot("trespass_fail") return done(c, "TRESPASS TEST FAIL: " .. text .. " [" .. story() .. "]") end
    if RT.bodies[c.a.id] == nil or RT.bodies[c.b.id] == nil then return done(c, "TRESPASS TEST NOT RUN: one of the two went away") end
    watch(c, c.ab, c.bb)
    local st = RT.walkState(c.a.id)
    if said(nil, nil, "hits") ~= nil or #Feud.log > 0 and (said(c.a.id, nil, "hits") or said(c.b.id, nil, "hits")) then return fail("somebody was struck") end
    local s = st.stance ~= nil and st.stance[c.b.id] or nil
    if s ~= nil and s.toldAt ~= nil and c.told == nil then
        c.told = now
        shot("trespass1")
    end
    if said(c.a.id, c.b.id, "warns") ~= nil then
        if c.told == nil then return fail("faced without being told to go first") end
        if c.faced == nil then c.faced = now end
        if not c.pic and now - c.faced > 700 then c.pic = true shot("trespass2") end
    end
    local _, b = Places.buildingOf(c.bb:getCurrentSquare())
    if c.faced ~= nil and (b ~= c.house or HN.dist2(c.ab:getX(), c.ab:getY(), c.bb:getX(), c.bb:getY()) > 60) then
        return done(c, "TRESPASS TEST PASS: told to go, then faced " .. HN.round((c.faced - c.told) / 1000) .. " s later, and the stranger left; nobody was struck")
    end
    if now - c.at > 60000 then return fail(c.told == nil and "nobody told the stranger to go" or c.faced == nil and "told to go, they stayed, and nothing came of it" or "faced, and the stranger is still there") end
    RT.after(0.25, homeStep)
end

function FT.trespass(player)
    local c = begin("trespass", player, "Trespass test")
    if c == nil then return end
    local p = c.player
    local px, py, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local cell = getCell()
    local s1, s2, best = nil, nil, nil
    for dx = -14, 14 do
        for dy = -14, 14 do
            local sq = cell:getGridSquare(px + dx, py + dy, z)
            if sq ~= nil and sq:getRoom() ~= nil and Body.isStandable(sq) then
                for k = 1, 2 do
                    local q = cell:getGridSquare(px + dx + (k == 1 and 3 or 0), py + dy + (k == 2 and 3 or 0), z)
                    local d2 = dx * dx + dy * dy
                    if q ~= nil and q:getRoom() == sq:getRoom() and Body.isStandable(q) and (best == nil or d2 < best)
                        and tostring(LosUtil.lineClear(cell, sq:getX(), sq:getY(), z, q:getX(), q:getY(), z, false)) == "Clear" then s1, s2, best = sq, q, d2 end
                end
            end
        end
    end
    if s1 == nil then return done(c, "TRESPASS TEST NOT RUN: stand near a building with a room of some size") end
    c.a, c.ab = PT.stand(c, s1, s2:getX() + 0.5, s2:getY() + 0.5)
    c.b, c.bb = PT.stand(c, s2, s1:getX() + 0.5, s1:getY() + 0.5)
    if c.ab == nil or c.bb == nil then return done(c, "TRESPASS TEST NOT RUN: they could not be made there") end
    plain(c.a, { nerve = 80, temper = 65, kindness = 45 }, { "Base.BaseballBat" })
    plain(c.b, { nerve = 40, temper = 40 }, {})
    local _, b = Places.buildingOf(s1)
    c.house = b
    c.a.home = { b = b, x = s1:getX(), y = s1:getY(), z = z, q = 30, at = Places.now(), shut = Places.now() }
    RT.walkState(c.a.id).offUntil, RT.walkState(c.b.id).offUntil = nil, nil
    Feud.log, RT.inPlay = {}, true
    Feud.testing = { [c.a.id] = true, [c.b.id] = true }
    c.at = HN.now()
    RT.say(p, "Trespass test: watch the two in the building; under a minute")
    RT.after(0.5, homeStep)
end

return FT
