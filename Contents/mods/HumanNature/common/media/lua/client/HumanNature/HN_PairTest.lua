-- HN_PairTest.lua (v0.3.2): the one-press test of people walking together (test window, Company
-- page; tactics-plan.md stage T1). Debug tool: a player never runs this.
--
-- Walk-together test. Stand near a building, Invisible on is fine. Three survivors are made; two
-- of them go with the first.
--   1. The first walks across the open, in through the nearest door, and out again. Looked at four
--      times a second: how far behind the others are, how far off the ground the first one walked,
--      how often they break into a run, and how many stand in the doorway at once.
--   2. One of the two is given a hurt leg and the first walks a long way off: are they left behind?
--   3. The three part. One is inside and wants out, two are outside and want in, at one door.
--  * PASS: nobody left behind, nobody off the track, one at a time through the door, both ways.
--  * FAIL: which, with the numbers. NOT RUN: no open ground, or no door that opens near.
--
-- Call rate: on command only; a look every quarter second for at most four minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Party, Body, Walk = HN.RT, HN.Store, HN.Party, HN.Body, HN.Walk
local PT = HN.PeopleTest

local QT = {}
HN.PairTest = QT
QT.MOST_S = 330
QT.LEG_S, QT.HURT_S = 40, 90 -- (with a hurt one along it takes longer: that is the point)
QT.CATCH_S = 14
QT.THERE = 5.5
QT.IN_DOOR = 0.6     -- this near the middle of the doorway somebody is in it
QT.JAM = 3           -- two in it for this many looks: not one at a time
QT.OFF = 3           -- tiles off the ground the first one walked
QT.LEFT = 13         -- further behind than this with a hurt leg: left behind

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function one(v) return HN.round(v * 10) / 10 end
local function done(c, text)
    HN.Stance.test, Party.testing = nil, false
    if QT.walkUp ~= nil then HN.WalkUp.ON, QT.walkUp = QT.walkUp, nil end
    if c.soundOn ~= nil then HN.Sound.on = c.soundOn end
    if c.stanceOn ~= nil then HN.Stance.ON = c.stanceOn end
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil then r.party = nil end
    end
    Party.touch()
    PT.finish(c, text .. (#c.bad > 0 and string.find(text, c.bad[1], 1, true) == nil and " (and: " .. table.concat(c.bad, "; ") .. ")" or "") .. (#c.did > 0 and " [" .. table.concat(c.did, "; ") .. "]" or ""))
end
local function plain(rec)
    for k, v in pairs({ trust = 50, kindness = 60, caution = 45, loner = 45, nerve = 60, temper = 40, pride = 40, honesty = 50, loyalty = 60, ambition = 50 }) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo = nil, nil, nil, nil, nil, nil
end
local function send(c, i, x, y)
    local id = c.made[i]
    c.to[i] = { x = x, y = y }
    Walk.go(RT.bodies[id], Store.get(id), RT.walkState(id), x, y, c.z, nil, nil, "walk-together test")
end
local function gone(c, i)
    local b, t = RT.bodies[c.made[i]], c.to[i]
    return HN.dist2(b:getX(), b:getY(), t.x + 0.5, t.y + 0.5) <= 2.3
end

-- Four times a second: where everybody is.
local function look(c, now)
    local inDoor = 0
    for i = 1, #c.made do
        local b = RT.bodies[c.made[i]]
        local x, y = b:getX(), b:getY()
        if HN.dist2(x, y, c.dx, c.dy) <= QT.IN_DOOR * QT.IN_DOOR then inDoor = inDoor + 1 end
        c.x[i], c.y[i] = x, y
    end
    if inDoor >= 2 then c.jam = c.jam + 1 end
    for i = 1, #c.made do
        for k = i + 1, #c.made do if HN.dist2(c.x[i], c.y[i], c.x[k], c.y[k]) < 0.16 then c.touch = c.touch + 1 end end
    end
    if not c.file then return end
    local t = c.track
    local n = #t
    if n == 0 or HN.dist2(t[n][1], t[n][2], c.x[1], c.y[1]) >= 0.5 then t[n + 1] = { c.x[1], c.y[1] } end
    local moving = Store.get(c.made[1]).goalX ~= nil
    for i = 2, #c.made do
        local d = math.sqrt(HN.dist2(c.x[i], c.y[i], c.x[1], c.y[1]))
        if moving then
            c.n, c.sum, c.far = c.n + 1, c.sum + d, math.max(c.far, d)
        end
        local best = 99
        for k = 1, #t do best = math.min(best, HN.dist2(t[k][1], t[k][2], c.x[i], c.y[i])) end
        best = math.sqrt(best)
        if best <= 2 then c.on[i] = true end -- (from when they have come to it)
        if c.on[i] and best > c.off then c.off = best end
        local p = Body.paces[RT.bodies[c.made[i]]] or 0
        if p >= 1 and (c.pace[i] or 0) < 1 then c.runs = c.runs + 1 end
        c.pace[i] = p
    end
end
local function begin(c)
    c.jam, c.touch, c.n, c.sum, c.far, c.off, c.runs, c.track, c.pace, c.on, c.began = 0, 0, 0, 0, 0, 0, 0, {}, {}, {}, HN.now()
end
-- Everything that could keep somebody standing, for a failed test.
function QT.state(id)
    local r, st, b = Store.get(id), RT.walkState(id), RT.bodies[id]
    local g, k, t = st.goal, st.pk, r.party ~= nil and Party.trails[r.party.w] or nil
    local out = { "at " .. one(b:getX()) .. "," .. one(b:getY()), "walks to " .. tostring(r.goalX) .. "," .. tostring(r.goalY), "state " .. tostring(b:getCurrentStateName()), "pd " .. tostring(st.pd ~= nil and one(st.pd) or nil) }
    if g ~= nil then out[#out + 1] = "place " .. tostring(g.px ~= nil and one(g.px) or nil) .. "," .. tostring(g.py ~= nil and one(g.py) or nil) .. " orders " .. tostring(g.orders) .. " fails " .. tostring(g.fails) end
    if t ~= nil then out[#out + 1] = "steps " .. t.first .. " to " .. t.last .. ", theirs " .. tostring(k ~= nil and k.me or nil) end
    for _, x in ipairs({ "held", "turn", "talk", "wary", "chat", "treat", "fetch", "pwait", "toYou", "tend", "tended", "help", "fleeing", "stand", "foe", "feud", "away", "down", "retries" }) do if st[x] ~= nil then out[#out + 1] = x .. " " .. (type(st[x]) == "table" and "yes" or tostring(st[x])) end end
    return table.concat(out, ", ")
end

-- The first one has arrived (by); are the others there? True, false, or nil: too late.
local function together(c, now)
    if not gone(c, 1) then
        if now - c.legAt > (c.stage == 2 and QT.HURT_S or QT.LEG_S) * 1000 then return nil, "the first one never got there" end
        if Store.get(c.made[1]).goalX == nil and now - c.legAt > 3000 then send(c, 1, c.to[1].x, c.to[1].y) end
        return false
    end
    if c.stopAt == nil then c.stopAt = now end
    for i = 2, #c.made do
        if HN.dist2(c.x[i], c.y[i], c.x[1], c.y[1]) > QT.THERE * QT.THERE then
            if now - c.stopAt > QT.CATCH_S * 1000 then
                local r, st = Store.get(c.made[i]), RT.walkState(c.made[i])
                return nil, "number " .. i .. " was still " .. one(math.sqrt(HN.dist2(c.x[i], c.y[i], c.x[1], c.y[1]))) .. " tiles off " .. QT.CATCH_S .. " s after the first one stopped (" .. (r.party == nil and "parted" or r.party.lost ~= nil and "lost them" or st.goal ~= nil and st.goal.name or "doing nothing") .. "; " .. QT.state(c.made[i]) .. ")"
            end
            return false
        end
    end
    return true
end
local function leg(c, x, y, now) c.legAt, c.stopAt = now, nil send(c, 1, x, y) end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "pair" then return end
    local now, n = HN.now(), c.stage
    for i = 1, #c.made do if RT.bodies[c.made[i]] == nil then return done(c, "WALK-TOGETHER TEST NOT RUN: one of them went away") end end
    if now - c.start > QT.MOST_S * 1000 then return done(c, "WALK-TOGETHER TEST FAIL: still at step " .. n .. " after " .. QT.MOST_S .. " s") end
    look(c, now)
    if c.auto then c.player:faceLocationF((c.x[1] + c.x[2]) / 2, (c.y[1] + c.y[2]) / 2) end -- (the game draws nobody behind you)
    local function again() RT.after(0.25, step) end
    local function fail(text) shot("pair_fail") return done(c, "WALK-TOGETHER TEST FAIL: " .. text) end
    if n == 1 then -- (out, in, back)
        local ok, why = together(c, now)
        if ok == nil then return fail("on walk " .. c.leg .. " " .. why) end
        if c.leg == 3 and not c.pic and now - c.legAt > 2500 then c.pic = true shot("pair1") end
        if c.leg == 1 and not c.pic0 and now - c.legAt > 5000 then c.pic0 = true shot("pair0") end
        if not ok or now - c.stopAt < 1500 then return again() end
        c.leg = c.leg + 1
        if c.leg <= #c.legs then leg(c, c.legs[c.leg][1], c.legs[c.leg][2], now) return again() end
        c.did[#c.did + 1] = "in file: " .. one(c.sum / math.max(1, c.n)) .. " tiles behind on average, " .. one(c.far) .. " at most; " .. one(c.off) .. " off the track at most; broke into a run " .. c.runs .. " times; two in the doorway " .. c.jam .. " looks; on top of each other " .. c.touch
        if c.off > QT.OFF then c.bad[#c.bad + 1] = "they did not walk the ground the first one walked" end
        if c.jam > QT.JAM then c.bad[#c.bad + 1] = "two at once in the doorway" end
        -- a hurt leg
        begin(c)
        HN.Health.wound(Store.get(c.made[3]), 12, "dw", nil, nil, "the test")
        HN.Health.wound(Store.get(c.made[3]), 13, "dw", nil, nil, "the test")
        RT.walkState(c.made[3]).treat = nil
        c.stage, c.leg = 2, 1
        leg(c, c.long[1], c.long[2], now)
        return again()
    end
    if n == 2 then
        local st1 = RT.walkState(c.made[1])
        if st1.pwait ~= nil then c.waited = true end
        local d3 = math.sqrt(HN.dist2(c.x[3], c.y[3], c.x[1], c.y[1]))
        c.far3 = math.max(c.far3 or 0, d3)
        if c.toldAt == nil or now - c.toldAt >= 3000 then
            c.toldAt = now
            local s3 = RT.walkState(c.made[3])
            HN.dlog("walk-together: first at " .. one(c.x[1]) .. "," .. one(c.y[1]) .. " of " .. c.to[1].x .. "," .. c.to[1].y .. " share " .. tostring(st1.ease) .. " waits " .. tostring(st1.pwaitFor) .. "; hurt one " .. one(d3) .. " off, pace " .. tostring(Body.paces[RT.bodies[c.made[3]]]) .. ", walk " .. tostring(s3.walkSpeed) .. ", limp " .. tostring(s3.walkInjury) .. ", breath " .. tostring(s3.breathLv))
        end
        local ok, why = together(c, now)
        if ok == nil then return fail("with a hurt leg: " .. why .. ", " .. one(c.far3) .. " tiles behind at most") end
        if not ok then return again() end
        c.did[#c.did + 1] = "a hurt leg: " .. one(c.far3) .. " tiles behind at most over " .. HN.round((now - c.legAt) / 1000) .. " s" .. (c.waited and ", waited for" or ", nobody waited")
        shot("pair2")
        if c.far3 > QT.LEFT then c.bad[#c.bad + 1] = "the hurt one was left behind" end
        -- one door, both ways
        for i = 2, 3 do Party.leave(Store.get(c.made[i]), "the test", true) Store.get(c.made[i]).partyNo = nil end
        Store.get(c.made[3]).hp = nil
        c.file, c.stage, c.settle = false, 3, now
        Party.testing = false -- (or they pair up again as they meet)
        c.stanceOn, HN.Stance.ON = HN.Stance.ON, false -- (parted they are strangers with weapons, and would keep clear of each other)
        for i = 1, 3 do RT.walkState(c.made[i]).wary = nil end
        for i = 1, 3 do RT.walkState(c.made[i]).gThinkAt = now + 200000 HN.Goals.pending[c.made[i]] = nil end
        send(c, 1, c.in1[1], c.in1[2]); send(c, 2, c.out1[1], c.out1[2]); send(c, 3, c.out2[1], c.out2[2])
        return again()
    end
    if n == 3 then
        local all = gone(c, 1) and gone(c, 2) and gone(c, 3)
        if not all then
            if now - c.settle > 80000 then return done(c, "WALK-TOGETHER TEST NOT RUN: they could not get to their places at the door") end
            for i = 1, 3 do if not gone(c, i) and Store.get(c.made[i]).goalX == nil and (c.sentAt == nil or now - c.sentAt > 2500) then c.sentAt = now send(c, i, c.to[i].x, c.to[i].y) end end
            return again()
        end
        if now - c.settle < 3000 then return again() end
        begin(c)
        c.stage, c.legAt = 4, now
        send(c, 1, c.out3[1], c.out3[2]); send(c, 2, c.in1[1], c.in1[2]); send(c, 3, c.in1[1], c.in1[2])
        return again()
    end
    local out, a, b = gone(c, 1), gone(c, 2), gone(c, 3)
    if not c.pic4 and now - c.legAt > 2500 then c.pic4 = true shot("pair4") end
    if not (out and (a or b)) or (not (a and b) and HN.dist2(c.x[a and 3 or 2], c.y[a and 3 or 2], c.in1[1] + 0.5, c.in1[2] + 0.5) > 12) then
        if now - c.legAt > 30000 then return fail("one going out and two going in: after 30 s " .. (out and "" or "the one going out was not out; ") .. ((a and b) and "" or "not both were in")) end
        return again()
    end
    c.did[#c.did + 1] = "one out, two in at one door: " .. one((now - c.legAt) / 1000) .. " s, two in the doorway " .. c.jam .. " looks, on top of each other " .. c.touch
    if c.jam > QT.JAM then c.bad[#c.bad + 1] = "two at once in the doorway, going opposite ways" end
    if #c.bad > 0 then return fail(table.concat(c.bad, "; ")) end
    return done(c, "WALK-TOGETHER TEST PASS")
end

-- A free square about so far off, in the open and in a straight clear line from (x, y).
local function open(x, y, z, r0, r1, anyLine)
    local best, bestD = nil, nil
    for _ = 1, 60 do
        local sq = Body.findFreeSquare(x, y, z, r0, r1)
        if sq ~= nil and sq:getRoom() == nil and (anyLine or tostring(LosUtil.lineClear(getCell(), x, y, z, sq:getX(), sq:getY(), z, false)) == "Clear") then
            local d = HN.dist2(sq:getX(), sq:getY(), x, y)
            if bestD == nil or d > bestD then best, bestD = sq, d end
        end
    end
    return best
end

-- The nearest door between outside and in that is not locked, with room on both sides of it:
-- the squares two in, just in, just out. Test only: about 1700 squares, once.
local function frontDoor(x, y, z, r)
    local cell = getCell()
    local best, bestD = nil, nil
    local function free(ax, ay) local s = cell:getGridSquare(ax, ay, z) return s ~= nil and s:isFree(false) end
    for ox = -r, r do
        for oy = -r, r do
            local a = cell:getGridSquare(x + ox, y + oy, z)
            for k = 1, a ~= nil and 2 or 0 do
                local b = cell:getGridSquare(x + ox + (k == 1 and 1 or 0), y + oy + (k == 2 and 1 or 0), z)
                local door = nil
                if b ~= nil then door = Walk.asDoor(a:getDoorTo(b)) end
                if door ~= nil and (a:getRoom() == nil) ~= (b:getRoom() == nil) and Walk.routeDoor(door, a, b) and not door:isLocked() and not door:isLockedByKey()
                    and not (instanceof(door, "IsoDoor") and (IsoDoor.getGarageDoorIndex(door) ~= -1 or IsoDoor.getDoubleDoorIndex(door) ~= -1)) then
                    local i, o = a, b
                    if a:getRoom() == nil then i, o = b, a end
                    local dx, dy = i:getX() - o:getX(), i:getY() - o:getY()
                    local d = ox * ox + oy * oy
                    if (bestD == nil or d < bestD) and free(i:getX(), i:getY()) and free(i:getX() + dx, i:getY() + dy) and free(o:getX(), o:getY()) and free(o:getX() - dx, o:getY() - dy) and free(o:getX() - dx * 2, o:getY() - dy * 2) then
                        best, bestD = { i:getX() + dx, i:getY() + dy, i:getX(), i:getY(), o:getX(), o:getY() }, d
                    end
                end
            end
        end
    end
    return best
end

function QT.pair(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Walk-together test: a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local function no(why) return RT.say(player, "Walk-together test NOT RUN: " .. why) end
    local D = frontDoor(x, y, z, 30)
    if D == nil then return no("no front door within 30 tiles that is not locked and has room before it") end
    local gx, gy, fx, fy, nx, ny = D[1], D[2], D[3], D[4], D[5], D[6]
    local ox, oy = nx - fx, ny - fy -- (outward)
    local a = open(nx, ny, z, 2, 4)
    local b = open(nx, ny, z, 6, 10)
    local long = open(nx, ny, z, 14, 22, true)
    if a == nil or b == nil or long == nil then return no("no open ground before the door at " .. nx .. "," .. ny .. (a == nil and " (near)" or b == nil and " (a little way off)" or " (far)")) end
    local c = { kind0 = "pair", player = player, made = {}, did = {}, bad = {}, to = {}, x = {}, y = {}, z = z, stage = 1, leg = 1, start = HN.now(), file = true,
        dx = (nx + fx + 1) / 2, dy = (ny + fy + 1) / 2, in1 = { gx, gy }, out1 = { nx + ox, ny + oy }, out2 = { nx + ox * 2, ny + oy * 2 }, out3 = { b:getX(), b:getY() }, long = { long:getX(), long:getY() } }
    c.legs = { { b:getX(), b:getY() }, { gx, gy }, { a:getX(), a:getY() } }
    begin(c)
    if HN.Auto ~= nil and HN.Auto.run ~= nil then -- (a self-run: stood outside to one side, where pictures show them)
        local w = nil
        for _ = 1, 20 do
            w = Body.findFreeSquare(nx + ox * 4, ny + oy * 4, z, 3, 6)
            if w ~= nil and w:getRoom() == nil and (w:getX() - nx) * ox + (w:getY() - ny) * oy >= 2 then break end
            w = nil
        end
        if w ~= nil then
            c.auto = true
            player:teleportTo(w:getX() + 0.5, w:getY() + 0.5, z)
        end
    end
    HN.Defend.testHostile, HN.Stance.test, Party.testing = false, "ease", true
    QT.walkUp, HN.WalkUp.ON = HN.WalkUp.ON, false -- (one of them turned back to talk to you, and was "left behind")
    for i = 1, 3 do
        local sq = i == 1 and a or open(a:getX(), a:getY(), z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then HN.WalkUp.ON, QT.walkUp = QT.walkUp, nil RT.dropPeople(c.made) HN.Defend.testHostile, HN.Stance.test, Party.testing = nil, nil, false return no("no room for three people") end
        c.made[i] = rec.id
        plain(rec)
        RT.standBy(rec.id)
        RT.walkState(rec.id).gThinkAt = HN.now() + 300000
        HN.Goals.pending[rec.id] = nil
    end
    for i = 2, 3 do for _ = 1, 2 do HN.Grudge.deed(Store.get(c.made[i]), c.made[1], "saved") HN.Grudge.deed(Store.get(c.made[1]), c.made[i], "saved") end end
    Party.join(Store.get(c.made[2]), c.made[1], "love")
    Party.join(Store.get(c.made[3]), c.made[1], "love")
    c.soundOn, HN.Sound.on = HN.Sound.on, false -- (or a cough or a word sends one of them off to look: another test's business)
    RT.talkTesting = c
    RT.say(player, "Walk-together test: three walk about and through a door; about two minutes")
    look(c, HN.now())
    RT.after(2, function() leg(c, c.legs[1][1], c.legs[1][2], HN.now()) c.began = HN.now() step() end)
end

return QT
