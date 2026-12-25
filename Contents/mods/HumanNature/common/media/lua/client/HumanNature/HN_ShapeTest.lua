-- HN_ShapeTest.lua (v0.3.3): the one-press test of the shapes people walk in (test window, Routes
-- page; tactics-plan.md stage T2). Debug tool: a player never runs this.
--
-- Shape test. Stand near a wide open place (a car park, a field), Invisible on. Five survivors are
-- made; four of them go with the first, who walks up and down. On each walk something else is so
-- (the test stands in for what they know of the dead: there are none):
--   nothing about; the dead ahead, close; ahead, further off; to one side; behind; on two sides;
--   one of them badly hurt; and at the end they stop.
-- Looked at four times a second over the second half of each walk: which shape, and how far
-- everybody is from their place in it.
--  * PASS: the right shape each time, and kept. FAIL: which one, with the numbers. NOT RUN: no
--    open ground.
--
-- Call rate: on command only; a look every quarter second for at most four minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Party, Body, Walk, Form = HN.RT, HN.Store, HN.Party, HN.Body, HN.Walk, HN.Form
local PT = HN.PeopleTest

local ST = {}
HN.ShapeTest = ST
ST.MOST_S = 260
ST.LEG_S = 30
ST.LONG, ST.SHORT = 24, 16     -- how long an open strip is looked for, and the least that will do
ST.OFF = 1.9                   -- from their places on average: kept
ST.SHARE = 0.6                 -- the right shape for this share of the looks

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function one(v) return HN.round(v * 10) / 10 end
-- where: tiles along and across from the first one, for each of the dead they are to know of
ST.WALKS = {
    { kind = "wedge" },
    { kind = "line", dead = { { 6, 0 } } },
    { kind = "flank", dead = { { 14, 0 } } },
    { kind = "screen", dead = { { 1, 10 } } },
    { kind = "guard", dead = { { -10, 0 } } },
    { kind = "diamond", dead = { { -10, 0 }, { 1, 10 } } },
    { kind = "box", hurt = true },
    { kind = "ring", halt = true },
}

-- How smooth is it to look at? Every frame while the test runs: where each of those who follow is,
-- in windows of a sixth of a second, while the first one is on the way. Counted for each of three
-- kinds of moment ("turn": the first seconds after the first one turned right about; "limp": with
-- the hurt one along; "way": the rest):
--   stall   all but standing in one window, walking well in the one before
--   change  from a walk to a jog, or back
--   hung    wants to be somewhere and gets nowhere for a second: on each other (a body within arm's
--           reach), or on a thing (a fence, a door, a tree, a wall beside them)
ST.TURN_MS = 4500
local function onWhat(c, i, x, y)
    for k = 1, #c.made do
        local b = k ~= i and RT.bodies[c.made[k]] or nil
        if b ~= nil and HN.dist2(b:getX(), b:getY(), x, y) < 0.8 then return "each other" end
    end
    local cell = getCell()
    local sq = cell:getGridSquare(math.floor(x), math.floor(y), c.z)
    for ox = -1, 1 do
        for oy = -1, 1 do
            local o = cell:getGridSquare(math.floor(x) + ox, math.floor(y) + oy, c.z)
            if o == nil or not Body.isStandable(o) or o:HasTree() then return "a thing" end
            if ox * oy == 0 and o ~= sq and (sq:isHoppableTo(o) or sq:getDoorTo(o) ~= nil or sq:isBlockedTo(o)) then return "a thing" end
        end
    end
    return "nothing"
end
local function watch()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "shape" or c.legAt == nil or ST.WALKS[c.walk] == nil or ST.WALKS[c.walk].halt then return end
    local now = HN.now()
    local s = c.smooth
    if s == nil then
        s = { at = now, x = {}, y = {}, v = {}, pace = {}, slow = {}, n = {} }
        for _, k in ipairs({ "way", "turn", "limp" }) do s.n[k] = { time = 0, stall = 0, change = 0, ["each other"] = 0, ["a thing"] = 0, ["nothing"] = 0 } end
        c.smooth = s
    end
    if now - s.at < 160 then return end
    local dt = (now - s.at) / 1000
    s.at = now
    local going = Store.get(c.made[1]).goalX ~= nil
    local n = s.n[ST.WALKS[c.walk].hurt and "limp" or now - c.legAt < ST.TURN_MS and "turn" or "way"]
    if going then n.time = n.time + dt end
    for i = 2, #c.made do
        local b, r = RT.bodies[c.made[i]], Store.get(c.made[i])
        if b ~= nil then
            local x, y = b:getX(), b:getY()
            local v = s.x[i] ~= nil and math.sqrt(HN.dist2(x, y, s.x[i], s.y[i])) / dt or 0
            local p = (Body.paces[b] or 0) >= 1
            if going then
                if v < 0.4 and (s.v[i] or 0) > 1 then
                    n.stall = n.stall + 1
                    local g = RT.walkState(r.id).goal
                    local why = r.goalX == nil and "stood" or g ~= nil and g.goAt ~= nil and now - g.goAt < 700 and "order" or "way"
                    s.why = s.why or {}
                    local key = tostring(ST.WALKS[c.walk].kind) .. " " .. why
                    s.why[key] = (s.why[key] or 0) + 1
                end
                if s.pace[i] ~= nil and p ~= s.pace[i] then n.change = n.change + 1 end
                if v < 0.3 and r.goalX ~= nil and RT.walkState(r.id).held == nil then
                    s.slow[i] = (s.slow[i] or 0) + dt
                    if s.slow[i] >= 1 then
                        s.slow[i] = -3 -- (once for each time)
                        local on = onWhat(c, i, x, y)
                        n[on] = n[on] + 1
                        HN.dlog("shape test: " .. Store.fullName(r) .. " hangs at " .. one(x) .. "," .. one(y) .. " on " .. on .. " (" .. tostring(ST.WALKS[c.walk].kind) .. ")")
                    end
                else s.slow[i] = 0 end
            end
            s.x[i], s.y[i], s.v[i], s.pace[i] = x, y, v, p
        end
    end
end

local function done(c, text)
    Events.OnTick.Remove(watch)
    if c.smooth ~= nil then
        for _, k in ipairs({ "way", "turn", "limp" }) do
            local n = c.smooth.n[k]
            local m = n.time * (#c.made - 1) / 60
            if k == "limp" and c.smooth.why ~= nil then
                local t = {}
                for q, v in pairs(c.smooth.why) do t[#t + 1] = q .. " " .. v end
                table.sort(t)
                HN.dlog("shape test, stalls: " .. table.concat(t, ", "))
            end
            if m > 0 then c.did[#c.did + 1] = "A MINUTE EACH, " .. k .. ": stalls " .. one(n.stall / m) .. ", walk and jog changes " .. one(n.change / m) .. ", hung on each other " .. one(n["each other"] / m) .. ", on a thing " .. one(n["a thing"] / m) .. ", on nothing " .. one(n["nothing"] / m) end
        end
    end
    Form.testDead = nil
    HN.Stance.test, Party.testing = nil, false
    HN.Sound.on, HN.Stance.ON = c.soundOn, c.stanceOn
    HN.WalkUp.ON = c.walkUp ~= false
    HN.Flank.ON = true
    if HN.Chat ~= nil then HN.Chat.ON = c.chatOn end
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil then r.party = nil end
    end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " [" .. table.concat(c.did, "; ") .. "]" or ""))
end

local function begin(c, now)
    local w = ST.WALKS[c.walk]
    c.legAt, c.n, c.right, c.sum, c.seen, c.pic = now, 0, 0, 0, {}, false
    if w.hurt then for k = 12, 13 do HN.Health.wound(Store.get(c.made[3]), k, "dw", nil, nil, "the test") end end
    if w.halt then Store.get(c.made[3]).hp = nil return end
    c.at = 3 - c.at
    local e = c.ends[c.at]
    Walk.go(RT.bodies[c.made[1]], Store.get(c.made[1]), RT.walkState(c.made[1]), e[1], e[2], c.z, nil, nil, "shape test")
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "shape" then return end
    local now = HN.now()
    for i = 1, #c.made do if RT.bodies[c.made[i]] == nil then return done(c, "SHAPE TEST NOT RUN: one of them went away") end end
    if now - c.start > ST.MOST_S * 1000 then return done(c, "SHAPE TEST FAIL: still at walk " .. c.walk .. " after " .. ST.MOST_S .. " s") end
    local w, lead = ST.WALKS[c.walk], RT.bodies[c.made[1]]
    local x, y, id = lead:getX(), lead:getY(), c.made[1]
    if c.auto then c.player:faceLocationF(x, y) end
    -- what they know of the dead, always so far from the first one
    local e, o = c.ends[c.at], c.ends[3 - c.at]
    local l = math.sqrt(HN.dist2(e[1], e[2], o[1], o[2]))
    local hx, hy = (e[1] - o[1]) / l, (e[2] - o[2]) / l
    if w.dead ~= nil then
        local z = { x = {}, y = {}, z = {}, t = {} }
        for i = 1, #w.dead do
            z.x[i], z.y[i], z.z[i], z.t[i] = x + hx * w.dead[i][1] - hy * w.dead[i][2], y + hy * w.dead[i][1] + hx * w.dead[i][2], c.z, now
        end
        Form.testDead = z
    else Form.testDead = nil end
    local gone = HN.dist2(x, y, o[1] + 0.5, o[2] + 0.5)
    local there = HN.dist2(x, y, e[1] + 0.5, e[2] + 0.5) <= 2.3
    local g = Form.groups[id]
    local look = w.halt and now - c.legAt > 7000 or not w.halt and gone > l * l * 0.36 and not there
    if look and g ~= nil then
        c.n = c.n + 1
        c.seen[g.kind] = (c.seen[g.kind] or 0) + 1
        if g.kind == w.kind then
            local sum, m = 0, 0
            for i = 2, #c.made do
                local r, b = Store.get(c.made[i]), RT.bodies[c.made[i]]
                local f = r.party ~= nil and Form.spot(r, RT.walkState(r.id), id, Party.trails[id], lead) or nil
                if f ~= nil then sum, m = sum + math.sqrt(HN.dist2(b:getX(), b:getY(), f.x, f.y)), m + 1 end
            end
            if m > 0 then c.right, c.sum = c.right + 1, c.sum + sum / m end
        end
        if not c.pic and (w.halt and now - c.legAt > 9000 or not w.halt and gone > l * l * 0.5) then
            c.pic = true
            shot("shape_" .. w.kind)
            local t = {}
            for i = 1, #c.made do local b = RT.bodies[c.made[i]] t[i] = one((b:getX() - x) * hx + (b:getY() - y) * hy) .. "," .. one((b:getY() - y) * hx - (b:getX() - x) * hy) end
            HN.dlog("shape " .. w.kind .. ", seen from above (along, across): " .. table.concat(t, " "))
        end
    end
    if not w.halt and not there then
        if now - c.legAt > ST.LEG_S * 1000 then return done(c, "SHAPE TEST NOT RUN: the first one could not walk the strip (walk " .. c.walk .. ")") end
        if Store.get(id).goalX == nil and now - c.legAt > 3000 then Walk.go(lead, Store.get(id), RT.walkState(id), e[1], e[2], c.z, nil, nil, "shape test") end
        return RT.after(0.25, step)
    end
    if w.halt and now - c.legAt < 11000 then return RT.after(0.25, step) end
    -- the walk is over
    local seen = {}
    for k, v in pairs(c.seen) do seen[#seen + 1] = k .. " " .. v end
    local mean = c.right > 0 and c.sum / c.right or 99
    c.did[#c.did + 1] = w.kind .. ": " .. (c.right > 0 and one(mean) .. " tiles from their places" or "never") .. (c.right < c.n and " (" .. table.concat(seen, ", ") .. ")" or "")
    if c.n == 0 or c.right < c.n * ST.SHARE then c.bad[#c.bad + 1] = "no " .. w.kind elseif mean > ST.OFF then c.bad[#c.bad + 1] = "a poor " .. w.kind end
    c.walk = c.walk + 1
    if c.walk > #ST.WALKS then
        if #c.bad > 0 then return done(c, "SHAPE TEST FAIL: " .. table.concat(c.bad, ", ")) end
        return done(c, "SHAPE TEST PASS")
    end
    begin(c, now)
    RT.after(0.25, step)
end

-- The longest open strip about: { x, y of one end, of the other }, or nil. Test only.
local function strip(x, y, z)
    local best, bestL = nil, ST.SHORT - 1
    for ox = -40, 40, 5 do
        for oy = -40, 40, 5 do
            local sq = getCell():getGridSquare(x + ox, y + oy, z)
            if sq ~= nil and sq:getRoom() == nil and Body.isStandable(sq) then
                for k = 1, 2 do
                    local dx, dy = k == 1 and 1 or 0, k == 2 and 1 or 0
                    local len = Form.room(x + ox, y + oy, z, dx, dy, ST.LONG)
                    if len > bestL then
                        local ok = true
                        for a = 0, len, 3 do
                            if Form.room(x + ox + dx * a, y + oy + dy * a, z, dy, dx, 5) < 5 or Form.room(x + ox + dx * a, y + oy + dy * a, z, -dy, -dx, 5) < 5 then ok = false break end
                        end
                        if ok then best, bestL = { x + ox, y + oy, x + ox + dx * len, y + oy + dy * len }, len end
                    end
                end
            end
        end
    end
    return best
end

ST.strip = strip -- (HN_RoleTest)

function ST.shape(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Shape test: a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local s = strip(x, y, z)
    if s == nil then return RT.say(player, "Shape test NOT RUN: no open strip " .. ST.SHORT .. " tiles long and ten wide within 40 tiles") end
    local c = { kind0 = "shape", player = player, made = {}, did = {}, bad = {}, z = z, walk = 1, at = 1, start = HN.now(), ends = { { s[1], s[2] }, { s[3], s[4] } },
        soundOn = HN.Sound.on, stanceOn = HN.Stance.ON, walkUp = HN.WalkUp.ON, chatOn = HN.Chat ~= nil and HN.Chat.ON }
    if HN.Auto ~= nil and HN.Auto.run ~= nil then -- (a self-run: stood to one side of the middle, where pictures show them)
        c.auto = true
        local mx, my = (s[1] + s[3]) / 2, (s[2] + s[4]) / 2
        player:teleportTo(mx + (s[2] ~= s[4] and 6 or 0) + 0.5, my + (s[1] ~= s[3] and 6 or 0) + 0.5, z)
    end
    HN.Defend.testHostile, HN.Stance.test, Party.testing = false, "ease", true
    HN.Flank.ON = false -- (v0.3.9: the shape itself is measured here, as it is where there are no posts; those: the Flank test)
    HN.WalkUp.ON = false -- (one of them came over to talk, and spoilt the ring)
    for i = 1, 5 do
        local sq = i == 1 and getCell():getGridSquare(s[1], s[2], z) or Body.findFreeSquare(s[1], s[2], z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then HN.WalkUp.ON, HN.Flank.ON = c.walkUp, true RT.dropPeople(c.made) HN.Defend.testHostile, HN.Stance.test, Party.testing = nil, nil, false return RT.say(player, "Shape test NOT RUN: no room for five people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 50, kindness = 60, caution = 45, loner = 45, nerve = 60, temper = 40, pride = 40, honesty = 50, loyalty = 60, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo = nil, nil, nil, nil, nil, nil
        RT.standBy(rec.id)
        RT.walkState(rec.id).gThinkAt = HN.now() + 300000
        HN.Goals.pending[rec.id] = nil
    end
    for i = 2, 5 do
        for _ = 1, 2 do HN.Grudge.deed(Store.get(c.made[i]), c.made[1], "saved") HN.Grudge.deed(Store.get(c.made[1]), c.made[i], "saved") end
        Party.join(Store.get(c.made[i]), c.made[1], "love")
        Store.get(c.made[i]).party.at = HN.Places.now() - Form.PRACTICE_MIN -- (old friends: how strangers keep a shape is not the question)
    end
    HN.Sound.on, HN.Stance.ON = false, false
    if HN.Chat ~= nil then HN.Chat.ON = false end
    RT.talkTesting = c
    Events.OnTick.Add(watch)
    RT.say(player, "Shape test: five walk up and down, each time in another shape; about two minutes")
    RT.after(2, function() begin(c, HN.now()) step() end)
end

return ST
