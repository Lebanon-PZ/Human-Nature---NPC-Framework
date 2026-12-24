-- HN_WalkUpTest.lua (v0.2.119): the one-press test of somebody coming to you (test window,
-- Company page). Debug tool: a player never runs this. Stand in the open.
--
-- Walk-up test. Two who live together are made a few tiles off, both at ease with you; one is
-- given something to say (a thread of the test's own).
--   1. They walk over, stop beside you and say you have a minute.
--   2. The Talk key: the talk begins with what they came to say.
--   3. When that is said, the other puts a word in.
--   4. Another time you do not answer: they let it go.
--  * PASS: all four. FAIL: which. NOT RUN: no open ground.
--
-- Call rate: on command only; a look every quarter second for at most a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Up, UI, Talk, Thread, House = HN.RT, HN.Store, HN.WalkUp, HN.TalkUI, HN.Talk, HN.Thread, HN.House
local PT = HN.PeopleTest

local WT = {}
HN.WalkUpTest = WT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Up.testing, HN.Stance.test, HN.Stance.testYou = false, nil, nil
    Thread.data.threads["test.up"], Thread.facts["test.up"] = nil, nil
    if UI.open ~= nil then UI.close("closed") end
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.hh = nil end end
    House.touch()
    PT.finish(c, text)
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "walkup" then return end
    local ab, st, now, n = RT.bodies[c.a.id], RT.walkState(c.a.id), HN.now(), c.n
    if ab == nil or RT.bodies[c.b.id] == nil then return done(c, "WALK-UP TEST NOT RUN: they went away") end
    local since = (now - c.at) / 1000
    local function fail(text) shot("walkup_fail") return done(c, "WALK-UP TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    c.player:faceLocationF(ab:getX(), ab:getY())
    if n == 0 or n == 4 then
        if Up.last == nil or Up.last.how ~= "waits" then
            if since > 25 then return fail("something to say to you, and they did not come (" .. tostring(Up.last and Up.last.how) .. ")") end
            return RT.after(0.25, step)
        end
        if n == 0 then c.did[1] = "came over in " .. HN.round(since) .. " s and asked for a minute" end
    elseif n == 1 then
        if since < 1 then return RT.after(0.25, step) end
        shot("walkup1")
        local d = math.sqrt(HN.dist2(ab:getX(), ab:getY(), c.player:getX(), c.player:getY()))
        if d > 3 then return fail("they stopped " .. HN.round(d) .. " tiles off") end
        local why = UI.talkTo(c.a.id)
        if why ~= nil then return fail("they came to talk, and can't (" .. why .. ")") end
        if string.find(Talk.view(c.a.id).line, "_chime_", 1, true) == nil then return fail("the talk began with something else: " .. table.concat(UI.win.lines, " ")) end
        c.did[2] = "the talk began with it"
    elseif n == 2 then
        if since < 1 then return RT.after(0.25, step) end
        Talk.choose(c.a.id, 1)
        UI.refill()
        if Up.last == nil or Up.last.id ~= c.b.id then return fail("the one with them did not join in") end
        c.did[3] = "the other joined in"
    elseif n == 3 then
        if since < 1 then return RT.after(0.25, step) end
        shot("walkup2")
        UI.close("closed")
        c.b.upMin = 9e9 -- (this time only the first)
        st.upAt, c.a.upFor, Up.at, Up.last = nil, nil, nil, nil
        if c.a.tk ~= nil then c.a.tk["test.up"] = nil end
    elseif n == 5 then
        if Up.last.how == "waits" then
            if since > 25 then return fail("not answered, and they stand there still") end
            return RT.after(0.25, step)
        end
        if Up.last.how ~= "you did not answer" then return fail("not answered: " .. tostring(Up.last.how)) end
        c.did[4] = "not answered, they let it go"
        return done(c, "WALK-UP TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, step)
end

function WT.walkup(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Walk-up test: a test is already running") end
    local a = RT.spawnInSight(player, 6)
    local b = a ~= nil and RT.spawnInSight(player, 3) or nil
    if b == nil then return RT.say(player, "Walk-up test NOT RUN: no open ground") end
    for _, r in ipairs({ a, b }) do
        for k, v in pairs({ trust = 65, kindness = 60, caution = 40, loner = 30, nerve = 60, temper = 30, pride = 40, honesty = 60 }) do r.pe[k] = v end
        r.hp, r.gr, r.met, r.home, r.party, r.tk, r.word = nil, nil, nil, nil, nil, nil, nil
        r.hh = "test"
        RT.standBy(r.id)
        RT.walkState(r.id).gThinkAt = HN.now() + 200000
        HN.Goals.pending[r.id] = nil
    end
    House.touch()
    local c = { kind0 = "walkup", player = player, made = { a.id, b.id }, a = a, b = b, n = 0, did = {}, at = HN.now() }
    RT.talkTesting = c
    Thread.facts["test.up"] = function(x) return x.id == a.id end
    Thread.data.threads["test.up"] = { press = { { v = 90 } }, again = 0, raise = { { "test.up" } }, start = "start", steps = {
        start = { they = { { t = "chime" } }, picks = { { to = "ok", key = "IGUI_HNT_bye" } } }, ok = { they = { { t = "thanks" } } } } }
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou, Up.testing, Up.last, Up.at = false, "ease", {}, true, nil, nil
    RT.say(player, "Walk-up test: stand still; somebody has something to say to you")
    RT.after(0.5, step)
end

return WT
