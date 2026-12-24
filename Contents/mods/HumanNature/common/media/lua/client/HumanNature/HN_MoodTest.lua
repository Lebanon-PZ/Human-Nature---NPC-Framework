-- HN_MoodTest.lua (v0.2.121): the one-press test of company (test window, Company page). Debug
-- tool: a player never runs this. Stand in the open.
--
-- Mood test. Three are made: two who like each other, some tiles apart, and one who knows nobody.
-- The first and the third are made badly bored.
--   1. The first goes over to their friend and stays with them; their boredom falls.
--   2. The third, who knows nobody, stays where they are. (Anybody near eases boredom, by the
--      game's rule, so theirs may fall as well.)
--  * PASS: both. FAIL: which. NOT RUN: no open ground.
--
-- Call rate: on command only; a look every quarter second for at most a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Mood, Grudge, Goals, Needs, Carry = HN.RT, HN.Store, HN.Mood, HN.Grudge, HN.Goals, HN.Needs, HN.Carry
local PT = HN.PeopleTest

local MT = {}
HN.MoodTest = MT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, HN.Stance.testYou, Mood.testing = c.stock, c.home, c.chat, nil, false
    PT.finish(c, text)
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "mood" then return end
    local a, b, l = c.a, c.b, c.l
    local ab, bb, lb = RT.bodies[a.id], RT.bodies[b.id], RT.bodies[l.id]
    if ab == nil or bb == nil or lb == nil then return done(c, "MOOD TEST NOT RUN: one of them went away") end
    local now = HN.now()
    local since = (now - c.at) / 1000
    c.player:faceLocationF(ab:getX(), ab:getY())
    local d = math.sqrt(HN.dist2(ab:getX(), ab:getY(), bb:getX(), bb:getY()))
    local g = RT.walkState(a.id).goal
    local lg = RT.walkState(l.id).goal
    if lg ~= nil and lg.name == "visit" then c.lwent = true end
    if c.n == 0 then
        if d > 3 or g == nil or g.name ~= "visit" or g.there == nil then
            if since > 30 then
                shot("mood_fail")
                return done(c, "MOOD TEST FAIL: bored, with a friend " .. HN.round(d) .. " tiles off, and they do not go to them (" .. tostring(g ~= nil and g.name or "nothing to do") .. ")")
            end
            return RT.after(0.25, step)
        end
        c.did = "went over to their friend in " .. HN.round(since) .. " s"
        c.bo = a.mood.bo
        c.n, c.at = 1, now
    elseif c.n == 1 and since >= 8 and not c.shot then
        c.shot = true
        shot("mood1")
    elseif c.n == 1 and since >= 34 then
        local fell = c.bo - a.mood.bo
        if fell < 2 then return done(c, "MOOD TEST FAIL: " .. c.did .. ", and their boredom fell by " .. HN.round(fell * 10) / 10) end
        if c.lwent then return done(c, "MOOD TEST FAIL: " .. c.did .. "; the one who knows nobody went to see somebody, too") end
        return done(c, "MOOD TEST PASS: " .. c.did .. "; boredom " .. HN.round(c.bo) .. ", " .. HN.round(a.mood.bo) .. " after a while; the one who knows nobody stayed where they were")
    end
    RT.after(0.25, step)
end

function MT.mood(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Mood test: a test is already running") end
    local a = RT.spawnInSight(player, 2)
    local b = a ~= nil and RT.spawnInSight(player, 6) or RT.spawnInSight(player, 5) or nil
    local l = b ~= nil and RT.spawnInSight(player, 4) or RT.spawnInSight(player, 3) or nil
    if l == nil then return RT.say(player, "Mood test NOT RUN: no open ground") end
    local c = { kind0 = "mood", player = player, made = { a.id, b.id, l.id }, a = a, b = b, l = l, n = 0, at = HN.now(), stock = HN.Stock.ON, home = HN.Home.ON, chat = HN.Chat.ON }
    for _, r in ipairs({ a, b, l }) do
        for k, v in pairs({ trust = 55, kindness = 60, caution = 40, loner = 20, nerve = 60, temper = 30, pride = 40 }) do r.pe[k] = v end
        r.hp, r.gr, r.met, r.home, r.party, r.mood, r.chat, r.visitAt = nil, nil, nil, nil, nil, nil, nil, nil
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do Needs.set(r, k, 0) end
        RT.standBy(r.id)
    end
    HN.Stock.ON, HN.Home.ON = false, false
    for _ = 1, 2 do Grudge.deed(a, b.id, "saved") Grudge.deed(b, a.id, "saved") end
    Mood.of(a).bo, Mood.of(l).bo = 82, 82
    c.lbo = 82
    local st = RT.walkState(a.id)
    local bb = RT.bodies[b.id]
    st.ppl = st.ppl or {}
    st.ppl[b.id] = { at = HN.now(), since = HN.now(), x = bb:getX(), y = bb:getY(), z = math.floor(bb:getZ()) }
    for _, r in ipairs({ b, l }) do RT.walkState(r.id).gThinkAt = r == b and HN.now() + 200000 or nil end
    Goals.pending[l.id] = true
    RT.talkTesting = c
    -- (no talk among themselves: told good things of somebody, the third goes to see that one, too)
    HN.Defend.testHostile, HN.Chat.ON, HN.Stance.testYou, Mood.testing = false, false, {}, true
    Goals.pending[a.id] = true
    RT.say(player, "Mood test: watch the nearest one; about a minute")
    RT.after(0.5, step)
end

return MT
