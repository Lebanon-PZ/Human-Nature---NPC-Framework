-- Human Nature: noise. What survivors do that zombies can hear (sound-plan.md).
--
-- Two different things are called "sound". This file is about NOISE: the invisible
-- "something loud happened here" that zombies walk to. The sound effects a player
-- hears (footsteps, voices) are elsewhere (footsteps: HN_Body.lua and the animation
-- rule files).
--
-- v0.1.39, stage 2: zombies come to survivor noise.
--  * A moving survivor makes footstep noise by their pace, with the numbers a player
--    has (IsoGameCharacter.DoFootstepSound in the 42.23 jar): walk 7 tiles, run 11,
--    sprint 14, half that indoors. Standing still makes none.
--  * All noise goes through Sound.make, which calls the game's own noise call,
--    addSound(source, x, y, z, radius, volume) (LuaManager.GlobalObject.addSound ->
--    WorldSoundManager.addSound). The game's zombies then do the rest by themselves
--    (IsoZombie.RespondToSound): reach = radius x the zombie's hearing (the world's
--    Hearing setting: Pinpoint x 3, Normal x 1, Poor x 0.45), walls and floors
--    muffle, and it walks to where the noise was. A zombie with a target (it is
--    after a player) does not listen. We keep no list and write nothing on a zombie.
--  * The source is always nil. WorldSound.init marks a noise "made by a zombie" when
--    its source is an IsoZombie, and zombies ignore those (getSoundAttract returns
--    0). A survivor's body IS a zombie, so passing the body would make every
--    survivor silent to every zombie.
--  * This replaces the stand-in from the sight module ("a running survivor is
--    noticed at 15 tiles from any side", Chase.LOUD), which is gone. A zombie that
--    hears a survivor walks to the noise; once it has a clear look at them, the
--    sight rules in HN_Chase take over and it follows.
--  * A group shares its noise. Sight lets at most 40 zombies follow survivors, but
--    noise has no cap: every zombie in reach starts walking and finding a route.
--    Eight survivors side by side, each sending their own noise, would make the
--    game re-route a whole crowd eight times over. So before sending footstep noise
--    a survivor looks at the footstep noises sent in the last 2 s: if one was within
--    5 tiles, on their floor, and carried at least as far, they send nothing. One
--    that carries further (they sprint, the others walk) is sent. One-off noises (a
--    shout) are always sent. A survivor's own last noise never counts: it is about
--    2 s old when their next is due, and would silence every other one of theirs.
--  * Footstep noise is skipped when no zombie is within its reach (radius x 3 in a
--    world where a zombie may have Pinpoint hearing). Plain math on the zombie list
--    HN_Flee already scanned.
--
-- The noise test (debug command only, never by itself): in a normal game you can't
-- tell hearing from sight, because the survivor sees the zombie and flees, and the
-- zombie follows either way. So the test holds the nearest survivor still (no
-- fleeing, and zombies are not allowed to notice them by sight), makes one shout at
-- them, and after 12 s says how many of the zombies in reach walked toward it. A
-- zombie that came can only have heard it. Zombies after a player, or following
-- another survivor, are left out of the count.
--
-- Call rate:
--  * Sound.steps: once per watchdog pass (~1/s) per survivor with a body; the
--    survivor's own timer lets the real work run every 2 s (a zombie is looked after
--    every 2 s by HN_Chase; faster buys nothing). Then cheapest first: 3 engine
--    calls (where am I), plain math (did I move), plain math over the zombie list
--    (is any in reach, stops at the first), 1 call (am I indoors), plain math over
--    8 slots (did my group just make this noise), and last the noise call. So at
--    most 5 engine calls per moving survivor per 2 s, and 3 for one standing still.
--  * Sound.make for one-off noises: only when the thing happens.
--  * Noise test: nothing unless one is running. While it runs: one compare per
--    pass, and at the end about 3 engine calls per counted zombie (40 at most).
--  * No allocation after load.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Flee = require "HumanNature/HN_Flee"

local Sound = {}
HN.Sound = Sound

-- How far each kind of noise carries, in tiles, outdoors. Volume is the same number
-- (the game does the same for a player's footsteps and shout).
Sound.RADIUS = { walk = 7, run = 11, sprint = 14, shout = 30 }
Sound.INDOORS = 0.5         -- footsteps carry this share indoors (the game's own number)
Sound.STEP_MS = 2000        -- a moving survivor's footstep noise, at most this often
Sound.MOVED = 0.5           -- moved less than this many tiles since the last check = standing
Sound.GROUP = 5             -- a footstep noise this near, on this floor ...
Sound.GROUP_MS = 2000       -- ... this recent, carrying at least as far: already made
Sound.SLOTS = 8             -- recent footstep noises kept (reused)
Sound.PINPOINT = 3          -- the game: Pinpoint hearing reaches this many times as far
Sound.POOR = 0.45           -- ... and Poor hearing this share
Sound.FLOOR = 3             -- the game counts one floor up or down as this many tiles
local SLACK = 100           -- ms; so "every 2 s" lands on every 2nd watchdog pass

Sound.TEST_MS = 12000       -- the noise test lasts this long
Sound.TEST_CAME = 1         -- a zombie this many tiles nearer the noise by then "came"
Sound.TEST_MAX = 40         -- zombies counted, at most
Sound.test = nil            -- the running test, or nil
Sound.sent = 0              -- noises sent this session (for the tests and the test window)

-- Recent footstep noises: place, floor, how far it carried, when, whose. Reused slots.
local gX, gY, gZ, gR, gT, gId = {}, {}, {}, {}, {}, {}
-- The noise test's zombies and how far each stood from the noise. Reused.
local tZ, tD = {}, {}

-- How far the keenest zombie in this world hears, as a share of a noise's radius.
-- From the Zombie Lore "Hearing" setting: 1 Pinpoint, 2 Normal, 3 Poor, 4 Random
-- (any of the three), 5 Random between Normal and Poor. A table lookup, no engine call.
function Sound.hearing()
    local lore = SandboxVars.ZombieLore
    local s = 2
    if lore ~= nil and type(lore.Hearing) == "number" then s = lore.Hearing end
    if s == 1 or s == 4 then return Sound.PINPOINT end
    if s == 3 then return Sound.POOR end
    return 1
end

-- Is any zombie from the last scan within r tiles of this spot? A floor counts as
-- FLOOR tiles, as in the game. Plain math; stops at the first one found.
function Sound.zombieWithin(x, y, z, r)
    local zn, zx, zy, zz = Flee.zombies()
    local r2 = r * r
    for i = 1, zn do
        local dx, dy, dz = x - zx[i], y - zy[i], (z - zz[i]) * Sound.FLOOR
        if dx * dx + dy * dy + dz * dz <= r2 then return true end
    end
    return false
end

-- Did someone else standing close just make a footstep noise at least this loud?
local function groupMade(now, x, y, z, radius, id)
    local g2 = Sound.GROUP * Sound.GROUP
    for s = 1, Sound.SLOTS do
        local t = gT[s]
        if t ~= nil and gId[s] ~= id and now - t <= Sound.GROUP_MS and now >= t and gZ[s] == z and gR[s] >= radius then
            local dx, dy = x - gX[s], y - gY[s]
            if dx * dx + dy * dy <= g2 then return true end
        end
    end
    return false
end

-- Write a footstep noise in the list: this survivor's own slot if they have one,
-- else a free or stale slot, else the oldest.
local function groupNote(now, x, y, z, radius, id)
    local at, oldest = nil, nil
    for s = 1, Sound.SLOTS do
        if gT[s] ~= nil and gId[s] == id then at = s break end
    end
    for s = 1, Sound.SLOTS do
        if at ~= nil then break end
        local t = gT[s]
        if t == nil or now - t > Sound.GROUP_MS or now < t then at = s break end
        if oldest == nil or t < gT[oldest] then oldest = s end
    end
    at = at or oldest
    gX[at], gY[at], gZ[at], gR[at], gT[at], gId[at] = x, y, z, radius, now, id
end

-- Make a noise of this kind where the survivor stands. The one place survivor noise
-- is made. shared = footstep noise: skipped when no zombie is in reach, or when
-- someone close just made it (see the header). Returns the radius sent, or nil.
-- At most 2 engine calls: indoors or not, and the noise itself.
function Sound.make(body, rec, st, kind, now, x, y, z, shared)
    local radius = Sound.RADIUS[kind]
    if radius == nil then return nil end
    if shared then
        if not Sound.zombieWithin(x, y, z, radius * Sound.hearing()) then return nil end
        if body:isOutside() ~= true then radius = math.floor(radius * Sound.INDOORS) end
        if radius <= 0 then return nil end
        if groupMade(now, x, y, z, radius, rec.id) then return nil end
        groupNote(now, x, y, z, radius, rec.id)
    end
    addSound(nil, math.floor(x), math.floor(y), math.floor(z), radius, radius)
    Sound.sent = Sound.sent + 1
    -- one console line per survivor per change of noise, not one every 2 s
    if st == nil or st.nKind ~= kind or st.nRadius ~= radius or not shared then
        if st ~= nil and shared then st.nKind, st.nRadius = kind, radius end
        HN.log(Store.fullName(rec) .. " makes noise (" .. kind .. ", " .. radius .. " tiles)")
    end
    return radius
end

-- Footstep noise. Once per watchdog pass for each survivor with a body; the real
-- work runs every STEP_MS (see "Call rate" in the header).
function Sound.steps(body, rec, st, now)
    if st.nAt ~= nil and now < st.nAt then return end
    st.nAt = now + Sound.STEP_MS - SLACK
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local px, py = st.nX, st.nY
    st.nX, st.nY = x, y
    if px == nil then return end -- first check: nothing to compare with yet
    local dx, dy = x - px, y - py
    if dx * dx + dy * dy < Sound.MOVED * Sound.MOVED then
        st.nKind = nil -- standing still: quiet (and the next noise is logged again)
        return
    end
    local pace = st.fleePace or 0
    local kind = "walk"
    if pace >= 2 then kind = "sprint" elseif pace == 1 then kind = "run" end
    if Sound.make(body, rec, st, kind, now, x, y, z, true) == nil then st.nKind = nil end
end

-- A new body has made no noise yet.
function Sound.reset(st)
    st.nAt, st.nX, st.nY, st.nKind, st.nRadius = nil, nil, nil, nil, nil
end

-- A new game: no test and no recent noise carries over.
function Sound.resetAll()
    Sound.test = nil
    Sound.sent = 0
    for s = 1, Sound.SLOTS do gT[s] = nil end
    for i = 1, Sound.TEST_MAX do tZ[i] = nil end
end

---------------------------------------------------------------------------
-- The noise test (debug command only).
---------------------------------------------------------------------------

-- Is this body the survivor of the running noise test? The watchdog holds them
-- still, and HN_Chase lets no zombie notice or follow them meanwhile.
function Sound.holds(body)
    return Sound.test ~= nil and Sound.test.body == body
end

-- Start the test. say(text) shows a line to the player. isFollowing(zombie) = it is
-- already following a survivor by sight (HN_Chase), so it is left out.
-- Returns true when started.
function Sound.testStart(body, rec, now, say, isFollowing)
    if Sound.test ~= nil then
        say("Noise test is already running")
        return false
    end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local radius = Sound.RADIUS.shout
    local reach = radius * Sound.hearing()
    local zn, zx, zy, zz, zo = Flee.zombies()
    local r2, n, busy = reach * reach, 0, 0
    for i = 1, zn do
        local dx, dy, dz = x - zx[i], y - zy[i], (z - zz[i]) * Sound.FLOOR
        local d2 = dx * dx + dy * dy + dz * dz
        if d2 <= r2 and n < Sound.TEST_MAX then
            local zombie = zo[i]
            if zombie:getTarget() ~= nil or (isFollowing ~= nil and isFollowing(zombie)) then
                busy = busy + 1
            else
                n = n + 1
                tZ[n], tD[n] = zombie, math.sqrt(dx * dx + dy * dy)
            end
        end
    end
    if n == 0 then
        local why = "no zombies within " .. HN.round(reach) .. " tiles of " .. Store.fullName(rec)
        if busy > 0 then why = "the " .. busy .. " zombie(s) in reach are after a player or a survivor" end
        say("Noise test not run: " .. why)
        return false
    end
    Sound.test = { body = body, name = Store.fullName(rec), say = say, startAt = now,
                   x = x, y = y, n = n, busy = busy, reach = reach }
    Sound.make(body, rec, nil, "shout", now, x, y, z, false)
    HN.log("noise test: a shout at " .. Sound.test.name .. ", " .. n .. " zombie(s) within " .. HN.round(reach) .. " tiles")
    say("Noise test running: 12 seconds. Stay out of the zombies' sight")
    return true
end

-- One step of the running test. Called from the watchdog while a test is on: one
-- compare until the time is up, then the count.
function Sound.testStep(now)
    local t = Sound.test
    if t == nil then return end
    if t.body:getCurrentSquare() == nil then
        Sound.test = nil
        for i = 1, t.n do tZ[i] = nil end
        t.say("NOISE TEST not finished: the survivor's body went away")
        return
    end
    if now - t.startAt < Sound.TEST_MS then return end
    Sound.test = nil
    local came, gone, player, best = 0, 0, 0, 0
    for i = 1, t.n do
        local zombie = tZ[i]
        tZ[i] = nil
        if zombie:isDead() or zombie:getCurrentSquare() == nil then
            gone = gone + 1
        elseif zombie:getTarget() ~= nil then
            player = player + 1
        else
            local closer = tD[i] - math.sqrt(HN.dist2(t.x, t.y, zombie:getX(), zombie:getY()))
            if closer >= Sound.TEST_CAME then came = came + 1 end
            if closer > best then best = closer end
        end
    end
    local counted = t.n - gone - player
    local tenths = math.floor(best * 10 + 0.5)
    local detail = " (within " .. HN.round(t.reach) .. " tiles; the keenest walked " ..
        math.floor(tenths / 10) .. "." .. (tenths % 10) .. " tiles nearer"
    if player > 0 then detail = detail .. "; " .. player .. " went for a player and are not counted" end
    if gone > 0 then detail = detail .. "; " .. gone .. " died or left" end
    if t.busy > 0 then detail = detail .. "; " .. t.busy .. " were busy at the start and left out" end
    detail = detail .. ")"
    if counted == 0 then
        t.say("NOISE TEST not finished: no zombie was left to count" .. detail)
    elseif came > 0 then
        t.say("NOISE TEST OK: " .. came .. " of " .. counted .. " zombies came to the noise at " .. t.name .. detail)
    else
        t.say("NOISE TEST FAIL: 0 of " .. counted .. " zombies came to the noise at " .. t.name .. detail)
    end
end

return Sound
