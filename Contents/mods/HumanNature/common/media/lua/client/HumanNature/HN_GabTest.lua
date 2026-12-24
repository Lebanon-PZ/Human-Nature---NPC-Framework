-- HN_GabTest.lua (v0.3.1): the one-press test of a talk between two survivors that develops by itself
-- (test window, Company page). Debug tool: a player never runs this.
--
-- Gossip test. Three are made: one who has not eaten right (and is a friend of the third), one beside
-- them, and the third a little way off, who is seen putting food away. Nobody is told what to say.
--   1. The second knows the third has food, because they saw it. (The first was not looking.)
--   2. The two talk; it goes from hunger to who has food, to the friend, and wherever they take it.
--   3. It leaves something behind: somebody thinks better or worse of somebody, is warned, or goes to ask.
--  * PASS: that; the talk is read out. FAIL: which. NOT RUN: no room, or they did not see each other.
--
-- Call rate: on command only; a look every quarter second for at most a minute and a half.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Chat, Gab, Grudge, Needs, Carry, Meet = HN.RT, HN.Chat, HN.Gab, HN.Grudge, HN.Needs, HN.Carry, HN.Meet
local PT = HN.PeopleTest

local GT = {}
HN.GabTest = GT
GT.SEE_S, GT.TALK_S = 45, 60

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Chat.testing, Chat.ON, HN.Stance.testYou, HN.WalkUp.ON, HN.Stock.ON, HN.Home.ON = false, true, nil, true, c.stock, c.home
    PT.finish(c, text)
end
local function held(x, y) return Grudge.goodLevel(x, y.id), Grudge.level(x, y.id) end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "gab" then return end
    local a, b, o = c.a, c.b, c.o
    if RT.bodies[a.id] == nil or RT.bodies[b.id] == nil or RT.bodies[o.id] == nil then return done(c, "GOSSIP TEST NOT RUN: one of them went away") end
    local now = HN.now()
    local since = (now - c.at) / 1000
    if c.n == 0 then -- (the second looks at the third, then at the first)
        local bs = RT.walkState(b.id)
        if not Meet.sees(bs, o.id, now) then
            local ob, wb = RT.bodies[o.id], RT.bodies[b.id]
            if since > GT.SEE_S then
                local dx, dy = ob:getX() - wb:getX(), ob:getY() - wb:getY()
                return done(c, "GOSSIP TEST NOT RUN: the one never saw the other with the food (" .. HN.round(math.sqrt(dx * dx + dy * dy) * 10) / 10 .. " tiles, a clear line " .. tostring(wb:CanSee(ob)) .. ", facing " .. HN.round(wb:getDotWithForwardDirection(ob:getX(), ob:getY()) * 10) / 10 .. ", in " .. tostring(wb:getCurrentStateName()) .. ")")
            end
            -- (something stands between them: another spot)
            if (c.movedAt == nil or now - c.movedAt > 1500) and wb:CanSee(ob) ~= true and c.spots[c.spot + 1] ~= nil then
                c.spot, c.movedAt = c.spot + 1, now
                local sq = c.spots[c.spot]
                ob:setX(sq:getX() + 0.5) ob:setY(sq:getY() + 0.5)
            end
            wb:faceLocationF(ob:getX(), ob:getY()) -- (they look round at you, and at whoever moves)
            return RT.after(0.5, step)
        end
        a.has = nil
        Gab.saw(o.id, 1)
        Gab.saw(o.id, 1)
        if b.has == nil or b.has[o.id] == nil then return done(c, "GOSSIP TEST FAIL: food put away before their eyes, and they do not know of it") end
        a.has = nil
        local ab, bb = RT.bodies[a.id], RT.bodies[b.id]
        ab:faceLocationF(bb:getX(), bb:getY())
        bb:faceLocationF(ab:getX(), ab:getY())
        c.g1, c.b1 = held(a, b)
        c.g2, c.b2 = held(b, a)
        Chat.ON, Chat.last = true, nil
        for _, r in ipairs({ a, b }) do r.chat = nil RT.walkState(r.id).chatAt = nil end
        c.n, c.at = 1, now
        return RT.after(0.25, step)
    end
    local l = Chat.last
    local going = RT.walkState(a.id).chat ~= nil or RT.walkState(b.id).chat ~= nil
    if l ~= nil and #l.shown ~= (c.shown or 0) then
        c.shown = #l.shown
        if c.shown == 3 or c.shown == 5 then local n = c.shown RT.after(0.5, function() shot("gab" .. n) end) end
    end
    if l == nil or going then
        if since > GT.TALK_S then return done(c, "GOSSIP TEST FAIL: " .. (l == nil and "they never talked" or "they talk and talk: " .. table.concat(l.shown, " / "))) end
        return RT.after(0.25, step)
    end
    local text = "\"" .. table.concat(l.shown, "\" / \"") .. "\""
    local has = {}
    for _, t in ipairs(l.beats or {}) do has[t] = true end
    if l.topic ~= "gab" then return done(c, "GOSSIP TEST FAIL: they talked of something else (" .. tostring(l.word) .. "): " .. text) end
    if not has["gab.hoarder"] or not has["gab.friendOf"] then return done(c, "GOSSIP TEST FAIL: it did not come to who has food, and that one's friend (" .. table.concat(l.beats, " > ") .. "): " .. text) end
    if #l.shown < 4 then return done(c, "GOSSIP TEST FAIL: too short: " .. text) end
    local left = {}
    local g1, b1 = held(a, b)
    local g2, b2 = held(b, a)
    local d1, d2 = g1 - b1 - c.g1 + c.b1, g2 - b2 - c.g2 + c.b2
    if math.abs(d1) > 0.1 then left[#left + 1] = "the hungry one thinks " .. (d1 > 0 and "better" or "worse") .. " of the other" end
    if math.abs(d2) > 0.1 then left[#left + 1] = "the other thinks " .. (d2 > 0 and "better" or "worse") .. " of them" end
    if a.askOf ~= nil or b.askOf ~= nil then left[#left + 1] = "somebody means to ask for food" end
    if a.warn ~= nil or b.warn ~= nil then left[#left + 1] = "the friend will be warned" end
    if a.tempt ~= nil or b.tempt ~= nil then left[#left + 1] = "somebody is tempted, or thought better of it" end
    if #left == 0 then return done(c, "GOSSIP TEST FAIL: it changed nothing: " .. text) end
    return done(c, "GOSSIP TEST PASS: " .. text .. " (" .. table.concat(left, "; ") .. ")")
end

function GT.gab(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Gossip test: a test is already running") end
    local a = RT.spawnInSight(player, 3)
    if a == nil then return RT.say(player, "Gossip test NOT RUN: no open ground") end
    local ab = RT.bodies[a.id]
    local c = { kind0 = "gab", player = player, made = { a.id }, a = a, n = 0, at = HN.now(), stock = HN.Stock.ON, home = HN.Home.ON }
    RT.talkTesting = c
    local x, y, z = math.floor(ab:getX()), math.floor(ab:getY()), math.floor(ab:getZ())
    local s1 = HN.Body.findFreeSquare(x, y, z, 1, 2)
    c.spots, c.spot = {}, 1
    local s2, room, cell = nil, getCell():getGridSquare(x, y, z):getRoom(), getCell()
    for d = 4, 6 do -- (in the same room, or out of doors as they are, and in plain view)
        for dx = -d, d do
            for dy = -d, d do
                local sq = math.max(math.abs(dx), math.abs(dy)) == d and cell:getGridSquare(x + dx, y + dy, z) or nil
                if sq ~= nil and sq:getRoom() == room and sq:isCouldSee(0) and HN.Body.isStandable(sq) then c.spots[#c.spots + 1] = sq end
            end
        end
    end
    s2 = c.spots[1]
    if s1 == nil or s2 == nil then return done(c, "GOSSIP TEST NOT RUN: no room for three people") end
    c.b = PT.stand(c, s1, s2:getX() + 0.5, s2:getY() + 0.5)
    c.o = PT.stand(c, s2, x + 0.5, y + 0.5)
    if c.b == nil or c.o == nil then return done(c, "GOSSIP TEST NOT RUN: they could not be made there") end
    for i, r in ipairs({ a, c.b, c.o }) do
        for k, v in pairs({ trust = 60, kindness = 55, caution = 45, loner = 25, nerve = 80, temper = 45, pride = 50, honesty = 60, loyalty = i == 1 and 80 or 50, ambition = 50 }) do r.pe[k] = v end
        r.hp, r.gr, r.met, r.home, r.party, r.hh, r.places, r.tales, r.chat, r.inv, r.has, r.warn, r.askOf, r.tempt, r.gone, r.tw = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
        Carry.touch(r)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do Needs.set(r, k, 0) end
        PT.quiet(r)
        RT.standBy(r.id)
        RT.walkState(r.id).gThinkAt = HN.now() + 200000
    end
    -- (Hungry, nothing of their own, and they have looked: with a place to try they would be off to it)
    a.gNo = a.gNo or {}
    a.gNo.eat, a.gNo.stock = HN.Places.now() + 600, HN.Places.now() + 600
    Needs.set(a, "hunger", 0.3)
    for _ = 1, 2 do Grudge.deed(a, c.o.id, "saved") end
    Grudge.deed(a, c.b.id, "saved")
    Grudge.deed(c.b, a.id, "saved")
    HN.Defend.testHostile, HN.Stance.testYou = false, {}
    HN.Stock.ON, HN.Home.ON, HN.WalkUp.ON = false, false, false
    Chat.ON, Chat.testing, Chat.last = false, true, nil
    RT.say(player, "Gossip test: read what they say; under a minute")
    RT.after(0.5, step)
end

return GT
