-- HN_PassTest.lua (v0.3.12): the one-press test of two who meet head-on (test window, Routes page;
-- HN_Pass). Debug tool: a player never runs this.
--
-- Pass test. Two people walk to where the other one stands, along one line: first on open ground,
-- then in the narrowest passage near you (one square wide, three or more long), when there is one.
-- Each line first with the letting by switched off, to see the difference.
--  * PASS: both got there both times, and never stood pushing at each other for more than
--    Test.JAM_S seconds. FAIL: which, with the numbers. NOT RUN: no open ground near you.
--
-- Call rate: on command only; a look four times a second for a minute at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Walk, Form, Pass = HN.RT, HN.Store, HN.Body, HN.Walk, HN.Form, HN.Pass

local Test = {}
HN.PassTest = Test
Test.JAM_S = 3
Test.R = 32

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    Pass.ON = true
    HN.tryOnce("passtest.back", function()
        HN.Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        RT.dropPeople(c.made)
    end)
    RT.say(c.player, text)
end
local function free(x, y) local sq = getCell():getGridSquare(x, y, 0) return sq ~= nil and Body.isStandable(sq) and sq or nil end
local function step1(x, y, dx, dy) local a, b = free(x, y), free(x + dx, y + dy) return a ~= nil and b ~= nil and not a:isBlockedTo(b) end
local function shut(x, y, dx, dy) local a, b = free(x, y), free(x + dx, y + dy) return a == nil or b == nil or a:isBlockedTo(b) end
-- A line to walk on: { x1, y1, x2, y2 }. narrow: a passage, and two squares on past both its ends.
local function line(px, py, narrow)
    for r = 2, Test.R do
        for x = px - r, px + r do
            for y = py - r, py + r do
                if math.max(math.abs(x - px), math.abs(y - py)) == r then
                    for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
                        local dx, dy = d[1], d[2]
                        if narrow then
                            local n = 0
                            while n < 12 and step1(x + dx * n, y + dy * n, dx, dy) and shut(x + dx * n, y + dy * n, dy, dx) and shut(x + dx * n, y + dy * n, -dy, -dx) do n = n + 1 end
                            local ok = n >= 3 and n < 12
                            local a, b = 0, 0 -- (as far on past both its ends as one can walk, four squares at most, two at least)
                            while ok and a < 4 and step1(x - dx * (a + 1), y - dy * (a + 1), dx, dy) do a = a + 1 end
                            while ok and b < 4 and step1(x + dx * (n + b - 1), y + dy * (n + b - 1), dx, dy) do b = b + 1 end
                            if ok and a >= 2 and b >= 2 then return { x - dx * a, y - dy * a, x + dx * (n - 1 + b), y + dy * (n - 1 + b), n } end
                        else
                            local ok = true
                            for k = 0, 11 do if not step1(x + dx * k, y + dy * k, dx, dy) or Form.room(x + dx * k + 0.5, y + dy * k + 0.5, 0, dy, dx, 2) < 2 or Form.room(x + dx * k + 0.5, y + dy * k + 0.5, 0, -dy, -dx, 2) < 2 then ok = false break end end
                            if ok then return { x, y, x + dx * 11, y + dy * 11, 0 } end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function person(c, x, y)
    local rec, body = RT.newPerson(getCell():getGridSquare(x, y, 0))
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.hp, rec.home, rec.gr, rec.met, rec.party = nil, nil, nil, nil, nil
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    RT.standBy(rec.id)
    return rec
end
local step
local function begin(c)
    local l = c.lines[c.at]
    Pass.ON = c.without ~= true
    if l == nil then return done(c, "PASS TEST PASS (" .. table.concat(c.words, "; ") .. (#c.lines < 2 and "; no passage near you" or "") .. ")") end
    RT.dropPeople(c.made)
    c.made = {}
    local a, b = person(c, l[1], l[2]), person(c, l[3], l[4])
    if a == nil or b == nil then return done(c, "PASS TEST NOT RUN: no room for them") end
    c.ids, c.t0, c.jam, c.most, c.pic = { a.id, b.id }, HN.now(), 0, 0, nil
    c.to = { { l[3], l[4] }, { l[1], l[2] } }
    c.n0 = Pass.count.aside + Pass.count.back
    RT.after(1.2, function()
        for i = 1, 2 do local id = c.ids[i] Walk.go(RT.bodies[id], Store.get(id), RT.walkState(id), c.to[i][1], c.to[i][2], 0, nil, nil, "pass test") end
        c.t0, c.last = HN.now(), nil
        step()
    end)
end
step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "pass" then return end
    local now, there, name = HN.now(), 0, c.at == 1 and "open ground" or "a passage"
    local p = {}
    for i = 1, 2 do
        local b = RT.bodies[c.ids[i]]
        if b == nil then return done(c, "PASS TEST FAIL: somebody is gone") end
        p[i] = { b:getX(), b:getY() }
        if HN.dist2(p[i][1], p[i][2], c.to[i][1] + 0.5, c.to[i][2] + 0.5) <= 2.9 then there = there + 1 end
    end
    if c.last ~= nil then
        local still = HN.dist2(p[1][1], p[1][2], c.last[1][1], c.last[1][2]) < 0.004 and HN.dist2(p[2][1], p[2][2], c.last[2][1], c.last[2][2]) < 0.004
        if still and HN.dist2(p[1][1], p[1][2], p[2][1], p[2][2]) < 2 then
            c.jam = c.jam + 0.25
            c.most = math.max(c.most, c.jam)
            if not c.pic then c.pic = true shot("pass" .. c.at) end
        else c.jam = 0 end
    end
    c.last = p
    if c.without and (there == 2 or c.most > 12 or now - c.t0 > 25000) then -- (what it was like before, for the comparison)
        c.words[#c.words + 1] = name .. " without it: " .. c.most .. " s against each other"
        c.without = false
        return begin(c)
    end
    if c.without == false and c.most > Test.JAM_S then return done(c, "PASS TEST FAIL: on " .. name .. " they push at each other for more than " .. Test.JAM_S .. " s") end
    if there == 2 then
        c.words[#c.words + 1] = name .. (c.lines[c.at][5] > 0 and " of " .. c.lines[c.at][5] or "") .. ": " .. HN.round((now - c.t0) / 1000) .. " s, " .. c.most .. " s against each other, made way " .. (Pass.count.aside + Pass.count.back - c.n0) .. " time(s)"
        c.at, c.without = c.at + 1, true
        return begin(c)
    end
    if now - c.t0 > 35000 then return done(c, "PASS TEST FAIL: on " .. name .. " only " .. there .. " of the two got there in 35 s") end
    RT.after(0.25, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Pass test: a test is already running") end
    local x, y = math.floor(player:getX()), math.floor(player:getY())
    local l = { line(x, y, false) }
    if l[1] == nil then return RT.say(player, "Pass test NOT RUN: no open ground near you") end
    l[2] = line(x, y, true)
    local c = { kind0 = "pass", player = player, made = {}, words = {}, lines = l, at = 1, without = true, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    HN.Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = true, false, false, false
    RT.say(player, "Pass test: hands off, a minute at most")
    begin(c)
end

return Test
