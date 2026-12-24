-- HN_ChatTest.lua (v0.2.116): the one-press test of survivors talking to each other (test window,
-- Company page). Debug tool: a player never runs this. Stand in the open.
--
-- Overhear test. Two are made close to you, who think well of each other.
--   1. One knows of water; the other does not. They talk: you can read at least two lines, and
--      the other knows of the water from then on.
--   2. A while later. One of them owes you their life. They talk about you, and the other thinks
--      a little better of you, though you never did a thing for them.
--  * PASS: both. FAIL: which. NOT RUN: no room, or one of them went away.
--
-- Call rate: on command only; a look every quarter second for at most a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Chat, Grudge, Carry, Needs, Places, Body = HN.RT, HN.Store, HN.Chat, HN.Grudge, HN.Carry, HN.Needs, HN.Places, HN.Body
local PT = HN.PeopleTest

local CT = {}
HN.ChatTest = CT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Chat.testing, HN.Stance.testYou, HN.WalkUp.ON = false, nil, true
    PT.finish(c, text)
end
local function again(c) -- (as if hours had gone by)
    for _, r in ipairs({ c.a, c.b }) do r.chat = nil RT.walkState(r.id).chatAt = nil end
    Chat.last = nil
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "chat" then return end
    local now = HN.now()
    for _, r in ipairs({ c.a, c.b }) do if RT.bodies[r.id] == nil then return done(c, "OVERHEAR TEST NOT RUN: " .. Store.fullName(r) .. " went away") end end
    local since = (now - c.at) / 1000
    c.player:faceLocationF((c.ab:getX() + c.bb:getX()) / 2, (c.ab:getY() + c.bb:getY()) / 2)
    local l = Chat.last
    local wants = c.n == 0 and "water" or "you"
    if l ~= nil and l.topic == wants and #l.shown > c.seen then
        c.seen = #l.shown
        c.shotAt = now + 700
    end
    if c.shotAt ~= nil and now >= c.shotAt then
        c.shotAt = nil
        shot("chat" .. (c.n + 1) .. "_" .. c.seen)
    end
    if l == nil or l.topic ~= wants or #l.shown < 2 or c.shotAt ~= nil or RT.walkState(c.a.id).chat ~= nil then
        if since > 25 then
            shot("chat_fail")
            local how = l ~= nil and ("they talked about: " .. tostring(l.word) .. ", " .. #l.shown .. " line(s) shown")
                or ("they never talked; toward each other: " .. tostring(HN.Stance.toward(RT.walkState(c.a.id), c.b.id)) .. " and " .. tostring(HN.Stance.toward(RT.walkState(c.b.id), c.a.id)))
            if c.n == 1 then how = how .. "; they saw you " .. (RT.walkState(c.a.id).seenAt ~= nil and HN.round((now - RT.walkState(c.a.id).seenAt) / 1000) .. " s ago" or "never") end
            return done(c, "OVERHEAR TEST FAIL: waited for talk of " .. (wants == "you" and "you" or "water") .. ": " .. how)
        end
        return RT.after(0.25, step)
    end
    local text = "\"" .. table.concat(l.shown, "\" / \"") .. "\""
    if c.n == 0 then
        local knows = false
        for _, p in ipairs(c.b.places or {}) do if p.k == "water" and p.x == c.wx then knows = true end end
        if not knows then return done(c, "OVERHEAR TEST FAIL: told of water (" .. text .. "), and does not know of it") end
        c.one = text
        local who = Grudge.key(c.player)
        c.b.gr = nil
        for _ = 1, 2 do Grudge.deed(c.a, who, "saved") end
        for _ = 1, 2 do Grudge.deed(c.b, c.a.id, "saved") end
        c.was = Grudge.goodLevel(c.b, who)
        again(c)
        c.n, c.at, c.seen = 1, now, 0
        -- (they were looking at each other: the one with the tale has a look at you first)
        c.ab:faceLocationF(c.player:getX(), c.player:getY())
        RT.walkState(c.a.id).chatAt, RT.walkState(c.b.id).chatAt = now + 3000, now + 3500
        return RT.after(0.25, step)
    end
    local good = Grudge.goodLevel(c.b, Grudge.key(c.player))
    if good <= c.was then return done(c, "OVERHEAR TEST FAIL: told well of you (" .. text .. "), and thinks no better of you") end
    done(c, "OVERHEAR TEST PASS: of water: " .. c.one .. ", and the other knows of it now; of you: " .. text .. ", and the other thinks better of you (" .. HN.round(good * 10) / 10 .. ")")
end

function CT.chat(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Overhear test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local c = { kind0 = "chat", player = player, made = {}, n = 0, seen = 0, at = HN.now() }
    RT.talkTesting = c
    local cell, best, sa, sb = getCell(), nil, nil, nil
    for dx = -7, 7 do
        for dy = -7, 7 do
            local d2 = dx * dx + dy * dy
            if d2 >= 9 and (best == nil or d2 < best) then
                local p, m, q = cell:getGridSquare(px + dx, py + dy, z), cell:getGridSquare(px + dx + 1, py + dy, z), cell:getGridSquare(px + dx + 2, py + dy, z)
                if p ~= nil and m ~= nil and q ~= nil and p:isCouldSee(0) and q:isCouldSee(0) and Body.isStandable(p) and Body.isStandable(m) and Body.isStandable(q) and p:getRoom() == m:getRoom() and m:getRoom() == q:getRoom() then best, sa, sb = d2, p, q end
            end
        end
    end
    if sa == nil then return done(c, "OVERHEAR TEST NOT RUN: no room for two people near you") end
    HN.Defend.testHostile = false
    c.a, c.ab = PT.stand(c, sa, sb:getX() + 0.5, sb:getY() + 0.5)
    c.b, c.bb = PT.stand(c, sb, sa:getX() + 0.5, sa:getY() + 0.5)
    if c.ab == nil or c.bb == nil then return done(c, "OVERHEAR TEST NOT RUN: they could not be made there") end
    for _, r in ipairs({ c.a, c.b }) do
        for k, v in pairs({ trust = 65, kindness = 60, caution = 40, loner = 20, nerve = 80, temper = 30, pride = 40, honesty = 70 }) do r.pe[k] = v end
        r.hp, r.gr, r.met, r.home, r.party, r.hh, r.places, r.tales, r.chat, r.inv = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
        Carry.touch(r)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do Needs.set(r, k, 0) end
    end
    for _ = 1, 2 do
        Grudge.deed(c.a, c.b.id, "saved")
        Grudge.deed(c.b, c.a.id, "saved")
    end
    c.wx = px + 60
    Places.remember(c.a, "water", c.wx, py - 60, z, c.wx, py - 59, "the test", Places.now())
    HN.Stance.testYou = {}
    Chat.testing, Chat.last, HN.WalkUp.ON = true, nil, false -- (v0.3.0: one of them came over to you in the middle of it)
    RT.say(player, "Overhear test: read what they say; about half a minute")
    RT.after(0.5, step)
end

return CT
