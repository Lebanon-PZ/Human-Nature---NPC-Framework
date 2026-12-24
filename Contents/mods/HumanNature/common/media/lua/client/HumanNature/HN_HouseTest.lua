-- HN_HouseTest.lua (v0.2.115): the one-press test of a shared home (test window, Company page).
-- Debug tool: a player never runs this. Stand near a building with a room of some size.
--
-- Household test. Two friends are made in one room, one of whom lives there, and a stranger.
--   1. The one asks the other in, who moves in: one home and one household on both.
--   2. The stranger is weighed and would not be let in.
--   3. One of them bleeds, with nothing to bind it: the other sees to it.
--   4. The stranger comes at one of them: the other stands by them.
--   5. You ask somebody to live with you where they are (through the talk): they do.
--  * PASS: all of it. FAIL: which. NOT RUN: no room near you.
-- Everybody and the household are taken away at the end.
--
-- Call rate: on command only; a look every quarter second for at most a minute and a half.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, House, Party, Feud, Tend, Grudge, Carry, Needs, Health, Places, Body, Talk, UI = HN.RT, HN.Store, HN.House, HN.Party, HN.Feud, HN.Tend, HN.Grudge, HN.Carry, HN.Needs, HN.Health, HN.Places, HN.Body, HN.Talk, HN.TalkUI
local PT = HN.PeopleTest

local UT = {}
HN.HouseTest = UT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    House.testing, Feud.testing, Tend.testing, HN.Stance.test, HN.Stance.testYou = false, nil, nil, nil, nil
    if UI.open ~= nil then UI.close("closed") end
    local hh = Store.houses("hh")
    for id in pairs(hh) do if not c.had[id] then hh[id] = nil end end
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.hh, r.party = nil, nil end end
    House.touch()
    Party.touch()
    if c.back ~= nil then
        c.player:setX(c.back[1]) c.player:setY(c.back[2])
        c.player:setLastX(c.back[1]) c.player:setLastY(c.back[2])
    end
    PT.finish(c, text)
end
local function plain(rec, pe, things)
    for k, v in pairs({ trust = 55, kindness = 70, caution = 45, loner = 40, nerve = 80, temper = 60, pride = 40, honesty = 60, loyalty = 60, ambition = 50 }) do rec.pe[k] = v end
    for k, v in pairs(pe or {}) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.tk, rec.party, rec.partyNo, rec.fell, rec.inv, rec.tr, rec.hh, rec.hhNo = nil, nil, nil, nil, nil, nil, nil, nil, nil, {}, nil, nil
    for i = 1, #(things or {}) do Carry.put(rec, Carry.read(instanceItem(things[i]))) end
    Carry.touch(rec)
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do Needs.set(rec, k, 0) end
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "house" then return end
    local now, n = HN.now(), c.n
    local function so() return #c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "" end
    local function fail(text) shot("house_fail") return done(c, "HOUSEHOLD TEST FAIL: " .. text .. so()) end
    for _, r in ipairs({ c.a, c.b, c.s }) do if RT.bodies[r.id] == nil then return done(c, "HOUSEHOLD TEST NOT RUN: " .. Store.fullName(r) .. " went away" .. so()) end end
    local since = (now - c.at) / 1000
    c.player:faceLocationF(c.ab:getX(), c.ab:getY())
    if n == 0 then
        if c.b.hh == nil then
            if since > 25 then return fail("a friend in their home, and never asked in (" .. tostring(House.last and House.last.what) .. ", " .. tostring(House.last and House.last.why) .. ")") end
            return RT.after(0.25, step)
        end
        shot("house1")
        if c.a.hh ~= c.b.hh or c.b.home == nil or c.b.home.b ~= c.house then return fail("moved in, and not into the same home") end
        c.did[1] = "asked in by a friend, they moved in"
        local ok, against = House.welcome(c.a.hh, c.a, c.s)
        if ok then return fail("they would have a stranger in, too") end
        c.did[2] = "a stranger would not be let in"
        local mins = Health.now()
        c.a.hp, c.a.hpAt = { [4] = { cu = { at = mins, t = 12 }, bl = { at = mins, t = 4 }, h = 85 } }, mins
        c.a.inv = nil
        Carry.touch(c.a)
        for _ = 1, 2 do Carry.put(c.b, Carry.read(instanceItem("Base.Bandage"))) end
        Tend.testing = true
    elseif n == 1 then
        if c.a.hp ~= nil and c.a.hp[4] ~= nil and c.a.hp[4].ba == nil or RT.walkState(c.b.id).help ~= nil then
            if since > 35 then return fail("one bleeds, the other has bandages, and nothing in 35 s") end
            return RT.after(0.25, step)
        end
        c.did[3] = "one bled, and the other bound it"
        Tend.testing = nil
        c.a.hp = nil
        Carry.put(c.b, Carry.read(instanceItem("Base.BaseballBat")))
        Feud.log = {}
        Feud.testing = { [c.a.id] = true, [c.b.id] = true, [c.s.id] = true }
    elseif n == 2 then
        if since < 3 then return RT.after(0.25, step) end -- (the bat in hand first)
        Feud.fightOn(c.sb, c.s, RT.walkState(c.s.id), c.a.id, "the test", now, { began = true })
    elseif n == 3 then
        local f = RT.walkState(c.b.id).feud
        if f == nil or f.w ~= c.s.id then
            if since > 8 then return fail("a stranger came at one of them, and the other did nothing") end
            return RT.after(0.25, step)
        end
        shot("house2")
        if f.mode ~= "fight" then return fail("a stranger came at one of them, and the other ran") end
        c.did[4] = "a stranger came at one, and the other stood by them"
        for _, r in ipairs({ c.a, c.b, c.s }) do
            local st = RT.walkState(r.id)
            if st.feud ~= nil then Feud.finish(RT.bodies[r.id], r, st, "the test is over") end
        end
        Feud.testing, Feud.log = {}, nil
        -- you, now: in the house, beside the one who is left without
        House.leave(c.b, "the test", true)
        c.b.gr = nil
        local who = Grudge.key(c.player)
        for _ = 1, 3 do Grudge.deed(c.b, who, "saved") end
        c.a.home, c.a.hh = nil, nil
        c.s.home = nil
        House.touch()
        c.back = { c.player:getX(), c.player:getY() }
        local sq = Body.findFreeSquare(math.floor(c.bb:getX()), math.floor(c.bb:getY()), math.floor(c.bb:getZ()), 1, 1)
        if sq == nil then return done(c, "HOUSEHOLD TEST NOT RUN: no room beside them for you" .. so()) end
        c.player:setX(sq:getX() + 0.5) c.player:setY(sq:getY() + 0.5)
        c.player:setLastX(sq:getX() + 0.5) c.player:setLastY(sq:getY() + 0.5)
        HN.Stance.test, HN.Stance.testYou = "ease", {}
    elseif n == 4 then
        if since < 1.5 then return RT.after(0.25, step) end
        c.player:faceLocationF(c.bb:getX(), c.bb:getY())
        local why = UI.talkTo(c.b.id, "home.comelive")
        if why ~= nil then
            if since > 8 then return done(c, "HOUSEHOLD TEST NOT RUN: they can't talk now (" .. why .. ")" .. so()) end
            return RT.after(0.25, step)
        end
        if not House.with(c.b, Grudge.key(c.player)) then return fail("asked to live with you by somebody they owe their life: " .. table.concat(UI.win.lines, " ")) end
        c.did[5] = "asked to live with you: \"" .. table.concat(UI.win.lines, " ") .. "\""
    elseif n == 5 then
        if since < 1.5 then return RT.after(0.25, step) end
        shot("house3")
    elseif n == 6 then
        if since < 1 then return RT.after(0.25, step) end
        return done(c, "HOUSEHOLD TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, step)
end

function UT.house(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Household test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local cell = getCell()
    local spots, best = nil, nil
    for dx = -14, 14 do
        for dy = -14, 14 do
            local sq = cell:getGridSquare(px + dx, py + dy, z)
            if sq ~= nil and sq:getRoom() ~= nil and Body.isStandable(sq) then
                local q, r = cell:getGridSquare(px + dx + 2, py + dy, z), cell:getGridSquare(px + dx, py + dy + 3, z)
                local d2 = dx * dx + dy * dy
                if q ~= nil and r ~= nil and q:getRoom() == sq:getRoom() and r:getRoom() == sq:getRoom() and Body.isStandable(q) and Body.isStandable(r) and (best == nil or d2 < best) then spots, best = { sq, q, r }, d2 end
            end
        end
    end
    local c = { kind0 = "house", player = player, made = {}, did = {}, n = 0, at = HN.now(), had = {} }
    for id in pairs(Store.houses("hh")) do c.had[id] = true end
    RT.talkTesting = c
    if spots == nil then return done(c, "HOUSEHOLD TEST NOT RUN: stand near a building with a room of some size") end
    HN.Defend.testHostile = false
    c.a, c.ab = PT.stand(c, spots[1], spots[2]:getX() + 0.5, spots[2]:getY() + 0.5)
    c.b, c.bb = PT.stand(c, spots[2], spots[1]:getX() + 0.5, spots[1]:getY() + 0.5)
    c.s, c.sb = PT.stand(c, spots[3], spots[1]:getX() + 0.5, spots[1]:getY() + 0.5)
    if c.ab == nil or c.bb == nil or c.sb == nil then return done(c, "HOUSEHOLD TEST NOT RUN: they could not be made there") end
    plain(c.a)
    plain(c.b)
    plain(c.s, { trust = 40, kindness = 40 }, { "Base.BaseballBat" })
    local _, b = Places.buildingOf(spots[1])
    c.house = b
    c.a.home = { b = b, x = spots[1]:getX(), y = spots[1]:getY(), z = z, q = 30, at = Places.now(), shut = Places.now() }
    for _ = 1, 2 do
        Grudge.deed(c.a, c.b.id, "saved")
        Grudge.deed(c.b, c.a.id, "saved")
    end
    Party.join(c.b, c.a.id, "love")
    House.testing, Feud.testing = true, {}
    RT.say(player, "Household test: watch the three in the building; about a minute")
    RT.after(0.5, step)
end

return UT
