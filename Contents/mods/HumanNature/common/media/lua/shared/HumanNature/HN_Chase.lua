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
-- v0.1.32 to v0.1.37, step 1 of chasing-plan.md: zombies notice survivors and follow them.
-- They never hurt them yet (bites wait until survivors can fight back).
--  * Notice: a zombie on the survivor's floor, within that zombie's own sight (see
--    "Zombie sight" below: 10 to 20 tiles). Within 3 tiles from any side; further
--    off the survivor must be in front of the zombie. Always with a clear line. A
--    zombie that is after a player is never taken.
--    (v0.1.32 to v0.1.38 also noticed a running or sprinting survivor at 15 tiles
--    from any side, a stand-in for hearing. v0.1.39 took it out: a moving survivor
--    now makes real noise, HN_Sound, and the game's zombies walk to it themselves.
--    Once such a zombie has a clear look, the rules here take over.)
--  * Follow: every 2 s the zombie is pointed at the spot where it last saw its
--    survivor. While it sees them that is where they are now; once they are out of
--    its sight it heads for the last spot and waits there. It walks, climbs and
--    thumps doors by itself. It is let go when it dies, goes for a player, the
--    survivor's body goes away, its memory runs out (see "Zombie memory" below), or
--    the survivor is more than 80 tiles away.
--    Letting go = we stop pointing; the game takes it back.
--  * Caps: 8 zombies per survivor, 40 in all.
--
-- Zombie sight (v0.1.33, Joe's call: a zombie sees a survivor as far as it sees a
-- player, by the world's own Zombie Lore "Sight" setting). Read in the 42.23 jar,
-- IsoZombie.updateVisionRadius and getVisionRadiusAdjusted:
--     tiles = 20 - the larger of (darkness x 5) and (rain x 2.5 + fog x 7)
--     Eagle sight x 1.75, Poor sight x 0.35, then kept between 10 and 20
--   darkness = 1 - the smaller of daylight and ambient light. Past that distance the
--   game gives a zombie no chance at all of spotting a player (spottedNew).
--   So: Eagle 20 tiles day and night. Normal 20 by day, 15 at full night, 13 in the
--   thickest fog. Poor 10 always.
--  * The setting is 1 Eagle, 2 Normal, 3 Poor, 4 Random (each zombie one of the
--    three), 5 Random between Normal and Poor (DoZombieStats). With 4 and 5 the game
--    rolls a sight for each zombie and keeps it in a field a mod can only read in
--    debug mode (LuaManager.validateReflectionAccess: "Not in debug"). So for those
--    two settings we give each zombie a steady sight of our own from its id number:
--    the same spread as the game's roll, and the same answer every time for the same
--    zombie, but not the game's own hidden roll for it. Nothing is stored.
--  * A zombie eating a body sees half as far (v0.1.37; the game halves it before
--    keeping it between 10 and 20, so only Eagle sight ends up different: 17.5 by
--    day). 1 engine call, and only for a zombie further off than that.
--  * Inactive zombies (v0.1.37): the world's "Day/Night Zombie Speed Effect" makes
--    all zombies inactive by day or by night (GameTime.isZombieInactivityPhase, the
--    same for every zombie; read once every 10 s). The game then gives a zombie a
--    quarter of its usual chance to spot. Ours: an inactive zombie's look works one
--    time in four, both to notice and to keep sensing. Within 3 tiles is not cut.
--  * Left out (Joe: wait until skills and the like are built): the game's spotting
--    is a chance per look, changed by sneaking, running and low cover. Ours is yes
--    or no once every 2 s. Also left out: hats over a zombie's eyes.
--  * Other floors: a zombie never sees a survivor on another floor (Joe: right for
--    sight; the sound module will cover it).
--
-- Zombie memory (v0.1.34, Joe: chasing in the game is senses and memory, not just
-- distance). Read in the 42.23 jar, IsoZombie.updateInternal and DoZombieStats: a
-- zombie counts the time since it last sensed its target, and drops the target when
-- that passes its memory. There is no distance rule. Memory by the Zombie Lore
-- "Memory" setting: Long 1250, Normal 800, Short 500, None 25, counted at 48 a
-- second at normal game speed (GameTime.getMultiplierFromTimeDelta), so about 26 s,
-- 17 s, 10 s and half a second. Settings 5 (Random) and 6 (Random between Normal and
-- None) roll per zombie into a hidden field, so, as with sight, each zombie gets a
-- steady memory of our own from its id number.
--  * "Senses them" on our side, once every 2 s: within its own sight and in front
--    of it (or within 3 tiles from any side) and a clear line. So a survivor past
--    a zombie's sight is forgotten in time, however clear the line.
--  * A hard stop on top (v0.1.35, Joe's call): a zombie more than 80 tiles from its
--    survivor in a straight line is let go at once, whatever its senses and memory
--    say. The game has no such rule; it is our safety net, so that no zombie can
--    stay locked on a survivor for good. Plain math on numbers already read.
--  * Memory runs on game time (v0.1.37; since v0.1.55 the mod's own clock, HN.now,
--    does it for every module): it runs out sooner on fast-forward, as in the game,
--    and a pause adds nothing, so zombies don't all forget the moment a long pause
--    ends.
--  * Not built yet (Joe): a survivor's skills, and crouching behind something low,
--    will cut how far they are seen. Chase.stealth is the one place for that.
--
-- v0.1.64, the game's chance roll (needs-progression-plan.md stage 4; Joe's call 5:
-- "the game's chance roll"). Spotting is no longer yes or no. Read in the 42.23 jar,
-- IsoZombie.spottedNew: each game tick a zombie in range has a chance to spot a
-- player, and the same sum now runs for survivors (Chase.spotTick):
--     c = 100 x the light on their square (0 dark .. 1 lit)
--     facing (unless right beside it, 0.45 tiles): the cosine between where the zombie
--       looks and where they are: under -0.4 never; -0.4 to -0.2 /8; to 0 /4; to 0.2
--       /2; to 0.4 x2; to 0.6 x8; to 0.8 x16; above x32
--     x 0.8 (the game's factor for a target's movement; its other values need exact
--       step lengths that practically never happen)
--     within 5 tiles (x 1.1) and not sneaking: x3
--     sneaking: x the Sneaking share (level 0 0.95 ... 10 0.4) x 1.2
--     Eagle sight x2.5, Poor x0.45; inactive x0.25; Inconspicuous x0.8,
--       Conspicuous x1.2; eating a body x0.5
--     then whole number, divided by 400, between 0 and 1 = the chance per tick
--   We look every 2 s, so a look stands for all the ticks in between: the chance
--   that at least one of them spots, 1 - (1 - chance) ^ (48 x seconds) (the game's
--   ticks run 48 a game second). One roll of the game's dice (ZombRand).
--   What this changes in play: by day a zombie facing a survivor spots them at once;
--   one with its back turned never does by sight, however close (before: within 3
--   tiles from any side), as with a player; in the dark, at the edge of its view or
--   when they sneak, it may take a while or not happen. Sneaking with a good Sneaking
--   level is how a survivor slips past. Hearing is separate (HN_Sound).
--   Left out: low cover (getObstacleMod), hats (worn items), a vehicle between, the
--   game's short bonus after a zombie is hit. Light: getLightLevel(0), the brightest
--   of the square's three colours (the game takes their average; there is no call
--   for that). Survivors' Sneaking level and traits are read from the record.
--   Call rate: the same checks as before (every 2 s per survivor, every 2 s per
--   chasing zombie); per zombie tried, 2 more calls for the light on the survivor's
--   square (once per check, shared by all zombies tried) and a few table reads.
--
-- v0.2.21, Joe: "zombies are walking, stopping, walking, stopping, when chasing npc".
-- The pointing itself stopped them. Read in the 42.23 jar and the zombie action groups:
--  * The noise call ends in pathToAux. With a clear line that switches the route finder
--    off (bPathfind = false) and "moving" on, to change to the straight-line walk. For
--    a zombie already in the route finder the change goes through PathFindState.exit,
--    which switches "moving" off again: it ends up standing idle. 2 s later it had not
--    moved, so it got the push, back into the route finder, and 2 s after that it was
--    pointed plainly and stopped again. Every chase began with the push (v0.1.46), so
--    nearly every chase on open ground did this.
--  * So now one that is walking in the route finder STAYS in it ("keep"): bPathfind is
--    put straight back on in the same breath, and "moving" is left on. The game walks
--    it along its old route until the new one is ready.
--  * One already walking to the very tile it would be sent to is not pointed at all.
--  * One found standing idle over 2 tiles off is always pushed, not only the first time.
--  * A zombie that has its survivor as the game's own target (after a blow, or in the
--    tests) is pointed too. The game only steers toward a player (spottedNew never
--    looks at a survivor), so it used to walk to where they had been and stand there.
--
-- v0.2.24, the last step. Joe's Down test: no bite at someone lying 0.9 tiles away. A
-- zombie was left alone once within Chase.REACH (1 tile), and sent only to the tile,
-- not the spot (the game's straight walk ends as soon as it is on that tile). Biting
-- reach is 0.8 (HN_Fight). So a zombie that senses its survivor and stands between
-- Chase.TOUCH and Chase.LAST tiles off is walked right up to them by the route finder,
-- which goes to an exact point. Looked at on the same 2 s turn as before: 4 engine
-- calls in place of the pointing's.
--
-- Call rate (step 1): everything rides on the watchdog's one pass a second and the
-- zombie list HN_Flee already scanned. No new loop.
--  * Notice: per survivor every 2 s (zombies are slow to notice), half the survivors
--    on each pass. Plain math over the zombie list, then for the nearest 3 not yet
--    chasing: 1 to 4 engine calls each. At most 20 line checks a pass for everyone.
--    With a random Sight setting only: 1 more call (the id) for a zombie between 10
--    tiles and the furthest sight, and only if it would be among the nearest 3.
--  * Light, weather and the Sight setting: read once every 10 s for everyone
--    (4 engine calls). They change slowly.
--  * Follow: per chasing zombie every 2 s (a survivor moves 2 to 12 tiles in that
--    time; the zombie corrects as it goes): about 11 engine calls, one of them a line
--    check (skipped when the survivor is past its senses or behind its back). 40 chasing at most, so about 20 zombies handled a second in the worst case.
--  * With no zombie near any survivor: the per-survivor math only. No allocation
--    after load.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Flee = require "HumanNature/HN_Flee"
local Sound = require "HumanNature/HN_Sound"

local Chase = {}
HN.Chase = Chase

Chase.SIGHT = 20            -- the game's zombie sight in tiles, clear day (IsoZombie)
Chase.SIGHT_MIN = 10        -- ... never under this
Chase.SIGHT_MAX = 20        -- ... never over this
Chase.EAGLE = 1.75          -- Eagle sight: this many times as far
Chase.POOR = 0.35           -- Poor sight: this share
Chase.DARK_CUT = 5          -- full darkness takes this many tiles
Chase.RAIN_CUT = 2.5        -- heaviest rain takes this many tiles ...
Chase.FOG_CUT = 7           -- ... and thickest fog this many (rain and fog add up)
Chase.WORLD_MS = 10000      -- light, weather and the Sight setting are read this often
Chase.NEAR = 3              -- (before v0.1.64: this close, noticed from any side; the game has no such rule)
Chase.MEMORY = { 1250, 800, 500, 25 } -- the game's zombie memory: Long, Normal, Short, None
Chase.MEMORY_PER_S = 48     -- ... counted this fast at normal game speed
Chase.LOSE_DIST = 80        -- hard stop: survivor this far off in a straight line = let go
Chase.PER_SURVIVOR = 8      -- zombies after one survivor, at most
Chase.MAX = 40              -- zombies chasing in all, at most
Chase.NOTICE_MS = 2000      -- each survivor is checked this often
Chase.POINT_MS = 2000       -- each chasing zombie is pointed again this often
Chase.PACE_MIN_MS = 1000    -- (v0.2.35) its pace is taken over a stretch at least this long ...
Chase.PACE_MAX_MS = 5000    -- ... and at most this (a longer one had a stop in it)
Chase.PACE_MOVING = 0.1     -- ... and only if it covered ground: tiles a second
Chase.PER_NOTICE = 3        -- zombies tried per survivor per check, nearest first
Chase.PER_PASS = 20         -- notice line checks per watchdog pass, everyone together
Chase.PUSH_MOVE = 0.3       -- moved less than this since the last pointing ...
Chase.PUSH_DIST = 2         -- ... and still this far off: push it into the route finder
Chase.REACH = 1             -- this close it has arrived: not pointed
Chase.TOUCH = 0.75          -- (v0.2.24) near enough to bite (HN_Fight: 0.8): left alone
Chase.LAST = 1.5            -- (v0.2.24) from here in, sent to where they are, not to their tile
Chase.EATING = 0.5          -- a zombie eating a body sees this share as far (the game's own number)
Chase.INACTIVE_CHANCE = 25  -- (before v0.1.64: an inactive zombie's look worked this often, in 100)
Chase.TICKS_PER_S = 48      -- the game's spotting ticks per game second (v0.1.64)
Chase.BESIDE = 0.5 / 1.1    -- this close, facing doesn't matter (the game's 0.5 after x1.1)
Chase.NEAR_X3 = 5 / 1.1     -- this close and not sneaking: x3 (the game's 5 after x1.1)
-- the game's Sneaking share by level (IsoGameCharacter.getSneakSpotMod), before its x1.2
Chase.SNEAK_SHARE = { [0] = 0.95, 0.9, 0.8, 0.75, 0.7, 0.65, 0.6, 0.55, 0.5, 0.45, 0.4 }
local SLACK = 100           -- ms; so "every 2 s" lands on every 2nd watchdog pass

Chase.TEST_DIST = 8         -- the test zombie starts this many tiles in front
Chase.TEST_POINT_MS = 2000  -- it is pointed at the survivor this often
Chase.TEST_MS = 12000       -- the test lasts this long
Chase.TEST_PUSH_MS = 4000   -- not moved by then: switch to the route-finder push
Chase.TEST_PUSH_MOVE = 0.5  -- ... "moved" means this many tiles nearer the survivor's spot (v0.1.99)
Chase.TEST_PASS = 1.5       -- it must walk this many tiles toward the spot to pass
Chase.test = nil            -- the running test, or nil

-- Point a zombie at a spot, as if it heard something there. 1 engine call.
-- push = also put it in the game's route finder (2 more calls), for a zombie that
-- stands idle on open ground after the plain call.
-- push = "keep" (v0.2.21): it is walking in the route finder now; leave it walking there.
function Chase.point(zombie, x, y, z, push)
    zombie:pathToSound(math.floor(x), math.floor(y), math.floor(z))
    if push == "keep" then
        zombie:setVariable("bPathfind", true)
        zombie:setMoving(true)
    elseif push then
        zombie:setVariable("bPathfind", true)
        zombie:setMoving(false)
    end
end

-- (v0.2.24) The last step: right up to (x, y), by the route finder. moving = it is
-- walking in the route finder already (then its legs keep going).
function Chase.close(zombie, x, y, z, moving)
    zombie:getPathFindBehavior2():pathToLocationF(x, y, z)
    zombie:setVariable("bPathfind", true)
    zombie:setMoving(moving == true)
end

-- (v0.2.24) The Down test (HN_Runtime): zombies after this record id are steered though
-- the survivor is held still for a test, and know where they are.
Chase.steerId = nil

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

-- Is this body the survivor of a running test (the chase test here, or the noise
-- test in HN_Sound)? The watchdog holds them still, and no zombie notices or follows
-- them meanwhile.
function Chase.holds(body)
    -- (a chase test whose step failed and was switched off would never end: end it
    -- here, or its survivor stays frozen for the session. v0.1.51)
    if Chase.test ~= nil and HN.disabled["chase.test"] then Chase.test = nil end
    return (Chase.test ~= nil and Chase.test.body == body) or Sound.holds(body)
        or (Chase.holdHook ~= nil and Chase.holdHook(body) == true)
end
-- (v0.2.0) fn(body) -> true: another test holds this body still (the Hit test, HN_Runtime)
Chase.holdHook = nil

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
        local how = sign .. math.floor(tenths / 10) .. "." .. HN.mod(tenths, 10)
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
    -- (v0.1.99, Joe's run: the zombie shuffled half a tile sideways, so "moved" was
    -- true, the push never came, and it stood idle for 12 s) "not moved" now means
    -- "no nearer": what the test is about
    if not t.push and now - t.startAt >= Chase.TEST_PUSH_MS and t.startD - d < Chase.TEST_PUSH_MOVE then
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
local cAt, cSeen = {}, {}           -- next pointing time; last time it sensed its survivor
local cKind, cMem = {}, {}          -- its sight (1 Eagle, 2 Normal, 3 Poor); its memory in ms
local cLX, cLY, cLZ = {}, {}, {}    -- the spot where it last sensed its survivor
local cX, cY = {}, {}               -- where the zombie stood at the last pointing
local cLook = {}                    -- when it last looked for its survivor (v0.1.64)
local cT, cPace = {}, {}            -- (v0.2.35) when it stood at cX, cY; the best pace seen of it, tiles a second
local slotOf = {}                   -- zombie -> its slot (so "already chasing?" is one lookup)
local total = 0
local budget = 0                    -- notice line checks left this pass
local turn = 0                      -- hands out odd and even starts (staggering)
local lastUpdate = nil              -- time of the last Chase.update (to spot a pause)
local clock = 0                     -- game-time ms: real time x game speed, pauses left out
local nI, nD = {}, {}               -- reused: the nearest few zombies for one notice

function Chase.total() return total end
function Chase.isChasing(zombie) return slotOf[zombie] ~= nil end
-- The record id of the survivor this zombie is following, or nil (v0.1.62, for HN_Learn).
-- (v0.2.35) The best pace seen of this zombie while it has been after someone, in tiles
-- a second (nil: not chasing, or not yet watched for two pointings). A table read.
function Chase.pace(zombie)
    local s = slotOf[zombie]
    if s == nil then return nil end
    return cPace[s]
end

function Chase.chasing(zombie)
    local s = slotOf[zombie]
    if s == nil then return nil end
    return cId[s]
end

-- How many zombies are after this survivor. Plain Lua over the 40 slots.
function Chase.count(id)
    local n = 0
    for s = 1, Chase.MAX do
        if cZ[s] ~= nil and cId[s] == id then n = n + 1 end
    end
    return n
end

-- Zombie sight right now, in tiles, for each kind: 1 Eagle, 2 Normal, 3 Poor.
local sightR = { Chase.SIGHT, Chase.SIGHT, Chase.SIGHT_MIN }
local sightEat = { Chase.SIGHT_MIN, Chase.SIGHT_MIN, Chase.SIGHT_MIN } -- ... while eating a body
Chase.inactive = false      -- zombies are in their inactive time of day (the game's own answer)
local sightFar, sightSure = Chase.SIGHT, Chase.SIGHT -- furthest and shortest sight any zombie may have
local sightRandom = false   -- the world gives each zombie a sight of its own
local worldAt = nil         -- next read (ms)
Chase.sightSetting = 2      -- the world's Zombie Lore "Sight": 1 to 5
Chase.memorySetting = 2     -- the world's Zombie Lore "Memory": 1 to 6

local function clampSight(v)
    if v < Chase.SIGHT_MIN then return Chase.SIGHT_MIN end
    if v > Chase.SIGHT_MAX then return Chase.SIGHT_MAX end
    return v
end

-- Reads the Sight setting, light and weather and works out the three sights.
-- Once every WORLD_MS for everyone: 6 engine calls. The game's own sums (see header).
function Chase.world(now)
    if worldAt ~= nil and now < worldAt then return end
    worldAt = now + Chase.WORLD_MS
    local setting = 2
    local lore = SandboxVars.ZombieLore
    if lore ~= nil and type(lore.Sight) == "number" then setting = lore.Sight end
    Chase.sightSetting = setting
    Chase.memorySetting = 2
    if lore ~= nil and type(lore.Memory) == "number" then Chase.memorySetting = lore.Memory end
    local cm = getClimateManager()
    local light, ambient = cm:getDayLightStrength(), cm:getAmbient()
    if ambient < light then light = ambient end
    local cut = (1 - light) * Chase.DARK_CUT
    local wet = cm:getRainIntensity() * Chase.RAIN_CUT + cm:getFogIntensity() * Chase.FOG_CUT
    if wet > cut then cut = wet end
    local base = Chase.SIGHT - cut
    sightR[1] = clampSight(base * Chase.EAGLE)
    sightR[2] = clampSight(base)
    sightR[3] = clampSight(base * Chase.POOR)
    sightEat[1] = clampSight(base * Chase.EAGLE * Chase.EATING)
    sightEat[2] = clampSight(base * Chase.EATING)
    sightEat[3] = clampSight(base * Chase.POOR * Chase.EATING)
    Chase.inactive = getGameTime():isZombieInactivityPhase() == true
    sightRandom = setting == 4 or setting == 5
    if setting == 1 then sightFar, sightSure = sightR[1], sightR[1]
    elseif setting == 3 then sightFar, sightSure = sightR[3], sightR[3]
    elseif setting == 4 then sightFar, sightSure = sightR[1], sightR[3]
    elseif setting == 5 then sightFar, sightSure = sightR[2], sightR[3]
    else sightFar, sightSure = sightR[2], sightR[2] end
end

-- How far a zombie of this kind sees right now (1 Eagle, 2 Normal, 3 Poor).
-- eating = while it is eating a body.
function Chase.sightRange(kind, eating)
    if eating then return sightEat[kind] end
    return sightR[kind]
end

-- The game's chance per tick that a zombie spots someone (see the header, v0.1.64).
-- Plain math. dot: cosine between the zombie's look and the way to them; dist in
-- tiles; light 0..1; kind 1 Eagle 2 Normal 3 Poor; sneakLevel nil when not sneaking.
function Chase.spotTick(dot, dist, light, kind, sneakLevel, running, traitMod, inactive, eating)
    local c = 100 * light
    if dist > Chase.BESIDE then
        if dot < -0.4 then return 0
        elseif dot < -0.2 then c = c / 8
        elseif dot < 0 then c = c / 4
        elseif dot < 0.2 then c = c / 2
        elseif dot <= 0.4 then c = c * 2
        elseif dot <= 0.6 then c = c * 8
        elseif dot <= 0.8 then c = c * 16
        else c = c * 32 end
    end
    c = c * 0.8
    if dist < Chase.NEAR_X3 and (running or sneakLevel == nil) then c = c * 3 end
    if sneakLevel ~= nil then
        local lv = math.floor(sneakLevel)
        if lv < 0 then lv = 0 elseif lv > 10 then lv = 10 end
        c = c * Chase.SNEAK_SHARE[lv] * 1.2
    end
    if kind == 1 then c = c * 2.5 elseif kind == 3 then c = c * 0.45 end
    if inactive then c = c * 0.25 end
    c = c * (traitMod or 1)
    if eating then c = c * 0.5 end
    c = math.floor(c) / 400
    if c < 0 then return 0 end
    if c > 1 then return 1 end
    return c
end

-- One look standing for the ticks of 'seconds' game seconds: does any of them spot?
-- One roll of the game's dice.
function Chase.roll(p, seconds)
    if p <= 0 then return false end
    if p >= 1 then return true end
    local P = 1 - (1 - p) ^ (Chase.TICKS_PER_S * seconds)
    return ZombRand(10000) < P * 10000
end

-- What the zombies' sum needs to know about a survivor, read once per check:
-- the light on their square (2 calls), sneaking and its level, running, and the
-- trait share. Into a reused table.
local facts = { light = 1, sneak = nil, running = false, traitMod = 1 }
local function survivorFacts(body, rec, st)
    facts.light = HN.tryOnce("chase.light", function()
        local sq = body:getCurrentSquare()
        if sq == nil then return 1 end
        return sq:getLightLevel(0)
    end) or 1
    if facts.light > 1 then facts.light = 1 end
    facts.running = st ~= nil and (st.fleePace or 0) >= 1
    facts.sneak = nil
    if st ~= nil and st.quiet and not facts.running then
        facts.sneak = 0
        if HN.Skills ~= nil and rec ~= nil then facts.sneak = HN.Skills.level(rec, "Sneak") end
    end
    facts.traitMod = 1
    local T = HN.Traits
    if T ~= nil and rec ~= nil then
        if T.has(rec, "base:inconspicuous") then facts.traitMod = 0.8 end
        if T.has(rec, "base:conspicuous") then facts.traitMod = 1.2 end
    end
    return facts
end

-- Does this zombie spot this survivor in this look? 2 calls (which way it faces),
-- then the sum and one roll. (zx, zy): the zombie; (bx, by): the survivor.
local function spots(zombie, zx, zy, bx, by, kind, eating, f, seconds)
    local dx, dy = bx - zx, by - zy
    local dist = math.sqrt(dx * dx + dy * dy)
    local dot = 1
    if dist > Chase.BESIDE then
        local fx = zombie:getDotWithForwardDirection(zx + 1, zy)
        local fy = zombie:getDotWithForwardDirection(zx, zy + 1)
        dot = (dx * fx + dy * fy) / dist
    end
    local p = Chase.spotTick(dot, dist, f.light, kind, f.sneak, f.running, f.traitMod, Chase.inactive, eating)
    return Chase.roll(p, seconds)
end

-- Which kind of sight this zombie has. A fixed setting: no engine call. A random
-- setting: 1 call, and a steady answer from the zombie's id number (see header).
function Chase.sightOf(zombie)
    local s = Chase.sightSetting
    if s == 4 then return HN.mod(zombie:getID(), 3) + 1 end
    if s == 5 then return HN.mod(zombie:getID(), 2) + 2 end
    if s == 1 or s == 3 then return s end
    return 2
end

-- Which memory this zombie has: 1 Long, 2 Normal, 3 Short, 4 None. As with sight: a
-- fixed setting needs no call; a random one takes 1 call and gives a steady answer.
-- (The id is divided by 3 first so memory doesn't simply follow sight.)
function Chase.memoryOf(zombie)
    local s = Chase.memorySetting
    if s == 5 then return HN.mod(math.floor(zombie:getID() / 3), 4) + 1 end
    if s == 6 then return HN.mod(math.floor(zombie:getID() / 3), 3) + 2 end
    if s == 1 or s == 3 or s == 4 then return s end
    return 2
end

-- That memory in milliseconds of game time at normal speed.
function Chase.memoryMs(kind)
    return Chase.MEMORY[kind] * 1000 / Chase.MEMORY_PER_S
end

-- What share of a zombie's sight works on this survivor. Always all of it for now.
-- This is the one place a survivor's skills, and crouching behind something low,
-- will plug in once they are built (Joe's call).
function Chase.stealth(body, rec, st)
    return 1
end

local function drop(s, why)
    HN.log("a zombie loses " .. cName[s] .. " (" .. why .. ")")
    slotOf[cZ[s]] = nil
    cZ[s], cId[s], cName[s] = nil, nil, nil
    total = total - 1
end

-- x, y, z: where the survivor stands. Up to 2 engine calls (the id), only with
-- random Sight or Memory settings.
local function add(zombie, rec, now, d2, x, y, z, kind)
    for s = 1, Chase.MAX do
        if cZ[s] == nil then
            cZ[s], cId[s], cName[s] = zombie, rec.id, Store.fullName(rec)
            cAt[s], cSeen[s], cX[s], cY[s] = now, clock, nil, nil -- pointed on the next pass
            cT[s], cPace[s] = nil, nil
            cLook[s] = now
            cKind[s], cMem[s] = kind or Chase.sightOf(zombie), Chase.memoryMs(Chase.memoryOf(zombie))
            cLX[s], cLY[s], cLZ[s] = x, y, z
            slotOf[zombie] = s
            total = total + 1
            HN.log("a zombie notices " .. cName[s] .. ", " .. HN.round(math.sqrt(d2)) .. " tiles away")
            return true
        end
    end
    return false
end

-- (v0.2.12) For the one-press tests: put this zombie after this survivor now, as if it
-- had just noticed them (x, y, z = where the survivor stands). True when it is seated.
function Chase.seat(zombie, rec, now, x, y, z)
    if slotOf[zombie] ~= nil then return true end
    return add(zombie, rec, now, HN.dist2(zombie:getX(), zombie:getY(), x, y), x, y, z)
end

-- (T6, HN_Lure) A zombie that was after one of ours comes after this one now: louder, and nearer. Not
-- one that is after a player: the game runs that chase. True when it does.
function Chase.turn(zombie, rec, now, x, y, z)
    local t = zombie:getTarget()
    if t ~= nil and instanceof(t, "IsoPlayer") then return false end
    if t ~= nil then zombie:setTarget(nil) end
    local s = slotOf[zombie]
    if s ~= nil then
        cId[s], cName[s], cSeen[s], cAt[s], cLook[s] = rec.id, Store.fullName(rec), clock, now, now
        cLX[s], cLY[s], cLZ[s], cX[s], cY[s] = x, y, z, nil, nil
        return true
    end
    return add(zombie, rec, now, HN.dist2(zombie:getX(), zombie:getY(), x, y), x, y, z)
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
        if HN.mod(turn, 2) == 1 then st.cNoticeAt = now + 1000 - SLACK end
    end
    if now < st.cNoticeAt then return end
    st.cNoticeAt = now + Chase.NOTICE_MS - SLACK
    -- the game seconds this look stands for (v0.1.64): since the last one, 0.5 to 4
    local secs = Chase.NOTICE_MS / 1000
    if st.cLookedAt ~= nil then secs = (now - st.cLookedAt) / 1000 end
    st.cLookedAt = now
    if secs < 0.5 then secs = 0.5 elseif secs > 4 then secs = 4 end
    if total >= Chase.MAX then return end
    local room = Chase.PER_SURVIVOR - Chase.count(rec.id)
    if room <= 0 then return end
    local zn, zx, zy, zz, zo = Flee.zombies()
    if zn == 0 then return end

    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    Chase.world(now)
    local share = Chase.stealth(body, rec, st)
    -- far: no zombie notices past this. sure: every zombie's sight reaches this far.
    local far, sure = sightFar * share, sightSure * share
    local r2, sure2 = far * far, sure * sure
    local testZombie = nil
    if Chase.test ~= nil then testZombie = Chase.test.zombie end
    -- Every other check looks past the zombies tried last time (v0.1.36). Without
    -- this, three near zombies that can never notice (backs turned, behind a wall,
    -- after a player) would be tried for ever and one further off never would.
    local sweep = st.cSweep == true
    st.cSweep = not sweep
    local floor2 = 0
    if sweep and st.cFloor2 ~= nil then floor2 = st.cFloor2 end
    local n, want = 0, Chase.PER_NOTICE
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and d2 > floor2 and (n < want or d2 < nD[n]) and slotOf[zo[i]] == nil and zo[i] ~= testZombie then
                local inSight = true
                if sightRandom and d2 > sure2 then
                    -- each zombie has a sight of its own: is this one's long enough?
                    local own = sightR[Chase.sightOf(zo[i])] * share
                    inSight = d2 <= own * own
                end
                if inSight then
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
    end

    local eat2 = sightEat[3] * share
    eat2 = eat2 * eat2
    local f = nil
    for c = 1, n do
        if room <= 0 or total >= Chase.MAX then return end
        if budget <= 0 then
            st.cNoticeAt = now -- no line checks left this pass: first in line next pass
            st.cSweep = sweep  -- ... with the same zombies
            return
        end
        local i = nI[c]
        local zombie = zo[i]
        -- never pull a zombie off a player: the game is running that chase
        if zombie:getTarget() == nil then
            -- A zombie eating a body sees half as far, and spots half as often (v0.1.64).
            local kind = Chase.sightOf(zombie)
            local eating = zombie:getEatBodyTarget() ~= nil
            local ok = true
            if eating and nD[c] > eat2 then
                local own = sightEat[kind] * share
                ok = nD[c] <= own * own
            end
            if ok then
                -- the game's chance roll (v0.1.64): facing, light, sneaking, traits
                if f == nil then f = survivorFacts(body, rec, st) end
                ok = spots(zombie, zx[i], zy[i], x, y, kind, eating, f, secs)
            end
            if ok then
                budget = budget - 1
                if body:CanSee(zombie) == true and add(zombie, rec, now, nD[c], x, y, z, kind) then room = room - 1 end
            end
        end
    end
    -- where the next look past these starts: beyond the furthest one tried, or from
    -- the nearest again once there was nothing more out there
    if n == want then
        if sweep or st.cFloor2 == nil then st.cFloor2 = nD[n] end
    elseif sweep then
        st.cFloor2 = nil
    end
end

-- Once per watchdog pass. Gives the pass its line-check budget, then looks after
-- each chasing zombie whose 2 s are up: drop it, or point it at the spot where it
-- last sensed its survivor. bodies = record id -> body; states = record id -> walk
-- state (handed to Chase.stealth). With nobody chasing: one compare.
function Chase.update(now, bodies, states)
    budget = Chase.PER_PASS
    local idle = 0
    if lastUpdate ~= nil then idle = now - lastUpdate end
    lastUpdate = now
    if total == 0 then return end
    -- The memory clock: the time since the last pass. "now" is already game time
    -- (HN.now, v0.1.55): faster on fast-forward, standing still in a pause.
    if idle > 0 then clock = clock + idle end
    Chase.world(now)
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
            elseif body == nil or body:getCurrentSquare() == nil or (Chase.holds(body) and Chase.steerId ~= cId[s]) then
                drop(s, "they are gone")
            elseif zombie:getTarget() ~= nil and zombie:getTarget() ~= body then
                drop(s, "it went for a player")
            else
                local zx, zy = zombie:getX(), zombie:getY()
                local bx, by = body:getX(), body:getY()
                -- (v0.2.0) the game itself has it after its survivor: a zombie that is hit
                -- turns on whoever hit it (IsoZombie.hitConsequences). It knows where they
                -- are and its memory is kept fresh, but the game does not steer it to them
                -- (v0.2.21, see the header): it is pointed like the others.
                local fixed = zombie:getTarget() == body or Chase.steerId == cId[s]
                local sensed = fixed
                if fixed then
                    cSeen[s], cLook[s] = clock, now
                    cLX[s], cLY[s], cLZ[s] = bx, by, body:getZ()
                end
                -- does it still sense them? Within its own sight, then the line check.
                -- Past that: no call spent.
                local st = nil
                if states ~= nil then st = states[cId[s]] end
                local kind = cKind[s]
                local share = Chase.stealth(body, Store.get(cId[s]), st)
                local sense = sightR[kind] * share
                local gap2 = HN.dist2(zx, zy, bx, by)
                if not fixed and gap2 <= sense * sense then
                    -- the same rule as for noticing (v0.1.64: the game's chance roll)
                    local eating = zombie:getEatBodyTarget() ~= nil
                    local eat = sightEat[kind] * share
                    local ok = not (eating and gap2 > eat * eat)
                    if ok then
                        local secs = Chase.POINT_MS / 1000
                        if cLook[s] ~= nil then secs = (now - cLook[s]) / 1000 end
                        if secs < 0.5 then secs = 0.5 elseif secs > 4 then secs = 4 end
                        ok = spots(zombie, zx, zy, bx, by, kind, eating, survivorFacts(body, Store.get(cId[s]), st), secs)
                    end
                    cLook[s] = now
                    if ok and body:CanSee(zombie) == true then
                        sensed = true
                        cSeen[s] = clock
                        cLX[s], cLY[s], cLZ[s] = bx, by, body:getZ()
                    end
                end
                if gap2 > Chase.LOSE_DIST * Chase.LOSE_DIST then
                    drop(s, "too far") -- the safety net: never locked on for good
                elseif clock - cSeen[s] >= cMem[s] then
                    drop(s, "it forgot them")
                else
                    -- head for where it last sensed them (while it senses them: where they are)
                    local tx, ty = cLX[s], cLY[s]
                    local d2 = HN.dist2(zx, zy, tx, ty)
                    local state = nil
                    if sensed and gap2 > Chase.TOUCH * Chase.TOUCH and gap2 <= Chase.LAST * Chase.LAST then
                        -- (v0.2.24) it sees them, almost in reach: the last step
                        state = zombie:getCurrentStateName()
                        cX[s] = nil
                        if state == "ZombieIdleState" or state == "WalkTowardState" or state == "PathFindState" then
                            Chase.close(zombie, bx, by, body:getZ(), state == "PathFindState")
                        end
                    elseif d2 > reach2 then
                        -- a zombie climbing, thumping a door, eating or on the ground is left alone
                        state = zombie:getCurrentStateName()
                        if state == "ZombieIdleState" or state == "WalkTowardState" or state == "PathFindState" then
                            -- the push only for one that stood still since the last pointing
                            -- (its own steps are measured, not the gap: the survivor moves too)
                            local push = cX[s] ~= nil and d2 > pushD2 and HN.dist2(zx, zy, cX[s], cY[s]) < pushM2
                            local walking = state ~= "ZombieIdleState" and not push
                            -- Standing idle: push it at once (v0.1.46 for its first
                            -- pointing, v0.2.21 for all). Plain pointing often leaves an
                            -- idle zombie standing, and the push used to come only 2 s
                            -- later (Joe's test: "the zombie reacted slowly").
                            if state == "ZombieIdleState" and d2 > pushD2 then push = true end
                            -- (v0.2.35) its pace: it was walking at the last pointing and is walking
                            -- now, so the ground between is its own. The best one seen is kept
                            -- (a turn or a stumble only makes one look slower than it is).
                            if cX[s] ~= nil and cT[s] ~= nil then
                                local ms = now - cT[s]
                                if ms >= Chase.PACE_MIN_MS and ms <= Chase.PACE_MAX_MS then
                                    local v = math.sqrt(HN.dist2(zx, zy, cX[s], cY[s])) * 1000 / ms
                                    -- (one that stood where it was, blocked, shows nobody how fast it is)
                                    if v >= Chase.PACE_MOVING and (cPace[s] == nil or v > cPace[s]) then cPace[s] = v end
                                end
                            end
                            cX[s], cY[s], cT[s] = zx, zy, now
                            -- (v0.2.21) walking to that very tile already: leave it be.
                            -- In the route finder: keep it there, or it stops (header).
                            if not (walking and zombie:getPathTargetX() == math.floor(tx) and zombie:getPathTargetY() == math.floor(ty)
                                    and zombie:getPathTargetZ() == math.floor(cLZ[s])) then
                                if walking and state == "PathFindState" then push = "keep" end
                                Chase.point(zombie, tx, ty, cLZ[s], push)
                            end
                        else
                            cX[s] = nil
                        end
                    else
                        cX[s] = nil -- arrived and waiting: standing still here is no reason for a push later
                    end
                end
            end
        end
    end
end

-- (v0.2.124) A zombie leaping a fence or a window at a survivor. A zombie that is hit takes
-- whoever hit it for its target (IsoZombie.hitConsequences), and one that climbs with a target
-- close by may leap at them (ClimbOverFenceState, ClimbThroughWindowState: outcome "lunge").
-- Where the leap lands the game asks the one leapt at how drunk they are
-- (attackFromWindowsLunge -> getMoodles), which a zombie body has no answer to: a
-- NullPointerException outside any Lua, and the player is thrown out to the main menu. So a
-- zombie that starts to climb lets go of a target that is itself a zombie body: the leap is still
-- seen, and meets nothing. It stays after its survivor by its seat here, as before it was hit.
-- Call rate: the game says so each time anybody's state changes (a few a second for each zombie
-- at most): one table read and out, unless it is one of these two states. It can't be a slower
-- look-round: climb and leap are over in a second.
local CLIMB = nil -- the game's two state objects, asked for once
Chase.LETGO = true
Chase.climbs = 0 -- zombies seen to start a climb (the Leap test asks)
local function letGo(z)
    if not Chase.LETGO then return end
    local t = z:getTarget()
    if t ~= nil and instanceof(t, "IsoZombie") then z:setTarget(nil) end
end
function Chase.onState(who, state)
    if CLIMB == nil then CLIMB = { [ClimbOverFenceState.instance()] = true, [ClimbThroughWindowState.instance()] = true } end
    if state == nil or not CLIMB[state] or not instanceof(who, "IsoZombie") then return end
    Chase.climbs = Chase.climbs + 1
    letGo(who)
end
-- Hit by a survivor in the middle of a climb: the same, or it would have them again before it lands.
-- Once per blow or shot that lands: one read.
function Chase.afterHit(z)
    if instanceof(z, "IsoZombie") and CLIMB ~= nil and CLIMB[z:getCurrentState()] then letGo(z) end
end

-- A new game: no test and no chase carries over.
function Chase.reset()
    Chase.test = nil
    Chase.steerId = nil
    for s = 1, Chase.MAX do cZ[s], cId[s], cName[s] = nil, nil, nil end
    slotOf = {}
    total = 0
    worldAt = nil -- read the Sight setting and the sky again
    lastUpdate = nil
    clock = 0
end

return Chase
