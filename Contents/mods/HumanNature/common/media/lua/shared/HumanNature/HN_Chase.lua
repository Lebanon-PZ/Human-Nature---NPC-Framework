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
--  * after 6 s says how many tiles closer it came, what the zombie was doing, and
--    whether it went for a player instead; then removes the zombie
--
-- A real zombie hunts players by itself, so for a clean answer the player should be
-- out of its sight: the Invisible debug cheat, or 20 tiles away.
--
-- Call rate: nothing runs unless a test is on. While one is on, one step per
-- watchdog pass (~1/s) for 6 s: 3 to 5 engine calls a step. One test at a time.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Chase = {}
HN.Chase = Chase

Chase.TEST_DIST = 8         -- the test zombie starts this many tiles in front
Chase.TEST_POINT_MS = 2000  -- it is pointed at the survivor this often
Chase.TEST_MS = 6000        -- the test lasts this long
Chase.TEST_PASS = 2         -- it must come this many tiles closer to pass
Chase.test = nil            -- the running test, or nil

-- Point a zombie at a spot, as if it heard something there. 1 engine call.
function Chase.point(zombie, x, y, z)
    zombie:pathToSound(math.floor(x), math.floor(y), math.floor(z))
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
    Chase.test = { zombie = zombie, body = body, name = Store.fullName(rec), say = say,
                   startAt = now, pointAt = now, startD = d, points = 0 }
    HN.log("chase test: zombie made at " .. tx .. "," .. ty .. ", " .. HN.round(d) .. " tiles from " .. Chase.test.name)
    say("Chase test running: 6 seconds. Stay out of the zombie's sight")
    return true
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
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local d = math.sqrt(HN.dist2(bx, by, zombie:getX(), zombie:getY()))
    if now - t.startAt >= Chase.TEST_MS then
        local closer = t.startD - d
        local tenths = math.floor(closer * 10 + 0.5)
        local sign = ""
        if tenths < 0 then sign, tenths = "-", -tenths end
        local how = sign .. math.floor(tenths / 10) .. "." .. (tenths % 10)
        local target = zombie:getTarget()
        local detail = " (from " .. HN.round(t.startD) .. " to " .. HN.round(d) .. " tiles, pointed " .. t.points ..
            " times, it was in " .. tostring(zombie:getCurrentStateName()) .. ", going for a player: " ..
            tostring(target ~= nil and instanceof(target, "IsoPlayer")) .. ")"
        if closer >= Chase.TEST_PASS then
            testEnd(t, "CHASE TEST OK: the zombie came " .. how .. " tiles closer to " .. t.name .. detail)
        else
            testEnd(t, "CHASE TEST FAIL: the zombie came only " .. how .. " tiles closer to " .. t.name .. detail)
        end
        return
    end
    if now >= t.pointAt then
        t.pointAt = now + Chase.TEST_POINT_MS
        t.points = t.points + 1
        Chase.point(zombie, bx, by, bz)
        HN.log("chase test: pointed the zombie at " .. t.name .. ", " .. HN.round(d) .. " tiles apart, zombie in " ..
            tostring(zombie:getCurrentStateName()))
    end
end

-- A new game: no test carries over.
function Chase.reset()
    Chase.test = nil
end

return Chase
