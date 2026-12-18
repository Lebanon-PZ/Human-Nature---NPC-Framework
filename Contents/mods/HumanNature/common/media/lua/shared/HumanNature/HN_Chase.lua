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

--
-- v0.1.32, step 1 of chasing-plan.md: zombies notice survivors and follow them.
-- They never hurt them yet (bites wait until survivors can fight back).
--  * Notice: a zombie on the survivor's floor within 10 tiles by day, sliding to 6
--    at night. Within 3 tiles from any side; further off the survivor must be in
--    front of the zombie. A running or sprinting survivor is noticed at 15 tiles
--    from any side (feet are loud; a stand-in until hearing is built). Always with a
--    clear line. A zombie that is after a player is never taken.
--  * Follow: every 2 s the zombie is pointed at where its survivor is now. It walks,
--    climbs and thumps doors by itself. It is let go when it dies, goes for a player,
--    the survivor's body goes away, the survivor is over 20 tiles off, or after 10 s
--    with no clear line. Letting go = we stop pointing; the game takes it back.
--  * Caps: 8 zombies per survivor, 40 in all.
--
-- Call rate (step 1): everything rides on the watchdog's one pass a second and the
-- zombie list HN_Flee already scanned. No new loop.
--  * Notice: per survivor every 2 s (zombies are slow to notice), half the survivors
--    on each pass. Plain math over the zombie list, then for the nearest 3 not yet
--    chasing: 1 to 4 engine calls each. At most 20 line checks a pass for everyone.
--  * Follow: per chasing zombie every 2 s (a survivor moves 2 to 12 tiles in that
--    time; the zombie corrects as it goes): about 9 engine calls, one of them a line
--    check. 40 chasing at most, so about 20 zombies handled a second in the worst case.
--  * With no zombie near any survivor: the per-survivor math only. No allocation
--    after load.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Sense = require "HumanNature/HN_Sense"
local Flee = require "HumanNature/HN_Flee"

local Chase = {}
HN.Chase = Chase

Chase.DAY = 10              -- a zombie notices a survivor this far off by day
Chase.NIGHT = 6             -- ... and this far at full night
Chase.LOUD = 15             -- ... and a running or sprinting one this far, from any side
Chase.NEAR = 3              -- this close, noticed from any side
Chase.LOSE_DIST = 20        -- survivor further than this: the zombie gives up
Chase.LOSE_MS = 10000       -- no clear line for this long: it gives up
Chase.PER_SURVIVOR = 8      -- zombies after one survivor, at most
Chase.MAX = 40              -- zombies chasing in all, at most
Chase.NOTICE_MS = 2000      -- each survivor is checked this often
Chase.POINT_MS = 2000       -- each chasing zombie is pointed again this often
Chase.PER_NOTICE = 3        -- zombies tried per survivor per check, nearest first
Chase.PER_PASS = 20         -- notice line checks per watchdog pass, everyone together
Chase.PUSH_MOVE = 0.3       -- moved less than this since the last pointing ...
Chase.PUSH_DIST = 2         -- ... and still this far off: push it into the route finder
Chase.REACH = 1             -- this close it has arrived: not pointed
local SLACK = 100           -- ms; so "every 2 s" lands on every 2nd watchdog pass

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

---------------------------------------------------------------------------
-- Step 1 (v0.1.32): zombies notice survivors and follow them. No bites.
---------------------------------------------------------------------------
-- The chase list: MAX fixed slots, reused. Nothing is written on the zombie.
local cZ, cId, cName = {}, {}, {}   -- the zombie, its survivor's record id and name
local cAt, cSeen = {}, {}           -- next pointing time; last time the line was clear
local cX, cY = {}, {}               -- where the zombie stood at the last pointing
local slotOf = {}                   -- zombie -> its slot (so "already chasing?" is one lookup)
local total = 0
local budget = 0                    -- notice line checks left this pass
local turn = 0                      -- hands out odd and even starts (staggering)
local nI, nD = {}, {}               -- reused: the nearest few zombies for one notice

function Chase.total() return total end
function Chase.isChasing(zombie) return slotOf[zombie] ~= nil end

-- How many zombies are after this survivor. Plain Lua over the 40 slots.
function Chase.count(id)
    local n = 0
    for s = 1, Chase.MAX do
        if cZ[s] ~= nil and cId[s] == id then n = n + 1 end
    end
    return n
end

-- How far off a zombie notices a survivor right now. loud = running or sprinting.
-- Plain math on the light HN_Sense already read (once every 10 s, for everyone).
function Chase.noticeRange(loud)
    if loud then return Chase.LOUD end
    local share = (Sense.light - Sense.DARK_MIN) / (1 - Sense.DARK_MIN)
    if share < 0 then share = 0 elseif share > 1 then share = 1 end
    return Chase.NIGHT + (Chase.DAY - Chase.NIGHT) * share
end

local function drop(s, why)
    HN.log("a zombie loses " .. cName[s] .. " (" .. why .. ")")
    slotOf[cZ[s]] = nil
    cZ[s], cId[s], cName[s] = nil, nil, nil
    total = total - 1
end

local function add(zombie, rec, now, d2)
    for s = 1, Chase.MAX do
        if cZ[s] == nil then
            cZ[s], cId[s], cName[s] = zombie, rec.id, Store.fullName(rec)
            cAt[s], cSeen[s], cX[s], cY[s] = now, now, nil, nil -- pointed on the next pass
            slotOf[zombie] = s
            total = total + 1
            HN.log("a zombie notices " .. cName[s] .. ", " .. HN.round(math.sqrt(d2)) .. " tiles away")
            return true
        end
    end
    return false
end

-- Do zombies near this survivor notice them? Called once per watchdog pass for each
-- survivor with a body; the survivor's own timer lets the real check run every 2 s.
-- Cheapest first: plain math over the shared zombie list picks the nearest few, then
-- per zombie 1 call (is it after a player?), 2 calls (which way it faces, only when
-- that matters), and last the line check.
function Chase.notice(body, rec, st, now)
    if st.cNoticeAt == nil then
        -- survivors take turns: half are checked now, half a pass later
        turn = turn + 1
        st.cNoticeAt = now
        if turn % 2 == 1 then st.cNoticeAt = now + 1000 - SLACK end
    end
    if now < st.cNoticeAt then return end
    st.cNoticeAt = now + Chase.NOTICE_MS - SLACK
    if total >= Chase.MAX then return end
    local room = Chase.PER_SURVIVOR - Chase.count(rec.id)
    if room <= 0 then return end
    local zn, zx, zy, zz, zo = Flee.zombies()
    if zn == 0 then return end

    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local loud = (st.fleePace or 0) >= 1
    local r = Chase.noticeRange(loud)
    local r2 = r * r
    local testZombie = nil
    if Chase.test ~= nil then testZombie = Chase.test.zombie end
    local n, want = 0, Chase.PER_NOTICE
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and (n < want or d2 < nD[n]) and slotOf[zo[i]] == nil and zo[i] ~= testZombie then
                -- keep the nearest few, nearest first
                local at = n + 1
                if at > want then at = want end
                while at > 1 and nD[at - 1] > d2 do
                    nI[at], nD[at] = nI[at - 1], nD[at - 1]
                    at = at - 1
                end
                nI[at], nD[at] = i, d2
                if n < want then n = n + 1 end
            end
        end
    end

    local near2 = Chase.NEAR * Chase.NEAR
    for c = 1, n do
        if room <= 0 or total >= Chase.MAX then return end
        if budget <= 0 then
            st.cNoticeAt = now -- no line checks left this pass: first in line next pass
            return
        end
        local i = nI[c]
        local zombie = zo[i]
        -- never pull a zombie off a player: the game is running that chase
        if zombie:getTarget() == nil then
            local ok = loud or nD[c] <= near2
            if not ok then
                -- the survivor must be in front of the zombie (its front half)
                local fx = zombie:getDotWithForwardDirection(zx[i] + 1, zy[i])
                local fy = zombie:getDotWithForwardDirection(zx[i], zy[i] + 1)
                ok = Flee.inFront(x - zx[i], y - zy[i], fx, fy) > 0
            end
            if ok then
                budget = budget - 1
                if body:CanSee(zombie) == true and add(zombie, rec, now, nD[c]) then room = room - 1 end
            end
        end
    end
end

-- Once per watchdog pass. Gives the pass its line-check budget, then looks after
-- each chasing zombie whose 2 s are up: drop it, or point it at its survivor again.
-- bodies = record id -> body. With nobody chasing: one compare.
function Chase.update(now, bodies)
    budget = Chase.PER_PASS
    if total == 0 then return end
    local lose2 = Chase.LOSE_DIST * Chase.LOSE_DIST
    local reach2 = Chase.REACH * Chase.REACH
    local pushD2 = Chase.PUSH_DIST * Chase.PUSH_DIST
    local pushM2 = Chase.PUSH_MOVE * Chase.PUSH_MOVE
    for s = 1, Chase.MAX do
        local zombie = cZ[s]
        if zombie ~= nil and now >= cAt[s] then
            cAt[s] = now + Chase.POINT_MS - SLACK
            local body = bodies[cId[s]]
            if zombie:isDead() or zombie:getCurrentSquare() == nil then
                drop(s, "the zombie is gone")
            elseif body == nil or body:getCurrentSquare() == nil or Chase.holds(body) then
                drop(s, "they are gone")
            elseif zombie:getTarget() ~= nil then
                drop(s, "it went for a player")
            else
                local zx, zy = zombie:getX(), zombie:getY()
                local bx, by = body:getX(), body:getY()
                local d2 = HN.dist2(zx, zy, bx, by)
                if d2 > lose2 then
                    drop(s, "too far")
                else
                    if body:CanSee(zombie) == true then cSeen[s] = now end
                    if now - cSeen[s] >= Chase.LOSE_MS then
                        drop(s, "out of sight too long")
                    elseif d2 > reach2 then
                        -- a zombie climbing, thumping a door, eating or on the ground is left alone
                        local state = zombie:getCurrentStateName()
                        if state == "ZombieIdleState" or state == "WalkTowardState" or state == "PathFindState" then
                            -- the push only for one that stood still since the last pointing
                            -- (its own steps are measured, not the gap: the survivor moves too)
                            local push = cX[s] ~= nil and d2 > pushD2 and HN.dist2(zx, zy, cX[s], cY[s]) < pushM2
                            cX[s], cY[s] = zx, zy
                            Chase.point(zombie, bx, by, body:getZ(), push)
                        else
                            cX[s] = nil
                        end
                    end
                end
            end
        end
    end
end

-- A new game: no test and no chase carries over.
function Chase.reset()
    Chase.test = nil
    for s = 1, Chase.MAX do cZ[s], cId[s], cName[s] = nil, nil, nil end
    slotOf = {}
    total = 0
end

return Chase
