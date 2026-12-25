-- HN_SquadTest.lua (tactics-plan.md T6): one-press tests of a group that fights on the move (test
-- window, Routes page). Debug tool: a player never runs this. In the open, best in daylight. God mode is
-- on for it (for you, not for them), Invisible off. Hands off the keys.
--
-- Back-off test. Four friends with bats; you walk, and nine zombies come at the five of you. You walk
--   off, slowly. Somebody calls it; some go while the others hold, and they change over at least twice;
--   and after 25 seconds at least three of the four are still within 14 tiles of each other.
-- Get-up test. Three friends. One of them is knocked over, a friend stands beside them: they are pulled
--   up. Then again with a zombie coming: somebody goes for it.
-- Meeting-place test. You stop: within 25 seconds somebody says where to meet, and it is known to those
--   who were near. Then you are taken 45 tiles away, and they lose you: at least one goes to the place
--   and waits. You are put beside them: together again.
-- Draw-off test. Four friends, one of them with nerve and a good heart; two dozen zombies. That one draws
--   them off: at least three zombies more than were after them, 15 tiles away from the others.
-- Your place and god mode are as before at the end.
--
-- Call rate: on command only; a look every quarter second for at most three minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Party, Body, Form, Stand, Back, Carry = HN.RT, HN.Store, HN.Party, HN.Body, HN.Form, HN.Stand, HN.Back, HN.Carry
local PT = HN.PeopleTest

local ST = {}
HN.SquadTest = ST
ST.MOST_S = 180
ST.NAMES = { back = "BACK-OFF TEST", up = "GET-UP TEST", meet = "MEETING-PLACE TEST", lure = "DRAW-OFF TEST" }
ST.steps = {}

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function name(id) local r = Store.get(id) return r ~= nil and Store.fullName(r) or "somebody" end
local function dist(a, b) return math.sqrt(HN.dist2(a:getX(), a:getY(), b:getX(), b:getY())) end

local function done(c, text)
    Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
    if c.sayMs ~= nil then HN.Rally.SAY_MS = c.sayMs end
    HN.tryOnce("squadtest.back", function()
        ISTimedActionQueue.clear(c.player)
        for i = 1, #c.zeds do local z = c.zeds[i] if not z:isDead() and z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        c.player:setGodMod(c.god)
        c.player:teleportTo(c.x0, c.y0, c.z)
    end)
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, ST.NAMES[c.what] .. " " .. text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end
ST.done = done

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "squad" then return end
    if HN.now() - c.start > ST.MOST_S * 1000 then shot("squad_fail") return done(c, "FAIL: still at step " .. c.n) end
    for i = #c.zeds, 1, -1 do if c.zeds[i]:isDead() then table.remove(c.zeds, i) c.killed = c.killed + 1 end end -- (the game uses a dead one again)
    local text = ST.steps[c.what](c, HN.now(), c.player)
    if text == nil then return RT.after(0.25, step) end
    shot("squad_" .. c.what)
    done(c, text)
end

local function zombie(c, x, y, target)
    local q = createZombie(x, y, c.z, nil, 0, IsoDirections.S)
    c.zeds[#c.zeds + 1] = q
    if instanceof(target, "IsoPlayer") then q:setTarget(target) q:spotted(target, true)
    else HN.Chase.seat(q, Store.get(c.idOf[target]), HN.now(), target:getX(), target:getY(), c.z) end
    return q
end
ST.zombie = zombie
-- You walk so many tiles that way.
local function walk(c, dx, dy)
    local p = c.player
    ISTimedActionQueue.clear(p)
    local sq = getCell():getGridSquare(math.floor(p:getX() + dx), math.floor(p:getY() + dy), c.z)
    if sq ~= nil then ISTimedActionQueue.add(ISWalkToTimedAction:new(p, sq)) end
end
local function apart(c)
    local x, y, n, most = 0, 0, 0, 0
    for i = 1, #c.made do local b = RT.bodies[c.made[i]] if b ~= nil then x, y, n = x + b:getX(), y + b:getY(), n + 1 end end
    if n == 0 then return 99, 0 end
    for i = 1, #c.made do local b = RT.bodies[c.made[i]] if b ~= nil then most = math.max(most, math.sqrt(HN.dist2(b:getX(), b:getY(), x / n, y / n))) end end
    return most, n
end
-- How many of them are within 14 tiles of one of the others? (the one who has the most about them)
local function together(c)
    local most = 0
    for i = 1, #c.made do
        local a, n = RT.bodies[c.made[i]], 0
        for k = 1, #c.made do local b = RT.bodies[c.made[k]] if a ~= nil and b ~= nil and dist(a, b) <= 14 then n = n + 1 end end
        most = math.max(most, n)
    end
    return most
end
local function crowd(c, n, ahead)
    local p = c.player
    for i = 1, n do
        local b = RT.bodies[c.made[HN.mod(i, #c.made) + 1]]
        local sq = Body.findFreeSquare(math.floor(p:getX() + c.dx * (ahead + HN.mod(i, 3)) - c.dy * (i - n / 2)), math.floor(p:getY() + c.dy * (ahead + HN.mod(i, 3)) + c.dx * (i - n / 2)), c.z, 0, 2)
        if sq ~= nil and b ~= nil then zombie(c, sq:getX(), sq:getY(), HN.mod(i, 5) == 0 and p or b) end
    end
end

ST.steps.back = function(c, now, p)
    if c.n == 0 then
        if now - c.start < 4000 then return end
        walk(c, c.dx * 5, c.dy * 5)
        c.n, c.at = 1, now
    elseif c.n == 1 then
        if now - c.at < 4500 then return end
        crowd(c, 9, 10)
        c.n, c.at, c.turns, c.both, c.killed = 2, now, Back.count.turns, false, 0
    elseif c.n == 2 then
        local b = Back.plans[HN.Grudge.key(p)]
        if b ~= nil and c.called == nil then
            c.called = now
            c.did[#c.did + 1] = name(b.by) .. " calls it after " .. HN.round((now - c.at) / 1000) .. " s"
        end
        if c.called == nil then
            if now - c.at > 30000 then return "FAIL: nine zombies at five people, and nobody calls it (" .. c.killed .. " dead, the furthest " .. HN.round((apart(c))) .. " tiles off)" end
            return
        end
        if c.walkAt == nil or now - c.walkAt > 4000 then c.walkAt = now walk(c, -c.dx * 5, -c.dy * 5) end
        local go, hold = 0, 0
        for i = 1, #c.made do
            local o = RT.walkState(c.made[i]).part
            if o ~= nil and o.k == "back" then if o.role == "go" and not o.there then go = go + 1 else hold = hold + 1 end end
        end
        if go > 0 and hold > 0 then c.both = true if not c.pic then c.pic = true shot("squad_back1") end end
        if now - c.called < 25000 and #c.zeds > 0 then return end
        local most, n = apart(c)
        local turns = Back.count.turns - c.turns
        c.did[#c.did + 1] = turns .. " turns, " .. n .. " of 4 alive, the furthest " .. HN.round(most) .. " tiles from their middle, " .. c.killed .. " zombies dead"
        if not c.both then return "FAIL: nobody held while the others went" end
        if turns < 2 and #c.zeds > 3 then return "FAIL: they did not change over" end
        if together(c) < 3 then return "FAIL: they are all over the place" end
        return "PASS"
    end
end

ST.steps.up = function(c, now, p)
    local rec, body, st = Store.get(c.made[1]), RT.bodies[c.made[1]], RT.walkState(c.made[1])
    if rec == nil or body == nil then return "NOT RUN: one of them went away" end
    if c.n == 0 then
        if now - c.start < 5000 then return end
        -- (a harmless one far off, so that the group has its eyes open)
        local sq = Body.findFreeSquare(math.floor(p:getX() + c.dx * 12), math.floor(p:getY() + c.dy * 12), c.z, 0, 2)
        if sq ~= nil then local q = createZombie(sq:getX(), sq:getY(), c.z, nil, 0, IsoDirections.S) c.zeds[1] = q end
        HN.Bump.fall(body, rec, st, "knockback", "is knocked over", "a test")
        local b2 = RT.bodies[c.made[2]]
        HN.Walk.go(b2, Store.get(c.made[2]), RT.walkState(c.made[2]), math.floor(body:getX()) + 1, math.floor(body:getY()), c.z, nil, nil, "to a friend")
        c.n, c.at, c.ups = 1, now, Stand.count.ups
    elseif c.n == 1 then
        if st.down ~= nil and now - c.at < 9000 then return end
        if st.down ~= nil then return "FAIL: still on the ground after nine seconds" end
        c.did[#c.did + 1] = "up after " .. HN.round((now - c.at) / 100) / 10 .. " s, " .. (Stand.count.ups > c.ups and "pulled up by a friend" or "by themselves")
        if Stand.count.ups == c.ups then
            c.again = (c.again or 0) + 1
            if c.again >= 3 then return "FAIL: nobody lent a hand, three times" end
            c.n, c.start = 0, now - 2000
            return
        end
        c.n, c.at = 2, now
    elseif c.n == 2 then
        if now - c.at < 2500 then return end
        HN.Bump.fall(body, rec, st, "knockback", "is knocked over", "a test")
        c.q = zombie(c, math.floor(body:getX() + c.dx * 5), math.floor(body:getY() + c.dy * 5), body)
        c.n, c.at = 3, now
    elseif c.n == 3 then
        for i = 2, #c.made do
            local o = RT.walkState(c.made[i]).part
            if o ~= nil and (o.z == c.q or o.k == "cover" or o.whom == c.made[1]) then
                c.did[#c.did + 1] = "a zombie coming at them: " .. name(c.made[i]) .. " goes in after " .. HN.round((now - c.at) / 100) / 10 .. " s"
                return "PASS"
            end
        end
        if now - c.at > 8000 then return "FAIL: one lay there, a zombie came, and nobody minded" end
    end
end

ST.steps.meet = function(c, now, p)
    if c.n == 0 then
        if now - c.start < 3000 then return end
        c.sayMs, HN.Rally.SAY_MS = HN.Rally.SAY_MS, 0
        walk(c, c.dx * 4, c.dy * 4)
        c.n, c.at = 1, now
    elseif c.n == 1 then
        local n = 0
        for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil and r.party ~= nil and r.party.meet ~= nil then n = n + 1 c.meet = r.party.meet end end
        if n == 0 then
            if now - c.at > 30000 then return "FAIL: half a minute's halt, and nobody says where to meet" end
            return
        end
        c.did[#c.did + 1] = n .. " of " .. #c.made .. " know the place after " .. HN.round((now - c.at) / 1000) .. " s"
        -- (gone: too far to see or hear, and they have looked long enough)
        p:teleportTo(c.meet.x + c.dx * 45 + 0.5, c.meet.y + c.dy * 45 + 0.5, c.z)
        for i = 1, #c.made do
            local r, st = Store.get(c.made[i]), RT.walkState(c.made[i])
            local sq = Body.findFreeSquare(math.floor(c.meet.x - c.dx * 14), math.floor(c.meet.y - c.dy * 14), c.z, 0, 3)
            if RT.bodies[c.made[i]] ~= nil and sq ~= nil then
                RT.bodies[c.made[i]]:setX(sq:getX() + 0.5) RT.bodies[c.made[i]]:setY(sq:getY() + 0.5)
                RT.bodies[c.made[i]]:setLastX(sq:getX() + 0.5) RT.bodies[c.made[i]]:setLastY(sq:getY() + 0.5)
            end
            r.party.lost, st.pk, st.pd = HN.Places.now(), nil, nil
            HN.Goals.news(r.id)
        end
        c.n, c.at = 2, now
    elseif c.n == 2 then
        local there = nil
        for i = 1, #c.made do if RT.walkState(c.made[i]).rally ~= nil then there = c.made[i] end end
        if there == nil then
            if now - c.at > 45000 then return "FAIL: they lost you, and nobody went to the place" end
            return
        end
        c.did[#c.did + 1] = name(there) .. " is there after " .. HN.round((now - c.at) / 1000) .. " s"
        shot("squad_meet1")
        c.there = there
        local b = RT.bodies[there]
        p:teleportTo(b:getX() + 3, b:getY(), c.z)
        c.n, c.at = 3, now
    elseif c.n == 3 then
        local r = Store.get(c.there)
        if r ~= nil and r.party ~= nil and r.party.lost == nil then return "PASS" end
        if now - c.at > 20000 then return "FAIL: you stand beside them, and they do not know you" end
    end
end

ST.steps.lure = function(c, now, p)
    if c.n == 0 then
        if now - c.start < 4000 then return end
        local rec = Store.get(c.made[2])
        rec.pe.nerve, rec.pe.kindness = 95, 95
        walk(c, c.dx * 5, c.dy * 5)
        c.n, c.at = 1, now
    elseif c.n == 1 then
        if now - c.at < 4500 then return end
        crowd(c, 24, 10)
        c.n, c.at, c.turned = 2, now, HN.Lure.count.turned
    elseif c.n == 2 then
        for id in pairs(HN.Lure.on) do c.who = id end
        if c.who == nil then
            if now - c.at > 25000 then return "FAIL: two dozen zombies, and nobody draws them off (backed off instead: " .. tostring(Back.count.plans) .. ")" end
            return
        end
        local b = RT.bodies[c.who]
        c.fx, c.fy = b:getX(), b:getY()
        c.did[#c.did + 1] = name(c.who) .. " draws them off after " .. HN.round((now - c.at) / 1000) .. " s"
        c.n, c.at, c.far = 3, now, 0
    elseif c.n == 3 then
        local b = RT.bodies[c.who]
        if b ~= nil then c.far = math.max(c.far, math.sqrt(HN.dist2(b:getX(), b:getY(), c.fx, c.fy))) end
        if not c.pic and now - c.at > 5000 then c.pic = true shot("squad_lure1") end
        if HN.Lure.on[c.who] ~= nil and now - c.at < 60000 then return end
        local n = HN.Lure.count.turned - c.turned
        c.did[#c.did + 1] = n .. " more came after them, " .. HN.round(c.far) .. " tiles out, " .. (Store.get(c.who) ~= nil and "alive" or "dead")
        if n < 3 then return "FAIL: too few of them turned" end
        if c.far < 15 then return "FAIL: not far enough" end
        return "PASS"
    end
end

-- Open ground near you, 20 tiles of it one way and some to the sides: { x, y, dx, dy }.
function ST.ground(player, long)
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    for try = 0, 150 do
        local sq = try == 0 and getCell():getGridSquare(x, y, z) or Body.findFreeSquare(x, y, z, 1, 10 + math.floor(try / 4))
        if sq ~= nil and sq:getRoom() == nil then
            local sx, sy = sq:getX() + 0.5, sq:getY() + 0.5
            for _, w in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
                if Form.room(sx, sy, z, w[1], w[2], long) >= long and Form.room(sx, sy, z, -w[1], -w[2], 14) >= 14 and Form.room(sx, sy, z, -w[2], w[1], 6) >= 6 and Form.room(sx, sy, z, w[2], -w[1], 6) >= 6
                    and RT.edgeDist(sx + w[1] * 45, sy + w[2] * 45) > 5 then return { x = sx, y = sy, dx = w[1], dy = w[2] } end
            end
        end
    end
    return nil
end

function ST.go(player, what, n)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    local title = ST.NAMES[what]
    if RT.testBusy() then return RT.say(player, title .. ": a test is already running") end
    local z = math.floor(player:getZ())
    local g = ST.ground(player, 16)
    if g == nil then return RT.say(player, title .. " NOT RUN: no open ground near you") end
    local c = { kind0 = "squad", what = what, player = player, made = {}, did = {}, zeds = {}, idOf = {}, killed = 0, n = 0, start = HN.now(), x0 = player:getX(), y0 = player:getY(), z = z, dx = g.dx, dy = g.dy,
        god = player:isGodMod(), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    player:teleportTo(g.x, g.y, z)
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    local who = HN.Grudge.key(player)
    for i = 1, n do
        local sq = Body.findFreeSquare(math.floor(g.x), math.floor(g.y), z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) Party.testing = false player:teleportTo(c.x0, c.y0, z) return RT.say(player, title .. " NOT RUN: no room for " .. n .. " people") end
        c.made[i], c.idOf[body] = rec.id, rec.id
        for k, v in pairs({ trust = 60, kindness = 60, caution = 45, loner = 45, nerve = 65, temper = 50, pride = 40, honesty = 50, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
        Carry.touch(rec)
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        for _ = 1, 4 do HN.Grudge.deed(rec, who, "saved") end
        Party.join(rec, who, "love")
    end
    for i = 1, n do for k = 1, n do if i ~= k then for _ = 1, 2 do HN.Grudge.deed(Store.get(c.made[i]), c.made[k], "saved") end end end end
    player:setGodMod(true)
    RT.talkTesting = c
    RT.say(player, title .. ": hands off the keys. Up to three minutes")
    RT.after(0.5, step)
    return true
end

return ST
