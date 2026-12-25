-- HN_StandTest.lua (v0.3.7): the one-press test of standing together against the dead (test window,
-- Routes page; HN_Stand). Debug tool: a player never runs this. Best in a town, by a small building.
-- God mode is on for it, Invisible off.
--
-- Hold test. Three friends with bats, one of them with an empty pistol and rounds as well.
--   1. In the open, three zombies are put on you, and you walk about. You do not call. The first
--      friend goes in within six seconds. At least two friends go in, each
--      for another one, and all three zombies die.
--   2. The one with the pistol reloads while one more comes. Somebody steps in front of them, or
--      takes the zombie.
--   3. You are put into a room; the dead are (as far as they know) beyond its door. One stands in
--      the way in, the others behind.
--   4. One zombie comes through at the one in front, who is out of breath. A fresh one takes over.
--  * PASS: all four. FAIL: which. NOT RUN: no open ground, no room with a door within 40 tiles.
-- Your place and god mode are as before at the end.
--
-- Call rate: on command only; a look every quarter second for at most four minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Party, Body, Form, Stand, Carry, Order = HN.RT, HN.Store, HN.Party, HN.Body, HN.Form, HN.Stand, HN.Carry, HN.Order
local PT = HN.PeopleTest

local ST = {}
HN.StandTest = ST
ST.MOST_S, ST.R = 240, 40

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Form.testDead, Stand.debug = nil, nil
    Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
    HN.tryOnce("standtest.back", function()
        for i = 1, #c.zeds do local z = c.zeds[i] if not z:isDead() and z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        c.player:setGodMod(c.god)
        c.player:teleportTo(c.x0, c.y0, c.z)
    end)
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end
local function name(id) return Store.fullName(Store.get(id)) end
local function zombie(c, x, y, z, target)
    local q = createZombie(x, y, z, nil, 0, IsoDirections.S)
    c.zeds[#c.zeds + 1] = q
    q:setTarget(target)
    if instanceof(target, "IsoPlayer") then q:spotted(target, true) end
    return q
end
local function put(id, x, y)
    local rec, body = Store.get(id), RT.bodies[id]
    if rec.goalX ~= nil then HN.Walk.halt(body, rec) end
    body:setX(x + 0.5) body:setY(y + 0.5)
    body:setLastX(x + 0.5) body:setLastY(y + 0.5)
end

-- A room with a way out through a door and three free squares before it: { x, y (you), door }.
local function room(px, py)
    local seen, best, bestD = {}, nil, nil
    for dx = -ST.R, ST.R, 3 do
        for dy = -ST.R, ST.R, 3 do
            local sq = getCell():getGridSquare(px + dx, py + dy, 0)
            local r = sq ~= nil and sq:getRoom() or nil
            local d2 = dx * dx + dy * dy
            if r ~= nil and Body.isStandable(sq) and (bestD == nil or d2 < bestD) then
                for _, w in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    local _, _, ix, iy, sx, sy = Order.doorAhead(px + dx + 0.5, py + dy + 0.5, 0, w[1], w[2], 5)
                    if ix ~= nil then
                        local ux, uy = ix - sx * 3, iy - sy * 3
                        local out = getCell():getGridSquare(math.floor(ix + sx * 2), math.floor(iy + sy * 2), 0)
                        if Form.room(ix, iy, 0, -sx, -sy, 3) >= 3 and Form.room(ix - sx * 1.7, iy - sy * 1.7, 0, -sy, sx, 1) >= 1 and Form.room(ix - sx * 1.7, iy - sy * 1.7, 0, sy, -sx, 1) >= 1 and out ~= nil and Body.isStandable(out) then
                            best, bestD = { x = ux, y = uy, ix = ix, iy = iy, sx = sx, sy = sy }, d2
                        end
                    end
                end
            end
        end
    end
    return best
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "hold" then return end
    local now, p, n = HN.now(), c.player, c.n
    local function fail(text) shot("stand_fail") return done(c, "HOLD TEST FAIL: " .. text) end
    local function again() RT.after(0.25, step) end
    for i = 1, 3 do if RT.bodies[c.made[i]] == nil then return done(c, "HOLD TEST NOT RUN: one of them went away") end end
    if now - c.start > ST.MOST_S * 1000 then return fail("still at step " .. n) end
    for i = 1, #c.zeds do if not c.dead[i] and c.zeds[i]:isDead() then c.dead[i] = true end end -- (the game uses a dead one again)
    local key = HN.Grudge.key(p)
    if n == 0 then
        if now - c.start < 5000 then return again() end
        for i = 1, 3 do zombie(c, p:getX() + (i - 2) * 1.6, p:getY() + 4.5, c.z, p) end
        c.at, c.went, c.which, c.hx, c.hy = now, {}, {}, p:getX(), p:getY()
    elseif n == 1 then
        for i = 1, 3 do
            local o = RT.walkState(c.made[i]).part
            if o ~= nil and o.k == "mates" then c.first = c.first or now - c.at c.went[c.made[i]] = true c.which[o.z] = true end
            -- (seen in game: with only a target given, three stood where they were for half a minute)
            if not c.dead[i] and c.zeds[i]:getTarget() == nil and c.zeds[i]:getCurrentSquare() ~= nil then c.zeds[i]:spotted(p, true) end
        end
        -- (you move about, as a player does: away from them at a walk, and back again)
        if c.walkAt == nil or now - c.walkAt > 3500 then
            c.walkAt, c.side = now, -(c.side or -1)
            local sq = getCell():getGridSquare(math.floor(c.hx), math.floor(c.hy - (c.side > 0 and 5 or 0)), c.z)
            ISTimedActionQueue.clear(p)
            if sq ~= nil then ISTimedActionQueue.add(ISWalkToTimedAction:new(p, sq)) end
        end
        if not c.pic and now - c.at > 4000 then c.pic = true shot("stand1") end
        if not (c.dead[1] and c.dead[2] and c.dead[3]) then
            if now - c.at > 60000 then return fail("three zombies on you: " .. ((c.dead[1] and 1 or 0) + (c.dead[2] and 1 or 0) + (c.dead[3] and 1 or 0)) .. " dead after a minute") end
            return again()
        end
        local a, b = 0, 0
        for _ in pairs(c.went) do a = a + 1 end
        for _ in pairs(c.which) do b = b + 1 end
        if a < 2 or b < 2 then return fail("three zombies on you: " .. a .. " friends went in, for " .. b .. " of them") end
        if c.first == nil or c.first > 6000 then return fail("three zombies on you: the first friend went in after " .. HN.round((c.first or 0) / 1000) .. " s") end
        c.did[#c.did + 1] = "three on you, nobody called: " .. a .. " went in for " .. b .. " of them, the first after " .. HN.round(c.first / 100) / 10 .. " s, all dead in " .. HN.round((now - c.at) / 1000) .. " s"
        c.at = now
    elseif n == 2 then
        ISTimedActionQueue.clear(p)
        if now - c.at < 6000 then return again() end
        local id = c.made[1]
        local rec, body, st = Store.get(id), RT.bodies[id], RT.walkState(id)
        local bat = Carry.best(rec, function(e) if e.wd ~= nil and not e.g then return 1 end return nil end)
        if bat ~= nil then Carry.drop(rec, bat) end
        HN.Fight.forgetHeld(id)
        HN.Gun.draw(body, rec, st)
        if not HN.Gun.reload(body, rec, st, now) then
            c.tries = (c.tries or 0) + 1
            if c.tries > 20 then return done(c, "HOLD TEST NOT RUN: the pistol could not be reloaded (" .. tostring(HN.Fight.weapon(id, body) and HN.Fight.weapon(id, body).name) .. ")") end
            return again()
        end
        local x, y = body:getX(), body:getY()
        c.cz = zombie(c, x + 5, y, c.z, body)
        for i = 2, 3 do RT.walkState(c.made[i]).partNo = nil end
        c.covers, c.at = Stand.count.covers, now
        Form.testDead = { x = { x + 5 }, y = { y }, z = { c.z }, t = { now + 20000 } }
    elseif n == 3 then
        local helped = Stand.count.covers > c.covers
        for i = 2, 3 do local o = RT.walkState(c.made[i]).part if o ~= nil and (o.k == "cover" or o.z == c.cz) then helped = true end end
        if not helped and c.dead[4] and (c.alone or 0) < 3 then -- (they saw to it themselves before anybody was needed: once more)
            c.alone = (c.alone or 0) + 1
            table.remove(c.zeds, 4)
            c.dead[4], c.n, c.at = nil, 2, now
            return again()
        end
        if not helped then
            if now - c.at > 9000 then return fail("one was reloading with a zombie coming, and nobody minded") end
            return again()
        end
        shot("stand2")
        c.did[#c.did + 1] = "one reloading: covered after " .. HN.round((now - c.at) / 100) / 10 .. " s"
        Form.testDead = nil
        c.at = now
    elseif n == 4 then
        if not c.dead[4] and now - c.at < 30000 then return again() end
        if not c.dead[4] then c.zeds[4]:removeFromWorld() c.zeds[4]:removeFromSquare() c.dead[4] = true end
        local r = room(math.floor(p:getX()), math.floor(p:getY()))
        if r == nil then return done(c, "HOLD TEST NOT RUN: no room with a door near for the rest") end
        c.r = r
        p:teleportTo(r.x, r.y, 0)
        -- (them about you in that room, clear of your way to the door)
        local rm, spots = getCell():getGridSquare(math.floor(r.x), math.floor(r.y), 0):getRoom(), {}
        for dx = -4, 4 do
            for dy = -4, 4 do
                local x, y = math.floor(r.x) + dx, math.floor(r.y) + dy
                local sq = getCell():getGridSquare(x, y, 0)
                local side = math.abs(dx * r.sy - dy * r.sx)
                if side >= 1 and sq ~= nil and sq:getRoom() == rm and Body.isStandable(sq) then spots[#spots + 1] = { x = x, y = y, d = dx * dx + dy * dy } end
            end
        end
        if #spots < 3 then return done(c, "HOLD TEST NOT RUN: no room for three people by that door") end
        table.sort(spots, function(a, b) return a.d < b.d end)
        for i = 1, 3 do
            put(c.made[i], spots[i].x, spots[i].y)
            local st = RT.walkState(c.made[i])
            st.outTill, st.zk = nil, nil -- (they were put here: what they knew of the street says nothing about this room)
        end
        -- (you walk in, as a player does: people take up a shape by your steps. Two on, two back)
        ISTimedActionQueue.clear(p)
        for _, k in ipairs({ 2, 0 }) do
            local sq = getCell():getGridSquare(math.floor(r.x + r.sx * k), math.floor(r.y + r.sy * k), 0)
            if sq ~= nil then ISTimedActionQueue.add(ISWalkToTimedAction:new(p, sq)) end
        end
        local rec = Store.get(c.made[1])
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        c.at = now
    elseif n == 5 then
        Form.testDead = { x = { c.r.ix + c.r.sx * 5 }, y = { c.r.iy + c.r.sy * 5 }, z = { 0 }, t = { now + 2000 } }
        local g = Form.groups[key]
        local holder, near, behind = nil, 0, 0
        if g ~= nil and g.kind == "door" then
            for i = 1, 3 do
                local b = RT.bodies[c.made[i]]
                local back = (c.r.ix - b:getX()) * c.r.sx + (c.r.iy - b:getY()) * c.r.sy
                if g.slot[c.made[i]] == 1 and math.sqrt(HN.dist2(b:getX(), b:getY(), c.r.ix, c.r.iy)) <= 1.3 then holder = c.made[i] elseif back > 0.7 then behind = behind + 1 end
            end
        end
        if holder == nil or behind < 2 then
            c.okAt = nil
            if now - c.at > 25000 then return fail("the dead beyond the door: " .. tostring(g and g.kind) .. ", " .. (holder ~= nil and "one" or "nobody") .. " in the way in, " .. behind .. " behind") end
            return again()
        end
        c.okAt = c.okAt or now
        if now - c.okAt < 2500 then return again() end
        shot("stand3")
        c.holder = holder
        c.did[#c.did + 1] = "the door: " .. name(holder) .. " in the way in, two behind, after " .. HN.round((c.okAt - c.at) / 1000) .. " s"
        c.swaps = Stand.count.swaps
        zombie(c, c.r.ix + c.r.sx * 2, c.r.iy + c.r.sy * 2, 0, RT.bodies[holder])
        c.at = now
    elseif n == 6 then
        Form.testDead = { x = { c.r.ix + c.r.sx * 5 }, y = { c.r.iy + c.r.sy * 5 }, z = { 0 }, t = { now + 2000 } }
        RT.walkState(c.holder).breathLv = 3
        if Stand.count.swaps == c.swaps then
            if c.dead[5] then zombie(c, c.r.ix + c.r.sx * 2, c.r.iy + c.r.sy * 2, 0, RT.bodies[c.holder]) c.dead[5] = nil c.zeds[5] = table.remove(c.zeds) end
            if now - c.at > 25000 then
                -- (was anybody free to? The others may have more of the dead on them than the test sent)
                local free = false
                local hb = RT.bodies[c.holder]
                for i = 1, 3 do
                    local b, st = RT.bodies[c.made[i]], RT.walkState(c.made[i])
                    if c.made[i] ~= c.holder and not st.stand and not st.fleeing and st.part == nil and HN.dist2(b:getX(), b:getY(), hb:getX(), hb:getY()) <= Stand.SWAP_R * Stand.SWAP_R then free = true end
                end
                if not free then return done(c, "HOLD TEST NOT RUN: the others were fighting, nobody was free to take over") end
                return fail("the one in front was worn out for 25 s, and nobody took over")
            end
            return again()
        end
        shot("stand4")
        c.did[#c.did + 1] = "worn out: somebody took over after " .. HN.round((now - c.at) / 100) / 10 .. " s"
        return done(c, "HOLD TEST PASS")
    end
    c.n = n + 1
    again()
end

function ST.stand(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Hold test: a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local function open(x9, y9) return getCell():getGridSquare(x9, y9, z):getRoom() == nil and Form.room(x9 + 0.5, y9 + 0.5, z, 1, 0, 7) >= 7 and Form.room(x9 + 0.5, y9 + 0.5, z, -1, 0, 7) >= 7 and Form.room(x9 + 0.5, y9 + 0.5, z, 0, 1, 7) >= 7 and Form.room(x9 + 0.5, y9 + 0.5, z, 0, -1, 7) >= 7 end
    for try = 0, 120 do
        if try > 0 then
            local sq = Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), z, 1, 30)
            if sq ~= nil then x, y = sq:getX(), sq:getY() end
        end
        if open(x, y) then break end
        if try == 120 then return RT.say(player, "Hold test NOT RUN: no open ground near you") end
    end
    local c = { kind0 = "hold", player = player, made = {}, did = {}, zeds = {}, dead = {}, n = 0, start = HN.now(), x0 = player:getX(), y0 = player:getY(), z = z,
        god = player:isGodMod(), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    player:teleportTo(x + 0.5, y + 0.5, z)
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    local who = HN.Grudge.key(player)
    for i = 1, 3 do
        local sq = Body.findFreeSquare(x, y, z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) Party.testing = false return RT.say(player, "Hold test NOT RUN: no room for three people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 60, kindness = 65, caution = 45, loner = 45, nerve = 78, temper = 50, pride = 40, honesty = 50, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
        Carry.touch(rec)
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        if i == 1 then
            local gun = instanceItem("Base.Pistol")
            gun:setCurrentAmmoCount(0)
            gun:setRoundChambered(false)
            Carry.put(rec, Carry.read(gun))
            local mag = instanceItem("Base.9mmClip")
            mag:setCurrentAmmoCount(10)
            Carry.put(rec, Carry.read(mag))
        end
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        for _ = 1, 4 do HN.Grudge.deed(rec, who, "saved") end
        Party.join(rec, who, "love")
    end
    for i = 1, 3 do for k = 1, 3 do if i ~= k then for _ = 1, 2 do HN.Grudge.deed(Store.get(c.made[i]), c.made[k], "saved") end end end end
    player:setGodMod(true)
    RT.talkTesting = c
    -- (once a second at most for each: what somebody who does not hold goes by)
    Stand.debug = function(rec, st, steady, now)
        if st.standDebugAt ~= nil and now - st.standDebugAt < 1000 then return end
        st.standDebugAt = now
        local g = Stand.groups[who]
        if g == nil or (g.n or 0) == 0 and g.odds == nil then return end
        HN.log("hold? " .. name(rec.id) .. ": steady " .. tostring(steady) .. ", odds " .. tostring(g.odds ~= nil and HN.round(g.odds * 100) / 100) .. ", after them " .. tostring(g.n) .. ", looked " .. (now - (g.at or 0)) .. " ms ago, panic " .. HN.Panic.level(st) .. ", pressure " .. tostring(st.prBand) .. ", running " .. tostring(player:isRunning()))
    end
    RT.say(player, "Hold test: hands off the keys; zombies come at you, then a door is held. Up to four minutes")
    RT.after(0.5, step)
end

return ST
