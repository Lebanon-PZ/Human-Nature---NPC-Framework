-- HN_LeapTest.lua (v0.2.124): the one-press test of a zombie leaping a low fence at a survivor
-- (test window, Zombies page). Debug tool: a player never runs this.
--
-- Leap test. Somebody is stood behind the nearest low fence, and one zombie after another is set
-- on them from the other side, as a zombie that was hit is (the game's own target), and sent over
-- the fence. The game's dice are loaded, so each that climbs leaps. Before v0.2.124 the first leap that reached them
-- threw the player out to the menu (see Chase.onState).
--  * PASS: LEAPS of them leapt, and none had the survivor for its target by then.
--  * FAIL: one still had, or nobody leapt in TRIES. NOT RUN: no low fence within LOOK tiles.
--  * If the game drops to the menu: that is the fault itself.
--
-- Call rate: on command only; a look ten times a second for at most a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Chase = HN.RT, HN.Store, HN.Chase

local LT = {}
HN.LeapTest = LT
LT.LEAPS, LT.TRIES, LT.LOOK = 4, 16, 25

-- The nearest low fence with two free squares on this side of it (theirs) and one beyond.
function LT.fence(player)
    local cell, px, py, z = getCell(), math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local best, bd = nil, nil
    local function free(x, y)
        local sq = cell:getGridSquare(x, y, z)
        return sq ~= nil and sq:isFree(false) and sq:getRoom() == nil and sq
    end
    for x = px - LT.LOOK, px + LT.LOOK do
        for y = py - LT.LOOK, py + LT.LOOK do
            local sq = cell:getGridSquare(x, y, z)
            local d = HN.dist2(x, y, px, py)
            if sq ~= nil and (bd == nil or d < bd) then
                local a, b, dir = nil, nil, nil
                if sq:has(IsoFlagType.HoppableN) then
                    a, b, dir = free(x, y - 1), free(x, y) and free(x, y + 1), IsoDirections.S
                elseif sq:has(IsoFlagType.HoppableW) then
                    a, b, dir = free(x - 1, y), free(x, y) and free(x + 1, y), IsoDirections.E
                end
                if a and b then best, bd = { from = a, to = b, dir = dir }, d end
            end
        end
    end
    return best
end

local function off(c)
    if c.z ~= nil then
        local z = c.z
        c.z = nil
        HN.tryOnce("leaptest.off", function() if not z:isDead() then z:removeFromWorld() z:removeFromSquare() end end)
    end
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "leap" then return end
    local function stop(text) off(c) Chase.holdHook = c.hold HN.PeopleTest.finish(c, text) end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then return stop("LEAP TEST NOT RUN: they went away") end
    c.n = c.n + 1
    local f = c.f
    if c.z == nil then
        if c.leaps >= LT.LEAPS and Chase.climbs - c.climbs < c.leaps then return stop("LEAP TEST FAIL: " .. c.leaps .. " climbed, and the game told of " .. Chase.climbs - c.climbs) end
        if c.leaps >= LT.LEAPS then return stop("LEAP TEST PASS: " .. c.leaps .. " of " .. c.tries .. " zombies leapt the fence at them, and the game went on") end
        if c.tries >= LT.TRIES then return stop("LEAP TEST FAIL: " .. c.tries .. " zombies sent over a fence, and " .. c.leaps .. " leapt") end
        c.tries = c.tries + 1
        body:setX(f.to:getX() + 0.5) body:setY(f.to:getY() + 0.5)
        c.z = createZombie(f.from:getX() + 0.5, f.from:getY() + 0.5, f.from:getZ(), nil, 0, f.dir)
        c.at, c.sent, c.saw = c.n, false, false
        return RT.after(0.3, step)
    end
    local z = c.z
    if not c.sent then
        c.sent = true
        z:setTarget(body)
        Chase.seat(z, rec, HN.now(), body:getX(), body:getY(), body:getZ())
        z:climbOverFence(f.dir)
        HN.log("LEAP TEST: zombie " .. c.tries .. " sent from " .. f.from:getX() .. "," .. f.from:getY() .. " while in " .. tostring(z:getCurrentStateName()))
    elseif z:getCurrentStateName() == "ClimbOverFenceState" then
        if not c.saw then
            -- (the game's dice are loaded: every one of them leaps)
            HN.log("LEAP TEST: zombie " .. c.tries .. " climbs, outcome " .. tostring(z:getVariableString("ClimbFenceOutcome")) .. ", aimed at them: " .. tostring(z:getTarget() == body))
            z:setVariable("ClimbFenceOutcome", "lunge")
            -- (struck by them half way over: the game aims it at them)
            z:setTarget(body)
            Chase.afterHit(z)
            c.saw, c.up, c.leaps = true, c.n, c.leaps + 1
        end
        if Chase.LETGO and z:getTarget() == body then return stop("LEAP TEST FAIL: over the fence, and still aimed at them by the game") end
    elseif c.saw and c.n - c.up > 6 or c.n - c.at > 25 then
        HN.log("LEAP TEST: zombie " .. c.tries .. (c.saw and " leapt" or " did not leap") .. "; now in " .. tostring(z:getCurrentStateName()))
        off(c)
    elseif z:getCurrentSquare() == f.from and not c.saw then z:setTarget(body) z:climbOverFence(f.dir) -- (it takes the order only when it stands or walks its route)
    end
    RT.after(0.1, step)
end

function LT.leap(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Leap test: a test is already running") end
    local f = LT.fence(player)
    if f == nil then return RT.say(player, "LEAP TEST NOT RUN: no low fence within " .. LT.LOOK .. " tiles") end
    local c = { kind0 = "leap", player = player, made = {}, n = 0, tries = 0, leaps = 0, climbs = Chase.climbs, f = f }
    local rec, body = HN.PeopleTest.stand(c, f.to, f.from:getX() + 0.5, f.from:getY() + 0.5)
    if rec ~= nil then c.id = rec.id end
    RT.talkTesting = c
    c.hold = Chase.holdHook
    Chase.holdHook = function(b) return b == body or c.hold ~= nil and c.hold(b) end
    if body == nil then Chase.holdHook = c.hold return HN.PeopleTest.finish(c, "LEAP TEST NOT RUN: nobody could be made there") end
    RT.say(player, "Leap test: zombies leap a fence at somebody; under a minute")
    RT.after(0.5, step)
end

return LT
