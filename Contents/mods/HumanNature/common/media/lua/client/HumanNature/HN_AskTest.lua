-- HN_AskTest.lua (v0.3.4): the one-press test of the useful things on the wheel (test window,
-- Routes page). Debug tool: a player never runs this. Best in a town, by a small building.
--
-- Ask test. God mode is on for it, Invisible off. Two friends with bats, one with bandages.
--   1. A zombie is put on you. You call "Help me!": they come and hit it.
--      (First, for eight seconds, you do not call, and nobody touches it: that is the old way.)
--   2. Your arm is cut. "Patch me up": the one with bandages comes and sees to it.
--   3. You are made hungry. "Food, water": the other one brings you bread.
--   4. You are put into a small building with one zombie in another room. "Clear building": they go
--      through every room, the zombie is dead, and they say it is clear.
--   5. The same building as your base. "Look around": they will not go through your things. As any
--      other building: they do look, and say what came of it.
--  * PASS: all five. FAIL: which. NOT RUN: no building of 3 to 14 rooms within 40 tiles; no room.
-- Your arm, god mode and place are as before at the end.
--
-- Call rate: on command only; a look every quarter second for at most nine minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "HumanNature/HN_Wheel"

local HN = HumanNature
local RT, Store, Party, Body, Order, Ask, Carry, Wheel = HN.RT, HN.Store, HN.Party, HN.Body, HN.Order, HN.Ask, HN.Carry, HN.Wheel
local PT = HN.PeopleTest

local AT = {}
HN.AskTest = AT
AT.MOST_S, AT.R = 520, 40

-- As the wheel does it: as loud as it has to be.
local function say(p, kind) local w = {} Wheel.read(p, w) Wheel.say(p, kind, w.far) end
local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
    HN.tryOnce("asktest.back", function()
        for i = 1, #c.zeds do local z = c.zeds[i] if not z:isDead() and z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        if c.arm ~= nil then
            c.player:getBodyDamage():SetBandaged(c.arm:getIndex(), false, 0, false, nil)
            c.arm:RestoreToFullHealth()
        end
        if c.hunger ~= nil then c.player:getStats():set(CharacterStat.HUNGER, c.hunger) end
        HN.Store.houses("yb")[HN.Grudge.key(c.player)] = c.yb
        c.player:setGodMod(c.god)
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end
local function last(c, i) local o = Order.last[c.made[i]] return o ~= nil and (tostring(o.what) .. " " .. tostring(o.why or "")) or "nothing" end
local function both(c) return last(c, 1) .. " / " .. last(c, 2) end
local function zombie(c, x, y, z)
    local q = createZombie(x + 0.5, y + 0.5, z, nil, 0, IsoDirections.S)
    c.zeds[#c.zeds + 1] = q
    return q
end
local function touched(q, h0) return q:isDead() or q:getHealth() < h0 - 0.001 or q:isKnockedDown() end

-- A small building near by: its definition and rooms.
local function building(px, py)
    local seen, best, bestD = {}, nil, nil
    for dx = -AT.R, AT.R, 3 do
        for dy = -AT.R, AT.R, 3 do
            local sq = getCell():getGridSquare(px + dx, py + dy, 0)
            local b = sq ~= nil and sq:getBuilding() or nil
            local def = b ~= nil and b:getDef() or nil
            if def ~= nil and not def:isUserDefined() and not seen[def:getIDString()] then
                seen[def:getIDString()] = true
                local n = def:getRooms():size()
                if n >= 3 and n <= 14 and (bestD == nil or dx * dx + dy * dy < bestD) then best, bestD = def, dx * dx + dy * dy end
            end
        end
    end
    return best
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "ask" then return end
    local now, p, n = HN.now(), c.player, c.n
    local function fail(text) shot("ask_fail") return done(c, "ASK TEST FAIL: " .. text) end
    local function again() RT.after(0.25, step) end
    for i = 1, 2 do if RT.bodies[c.made[i]] == nil then return done(c, "ASK TEST NOT RUN: one of them went away") end end
    -- (noted when it happens: the game uses a dead zombie again for a new one)
    if n >= 9 and c.zed ~= nil and c.zed:isDead() then c.dead = true end
    if now - c.start > AT.MOST_S * 1000 then return fail("still at step " .. n .. ", " .. both(c)) end
    if n == 0 then
        if now - c.start < 5000 then return again() end
        local sq = Body.findFreeSquare(math.floor(p:getX()), math.floor(p:getY()), c.z, 2, 4)
        if sq == nil then return done(c, "ASK TEST NOT RUN: no room for a zombie") end
        c.zed = zombie(c, sq:getX(), sq:getY(), c.z)
        c.at = now
    elseif n == 1 then
        if c.zed:getTarget() ~= p then c.zed:spotted(p, true) end
        if now - c.at < 1500 then return again() end -- (its health is dealt out after it is made)
        c.h0 = c.h0 or c.zed:getHealth()
        if touched(c.zed, c.h0) then c.before = true c.did[#c.did + 1] = "(they saw to it before you called)" c.n = 3 return again() end
        if now - c.at < 8000 then return again() end
        say(p, "help")
        c.at = now
    elseif n == 2 then
        if c.zed:getTarget() == nil and not touched(c.zed, c.h0) then c.zed:spotted(p, true) end
        if not c.pic and now - c.at > 2500 then c.pic = true shot("ask1") end
        if not touched(c.zed, c.h0) then
            if now - c.at > 18000 then return fail("you called for help, and nobody hit it: " .. both(c)) end
            return again()
        end
        c.did[#c.did + 1] = "help: they hit it after " .. HN.round((now - c.at) / 100) / 10 .. " s; before you called nobody did"
    elseif n == 3 then
        if not c.zed:isDead() then
            if now - c.at > 45000 then c.zed:removeFromWorld() c.zed:removeFromSquare() c.did[#c.did + 1] = "(it would not die)" else return again() end
        end
        c.at = now
    elseif n == 4 then
        if now - c.at < 4000 then return again() end
        p:setGodMod(false)
        c.arm = p:getBodyDamage():getBodyParts():get(2)
        c.arm:setCut(true)
        c.arm:setBleedingTime(10)
        say(p, "tend")
        c.at = now
    elseif n == 5 then
        if not c.pic2 and now - c.at > 4500 then c.pic2 = true shot("ask2") end
        if not c.arm:bandaged() then
            if now - c.at > 9000 * (c.asked or 1) and (c.asked or 1) < 4 then c.asked = (c.asked or 1) + 1 say(p, "tend") end -- (missed: asked again, as anybody would)
            if now - c.at > 45000 then return fail("nobody saw to your arm: " .. both(c)) end
            return again()
        end
        c.did[#c.did + 1] = "patch me up: done in " .. HN.round((now - c.at) / 1000) .. " s"
        c.hunger = p:getStats():get(CharacterStat.HUNGER)
        p:getStats():set(CharacterStat.HUNGER, 0.5)
        c.at = now
    elseif n == 6 then
        if now - c.at < 3000 then return again() end -- (the moodle comes a moment later)
        if HN.Give.yourNeed(p, "food") <= 0 then return done(c, "ASK TEST NOT RUN: you would not get hungry") end
        c.bread = p:getInventory():getCountTypeRecurse("Base.Bread")
        say(p, "feed")
        c.at, c.asked = now, 1
    elseif n == 7 then
        if p:getInventory():getCountTypeRecurse("Base.Bread") <= c.bread then
            if now - c.at > 9000 * c.asked and c.asked < 4 then c.asked = c.asked + 1 say(p, "feed") end
            if now - c.at > 45000 then return fail("nobody brought you food: " .. both(c)) end
            return again()
        end
        c.did[#c.did + 1] = "food: bread handed over in " .. HN.round((now - c.at) / 1000) .. " s"
        p:getStats():set(CharacterStat.HUNGER, c.hunger)
        p:setGodMod(true)
        local def = building(math.floor(p:getX()), math.floor(p:getY()))
        if def == nil then return done(c, "ASK TEST NOT RUN: no small building near for the last part") end
        local rds, a, b = def:getRooms(), nil, nil
        for i = 0, rds:size() - 1 do
            local r = rds:get(i)
            if r:getZ() == 0 then
                local sq = r:getFreeSquare()
                if sq ~= nil and a == nil then a = sq elseif sq ~= nil then b = sq end
            end
        end
        if a == nil or b == nil then return done(c, "ASK TEST NOT RUN: no room to stand in that building") end
        c.rooms, c.zsq, c.def = rds:size(), b, def:getIDString()
        p:teleportTo(a:getX() + 0.5, a:getY() + 0.5, 0)
        for i = 1, 2 do
            local rec, body = Store.get(c.made[i]), RT.bodies[c.made[i]]
            local sq = Body.findFreeSquare(a:getX(), a:getY(), 0, i - 1, 3) or a
            if rec.goalX ~= nil then HN.Walk.halt(body, rec) end
            body:setX(sq:getX() + 0.5) body:setY(sq:getY() + 0.5)
            body:setLastX(sq:getX() + 0.5) body:setLastY(sq:getY() + 0.5)
        end
        c.at = now
    elseif n == 8 then
        if now - c.at < 5000 then return again() end
        c.zed = zombie(c, c.zsq:getX(), c.zsq:getY(), 0)
        c.at = now
    elseif n == 9 then
        if now - c.at < 1500 then return again() end
        say(p, "clear")
        c.at = now
    elseif n == 10 then
        if not c.pic3 and now - c.at > 6000 then c.pic3 = true shot("ask3") end
        local cleared = false
        for i = 1, 2 do if string.find(last(c, i), "cleared", 1, true) then cleared = true end end
        if not cleared then
            if now - c.at > 110000 then return fail("the building was never clear: " .. both(c) .. ", zombie " .. (c.dead and "dead" or "alive")) end
            return again()
        end
        shot("ask4")
        -- (shoved out of the door and shut out: then it is clear)
        local sq = not c.dead and c.zed:getCurrentSquare() or nil
        local inside = sq ~= nil and sq:getBuilding() ~= nil and sq:getBuilding():getDef():getIDString() == c.def
        if inside then HN.dlog("ask test: the zombie is at " .. sq:getX() .. "," .. sq:getY() .. (c.zed:isOnFloor() and ", on the floor" or "")) end
        if inside then return fail("they were done, with a live zombie in there: " .. both(c) .. " of " .. c.rooms .. " rooms") end
        c.did[#c.did + 1] = "clear building: " .. c.rooms .. " rooms and a zombie in " .. HN.round((now - c.at) / 1000) .. " s"
        c.at = now
    elseif n == 11 then
        if now - c.at < 2500 then return again() end
        local all, key = HN.Store.houses("yb"), HN.Grudge.key(p)
        c.yb = all[key]
        all[key] = { [c.def] = HN.Feud.BASE_HOURS }
        say(p, "search")
        c.at = now
    elseif n == 12 then
        if now - c.at < 4000 then return again() end
        for i = 1, 2 do if RT.walkState(c.made[i]).ord ~= nil then return fail("in your own base, and one goes through the cupboards") end end
        if not string.find(both(c), "base", 1, true) then return fail("in your own base they said nothing of it: " .. both(c)) end
        c.did[#c.did + 1] = "look around, in your base: no"
        HN.Store.houses("yb")[HN.Grudge.key(p)] = nil
        for i = 1, 2 do HN.Stock.quiet[c.made[i]] = nil end -- (standing by for the test kept them from any searching)
        say(p, "search")
        c.at = now
    elseif n == 13 then
        if not string.find(both(c), "searched", 1, true) then
            if now - c.at > 200000 then return fail("asked to look around, they never came to an end: " .. both(c)) end
            return again()
        end
        if now - c.at > 175000 and not string.find(both(c), "got", 1, true) then return fail("asked to look around, they only ran out of time") end
        c.did[#c.did + 1] = "look around, elsewhere: " .. both(c) .. ", " .. HN.round((now - c.at) / 1000) .. " s"
        return done(c, "ASK TEST PASS")
    end
    c.n = n + 1
    again()
end

function AT.ask(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Ask test: a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    -- (open ground: in a yard they were all over the fences)
    local function open(x9, y9) local Fo = HN.Form return getCell():getGridSquare(x9, y9, z):getRoom() == nil and Fo.room(x9 + 0.5, y9 + 0.5, z, 1, 0, 7) >= 7 and Fo.room(x9 + 0.5, y9 + 0.5, z, -1, 0, 7) >= 7 and Fo.room(x9 + 0.5, y9 + 0.5, z, 0, 1, 7) >= 7 and Fo.room(x9 + 0.5, y9 + 0.5, z, 0, -1, 7) >= 7 end
    for try = 0, 120 do
        if try > 0 then
            local sq = Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), z, 1, 30)
            if sq ~= nil then x, y = sq:getX(), sq:getY() end
        end
        if open(x, y) then break end
        if try == 120 then return RT.say(player, "Ask test NOT RUN: no open ground near you") end
    end
    local c = { kind0 = "ask", player = player, made = {}, did = {}, zeds = {}, n = 0, start = HN.now(), at = HN.now(), x0 = player:getX(), y0 = player:getY(), z0 = z, z = z,
        god = player:isGodMod(), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    player:teleportTo(x + 0.5, y + 0.5, z)
    local who = HN.Grudge.key(player)
    for i = 1, 2 do
        local sq = Body.findFreeSquare(x, y, z, 3 + i, 8)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) Party.testing = false return RT.say(player, "Ask test NOT RUN: no room for two people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 60, kindness = 65, caution = 45, loner = 45, nerve = 75, temper = 50, pride = 40, honesty = 50, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        for k = #rec.tr, 1, -1 do local t = rec.tr[k] if t == "base:deaf" or t == "base:hardofhearing" or t == "base:hemophobic" then table.remove(rec.tr, k) end end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv = nil, nil, nil, nil, nil, nil, nil
        Carry.touch(rec)
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        if i == 1 then for _ = 1, 4 do Carry.put(rec, Carry.read(instanceItem("Base.Bandage"))) end end
        if i == 2 then for _ = 1, 3 do Carry.put(rec, Carry.read(instanceItem("Base.Bread"))) end end
        RT.standBy(rec.id)
        for _ = 1, 4 do HN.Grudge.deed(rec, who, "saved") end
        Party.join(rec, who, "love")
    end
    player:setGodMod(true)
    RT.talkTesting = c
    RT.say(player, "Ask test: hands off the keys; you call for help, for a bandage, and to clear a building. Up to nine minutes")
    RT.after(0.5, step)
end

return AT
