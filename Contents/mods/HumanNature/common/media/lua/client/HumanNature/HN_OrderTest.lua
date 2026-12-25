-- HN_OrderTest.lua (v0.3.4): the one-press test of orders (test window, Routes page;
-- tactics-plan.md stage T3). Debug tool: a player never runs this.
--
-- Order test. Stand in the open, Invisible off. Three people go with you: two who owe you their
-- lives and one who hardly knows you.
--   1. You sign "freeze" (the game's own sign): they stay where they are as you walk off.
--   2. "Come on": they come.
--   3. "Behind me", and you walk: a file, though there is room for more.
--   4. "Scout ahead": one of the two goes on past you and holds; the others stay (v0.3.6).
--   5. "Come on": back with you.
--   6. The same while you walk on without stopping: "go ahead" (they get past you), "hold here"
--      (they stop there and then).
--  * PASS: all of it. FAIL: which. NOT RUN: no open ground, they can't see you, or you could not be walked.
--
-- Call rate: on command only; a look every quarter second for at most a minute and a half.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "HumanNature/HN_Wheel"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Party, Body, Form, Order, Wheel = HN.RT, HN.Store, HN.Party, HN.Body, HN.Form, HN.Order, HN.Wheel
local PT = HN.PeopleTest

local OT = {}
HN.OrderTest = OT
OT.MOST_S = 150
OT.LONG = 16

local function auto() return HN.Auto ~= nil and HN.Auto.run ~= nil end
local function shot(name) if auto() then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    HN.Stance.ON, HN.Stance.test, Party.testing, HN.WalkUp.ON = c.stanceOn, nil, false, c.walkUp
    HN.Chat.ON = c.chatOn
    Wheel.hide()
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end
local function walk(c, k)
    local sq = getCell():getGridSquare(math.floor(c.x0 + c.dx * k), math.floor(c.y0 + c.dy * k), c.z)
    ISTimedActionQueue.clear(c.player)
    ISTimedActionQueue.add(ISWalkToTimedAction:new(c.player, sq))
    c.to, c.legAt = sq, HN.now()
end
local function there(c) return HN.dist2(c.player:getX(), c.player:getY(), c.to:getX() + 0.5, c.to:getY() + 0.5) <= 1.2 end
local function dist(c, i) local b = RT.bodies[c.made[i]] return math.sqrt(HN.dist2(b:getX(), b:getY(), c.player:getX(), c.player:getY())) end
local function what(c, i) local o = Order.last[c.made[i]] return o ~= nil and o.what or "nothing", o ~= nil and o.why or nil end
local function pick(kind) Wheel.hide() Wheel.say(getSpecificPlayer(0), kind, 0) end
local function at(kind) for i = 1, 8 do if Wheel.LIST[i] == kind then return i end end end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "order" then return end
    local now, p, n = HN.now(), c.player, c.n
    local function fail(text) shot("order_fail") return done(c, "ORDER TEST FAIL: " .. text) end
    for i = 1, 3 do if RT.bodies[c.made[i]] == nil then return done(c, "ORDER TEST NOT RUN: one of them went away") end end
    if now - c.start > OT.MOST_S * 1000 then return fail("still at step " .. n) end
    local again = function() RT.after(0.25, step) end
    if n == 0 then
        for i = 1, 3 do RT.bodies[c.made[i]]:faceLocationF(p:getX(), p:getY()) end
        if now - c.start < 4000 then return again() end
        for i = 1, 3 do if not RT.walkState(c.made[i]).seesPlayer then return done(c, "ORDER TEST NOT RUN: they can't see you (Invisible off?)") end end
        c.tries = (c.tries or 0) + 1
        HN.Signs.fromPlayer(p, "freeze")
        c.wait = now + 2500
    elseif n == 1 then
        if now < c.wait then return again() end
        local held = 0
        for i = 1, 3 do if Store.get(c.made[i]).party.stay ~= nil then held = held + 1 end end
        if held < 3 and c.tries < 4 then c.n = 0 return again() end -- (a sign can be missed: once more, as anybody would)
        if held < 3 then return fail("signed to hold, " .. held .. " of 3 did") end
        c.did[#c.did + 1] = "a sign, " .. c.tries .. " time(s): all three hold"
        c.stood = {}
        for i = 1, 3 do local b = RT.bodies[c.made[i]] c.stood[i] = { b:getX(), b:getY() } end
        walk(c, 12)
    elseif n == 2 then
        if not there(c) then if now - c.legAt > 14000 then return done(c, "ORDER TEST NOT RUN: you could not be walked") end return again() end
        for i = 1, 3 do
            local b = RT.bodies[c.made[i]]
            local off = math.sqrt(HN.dist2(b:getX(), b:getY(), c.stood[i][1], c.stood[i][2]))
            if off > 3 then return -- (they make room for you as you walk by; "here" is within three tiles)
                 fail("told to hold, number " .. i .. " moved " .. HN.round(off) .. " tiles") end
        end
        Wheel.show(nil)
        Wheel.win.forced = at("with")
        c.wait = now + 2400
    elseif n == 3 then
        -- (the pictures: the first wheel, then the second)
        if now < c.wait - 1800 then return again() end
        if not c.pic1 then c.pic1 = true shot("order1") end
        if now < c.wait - 1000 then return again() end
        if Wheel.LIST ~= Wheel.NICHE then Wheel.pick(at("more")) Wheel.win.forced = at("clear") c.turned = getTimestampMs() return again() end
        if getTimestampMs() - c.turned < 700 then return again() end
        if not c.pic1b then c.pic1b = true shot("order1b") return again() end
        c.gave = now
        pick("with")
    elseif n == 4 then
        local near = 0
        for i = 1, 3 do if dist(c, i) < 6 then near = near + 1 end end
        if near < 3 then
            if now - c.gave > 5000 * (c.calls or 1) then c.calls = (c.calls or 1) + 1 Order.speak(p, "with", true) end -- (a frightened one may not take it in at first)
            if now - c.gave > 20000 then return fail("called to come on, " .. near .. " of 3 came") end
            return again()
        end
        c.did[#c.did + 1] = "come on: they come"
        Order.speak(p, "behind", false)
        c.wait = now + 2500
    elseif n == 5 then
        if now < c.wait then return again() end
        walk(c, 0)
        c.looks, c.file = 0, 0
    elseif n == 6 then
        local g = Form.groups[HN.Grudge.key(p)]
        if g ~= nil and now - c.legAt > 2000 and not there(c) then c.looks = c.looks + 1 if g.kind == "file" then c.file = c.file + 1 end end
        if not there(c) then if now - c.legAt > 14000 then return done(c, "ORDER TEST NOT RUN: you could not be walked") end return again() end
        if c.looks < 4 or c.file < c.looks * 0.7 then return fail("told to walk behind you, they were in file for " .. c.file .. " of " .. c.looks .. " looks") end
        c.did[#c.did + 1] = "behind me: in file for " .. c.file .. " of " .. c.looks .. " looks"
        walk(c, 2) -- (a player looks where they walk)
        c.wait = now + 2500
    elseif n == 7 then
        if now < c.wait then return again() end
        pick("ahead")
        c.gave = now
    elseif n == 8 then
        -- (v0.3.6: one goes; the others stay)
        local on, off, who = 0, 0, nil
        for i = 1, 3 do
            local st = RT.walkState(c.made[i])
            if st.ord ~= nil and st.ord.k == "ahead" then off = off + 1 end
            if st.ord ~= nil and (st.ord.there ~= nil or HN.Scout.away(st) and dist(c, i) >= 9) then on, who = on + 1, i end -- (v0.3.8: a trip: on their way)
        end
        if not c.pic2 and now - c.gave > 2300 then c.pic2 = true shot("order2") end
        if not c.pic3 and on >= 1 then c.pic3 = true shot("order3") end
        if on < 1 then
            if now - c.gave > 9000 and not c.thrice then c.thrice = true Order.speak(p, "ahead", true) end
            if now - c.gave > 20000 then return fail("told to scout ahead, and nobody did: " .. what(c, 1) .. ", " .. what(c, 2) .. ", " .. what(c, 3)) end
            return again()
        end
        if off > 1 then return fail("scout ahead: " .. off .. " of 3 went, not one") end
        if who == 3 then return fail("the shaky one, who hardly knows you, was the one to go") end
        if dist(c, who) < 5 then return fail("gone ahead only " .. HN.round(dist(c, who)) .. " tiles") end
        c.did[#c.did + 1] = "scout ahead: one went, " .. HN.round(dist(c, who)) .. " tiles; the others stayed"
        Order.speak(p, "with", true)
        c.gave = now
    elseif n == 9 then
        local near = 0
        for i = 1, 3 do if dist(c, i) < 6 then near = near + 1 end end
        if near < 3 then
            if now - c.gave > 6000 and not c.fourth then c.fourth = true Order.speak(p, "with", true) end
            if now - c.gave > 18000 then return fail("called back, " .. near .. " of 3 came") end
            return again()
        end
        c.did[#c.did + 1] = "called back: they come"
        walk(c, OT.LONG)
    elseif n == 10 then
        -- on the move: "go ahead", and you do not stop
        if not c.ahead and now - c.legAt > 800 then c.ahead, c.most = true, -99 pick("ahead") end
        if c.ahead then
            for i = 1, 3 do
                local b = RT.bodies[c.made[i]]
                c.most = math.max(c.most, (b:getX() - p:getX()) * c.dx + (b:getY() - p:getY()) * c.dy)
            end
        end
        if not there(c) then if now - c.legAt > 16000 then return done(c, "ORDER TEST NOT RUN: you could not be walked") end return again() end
        c.stopAt = c.stopAt or now -- (a moment more: do they go on past you?)
        if c.most < 3 and now - c.stopAt < 4000 then return again() end
        if c.most < 3 then return fail("told to go ahead while you walk: at best " .. HN.round(c.most) .. " tiles in front of you") end
        c.did[#c.did + 1] = "go ahead, on the move: " .. HN.round(c.most) .. " tiles in front of you"
        Order.speak(p, "with", true)
        c.wait = now + 5000
    elseif n == 11 then
        if now < c.wait then return again() end
        walk(c, 0)
        c.spot, c.off = {}, 0
    elseif n == 12 then
        -- on the move: "hold here", and you do not stop
        if not c.held and now - c.legAt > 2500 then c.held = true Order.speak(p, "hold", true) end
        for i = 1, 3 do
            local b, s = RT.bodies[c.made[i]], c.spot[i]
            if s == nil and c.held and Store.get(c.made[i]).party.stay ~= nil then c.spot[i] = { b:getX(), b:getY() }
            elseif s ~= nil then c.off = math.max(c.off, math.sqrt(HN.dist2(b:getX(), b:getY(), s[1], s[2]))) end
        end
        if not there(c) then if now - c.legAt > 14000 then return done(c, "ORDER TEST NOT RUN: you could not be walked") end return again() end
        local held = 0
        for i = 1, 3 do if c.spot[i] ~= nil then held = held + 1 end end
        if held < 2 then return fail("called to hold while you walk: " .. held .. " of 3 did") end
        if c.off > 3 then return fail("told to hold while you walk, one went on " .. HN.round(c.off) .. " tiles first") end
        shot("order4")
        c.did[#c.did + 1] = "hold, on the move: " .. held .. " did, at most " .. HN.round(c.off) .. " tiles further"
        return done(c, "ORDER TEST PASS")
    end
    c.n = n + 1
    again()
end

function OT.order(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Order test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local cell, dx, dy, x, y = getCell(), nil, nil, px, py
    for try = 0, 80 do
        if try > 0 then
            local sq = Body.findFreeSquare(px, py, z, 1, 30)
            if sq ~= nil and sq:getRoom() == nil then x, y = sq:getX(), sq:getY() end
        end
        for k = 1, 4 do
            local ax, ay = k == 1 and 1 or k == 2 and -1 or 0, k == 3 and 1 or k == 4 and -1 or 0
            if dx == nil and cell:getGridSquare(x, y, z):getRoom() == nil and Form.room(x + 0.5, y + 0.5, z, ax, ay, OT.LONG) >= OT.LONG and Form.room(x + 0.5 + ax * 8, y + 0.5 + ay * 8, z, ay, ax, 4) >= 4 and Form.room(x + 0.5 + ax * 8, y + 0.5 + ay * 8, z, -ay, -ax, 4) >= 4 then dx, dy = ax, ay end
        end
        if dx ~= nil then break end
    end
    if dx == nil then return RT.say(player, "Order test NOT RUN: no open strip " .. OT.LONG .. " tiles long near you") end
    if x ~= px or y ~= py then player:teleportTo(x + 0.5, y + 0.5, z) end
    local c = { kind0 = "order", player = player, made = {}, did = {}, n = 0, start = HN.now(), x0 = x + 0.5, y0 = y + 0.5, dx = dx, dy = dy, z = z, stanceOn = HN.Stance.ON, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Stance.ON, HN.Chat.ON = false, true, false, false, false
    local who = HN.Grudge.key(player)
    for i = 1, 3 do
        local rec, body = RT.newPerson(cell:getGridSquare(math.floor(x + dx * 3 + dy * (i - 2) * 1.5), math.floor(y + dy * 3 + dx * (i - 2) * 1.5), z))
        if body == nil then RT.dropPeople(c.made) return RT.say(player, "Order test NOT RUN: no room for three people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = i == 3 and 20 or 55, kindness = 60, caution = 45, loner = 45, nerve = i == 3 and 35 or 65, temper = 40, pride = 40, honesty = 50, loyalty = 60, ambition = 50 }) do rec.pe[k] = v end
        for k = #rec.tr, 1, -1 do if rec.tr[k] == "base:deaf" or rec.tr[k] == "base:hardofhearing" then table.remove(rec.tr, k) end end -- (the deaf need a sign: harness 150)
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo = nil, nil, nil, nil, nil, nil
        RT.standBy(rec.id)
        RT.walkState(rec.id).gThinkAt = HN.now() + 200000
        HN.Goals.pending[rec.id] = nil
        if i <= 2 then for _ = 1, 3 do HN.Grudge.deed(rec, who, "saved") end end
        Party.join(rec, who, "love")
        body:faceLocationF(x + 0.5, y + 0.5)
    end
    player:faceLocationF(x + 0.5 + dx * 5, y + 0.5 + dy * 5)
    RT.talkTesting = c
    RT.say(player, "Order test: hands off the keys; you give eight orders. About a minute and a half")
    RT.after(0.5, step)
end

return OT
