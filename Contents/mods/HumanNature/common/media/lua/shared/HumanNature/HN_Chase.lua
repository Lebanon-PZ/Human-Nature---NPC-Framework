-- Human Nature: zombies that come after survivors (chasing-plan.md).
--
-- v0.1.29 holds only the first test: does a zombie walk to a survivor when the mod
-- points it there? The whole chasing design rests on that one fact, so it is tried
-- in the real game before anything is built on it.
--
-- The test (debug command only, never by itself):
--  * makes one real zombie 8 tiles in front of the survivor nearest the player
--  * every 2 s points it at where the survivor is, with the game's own "walk to this
--    noise" call (IsoZombie.pathToSound(x, y, z), in the 42.23 jar; nothing else is
--    set on the zombie)
--  * after 12 s says how far it walked toward the spot where the survivor stood,
--    what the zombie was doing, and whether it went for a player instead; then
--    removes the zombie
--  * the survivor is held still meanwhile (no fleeing), so the answer is about the
--    zombie and nothing else
--
-- v0.1.30, from Joe's first run of it: the first version measured the gap between
-- zombie and survivor after 6 s. The zombie did set off both times (it climbed a
-- fence toward her, then walked toward her), but she saw it and walked away, and a
-- shambler covers about a tile in 5 s, so the gap grew and the test said FAIL. Now it
-- measures the zombie's own walk toward a fixed spot, and takes 10 s.
--
-- v0.1.31, from Joe's second run: one test passed (a wall in the way: the zombie
-- used the game's route finder, walked 2.4 tiles and thumped a door). Two failed on
-- open ground: the zombie never left ZombieIdleState. Read in the 42.23 jar: the
-- noise call ends in IsoGameCharacter.pathToAux, the same place our own walk orders
-- go. With a clear line it picks the straight-line state (WalkTowardState) instead of
-- the route finder, and that did not get this zombie moving. Our own bodies had the
-- same trouble (see HN_Walk.lua), and the cure there was to push the body into the
-- route finder after each order: bPathfind = true, not moving. Chase.point can now do
-- the same push. The test starts plain, and if the zombie has not moved half a tile
-- after 4 s it switches to the push, and says which one worked.
--
-- A real zombie hunts players by itself, so for a clean answer the player should be
-- out of its sight: the Invisible debug cheat, or 20 tiles away.
--
-- Call rate: nothing runs unless a test is on. While one is on, one step per
-- watchdog pass (~1/s) for 12 s: 3 to 7 engine calls a step. One test at a time.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Chase = {}
HN.Chase = Chase

Chase.TEST_DIST = 8         -- the test zombie starts this many tiles in front
Chase.TEST_POINT_MS = 2000  -- it is pointed at the survivor this often
Chase.TEST_MS = 12000       -- the test lasts this long
Chase.TEST_PUSH_MS = 4000   -- not moved by then: switch to the route-finder push
Chase.TEST_PUSH_MOVE = 0.5  -- ... "moved" means this many tiles from where it started
Chase.TEST_PASS = 1.5       -- it must walk this many tiles toward the spot to pass
Chase.test = nil            -- the running test, or nil

-- Point a zombie at a spot, as if it heard something there. 1 engine call.
-- push = also put it in the game's route finder (2 more calls), for a zombie that
-- stands idle on open ground after the plain call.
function Chase.point(zombie, x, y, z, push)
    zombie:pathToSound(math.floor(x), math.floor(y), math.floor(z))
    if push then
        zombie:setVariable("bPathfind", true)
        zombie:setMoving(false)
    end
end

-- Start the test. say(text) shows a line to the player. Returns true when started.
function Chase.testStart(body, rec, now, say)
    if Chase.test ~= nil then
        say("Chase test is already running")
        return false
    end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    -- which way the survivor faces (the facing call sight already uses)
    local fx = body:getDotWithForwardDirection(x + 1, y)
    local fy = body:getDotWithForwardDirection(x, y + 1)
    local tx, ty = math.floor(x + fx * Chase.TEST_DIST), math.floor(y + fy * Chase.TEST_DIST)
    local sq = getCell():getGridSquare(tx, ty, z)
    if sq == nil or not sq:isFree(false) then
        say("Chase test not run: no free ground " .. Chase.TEST_DIST .. " tiles in front of " .. Store.fullName(rec))
        return false
    end
    local zombie = createZombie(tx + 0.5, ty + 0.5, z, nil, 0, IsoDirections.S)
    if zombie == nil then
        say("Chase test not run: the game made no zombie")
        return false
    end
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    -- sx, sy: where the survivor stands now. The zombie's walk is measured to this spot.
    Chase.test = { zombie = zombie, body = body, name = Store.fullName(rec), say = say,
                   startAt = now, pointAt = now, startD = d, points = 0, sx = x, sy = y, sz = z,
                   zx = tx + 0.5, zy = ty + 0.5, push = false }
    HN.log("chase test: zombie made at " .. tx .. "," .. ty .. ", " .. HN.round(d) .. " tiles from " .. Chase.test.name)
    say("Chase test running: 12 seconds. Stay out of the zombie's sight")
    return true
end

-- Is this body the survivor of the running test? The watchdog holds them still.
function Chase.holds(body)
    return Chase.test ~= nil and Chase.test.body == body
end

local function testEnd(t, verdict)
    t.say(verdict) -- (say also writes the console line)
    Chase.test = nil
    HN.tryOnce("chase.testRemove", function()
        t.zombie:removeFromWorld()
        t.zombie:removeFromSquare()
    end)
end

-- One step of the running test. Called from the watchdog while a test is on.
function Chase.testStep(now)
    local t = Chase.test
    if t == nil then return end
    local zombie, body = t.zombie, t.body
    if zombie:isDead() or zombie:getCurrentSquare() == nil then
        Chase.test = nil
        t.say("CHASE TEST not finished: the test zombie died or was removed")
        return
    end
    if body:getCurrentSquare() == nil then
        testEnd(t, "CHASE TEST not finished: the survivor's body went away")
        return
    end
    -- measured to the spot the survivor stood on at the start, so it doesn't matter
    -- if they have shifted
    local d = math.sqrt(HN.dist2(t.sx, t.sy, zombie:getX(), zombie:getY()))
    if now - t.startAt >= Chase.TEST_MS then
        local closer = t.startD - d
        local tenths = math.floor(closer * 10 + 0.5)
        local sign = ""
        if tenths < 0 then sign, tenths = "-", -tenths end
        local how = sign .. math.floor(tenths / 10) .. "." .. (tenths % 10)
        local target = zombie:getTarget()
        local detail = " (from " .. HN.round(t.startD) .. " to " .. HN.round(d) .. " tiles off, pointed " .. t.points ..
            " times, it was in " .. tostring(zombie:getCurrentStateName()) .. ", going for a player: " ..
            tostring(target ~= nil and instanceof(target, "IsoPlayer")) .. ")"
        local way = ", plain pointing was enough"
        if t.push then way = ", it needed the route-finder push" end
        detail = string.sub(detail, 1, -2) .. way .. ")"
        if closer >= Chase.TEST_PASS then
            testEnd(t, "CHASE TEST OK: the zombie walked " .. how .. " tiles toward " .. t.name .. detail)
        else
            testEnd(t, "CHASE TEST FAIL: the zombie walked only " .. how .. " tiles toward " .. t.name .. detail)
        end
        return
    end
    if not t.push and now - t.startAt >= Chase.TEST_PUSH_MS
            and HN.dist2(t.zx, t.zy, zombie:getX(), zombie:getY()) < Chase.TEST_PUSH_MOVE * Chase.TEST_PUSH_MOVE then
        t.push = true
        t.pointAt = now -- push it now, not at the next 2 s mark
        HN.log("chase test: the zombie has not moved after plain pointing; trying the route-finder push")
    end
    if now >= t.pointAt then
        t.pointAt = now + Chase.TEST_POINT_MS
        t.points = t.points + 1
        Chase.point(zombie, t.sx, t.sy, t.sz, t.push)
        HN.log("chase test: pointed the zombie at " .. t.name .. ", " .. HN.round(d) .. " tiles off, zombie in " ..
            tostring(zombie:getCurrentStateName()))
    end
end

-- A new game: no test carries over.
function Chase.reset()
    Chase.test = nil
end

return Chase
