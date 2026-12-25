-- HN_FlankTest.lua (v0.3.9): the one-press test of posts out on the flank (test window, Routes page;
-- HN_Flank). Debug tool: a player never runs this. Best in a town, near a street. God mode on for it.
--
-- Flank test. Three friends. You are put on a long clear stretch (a street when there is one near),
-- say "go round", and walk along it: four legs, with a stop after each.
--   At each stop two of them are at their post within 16 seconds, 8 tiles or more off to the side
--   (or ahead and off it), and from the first stop to the last they have moved up.
--  * PASS: that. FAIL: which. NOT RUN: no stretch long enough near you.
--
-- Call rate: on command only; a look every half second for at most four minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Party, Body, Form, Flank, Carry, Order = HN.RT, HN.Store, HN.Party, HN.Body, HN.Form, HN.Flank, HN.Carry, HN.Order
local PT = HN.PeopleTest

local FT = {}
HN.FlankTest = FT
FT.MOST_S, FT.R, FT.LEG, FT.LEGS = 240, 45, 8, 4

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
    HN.tryOnce("flanktest.back", function()
        ISTimedActionQueue.clear(c.player)
        c.player:setGodMod(c.god)
        c.player:teleportTo(c.x0, c.y0, c.z)
    end)
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "flank" then return end
    local now, p = HN.now(), c.player
    local function fail(text) shot("flank_fail") return done(c, "FLANK TEST FAIL: " .. text) end
    local function again() RT.after(0.5, step) end
    for i = 1, 3 do if RT.bodies[c.made[i]] == nil then return done(c, "FLANK TEST NOT RUN: one of them went away") end end
    if now - c.start > FT.MOST_S * 1000 then return fail("still at stop " .. c.leg) end
    if c.n == 0 then
        if now - c.start < 4000 then return again() end
        c.n, c.leg = 1, 0
    end
    if c.n == 1 then -- (off on the next leg)
        c.leg = c.leg + 1
        local k = c.leg * FT.LEG
        local sq = getCell():getGridSquare(math.floor(c.sx + c.dx * k), math.floor(c.sy + c.dy * k), 0)
        ISTimedActionQueue.clear(p)
        if sq ~= nil then ISTimedActionQueue.add(ISWalkToTimedAction:new(p, sq)) end
        c.to, c.at, c.n = k, now, 2
        return again()
    end
    if c.n == 2 then
        if c.leg == 1 and not c.told and now - c.at > 1500 then
            c.told = true
            Order.give(HN.Grudge.key(p), p, "flank", "shout", c.dx, c.dy)
        end
        local on = (p:getX() - c.sx) * c.dx + (p:getY() - c.sy) * c.dy
        if on < c.to - 1 then
            if now - c.at > 15000 then return done(c, "FLANK TEST NOT RUN: you could not be walked") end
            return again()
        end
        c.at, c.n = now, 3
        return again()
    end
    -- a stop
    local there, what = 0, {}
    for i = 1, 3 do
        local st, b = RT.walkState(c.made[i]), RT.bodies[c.made[i]]
        local q = st.post
        if q ~= nil and q.there ~= nil and HN.dist2(b:getX(), b:getY(), q.x, q.y) < 9 then
            local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
            local out, on = -dx * c.dy + dy * c.dx, dx * c.dx + dy * c.dy
            if math.abs(out) >= 8 then
                there = there + 1
                what[#what + 1] = q.what .. " " .. HN.round(math.abs(out)) .. (out > 0 and " right" or " left") .. ", " .. HN.round(on) .. " ahead"
                c.first[c.made[i]] = c.first[c.made[i]] or (c.leg == 1 and on + c.to or nil)
                c.last[c.made[i]] = on + c.to
            end
        end
    end
    if there < 2 then
        if now - c.at < 16000 then return again() end
        if c.leg == 1 and not c.twice then c.twice = true c.at = now Order.give(HN.Grudge.key(p), p, "flank", "shout", c.dx, c.dy) return again() end
        local why = {}
        for i = 1, 3 do local st = RT.walkState(c.made[i]) why[i] = (st.ord and st.ord.k or "no order") .. " " .. (st.post ~= nil and st.post.what .. (st.post.there and " there" or " on the way") or "no post") end
        return fail("at stop " .. c.leg .. " only " .. there .. " at their post: " .. table.concat(why, ", "))
    end
    if c.pic ~= c.leg then
        c.pic, c.at = c.leg, now
        c.did[#c.did + 1] = "stop " .. c.leg .. ": " .. table.concat(what, "; ")
        -- (you look at one of them: the game shows nobody you do not look at)
        local n = 0
        for i = 1, 3 do
            local b, st = RT.bodies[c.made[i]], RT.walkState(c.made[i])
            if st.post ~= nil then n = n + 1 if n == 1 + HN.mod(c.leg, 2) then p:faceLocationF(b:getX(), b:getY()) end end
        end
        return again()
    end
    if now - c.at < 1200 then return again() end
    if c.shot ~= c.leg then c.shot = c.leg FT.pics = (FT.pics or 0) + 1 shot("flank" .. FT.pics) return again() end
    if c.leg < FT.LEGS then c.n = 1 return again() end
    local up = 0
    for id, on in pairs(c.last) do if c.first[id] ~= nil and on - c.first[id] >= FT.LEG then up = up + 1 end end
    if up < 2 then return fail("you walked on " .. (FT.LEGS - 1) * FT.LEG .. " tiles, and " .. up .. " of them moved up") end
    done(c, "FLANK TEST PASS")
end

function FT.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Flank test: a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local best, long = nil, FT.LEG * FT.LEGS + 4
    for dx = -FT.R, FT.R, 3 do
        for dy = -FT.R, FT.R, 3 do
            local sq = z == 0 and getCell():getGridSquare(x + dx, y + dy, 0) or nil
            if sq ~= nil and sq:getRoom() == nil and Body.isStandable(sq) then
                local v = (Flank.street(sq) and 60 or 0) - math.sqrt(dx * dx + dy * dy)
                if best == nil or v > best.v then
                    for _, w in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
                        if RT.edgeDist(x + dx + w[1] * long, y + dy + w[2] * long) > 25 and Form.room(x + dx + 0.5, y + dy + 0.5, 0, w[1], w[2], long) >= long and (best == nil or v > best.v) then best = { v = v, x = x + dx + 0.5, y = y + dy + 0.5, dx = w[1], dy = w[2] } end
                    end
                end
            end
        end
    end
    if best == nil then return RT.say(player, "Flank test NOT RUN: no long clear stretch near you") end
    local c = { kind0 = "flank", player = player, made = {}, did = {}, first = {}, last = {}, n = 0, leg = 0, start = HN.now(), x0 = player:getX(), y0 = player:getY(), z = z,
        sx = best.x, sy = best.y, dx = best.dx, dy = best.dy, god = player:isGodMod(), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    player:teleportTo(best.x, best.y, 0)
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    local who = HN.Grudge.key(player)
    for i = 1, 3 do
        local sq = Body.findFreeSquare(math.floor(best.x), math.floor(best.y), 0, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) Party.testing = false player:teleportTo(c.x0, c.y0, z) return RT.say(player, "Flank test NOT RUN: no room for three people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 60, kindness = 60, caution = 45, loner = 45, nerve = 75, temper = 50, pride = 40, honesty = 50, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
        Carry.touch(rec)
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        for _ = 1, 4 do HN.Grudge.deed(rec, who, "saved") end
        Party.join(rec, who, "love")
    end
    player:setGodMod(true)
    RT.talkTesting = c
    local f = getCell():getGridSquare(math.floor(best.x), math.floor(best.y), 0):getFloor()
    HN.log("flank test: from " .. HN.round(best.x) .. "," .. HN.round(best.y) .. ", floor " .. tostring(f ~= nil and f:getSpriteName()))
    RT.say(player, "Flank test: hands off the keys; you walk and they flank. Up to four minutes")
    RT.after(0.5, step)
end

return FT
