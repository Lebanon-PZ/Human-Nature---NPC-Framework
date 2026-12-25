-- HN_TogetherTest.lua (v0.2.113): the one-press test of travelling together (test window, People
-- page). Debug tool: a player never runs this.
--
-- Together test. Stand near a building, Invisible off. Somebody is made beside you.
--   1. As a stranger they are asked along: no, and why.
--   2. You have saved them twice (put into their memory): yes.
--   3. You walk by yourself (the game's own walking): eight tiles off, through the nearest door,
--      and back out round the corner to where you began. They must be beside you each time you
--      stop, never put there: no step of theirs longer than a person's.
--   4. Asked to wait, they stay while you walk off; asked to come, they come. Then you part.
--   5. Two survivors, put together: one is sent off, the other keeps up.
--  * PASS: all of it. FAIL: which, and how far off they were.
--  * NOT RUN: no open ground, or nowhere to walk to.
--
-- Call rate: on command only; a look every quarter second for at most two minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_PeopleTest"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Talk, UI, Grudge, Party, Body = HN.RT, HN.Store, HN.Talk, HN.TalkUI, HN.Grudge, HN.Party, HN.Body
local PT = HN.PeopleTest

local GT = {}
HN.TogetherTest = GT
GT.MOST_S = 180
GT.THERE = 5       -- beside you: this near
GT.CATCH_S = 14    -- ... within so long of your stopping
GT.LEG_S = 25

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    HN.Stance.test, HN.Stance.testYou, Party.testing = nil, nil, false
    if c.walkUp ~= nil then HN.WalkUp.ON = c.walkUp end
    if UI.open ~= nil then UI.close("closed") end
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil then r.party = nil end
    end
    Party.touch()
    PT.finish(c, text)
end
local function plain(rec, pe)
    for k, v in pairs({ trust = 50, kindness = 55, caution = 45, loner = 45, nerve = 55, temper = 40, pride = 40, honesty = 50, loyalty = 50, ambition = 50 }) do rec.pe[k] = v end
    for k, v in pairs(pe or {}) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.tk, rec.party, rec.partyNo = nil, nil, nil, nil, nil, nil, nil
end

-- Where you will walk: a list of squares.
local function legs(p)
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local out = {}
    local home = getCell():getGridSquare(x, y, z)
    for _ = 1, 30 do
        local sq = Body.findFreeSquare(x, y, z, 5, 9) -- (in the same room: a glass wall is clear to look through)
        if sq ~= nil and home ~= nil and sq:getRoom() == home:getRoom() and tostring(LosUtil.lineClear(getCell(), x, y, z, sq:getX(), sq:getY(), z, false)) == "Clear" then out[1] = sq break end
    end
    local gx, gy = HN.Walk.findDoorRoute(x, y, z, 16)
    if gx ~= nil then
        local q = getCell():getGridSquare(gx, gy, z)
        if q ~= nil then out[#out + 1] = q end
    end
    out[#out + 1] = home
    return out, gx ~= nil
end
local function walkYou(c, sq)
    ISTimedActionQueue.clear(c.player)
    ISTimedActionQueue.add(ISWalkToTimedAction:new(c.player, sq))
    c.to, c.legAt, c.stopAt = sq, HN.now(), nil
end
local function arrived(c, now)
    local p = c.player
    if HN.dist2(p:getX(), p:getY(), c.to:getX() + 0.5, c.to:getY() + 0.5) <= 1.2 then return true end
    if now - c.legAt > (c.leg == 1 and 14 or GT.LEG_S) * 1000 then return nil end
    -- (the game leaves off walking you now and then: again)
    if now - c.legAt > 1500 and not p:isPlayerMoving() and (c.againAt == nil or now - c.againAt > 2000) then
        c.againAt = now
        ISTimedActionQueue.add(ISWalkToTimedAction:new(p, c.to))
    end
    return false
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "together" then return end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local now, p, n = HN.now(), c.player, c.n
    local function so() return #c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "" end
    local function fail(text) shot("together_fail") return done(c, "TOGETHER TEST FAIL: " .. text .. so()) end
    if rec == nil or body == nil then return done(c, "TOGETHER TEST NOT RUN: they went away" .. so()) end
    if now - c.start > GT.MOST_S * 1000 then return fail("still at step " .. n .. " after " .. GT.MOST_S .. " s") end
    local st = RT.walkState(c.id)
    local x, y = body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(x, y, p:getX(), p:getY()))
    -- (nobody is ever put anywhere)
    if c.lx ~= nil then
        local s = math.sqrt(HN.dist2(x, y, c.lx, c.ly))
        if s > (c.most or 0) then c.most = s end
        if s > 4 then return fail("they went " .. HN.round(s) .. " tiles in a quarter second") end
    end
    c.lx, c.ly = x, y
    if n == 0 then
        local why = UI.talkTo(c.id, "road.come")
        if why ~= nil then return done(c, "TOGETHER TEST NOT RUN: they can't talk now (" .. why .. ")") end
        if rec.party ~= nil then return fail("a stranger came along: " .. table.concat(UI.win.lines, " ")) end
        c.did[1] = "a stranger, asked along: \"" .. table.concat(UI.win.lines, " ") .. "\""
        c.wait = now + 1500
    elseif n == 1 then
        if now < c.wait then return RT.after(0.25, step) end
        for _ = 1, 2 do Grudge.deed(rec, Grudge.key(p), "saved") end
        Talk.bring(c.id, "road.come")
        UI.refill()
        if rec.party == nil then return fail("you saved them twice, and: " .. table.concat(UI.win.lines, " ")) end
        c.did[2] = "saved twice: \"" .. table.concat(UI.win.lines, " ") .. "\""
        c.wait = now + 1500
    elseif n == 2 then
        if now < c.wait then return RT.after(0.25, step) end
        shot("together1")
        UI.close("closed")
        local door
        c.legs, door = legs(p)
        c.door, c.leg = door, 1
        if #c.legs < 2 then return done(c, "TOGETHER TEST NOT RUN: nowhere to walk to" .. so()) end
        walkYou(c, c.legs[1])
    elseif n == 3 then
        if c.stopAt == nil then
            local a = arrived(c, now)
            if a == nil and c.leg == 1 and (c.tries or 0) < 3 then -- (the game finds you no way there: somewhere else, then)
                c.tries = (c.tries or 0) + 1
                c.legs, c.door = legs(p)
                walkYou(c, c.legs[1])
                return RT.after(0.25, step)
            end
            if a == nil then return done(c, "TOGETHER TEST NOT RUN: you could not walk to " .. c.to:getX() .. "," .. c.to:getY() .. so()) end
            c.far = math.max(c.far or 0, d)
            if a then c.stopAt = now end
            return RT.after(0.25, step)
        end
        local inside = HN.Places.buildingOf(p:getCurrentSquare()) == nil or select(2, HN.Places.buildingOf(p:getCurrentSquare())) == select(2, HN.Places.buildingOf(body:getCurrentSquare()))
        if d > GT.THERE or not inside then
            if now - c.stopAt > GT.CATCH_S * 1000 then return fail("on leg " .. c.leg .. " they were " .. HN.round(d) .. " tiles off " .. GT.CATCH_S .. " s after you stopped (" .. (rec.party == nil and "parted" or rec.party.lost ~= nil and "lost you" or st.goal ~= nil and "busy with " .. st.goal.name or "doing nothing") .. ")") end
            return RT.after(0.25, step)
        end
        if c.caught ~= c.leg then
            c.caught = c.leg
            c.longest = math.max(c.longest or 0, (now - c.stopAt) / 1000)
        end
        if not c.pic and c.leg == 1 then
            p:faceLocationF(x, y)
            if now - c.stopAt < 2500 then return RT.after(0.25, step) end
            c.pic = true
            shot("together2")
        end
        if not c.pic2 and c.door and c.leg == #c.legs - 1 then
            if now - c.stopAt > 1200 then p:faceLocationF(x, y) end -- (the game draws nobody behind you)
            if now - c.stopAt < 3000 then return RT.after(0.25, step) end
            c.pic2 = true
            shot("together3")
        end
        if c.leg < #c.legs then
            c.leg = c.leg + 1
            walkYou(c, c.legs[c.leg])
            return RT.after(0.25, step)
        end
        c.did[#c.did + 1] = "over " .. #c.legs .. " walks" .. (c.door and ", one through a door," or "") .. " they were beside you within " .. HN.round(c.longest * 10) / 10 .. " s of each stop, at most " .. HN.round(c.far) .. " tiles behind"
        c.wait = now + 1500
    elseif n == 4 then
        if now < c.wait then return RT.after(0.25, step) end
        Party.stay(rec, x, y, body:getZ())
        c.sx, c.sy = x, y
        walkYou(c, c.legs[1])
    elseif n == 5 then
        local a = arrived(c, now)
        if a == nil then return done(c, "TOGETHER TEST NOT RUN: you could not walk off" .. so()) end
        if not a then return RT.after(0.25, step) end
        local off = math.sqrt(HN.dist2(x, y, c.sx, c.sy))
        if off > 3.5 then return fail("asked to wait, they went " .. HN.round(off) .. " tiles (at " .. math.floor(x) .. "," .. math.floor(y) .. ", asked at " .. math.floor(c.sx) .. "," .. math.floor(c.sy) .. ", " .. (st.goal ~= nil and st.goal.name or "no goal") .. (rec.party ~= nil and rec.party.stay ~= nil and ", still asked to wait" or ", no longer asked to wait") .. (rec.goalX ~= nil and ", on the way to " .. math.floor(rec.goalX) .. "," .. math.floor(rec.goalY) or "") .. ")") end
        Party.stay(rec, nil)
        c.wait = now + 14000
    elseif n == 6 then
        if d > GT.THERE then
            if now > c.wait then return fail("asked to come on, they were still " .. HN.round(d) .. " tiles off after 14 s") end
            return RT.after(0.25, step)
        end
        c.did[#c.did + 1] = "asked to wait they waited, asked to come they came"
        Party.leave(rec, "the test", true)
        -- two of them
        local other = RT.spawnInSight(p, 2)
        if other == nil then return done(c, "TOGETHER TEST NOT RUN: no room for a second one" .. so()) end
        c.made[#c.made + 1] = other.id
        plain(other)
        RT.standBy(other.id)
        c.oid = other.id
        local ox, oy = c.legs[#c.legs]:getX(), c.legs[#c.legs]:getY()
        Party.join(other, rec.id, "love")
        c.far = 0
        c.tx, c.ty = ox, oy
        if HN.dist2(x, y, ox + 0.5, oy + 0.5) < 36 then c.tx, c.ty = c.legs[1]:getX(), c.legs[1]:getY() end
        if HN.dist2(x, y, c.tx + 0.5, c.ty + 0.5) < 25 then c.tx, c.ty = c.legs[2]:getX(), c.legs[2]:getY() end
        c.lx = nil
        HN.Walk.go(body, rec, st, c.tx, c.ty, math.floor(p:getZ()), nil, nil, "together test")
        c.wait = now + 60000
    elseif n == 7 then
        local o, ob = Store.get(c.oid), RT.bodies[c.oid]
        if o == nil or ob == nil then return done(c, "TOGETHER TEST NOT RUN: the second one went away" .. so()) end
        local e = math.sqrt(HN.dist2(x, y, ob:getX(), ob:getY()))
        c.far = math.max(c.far, e)
        p:faceLocationF((x + ob:getX()) / 2, (y + ob:getY()) / 2)
        if not c.pic4 and rec.goalX ~= nil and now > c.wait - 56000 then
            c.pic4 = true
            shot("together4")
        end
        if rec.goalX == nil and c.oneThere == nil then
            c.oneThere = true
            c.wait = now + GT.CATCH_S * 1000
        end
        if rec.goalX ~= nil or e > GT.THERE then
            if now > c.wait then return fail("two survivors together: one went, and the other was " .. HN.round(e) .. " tiles off " .. (c.oneThere and GT.CATCH_S .. " s after they stopped" or "after a minute")) end
            return RT.after(0.25, step)
        end
        c.did[#c.did + 1] = "two survivors kept together too, " .. HN.round(c.far) .. " tiles apart at most"
        return done(c, "TOGETHER TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n = n + 1
    RT.after(0.25, step)
end

function GT.together(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Together test: a test is already running") end
    local rec = RT.spawnInSight(player, 1)
    if rec == nil then return RT.say(player, "Together test NOT RUN: no open ground beside you") end
    plain(rec)
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 200000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou, Party.testing = false, "ease", {}, true
    RT.talkTesting = { kind0 = "together", player = player, made = { rec.id }, id = rec.id, n = 0, did = {}, start = HN.now(), walkUp = HN.WalkUp.ON }
    HN.WalkUp.ON = false -- (v0.3.2: or they come over with something to say, and wait for an answer you never give)
    RT.say(player, "Together test: hands off the keys; you walk by yourself. About a minute")
    RT.after(0.5, step)
end

return GT
