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
-- Firefight test (T7). Two bands of three who have nothing to do with you, two pistols and a bat in each,
--   twelve tiles apart where there are walls near by. They have it out for 40 seconds. They take cover at
--   least twice, step out to shoot, and nobody shoots from behind the wall itself. Stand back and watch.
-- Gang-up test (T7). Four with bats against one: about two are at that one, the others stand round.
-- Going-round test (T8). Three with pistols against two ahead of them, and a third who stands out to the
--   side. Within 25 seconds somebody notices that one, says so, and one or two turn on them, not all.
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
ST.NAMES = { eyes = "GOING-ROUND TEST", fire = "FIREFIGHT TEST", gang = "GANG-UP TEST", back = "BACK-OFF TEST", up = "GET-UP TEST", meet = "MEETING-PLACE TEST", lure = "DRAW-OFF TEST" }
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
            if o ~= nil and o.k ~= "raise" and (o.z == c.q or o.k == "cover" or o.whom == c.made[1]) then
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
        c.n, c.at, c.turned, c.plans = 2, now, HN.Lure.count.turned, Back.count.plans
    elseif c.n == 2 then
        for id in pairs(HN.Lure.on) do c.who = id end
        if c.who == nil then
            if now - c.at > 25000 then return "FAIL: two dozen zombies, and nobody draws them off (backed off instead: " .. (Back.count.plans - c.plans) .. ")" end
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

---------------------------------------------------------------------------
-- People against people
---------------------------------------------------------------------------

local function armed(rec, gun)
    Carry.touch(rec)
    if not gun then return Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat"))) end
    local g = instanceItem("Base.Pistol")
    g:setCurrentAmmoCount(g:getMaxAmmo())
    g:setContainsClip(true)
    g:setRoundChambered(true)
    Carry.put(rec, Carry.read(g))
    for _ = 1, 2 do
        local m = instanceItem("Base.9mmClip")
        m:setCurrentAmmoCount(m:getMaxAmmo())
        Carry.put(rec, Carry.read(m))
    end
end
-- n people round (x, y) who belong together; guns: so many of them have a pistol.
local function band(c, x, y, n, guns, fx, fy, nerve)
    local l = {}
    for i = 1, n do
        local sq = Body.findFreeSquare(math.floor(x), math.floor(y), c.z, 0, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if rec ~= nil then c.made[#c.made + 1] = rec.id end
        if body == nil then return nil end
        for k, v in pairs({ trust = 60, kindness = 50, caution = 45, loner = 45, nerve = nerve or 75, temper = 55, pride = 50, honesty = 50, loyalty = 70, ambition = i == 1 and 80 or 40 }) do rec.pe[k] = v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
        armed(rec, i <= guns)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        body:faceLocationF(fx, fy)
        if i > 1 then
            for _ = 1, 4 do HN.Grudge.deed(rec, l[1], "saved") end
            Party.join(rec, l[1], "love")
        end
        l[i] = rec.id
    end
    return l
end
local function at(id, foe, began)
    local rec, body = Store.get(id), RT.bodies[id]
    if rec ~= nil and body ~= nil and Store.get(foe) ~= nil then HN.Feud.fightOn(body, rec, RT.walkState(id), foe, "a test", HN.now(), { began = began }) end
end

ST.steps.fire = function(c, now, p)
    local K = HN.Skirmish.count
    if c.n == 0 then
        if now - c.start < 4000 then return end
        for i = 1, 3 do at(c.a[i], c.b[1], i == 1) at(c.b[i], c.a[1]) end
        c.n, c.at, c.cover, c.out, c.broke, c.shots, c.wall, c.last = 1, now, K.cover, K.out, K.broke, 0, 0, {}
    elseif c.n == 1 then
        local fights = 0
        for i = 1, #c.made do
            local id = c.made[i]
            local st = RT.walkState(id)
            if Store.get(id) ~= nil and st.feud ~= nil and st.feud.mode == "fight" then fights = fights + 1 end
            if st.shotAt ~= nil and st.shotAt ~= c.last[id] then
                c.last[id], c.shots = st.shotAt, c.shots + 1
                if st.cov ~= nil and st.cov.phase == "in" and not st.cov.car then c.wall = c.wall + 1 end
            end
            if not c.pic and st.cov ~= nil and st.cov.phase == "in" then
                c.pic = true
                local b = RT.bodies[id]
                if b ~= nil then p:faceLocationF(b:getX(), b:getY()) end
                RT.after(0.6, function() shot("squad_fire1") end)
            end
        end
        if now - c.at < 40000 and fights > 0 then return end
        local alive = 0
        for i = 1, #c.made do if Store.get(c.made[i]) ~= nil then alive = alive + 1 end end
        c.did[#c.did + 1] = HN.round((now - c.at) / 1000) .. " s, " .. c.shots .. " shots, cover taken " .. (K.cover - c.cover) .. " times, stepped out " .. (K.out - c.out) .. " times, " .. (K.broke - c.broke) .. " had enough, " .. alive .. " of 6 alive"
        if K.cover - c.cover < 2 then return "FAIL: hardly anybody took cover" end
        if K.out - c.out < 1 then return "FAIL: nobody stepped out of it to shoot" end
        if c.wall > 1 then return "FAIL: they shoot from behind the wall itself (" .. c.wall .. ")" end
        return "PASS"
    end
end

ST.steps.eyes = function(c, now, p)
    local R = HN.Read.count
    if c.n == 0 then
        if now - c.start < 4000 then return end
        for i = 1, 3 do at(c.a[i], c.b[1], i == 1) end
        for i = 1, #c.b do at(c.b[i], c.a[1]) end
        c.n, c.at, c.round = 1, now, R.round
    elseif c.n == 1 then
        if R.round > c.round then
            c.did[#c.did + 1] = "noticed after " .. HN.round((now - c.at) / 1000) .. " s, " .. (HN.Read.last ~= nil and HN.Read.last.heard or 0) .. " others heard it"
            c.n, c.at, c.most = 2, now, 0
            return
        end
        local seen, side = false, RT.bodies[c.b[3]]
        for i = 1, 3 do local st = RT.walkState(c.a[i]) if HN.Meet.sees(st, c.b[3], now) then seen = true end end
        c.seen = c.seen or seen
        if side == nil then return "NOT RUN: the one to the side is gone" end
        if now - c.at > 25000 then return c.seen and "FAIL: somebody stood out to the side in plain sight for 25 s, and nobody said a thing" or "NOT RUN: nobody ever had the one to the side in sight" end
    elseif c.n == 2 then
        local n = 0
        for i = 1, 3 do local st = RT.walkState(c.a[i]) if st.feud ~= nil and st.feud.w == c.b[3] then n = n + 1 end end
        c.most = math.max(c.most, n)
        if now - c.at < 5000 then return end
        c.did[#c.did + 1] = c.most .. " of 3 turned on that one"
        if c.most < 1 then return "FAIL: nobody did anything about it" end
        if c.most > 2 then return "FAIL: all of them turned round" end
        return "PASS"
    end
end

ST.steps.gang = function(c, now, p)
    if c.n == 0 then
        if now - c.start < 4000 then return end
        for i = 1, 4 do at(c.a[i], c.b[1], i == 1) end
        at(c.b[1], c.a[1])
        c.n, c.at, c.sum, c.looks, c.round = 1, now, 0, 0, 0
    elseif c.n == 1 then
        local v = RT.bodies[c.b[1]]
        local vst = RT.walkState(c.b[1])
        local over = Store.get(c.b[1]) == nil or v == nil or vst.down ~= nil or vst.feud == nil or vst.feud.mode ~= "fight" or now - c.at > 25000
        if not over then
            local n = 0
            for i = 1, 4 do
                local b = RT.bodies[c.a[i]]
                if b ~= nil then
                    local d = dist(b, v)
                    if d < 1.8 then n = n + 1 elseif d < 5.5 and RT.walkState(c.a[i]).ring ~= nil then c.round = c.round + 1 end
                end
            end
            if n > 0 then c.sum, c.looks = c.sum + n, c.looks + 1 end
            if c.looks == 4 then p:faceLocationF(v:getX(), v:getY()) shot("squad_gang1") end
            return
        end
        c.did[#c.did + 1] = "on average " .. HN.round(c.sum / math.max(1, c.looks) * 10) / 10 .. " at that one over " .. c.looks .. " looks, the others round them in " .. c.round
        if c.looks < 3 then
            c.again = (c.again or 0) + 1
            return "NOT RUN: it was over before it began"
        end
        if c.sum / c.looks > 2.7 then return "FAIL: all of them at once" end
        if c.round < 3 then return "FAIL: nobody stood round" end
        return "PASS"
    end
end

function ST.fight(player, what)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    local title = ST.NAMES[what]
    if RT.testBusy() then return RT.say(player, title .. ": a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    -- twelve tiles of clear view, out of doors; for guns, walls near both ends
    local best = nil
    for try = 0, 260 do
        local sq = Body.findFreeSquare(x, y, z, 1, 6 + math.floor(try / 5))
        if sq ~= nil and sq:getRoom() == nil and best == nil then
            local sx, sy = sq:getX() + 0.5, sq:getY() + 0.5
            for _, w in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
                if best == nil and Form.room(sx, sy, z, w[1], w[2], 12) >= 12 then
                    local ex, ey = sx + w[1] * 12, sy + w[2] * 12
                    local ok = what == "gang"
                    if not ok then
                        local function near(ax, ay, bx, by)
                            local fake = { getX = function() return ax end, getY = function() return ay end, getZ = function() return z end }
                            local f = HN.Cover.find(fake, { id = "test" }, {}, { { x = bx, y = by } }, 10, HN.now())
                            return f ~= nil and f.px ~= nil
                        end
                        ok = near(sx, sy, ex, ey) and near(ex, ey, sx, sy)
                    end
                    if ok then best = { sx = sx, sy = sy, ex = ex, ey = ey, dx = w[1], dy = w[2] } end
                end
            end
        end
    end
    if best == nil then return RT.say(player, title .. " NOT RUN: no good place near you" .. (what == "fire" and " (it wants walls: go to a town)" or "")) end
    local c = { kind0 = "squad", what = what, player = player, made = {}, did = {}, zeds = {}, idOf = {}, killed = 0, n = 0, start = HN.now(), x0 = player:getX(), y0 = player:getY(), z = z,
        god = player:isGodMod(), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    player:setGodMod(true)
    -- (you, well to one side of it)
    local sq = Body.findFreeSquare(math.floor((best.sx + best.ex) / 2 - best.dy * 11), math.floor((best.sy + best.ey) / 2 + best.dx * 11), z, 0, 4)
    if sq ~= nil then player:teleportTo(sq:getX() + 0.5, sq:getY() + 0.5, z) end
    if what == "gang" then best.ex, best.ey = best.sx + best.dx * 5, best.sy + best.dy * 5 end
    c.a = band(c, best.sx, best.sy, what == "gang" and 4 or 3, what == "gang" and 0 or what == "eyes" and 3 or 2, best.ex, best.ey)
    c.b = c.a ~= nil and band(c, best.ex, best.ey, what == "gang" and 1 or what == "eyes" and 2 or 3, what == "gang" and 0 or 2, best.sx, best.sy, 95) or nil
    if what == "eyes" and c.b ~= nil then -- (one more of them, out to one side of the first three)
        local ox, oy = best.sx + best.dx * 3, best.sy + best.dy * 3
        for s = -1, 1, 2 do
            local sx2, sy2 = ox - best.dy * s * 10, oy + best.dx * s * 10
            if #c.b < 3 and Form.room(ox, oy, z, -best.dy * s, best.dx * s, 10) >= 9 then
                local l = band(c, sx2, sy2, 1, 1, best.sx, best.sy, 95)
                if l ~= nil then
                    c.b[3] = l[1]
                    local rec = Store.get(l[1])
                    for _ = 1, 4 do HN.Grudge.deed(rec, c.b[1], "saved") end
                    Party.join(rec, c.b[1], "love")
                end
            end
        end
        if #c.b < 3 then c.b = nil end
    end
    if c.b == nil then
        RT.dropPeople(c.made)
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        player:setGodMod(c.god)
        player:teleportTo(c.x0, c.y0, z)
        return RT.say(player, title .. " NOT RUN: no room for them")
    end
    RT.talkTesting = c
    RT.say(player, title .. ": hands off the keys, and watch. Under a minute")
    RT.after(0.5, step)
    return true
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
