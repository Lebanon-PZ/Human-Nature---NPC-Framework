-- Human Nature: runtime. Bodies near the player, the brain loop, save handling, and
-- the commands the debug menu and the Lua console call.
--
-- Loops and call rates (CLAUDE.md rule: say how often and why):
--  * v0.1.105: all of it runs on the scheduler (HN_Sched.lua). OnTick calls
--    Sched.frame every frame; with nothing due that is one clock read and ~20
--    compares. Jobs share a budget a frame (2 ms at most, less at a high frame rate). The jobs, their rates and why
--    (registered at the end of the loop section, "Jobs"):
--      treat.step       every 1/4 game s, per survivor (v0.2.9, HN_Treat.lua): bandaging
--                       a wound. One or two compares for anyone unhurt.
--      walk.step        every 1/4 game s, per survivor (staggered): walking bodies
--                       open doors ahead and check arrival. The slowest rate that
--                       still opens a door before a walking body reaches it.
--      routemap.update  every 1/4 game s, once: a few rooms while a building waits.
--      players, move.minute, needs.minute, debug tests, flee.scan, chase.update:
--                       every game s, once for all (see each below).
--      body, flee.update, chase.notice, sound.steps, sound.zombies, sound.cough,
--      sound.hear, sense.update, walk.progress: every game s, per survivor,
--                       staggered: 40 survivors = one every 25 ms, never all in one
--                       frame. In that order for each survivor (the old watchdog
--                       pass order). Each has its own timer inside (every 1 or 2 s).
--      goals.step       every game s, per survivor, staggered, last of the group
--                       (v0.1.106, HN_Goals.lua): what to do when nothing chases
--                       them (a drink; v0.1.110 a meal). A few compares with no
--                       goal and no news.
--      spawn            every game s, once: builds at most one body.
--      rt.sweep         every 10 game s, once.
--      rt.timers        every 1/4 real s, once: test timers, only while one waits.
--      paper.hour       each game hour, per survivor (everyone), queued (v0.1.107,
--                       HN_Paper.lua): survivors with no body eat, drink and sleep
--                       on paper. One table read for those with a body.
--    Game-time jobs are capped on fast-forward: never more than 10 times a real
--    second (the old brain-pass cap), so x40 doesn't run 40 times the work.
--    Before v0.1.105 this was an OnTick frame counter with a brain pass every 15
--    frames and a watchdog pass on every 4th, all survivors in that one frame.
--  * Watchdog (the "body" job and its group): builds a body for a record anywhere
--    well inside the loaded area (one new body per second at most; after the game
--    takes a body it waits 5 s, doubling to 60 s), removes a body near the loaded
--    edge, re-quiets bodies, notices bodies the engine took away, saves the tile
--    position, and runs stuck checks. 1/s is the plan's body-watchdog rate;
--    positions and range change slowly at walking speed.
--  * How far bodies reach (Joe, 2026-12-18, v0.1.22: bodies across the game's whole
--    loaded area, "150 tiles"). Read from the 42.23 jar (IsoChunkMap.CalcChunkWidth):
--    the loaded area is a square of chunks centred on the player, 8 tiles per chunk,
--    at most 19 chunks = 152 tiles across at 1920x1080 and up, down to 13 chunks =
--    104 tiles at 1366x768. So the world exists about 76 tiles each way from the
--    player on a big screen and about 52 on a small one. A body can't exist past
--    that: the engine turns any live zombie body in an unloading chunk into a saved
--    plain zombie (ZombiePopulationManager.removeChunkFromWorld).
--  * So the loaded-area edge is the rule (same idea as ProjectSurvivors and A-Life,
--    from the player's chunk map): a body is built only 14+ tiles inside the loaded
--    area and removed when it gets within 10 tiles of the edge. On a big screen that
--    is bodies out to about 62-66 tiles from the player; on a small screen about 40.
--    It follows the screen size and the debug chunk-map sizes by itself.
--    SPAWN_RANGE 75 / DESPAWN_RANGE 80 are only a backstop past the largest loaded
--    area (v0.1.21 and earlier used 30/40 and the edge rule on top).
--    Cost: bodies are real zombie objects, and about 4 times the ground now holds
--    them. The watchdog still builds one per pass at most.
--  * Sweep: every 10 game s (the rt.sweep job). One pass over the loaded zombie list:
--    removes a zombie carrying our tag that is not a live body of ours (a stray), and
--    a plain zombie wearing a person's clothes (same outfit id) within 15 tiles of
--    that person. A body the game took can come back from the population as a plain,
--    hostile zombie in the NPC's clothes; A-Life's watchdog guards the same way.
--  * Fleeing (HN_Flee): one shared zombie scan per watchdog pass while any body is out,
--    then a cheap per-NPC check in Lua.
--  * Noise (HN_Sound): called once per watchdog pass for each body; each survivor's
--    own timer lets the real work run every 2 s (see HN_Sound.lua).
--  * Seeing the player (HN_Sense): called once per watchdog pass for each body; each
--    survivor's own timer lets the real check run every 1 or 2 s (see HN_Sense.lua).
--  * OnSave / OnPostSave: once per save. OnSave runs before the game writes the map and
--    global ModData (GameWindow.save), so bodies are removed first and the save holds
--    only records. The watchdog rebuilds them within a second afterwards.
--  * Timers (used by the tests): checked 4 times a real second only while a test is running.
--  * Skills (HN_Skills, v0.1.56): the game's skill list is read once per world load,
--    in onGameStart. The skill commands (list, +1 level) run on command only.
--  * Who they are (HN_Traits, v0.1.58): the trait and profession lists are read once
--    per world load, in onGameStart. A person (profession, traits, points, starting
--    skills, personality) is made once per survivor, ever: in spawnNear, or at load
--    for a record from before v0.1.58.
--  * Getting better by doing (HN_Learn, v0.1.62): rides on the footstep check in
--    HN_Sound (every 2 s per survivor with a body). No timer of its own.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Look = require "HumanNature/HN_Look"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Move = require "HumanNature/HN_Move"
local RouteMap = require "HumanNature/HN_RouteMap"
local Know = require "HumanNature/HN_Know"
local Sense = require "HumanNature/HN_Sense"
local Chase = require "HumanNature/HN_Chase"
local Sound = require "HumanNature/HN_Sound"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Learn = require "HumanNature/HN_Learn"
local Moods = require "HumanNature/HN_Moods"
local Needs = require "HumanNature/HN_Needs"
local Panic = require "HumanNature/HN_Panic"
local Breath = require "HumanNature/HN_Breath"
local Health = require "HumanNature/HN_Health" -- (v0.1.127: health and body parts)
local Voice = require "HumanNature/HN_Voice"
local Paper = require "HumanNature/HN_Paper" -- (v0.1.107: far survivors on paper)
local Block = require "HumanNature/HN_Block" -- (v0.1.119: standing survivors block you)
local Bump = require "HumanNature/HN_Bump" -- (v0.1.120: running into people and walls)
local Sched = require "HumanNature/HN_Sched"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
require "HumanNature/HN_Left" -- (v0.3.3: nobody left behind as a zombie)
require "HumanNature/HN_Ill" -- (v0.2.102: being ill)
require "HumanNature/HN_Home" -- (v0.2.99: a home)
require "HumanNature/HN_Larder" -- (v0.2.100: food kept at home)
require "HumanNature/HN_Stock" -- (v0.2.97: stocking up; no local, this file is at the limit)
local Fight = require "HumanNature/HN_Fight" -- (v0.2.0: the shove, and the game's own hit)
local Carry = require "HumanNature/HN_Carry" -- (v0.2.4: pockets and bags)
local Treat = require "HumanNature/HN_Treat" -- (v0.2.9: bandaging their own wounds)
local Pressure = require "HumanNature/HN_Pressure" -- (v0.2.14: how badly a fight is going for them)
local SizeUp = require "HumanNature/HN_SizeUp" -- (v0.2.35: what they make of one zombie)
local Grey = require "HumanNature/HN_Grey" -- (v0.2.39: blurred lines)
local Grudge = require "HumanNature/HN_Grudge" -- (v0.2.54: who hurt them)
local Defend = require "HumanNature/HN_Defend" -- (v0.2.59: get away, or fight back)
local Gun = require "HumanNature/HN_Gun" -- (v0.2.70: guns)
require "HumanNature/HN_Meet" -- (v0.2.106: survivors see each other)
require "HumanNature/HN_Bond" -- (v0.2.109: what they hold for you; love, fear and need)
require "HumanNature/HN_Stance" -- (v0.2.107: sizing someone up)
require "HumanNature/HN_Signs" -- (v0.2.111: signs without words)
require "HumanNature/HN_Give" -- (v0.2.112: giving)
require "HumanNature/HN_Tend" -- (v0.2.112: treating somebody else)
require "HumanNature/HN_Party" -- (v0.2.113: travelling together)
require "HumanNature/HN_Pace" -- (v0.3.2: keeping pace with each other)
require "HumanNature/HN_Turns" -- (v0.3.2: one at a time through a door)
require "HumanNature/HN_Form" -- (v0.3.3: the shape they walk in)
require "HumanNature/HN_Way" -- (v0.3.3: out of your way)
require "HumanNature/HN_Pass" -- (v0.3.12: and out of each other's)
require "HumanNature/HN_Order" -- (v0.3.4: orders)
require "HumanNature/HN_Role" -- (v0.3.6: who does what)
require "HumanNature/HN_Ask" -- (v0.3.4: patch me up, food, look around, help, clear)
require "HumanNature/HN_Flank" -- (v0.3.9: posts out on the flank)
require "HumanNature/HN_Base" -- (v0.3.10: a base of your own)
require "HumanNature/HN_Watch" -- (v0.3.10: a food store, guard posts)
require "HumanNature/HN_Module" -- (v0.3.10: whole pieces)
require "HumanNature/HN_Work" -- (v0.3.10: ghosts of things to build, and building them)
require "HumanNature/HN_Copy" -- (v0.3.48: a building made into a piece)
require "HumanNature/HN_ModuleName" -- (v0.3.49: modules survivors build by themselves, by job and tier)
require "HumanNature/HN_Points" -- (v0.3.48: where a piece says people stand, sit, guard, cook, store and farm)
require "HumanNature/HN_Proof" -- (v0.3.42: for Joe: did it ever happen?)
require "HumanNature/HN_Setup" -- (v0.3.42: a base set up in one press, and people who plan the rest)
require "HumanNature/HN_Zone" -- (v0.3.32: stores by kind, rooms, the dump, the woodlot, the alarm)
require "HumanNature/HN_Settle" -- (v0.3.11: other people make their homes better)
require "HumanNature/HN_Scout" -- (v0.3.8: scouting: out, a look round, back, a report)
require "HumanNature/HN_Ride" -- (v0.3.42: riding along in a car)
require "HumanNature/HN_Lane" -- (v0.3.46: a way for a car that keeps to the road)
require "HumanNature/HN_Drive" -- (v0.3.43: one of ours drives a car)
require "HumanNature/HN_Car" -- (v0.3.45: a car out of the world and back, the same car)
require "HumanNature/HN_Wheels" -- (v0.3.45: a trip by car, and whether to take the car)
require "HumanNature/HN_Stand" -- (v0.3.7: standing together against the dead)
require "HumanNature/HN_Back" -- (T6: backing off from them in turns)
require "HumanNature/HN_Rally" -- (T6: a place to meet)
require "HumanNature/HN_Lure" -- (T6: one draws them off)
require "HumanNature/HN_Feud" -- (v0.2.114: survivors falling out)
require "HumanNature/HN_Cover" -- (T7: what stops a look or a bullet)
require "HumanNature/HN_Skirmish" -- (T7: how people fight people)
require "HumanNature/HN_Read" -- (T8: what the other side is up to)
require "HumanNature/HN_House" -- (v0.2.115: sharing a home)
require "HumanNature/HN_Trade" -- (v0.2.117: swapping things)
require "HumanNature/HN_Manner" -- (v0.2.120: eight ways of talking)
require "HumanNature/HN_Gab" -- (v0.3.1: survivors' own talks develop)
require "HumanNature/HN_Flow" -- (v0.3.0: one thing leads to the next, and a talk ends by itself)
require "HumanNature/HN_Past" -- (v0.2.120: who they were)
require "HumanNature/HN_Word" -- (v0.2.118: promises, lies, news)
require "HumanNature/HN_Press" -- (v0.2.118: threats and demands)
require "HumanNature/HN_WalkUp" -- (v0.2.119: they come to you)
require "HumanNature/HN_Chat" -- (v0.2.116: survivors talk to each other)
require "HumanNature/HN_Mood" -- (v0.2.120: how they feel)
require "HumanNature/HN_Folk" -- (v0.2.120: whom they know)
require "HumanNature/HN_Moment" -- (v0.2.120: what they have just been through)
require "HumanNature/HN_FarFolk" -- (v0.2.122: far away, with others)
require "HumanNature/HN_Radio" -- (radio: the sets survivors carry)
require "HumanNature/HN_Come" -- (radio: on their way to where they were called)
require "HumanNature/HN_Air" -- (radio: what is said over it)
require "HumanNature/HN_Where" -- (a place in words: building, street, town)
require "HumanNature/HN_Fame" -- (radio: the name they give you)
require "HumanNature/HN_LastWords" -- (radio: somebody dying asks you to tell somebody)
require "HumanNature/HN_Missed" -- (people-plan.md 1: somebody who does not come home; a face known)
require "HumanNature/HN_Bitten" -- (people-plan.md 2: a bite, and what the others make of it)
require "HumanNature/HN_YouBit" -- (you are bitten, and what they make of it)
require "HumanNature/HN_Turned" -- (people-plan.md 2: a friend who gets up again)
require "HumanNature/HN_Heard" -- (people-plan.md 3: "heard any news?")
require "HumanNature/HN_Band" -- (who is together with whom, and why: the talk asks it)
require "HumanNature/HN_Social" -- (v0.2.123: two self-tests)
require "HumanNature/HN_Weather" -- (weather-food-plan.md W1: cold, heat, rain, a cold)
require "HumanNature/HN_Dress" -- (weather-food-plan.md W2: clothes for the weather)
require "HumanNature/HN_Fire" -- (weather-food-plan.md W3: a fire to sit by)
require "HumanNature/HN_Cook" -- (weather-food-plan.md F1: cooking)
require "HumanNature/HN_Forage" -- (weather-food-plan.md F2: food from outside)
require("HumanNature/HN_Zone").lead("forage") -- (v0.3.43: who goes out for supplies, and who never)
require "HumanNature/HN_Farm" -- (weather-food-plan.md F3: beds by the house)
HumanNature.Thread.load() -- (v0.2.118: every module has said what it knows)
require "HumanNature/HN_Talk" -- (v0.2.105: being talked to; no local, this file is at the limit)

-- The footstep check's every-2-s hook (HN_Sound): learning (HN_Learn set it) and,
-- since v0.1.70, breath. Both plain math on the pace that check already found.
local learnHook = Sound.stepHook
Sound.stepHook = function(body, rec, st, kind, now, x, y, z)
    if learnHook ~= nil then learnHook(body, rec, st, kind, now, x, y, z) end
    Sched:part("breath", "sound.steps", HN.tryOnce, "breath.steps", Breath.steps, body, rec, st, kind, now)
end

local RT = {}
HN.RT = RT

RT.STEP_MS = 250          -- walking steps: every this much game time per survivor
RT.WATCH_MS = 1000        -- survivors think (the watchdog group) every this much game time
RT.FAST_CAP_MS = 100      -- on fast-forward, never more often than this in real time
RT.SWEEP_MS = 10000       -- the sweep: every this much game time
RT.TIMERS_MS = 250        -- test timers: looked at this often (real time)
RT.SPAWN_RANGE = 75       -- backstop: no body is built further than this from a player
RT.DESPAWN_RANGE = 80     -- backstop: a body further than this is removed
RT.ORPHAN_RANGE = 15      -- see sweep
RT.EDGE_BUILD = 14        -- build a body only this far inside the loaded area
RT.EDGE_PARK = 10         -- remove a body this close to the loaded-area edge

RT.active = false
RT.bodies = {}            -- record id -> IsoZombie (this session only, never saved)
Sound.bodies = RT.bodies  -- (the noise listener tells our bodies from real zombies by this table)
Paper.bodies = RT.bodies  -- (v0.1.107: a survivor with a body lives in the world, not on paper)
if Events.OnFillContainer ~= nil then Events.OnFillContainer.Add(function(room, _, c) HN.tryOnce("paper.filled", Paper.filled, room, c) end) end -- (v0.2.103)
Block.bodies = RT.bodies  -- (v0.1.119: standing survivors block you like a wall)
Block.states = function(id) return RT.walkState(id) end
Bump.bodies = RT.bodies
Bump.states = function(id) return RT.walkState(id) end
RT.walk = {}              -- record id -> walk state (this session only)
RT.tempBodies = {}        -- test bodies (HN_Tests): body -> true; the sweep skips them
RT.builtAt = {}           -- record id -> ms the current body was built
RT.retryAt = {}           -- record id -> no new body before this ms (after a loss)
RT.backoff = {}           -- record id -> seconds to wait after the next loss
RT.startMs = 0            -- when this world session started (OnGameStart)

-- After the game takes a body, wait before building a new one: 5 s, then 10, 20,
-- 40, 60 at most. Reset once a body has lasted 30 s. v0.1.0 rebuilt every second,
-- which made a new body every second while the game kept taking them.
-- v0.1.43: the first loss is made good at once (the next watchdog pass, about a
-- second). The debug tools' "remove all zombies" takes our bodies with the zombies,
-- because a body is a zombie; so do other mods that clear zombies once. Waiting 5 s
-- for that made survivors vanish for no reason a player could see. Only when a new
-- body is taken again before it has lasted 30 s does the waiting start (5 s, 10 ...).
RT.REBUILD_QUICK = 1
RT.REBUILD_FIRST_WAIT = 5
RT.REBUILD_MAX_WAIT = 60
RT.SURVIVE_RESET = 30

-- Why bodies vanished right after loading (v0.1.0/v0.1.1 tests): it was not the game.
-- The mod Spawn Selector (in Joe's test game) removes every zombie near the player
-- every 15 ticks: within 30 tiles of its waiting spot while its spawn picker is open,
-- then within 20 tiles of the arrival spot (or in the same room) for 15 s after
-- arrival (SpawnSelectorUI.lua, ARRIVAL_GRACE_MS). Our bodies are zombies, so they were
-- removed with the rest. That happens only in a new game, which is why every loss was
-- in a new world, and a body built 1 s after a reload stayed (2026-12-15 21:23 log).
-- v0.1.1 and earlier waited 45 s after every load instead. Now there is no wait,
-- except while Spawn Selector is clearing: picker open, then its grace time plus 3 s
-- after the picker closes or after it marks the player as arrived.
-- Call rate: guardLeft() runs once per watchdog pass (~1/s) and on a spawn command:
-- a few global lookups, nothing when Spawn Selector is not installed.
-- The loss check and rebuild back-off stay as the safety net for any other mod that
-- clears zombies.
RT.GUARD_SLACK_MS = 3000
RT.guard = { wasOpen = false, wasArrived = nil, untilMs = 0 }

function RT.guardLeft(now)
    if SpawnSelectorUI == nil then return 0 end
    local g = RT.guard
    local grace = 15000
    if SpawnSelector ~= nil and type(SpawnSelector.ARRIVAL_GRACE_MS) == "number" then
        grace = SpawnSelector.ARRIVAL_GRACE_MS
    end
    if SpawnSelectorUI.instance ~= nil then
        g.wasOpen = true
        return grace + RT.GUARD_SLACK_MS
    end
    if g.wasOpen then
        g.wasOpen = false
        g.untilMs = now + grace + RT.GUARD_SLACK_MS
    end
    local p = getSpecificPlayer(0)
    local arrived = p ~= nil and p:getModData().SpawnSelectorComplete == true
    if arrived and g.wasArrived == false then g.untilMs = now + grace + RT.GUARD_SLACK_MS end
    g.wasArrived = arrived
    if now < g.untilMs then return g.untilMs - now end
    return 0
end

function RT.settling()
    if not RT.active then return true end
    return HN.tryOnce("rt.spawnGuard", RT.guardLeft, getTimestampMs()) ~= 0
end

function RT.settleLeft()
    local left = HN.tryOnce("rt.spawnGuard", RT.guardLeft, getTimestampMs()) or 0
    return math.floor((left + 999) / 1000)
end

local SPAWN2 = RT.SPAWN_RANGE * RT.SPAWN_RANGE
local DESPAWN2 = RT.DESPAWN_RANGE * RT.DESPAWN_RANGE

local timers = {}         -- { at = ms, fn = function } while a test runs
local timerCount = 0

-- Local players, reused every watchdog pass (no new tables).
local px, py, pz = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local pCount = 0
-- The same players for HN_Sense: positions plus the player objects (for the line
-- check). One table made at load and reused; n is set by readPlayers.
local players = { n = 0, x = px, y = py, z = pz, obj = {} }

local function readPlayers()
    pCount = 0
    local n = getNumActivePlayers()
    for i = 0, n - 1 do
        local p = getSpecificPlayer(i)
        if p ~= nil and not p:isDead() then
            pCount = pCount + 1
            px[pCount] = p:getX()
            py[pCount] = p:getY()
            pz[pCount] = p:getZ()
            players.obj[pCount] = p
        end
    end
    players.n = pCount
end

local function nearestPlayerD2(x, y)
    local best = nil
    for i = 1, pCount do
        local d2 = HN.dist2(x, y, px[i], py[i])
        if best == nil or d2 < best then best = d2 end
    end
    return best
end

-- Tiles from (x, y) to the nearest edge of player 1's loaded chunk map. Cheap: 4
-- getters. Split-screen players 2-4 load more area, so this is the cautious value.
function RT.edgeDist(x, y)
    local cm = getCell():getChunkMap(0)
    if cm == nil then return 1000000 end
    local d = x - cm:getWorldXMinTiles()
    local e = cm:getWorldXMaxTiles() - x
    if e < d then d = e end
    e = y - cm:getWorldYMinTiles()
    if e < d then d = e end
    e = cm:getWorldYMaxTiles() - y
    if e < d then d = e end
    return math.floor(d)
end

function RT.sessionSeconds()
    return math.floor((getTimestampMs() - RT.startMs) / 1000)
end

-- Runs only when a body is lost: one line on what it looked like at that moment, so
-- the console names the cause. One pass over the cell's zombie list.
local function lossDetails(body, rec)
    local sq = "none"
    if body:getCurrentSquare() ~= nil then sq = "yes" end
    local inList = false
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        if list:get(i) == body then inList = true end
    end
    local sameOutfit = "n/a"
    if rec ~= nil then sameOutfit = tostring(Look.isOurs(body, rec)) end
    return "square " .. sq .. ", dead " .. tostring(body:isDead()) .. ", in zombie list " .. tostring(inList) ..
        ", useless " .. tostring(body:isUseless()) .. ", same outfit " .. sameOutfit ..
        ", state " .. tostring(body:getCurrentStateName()) ..
        ", " .. RT.edgeDist(body:getX(), body:getY()) .. " tiles from the loaded edge"
end

function RT.describeLoss(body, rec)
    return HN.tryOnce("rt.lossDetails", lossDetails, body, rec) or "details unavailable"
end

local function onLost(id, rec, body, what)
    local now = getTimestampMs()
    local age = "?"
    if RT.builtAt[id] ~= nil then age = tostring(math.floor((now - RT.builtAt[id]) / 1000)) end
    local wait = RT.backoff[id] or RT.REBUILD_QUICK
    RT.retryAt[id] = now + wait * 1000
    local nextWait = wait * 2
    if RT.backoff[id] == nil then nextWait = RT.REBUILD_FIRST_WAIT end
    if nextWait > RT.REBUILD_MAX_WAIT then nextWait = RT.REBUILD_MAX_WAIT end
    RT.backoff[id] = nextWait
    RT.bodies[id] = nil
    RT.builtAt[id] = nil
    HN.tryOnce("goals.leaveBody", Goals.leaveBody, rec, RT.walk[id], false) -- (v0.2.104)
    local lost = RT.describeLoss(body, rec) -- (read before the switches are taken back)
    Body.release(body) -- (v0.2.23) it is, or will be, somebody else's zombie
    HN.log(Store.fullName(rec) .. "'s body " .. what .. " " .. age .. " s after it was built, " ..
        RT.sessionSeconds() .. " s after the world loaded (" .. lost ..
        "); next body in " .. wait .. " s")
end

function RT.walkState(id)
    local st = RT.walk[id]
    if st == nil then
        st = Walk.newState()
        RT.walk[id] = st
    end
    return st
end

-- Build the body for a record. isNew = first time (picks the outfit id).
-- Builds slower than this get one log line. v0.1.3 logged a 2557 ms brain pass in a
-- Zombie Count = None world, where the game keeps no ready-made zombie objects
-- (VirtualZombieManager.init skips its pool), so every body is made from scratch.
RT.SLOW_BUILD_MS = 100

function RT.buildBody(rec, isNew)
    local t0 = getTimestampMs()
    local body = RT.buildBodyTimed(rec, isNew)
    local ms = getTimestampMs() - t0
    if ms >= RT.SLOW_BUILD_MS then
        HN.log("building " .. Store.fullName(rec) .. "'s body took " .. ms .. " ms")
    end
    return body
end

function RT.buildBodyTimed(rec, isNew)
    if rec.outfitId == nil then isNew = true end -- spawned while settling: first dress
    if not isNew and rec.outfitId ~= nil then
        -- Also clears a crash leftover (a plain zombie in this person's clothes) first.
        HN.tryOnce("rt.sweep", RT.sweep)
    end
    local body, why = Body.create(rec.x, rec.y, rec.z)
    if body == nil then
        HN.log("could not build a body for " .. Store.fullName(rec) .. ": " .. tostring(why))
        return nil
    end
    if not Look.dress(body, rec, isNew) then
        HN.log("could not dress " .. Store.fullName(rec) .. "; body removed")
        Body.remove(body)
        return nil
    end
    RT.bodies[rec.id] = body
    RT.builtAt[rec.id] = getTimestampMs()
    HN.tryOnce("left.out", HN.Left.out, RT.outfitKey(rec.outfitId), rec.x, rec.y) -- (v0.3.3)
    local st = RT.walkState(rec.id)
    Sense.reset(st) -- a new body has not seen anyone yet
    Flee.reset(st)  -- and knows of no zombies
    Defend.reset(st) -- (v0.2.59) and is not running from, or turned on, anyone
    Gun.reset(st)    -- (v0.2.70) and is not half way through a reload
    Gun.forget(rec.id)
    Pressure.reset(st) -- (v0.2.14) and is in no fight
    Sound.reset(st) -- and has made no noise
    HN.tryOnce("bag.sync", HN.Bag.sync, body, rec, st) -- (v0.2.98)
    HN.tryOnce("paper.arrive", Paper.arrive, rec) -- (v0.1.107) awake, and back from a search on paper
    HN.tryOnce("ride.resume", HN.Ride.resume, rec, body) -- (v0.3.42: they ride in a car: into it at once, never drawn)
    HN.tryOnce("wheels.built", HN.Wheels.built, rec, body) -- (v0.3.45: their car stands in the world again; on a trip they are driving it)
    if rec.goalX ~= nil then Walk.resume(body, rec, st) end
    return body
end

local function parkBody(id, rec)
    local body = RT.bodies[id]
    if body == nil then return end
    -- (v0.2.105) a talk ends first, so that the walk it held up is in the save again
    if HN.Signs.active[id] then HN.tryOnce("signs.park", HN.Signs.over, id, RT.walk[id]) end -- (v0.2.111)
    if HN.Talk.held[id] then HN.tryOnce("talk.park", HN.Talk.finish, id, "gone") end
    if rec ~= nil and RT.walk[id] ~= nil and RT.walk[id].wary ~= nil then HN.tryOnce("stance.park", HN.Stance.release, body, rec, RT.walk[id]) end -- (v0.2.107: the same)
    -- (v0.2.104) out of bed and hands empty first, so that where they stand is where they stood
    if rec ~= nil then HN.tryOnce("goals.leaveBody", Goals.leaveBody, rec, RT.walk[id], Body.isAlive(body)) end
    if rec ~= nil and Body.isAlive(body) then
        Store.setPos(rec, body:getX(), body:getY(), body:getZ())
        HN.tryOnce("scout.nearer", HN.Scout.nearer, rec, RT.walk[id]) -- (v0.3.8)
    end
    Body.remove(body)
    RT.bodies[id] = nil
    RT.builtAt[id] = nil
end
RT.parkBody = parkBody -- (v0.3.42: HN_Ride, for riding with no body)

-- Outfit ids may differ by the "no hat" bit (32768). Lua 5.1 has no bit ops: work on
-- the unsigned value and take the bit out by arithmetic. Exact in doubles.
local function outfitKey(id)
    if id == nil or id == 0 then return nil end
    local u = id
    if u < 0 then u = u + 4294967296 end
    local bit15 = HN.mod(math.floor(u / 32768), 2)
    return u - bit15 * 32768
end
RT.outfitKey = outfitKey

-- ~every 10 s (see header). Allocates two small lookup tables per sweep.
function RT.sweep()
    local mine = {}
    for _, b in pairs(RT.bodies) do mine[b] = true end
    for b, _ in pairs(RT.tempBodies) do mine[b] = true end
    local byOutfit = {}
    local any = false
    for _, rec in pairs(Store.records()) do
        local k = outfitKey(rec.outfitId)
        if k ~= nil then byOutfit[k] = rec; any = true end
    end
    local r2 = RT.ORPHAN_RANGE * RT.ORPHAN_RANGE
    local list = getCell():getZombieList()
    for i = list:size() - 1, 0, -1 do
        local z = list:get(i)
        if z ~= nil and not mine[z] and not z:isDead() then
            if Body.isNpcBody(z) then
                HN.log("removed a leftover Human Nature body at " .. math.floor(z:getX()) .. "," .. math.floor(z:getY()))
                Body.remove(z)
            elseif HN.Left.found ~= nil and HN.Left.is(outfitKey(z:getPersistentOutfitID()), z:getX(), z:getY()) then -- (v0.3.3: a game that ended without a save)
                HN.Left.count = HN.Left.count + 1
                HN.log("removed somebody left behind as a zombie at " .. math.floor(z:getX()) .. "," .. math.floor(z:getY()) .. " (" .. HN.Left.count .. " so far)")
                Body.remove(z)
            elseif any then
                local rec = byOutfit[outfitKey(z:getPersistentOutfitID())]
                if rec ~= nil and HN.dist2(z:getX(), z:getY(), rec.x + 0.5, rec.y + 0.5) <= r2 then
                    HN.log("removed a plain zombie wearing " .. Store.fullName(rec) .. "'s clothes at " ..
                        math.floor(z:getX()) .. "," .. math.floor(z:getY()))
                    Body.remove(z)
                end
            end
        end
    end
end

-- Per-survivor work (v0.1.105, on the scheduler). The jobs below get a survivor's
-- id; this finds the body, the record and the walk state.
local function npc(id)
    local body = RT.bodies[id]
    if body == nil then return nil end
    local rec = Store.get(id)
    if rec == nil then return nil end
    return body, rec, RT.walkState(id)
end

-- Player positions, read at most once a frame, in a frame where someone thinks: a
-- survivor whose turn comes late in the second still sees where you are now.
local playersFrame = -1
local function freshPlayers()
    local f = Sched:frameNo()
    if f ~= playersFrame then
        playersFrame = f
        readPlayers()
    end
end

-- players (every game s, once): who is in the world. Nothing else runs without one.
local function jobPlayers(now)
    freshPlayers()
    local anyBody = false
    for _ in pairs(RT.bodies) do anyBody = true break end
    Sound.on = anyBody -- the noise listener only writes noises down while a body is out
end

-- body (every game s, per survivor, first of its group): is the body still there,
-- still ours, still in range? Saves the tile, keeps it quiet. Returns Sched.SKIP
-- when the survivor's turn ends here (no player, body lost or put away).
local function jobBody(id, now)
    freshPlayers()
    if pCount == 0 then return Sched.SKIP end
    local body = RT.bodies[id]
    local rec = Store.get(id)
    if body == nil or rec == nil then return Sched.SKIP end
    HN.watchGap = Sched.gap -- what this visit covers (HN_Sound reads it)
    if not Body.isAlive(body) then
        -- The engine removed it or it died. The record is kept; a new body is
        -- built after a wait (see REBUILD_FIRST_WAIT).
        onLost(id, rec, body, "was taken by the game")
        return Sched.SKIP
    end
    if not Look.isOurs(body, rec) then
        -- Recycled for a plain zombie: only our own switches are taken back (onLost).
        onLost(id, rec, body, "object was reused by the game")
        return Sched.SKIP
    end
    if RT.backoff[id] ~= nil and RT.builtAt[id] ~= nil and now - RT.builtAt[id] >= RT.SURVIVE_RESET * 1000 then
        RT.backoff[id] = nil
    end
    Store.setPos(rec, body:getX(), body:getY(), body:getZ())
    Body.keepQuiet(body)
    Look.keepSkin(body, rec)
    local d2 = nearestPlayerD2(body:getX(), body:getY())
    if (d2 ~= nil and d2 > DESPAWN2) or RT.edgeDist(body:getX(), body:getY()) < RT.EDGE_PARK then
        HN.tryOnce("wheels.parked", HN.Wheels.parked, rec, body) -- (v0.3.45: their car near them goes on paper with them)
        parkBody(id, rec)
        HN.dlog(Store.fullName(rec) .. " left range; body removed at " .. rec.x .. "," .. rec.y)
        return Sched.SKIP
    end
end

-- The survivor's thinking, each its own job so each is timed by name. (The
-- survivor of a running chase or noise test stands still: Chase.holds.)
local function jobFlee(id, now)
    local body, rec, st = npc(id)
    if body == nil or Chase.holds(body) then return end
    Flee.fresh(now) -- zombie positions under half a second old (see HN_Flee.lua)
    -- (v0.2.3) a zombie on them is shoved off before they turn to run (see HN_Fight.lua)
    HN.tryOnce("fight.first", Fight.react, body, rec, st, now)
    Flee.update(body, rec, st, now)
    -- (v0.2.59) getting away from you, or keeping clear of you (returns at once for
    -- anyone who holds nothing against anybody: see HN_Defend.lua)
    HN.tryOnce("defend.update", Defend.update, body, rec, st, now)
    -- (v0.2.107) what they make of you: two compares for anyone who does not see you
    HN.tryOnce("stance.update", HN.Stance.update, body, rec, st, now)
    -- (v0.2.14) how badly the fight is going for them: six compares for anyone who has
    -- seen no zombie in the last 20 s (see HN_Pressure.lua). It decides at the next look
    -- whether they stand, make distance or leave (v0.2.26).
    Sched:part("pressure", "flee.update", HN.tryOnce, "pressure.update", Pressure.update, body, rec, st, now)
end

-- do zombies notice them? (every 2 s per survivor, see HN_Chase.lua)
function RT.jobChaseNotice(id, now)
    local body, rec, st = npc(id)
    if body == nil or Chase.holds(body) then return end
    Chase.notice(body, rec, st, now)
end

-- footstep noise zombies can hear (every 2 s per survivor, see HN_Sound.lua). After
-- flee.update, which sets the pace it reads. Learning and breath ride on it.
local function jobSteps(id, now)
    local body, rec, st = npc(id)
    if body == nil or Chase.holds(body) then return end
    Sound.steps(body, rec, st, now)
end

-- do they hear a zombie they can't see? (every 1 or 2 s per survivor, see
-- HN_Sound.lua). After flee.update: what they know by sight is not listened for.
local function jobHearZombies(id, now)
    local body, rec, st = npc(id)
    if body == nil or Chase.holds(body) then return end
    Sound.zombies(body, rec, st, now)
end

-- a cough or sneeze now and then (one compare until a roll is due, once a minute;
-- see HN_Sound.lua)
-- (v0.1.130) breathing aloud, as a player does, while a player is near enough to hear
-- (once a game s per survivor, see HN_Voice.lua): one distance sum per player, one
-- "still playing?" call; a sound call only when a level changed.
local breathLevels = {}
function RT.jobBreath(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    freshPlayers()
    local x, y = body:getX(), body:getY()
    local r2 = Voice.BREATH_R * Voice.BREATH_R
    local near = false
    for i = 1, pCount do
        if HN.dist2(x, y, px[i], py[i]) <= r2 then near = true break end
    end
    breathLevels.Endurance = st.breathLv or 0
    breathLevels.Panic = Panic.level(st)
    breathLevels.Tired = Needs.level(rec, "fatigue")
    breathLevels.Hungry = Needs.level(rec, "hunger")
    breathLevels.Thirst = Needs.level(rec, "thirst")
    Voice.breathe(body, rec, st, near, breathLevels)
end

-- (v0.1.132) how their wounds make them move (see HN_Health.lua): the game's limp
-- ("WalkInjury") and pace ("WalkSpeed") on the body, once a game s per survivor;
-- a body call only when a number changed.
local function jobMove(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    local inj = HN.round(Health.walkInjury(rec) * 100) / 100
    local pace = Body.paces[body]
    local speed
    if pace ~= nil and pace >= 1 then speed = Health.runPace(rec) else speed = Health.walkPace(rec, Panic.rush(rec, st)) end
    if st.ease ~= nil and (pace == nil or pace < 1) then speed = speed * st.ease end -- (v0.3.2: with others, HN_Pace)
    speed = HN.round(speed * 100) / 100
    if st.strideOn ~= body then -- (v0.3.3: a new body, dressed by now: a plain stride to begin with)
        st.strideOn, st.stride = body, nil
        HN.tryOnce("body.stride", Body.plainStride, body)
    end
    if st.walkInjury ~= inj then
        body:setVariable("WalkInjury", inj)
        st.walkInjury = inj
    end
    if st.walkSpeed ~= speed then
        body:setVariable("WalkSpeed", speed)
        st.walkSpeed = speed
    end
end

-- (v0.1.132, Joe: "just like vanilla") At 0 health they die, as a player does: the
-- body is let go of and falls as a corpse (wearing what they wore); the record goes.
-- Far away (no body), only the record goes.
-- (v0.2.8, combat-plan.md stage 5; Joe: "die, then rise") The dead who get up. The game
-- makes the corpse a few seconds after the body falls, and tells us (OnDeadBodySpawn).
-- A corpse that appears where one of ours just died, with their skin, is theirs: the
-- game's own IsoDeadBody.reanimateLater() then sets it to rise after the world's
-- Reanimate time (at once, up to half a minute, up to a minute, up to 12 hours, 2 to 3
-- days, 1 to 2 weeks), and the game does the rest: a zombie in their clothes, with
-- what they carried. The corpse and its timer are the game's, saved by the game.
-- Far away (no body) there is no corpse, so nothing rises: the person is only gone.
-- (v0.2.13) Whose corpse is it? Before, only the infected were remembered, so when an
-- infected survivor and one who was not, with the same skin, died within RT.RISE_R
-- tiles in the same minute, the wrong one's corpse could be taken for the infected
-- one's and told to get up. Now everyone of ours who dies with a body is remembered
-- for that minute (RT.fell: those who will not rise), and a corpse goes to the one it
-- fits best: the same floor, within RT.RISE_R tiles, the same skin, then the right
-- hair before the wrong hair, then the nearest spot. A corpse that is the uninfected
-- one's uses up their entry and nothing is told to rise. Hair is a preference and not
-- a must: with one candidate a corpse still matches as it did in Joe's Turn test.
-- (No note is written on the body for this: bodies carry no ModData, see HN_Body.lua.)
-- Call rate: once per corpse the game makes (every dead zombie too): two compares
-- unless one of ours died with a body in the last RT.RISE_WAIT_MS; then 5 reads of the
-- corpse and a pass over those few entries.
RT.rising = {}            -- { id, name, x, y, z, skin, hair, outfitId, at }: died infected, corpse not seen yet
RT.fell = {}              -- the same, for those who died and will not get up
RT.risen = nil            -- the last corpse set to rise, for the Turn test
RT.riseNow = nil          -- record id: the Turn test's corpse gets up at once
RT.RISE_WAIT_MS = 60000   -- (real time) a corpse later than this is not theirs
RT.RISE_R = 3             -- tiles from where they died
RT.RISE_HAIR = 100        -- the wrong hair counts as this much further off (tiles, squared)

-- The entry of this list the corpse fits best: index and score (lower is better), or
-- nil. Entries past their minute are dropped on the way. other = the skin of an entry
-- near enough whose skin did not match (for the console).
local function corpseFit(list, now, cx, cy, cz, skin, hair)
    local best, bestS, other = nil, nil, nil
    for i = #list, 1, -1 do
        local e = list[i]
        if now - e.at > RT.RISE_WAIT_MS then
            table.remove(list, i)
            if best ~= nil then best = best - 1 end
        elseif cz == e.z then
            local d2 = HN.dist2(cx, cy, e.x, e.y)
            if d2 <= RT.RISE_R * RT.RISE_R then
                if skin == e.skin then
                    local sc = d2
                    if hair ~= nil and e.hair ~= nil and hair ~= e.hair then sc = sc + RT.RISE_HAIR end
                    if bestS == nil or sc < bestS then best, bestS = i, sc end
                else
                    other = e
                end
            end
        end
    end
    return best, bestS, other
end

function RT.onCorpse(corpse)
    if (#RT.rising == 0 and #RT.fell == 0) or corpse == nil then return end
    local now = getTimestampMs()
    local cx, cy, cz = corpse:getX(), corpse:getY(), math.floor(corpse:getZ())
    local hv = corpse:getHumanVisual()
    local skin = hv ~= nil and hv:getSkinTexture() or nil
    local hair = nil
    if hv ~= nil then hair = HN.tryOnce("rt.corpseHair", function() return hv:getHairModel() end) end
    local ri, rs, other = corpseFit(RT.rising, now, cx, cy, cz, skin, hair)
    local fi, fs = corpseFit(RT.fell, now, cx, cy, cz, skin, hair)
    if fi ~= nil and (ri == nil or fs < rs) then
        -- it is the corpse of one who was not infected: theirs, and it stays down
        local e = table.remove(RT.fell, fi)
        if ri ~= nil then
            HN.dlog("a corpse near where " .. RT.rising[ri].name .. " died is " .. e.name .. "'s, who was not infected")
        end
        return
    end
    if ri ~= nil then
        local e = table.remove(RT.rising, ri)
        if RT.riseNow == e.id then corpse:reanimateNow() else corpse:reanimateLater() end
        local hours = corpse:getReanimateTime() - getGameTime():getWorldAgeHours()
        if hours < 0 then hours = 0 end
        RT.risen = { id = e.id, name = e.name, corpse = corpse, hours = hours, x = cx, y = cy, z = cz, outfitId = e.outfitId }
        HN.log(e.name .. "'s body will get up in about " .. HN.round(hours * 60) .. " game minutes")
        return
    end
    if other ~= nil then
        HN.dlog("a corpse near where " .. other.name .. " died does not look like them (skin " .. tostring(skin) ..
            ", theirs " .. tostring(other.skin) .. ")")
    end
end
Events.OnDeadBodySpawn.Add(function(corpse) HN.tryOnce("rt.corpse", RT.onCorpse, corpse) end)

function RT.die(rec, why)
    local id = rec.id
    local body = RT.bodies[id]
    HN.log(Store.fullName(rec) .. " dies " .. why)
    if body ~= nil then
        -- (v0.2.8) the infected get up again: their corpse is watched for (RT.onCorpse)
        -- (v0.2.13) and those who stay down are remembered for the same minute, so
        -- their corpse is never taken for an infected one's
        local list = RT.fell
        if Health.rises(rec) then list = RT.rising end
        list[#list + 1] = { id = id, name = Store.fullName(rec), x = body:getX(), y = body:getY(),
            z = math.floor(body:getZ()), skin = rec.skin, hair = rec.hair, outfitId = rec.outfitId, at = getTimestampMs() }
        RT.bodies[id] = nil
        Body.release(body) -- (v0.2.23: the game uses the object again once the corpse is made)
        HN.tryOnce("rt.die", function()
            body:getEmitter():stopAll()
            Voice.say(body, rec, "DeathAlone") -- (a player's death cry, their own voice)
            body:setHealth(0)
            -- (v0.2.4) what they carried is on their corpse (HN_Carry)
            HN.tryOnce("carry.death", Carry.onDeath, body, rec)
            HN.tryOnce("folk.died", HN.Folk.died, rec, body) -- (v0.2.120: those who knew them)
            rec.told9 = true
            HN.tryOnce("bag.hide", HN.Bag.hide, body) -- (v0.2.98: or the corpse would have a second, empty one)
            body:Kill(nil) -- (IsoGameCharacter.die does the same: Kill, no one to blame)
        end)
    end
    if not rec.told9 then HN.tryOnce("folk.died", HN.Folk.died, rec, nil) end -- (far away)
    HN.tryOnce("role.takeOver", HN.Role.takeOver, id) -- (v0.3.6: those who went with them)
    Store.remove(id)
    RT.walk[id] = nil
    Skills.forget(id)
    Needs.forget(id)
    Carry.forget(id)
    HN.Weather.forget(id)
    Fight.forgetHeld(id)
    Fight.forgetShoes(id)
    RT.retryAt[id] = nil
    RT.backoff[id] = nil
end
Health.onZero = function(rec, why) RT.die(rec, why) end
-- (v0.2.6) dragged down by zombies (HN_Fight)
Fight.onKilled = function(rec, why)
    if not rec.dead then
        rec.dead = true
        RT.die(rec, why)
    end
end

-- (v0.2.54, combat-plan.md piece 7, stage H3) Who remembers a blow of yours.
-- "A zombie was right there": any zombie the shared scan knows of (Flee, once a second)
-- on their floor within Grudge.ACCIDENT_R tiles of the one hit. Plain math on the
-- scan's numbers; once per hit.
function RT.zombieRightThere(body)
    local n, zx, zy, zz = Flee.zombies()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2 = Grudge.ACCIDENT_R * Grudge.ACCIDENT_R
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= r2 then return true end
    end
    return false
end
-- The one struck (if they lived) and everyone who sees you at that moment are told.
-- w / dmg = the wound and the health it took (w nil: their clothes stopped it);
-- fell = it knocked them down; killed = they died of it.
-- RT.grudgeExtra: stand-ins the Grudge test adds, { { rec = , st = }, ... }.
-- Call rate: once per hit of yours that lands on a survivor; one pass over the bodies out.
RT.grudgeExtra = nil
-- (v0.2.114) Which of ours is this body? nil: none.
function RT.idOf(body)
    for id, b in pairs(RT.bodies) do if b == body then return id end end
    return nil
end
Fight.oursHook = RT.idOf
-- One of ours shoves another: a stagger, or over they go, by the sum HN_Fight made of it.
Fight.shovedHook = function(id, body, behind, down, by, byBody)
    local rec, st = Store.get(id), RT.walkState(id)
    if rec == nil or st.down ~= nil then return "nothing" end
    local name = Store.fullName(by)
    if down then
        Bump.fall(body, rec, st, behind and "knockfront" or "knockback", "is shoved over by " .. name, "being shoved over by " .. name)
        HN.tryOnce("feud.struckBy", HN.Feud.struckBy, id, rec, body, by.id, nil, 0, nil, true, false, "a shove that put them on the floor")
        return "a knock-down"
    end
    Bump.stagger(body, rec, st, byBody:getX(), byBody:getY(), 0.6, "is shoved back by " .. name)
    HN.tryOnce("feud.struckBy", HN.Feud.struckBy, id, rec, body, by.id, nil, 0, nil, false, false, "a shove")
    return "a stagger"
end
function RT.struckBy(id, rec, body, wielder, w, dmg, part, fell, killed, words)
    if wielder == nil then return end
    if not instanceof(wielder, "IsoPlayer") then -- (v0.2.114: another survivor, HN_Feud)
        local aid = RT.idOf(wielder)
        if aid ~= nil then HN.tryOnce("feud.struckBy", HN.Feud.struckBy, id, rec, body, aid, w, dmg, part, fell, killed, words) end
        return
    end
    local who, now = Grudge.key(wielder), Grudge.now()
    local near = RT.zombieRightThere(body)
    local victim = Store.fullName(rec)
    local what = words or "a blow their clothes stopped"
    if w ~= nil then what = tostring(Health.WOUND_WORDS[w]) .. " on the " .. tostring(part) end
    local harm = Grudge.harm(w, dmg, fell)
    local function tell(r, k, amount, words) -- (true when it is held against you, false when let go)
        if near and Grudge.accident(r, who, now) then
            HN.log(Store.fullName(r) .. " lets it go: a zombie was right there")
            return false
        end
        -- (v0.2.109, P3) feared whoever began it; held against you only by those who did not see
        -- the other one begin; and less by a friend
        Grudge.scare(r, who, amount * (k == "saw" and 0.8 or 1), now)
        if HN.Bond.sawStart(r.id ~= nil and RT.walk[r.id] or nil, id) then
            HN.log(Store.fullName(r) .. " does not hold it against you: " .. (r.id == id and "they began it" or victim .. " began it"))
            return false, true
        end
        local v = Grudge.add(r, who, amount * HN.Bond.forgive(r, who, now), now, { k = k, what = words })
        if r.id ~= nil then Flee.trustPlayer[r.id] = nil end -- (whatever trust the tests gave you)
        HN.log(Store.fullName(r) .. (k == "saw" and " saw it and" or "") .. " holds it against you: " .. Grudge.word(v) .. " (" .. HN.round(v) .. ")" ..
            (near and "; a zombie was right there, but that was said too lately to be believed again" or ""))
        return true
    end
    local held, began = false, false
    if not killed then held, began = tell(rec, "struck", harm, what) end
    if held or began then
        -- (v0.2.59, stage H4) held against you: they get away from you, or turn on you
        local st = RT.walkState(id)
        if st ~= nil then
            HN.tryOnce("defend.struck", Defend.struck, body, rec, st, wielder, HN.now())
            if began and st.foe ~= nil then st.foe.hostile = true end -- (v0.2.109: still their own fight)
        end
    end
    local seenHarm, seenWords = harm * Grudge.WITNESS, victim .. ", " .. what
    if killed then seenHarm, seenWords = Grudge.KILL, "killing " .. victim end
    for oid, _ in pairs(RT.bodies) do
        if oid ~= id then
            local orec, ost = Store.get(oid), RT.walkState(oid)
            if orec ~= nil and ost ~= nil and ost.seesPlayer == true and not ost.asleep then
                -- (v0.2.67, piece 14, stage G3) and, holding it against you, they act on it
                if tell(orec, "saw", seenHarm, seenWords) and not HN.Party.kin(orec, who) then -- (v0.2.114: those with you do not turn on you for it)
                    HN.tryOnce("defend.witness", Defend.witness, RT.bodies[oid], orec, ost, wielder, HN.now(), seenHarm, killed)
                end
            end
        end
    end
    local extra = RT.grudgeExtra
    if extra ~= nil then
        for i = 1, #extra do
            local x = extra[i]
            if x.st.seesPlayer == true and not x.st.asleep then tell(x.rec, "saw", seenHarm, seenWords) end
        end
    end
end

-- (v0.2.68, combat-plan.md piece 14, stage G4) A deed that mends: you killed a zombie
-- that was after them, and they can see you. The game says when a zombie dies and who
-- struck it last (OnZombieDead, getAttackedBy).
-- Call rate: once per zombie death: one pass over the bodies out, and for those who
-- hold something against the killer and see them, one question ("was it after them").
function RT.deedSaved(id, rec, st, player)
    local who = Grudge.key(player)
    -- (v0.2.109) what it does not mend counts for you
    local _, off = HN.Bond.deed(rec, who, "saved", "you", RT.bodies[id], st)
    local left = Grudge.level(rec, who)
    if off <= 0 then return false end
    HN.log(Store.fullName(rec) .. " thinks a little better of you: you killed a zombie that was after them (" ..
        (left > 0 and (Grudge.word(left) .. " held against you still, " .. HN.round(left)) or "nothing held against you now") .. ")")
    return true
end
RT.BESIDE_R = 8 -- (v0.2.109) a zombie they know of this near: they were in it together
function RT.onZombieDead(z)
    if z == nil then return end
    local killer = z:getAttackedBy()
    if killer == nil then return end
    local yours, kid = instanceof(killer, "IsoPlayer"), nil
    for id, body in pairs(RT.bodies) do
        if body == z then return end -- (one of ours: not a zombie killed for anyone)
        if body == killer then kid = id end
    end
    if not yours and kid == nil then return end
    local who = yours and Grudge.key(killer) or kid -- (v0.2.109: or another survivor)
    local now = HN.now()
    for id, body in pairs(RT.bodies) do
        local rec, st = Store.get(id), RT.walkState(id)
        local sees = false
        if rec ~= nil and st ~= nil and id ~= kid and not st.asleep then
            if yours then sees = st.seesPlayer == true else sees = HN.Meet.sees(st, kid, now) end
        end
        if sees then
            local after = false
            pcall(function() after = Fight.onto(z, body, id) end)
            if after then
                if yours then RT.deedSaved(id, rec, st, killer) else HN.Bond.deed(rec, who, "saved", Store.fullName(Store.get(kid)), body, st) end
            elseif Goals.zombieNear(st, now, body:getX(), body:getY(), RT.BESIDE_R) then
                HN.Bond.deed(rec, who, "beside", yours and "you" or "them", body, st) -- (a fight both were in)
            end
        end
    end
end
Events.OnZombieDead.Add(function(z) HN.tryOnce("rt.zombieDead", RT.onZombieDead, z) end)

-- (v0.2.54) Hit trace: for RT.TRACE_MS after a blow or push of yours lands on a
-- survivor, the console gets a line each time what their body is doing changes (the
-- game's animation state and its own state, its hit reaction, stagger, knock-down and
-- bump flags, on the floor or not, and our own flinch switches). Joe reported zombie
-- moves on a push and nothing on a hit while down; reading the game's code did not
-- find them, so this asks the game. Call rate: nothing unless you hit a survivor; then
-- one read of that one body each time the mod's test timers are looked at
-- (RT.TIMERS_MS), for 2.5 s.
RT.TRACE_MS = 2500
local traces = {}
local traceOn = false -- a look is already booked for the next tick
local function traceRead(body, st)
    local s = "?"
    pcall(function()
        s = tostring(body:getCurrentActionContextStateName()) .. " / " .. tostring(body:getCurrentStateName())
            .. "; reaction \"" .. tostring(body:getHitReaction()) .. "\""
            .. (body:isStaggerBack() and "; stagger" or "") .. (body:isKnockedDown() and "; knocked down" or "")
            .. (body:isBumped() and "; bumped" or "") .. (body:isOnFloor() and "; on the floor" or "")
            .. (body:getVariableBoolean("HNHit") and "; our flinch" or "") .. (body:getVariableBoolean("HNHitBehind") and "; our flinch from behind" or "")
            .. (st ~= nil and st.down ~= nil and ("; down (" .. tostring(st.down.phase) .. ")") or "")
    end)
    return s
end
local function traceStep()
    local now, any = HN.now(), false
    for id, t in pairs(traces) do
        local body = RT.bodies[id]
        if body == nil or now - t.t0 > RT.TRACE_MS then
            HN.log("HIT TRACE " .. t.name .. ": end")
            traces[id] = nil
        else
            local s = traceRead(body, RT.walkState(id))
            if s ~= t.last then
                t.last = s
                HN.log("HIT TRACE " .. t.name .. " +" .. HN.round(now - t.t0) .. " ms: " .. s)
            end
            any = true
        end
    end
    traceOn = any
    if any then RT.after(0.02, traceStep) end
end
function RT.traceHit(id, rec, body, st, what)
    if RT.struckDry or RT.noTrace then return end -- (not the tests' own blows)
    local s = traceRead(body, st)
    traces[id] = { t0 = HN.now(), name = Store.fullName(rec), last = s }
    HN.log("HIT TRACE " .. Store.fullName(rec) .. ": " .. what .. ". Before: " .. s)
    if not traceOn then
        traceOn = true
        RT.after(0.02, traceStep)
    end
end

-- (v0.1.133) Someone hits a survivor with a weapon (the game's OnWeaponHitCharacter,
-- which fires for every hit on every character): if the one hit is one of ours, the
-- game's player-vs-player wound (Health.weaponWound), the flinch, and maybe death.
-- The body itself takes nothing (it is set to take no damage): the record does.
-- Call rate: once per weapon hit, a look through the few bodies out.
function RT.onWeaponHit(wielder, target, weapon, damage)
    if target == nil or weapon == nil then return end
    local id = nil
    for bid, b in pairs(RT.bodies) do
        if b == target then id = bid break end
    end
    if id == nil then return end
    local rec, st = Store.get(id), RT.walkState(id)
    if rec == nil or st == nil then return end
    -- (v0.2.51, combat-plan.md piece 7, stage H2) The hit is ours from here. The game
    -- would go on to treat the body as the zombie it is built on: its zombie hit
    -- reaction or stagger, a knock-down as a zombie, you as its target, and 1 time in 30
    -- a crawler. This event fires before any of that, and the game checks one flag
    -- right after it (IsoGameCharacter.Hit: avoidDamage, then "return 0", and the flag
    -- clears itself): so the flag is set here, on every hit on one of ours.
    HN.tryOnce("rt.avoidHit", function() target:setAvoidDamage(true) end)
    RT.hitsStopped = (RT.hitsStopped or 0) + 1
    -- (v0.2.52, Joe: "when they get hit, they dont use human animations, they use zombie
    -- ones") Your swing also leaves a zombie's reaction on the body BEFORE this event:
    -- the game works out where the blow landed while it sums the damage
    -- (CombatManager.getHitDamage -> processHit -> setHitReaction("HeadLeft", ...), or a
    -- stagger when it finds no reaction), and that sends the body into the zombie's own
    -- hit states. Stopping the hit does not take it off. So a weapon's blow has it taken
    -- off here, and the reaction further down is ours alone. (v0.2.55: for a melee hit
    -- the game does this later, inside the part we stop, so there is nothing to take
    -- off; it stays for firearms. A push gets its stagger from us: Bump.stagger.)
    local shoved = false
    pcall(function() shoved = instanceof(wielder, "IsoPlayer") and wielder:isDoShove() == true end)
    local took = nil -- what the game had put on them, for the console
    do
        HN.tryOnce("rt.clearHit", function()
            local r = target:getHitReaction()
            if r ~= nil and r ~= "" then took = tostring(r) elseif target:isStaggerBack() then took = "a stagger" end
            target:setHitReaction("")
            target:setStaggerBack(false)
        end)
    end
    if RT.struckDry then return end -- (the Struck test's extra blows: only the stop above)
    local who = "someone"
    if wielder ~= nil and instanceof(wielder, "IsoPlayer") then who = "you" end
    local by = who ~= "you" and RT.idOf(wielder) or nil -- (v0.2.114)
    if by ~= nil and Store.get(by) ~= nil then who = Store.fullName(Store.get(by)) end
    if who == "you" then
        HN.tryOnce("rt.traceHit", RT.traceHit, id, rec, target, st, shoved and (st.down ~= nil and "a stomp of yours" or "a push of yours") or "a blow of yours")
    end
    local wasDown = st.down ~= nil
    if who == "you" and wielder:isDoShove() then
        -- (v0.1.135, Joe: "i cant stomp them while on the ground") a stomp on someone
        -- down: the game's own stomp damage (your Strength and shoes: the event's
        -- damage) as a blunt blow on a random part. A shove on someone standing: a flinch.
        if st.down ~= nil and target:isOnFloor() then
            local i = Health.hitPart()
            local w, sd = Health.weaponWound(rec, i, "blunt", damage or 0, damage or 0, 0, nil, nil, "being stomped by " .. who)
            if w ~= nil then
                HN.log(Store.fullName(rec) .. " is stomped on the " .. Health.PARTS[i].name .. " by " .. who .. ": " .. Health.WOUND_WORDS[w])
            end
            -- (v0.2.54) a stomp on someone down is an attack like any other
            HN.tryOnce("rt.struckBy", RT.struckBy, id, rec, target, wielder, w, sd, Health.PARTS[i].name, false, Store.get(id) == nil)
            return
        end
        -- (v0.2.55) a push sends them back a step. (v0.2.56) Your Strength against
        -- theirs says how likely and how far (Bump.pushForce); otherwise they stand
        -- their ground and only flinch.
        local strength, fitness = Bump.strengthOf(wielder), Bump.fitnessOf(wielder)
        -- (v0.2.61, stage H6) a push can put them on the floor: the game's rule for a
        -- shove on a person, with your build weighed against theirs (Bump.shoveDownChance).
        -- That is an attack, and is held against you; a push that only moves them is not.
        local fresh = st.shoulder == nil or HN.now() >= st.shoulder
        local behind = Bump.behind(target, wielder:getX(), wielder:getY())
        local floorIt = Bump.shoveDownChance(rec, st, strength, fitness, Bump.moodsOf(wielder), behind)
        if fresh and ZombRand(100) < floorIt then
            local how = "knockback"
            if behind then how = "knockfront" end
            HN.tryOnce("bump.shovedOver", Bump.fall, target, rec, st, how, "is shoved over by " .. who .. " (" .. HN.round(floorIt) .. " in 100)", "being shoved over by " .. who)
            if st.down ~= nil then
                HN.tryOnce("rt.struckBy", RT.struckBy, id, rec, target, wielder, nil, 0, nil, true, Store.get(id) == nil, "a shove that put them on the floor")
                return
            end
        end
        local force = Bump.pushForce(rec, st, strength, fitness)
        local sent = false
        local chance = Bump.pushChance(force)
        if chance >= 1 or ZombRand(100) < chance * 100 then
            sent = HN.tryOnce("bump.pushed", Bump.stagger, target, rec, st, wielder:getX(), wielder:getY(), force,
                "is pushed back by " .. who .. " (your strength and fitness against theirs: " .. HN.round(force * 100) .. " in 100)") == true
        end
        if not sent then
            if st.shoulder == nil or HN.now() >= st.shoulder then HN.log(Store.fullName(rec) .. " stands their ground against your push (they are the stronger: " .. HN.round(chance * 100) .. " in 100 to move them)") end
            HN.tryOnce("bump.hit", Bump.hit, target, rec, st, wielder:getX(), wielder:getY(), who, false)
        end
        return
    end
    if weapon:getType() == "BareHands" then return end
    local kind = "blade"
    if weapon:isAimedFirearm() then kind = "bullet"
    elseif weapon:isOfWeaponCategory(WeaponCategory.BLUNT) or weapon:isOfWeaponCategory(WeaponCategory.SMALL_BLUNT) then
        kind = "blunt"
        -- (v0.2.49) a smooth one bruises; an edged or spiked one can break the skin
        if not Health.breaksSkin(weapon:getType()) then kind = "bruise" end
    end
    local i = Health.hitPart()
    local defense = target:getBodyPartClothingDefense(i - 1, kind == "blade", kind == "bullet")
    local name = weapon:getDisplayName() or "a weapon"
    local w, wd = Health.weaponWound(rec, i, kind, weapon:getMinDamage(), weapon:getMaxDamage(), defense, nil, nil, "being hit by " .. who .. " with " .. name)
    local part = Health.PARTS[i].name
    RT.lastStruck = { id = id, w = w, part = part } -- (v0.2.51: for the Struck test)
    if w == nil then
        HN.log(Store.fullName(rec) .. " is hit in the " .. part .. " by " .. who .. ", but their clothes stop it")
    else
        HN.log(Store.fullName(rec) .. " is hit in the " .. part .. " by " .. who .. " with " .. name .. ": " .. Health.WOUND_WORDS[w])
    end
    if took ~= nil then HN.log("(the game's own zombie reaction was taken off them: " .. took .. ")") end
    if Store.get(id) ~= nil and wielder ~= nil then
        -- (v0.2.51) their reaction, by the rule for a player who is hit: a flinch, and
        -- on the wielder's critical hit a knock-down (back if it came from the front,
        -- forward from behind). The flinch has its own pause (Bump.HIT_MS) and nobody
        -- who is down is knocked again, so a run of blows cannot lock them in place.
        local crit = false
        pcall(function() crit = wielder:isCriticalHit() == true end)
        if crit and st.down == nil then
            local how = "knockback"
            if Bump.behind(target, wielder:getX(), wielder:getY()) then how = "knockfront" end
            HN.tryOnce("bump.struckFall", Bump.fall, target, rec, st, how, "is knocked down by a blow from " .. who, "being knocked down by " .. who)
        else
            -- (v0.2.55) a blow with weight behind it rocks them back a step; a light
            -- one makes them flinch. The game's own numbers for the weapon: whether it
            -- knocks back at all, and its push-back (a knife 0.01, a bat or hammer 0.5,
            -- a sledgehammer 1), used as the chance and as how far.
            local back, push = false, 0
            pcall(function()
                back = weapon:isKnockBackOnNoDeath() == true
                push = weapon:getPushBackMod()
            end)
            local rocked = false
            if back and push > 0 and ZombRand(100) < push * 100 then
                rocked = HN.tryOnce("bump.rocked", Bump.stagger, target, rec, st, wielder:getX(), wielder:getY(), math.min(1, push), "is rocked back by a blow from " .. who) == true
            end
            if not rocked then HN.tryOnce("bump.hit", Bump.hit, target, rec, st, wielder:getX(), wielder:getY(), who, false) end
        end
    end
    -- (v0.2.54) they, and whoever saw it, remember
    HN.tryOnce("rt.struckBy", RT.struckBy, id, rec, target, wielder, w, wd, part, not wasDown and st.down ~= nil, Store.get(id) == nil)
end
Events.OnWeaponHitCharacter.Add(function(wielder, target, weapon, damage)
    HN.tryOnce("rt.weaponHit", RT.onWeaponHit, wielder, target, weapon, damage)
end)

-- (on RT, not locals: with debug on the game can not read a file or a function with more than 200 locals, and this file was at 200)
function RT.jobCough(id, now)
    local body, rec, st = npc(id)
    if body == nil or Chase.holds(body) then return end
    Sound.cough(body, rec, st, now)
end

-- did they hear a new noise? One compare when nothing is new (see HN_Sound.lua).
-- Before sense.update: a survivor who turns toward a noise looks that way in the
-- same turn.
function RT.jobHear(id, now)
    local body, rec, st = npc(id)
    if body == nil or rec.ride ~= nil then return end -- (v0.3.42: in a car nobody goes to look, or creeps off)
    Sound.hear(body, rec, st, now)
end

-- do they see a player? (every 1 or 2 s per survivor, see HN_Sense.lua)
local function jobSight(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    Sense.update(body, rec, st, now, players)
end

-- walking: progress and stuck checks, plus the movement log in debug.
local function jobWalkProgress(id, now)
    local body, rec, st = npc(id)
    if body == nil or rec.goalX == nil then return end
    local t0 = getTimestampMs()
    Walk.progress(body, rec, st)
    if Move.on and st.move ~= nil then HN.tryOnce("move.check", Move.check, body, rec, st, now) end
    Move.timed(rec, getTimestampMs() - t0)
end

-- walk.step (every 1/4 game s, per survivor): a walking body opens doors ahead and
-- checks arrival.
local function jobWalkStep(id, now)
    local body = RT.bodies[id]
    if body == nil then return end
    local rec = Store.get(id)
    if rec ~= nil and rec.goalX ~= nil and Body.isAlive(body) then
        Walk.step(body, rec, RT.walkState(id))
    end
end

-- fight.react (v0.2.0, every 1/4 game s, per survivor): shove a zombie that is after
-- them and within arm's reach. One compare for a survivor who knows of no zombie
-- (see HN_Fight.lua). Not while a test holds them still.
local function jobFight(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    local held = Chase.holds(body)
    if not held then Fight.react(body, rec, st, now) end
    -- (v0.2.6) zombies on them bite (not the survivor of some other test)
    if not held or Fight.biteTest == id then Fight.bitten(body, rec, st, now) end
    -- (v0.2.65, piece 14, stage G1) the fight with a player: its own look at this rate
    if st.foe ~= nil then HN.tryOnce("defend.fightStep", Defend.fightStep, body, rec, st, now) end
    if not held then HN.tryOnce("feud.step", HN.Feud.step, body, rec, st, now) end -- (v0.2.114: with another survivor)
    -- (v0.2.70, piece 15) a reload or a rack under way
    if st.gun ~= nil then HN.tryOnce("gun.reloadStep", Gun.reloadStep, body, rec, st, now) end
    -- (v0.2.71, stage U4) the gun: draw it or not, and shoot. One table read and a
    -- compare for anyone with no gun (see HN_Gun.lua)
    if not held then HN.tryOnce("gun.think", Gun.think, body, rec, st, now) end
end

-- carry.step (v0.2.4, every game s per survivor): on their way to pick a thing up.
-- One compare for anyone who isn't (see HN_Carry.lua).
function RT.jobCarry(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    -- (v0.2.10) the best weapon they carry is in their hand: two compares unless what
    -- they carry changed (see HN_Fight.lua)
    HN.tryOnce("fight.arm", Fight.arm, body, rec)
    HN.tryOnce("bag.sync", HN.Bag.sync, body, rec, st) -- (v0.2.98: the bag on their back is seen; two compares)
    if Chase.holds(body) then return end
    Carry.step(body, rec, st, now)
    -- (v0.2.10) with nothing else to do they look over the floor round them for things
    -- they want: one compare for anyone walking, busy or asleep (see HN_Carry.lua)
    if st.fetch == nil and rec.goalX == nil and st.goal == nil and not st.asleep and st.treat == nil and not Goals.busy(st)
        and (st.scanAt == nil or now >= st.scanAt) then
        local free = not Goals.zombieNear(st, now, body:getX(), body:getY())
        HN.tryOnce("carry.look", Carry.look, body, rec, st, now, free)
    end
end

-- treat.step (v0.2.9, every 1/4 game s per survivor): bandaging a wound. One or two
-- compares for anyone unhurt or with nothing to bandage with (see HN_Treat.lua).
function RT.jobTreat(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    if rec.ride ~= nil then return Treat.step(body, rec, st, now) end -- (v0.3.42: in a car seat a wound can be bandaged; nothing that takes walking)
    if Chase.holds(body) then return end
    Treat.step(body, rec, st, now)
    HN.tryOnce("tend.step", HN.Tend.step, body, rec, st, now) -- (v0.2.112: somebody else's)
    if st.toYou ~= nil then HN.tryOnce("walkup.step", HN.WalkUp.step, body, rec, st, now) end -- (v0.2.119)
end

-- goals (every game s per survivor, after the walk check, see HN_Goals.lua): the
-- goal picker on news, and one pass of the goal in hand.
local function jobGoals(id, now)
    local body, rec, st = npc(id)
    if body == nil then return end
    if rec.ride ~= nil then -- (v0.3.42: in a car: only who they are with; HN_Ride looks to the rest)
        HN.tryOnce("party.step", HN.Party.step, body, rec, st, now)
        local p = getSpecificPlayer(0) -- (you sleep in the car: so do they, as well as one does in a seat)
        local naps = p ~= nil and p:isAsleep() == true
        if naps and not Needs.asleep(rec) then Needs.sleep(rec, Needs.BED.badBed, Needs.now()) elseif not naps and Needs.asleep(rec) then Needs.wake(rec, Needs.now()) end
        return
    end
    HN.tryOnce("party.step", HN.Party.step, body, rec, st, now) -- (v0.2.113: who they are with)
    HN.tryOnce("house.step", HN.House.step, body, rec, st, now) -- (v0.2.115: who they live with)
    if st.seesPlayer and rec.word ~= nil then HN.tryOnce("word.watch", HN.Word.watch, body, rec, st, now, getSpecificPlayer(0)) end -- (v0.2.118: a lie found out)
    HN.tryOnce("mood.tick", HN.Mood.tick, body, rec, st, now) -- (v0.2.121: how they feel; the sum once a game minute)
    HN.tryOnce("walkup.think", HN.WalkUp.think, body, rec, st, now) -- (v0.2.119: something to say to you)
    HN.tryOnce("chat.think", HN.Chat.think, body, rec, st, now) -- (v0.2.116: a few words with whoever is near)
    Goals.step(body, rec, st, now)
end

-- spawn (every game s, once): a body for one record in range, at most one a second.
local function jobSpawn(now)
    if pCount == 0 or RT.settling() then return end
    for id, rec in pairs(Store.records()) do
        if RT.bodies[id] == nil and (RT.retryAt[id] == nil or now >= RT.retryAt[id]) and not HN.Ride.noBody(rec) then
            local d2 = nearestPlayerD2(rec.x + 0.5, rec.y + 0.5)
            if d2 ~= nil and d2 <= SPAWN2 and RT.edgeDist(rec.x, rec.y) >= RT.EDGE_BUILD
                    and getCell():getGridSquare(rec.x, rec.y, rec.z) ~= nil then
                if RT.buildBody(rec, false) ~= nil then
                    HN.dlog(Store.fullName(rec) .. " back in range; body built at " .. rec.x .. "," .. rec.y)
                end
                return
            end
        end
    end
end

-- (v0.2.47) by the mod's own clock (HN.now), which runs with the game: faster on
-- fast-forward, standing still in a pause. They ran on real time, so on fast-forward a
-- test that says "one look every 1/4 s" looked once in a second or two of game time and
-- missed what happened between (Joe's Kite test, Dec 22: 7 looks in 15 game seconds).
local function runTimers()
    local now = HN.now()
    for i = timerCount, 1, -1 do
        local t = timers[i]
        if now >= t.at then
            table.remove(timers, i)
            timerCount = timerCount - 1
            HN.tryOnce("rt.timer", t.fn)
        end
    end
end

-- A delay for tests, in game seconds (v0.2.47: the mod's clock; see runTimers).
-- Allocates one small table per call (tests only).
function RT.after(seconds, fn)
    timerCount = timerCount + 1
    timers[timerCount] = { at = HN.now() + seconds * 1000, fn = fn }
end

-- The rest of the jobs (once for all). Each returns at once when no player is in
-- the world, as the old watchdog pass did.
local function jobMoveMinute(now)
    if pCount > 0 then Move.minute(now) end
end

-- hunger, thirst and tiredness: one clock read, then nothing unless a game minute
-- has passed (see HN_Needs.lua). One job for everyone, with a body or not: once a
-- minute it is one compare per survivor, so there is nothing to spread out.
local function jobNeeds(now)
    if pCount > 0 then Needs.minute() end
end

-- the chase and noise tests, only while one is running (debug commands). Their own
-- guards stay: a test step that fails once ends its test (HN_Chase, HN_Sound).
local function jobTests(now)
    if pCount == 0 then return end
    if Chase.test ~= nil then HN.tryOnce("chase.test", Chase.testStep, now) end
    if Sound.test ~= nil then HN.tryOnce("sound.test", Sound.testStep, now) end
end

-- the shared zombie scan and its line-check budget, only while a body is out
local function jobFleeScan(now)
    if pCount > 0 and Sound.on then Flee.scan() end
end

-- zombies that follow survivors: one compare when none do (see HN_Chase.lua)
local function jobChaseUpdate(now)
    if pCount > 0 then Chase.update(now, RT.bodies, RT.walk) end
end

-- room-and-door map: a few rooms a step, only while a building waits to be built
local function jobRouteMap(now)
    if RouteMap.busy() then RouteMap.update() end
end

function RT.jobSweep(now) RT.sweep() end

function RT.jobTimers(now)
    if timerCount > 0 then runTimers() end
end

---------------------------------------------------------------------------
-- Jobs: registered once, at load. The order matters: per-survivor jobs with the
-- same rate run in this order for each survivor, and jobs due in the same frame
-- run in this order (the old pass order: walking, the map, the shared reads, each
-- survivor's turn, new bodies, the sweep, test timers).
---------------------------------------------------------------------------
Sched.members = function() return RT.bodies end
Sched.everyone = function() return Store.records() end

local function job(name, every, clock, perNpc, fn, why, extra)
    local spec = { name = name, every = every, clock = clock, perNpc = perNpc, fn = fn, why = why }
    if clock == "game" then spec.minRealMs = RT.FAST_CAP_MS end
    if extra ~= nil then
        for k, v in pairs(extra) do spec[k] = v end
    end
    Sched:add(spec)
end

job("walk.step", RT.STEP_MS, "game", true, jobWalkStep, "walking bodies open doors ahead and check arrival")
job("fight.react", RT.STEP_MS, "game", true, jobFight, "shoves a zombie that is on them")
function RT.ghosts(now) -- (v0.3.10)
    local p = getSpecificPlayer(0)
    if p == nil then return end
    HN.tryOnce("ghost.look", HN.Ghost.look, p:getX(), p:getY(), math.floor(p:getZ()), now)
    HN.tryOnce("work.step", HN.Work.step, now)
end
job("talk.step", RT.STEP_MS, "game", false, function(now) HN.Talk.step(now) HN.Signs.step(now) HN.tryOnce("party.trail", HN.Party.trail, now) HN.tryOnce("form.step", HN.Form.step, now) HN.tryOnce("form.drive", HN.Form.drive, now) HN.tryOnce("way.step", HN.Way.step, now) HN.tryOnce("ride.carry", HN.Ride.carry) HN.tryOnce("drive.look", HN.Drive.look, now) HN.tryOnce("order.step", HN.Order.step, now) HN.tryOnce("stand.step", HN.Stand.step, now) HN.tryOnce("rally.step", HN.Rally.step, now) HN.tryOnce("read.step", HN.Read.step, now) if HN.Store.houseCount("plan") > 0 or #(HN.Ghost.near or {}) > 0 then RT.ghosts(now) end HN.tryOnce("chat.step", HN.Chat.step, now) if HN.YouKnow ~= nil then HN.YouKnow.step(now) end end, "someone being talked to: do they stay?") -- (v0.2.105)
job("ride.watch", 1000, "game", false, function(now) HN.tryOnce("ride.watch", HN.Ride.watch, now) HN.tryOnce("car.step", HN.Car.step) end, "people riding in a car: is it time to get out") -- (v0.3.42: one empty table with nobody riding)
job("zone.step", 1000, "game", false, function(now) HN.Zone.step(now) end, "the people of a base: the alarm, their beds, what is to be done") -- (v0.3.32)
job("deal.step", 1000, "game", false, function(now) if HN.Deal ~= nil then HN.Deal.step(now) end end, "your people who set out for another group, and what they bring back") -- (v0.3.40)
job("zone.pull", RT.STEP_MS, "game", false, function(now) HN.Zone.pull(now) end, "a body that is being dragged comes along") -- (v0.3.32: no work while nobody drags one)
job("settle.step", 1000, "game", false, function() HN.Settle.step(getSpecificPlayer(0)) HN.Setup.step(getSpecificPlayer(0)) end, "the homes of others: the next thing they build; and what your people plan for yours (v0.3.42)") -- (v0.3.11)
job("meet.look", RT.STEP_MS, "game", false, function(now) HN.Meet.step(now) end, "who sees whom among the survivors, a few pairs at a time") -- (v0.2.106)
job("treat.step", RT.STEP_MS, "game", true, RT.jobTreat, "bandages a wound with what they carry")
job("routemap.update", RT.STEP_MS, "game", false, jobRouteMap, "builds waiting room-and-door maps, a few rooms at a time")
job("players", RT.WATCH_MS, "game", false, jobPlayers, "where the players are; is any body out")
job("move.minute", RT.WATCH_MS, "game", false, jobMoveMinute, "movement log line once a minute (debug)")
job("needs.minute", RT.WATCH_MS, "game", false, jobNeeds, "hunger, thirst, tiredness: work only once a game minute")
job("debug tests", RT.WATCH_MS, "game", false, jobTests, "chase and noise tests, only while one runs")
job("flee.scan", RT.WATCH_MS, "game", false, jobFleeScan, "zombie positions for everyone, line-check budget")
job("chase.update", RT.WATCH_MS, "game", false, jobChaseUpdate, "zombies that follow survivors")
job("body", RT.WATCH_MS, "game", true, jobBody, "body still there and in range; saves the tile")
job("flee.update", RT.WATCH_MS, "game", true, jobFlee, "sees zombies, panics, leaves")
job("chase.notice", RT.WATCH_MS, "game", true, RT.jobChaseNotice, "do zombies notice them")
job("sound.steps", RT.WATCH_MS, "game", true, jobSteps, "footstep noise; learning and breath ride on it")
job("sound.zombies", RT.WATCH_MS, "game", true, jobHearZombies, "hears zombies it can't see")
job("sound.cough", RT.WATCH_MS, "game", true, RT.jobCough, "coughs and sneezes")
job("voice.breath", RT.WATCH_MS, "game", true, RT.jobBreath, "breathing aloud, heavier when out of breath, scared or tired")
RT.paceNow = jobMove -- (v0.3.3: at once, for somebody keeping pace)
job("health.move", RT.WATCH_MS, "game", true, jobMove, "wounds make them limp and slow, as a player's do")
job("sound.hear", RT.WATCH_MS, "game", true, RT.jobHear, "hears noises")
job("sense.update", RT.WATCH_MS, "game", true, jobSight, "sees players")
job("walk.progress", RT.WATCH_MS, "game", true, jobWalkProgress, "walking progress and stuck checks")
job("carry.step", RT.WATCH_MS, "game", true, RT.jobCarry, "on their way to pick a thing up")
job("goals.step", RT.WATCH_MS, "game", true, jobGoals, "what to do when nothing chases them: a drink, a meal, sleep")
-- (v0.3.3, Joe: "They were zombies that took a minute or two to go back to NPC and it was glitchy when
-- they came back") Whoever a crash left standing about is taken away before you see them: for the
-- first two minutes of a world the sweep runs every second and not every ten, from the first one on.
RT.FIRST_MS = 120000
job("rt.firstSweep", 1000, "real", false, function()
    if RT.startedAt == nil or getTimestampMs() - RT.startedAt > RT.FIRST_MS then return end
    if HN.Left.found ~= nil or Store.count() > 0 then RT.sweep() end
end, "just after loading: nobody stands about as a zombie")
job("spawn", RT.WATCH_MS, "game", false, jobSpawn, "builds at most one body in range")
job("rt.sweep", RT.SWEEP_MS, "game", false, RT.jobSweep, "removes stray tagged bodies and dressed-up zombies",
    { minRealMs = 1000, first = Sched.PACE_MS + 9 * RT.WATCH_MS })
job("rt.timers", RT.TIMERS_MS, "real", false, RT.jobTimers, "test timers, only while one waits")
-- (v0.1.107) far survivors eat, drink and sleep on paper: once a game hour each,
-- queued at the hour mark and worked through under the budget (see HN_Paper.lua)
-- (v0.3.47: by the real clock, with as many turns as the game's own clock has given since: four a game second, as ever, but on
-- fast forward up to fifty a real second. The mod's clock moves ten times a second then, and ten turns were all there
-- were for everybody: with hundreds of people more set out for food than ever got to search a house.)
job("paper.work", Paper.WORK_REAL_MS, "real", false, function() Paper.workTurn(HN.now()) end, "far survivors going through a house, two cupboards at a time: four times a game second") -- (v0.2.103)
Sched:onClock("hour", "paper.hour", function(id) Paper.onHour(id) end, true)
job("weather.minute", RT.WATCH_MS, "game", false, function() HN.Weather.minute() end, "cold, heat, rain: work only once a game minute")
Sched:onClock("hour", "weather.hour", function(id) HN.Weather.paper(id) end, true)
Sched:onClock("hour", "farm.hour", function(id) HN.Farm.paper(id) end, true)
Sched:onClock("hour", "settle.hour", function(id) HN.Settle.hour(HN.Store.get(id)) end, true) -- (v0.3.11)
Sched:onClock("hour", "settle.tidy", function() HN.Settle.tidy() end, false)
Sched:onClock("hour", "feud.base", function() HN.Feud.yourHour(getSpecificPlayer(0)) end, false) -- (v0.3.5: which house is your base; one square, one table)

-- The one OnTick hook in the mod: the scheduler's frame (see HN_Sched.lua for its
-- cost). If the scheduler itself breaks (not a job: jobs are guarded one by one),
-- the hook is taken off with one line.
local function onTick()
    -- (v0.1.120) runners bumping into people and walls: must be every frame to catch the
    -- touch; next to nothing when nobody runs (see HN_Bump.lua)
    HN.tryOnce("bump.tick", Bump.onTick)
    -- (v0.2.0) a swing in the air: its moment of impact is one frame of the move. One
    -- compare when nobody is swinging (see HN_Fight.lua)
    HN.tryOnce("fight.tick", Fight.onTick)
    local ok, err = pcall(Sched.frame, Sched)
    if not ok then
        HN.disabled["rt.brain"] = true
        HN.log("rt.brain failed, disabled for this session: " .. tostring(err))
        Events.OnTick.Remove(onTick)
        HN.log("brain loop stopped after an error (see the line above)")
    end
end

local function onSave()
    if not RT.active then return end
    local n = 0
    for id, _ in pairs(RT.bodies) do n = n + 1 end
    -- parkBody sets entries to nil; collect ids first so the table is not changed
    -- while pairs walks it.
    local ids = {}
    for id, _ in pairs(RT.bodies) do ids[#ids + 1] = id end
    for i = 1, #ids do parkBody(ids[i], Store.get(ids[i])) end
    HN.tryOnce("left.saved", HN.Left.saved) -- (v0.3.3)
    HN.log("save: removed " .. n .. " bodies before saving; " .. Store.count() .. " people saved (schema " ..
        tostring(Store.schema()) .. ")")
end

local function onPostSave()
    if not RT.active then return end
    HN.dlog("save done; bodies come back within a second")
end

local storeTried = false
local function onInitGlobalModData(isNewGame)
    storeTried = true
    if Store.load() then
        HN.log("save root loaded: " .. Store.count() .. " people (schema " .. tostring(Store.schema()) .. ")")
    end
end

local function onGameStart()
    HN.tryOnce("left.load", HN.Left.load) -- (v0.3.3)
    RT.startedAt = getTimestampMs()
    Chase.reset()
    Sound.resetAll()
    HN.clockReset()
    Sched:reset()
    HN.readSettings()
    if not storeTried then onInitGlobalModData(false) end
    if not HN.enabled then
        HN.log("off in this world's sandbox settings")
        return
    end
    if not HN.isSinglePlayer() then
        HN.log("Bootstrap 1 is single player only; NPCs are off in " .. HN.modeName())
        return
    end
    if not Store.ready() then
        HN.log("save root not usable; NPCs are off")
        return
    end
    RT.active = true
    RT.startMs = getTimestampMs()
    Move.set(HN.debug)
    Move.minuteAt = nil
    RouteMap.reset()
    Skills.reset()
    Needs.reset()
    HN.Weather.reset()
    Goals.reset()
    Block.reset()
    Bump.reset()
    HN.Talk.reset()
    HN.Meet.reset()
    HN.Stance.reset()
    HN.Signs.reset()
    HN.Party.reset()
    HN.Pace.reset()
    HN.Turns.reset()
    HN.Form.reset()
    HN.Way.reset() HN.Pass.reset()
    HN.Order.reset()
    HN.Ghost.reset() HN.Work.reset() HN.Zone.reset() HN.Setup.reset() if HN.Deal ~= nil then HN.Deal.reset() end HN.Settle.reset()
    HN.Role.reset()
    HN.Stand.reset()
    HN.Back.reset() HN.Rally.reset() HN.Lure.reset() HN.Cover.reset() HN.Skirmish.reset() HN.Read.reset()
    HN.House.reset()
    HN.Chat.reset()
    HN.Flow.reset()
    HN.WalkUp.reset()
    HN.tryOnce("skills.readList", Skills.readList)
    HN.tryOnce("traits.readLists", Traits.readLists)
    -- survivors made before v0.1.58 have no profession yet: made once, now
    local made = 0
    for _, rec in pairs(Store.records()) do
        if rec.prof == nil and HN.tryOnce("traits.makePerson", Traits.makePerson, rec) then made = made + 1 end
    end
    for _, rec in pairs(Store.records()) do if rec.ride ~= nil then HN.Ride.on[rec.id] = true end HN.tryOnce("traits.more", Traits.morePersonality, rec) end -- (v0.2.107: four numbers that came later)
    if made > 0 then HN.log(made .. " survivors from an older version got a profession, traits and a personality") end
    RT.guard = { wasOpen = false, wasArrived = nil, untilMs = 0 }
    Events.OnTick.Add(onTick)
    HN.log("running (" .. HN.modeName() .. ", debug tools " .. tostring(HN.debug) .. ")")
end

Events.OnInitGlobalModData.Add(onInitGlobalModData)
Events.OnGameStart.Add(onGameStart)
-- (v0.2.124) somebody's state changed: see Chase.onState for the crash it prevents, and its cost
Events.OnAIStateChange.Add(function(who, state) HN.tryOnce("chase.state", Chase.onState, who, state) end)
Events.OnSave.Add(onSave)
Events.OnPostSave.Add(onPostSave)

---------------------------------------------------------------------------
-- Commands (debug menu and Lua console). All run on demand only.
---------------------------------------------------------------------------

local function needActive()
    if RT.active then return true end
    HN.log("not running in this world (needs single player, Survivors on, and a usable save root)")
    return false
end

function RT.say(player, text)
    HN.log(text)
    if player ~= nil and HaloTextHelper ~= nil then
        HN.tryOnce("rt.halo", function() HaloTextHelper.addText(player, text) end)
    end
end

-- A new person standing on a square: who they are, then their body. While the Spawn
-- Selector settles there is no body yet (it is built then). Returns rec, body, or
-- nil when the body could not be built. On command only (spawn button, all checks).
function RT.newPerson(sq)
    local rec = { id = Store.newId() }
    Look.newLook(rec)
    Look.newName(rec)
    HN.tryOnce("traits.makePerson", Traits.makePerson, rec)
    rec.x, rec.y, rec.z = sq:getX(), sq:getY(), sq:getZ()
    rec.born = math.floor(getGameTime():getWorldAgeHours())
    HN.tryOnce("needs.ensure", Needs.ensure, rec) -- hunger, thirst, tiredness at 0, like a new player
    local body = nil
    if not RT.settling() then
        body = RT.buildBody(rec, true)
        if body == nil then return nil end
    end
    Store.add(rec)
    return rec, body
end

-- (v0.2.86) A new survivor dist tiles from the player down a straight row of open
-- ground (the eight ways are tried in turn), turned to face the player, and sent
-- nowhere: for the self-run, whose tests need a survivor who sees the player from a
-- set distance. Returns rec, or nil with no open row. On command only.
function RT.spawnInSight(player, dist)
    if not needActive() then return nil end
    player = player or getSpecificPlayer(0)
    if player == nil or RT.settling() then return nil end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local from, open = player:getCurrentSquare(), true
                for i = 1, dist do
                    local sq = open and getCell():getGridSquare(px + dx * i, py + dy * i, pz) or nil
                    if sq == nil or not sq:isFree(false) or from:isBlockedTo(sq) then open = false else from = sq end
                end
                if open then
                    local rec, body = RT.newPerson(from)
                    if rec == nil then return nil end
                    HN.tryOnce("stance.standBy", HN.Stance.standBy, body, rec, RT.walkState(rec.id)) -- (v0.2.108: a test wants them there, not moving off)
                    if body ~= nil then HN.tryOnce("rt.sightFace", function() body:faceLocationF(player:getX(), player:getY()) end) end
                    RT.say(player, "Spawned " .. Store.fullName(rec) .. " " .. dist .. " tiles off, facing you")
                    return rec
                end
            end
        end
    end
    RT.say(player, "Human Nature: no open row of " .. dist .. " tiles any way from you")
    return nil
end

-- Spawn one survivor 2-4 tiles from the player and send them through the nearest
-- closed door within 8 tiles, or to a spot 4-6 tiles away if there is no door.
function RT.spawnNear(player)
    if not needActive() then return nil end
    player = player or getSpecificPlayer(0)
    if player == nil then return nil end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sq = Body.findFreeSquare(x, y, z, 2, 4)
    if sq == nil then
        RT.say(player, "Human Nature: no free spot 2-4 tiles away")
        return nil
    end
    local rec, body = RT.newPerson(sq)
    if rec == nil then return nil end
    local st = RT.walkState(rec.id)
    local gx, gy, dx, dy, nx, ny = Walk.findDoorRoute(rec.x, rec.y, rec.z, 8)
    local route
    if gx ~= nil then
        route = "to " .. gx .. "," .. gy .. ", the far side of the door at " .. dx .. "," .. dy
    else
        local g = Body.findFreeSquare(rec.x, rec.y, rec.z, 4, 6)
        if g ~= nil then
            gx, gy = g:getX(), g:getY()
            route = "to " .. gx .. "," .. gy .. " (no closed door within 8 tiles; spawn next to a house to test doors)"
        end
    end
    if gx ~= nil then
        if body ~= nil then
            -- (v0.1.86, Joe's log: the stop that used to be handed over here was the
            -- near side of the nearest shut door, which was a door inside the house;
            -- the survivor outside walked at the locked front door instead) Only the
            -- goal now: how to get there is the survivor's own plan, as for any walk.
            Walk.go(body, rec, st, gx, gy, rec.z, nil, nil, "spawn")
        else
            Walk.setGoal(rec, gx, gy, rec.z) -- issued when the body is built
        end
    end
    local sex = "man"
    if rec.female then sex = "woman" end
    if body == nil then
        RT.say(player, Store.fullName(rec) .. " will appear in " .. RT.settleLeft() .. " s")
        HN.log("Spawn Selector is clearing zombies near your new spawn; " .. Store.fullName(rec) ..
            "'s body is built in " .. RT.settleLeft() .. " s")
    else
        RT.say(player, "Spawned " .. Store.fullName(rec))
    end
    HN.log("spawned " .. Store.fullName(rec) .. " (" .. rec.id .. ", " .. sex .. ", " .. tostring(rec.outfit) ..
        ", " .. tostring(rec.skin) .. ") at " .. rec.x .. "," .. rec.y .. "," .. rec.z .. "; walking " ..
        tostring(route))
    return rec
end

RT.testPick = nil -- (v0.2.86) the self-run's placed survivor: the tests take this one while their body stands
-- (v0.2.97) Whoever a button of the test window picks leaves off stocking up and stands by
-- for three minutes, or every test would find them out shopping. keep = true: only looked at.
function RT.standBy(id, keep)
    if id ~= nil and not keep and HN.Stock ~= nil and HN.Stock.ON then
        HN.tryOnce("stock.standBy", HN.Stock.standBy, Store.get(id), RT.walkState(id), RT.bodies[id])
    end
    if id ~= nil and not keep then HN.tryOnce("stance.standBy", HN.Stance.standBy, RT.bodies[id], Store.get(id), RT.walkState(id)) end -- (v0.2.107)
    return id
end
function RT.nearestRecordWithBody(x, y, keep)
    if RT.testPick ~= nil and RT.bodies[RT.testPick] ~= nil and Body.isAlive(RT.bodies[RT.testPick]) then return RT.standBy(RT.testPick, keep) end
    local best, bestD2 = nil, nil
    for id, body in pairs(RT.bodies) do
        if Body.isAlive(body) then
            local d2 = HN.dist2(body:getX(), body:getY(), x, y)
            if bestD2 == nil or d2 < bestD2 then best, bestD2 = id, d2 end
        end
    end
    return RT.standBy(best, keep)
end

function RT.walkTo(x, y, z, player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    local id = RT.nearestRecordWithBody(x, y)
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local rec = Store.get(id)
    -- a new order: whatever they were going back to after a scare is forgotten
    Sound.newOrder(RT.bodies[id], RT.walkState(id))
    Walk.goPlanned(RT.bodies[id], rec, RT.walkState(id), x, y, z)
    RT.say(player, Store.fullName(rec) .. " is walking to " .. math.floor(x) .. "," .. math.floor(y))
end

function RT.list()
    if not Store.ready() then
        HN.log("no save root loaded")
        return
    end
    HN.log("people: " .. Store.count() .. " (schema " .. tostring(Store.schema()) .. ")")
    for id, rec in pairs(Store.records()) do
        local goal = "none"
        if rec.goalX ~= nil then goal = rec.goalX .. "," .. rec.goalY end
        local hasBody = "no"
        if RT.bodies[id] ~= nil then hasBody = "yes" end
        local sex = "man"
        if rec.female then sex = "woman" end
        HN.log("  " .. id .. "  " .. Store.fullName(rec) .. ", " .. sex .. ", " .. tostring(rec.outfit) ..
            ", outfit id " .. tostring(rec.outfitId) .. ", skin " .. tostring(rec.skin) ..
            ", hair " .. tostring(rec.hair) .. ", at " .. rec.x .. "," .. rec.y .. "," .. rec.z ..
            ", goal " .. goal .. ", body " .. hasBody)
    end
end

function RT.removeAll()
    if not Store.ready() then return end
    local ids = {}
    for id, _ in pairs(Store.records()) do ids[#ids + 1] = id end
    for i = 1, #ids do
        parkBody(ids[i], nil)
        Store.remove(ids[i])
        RT.walk[ids[i]] = nil
        Skills.forget(ids[i])
        Needs.forget(ids[i])
        RT.retryAt[ids[i]] = nil
        RT.backoff[ids[i]] = nil
    end
    HN.log("removed all " .. #ids .. " people and their bodies")
end

-- Bootstrap 2 test routes (on command only): send the survivor nearest the player
-- over the nearest low fence, through the nearest window, or to the next floor.
function RT.routeTest(kind, player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local rec, body = Store.get(id), RT.bodies[id]
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    local st = RT.walkState(id)
    if kind == "stairs" then
        local gx, gy, gz, sx, sy = Walk.findStairsGoal(x, y, z, 15)
        if gx == nil then
            RT.say(player, "Human Nature: no stairs within 15 tiles of " .. Store.fullName(rec))
            return
        end
        Walk.go(body, rec, st, gx, gy, gz, nil, nil, "stairs test")
        RT.say(player, Store.fullName(rec) .. " takes the stairs")
        HN.log(Store.fullName(rec) .. " takes the stairs at " .. sx .. "," .. sy .. " to " .. gx .. "," .. gy .. "," .. gz)
        return
    end
    local gx, gy, cx, cy, nx, ny = Walk.findEdgeRoute(kind, x, y, z, 10)
    if gx == nil then
        RT.say(player, "Human Nature: no " .. kind .. " within 10 tiles of " .. Store.fullName(rec))
        return
    end
    if kind == "window" then
        Walk.go(body, rec, st, gx, gy, z, nx, ny, "window test") -- open it at the near side, then climb
    else
        Walk.go(body, rec, st, gx, gy, z, nil, nil, "fence test")       -- the body climbs a low fence by itself
    end
    RT.say(player, Store.fullName(rec) .. " heads over the " .. kind)
    HN.log(Store.fullName(rec) .. " heads over the " .. kind .. " between " .. nx .. "," .. ny .. " and " ..
        cx .. "," .. cy .. " to " .. gx .. "," .. gy)
end

-- Flee test (test world: makes one real, hostile zombie 4 tiles from the survivor
-- nearest the player).
function RT.fleeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local body = RT.bodies[id]
    local sq = Body.findFreeSquare(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), 3, 5)
    if sq == nil then
        RT.say(player, "Human Nature: no free spot near the survivor for a zombie")
        return
    end
    local z = HN.tryOnce("rt.fleeZombie", function()
        return createZombie(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ(), nil, 0, IsoDirections.S)
    end)
    if z ~= nil then
        RT.say(player, "Zombie made next to " .. Store.fullName(Store.get(id)))
        HN.log("flee test: made a zombie at " .. sq:getX() .. "," .. sq:getY() .. " near " .. Store.fullName(Store.get(id)))
        -- v0.1.63: 4 s later, say what the survivor made of it and why (Joe's test: a
        -- survivor stared at a zombie and the console said nothing). On command only.
        RT.after(4, function() RT.fleeReport(id, z, player) end)
    end
end

-- The flee test's answer: does the survivor know of the zombie, and if not, which
-- of their rules stopped them (distance against how far they see here, facing,
-- line of sight). Once per flee test; about 6 game calls.
function RT.fleeReport(id, z, player)
    local body, rec = RT.bodies[id], Store.get(id)
    if body == nil or rec == nil then
        HN.log("flee test: the survivor's body is gone")
        return
    end
    local name = Store.fullName(rec)
    if z:isDead() then
        HN.log("flee test: the zombie is dead or gone")
        return
    end
    local st = RT.walkState(id)
    local bx, by = body:getX(), body:getY()
    local x, y, zz = z:getX(), z:getY(), math.floor(z:getZ())
    local dx, dy = x - bx, y - by
    local d = math.sqrt(dx * dx + dy * dy)
    Sense.setEyes(rec) -- (their own eyes: Eagle Eyed, Night Vision)
    local range = Sense.spotRange(z, x, y, zz, HN.now())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local side = Flee.inFront(dx, dy, fx, fy, Sense.eyeExtra)
    local facing = "behind them"
    if side == 2 then facing = "in front" elseif side == 1 then facing = "at the edge of their view" end
    local clear = body:CanSee(z)
    local knows = st.zAware == true
    local floors = "same floor"
    if zz ~= math.floor(body:getZ()) then floors = "another floor" end
    local why = "knows of it"
    if not knows then
        if floors ~= "same floor" then why = "it is on another floor"
        elseif not clear then why = "something solid is between them"
        elseif d > range then why = "too dark or thick weather to see it that far"
        elseif side == 0 then why = "it is behind them (they look all round every " .. math.floor(Flee.ROUND_MS / 1000) .. " s)"
        else why = "unknown: their rules say they should see it" end
    end
    HN.log("flee test: after 4 s " .. name .. " " .. (knows and "KNOWS of the zombie" or "does NOT know of the zombie") ..
        ", fleeing " .. tostring(st.fleeing == true) .. "; it is " .. HN.round(d) .. " tiles away, " .. facing .. ", " ..
        floors .. ", line clear " .. tostring(clear) .. "; here they can see an unlit zombie at " .. HN.round(range) ..
        " tiles (daylight " .. HN.round(Sense.light * 100) .. " in 100, indoors " .. HN.round(Sense.lightIn * 100) ..
        ", weather " .. HN.round(Sense.weather * 100) .. "); why: " .. why)
    RT.say(player, "Flee test: " .. name .. (knows and " knows of it" or " doesn't know of it: " .. why))
end

-- Escape test (v0.1.89, flee-plan.md stage 2; Joe, Dec 19: "these tests are getting
-- harder"). One press: makes RT.ESCAPE_ZOMBIES real zombies RT.ESCAPE_DIST tiles from
-- the survivor nearest the player, on the side away from the nearest house (so there
-- is somewhere to get out of sight), turns the survivor to see them, and watches.
-- PASS: every zombie that came after them has given up on them (v0.1.92, Joe's
-- test: she got away and all three zombies forgot her, but the test said FAIL
-- because she could still see them far off and so never went quiet). Whether they
-- went quiet is said either way. NOT RUN when the zombies never came after them.
-- FAIL: zombies still on them at the end, or they never fled. The zombies are
-- removed at the end. Real zombies hunt players too,
-- so stand well back or use the Invisible cheat.
-- Call rate: on command only. Finding the house: at most 31 x 31 squares read once.
-- Watching: one check every RT.ESCAPE_POLL_S s for at most RT.ESCAPE_S s (a few table
-- reads and 2 calls per zombie).
RT.ESCAPE_ZOMBIES = 3
RT.ESCAPE_DIST = 6
RT.ESCAPE_LOOK = 15     -- a house this close, in one of 8 directions
RT.ESCAPE_S = 45        -- longest watch
RT.ESCAPE_POLL_S = 3
local escape = nil      -- the running escape test

-- (v0.1.90 fix, Joe's test: "no house" in a street of houses) The nearest building
-- square: every square in rings round the body, nearest ring first, not 8 straight
-- lines (a house between two lines was missed). At most (2 x 15 + 1)^2 squares, once
-- per press. Returns the unit step toward it, its distance and the square, or nil.
local function nearestHouse(body)
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    local cell = getCell()
    for r = 2, RT.ESCAPE_LOOK do
        for dx = -r, r do
            for dy = -r, r do
                if dx == -r or dx == r or dy == -r or dy == r then
                    local sq = cell:getGridSquare(bx + dx, by + dy, bz)
                    if sq ~= nil and sq:getBuilding() ~= nil then
                        local len = math.sqrt(dx * dx + dy * dy)
                        return dx / len, dy / len, math.floor(len + 0.5), sq
                    end
                end
            end
        end
    end
    return nil
end

-- RT.ESCAPE_ZOMBIES real zombies RT.ESCAPE_DIST tiles from the body, on the side away
-- from (hx, hy). Returns the list, and the spot they stand round.
local function zombiesAway(body, hx, hy, id)
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    local cx, cy = math.floor(bx - hx * RT.ESCAPE_DIST + 0.5), math.floor(by - hy * RT.ESCAPE_DIST + 0.5)
    local made = {}
    for _ = 1, RT.ESCAPE_ZOMBIES do
        local sq = Body.findFreeSquare(cx, cy, bz, 0, 2)
        if sq ~= nil then
            local z = HN.tryOnce(id, function()
                return createZombie(sq:getX() + 0.5, sq:getY() + 0.5, bz, nil, 0, IsoDirections.S)
            end)
            if z ~= nil then made[#made + 1] = z end
        end
    end
    return made, cx, cy
end

local function removeZombies(made)
    local n = 0
    for i = #made, 1, -1 do
        local z = made[i]
        made[i] = nil
        HN.tryOnce("rt.testRemove", function()
            if not z:isDead() and z:getCurrentSquare() ~= nil then
                z:removeFromWorld()
                z:removeFromSquare()
                n = n + 1
            end
        end)
    end
    return n
end

local function escapeEnd(e, text)
    local n = removeZombies(e.made)
    escape = nil
    RT.say(e.player, text)
    HN.log("escape test: removed " .. n .. " test zombie(s)")
end

local function escapeStep()
    local e = escape
    if e == nil then return end
    local body = RT.bodies[e.id]
    if body == nil then
        escapeEnd(e, "ESCAPE TEST NOT RUN: " .. e.name .. "'s body went away")
        return
    end
    local st = RT.walkState(e.id)
    local t = (getTimestampMs() - e.start) / 1000
    if st.fleeing then e.fled = true end
    if st.fleeLost ~= nil and e.lostAt == nil then e.lostAt = t end
    local following, forPlayer = 0, 0
    for i = 1, #e.made do
        local z = e.made[i]
        if Chase.isChasing(z) then following = following + 1; e.chased = true end
        if z:getTarget() ~= nil then forPlayer = forPlayer + 1 end
    end
    -- got away: some followed them, none does now, and they have stopped fleeing
    if e.chased and following == 0 and e.shookAt == nil then e.shookAt = t end
    if following > 0 then e.shookAt = nil end
    local away = e.shookAt ~= nil and not st.fleeing
    local done = t >= RT.ESCAPE_S or away
    if not done then
        RT.after(RT.ESCAPE_POLL_S, escapeStep)
        return
    end
    local quiet = "; they went quiet after " .. (e.lostAt and math.floor(e.lostAt + 0.5) or 0) .. " s"
    if e.lostAt == nil then quiet = "; they never went quiet (they could still see a zombie, however far)" end
    local tail = "; zombies on them at the end: " .. following .. " of " .. #e.made
    if forPlayer > 0 then tail = tail .. "; " .. forPlayer .. " went for you instead (stand further back, or go Invisible)" end
    if e.shookAt ~= nil then
        escapeEnd(e, "ESCAPE TEST PASS: " .. e.name .. " got away: every zombie that followed them gave up within " ..
            math.floor(e.shookAt + 0.5) .. " s" .. quiet .. tail)
    elseif not e.fled then
        escapeEnd(e, "ESCAPE TEST FAIL: " .. e.name .. " never fled" .. tail)
    elseif not e.chased then
        escapeEnd(e, "ESCAPE TEST NOT RUN: the zombies never came after " .. e.name .. " (nothing to lose)" .. quiet .. tail)
    else
        escapeEnd(e, "ESCAPE TEST FAIL: " .. e.name .. " fled, but zombies were still on them after " .. RT.ESCAPE_S .. " s" .. quiet .. tail)
    end
end

function RT.escapeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if escape ~= nil then
        RT.say(player, "Escape test: already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Escape test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local hx, hy, hd = nearestHouse(body)
    if hd == nil then
        RT.say(player, "Escape test NOT RUN: no house within " .. RT.ESCAPE_LOOK .. " tiles of " .. name .. ". Spawn them in a street with houses")
        return
    end
    local made, cx, cy = zombiesAway(body, hx, hy, "rt.escapeZombie")
    if #made == 0 then
        RT.say(player, "Escape test NOT RUN: no free ground for the zombies near " .. name)
        return
    end
    HN.tryOnce("rt.escapeFace", function() body:faceLocationF(cx + 0.5, cy + 0.5) end)
    escape = { id = id, name = name, made = made, start = getTimestampMs(), fled = false, player = player }
    RT.say(player, "Escape test: " .. #made .. " zombies by " .. name .. "; the answer comes in under " .. RT.ESCAPE_S .. " s")
    HN.log("ESCAPE TEST: made " .. #made .. " zombie(s) " .. RT.ESCAPE_DIST .. " tiles from " .. name ..
        ", on the side away from the house " .. hd .. " tiles off; watching for at most " .. RT.ESCAPE_S .. " s")
    RT.after(RT.ESCAPE_POLL_S, escapeStep)
end

-- Hide test (v0.1.93, flee-plan.md stage 3; one press, like the escape test). The
-- survivor nearest the player must stand outdoors near a house. For the test they are
-- shown the house's outside doors (written into what they know, as if they had seen
-- them), then RT.ESCAPE_ZOMBIES real zombies are made on the side away from the house.
-- PASS: they ran in by a door, shut it behind them and hid; it says whether they
-- locked it, and whether zombies in this world open doors (that is when they lock).
-- FAIL says which step didn't happen. The zombies are removed at the end.
-- Call rate: on command only. The house's map: built as for any walk (a few rooms a
-- pass), waited for at most RT.HIDE_MAP_S s. Watching: as the escape test.
RT.HIDE_S = 45
RT.HIDE_MAP_S = 6
local hide = nil
local ally = nil        -- the running ally test (declared here: the hide test asks about it)
-- The one-press tests added since (v0.1.100 on), by name: more.creep ... Declared here
-- so the older tests can ask whether any test is running.
local more = {}
local function testBusy()
    return escape ~= nil or hide ~= nil or ally ~= nil or more.creep ~= nil or more.stay ~= nil
        or more.back ~= nil or more.out ~= nil or more.drink ~= nil or more.eat ~= nil or more.sleep ~= nil
        or more.hit ~= nil or more.shove ~= nil or more.carry ~= nil or more.bite ~= nil
        or more.turn ~= nil or more.bandage ~= nil or more.weapon ~= nil or more.alarm ~= nil or more.stand ~= nil
        or more.bstep ~= nil or more.stomp ~= nil or more.size ~= nil or more.pace ~= nil or more.runner ~= nil or more.tough ~= nil or more.kind ~= nil or more.hitme ~= nil or more.struck ~= nil or more.defend ~= nil or more.duel ~= nil or more.pin ~= nil or more.shoveme ~= nil or more.hostile ~= nil or more.getaway ~= nil or more.witness ~= nil or more.shot ~= nil or more.reload ~= nil or more.gunfight ~= nil or more.shootme ~= nil or more.swap ~= nil or more.threat ~= nil or more.stress ~= nil or more.starve ~= nil or more.pack ~= nil or more.stock ~= nil or more.bag ~= nil or more.home ~= nil or more.larder ~= nil or more.treat ~= nil or more.corpse ~= nil or more.ill ~= nil or more.river ~= nil or more.visit ~= nil or more.day ~= nil
        or RT.liveRun ~= nil or RT.talkTesting ~= nil -- (v0.2.105: the Talk test and the Prompt test, HN_TalkTest.lua)
end
-- (v0.2.39) a one-press test answers against the numbers in the code: while one runs,
-- nobody's line is blurred
Grey.testHook = testBusy
RT.testBusy = testBusy -- (v0.2.77: the self-running tests wait on it, HN_Auto.lua)

local function hideEnd(h, text)
    local n = removeZombies(h.made)
    hide = nil
    RT.say(h.player, text)
    HN.log("hide test: removed " .. n .. " test zombie(s)")
end

local function hideStep()
    local h = hide
    if h == nil then return end
    local body = RT.bodies[h.id]
    if body == nil then
        hideEnd(h, "HIDE TEST NOT RUN: " .. h.name .. "'s body went away")
        return
    end
    local st = RT.walkState(h.id)
    local t = (getTimestampMs() - h.start) / 1000
    if st.fleeing then h.fled = true end
    local sh = st.shelter
    if sh ~= nil then
        h.went = true
        if sh.stage == "hide" and not h.hid then
            h.hid, h.shut, h.locked = true, sh.shut, sh.locked
            -- (v0.1.94, Joe: "he didn't shut the door behind him", yet it said PASS)
            -- look for ourselves: an outside door still open next to where they came in
            local open, ox, oy = Walk.openDoorOut(sh.ix + 0.5, sh.iy + 0.5, math.floor(body:getZ()), 2)
            if open ~= nil then h.shut, h.leftOpen = false, ox .. "," .. oy end
        end
    end
    if not h.hid and t < RT.HIDE_S then
        RT.after(RT.ESCAPE_POLL_S, hideStep)
        return
    end
    local wants = Flee.lockNeeded(st)
    local lockText = "they locked it"
    if not h.locked then
        if wants then lockText = "they could NOT lock it" else lockText = "not locked: zombies in this world can't open doors" end
    end
    if h.hid and h.shut and (h.locked or not wants) then
        hideEnd(h, "HIDE TEST PASS: " .. h.name .. " ran in, shut the door behind them and hid (" .. lockText .. ")")
    elseif h.hid and h.leftOpen ~= nil then
        hideEnd(h, "HIDE TEST FAIL: " .. h.name .. " ran in and hid, but left the door at " .. h.leftOpen .. " open")
    elseif h.hid and not h.shut then
        hideEnd(h, "HIDE TEST FAIL: " .. h.name .. " ran in and hid, but the door would not shut (something in the doorway?)")
    elseif h.hid then
        hideEnd(h, "HIDE TEST FAIL: " .. h.name .. " ran in and shut the door, but " .. lockText)
    elseif h.went then
        hideEnd(h, "HIDE TEST FAIL: " .. h.name .. " ran for a door but did not get in within " .. RT.HIDE_S .. " s")
    elseif h.fled then
        hideEnd(h, "HIDE TEST FAIL: " .. h.name .. " fled but did not go for a door (open ground scored better; is the way to the door near the zombies?)")
    else
        hideEnd(h, "HIDE TEST FAIL: " .. h.name .. " never fled")
    end
end

local function hideSetup()
    local h = hide
    if h == nil then return end
    local body = RT.bodies[h.id]
    if body == nil then
        hideEnd(h, "HIDE TEST NOT RUN: " .. h.name .. "'s body went away")
        return
    end
    local m = RouteMap.mapFor(h.hsq, true)
    if m == nil then
        h.tries = h.tries + 1
        if h.tries > RT.HIDE_MAP_S then
            hideEnd(h, "HIDE TEST NOT RUN: the house's rooms and doors could not be read")
            return
        end
        RT.after(1, hideSetup)
        return
    end
    local rec = Store.get(h.id)
    local list = m.byRoom["out"] or {}
    local doors = 0
    for i = 1, #list do
        if list[i].kind == "door" then
            Know.learnKey(rec, Know.linkKey(list[i]))
            doors = doors + 1
        end
    end
    if doors == 0 then
        hideEnd(h, "HIDE TEST NOT RUN: the nearest house has no outside door")
        return
    end
    local made, cx, cy = zombiesAway(body, h.hx, h.hy, "rt.hideZombie")
    if #made == 0 then
        hideEnd(h, "HIDE TEST NOT RUN: no free ground for the zombies near " .. h.name)
        return
    end
    h.made = made
    HN.tryOnce("rt.hideFace", function() body:faceLocationF(cx + 0.5, cy + 0.5) end)
    h.start = getTimestampMs()
    RT.say(h.player, "Hide test: " .. #made .. " zombies by " .. h.name .. "; the answer comes in under " .. RT.HIDE_S .. " s")
    HN.log("HIDE TEST: " .. h.name .. " is shown the " .. doors .. " outside door(s) of the house " .. h.hd ..
        " tiles off; made " .. #made .. " zombie(s) on the other side; watching for at most " .. RT.HIDE_S .. " s")
    RT.after(RT.ESCAPE_POLL_S, hideStep)
end

function RT.hideTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Hide test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Hide test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local here = body:getCurrentSquare()
    if here == nil or here:getRoom() ~= nil then
        RT.say(player, "Hide test NOT RUN: " .. name .. " is indoors. Send them outside near a house first")
        return
    end
    local hx, hy, hd, hsq = nearestHouse(body)
    if hd == nil then
        RT.say(player, "Hide test NOT RUN: no house within " .. RT.ESCAPE_LOOK .. " tiles of " .. name)
        return
    end
    hide = { id = id, name = name, player = player, hx = hx, hy = hy, hd = hd, hsq = hsq, tries = 0, made = {},
             start = getTimestampMs(), fled = false }
    RT.say(player, "Hide test: reading the house by " .. name .. "...")
    RT.after(1, hideSetup)
end

-- Ally test (v0.1.95, flee-plan.md stage 4; one press). Nobody trusts anybody yet, so
-- for this test the survivor nearest the player trusts you (Flee.trustPlayer, this
-- session only, cleared at the end). They are turned to see you, then
-- RT.ESCAPE_ZOMBIES zombies are made on their far side from you.
-- PASS: they ran to you. FAIL says which part didn't happen (most often: they
-- couldn't see you, Invisible is on). Stand 8 to 20 tiles from them.
-- Call rate: on command only; watching as the escape test.
RT.ALLY_S = 30

local function allyEnd(h, text)
    local n = removeZombies(h.made)
    Flee.trustPlayer[h.id] = nil
    ally = nil
    RT.say(h.player, text)
    HN.log("ally test: removed " .. n .. " test zombie(s); " .. h.name .. " no longer trusts you")
end

local function allyStep()
    local h = ally
    if h == nil then return end
    local body = RT.bodies[h.id]
    if body == nil then
        allyEnd(h, "ALLY TEST NOT RUN: " .. h.name .. "'s body went away")
        return
    end
    local st = RT.walkState(h.id)
    local t = (getTimestampMs() - h.start) / 1000
    if st.fleeing then h.fled = true end
    if st.fleeAlly == "you" then h.ran = true end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), h.player:getX(), h.player:getY()))
    if h.ran and d <= h.d0 - 3 then
        allyEnd(h, "ALLY TEST PASS: " .. h.name .. " ran to you for safety (" .. HN.round(h.d0) .. " tiles off, now " .. HN.round(d) .. ")")
        return
    end
    if t < RT.ALLY_S then
        RT.after(RT.ESCAPE_POLL_S, allyStep)
        return
    end
    if h.ran then
        allyEnd(h, "ALLY TEST FAIL: " .. h.name .. " set off toward you but got no nearer (" .. HN.round(d) .. " tiles)")
    elseif h.fled and st.seenAt == nil then
        allyEnd(h, "ALLY TEST FAIL: " .. h.name .. " fled, but has never seen you (Invisible on?)")
    elseif h.fled then
        allyEnd(h, "ALLY TEST FAIL: " .. h.name .. " fled, but not to you (the way to you too near the zombies, or you too far: " .. HN.round(d) .. " tiles)")
    else
        allyEnd(h, "ALLY TEST FAIL: " .. h.name .. " never fled")
    end
end

local function allyGo()
    local h = ally
    if h == nil then return end
    local body = RT.bodies[h.id]
    if body == nil then
        allyEnd(h, "ALLY TEST NOT RUN: " .. h.name .. "'s body went away")
        return
    end
    local st = RT.walkState(h.id)
    if st.seenAt == nil or HN.now() - st.seenAt > 3000 then
        allyEnd(h, "ALLY TEST NOT RUN: " .. h.name .. " can't see you. Turn Invisible off and stand in plain view, 8 to 20 tiles off")
        return
    end
    local px, py = h.player:getX(), h.player:getY()
    local dx, dy = px - body:getX(), py - body:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    local made, cx, cy = zombiesAway(body, dx / len, dy / len, "rt.allyZombie")
    if #made == 0 then
        allyEnd(h, "ALLY TEST NOT RUN: no free ground for the zombies near " .. h.name)
        return
    end
    h.made = made
    HN.tryOnce("rt.allyFace", function() body:faceLocationF(cx + 0.5, cy + 0.5) end)
    h.start = getTimestampMs()
    HN.log("ALLY TEST: " .. h.name .. " trusts you for this test; made " .. #made .. " zombie(s) on their far side from you; watching for at most " .. RT.ALLY_S .. " s")
    RT.after(RT.ESCAPE_POLL_S, allyStep)
end

function RT.allyTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Ally test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Ally test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local d0 = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()))
    if d0 < 6 or d0 > Flee.ALLY_R - 2 then
        RT.say(player, "Ally test NOT RUN: stand 8 to 20 tiles from " .. name .. " (now " .. HN.round(d0) .. ")")
        return
    end
    Flee.trustPlayer[id] = true
    ally = { id = id, name = name, player = player, d0 = d0, made = {}, start = getTimestampMs(), fled = false }
    HN.tryOnce("rt.allyLook", function() body:faceLocationF(player:getX(), player:getY()) end)
    RT.say(player, "Ally test: " .. name .. " trusts you for now; the answer comes in under " .. RT.ALLY_S .. " s")
    RT.after(2, allyGo)
end

-- Creep test (v0.1.100, brain-review.md gap 6; one press). The survivor nearest the
-- player must stand outdoors with nothing to do. One real zombie is made
-- RT.CREEP_DIST tiles in front of them (close enough to leave, too far to run from),
-- turned to face away, and the survivor is turned to see it.
-- PASS: they back away at a creep. NOT RUN: they ran (the zombie came at them at
-- once, which is right, but not what this checks: press again). FAIL: they never
-- left, or left at an ordinary walk. The zombie is removed at the end.
-- Call rate: on command only; one check a second for at most RT.CREEP_S s.
RT.CREEP_DIST = 6
RT.CREEP_S = 8

local function creepEnd(c, text)
    local n = removeZombies(c.made)
    more.creep = nil
    RT.say(c.player, text)
    HN.log("creep test: removed " .. n .. " test zombie(s)")
end

local function creepStep()
    local c = more.creep
    if c == nil then return end
    local body = RT.bodies[c.id]
    if body == nil then
        creepEnd(c, "CREEP TEST NOT RUN: " .. c.name .. "'s body went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    local pace = st.fleePace or 0
    if st.fleeing then c.fled = true end
    if st.fleeing and pace == 0 and st.quiet == true and body:getVariableBoolean(Body.SNEAK_VAR) == true then
        local z = c.made[1]
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
        creepEnd(c, "CREEP TEST PASS: " .. c.name .. " backs away from the zombie at a creep (it is " .. HN.round(d) .. " tiles off)")
        return
    end
    if st.fleeing and pace >= 1 then
        creepEnd(c, "CREEP TEST NOT RUN: " .. c.name .. " ran: the zombie came at them or stood too close. Press again")
        return
    end
    if t < RT.CREEP_S then
        RT.after(1, creepStep)
        return
    end
    if c.fled then
        creepEnd(c, "CREEP TEST FAIL: " .. c.name .. " left at an ordinary walk, not a creep")
    else
        creepEnd(c, "CREEP TEST FAIL: " .. c.name .. " never left (did they see it? The flee test says why)")
    end
end

function RT.creepTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Creep test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Creep test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    local here = body:getCurrentSquare()
    if here == nil or here:getRoom() ~= nil then
        RT.say(player, "Creep test NOT RUN: " .. name .. " is indoors. Send them outside first")
        return
    end
    if rec.goalX ~= nil or st.fleeing then
        RT.say(player, "Creep test NOT RUN: " .. name .. " is busy (walking or fleeing). Wait until they stand still")
        return
    end
    -- the spot RT.CREEP_DIST tiles straight in front of them
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local cx, cy = math.floor(bx + fx * RT.CREEP_DIST), math.floor(by + fy * RT.CREEP_DIST)
    local sq = getCell():getGridSquare(cx, cy, bz)
    if sq == nil or not sq:isFree(false) or sq:getRoom() ~= nil then
        RT.say(player, "Creep test NOT RUN: no open ground " .. RT.CREEP_DIST .. " tiles in front of " .. name .. ". Send them a few tiles toward open ground first")
        return
    end
    local z = HN.tryOnce("rt.creepZombie", function()
        return createZombie(cx + 0.5, cy + 0.5, bz, nil, 0, IsoDirections.S)
    end)
    if z == nil then
        RT.say(player, "Creep test NOT RUN: the zombie could not be made")
        return
    end
    local made = { z }
    if body:CanSee(z) ~= true then
        removeZombies(made)
        RT.say(player, "Creep test NOT RUN: something stands between " .. name .. " and the spot " .. RT.CREEP_DIST .. " tiles in front of them")
        return
    end
    -- the zombie looks away from them; they look at it, and look now
    HN.tryOnce("rt.creepTurn", function() z:faceLocationF(cx + 0.5 + fx * 10, cy + 0.5 + fy * 10) end)
    HN.tryOnce("rt.creepFace", function() body:faceLocationF(cx + 0.5, cy + 0.5) end)
    st.zLookAt = HN.now()
    more.creep = { id = id, name = name, player = player, made = made, start = getTimestampMs(), fled = false }
    RT.say(player, "Creep test: a zombie " .. RT.CREEP_DIST .. " tiles in front of " .. name .. "; the answer comes in under " .. RT.CREEP_S .. " s")
    HN.log("CREEP TEST: made a zombie at " .. cx .. "," .. cy .. ", " .. RT.CREEP_DIST .. " tiles in front of " .. name ..
        ", facing away; watching for at most " .. RT.CREEP_S .. " s")
    RT.after(1, creepStep)
end

-- Hit test (v0.2.0, combat-plan.md stage 1; one press). The one fact the fighting plan
-- rests on: can a survivor's body hit a zombie through the game's own hit? The survivor
-- nearest the player must stand with nothing to do. One real zombie is made
-- RT.HIT_DIST tiles in front of them, and the survivor is held still. Then:
--  1. they shove it (Fight.shove: the player's move, the game's push);
--  2. RT.HIT_STRIKE_S s in, one plain blow through the same game call, this time with
--     damage (RT.HIT_DAMAGE), to see the zombie's health fall;
--  3. RT.HIT_S s in, what the zombie is doing now: who it is after, and in what state.
-- PASS: the shove pushed it (a stagger, a hit reaction or a fall) AND the blow took
-- health off it or killed it. FAIL names which did not happen. The long console line
-- "HIT TEST: ..." has every reading, pass or fail. The zombie is removed at the end.
-- Turn Invisible on first, or the zombie walks off after you.
-- Call rate: on command only; one look every RT.HIT_POLL_S for RT.HIT_S s.
RT.HIT_DIST = 0.9
RT.HIT_STRIKE_S = 4
RT.HIT_S = 8
RT.HIT_POLL_S = 0.1
RT.HIT_DAMAGE = 0.5

local function hitEnd(h, text)
    local n = removeZombies(h.made)
    more.hit = nil
    RT.say(h.player, text)
    HN.log("hit test: removed " .. n .. " test zombie(s)")
end

local function zState(z) return tostring(z:getCurrentStateName()) end

local function hitStep()
    local h = more.hit
    if h == nil then return end
    local body = RT.bodies[h.id]
    if body == nil then
        hitEnd(h, "HIT TEST NOT RUN: " .. h.name .. "'s body went away")
        return
    end
    local z = h.made[1]
    local t = (getTimestampMs() - h.start) / 1000
    -- 1. the shove: did it land, and did the zombie take it?
    if not h.shoved then
        local ok, why = Fight.shove(body, h.rec, RT.walkState(h.id), z)
        if not ok then
            hitEnd(h, "HIT TEST NOT RUN: " .. h.name .. " could not shove: " .. tostring(why))
            return
        end
        h.shoved = true
    elseif h.landed == nil then
        local last = Fight.last
        if last ~= nil and last.id == h.id and last ~= h.before then
            h.landed = last
        end
    end
    if h.landed ~= nil and h.pushed == nil and not z:isDead() then
        local s = zState(z)
        if Fight.PUSHED[s] or z:isStaggerBack() or z:isKnockedDown() then h.pushed = s end
    end
    -- 2. a plain blow with damage
    if h.struck == nil and t >= RT.HIT_STRIKE_S then
        h.struck = true
        if z:isDead() then
            h.h0, h.h1, h.dead = 0, 0, true
        else
            h.h0 = z:getHealth()
            z:Hit(Fight.hands(), body, RT.HIT_DAMAGE, false, 1)
            h.h1 = z:getHealth()
            h.dead = z:isDead()
        end
    end
    if t < RT.HIT_S then
        RT.after(RT.HIT_POLL_S, hitStep)
        return
    end
    -- 3. what is the zombie doing now
    local after = "it is dead"
    if not z:isDead() and z:getCurrentSquare() ~= nil then
        local tg = z:getTarget()
        local who = "nobody"
        if tg == body then who = h.name elseif tg ~= nil then who = "someone else (you?)" end
        after = "it is after " .. who .. ", in state " .. zState(z) .. ", " ..
            HN.round(math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY())) * 10) / 10 .. " tiles from them"
    end
    local land = "the shove never landed"
    if h.landed ~= nil then
        if not h.landed.hit then
            land = "the shove met nothing (" .. tostring(h.landed.why) .. ")"
        else
            land = "the shove landed after " .. math.floor(h.landed.ms) .. " ms, " ..
                (h.landed.byClock and "on the clock (the move's hit event never came)" or "on the move's hit event") ..
                (h.landed.knock and ", rolled a knock-down" or "")
        end
    end
    local pushed = h.pushed and ("the zombie took it (" .. h.pushed .. ")") or "the zombie did not react"
    local hurt = (h.dead or (h.h0 or 0) > (h.h1 or 0))
    local health = "the blow: health " .. HN.round((h.h0 or 0) * 100) .. " -> " .. HN.round((h.h1 or 0) * 100) ..
        " (in hundredths)" .. (h.dead and ", dead" or "")
    HN.log("HIT TEST: " .. land .. "; " .. pushed .. "; " .. health .. "; " .. RT.HIT_S .. " s in " .. after)
    if h.pushed ~= nil and hurt then
        hitEnd(h, "HIT TEST PASS: " .. h.name .. "'s shove pushed the zombie and their blow hurt it" ..
            ((h.landed ~= nil and h.landed.byClock) and " (the shove move did not play: see the console)" or ""))
    elseif h.pushed == nil and hurt then
        hitEnd(h, "HIT TEST FAIL: the blow hurt the zombie, but the shove did not push it (" .. land .. ")")
    elseif h.pushed ~= nil then
        hitEnd(h, "HIT TEST FAIL: the shove pushed the zombie, but the blow took no health off it")
    else
        hitEnd(h, "HIT TEST FAIL: the zombie took neither the shove nor the blow (" .. land .. ")")
    end
end

function RT.hitTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Hit test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Hit test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or not Fight.free(body, st, id) then
        RT.say(player, "Hit test NOT RUN: " .. name .. " is busy (walking, fleeing or down). Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Hit test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local zx, zy = bx + fx * RT.HIT_DIST, by + fy * RT.HIT_DIST
    local sq = getCell():getGridSquare(math.floor(zx), math.floor(zy), bz)
    if sq == nil or not sq:isFree(false) then
        RT.say(player, "Hit test NOT RUN: no free ground right in front of " .. name .. ". Turn them toward open ground first")
        return
    end
    local z = HN.tryOnce("rt.hitZombie", function()
        return createZombie(zx, zy, bz, nil, 0, IsoDirections.S)
    end)
    if z == nil then
        RT.say(player, "Hit test NOT RUN: the zombie could not be made")
        return
    end
    HN.tryOnce("rt.hitTurn", function() z:faceLocationF(bx, by) end)
    more.hit = { id = id, rec = rec, name = name, player = player, made = { z }, start = getTimestampMs(), before = Fight.last }
    RT.say(player, "Hit test: a zombie right in front of " .. name .. "; the answer comes in " .. RT.HIT_S .. " s")
    HN.log("HIT TEST: made a zombie " .. RT.HIT_DIST .. " tiles in front of " .. name .. " (its health " ..
        HN.round(z:getHealth() * 100) .. " hundredths, state " .. zState(z) .. ")")
    RT.after(0.5, hitStep)
end
-- Bite test (v0.2.6, combat-plan.md stage 4; one press). The survivor nearest the
-- player must stand with nothing to do. One real zombie is made RT.BITE_DIST tiles in
-- front of them and kept set on them; the survivor is held still (no running, no
-- shoving) so the zombie can bite. Each bite's outcome goes in the console.
-- PASS: a wound landed (which, where, and whether the zombie's bite move played or
-- the clock landed it). NOT RUN: bites were tried in RT.BITE_S s but none got through
-- (beaten off, clothes, no wound: all fair outcomes, press again), or they are busy,
-- or you are not invisible. FAIL: no bite was ever tried.
-- Afterwards their health is put back exactly as it was, and the zombie is removed.
-- If the test's wound kills them (it can, on someone nearly dead), they stay dead.
-- Call rate: on command only; one look every RT.HIT_POLL_S for at most RT.BITE_S s.
RT.BITE_DIST = 0.6
RT.BITE_S = 25

local function copyPlain(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = copyPlain(v) end
    return c
end

local function biteEndTest(h, text)
    local n = removeZombies(h.made)
    more.bite = nil
    Fight.biteTest = nil
    Chase.steerId = nil
    local rec = Store.get(h.id)
    if rec ~= nil then
        rec.hp, rec.hpAt, rec.inf = h.hp, h.hpAt, h.inf -- (as they were)
        HN.tryOnce("rt.biteReset", Pressure.reset, RT.walkState(h.id)) -- (v0.2.27: nor are they shaken by a test)
    end
    RT.say(h.player, text)
    HN.log("bite test: removed " .. n .. " test zombie(s); " .. h.name .. "'s health is as it was")
end

local function biteStep()
    local h = more.bite
    if h == nil then return end
    local body = RT.bodies[h.id]
    local rec = Store.get(h.id)
    if body == nil or rec == nil then
        biteEndTest(h, "BITE TEST NOT RUN: " .. h.name .. " went away (if a bite killed them, the console says so)")
        return
    end
    local z = h.made[1]
    local t = (getTimestampMs() - h.start) / 1000
    if z:isDead() or z:getCurrentSquare() == nil then
        biteEndTest(h, "BITE TEST NOT RUN: the zombie went away")
        return
    end
    local last = Fight.lastBite
    if last ~= nil and last ~= h.seen and last.id == h.id then
        h.seen = last
        h.tries = h.tries + 1
        local how = last.byClock and "on the clock: the bite move did not play" or "on the bite move's own moment"
        local line = "bite " .. h.tries .. ": " .. tostring(last.what) .. " (" .. how .. ", " .. math.floor(last.ms or 0) .. " ms"
        if last.part ~= nil then line = line .. ", " .. Health.PARTS[last.part].name end
        if last.n ~= nil then line = line .. ", " .. last.n .. " on them, from " .. (({ [0] = "behind", "the side", "the front" })[last.pos] or "?") end
        line = line .. ")"
        HN.log("BITE TEST: " .. line)
        h.lines[#h.lines + 1] = tostring(last.what)
        if last.what == "wound" then
            local word = Fight.WOUND_WORDS[last.kind] or "hurt"
            biteEndTest(h, "BITE TEST PASS: " .. h.name .. " was " .. word .. " on the " .. Health.PARTS[last.part].name ..
                " (bite " .. h.tries .. "; " .. how .. ")")
            return
        end
    end
    if t < RT.BITE_S then
        RT.after(RT.HIT_POLL_S, biteStep)
        return
    end
    if h.tries == 0 then
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
        biteEndTest(h, "BITE TEST FAIL: no bite was tried in " .. RT.BITE_S .. " s (the zombie is " .. HN.round(d * 100) ..
            " hundredths of a tile from them, biting reach is " .. HN.round(Fight.BITE_REACH * 100) .. ", in state " .. zState(z) .. ", after them: " .. tostring(Fight.after(z, body, h.id)) .. ")")
    else
        biteEndTest(h, "BITE TEST NOT RUN: " .. h.tries .. " bite(s), none got through (" .. table.concat(h.lines, ", ") .. "). Press again")
    end
end

function RT.biteTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Bite test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Bite test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or st.down ~= nil or st.fetch ~= nil then
        RT.say(player, "Bite test NOT RUN: " .. name .. " is busy (walking, fleeing or down). Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Bite test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local zx, zy = bx + fx * RT.BITE_DIST, by + fy * RT.BITE_DIST
    local sq = getCell():getGridSquare(math.floor(zx), math.floor(zy), bz)
    if sq == nil or not sq:isFree(false) then
        RT.say(player, "Bite test NOT RUN: no free ground right in front of " .. name .. ". Turn them toward open ground first")
        return
    end
    local z = HN.tryOnce("rt.biteZombie", function()
        return createZombie(zx, zy, bz, nil, 0, IsoDirections.S)
    end)
    if z == nil then
        RT.say(player, "Bite test NOT RUN: the zombie could not be made")
        return
    end
    -- (v0.2.25) set on them the way zombies are in play, by the chase list. Until now the
    -- test made them the game's own target, over and over, and the game took it back each
    -- frame (it has never "seen" them): every time it broke off its walk for a lunge that
    -- ended at once. See the Stand test.
    Chase.steerId = id
    HN.tryOnce("rt.biteTurn", function()
        z:faceLocationF(bx, by)
        Chase.seat(z, rec, HN.now(), bx, by, bz)
    end)
    more.bite = { id = id, name = name, player = player, made = { z }, start = getTimestampMs(), seen = Fight.lastBite,
        tries = 0, lines = {}, hp = copyPlain(rec.hp), hpAt = rec.hpAt, inf = copyPlain(rec.inf) }
    Fight.biteTest = id
    RT.say(player, "Bite test: a zombie on " .. name .. "; the answer comes in under " .. RT.BITE_S .. " s")
    HN.log("BITE TEST: made a zombie " .. RT.BITE_DIST .. " tiles in front of " .. name .. " and set it on them; they are held still")
    RT.after(RT.HIT_POLL_S, biteStep)
end

-- Down test (v0.2.22; one press). The survivor nearest the player is knocked onto their
-- back with a zombie on top of them, and held from fighting. Two things are watched: is
-- a bite tried while they are on the ground, and do they get up and run from under it
-- without tripping over it again.
-- PASS: both. FAIL: no bite was tried while they were down, or they went down again
-- within RT.DOWN_RUN_S of getting up. NOT RUN: busy, no free ground, not invisible,
-- they or the zombie went away, or they never went down.
-- Their health is put back as it was and the zombie is removed, as in the Bite test.
-- Call rate: on command only; one look every RT.HIT_POLL_S for at most RT.DOWN_S s.
RT.DOWN_S = 25
RT.DOWN_RUN_S = 2

local function downStep()
    local h = more.bite
    if h == nil then return end
    local body, rec = RT.bodies[h.id], Store.get(h.id)
    if body == nil or rec == nil then
        biteEndTest(h, "DOWN TEST NOT RUN: " .. h.name .. " went away (if a bite killed them, the console says so)")
        return
    end
    local st = RT.walkState(h.id)
    local z = h.made[1]
    local now = getTimestampMs()
    local bites = "bites tried on the ground: " .. h.tries .. (h.tries > 0 and (" (" .. table.concat(h.lines, ", ") .. ")") or "")
    local function done(text)
        HN.tryOnce("rt.downStop", function()
            Body.setPace(body, st.fleePace or 0)
            if st.down ~= nil then
                st.down.order, st.down.goal = nil, nil
            elseif h.upAt ~= nil and rec.goalX == h.gx and rec.goalY == h.gy then
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
                body:setMoving(false)
            end
        end)
        biteEndTest(h, text .. "; " .. bites)
    end
    if z:isDead() or z:getCurrentSquare() == nil then
        done("DOWN TEST NOT RUN: the zombie went away")
        return
    end
    if h.upAt == nil then
        local last = Fight.lastBite
        if last ~= nil and last ~= h.seen and last.id == h.id then
            h.seen = last
            if last.down then
                h.tries = h.tries + 1
                h.lines[#h.lines + 1] = tostring(last.what) .. (last.byClock and " on the clock" or "")
            end
        end
        if st.down == nil then
            h.upAt = now
            HN.log("DOWN TEST: " .. h.name .. " is up again after " .. HN.round((now - h.start) / 1000) .. " s, and is sent off at a sprint")
        elseif st.down.phase ~= "fall" then
            h.lay = true
        end
    elseif st.down ~= nil then
        done("DOWN TEST FAIL: " .. h.name .. " got up and went straight down again")
        return
    elseif now - h.upAt >= RT.DOWN_RUN_S * 1000 then
        if not h.lay then done("DOWN TEST NOT RUN: " .. h.name .. " never went down")
        elseif h.tries == 0 then done("DOWN TEST FAIL: no bite was tried while " .. h.name .. " was on the ground")
        else done("DOWN TEST PASS: the zombie went for " .. h.name .. " on the ground, and they got up and away without tripping over it") end
        return
    end
    if now - h.start >= RT.DOWN_S * 1000 then
        done("DOWN TEST FAIL: " .. h.name .. " was still down after " .. RT.DOWN_S .. " s")
        return
    end
    RT.after(RT.HIT_POLL_S, downStep)
end

function RT.downTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Down test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Down test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name, st = Store.fullName(rec), RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or st.down ~= nil or st.asleep or st.swinging or Goals.busy(st) then
        RT.say(player, "Down test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Down test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    -- open ground to run to: the first of 8 ways with 5 free squares in a row
    local gx, gy = nil, nil
    for dx = -1, 1 do
        for dy = -1, 1 do
            if gx == nil and (dx ~= 0 or dy ~= 0) then
                local from, open = body:getCurrentSquare(), true
                for i = 1, 5 do
                    local sq = open and getCell():getGridSquare(math.floor(bx) + dx * i, math.floor(by) + dy * i, bz) or nil
                    if sq == nil or not sq:isFree(false) or from:isBlockedTo(sq) then open = false else from = sq end
                end
                if open then gx, gy = math.floor(bx) + dx * 5, math.floor(by) + dy * 5 end
            end
        end
    end
    if gx == nil then
        RT.say(player, "Down test NOT RUN: no open ground around " .. name .. " to run to")
        return
    end
    local z = HN.tryOnce("rt.downZombie", function() return createZombie(bx, by, bz, nil, 0, IsoDirections.S) end)
    if z == nil then
        RT.say(player, "Down test NOT RUN: the zombie could not be made")
        return
    end
    more.bite = { id = id, name = name, player = player, made = { z }, start = getTimestampMs(), seen = Fight.lastBite,
        tries = 0, lines = {}, hp = copyPlain(rec.hp), hpAt = rec.hpAt, inf = copyPlain(rec.inf), gx = gx, gy = gy }
    Fight.biteTest = id
    -- (v0.2.24) it comes after them as in play: they fall away from under it, and in
    -- Joe's first run it was never sent the last tile
    Chase.steerId = id
    HN.tryOnce("rt.downTarget", function()
        Chase.seat(z, rec, HN.now(), bx, by, bz)
    end)
    Bump.fall(body, rec, st, "knockback", "is knocked down for the Down test")
    -- they get up running, as someone in flight does
    Body.setPace(body, 2)
    Walk.go(body, rec, st, gx, gy, bz, nil, nil, "down test")
    RT.say(player, "Down test: " .. name .. " is down with a zombie on them; the answer comes in under " .. RT.DOWN_S .. " s")
    HN.log("DOWN TEST: made a zombie on top of " .. name .. "; they will run to " .. gx .. "," .. gy .. " when they get up")
    RT.after(RT.HIT_POLL_S, downStep)
end

-- Turn test (v0.2.8, combat-plan.md stage 5; one press). Nobody you know is hurt: a
-- NEW survivor is made RT.TURN_DIST tiles from you, infected, and the infection's clock
-- is run to its end. They die of it and fall; when the game has made the corpse it is
-- told to get up at once (in play it waits the world's Reanimate time).
-- PASS: a zombie in their clothes stood up where they fell, and the person is gone
-- from the list. FAIL says which step did not happen: they did not die, no corpse was
-- matched (the console says what the nearby corpses looked like), or nothing got up.
-- NOT RUN: the world has no infection (Transmission none or Mortality never), no free
-- spot, or you are not invisible (the zombie would go for you).
-- The zombie that gets up is removed at the end.
-- Call rate: on command only; one look a second for at most RT.TURN_S s.
RT.TURN_DIST = 3
RT.TURN_S = 45

local function turnEnd(h, text)
    more.turn = nil
    RT.riseNow = nil
    RT.say(h.player, text)
end

local function turnStep()
    local h = more.turn
    if h == nil then return end
    local t = (getTimestampMs() - h.start) / 1000
    local risen = RT.risen
    if risen ~= nil and risen.id == h.id then
        if not h.corpseSeen then
            h.corpseSeen = true
            HN.log("TURN TEST: the corpse was found " .. HN.round(t) .. " s after they died, and told to get up")
        end
        -- the zombie the game makes from the corpse: in their clothes, where they fell
        local found = nil
        HN.tryOnce("rt.turnLook", function()
            local list = getCell():getZombieList()
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and not z:isDead() and not Body.isNpcBody(z) and Look.sameOutfit(z:getPersistentOutfitID(), risen.outfitId)
                    and HN.dist2(z:getX(), z:getY(), risen.x, risen.y) <= 9 then
                    found = z
                    break
                end
            end
        end)
        if found ~= nil then
            local gone = Store.get(h.id) == nil
            Body.remove(found)
            if gone then
                turnEnd(h, "TURN TEST PASS: " .. h.name .. " died of the infection and got up as a zombie in their own clothes (" ..
                    HN.round(t) .. " s; the zombie is removed)")
            else
                turnEnd(h, "TURN TEST FAIL: a zombie got up, but " .. h.name .. " is still on the list")
            end
            return
        end
    end
    if t < RT.TURN_S then
        RT.after(1, turnStep)
        return
    end
    if Store.get(h.id) ~= nil then
        turnEnd(h, "TURN TEST FAIL: " .. h.name .. " did not die of the infection")
    elseif not h.corpseSeen then
        turnEnd(h, "TURN TEST FAIL: " .. h.name .. " died, but no corpse of theirs was found in " .. RT.TURN_S ..
            " s (the console says what the corpses nearby looked like)")
    else
        turnEnd(h, "TURN TEST FAIL: the corpse was told to get up, but no zombie in their clothes stood up in " .. RT.TURN_S .. " s")
    end
end

function RT.turnTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Turn test: a test is already running")
        return
    end
    if Health.infectChance({ id = "turnProbe" }, "bi") <= 0 then
        RT.say(player, "Turn test NOT RUN: this world has no infection (Transmission none, or Mortality never)")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Turn test NOT RUN: turn Invisible on first (debug menu), or the zombie that gets up goes for you")
        return
    end
    if RT.settling() then
        RT.say(player, "Turn test NOT RUN: the world is still settling. Try again in " .. RT.settleLeft() .. " s")
        return
    end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sq = Body.findFreeSquare(x, y, z, 2, RT.TURN_DIST)
    if sq == nil then
        RT.say(player, "Turn test NOT RUN: no free spot near you")
        return
    end
    local rec, body = RT.newPerson(sq)
    if rec == nil or body == nil then
        RT.say(player, "Turn test NOT RUN: the new survivor could not be made")
        return
    end
    local name = Store.fullName(rec)
    more.turn = { id = rec.id, name = name, player = player, start = getTimestampMs() }
    RT.riseNow = rec.id
    RT.say(player, "Turn test: " .. name .. " is made, infected, and dies of it; the answer comes in under " .. RT.TURN_S .. " s")
    -- a bite's infection, with its clock at the end
    local now = Health.now()
    Health.infect(rec, now, nil, "the Turn test")
    if rec.inf ~= nil then rec.inf.at = now - (rec.inf.d + 1) * 60 end
    HN.log("TURN TEST: made " .. name .. ", infected them and ran the infection's clock to its end")
    if not rec.dead then Health.checkDeath(rec) end
    RT.after(1, turnStep)
end

-- Bandage test (v0.2.9, combat-plan.md stage 6; one press). The survivor nearest the
-- player must stand with nothing to do, and no zombie about. They are given a scratch
-- on the left forearm and one bandage in their pockets, and left to it.
-- PASS: the wound is bandaged and the bandage is gone from their pockets; the line
-- says how long it took, the bandage's life, and whether the bandaging move played.
-- FAIL: RT.BANDAGE_S s went by without it, and it says what held them back.
-- NOT RUN: no survivor, or they are busy.
-- Afterwards their health is put back exactly as it was (the test's scratch and its
-- bandage are gone), and a bandage they never used is taken back.
-- Call rate: on command only; one look every 1/4 s for at most RT.BANDAGE_S s.
RT.BANDAGE_S = 12
RT.BANDAGE_ITEM = "Base.Bandage"
RT.BANDAGE_PART = 3

local function bandageEnd(c, text)
    more.bandage = nil
    local rec = Store.get(c.id)
    if rec ~= nil then
        rec.hp, rec.hpAt = c.hp, c.hpAt -- (as they were)
        if c.entry ~= nil then Carry.drop(rec, c.entry) end -- (a bandage they never used)
        local st = RT.walk[c.id]
        local body = RT.bodies[c.id]
        if st ~= nil and body ~= nil then Treat.cancel(body, st) end
    end
    RT.say(c.player, text)
end

local function bandageStep()
    local c = more.bandage
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        bandageEnd(c, "BANDAGE TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    local p = rec.hp and rec.hp[RT.BANDAGE_PART]
    if p ~= nil and p.ba ~= nil then
        local last = Treat.last or {}
        local left = Carry.count(rec, RT.BANDAGE_ITEM) - c.had
        local line = "it took " .. HN.round((last.ms or 0) / 100) / 10 .. " s, the bandage's life is " .. HN.round(p.ba.l * 10) / 10 ..
            ", the bandaging move " .. (last.played and "played" or "did NOT play (they stood still for it)") ..
            ", bandages left over from the test: " .. left
        HN.log("BANDAGE TEST: " .. line)
        c.entry = nil
        if left == 0 then
            bandageEnd(c, "BANDAGE TEST PASS: " .. c.name .. " bandaged their " .. Health.PARTS[RT.BANDAGE_PART].name ..
                " and the bandage is used up (" .. (last.played and "the move played" or "the move did NOT play") .. ")")
        else
            bandageEnd(c, "BANDAGE TEST FAIL: the wound is bandaged but the bandage is still in their pockets")
        end
        return
    end
    if t < RT.BANDAGE_S then
        RT.after(0.25, bandageStep)
        return
    end
    local why = st.treat ~= nil and "they were still at it" or tostring(st.treatWhy or (Treat.last and Treat.last.why) or "they never started")
    bandageEnd(c, "BANDAGE TEST FAIL: " .. c.name .. " did not bandage the wound in " .. RT.BANDAGE_S .. " s (" .. why .. ")")
end

function RT.bandageTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Bandage test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Bandage test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    local ok, why = Treat.free(body, rec, st, HN.now())
    if not ok or st.treat ~= nil then
        RT.say(player, "Bandage test NOT RUN: " .. name .. " is busy (" .. tostring(why or "bandaging already") .. "). Wait until they stand still")
        return
    end
    local entry = nil
    HN.tryOnce("rt.bandageItem", function() entry = Carry.read(instanceItem(RT.BANDAGE_ITEM)) end)
    if entry == nil then
        RT.say(player, "Bandage test NOT RUN: the bandage could not be made")
        return
    end
    more.bandage = { id = id, name = name, player = player, start = getTimestampMs(), hp = copyPlain(rec.hp), hpAt = rec.hpAt,
        had = Carry.count(rec, RT.BANDAGE_ITEM), entry = entry }
    Health.wound(rec, RT.BANDAGE_PART, "sc", nil, nil, "the Bandage test")
    Carry.put(rec, entry)
    st.treatAt = nil
    RT.say(player, "Bandage test: " .. name .. " has a scratch and a bandage; the answer comes in under " .. RT.BANDAGE_S .. " s")
    HN.log("BANDAGE TEST: gave " .. name .. " a scratch on the " .. Health.PARTS[RT.BANDAGE_PART].name .. " and a bandage")
    RT.after(0.25, bandageStep)
end

-- Weapon test (v0.2.10, combat-plan.md stage 7; one press). The survivor nearest the
-- player must stand with nothing to do, and no zombie about. Turn Invisible on first.
--  1. A baseball bat is put on the floor RT.WEAPON_DIST tiles in front of them. Nobody
--     tells them: they must see it, fetch it and take it in hand by themselves. (If
--     they already hold a weapon as good, this step is skipped and it says so.)
--  2. One zombie is made in front of them, within the weapon's reach. They are held
--     where they stand and made to swing at it once. The zombie's health before and
--     after is compared with the game's own sum for that blow.
-- PASS: they took it in hand, the blow landed, and the health lost is the game's sum
-- (within RT.WEAPON_TOL, or the blow killed it). The line gives both numbers, whether
-- the swing's own moment or the clock landed it, and what the zombie did.
-- FAIL says which step did not happen. NOT RUN: no survivor, busy, no free floor.
-- They keep the bat. The zombie is removed.
-- Call rate: on command only; one look every 1/4 s for at most RT.WEAPON_S s.
RT.WEAPON_ITEM = "Base.BaseballBat"
RT.WEAPON_DIST = 2
RT.WEAPON_FETCH_S = 30
RT.WEAPON_S = 45
RT.WEAPON_ZDIST = 1.0
RT.WEAPON_TOL = 0.2

local function thousandths(v) return HN.round(v * 1000) / 1000 end

local function weaponEnd(c, text)
    local n = removeZombies(c.made)
    more.weapon = nil
    HN.tryOnce("rt.weaponClean", function()
        if c.wio ~= nil and Carry.onFloor(c.wio) then
            local sq = c.wio:getSquare()
            sq:transmitRemoveItemFromSquare(c.wio)
            c.wio:removeFromWorld()
            c.wio:removeFromSquare()
        end
    end)
    RT.say(c.player, text)
end

local function weaponStep()
    local c = more.weapon
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        weaponEnd(c, "WEAPON TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    local h = Fight.weapon(c.id, body)
    if c.phase == 1 then
        if h ~= nil and st.fetch == nil and rec.goalX == nil then
            HN.log("WEAPON TEST: " .. c.name .. " has " .. h.name .. " in hand after " .. HN.round(t) .. " s (the swing for it: " ..
                tostring(h.kind) .. "; the game says they hold: " .. tostring(body:getPrimaryHandItem() ~= nil) .. ")")
            -- step 2: a zombie within the weapon's reach, and one swing
            local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
            local fx = body:getDotWithForwardDirection(bx + 1, by)
            local fy = body:getDotWithForwardDirection(bx, by + 1)
            local len = math.sqrt(fx * fx + fy * fy)
            if len < 0.01 then fx, fy, len = 0, 1, 1 end
            fx, fy = fx / len, fy / len
            local zx, zy = bx + fx * RT.WEAPON_ZDIST, by + fy * RT.WEAPON_ZDIST
            local z = HN.tryOnce("rt.weaponZombie", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
            if z == nil then
                weaponEnd(c, "WEAPON TEST NOT RUN: the zombie could not be made")
                return
            end
            HN.tryOnce("rt.weaponTurn", function() z:faceLocationF(bx, by) end)
            c.made[1] = z
            c.phase, c.held, c.phaseAt, c.before = 2, true, getTimestampMs(), Fight.last
            RT.after(0.25, weaponStep)
            return
        end
        if t >= RT.WEAPON_FETCH_S then
            local why = "they never noticed it"
            if st.fetch ~= nil then why = "they were still on their way to it"
            elseif Carry.count(rec, RT.WEAPON_ITEM) > c.had then why = "they picked it up but did not take it in hand"
            elseif st.fetchLast ~= nil and not st.fetchLast.ok then why = "they went for it and " .. tostring(st.fetchLast.why) end
            weaponEnd(c, "WEAPON TEST FAIL: " .. c.name .. " did not take the bat in hand in " .. RT.WEAPON_FETCH_S .. " s (" .. why .. ")")
            return
        end
        RT.after(0.25, weaponStep)
        return
    end
    -- step 2
    local z = c.made[1]
    local last = Fight.last
    if last ~= nil and last ~= c.before and last.id == c.id and last.weapon ~= nil then
        local how = last.byClock and "on the clock: the swing's move did not play" or "on the swing's own moment"
        if not last.hit then
            weaponEnd(c, "WEAPON TEST FAIL: the swing met nothing (" .. tostring(last.why) .. "; " .. how .. ")")
            return
        end
        local line = "a blow with " .. tostring(last.weapon) .. " (" .. how .. ", " .. math.floor(last.ms or 0) .. " ms" ..
            (last.crit and ", a critical hit" or "") .. "): the zombie had " .. thousandths(last.before) .. ", lost " ..
            thousandths(last.lost) .. ", the game's sum says " .. thousandths(last.expect) .. "; it is now " ..
            (last.dead and "dead" or zState(z))
        HN.log("WEAPON TEST: " .. line)
        local okSum = math.abs(last.lost - last.expect) <= last.expect * RT.WEAPON_TOL + 0.005
            or (last.dead and last.expect >= last.before - 0.005)
        if okSum then
            weaponEnd(c, "WEAPON TEST PASS: " .. c.name .. " " .. (c.skipped and "held " or "picked up ") .. tostring(last.weapon) ..
                " and hit a zombie with it: it lost " .. thousandths(last.lost) .. ", the game's sum is " .. thousandths(last.expect) ..
                " (" .. how .. ")")
        else
            weaponEnd(c, "WEAPON TEST FAIL: " .. line)
        end
        return
    end
    if not c.swung and not z:isDead() and z:getCurrentSquare() ~= nil then
        local ok, why = Fight.swing(body, rec, st, z)
        if ok then c.swung = true else c.why = why end
    end
    if (getTimestampMs() - c.phaseAt) / 1000 >= 8 then
        weaponEnd(c, "WEAPON TEST FAIL: " .. c.name .. " never landed a swing in 8 s (" .. tostring(c.swung and "the swing never ended" or c.why) .. ")")
        return
    end
    RT.after(0.25, weaponStep)
end

function RT.weaponTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Weapon test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Weapon test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or Goals.busy(st) then
        RT.say(player, "Weapon test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Weapon test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local c = { id = id, name = name, player = player, made = {}, start = getTimestampMs(), phase = 1,
        had = Carry.count(rec, RT.WEAPON_ITEM) }
    local h = Fight.weapon(id, body)
    local top = 0
    HN.tryOnce("rt.weaponTop", function() top = instanceItem(RT.WEAPON_ITEM):getMaxDamage() end)
    if h ~= nil and (h.e.wd or 0) * Fight.BETTER >= top then
        c.skipped = true
        HN.log("WEAPON TEST: " .. name .. " already holds " .. h.name .. ", as good as a bat: the picking up is skipped")
    else
        local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
        local fx = body:getDotWithForwardDirection(bx + 1, by)
        local fy = body:getDotWithForwardDirection(bx, by + 1)
        local len = math.sqrt(fx * fx + fy * fy)
        if len < 0.01 then fx, fy, len = 0, 1, 1 end
        fx, fy = fx / len, fy / len
        local cx, cy = math.floor(bx + fx * RT.WEAPON_DIST), math.floor(by + fy * RT.WEAPON_DIST)
        local sq = getCell():getGridSquare(cx, cy, bz)
        if sq == nil or not sq:isFree(false) then
            RT.say(player, "Weapon test NOT RUN: no free floor " .. RT.WEAPON_DIST .. " tiles in front of " .. name .. ". Turn them toward open floor first")
            return
        end
        HN.tryOnce("rt.weaponItem", function()
            local item = sq:AddWorldInventoryItem(instanceItem(RT.WEAPON_ITEM), 0.5, 0.5, 0)
            c.wio = item:getWorldItem()
        end)
        if c.wio == nil then
            RT.say(player, "Weapon test NOT RUN: the bat could not be put on the floor")
            return
        end
        st.scanAt = nil
        HN.log("WEAPON TEST: put a baseball bat at " .. cx .. "," .. cy .. ", " .. RT.WEAPON_DIST .. " tiles in front of " .. name .. "; nobody tells them")
    end
    more.weapon = c
    RT.say(player, "Weapon test: a bat near " .. name .. ", then a zombie; the answer comes in under " .. RT.WEAPON_S .. " s")
    RT.after(0.25, weaponStep)
end

-- Alarm test (v0.2.11, brain-review.md gap 7; one press). The survivor nearest the
-- player must stand with nothing to do. A loud noise (as an alarm: it carries
-- RT.ALARM_R tiles) is made RT.ALARM_DIST tiles in front of them, once a second for
-- RT.ALARM_RINGS seconds. It is a real noise: zombies near enough will come to it.
-- PASS: they got RT.ALARM_GOT tiles further from it than they were. FAIL: they
-- stayed, and it says whether they heard it and what they made of it.
-- Call rate: on command only; one look a second for at most RT.ALARM_S s.
RT.ALARM_R = 45
RT.ALARM_DIST = 6
RT.ALARM_RINGS = 5
RT.ALARM_GOT = 5
RT.ALARM_S = 20

local function alarmStep()
    local c = more.alarm
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        more.alarm = nil
        RT.say(c.player, "ALARM TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    if c.rings < RT.ALARM_RINGS then
        c.rings = c.rings + 1
        HN.tryOnce("rt.alarmRing", function() addSound(nil, c.nx, c.ny, c.z, RT.ALARM_R, RT.ALARM_R) end)
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), c.nx + 0.5, c.ny + 0.5))
    if d >= c.d0 + RT.ALARM_GOT then
        more.alarm = nil
        RT.say(c.player, "ALARM TEST PASS: " .. c.name .. " got away from the noise (" .. HN.round(c.d0) .. " tiles from it, now " ..
            HN.round(d) .. ", after " .. HN.round(t) .. " s)")
        return
    end
    if t < RT.ALARM_S then
        RT.after(1, alarmStep)
        return
    end
    more.alarm = nil
    local heard = st.hAt ~= nil and st.hAt >= c.now
    local made = "they did not hear it"
    if heard then
        made = "they heard it, about " .. HN.round(st.hFelt or 0) .. " tiles away, and " ..
            (st.fleeing and "were running from zombies" or (rec.goalX ~= nil and "were on their way somewhere" or "stayed"))
    end
    RT.say(c.player, "ALARM TEST FAIL: " .. c.name .. " is " .. HN.round(d) .. " tiles from the noise, was " .. HN.round(c.d0) .. " (" .. made .. ")")
end

function RT.alarmTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Alarm test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Alarm test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.asleep or Goals.busy(st) then
        RT.say(player, "Alarm test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    local nx, ny = math.floor(bx + fx / len * RT.ALARM_DIST), math.floor(by + fy / len * RT.ALARM_DIST)
    more.alarm = { id = id, name = name, player = player, start = getTimestampMs(), now = HN.now(), nx = nx, ny = ny, z = bz, rings = 0,
        d0 = math.sqrt(HN.dist2(bx, by, nx + 0.5, ny + 0.5)) }
    RT.say(player, "Alarm test: a loud noise " .. RT.ALARM_DIST .. " tiles in front of " .. name .. "; the answer comes in under " .. RT.ALARM_S .. " s")
    HN.log("ALARM TEST: a noise carrying " .. RT.ALARM_R .. " tiles at " .. nx .. "," .. ny .. ", once a second for " .. RT.ALARM_RINGS ..
        " s (a real noise: zombies near enough will come to it)")
    alarmStep()
end

-- Stand test and Crowd test (v0.2.12, combat-plan.md stage 8; one press each). The
-- survivor nearest the player must stand with nothing to do. Turn Invisible on first.
-- Unarmed, they are handed a baseball bat for it (and keep it). Zombies are made
-- RT.STAND_DIST tiles in front of them, set after them as if they had just noticed
-- them, and the survivor is turned to see them. Nothing is held: they are free.
--  * Stand test, 1 zombie. PASS: they stayed where they were and hit it when it came
--    within reach. FAIL: they ran, or it stood within reach and they never swung.
--    NOT RUN: it never came within reach in RT.STAND_S s (press again).
--  * Crowd test, RT.CROWD_N zombies. PASS: they left (they gave ground). FAIL: they were still
--    standing there after RT.CROWD_S s.
-- Each says what they knew: how many zombies, how many they will face, and why.
-- The zombies are removed at the end.
-- Call rate: on command only; one look every 1/4 s for at most RT.STAND_S s.
RT.STAND_DIST = 5
RT.STAND_S = 30
RT.CROWD_S = 10
RT.CROWD_N = 10            -- (v0.2.27: 5 before) more than anyone takes on with nothing at stake
RT.STAND_MOVED = 3

-- (v0.2.36) A test whose zombies are not what this world's zombies are (several times
-- the health, a made runner) must not teach its survivor anything about zombies. sizeHold
-- gives them a copy of what they know to learn on (or, blank = true, a new person's
-- picture); sizeBack puts the real thing back and forgets the test's zombies.
local function sizeHold(rec, blank)
    local keep = { zk = rec.zk, zw = rec.zw, hot = rec.zkHot }
    if blank then
        rec.zk, rec.zw, rec.zkHot = nil, SizeUp.blank(), nil
        return keep
    end
    if keep.zk ~= nil then
        local zk = {}
        for kind, k in pairs(keep.zk) do zk[kind] = { k[1], k[2], k[3], k[4] } end
        rec.zk = zk
    end
    if keep.zw ~= nil then rec.zw = { keep.zw[1], keep.zw[2], keep.zw[3], keep.zw[4] } end
    return keep
end
local function sizeBack(id, keep, zombies)
    if keep == nil then return end
    HN.tryOnce("rt.sizeBack", function()
        local rec, st = Store.get(id), RT.walkState(id)
        if rec ~= nil then rec.zk, rec.zw, rec.zkHot = keep.zk, keep.zw, keep.hot end
        if st ~= nil and zombies ~= nil then
            for i = 1, #zombies do SizeUp.forget(st, zombies[i]) end
        end
    end)
end

local function standEnd(c, text)
    sizeBack(c.id, c.sizeKeep, c.zs) -- (before the zombies are taken away: the list is emptied there)
    local n = removeZombies(c.made)
    more.stand = nil
    Fight.noKnock = nil
    RT.say(c.player, text)
    if (c.wLooks or 0) > 0 then
        -- (v0.2.21) does it come on steadily? Counted while it is over 2 tiles off.
        HN.log(c.title .. ": on its way over the zombie was standing still in " .. c.wStill .. " of " .. c.wLooks ..
            " looks (4 a second), and stopped " .. c.wStops .. " time(s) after setting off")
    end
    if c.gap0 ~= nil then
        local names = {}
        for s, k in pairs(c.states) do names[#names + 1] = s .. " " .. k end
        table.sort(names)
        HN.log(c.title .. ": it walked " .. HN.round((c.walked or 0) * 10) / 10 .. " tiles to cover " .. HN.round(c.gap0 * 10) / 10 ..
            (c.cameAt ~= nil and (", and was on them after " .. HN.round(c.cameAt) .. " s") or ", and never got to them") ..
            " (looks in each state: " .. table.concat(names, ", ") .. ")")
    end
    HN.log(c.title .. ": removed " .. n .. " test zombie(s)")
    -- (v0.2.27) the Gap test sets their pressure itself: that must not leave them shaken
    if c.kite == "gap" then HN.tryOnce("rt.gapReset", Pressure.reset, RT.walkState(c.id)) end
    -- (v0.2.32) the Winded test set their breath: it is put back, and no rest is left half done
    if c.kite == "winded" then
        HN.tryOnce("rt.windReset", function()
            local st, rec = RT.walkState(c.id), Store.get(c.id)
            Pressure.reset(st)
            if rec ~= nil and c.breath0 ~= nil then Breath.set(rec, st, c.breath0) end
        end)
    end
end

local function standStep()
    local c = more.stand
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        standEnd(c, c.title .. " NOT RUN: " .. c.name .. " went away (if they died, the console says so)")
        return
    end
    local st = RT.walkState(c.id)
    local now = HN.now()
    local t = (now - c.start) / 1000 -- (v0.2.28: the mod's clock, which stands still while the game is paused)
    local nearest = nil
    for i = 1, #c.made do
        local z = c.made[i]
        if not z:isDead() and z:getCurrentSquare() ~= nil then
            HN.tryOnce("rt.standSeat", function()
                -- (v0.2.25, Joe: "a zombie did a weird pathfinding loop during one of the
                -- tests") only the chase list, as in play. The test also made them the
                -- zombie's own target 4 times a second; the game drops such a target the
                -- next frame, and within 3.5 tiles each one threw the zombie off its route
                -- into a lunge and then standing idle, free to wander.
                Chase.seat(z, rec, now, body:getX(), body:getY(), math.floor(body:getZ()))
            end)
            local d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
            if nearest == nil or d < nearest then nearest = d end
            if i == 1 and c.cameAt == nil then
                -- (v0.2.25) how it came: the way it walked against the way there was
                local zx, zy = z:getX(), z:getY()
                if c.pX ~= nil then c.walked = (c.walked or 0) + math.sqrt(HN.dist2(zx, zy, c.pX, c.pY)) end
                c.pX, c.pY = zx, zy
                if c.gap0 == nil then c.gap0 = d end
                local s = HN.tryOnce("rt.standState", zState, z) or "?"
                c.states = c.states or {}
                c.states[s] = (c.states[s] or 0) + 1
                if d <= 1 then c.cameAt = t end
            end
            if i == 1 and d > 2 and not z:isOnFloor() then
                -- (v0.2.21) is the first one walking or standing? (0.02 tiles in 1/4 s is
                -- slower than any shambler walks)
                local zx, zy = z:getX(), z:getY()
                if c.wX ~= nil then
                    local still = HN.dist2(zx, zy, c.wX, c.wY) < 0.02 * 0.02
                    c.wLooks = (c.wLooks or 0) + 1
                    c.wStill, c.wStops = (c.wStill or 0) + (still and 1 or 0), c.wStops or 0
                    if still and c.wWent then c.wStops, c.wWent = c.wStops + 1, false end
                    if not still then c.wWent = true end
                end
                c.wX, c.wY = zx, zy
            end
        end
    end
    if nearest ~= nil and (c.closest == nil or nearest < c.closest) then c.closest = nearest end
    local moved = math.sqrt(HN.dist2(body:getX(), body:getY(), c.x, c.y))
    local _, known, limit, why = Fight.stands(body, rec, st, now)
    local knew = "they know of " .. tostring(known or 0) .. " zombie(s) within " .. Fight.STAND_R .. " tiles and will face " ..
        tostring(limit or 0) .. (why ~= nil and (" (" .. why .. ")") or "")
    if st.stand then c.stood = true end
    local ran = st.fleeing == true or moved > RT.STAND_MOVED
    if c.crowd then
        if ran then
            standEnd(c, "CROWD TEST PASS: " .. c.name .. " gave ground to " .. #c.made .. " zombies after " .. HN.round(t) .. " s (" .. knew .. ")")
        elseif t >= RT.CROWD_S and st.stand and st.prFor ~= nil and #st.prFor > 0 and st.prCost ~= nil and st.prCost <= (st.prNeed or 0) then
            -- (v0.2.28) there is no highest number any more: they may have good reason
            standEnd(c, "CROWD TEST NOT RUN: " .. c.name .. " has reason to fight " .. #c.made .. ": " .. Pressure.worthText(st) ..
                ". Stand them in open ground, fed and rested")
        elseif t >= RT.CROWD_S then
            standEnd(c, "CROWD TEST FAIL: " .. c.name .. " was still standing there after " .. RT.CROWD_S .. " s (" .. knew .. ")")
        else
            RT.after(0.25, standStep)
        end
        return
    end
    if c.kite == "gap" then
        -- Gap test (v0.2.26): see above RT.gapTest
        -- (v0.2.31, Joe: "npc sneaks away, which is slow. sometimes he sprints") how they
        -- went, look by look: the answer says it, and a creep is a FAIL. 1 engine call a look.
        if st.gapping then
            c.went = true
            local p = (st.fleePace or 0) + 1
            if c.paces == nil then c.paces = { 0, 0, 0 } end
            c.paces[p] = (c.paces[p] or 0) + 1
            if st.quiet == true or body:getVariableBoolean(Body.SNEAK_VAR) == true then c.crept = true end
        end
        local how = ""
        if c.paces ~= nil then
            how = "; on the way they walked in " .. c.paces[1] .. " look(s), ran in " .. c.paces[2] .. ", sprinted in " .. c.paces[3]
        end
        local detail = " (nearest now " .. HN.round((nearest or 99) * 10) / 10 .. " tiles, nearest it came " ..
            HN.round((c.closest or 99) * 10) / 10 .. how .. "; " .. Pressure.describe(st) .. "; " .. Pressure.whyText(st) .. ")"
        if st.woundAt ~= c.wound0 then
            standEnd(c, "GAP TEST FAIL: a zombie got its teeth or nails into " .. c.name .. detail)
        elseif nearest == nil then
            standEnd(c, "GAP TEST NOT RUN: the zombies were dead or gone before the test had its answer" .. detail .. ". Press again")
        elseif st.prBroke then
            standEnd(c, "GAP TEST NOT RUN: it broke " .. c.name .. " and they left for good" .. detail .. ". Press again")
        elseif c.went and st.stand and not st.gapping then
            local bz = nil
            for i = 1, #c.made do
                local z = c.made[i]
                if bz == nil and math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY())) <= nearest + 0.01 then bz = z end
            end
            local dot = bz ~= nil and body:getDotWithForwardDirection(bz:getX(), bz:getY()) or 0
            if c.crept then
                standEnd(c, "GAP TEST FAIL: " .. c.name .. " crept away from zombies that were coming for them" .. detail)
            elseif nearest < RT.GAP_NEED then
                standEnd(c, "GAP TEST FAIL: " .. c.name .. " turned back before there was a gap" .. detail)
            elseif dot >= RT.KITE_FACING then
                standEnd(c, "GAP TEST PASS: " .. c.name .. " got away from " .. #c.made .. " zombies, " .. HN.round(moved * 10) / 10 ..
                    " tiles, and turned to face them again after " .. HN.round(t) .. " s" .. detail)
            elseif c.turnAt ~= nil and t - c.turnAt > 2 then
                standEnd(c, "GAP TEST FAIL: " .. c.name .. " stopped but did not turn to face them" .. detail)
            else
                c.turnAt = c.turnAt or t
                RT.after(0.25, standStep)
            end
        elseif t >= RT.GAP_S then
            standEnd(c, "GAP TEST FAIL: " .. (c.went and (c.name .. " went, and never stopped to face them") or (c.name .. " never made distance")) ..
                " in " .. RT.GAP_S .. " s" .. detail)
        else
            RT.after(0.25, standStep)
        end
        return
    end
    if c.kite == "winded" then
        -- Winded test (v0.2.32): see above RT.windedTest
        if st.gapping then
            c.went = true
            local p = (st.fleePace or 0) + 1
            if c.paces == nil then c.paces = { 0, 0, 0 } end
            c.paces[p] = (c.paces[p] or 0) + 1
            if st.quiet == true or body:getVariableBoolean(Body.SNEAK_VAR) == true then c.crept = true end
        end
        local how = ""
        if c.paces ~= nil then
            how = "; on the way they walked in " .. c.paces[1] .. " look(s), ran in " .. c.paces[2] .. ", sprinted in " .. c.paces[3]
        end
        local detail = " (nearest now " .. HN.round((nearest or 99) * 10) / 10 .. " tiles, nearest it came " ..
            HN.round((c.closest or 99) * 10) / 10 .. how .. "; " .. Breath.describe(st) .. "; rests cut short " .. (st.prRestN or 0) ..
            "; " .. Pressure.describe(st) .. ")"
        if st.woundAt ~= c.wound0 then
            standEnd(c, "WINDED TEST FAIL: a zombie got its teeth or nails into " .. c.name .. detail)
        elseif nearest == nil then
            standEnd(c, "WINDED TEST NOT RUN: the zombie was dead or gone before the test had its answer" .. detail .. ". Press again")
        elseif st.prBroke then
            standEnd(c, "WINDED TEST NOT RUN: it broke " .. c.name .. " and they left for good" .. detail .. ". Press again")
        elseif (st.breathLv or 0) < Pressure.REST_LV and not c.went then
            standEnd(c, "WINDED TEST NOT RUN: " .. c.name .. " got their breath back before they had to choose" .. detail .. ". Press again")
        elseif c.went and st.prRest == "stand" and st.stand and not st.gapping then
            local z = c.made[1]
            local dot = body:getDotWithForwardDirection(z:getX(), z:getY())
            if c.crept then
                standEnd(c, "WINDED TEST FAIL: " .. c.name .. " crept away from a zombie that was coming for them" .. detail)
            elseif nearest < RT.WIND_NEED then
                standEnd(c, "WINDED TEST FAIL: " .. c.name .. " stopped to rest with it too near" .. detail)
            elseif dot >= RT.KITE_FACING then
                standEnd(c, "WINDED TEST PASS: " .. c.name .. " backed off " .. HN.round(moved * 10) / 10 ..
                    " tiles and stood facing it to get their breath back, after " .. HN.round(t) .. " s" .. detail)
            elseif c.turnAt ~= nil and t - c.turnAt > 2 then
                standEnd(c, "WINDED TEST FAIL: " .. c.name .. " stopped to rest but did not turn to face it" .. detail)
            else
                c.turnAt = c.turnAt or t
                RT.after(0.25, standStep)
            end
        elseif t >= RT.WIND_S then
            standEnd(c, "WINDED TEST FAIL: " .. (c.went and (c.name .. " backed off, and never stopped to rest") or (c.name .. " never backed off")) ..
                " in " .. RT.WIND_S .. " s" .. detail)
        else
            RT.after(0.25, standStep)
        end
        return
    end
    if c.kite ~= nil then
        -- Kite test and Wall test (v0.2.20): see above RT.kiteTest
        local last = Fight.last
        if last ~= nil and last ~= c.seen and last.id == c.id and last.weapon ~= nil then
            c.seen = last
            if last.hit then c.hits = c.hits + 1 end
        end
        local z = c.made[1]
        local alive = z ~= nil and not z:isDead() and z:getCurrentSquare() ~= nil
        -- (v0.2.24, Joe: "the kite test isn't passing because we made everything else so
        -- good") they knocked it down and stamped it dead before a step back was ever
        -- needed. This one stays on its feet and does not wear down.
        if alive then HN.tryOnce("rt.kiteHealth", function() z:setHealth(RT.KITE_HEALTH) end) end
        if st.backing ~= nil and alive and not st.swinging then
            local dot = body:getDotWithForwardDirection(z:getX(), z:getY())
            if c.face == nil or dot < c.face then c.face = dot end
        end
        if st.walled then c.walled = true end
        local steps, side = (st.backSteps or 0) - c.steps0, (st.backSide or 0) - c.side0
        local facing = c.face ~= nil and (HN.round(c.face * 100) .. " of 100 at the worst") or "not measured"
        local detail = " (blows landed: " .. c.hits .. "; steps back: " .. steps .. ", " .. side .. " of them to one side; back to the wall: " ..
            tostring(c.walled == true) .. "; facing it while stepping back: " .. facing .. "; nearest it came: " ..
            HN.round((c.closest or 99) * 10) / 10 .. " tiles; " .. knew .. ")"
        if st.woundAt ~= c.wound0 then
            standEnd(c, c.title .. " FAIL: the zombie got its teeth or nails into " .. c.name .. detail)
        -- (v0.2.47) Giving ground a step at a time is what this test asks for: only real
        -- flight is "ran". (It also counted being 3 tiles from where they started, which
        -- two honest steps back are.) And a first step has ended once it is over OR a
        -- second has begun: the look need not land in the moment between.
        elseif st.fleeing == true then
            standEnd(c, c.title .. " FAIL: " .. c.name .. " ran instead of holding" .. detail)
        elseif c.kite == "kite" and c.hits >= 1 and (steps >= 2 or (steps >= 1 and st.backing == nil)) then
            if c.face ~= nil and c.face < RT.KITE_FACING then
                standEnd(c, "KITE TEST FAIL: " .. c.name .. " stepped back but turned away from the zombie" .. detail)
            else
                standEnd(c, "KITE TEST PASS: " .. c.name .. " hit the zombie and gave ground facing it, and it never touched them" .. detail)
            end
        elseif c.kite == "wall" and steps > side then
            standEnd(c, "WALL TEST FAIL: " .. c.name .. " stepped straight back toward the wall" .. detail)
        elseif c.kite == "wall" and c.hits >= 1 and (c.walled or side >= 1) and st.backing == nil then
            standEnd(c, "WALL TEST PASS: " .. c.name .. " hit the zombie and did not back into the wall" .. detail)
        elseif not alive then
            standEnd(c, c.title .. " NOT RUN: the zombie was dead or gone before the test had its answer" .. detail .. ". Press again")
        elseif t >= RT.KITE_S then
            if (c.closest or 99) > Fight.STOMP_CLEAR then
                standEnd(c, c.title .. " NOT RUN: the zombie never came close in " .. RT.KITE_S .. " s" .. detail .. ". Press again")
            elseif c.kite == "kite" and steps == 0 and c.walled then
                standEnd(c, "KITE TEST NOT RUN: " .. c.name .. " had something at their back every time" .. detail .. ". Stand them in more open ground")
            else
                standEnd(c, c.title .. " FAIL: no answer in " .. RT.KITE_S .. " s" .. detail)
            end
        else
            RT.after(0.25, standStep)
        end
        return
    end
    local last = Fight.last
    if last ~= nil and last ~= c.before and last.id == c.id and last.weapon ~= nil and last.hit then
        standEnd(c, "STAND TEST PASS: " .. c.name .. " stood their ground and hit the zombie with " .. tostring(last.weapon) ..
            " after " .. HN.round(t) .. " s (they moved " .. HN.round(moved * 10) / 10 .. " tiles)")
        return
    end
    if ran then
        standEnd(c, "STAND TEST FAIL: " .. c.name .. " ran instead of standing (" .. knew .. ")")
        return
    end
    if t < RT.STAND_S then
        RT.after(0.25, standStep)
        return
    end
    local reach = Fight.REACH
    local h = Fight.weapon(c.id, body)
    if h ~= nil then reach = Fight.reach(rec, h) end
    if (c.closest or 99) > reach then
        standEnd(c, "STAND TEST NOT RUN: the zombie never came within reach in " .. RT.STAND_S .. " s (nearest " ..
            HN.round((c.closest or 99) * 10) / 10 .. " tiles; " .. knew .. "). Press again")
    else
        standEnd(c, "STAND TEST FAIL: the zombie came within reach and " .. c.name .. " never hit it (" .. knew ..
            "; stood their ground: " .. tostring(c.stood == true) .. ")")
    end
end

-- (v0.2.23, Joe: "the wall test is too sensitive to which way they are facing") Which
-- way to turn them for the test (v0.2.28: with room for every zombie of it): the way they face if that will do, else the first of
-- the 8 compass ways that does. The ground ahead must be open for RT.STAND_DIST tiles;
-- for the Wall test straight back must be shut (a wall, fence or furniture within two
-- steps), for the Kite test it must be open. Returns the direction, or nil.
-- On command only: at most 9 ways x (5 squares + one look behind).
-- Where the i-th of 'want' zombies goes, facing (ux, uy): side by side across their
-- front, a tile apart (v0.2.27: in rows of five, one behind the other).
local function standSpot(i, want, bx, by, ux, uy)
    local row = math.min(want, 5)
    local off = HN.mod(i - 1, row) + 1 - (row + 1) / 2
    local far = RT.STAND_DIST + math.floor((i - 1) / row)
    return bx + ux * far - uy * off, by + uy * far + ux * off
end

local function standWay(body, st, fx, fy, kite, now, want)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local ways = { { fx, fy } }
    for dx = -1, 1 do
        for dy = -1, 1 do
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 0 then ways[#ways + 1] = { dx / len, dy / len } end
        end
    end
    for w = 1, #ways do
        local ux, uy = ways[w][1], ways[w][2]
        local from, open = body:getCurrentSquare(), true
        for i = 1, RT.STAND_DIST do
            local sq = open and getCell():getGridSquare(math.floor(bx + ux * i), math.floor(by + uy * i), bz) or nil
            if sq == nil or not sq:isFree(false) or (sq ~= from and from:isBlockedTo(sq)) then open = false else from = sq end
        end
        for i = 1, open and want or 0 do
            local zx, zy = standSpot(i, want, bx, by, ux, uy)
            local sq = getCell():getGridSquare(math.floor(zx), math.floor(zy), bz)
            if sq == nil or not sq:isFree(false) then
                open = false
                break
            end
        end
        if open and kite ~= nil then
            local _, _, way = Fight.backSpot(body, st, bx + ux * RT.STAND_DIST, by + uy * RT.STAND_DIST, now)
            open = (way == "back") == (kite ~= "wall")
        end
        if open then return ux, uy end
    end
    return nil
end

local function standStart(player, crowd, kite)
    local title = crowd and "CROWD TEST" or "STAND TEST"
    local nice = crowd and "Crowd test" or "Stand test"
    if kite == "kite" then title, nice = "KITE TEST", "Kite test" elseif kite == "wall" then title, nice = "WALL TEST", "Wall test"
    elseif kite == "gap" then title, nice = "GAP TEST", "Gap test"
    elseif kite == "winded" then title, nice = "WINDED TEST", "Winded test" end
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, nice .. ": a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, nice .. " NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or Goals.busy(st) then
        RT.say(player, nice .. " NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, nice .. " NOT RUN: turn Invisible on first (debug menu), or the zombies go for you")
        return
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.standBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) == nil then
            RT.say(player, nice .. " NOT RUN: " .. name .. " could not be handed a bat")
            return
        end
        HN.log(title .. ": " .. name .. " had no weapon and was handed a baseball bat")
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local want = crowd and RT.CROWD_N or (kite == "gap" and 3 or 1)
    local made = {}
    local now = HN.now()
    local ux, uy = standWay(body, st, fx, fy, kite, now, want)
    if ux == nil then
        local why = "no open ground for " .. RT.STAND_DIST .. " tiles any way from " .. name ..
            (want > 1 and (" with room for " .. want .. " zombies") or "")
        if kite == "wall" then
            why = name .. " has no wall or fence within two steps with " .. RT.STAND_DIST .. " tiles of open ground the other way. Stand them next to one"
        elseif kite ~= nil then
            why = "no open ground both in front of and behind " .. name .. ". Stand them further from walls"
        end
        RT.say(player, nice .. " NOT RUN: " .. why)
        return
    end
    fx, fy = ux, uy
    for i = 1, want do
        local zx, zy = standSpot(i, want, bx, by, fx, fy)
        local sq = getCell():getGridSquare(math.floor(zx), math.floor(zy), bz)
        if sq ~= nil and sq:isFree(false) then
            local z = HN.tryOnce("rt.standZombie", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
            if z ~= nil then
                made[#made + 1] = z
                HN.tryOnce("rt.standTurn", function()
                    z:faceLocationF(bx, by)
                    Chase.seat(z, rec, now, bx, by, bz)
                    -- (the Kite and Wall tests: it must outlast the first blows, or there is nothing to step back from)
                    -- (v0.2.24: and is never knocked down, see standStep)
                    if kite ~= nil then
                        z:setHealth(RT.KITE_HEALTH)
                        if kite ~= "gap" and kite ~= "winded" then Fight.noKnock = z end
                    end
                end)
            end
        end
    end
    if #made < want then
        removeZombies(made)
        Fight.noKnock = nil
        RT.say(player, nice .. " NOT RUN: no free ground " .. RT.STAND_DIST .. " tiles in front of " .. name .. " for " .. want ..
            " zombie(s). Turn them toward open ground first")
        return
    end
    HN.tryOnce("rt.standFace", function() body:faceLocationF(bx + fx * RT.STAND_DIST, by + fy * RT.STAND_DIST) end)
    -- (v0.2.28) the new zombies go into the shared list now, and they look once they have
    -- turned: before, the first look missed them and the next came 2 s later
    HN.tryOnce("flee.scan", Flee.scan)
    st.zLookAt = now + 300
    -- (v0.2.36) a zombie given several times the health teaches them nothing about zombies
    local sizeKeep, zs = nil, nil
    if kite ~= nil then
        sizeKeep, zs = sizeHold(rec), {}
        for i = 1, #made do zs[i] = made[i] end
    end
    more.stand = { id = id, name = name, player = player, made = made, start = HN.now(), crowd = crowd, title = title, sizeKeep = sizeKeep, zs = zs,
        x = bx, y = by, before = Fight.last, kite = kite, seen = Fight.last, hits = 0,
        steps0 = st.backSteps or 0, side0 = st.backSide or 0, wound0 = st.woundAt }
    if kite == "gap" then
        -- the choice is what is tested, not how fast it gets there: half way between their lines
        local up1, up2 = Pressure.lines(Pressure.takes(rec))
        st.pr, st.prBand, st.prBandAt, st.prBroke, st.prAfter, st.prGap = (up1 + up2) / 2, 1, now, nil, want, nil
        HN.log("GAP TEST: " .. name .. "'s pressure is set to " .. HN.round(st.pr) .. ", past their first line")
    elseif kite == "winded" then
        -- (v0.2.32) their breath is what is tested: set under the game's second line, and put back after
        more.stand.breath0 = Breath.get(st)
        Pressure.reset(st)
        Breath.set(rec, st, RT.WIND_BREATH)
        HN.log("WINDED TEST: " .. name .. "'s breath is set to " .. HN.round(RT.WIND_BREATH * 100) .. " (it was " ..
            HN.round(more.stand.breath0 * 100) .. ", and is put back after)")
    end
    RT.say(player, nice .. ": " .. want .. " zombie(s) " .. RT.STAND_DIST .. " tiles in front of " .. name .. "; the answer comes in under " ..
        (kite == "gap" and RT.GAP_S or kite == "winded" and RT.WIND_S or kite ~= nil and RT.KITE_S or (crowd and RT.CROWD_S or RT.STAND_S)) .. " s")
    HN.log(title .. ": made " .. want .. " zombie(s) " .. RT.STAND_DIST .. " tiles in front of " .. name .. " and set them after them; nothing is held")
    RT.after(0.25, standStep)
end

function RT.standTest(player) standStart(player, false) end
function RT.crowdTest(player) standStart(player, true) end

-- Kite test and Wall test (v0.2.20, combat-plan.md piece 11, stage P2; one press each).
-- The Stand test's scene: the survivor nearest the player, standing with nothing to
-- do, you invisible, a bat handed over if they have no weapon, one zombie 5 tiles in
-- front set after them. The zombie is given RT.KITE_HEALTH health so it outlasts the
-- first blows. Nothing is held and nobody is told what to do.
--  * KITE TEST PASS: a blow landed, they stepped back from it at least once and the
--    step ended, they faced it while stepping (never under RT.KITE_FACING), and it
--    never wounded them. FAIL: wounded, ran, or turned away while stepping back.
--  * WALL TEST (stand them with their back a step or two from a wall or fence): NOT
--    RUN unless straight back is shut. PASS: a blow landed and they either stepped
--    back to one side or stood with their back to the wall. FAIL: a step straight
--    back, wounded, or ran.
--  Every line ends with the numbers: blows, steps, facing, how near it came.
-- Call rate: on command only; one look every 1/4 s for at most RT.KITE_S s.
RT.KITE_S = 45
RT.KITE_HEALTH = 6
RT.KITE_FACING = 0.5
function RT.kiteTest(player) standStart(player, false, "kite") end
function RT.wallTest(player) standStart(player, false, "wall") end

-- Gap test (v0.2.26, combat-plan.md piece 11, stage P3; one press). The same scene in
-- open ground with three zombies, and their pressure set past their first line.
--  * PASS: they went, got the nearest one RT.GAP_NEED tiles off or more, stopped and
--    turned to face them. FAIL: wounded, never went, never stopped, turned too soon or
--    did not turn. NOT RUN: it broke them on the way (some people are like that).
-- Call rate: on command only; one look every 1/4 s for at most RT.GAP_S s.
RT.GAP_S = 30
RT.GAP_NEED = 6             -- (v0.2.30: they aim for 8)
function RT.gapTest(player) standStart(player, false, "gap") end

-- Winded test (v0.2.32, combat-plan.md piece 11, stage P4; one press). The Stand test's
-- scene in open ground: one zombie 5 tiles in front, set after them, and their breath
-- set to RT.WIND_BREATH (the game's High Exertion). Nothing is held.
--  * PASS: they backed off, stopped with it RT.WIND_NEED tiles off or more, and stood
--    facing it to rest. FAIL: wounded, never backed off, never stopped, stopped too
--    near, did not turn, or crept. NOT RUN: it broke them, or their breath came back.
--  It does not wait for the rest to end: that takes minutes. Their breath is put back.
-- Call rate: on command only; one look every 1/4 s for at most RT.WIND_S s.
RT.WIND_S = 40
RT.WIND_NEED = 8
RT.WIND_BREATH = 0.4
function RT.windedTest(player) standStart(player, false, "winded") end

-- Stomp test (v0.2.17, combat-plan.md stage 2; one press). The survivor nearest the
-- player must stand with nothing to do, and you must be invisible. One zombie is made
-- RT.STOMP_DIST tiles in front of them, set after them (the game's target and our
-- chase list, as the Stand test does) and knocked down with the game's own call
-- (IsoZombie.knockDown), and noted as the one they knocked down, as their own shove
-- would. Nothing is held and nobody is told to do anything: the survivor should walk
-- up and stamp on it until it is dead.
--  * STOMP TEST PASS: it died under their foot, and after every stomp its health had
--    fallen by what the game's sum says. It prints how many stomps, how many on the
--    head, the first one's numbers, their shoes, and whether the stomp landed on the
--    move's own moment or on the clock.
--  * FAIL: the sum was off; or it was never stamped on (with why they did not go:
--    how many others on their feet they know of, and how many they would face); or
--    it got back up first.
--  * NOT RUN: busy, no free ground, not invisible, or the zombie would not go down.
-- Call rate: on command only; one look every 1/4 s for at most RT.STOMP_S s.
RT.STOMP_DIST = 2
RT.STOMP_S = 25
RT.STOMP_DOWN_S = 4 -- the zombie must be on the floor by then
RT.STOMP_TOL = 0.005

local function stompEnd(c, text)
    local n = removeZombies(c.made)
    more.stomp = nil
    RT.say(c.player, text)
    HN.log("STOMP TEST: removed " .. n .. " test zombie(s)")
end

local function r3(v) return HN.round(v * 1000) / 1000 end

local function stompStep()
    local c = more.stomp
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        stompEnd(c, "STOMP TEST NOT RUN: " .. c.name .. " went away (if they died, the console says so)")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    local z = c.z
    -- every stomp that has landed since the last look (one a look at most: they take about a second each)
    local last = Fight.last
    if last ~= nil and last ~= c.seen and last.id == c.id and last.stomp then
        c.seen = last
        if last.hit then
            c.n = c.n + 1
            if last.head then c.heads = c.heads + 1 end
            if c.first == nil then c.first = last end
            -- the last one can only take what health was left
            local off = math.abs(last.lost - last.expect)
            if last.dead then off = last.lost > last.expect + RT.STOMP_TOL and (last.lost - last.expect) or 0 end
            if off > RT.STOMP_TOL + 0.02 * last.expect and c.bad == nil then c.bad = last end
        else
            c.missed = (c.missed or 0) + 1
            c.missWhy = last.why
        end
    end
    local gone = z:isDead() or z:getCurrentSquare() == nil
    if not gone and z:isOnFloor() then c.down = true end
    if not gone then
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
        if c.far == nil or d > c.far then c.far = d end
    end
    if st.finishing then c.went = true end
    local f = c.first
    local detail = ""
    if f ~= nil then
        local sh = "barefoot"
        local power, shoeName = Fight.shoes(body, c.id)
        if power ~= nil then sh = tostring(shoeName) .. ", stomp power " .. HN.round(power * 100) / 100 end
        detail = " (the first: it lost " .. r3(f.lost) .. ", the game's sum says " .. r3(f.expect) .. "; " ..
            (f.byClock and "landed on the clock, the move's own moment never came" or ("landed on the move's own moment at " .. f.ms .. " ms")) ..
            "; shoes: " .. sh .. ")"
    end
    if gone then
        if c.n == 0 then
            stompEnd(c, "STOMP TEST NOT RUN: the zombie was gone before " .. c.name .. " stamped on it")
        elseif c.bad ~= nil then
            stompEnd(c, "STOMP TEST FAIL: it died after " .. c.n .. " stomp(s), but one took " .. r3(c.bad.lost) ..
                " where the game's sum says " .. r3(c.bad.expect) .. detail)
        else
            stompEnd(c, "STOMP TEST PASS: " .. c.name .. " stamped on the zombie " .. c.n .. " time(s), " .. c.heads ..
                " on the head, and it died after " .. HN.round(t) .. " s; each took what the game's sum says" .. detail)
        end
        return
    end
    if not c.down and t >= RT.STOMP_DOWN_S then
        stompEnd(c, "STOMP TEST NOT RUN: the zombie would not go down in " .. RT.STOMP_DOWN_S .. " s. Press again")
        return
    end
    if c.down and not z:isOnFloor() and c.n == 0 then
        stompEnd(c, "STOMP TEST FAIL: the zombie got back up after " .. HN.round(t) .. " s before " .. c.name ..
            " stamped on it (they went to it: " .. tostring(c.went == true) .. "; the way to it open: " .. tostring(st.wayOk) ..
            "; it lay " .. HN.round((c.far or 0) * 10) / 10 .. " tiles off at the furthest)")
        return
    end
    if t < RT.STOMP_S then
        RT.after(0.25, stompStep)
        return
    end
    if c.n > 0 then
        stompEnd(c, "STOMP TEST FAIL: " .. c.n .. " stomp(s) in " .. RT.STOMP_S .. " s and the zombie is still alive (health " ..
            r3(z:getHealth()) .. ")" .. detail)
    elseif c.went then
        stompEnd(c, "STOMP TEST FAIL: " .. c.name .. " went to the zombie but never stamped on it" ..
            (c.missed ~= nil and (" (" .. c.missed .. " stomp(s) met nothing: " .. tostring(c.missWhy) .. ")") or ""))
    else
        local limit, why = Fight.standLimit(rec, st)
        stompEnd(c, "STOMP TEST FAIL: " .. c.name .. " never went to the zombie on the floor (others on their feet that they know of: " ..
            tostring(st.finishUp or "not counted") .. "; they would face " .. limit .. (why ~= nil and (", " .. why) or "") ..
            "; the way to it open: " .. tostring(st.wayOk) .. "; it lay " .. HN.round(math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY())) * 10) / 10 .. " tiles off)")
    end
end

function RT.stompTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Stomp test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Stomp test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or st.swinging or Goals.busy(st) then
        RT.say(player, "Stomp test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Stomp test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local zx, zy = bx + fx * RT.STOMP_DIST, by + fy * RT.STOMP_DIST
    local sq = getCell():getGridSquare(math.floor(zx), math.floor(zy), bz)
    local z = nil
    if sq ~= nil and sq:isFree(false) then
        z = HN.tryOnce("rt.stompZombie", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
    end
    if z == nil then
        RT.say(player, "Stomp test NOT RUN: no free ground " .. RT.STOMP_DIST .. " tiles in front of " .. name .. ". Turn them toward open ground first")
        return
    end
    -- (v0.2.19: at v0.2.18 one run put the zombie beyond a low fence, and the test failed on the walk round it)
    if HN.tryOnce("rt.stompWay", Fight.wayClear, body, z) ~= true then
        removeZombies({ z })
        RT.say(player, "Stomp test NOT RUN: a fence or wall stands between " .. name .. " and the spot " .. RT.STOMP_DIST .. " tiles in front. Turn them toward open ground first")
        return
    end
    local now = HN.now()
    HN.tryOnce("rt.stompSet", function()
        z:faceLocationF(bx, by)
        z:setTarget(body)
        Chase.seat(z, rec, now, bx, by, bz)
        z:knockDown(false)
    end)
    -- as after their own shove: it is theirs to finish from the moment it starts to go down
    -- (without this an unarmed survivor is off and away before it has hit the floor)
    st.floored = { z = z, at = now }
    st.zLookAt = now
    more.stomp = { id = id, name = name, player = player, made = { z }, z = z, start = getTimestampMs(), seen = Fight.last, n = 0, heads = 0 }
    RT.say(player, "Stomp test: a zombie knocked down " .. RT.STOMP_DIST .. " tiles in front of " .. name .. "; the answer comes in under " .. RT.STOMP_S .. " s")
    HN.log("STOMP TEST: made a zombie " .. RT.STOMP_DIST .. " tiles in front of " .. name .. ", set it after them and knocked it down; nothing is held")
    RT.after(0.25, stompStep)
end

-- Backstep test (v0.2.15, combat-plan.md piece 11, stage P0; one press): the proof the
-- fighting walk rests on, and nothing else. The survivor nearest the player must stand
-- with nothing to do, with RT.BSTEP_DIST free tiles straight behind them. They are told
-- to walk to the spot behind them with the walking-backwards rule switched on.
--  * BACKSTEP TEST PASS: they covered the ground and never turned round to face the way
--    they were going. It prints tiles a second, how many looks found their facing held
--    (v0.2.16) and the game's own walking-backwards flag on, and whether the move played.
--  * FAIL: they turned round (which look, and the held count, the flag and the move say
--    which part let go), or did not cover the ground. NOT RUN: busy, no free ground
--    behind, or a zombie cut in.
--  * (v0.2.16) One more line, "BACKSTEP TEST looks", lists every look: the second it
--    was taken and how far they still faced as at the start (100 = the same way, 0 =
--    side-on, -100 = turned right round). v0.2.15 failed two walks in three in game and
--    its one line could not say when in the walk they had turned.
-- Then they stand with the weapon up for RT.BSTEP_AIM_S s (handed a bat if unarmed):
-- STANCE PASS when the aiming stance's own marker was set.
-- The chased half of this test (a zombie set after them first) is not built yet: it
-- leans on seating a zombie, which the Stand test has still to prove.
-- Call rate: on command only; one look every 1/4 s for at most RT.BSTEP_S s, then one more.
RT.BSTEP_DIST = 3
RT.BSTEP_S = 12
RT.BSTEP_AIM_S = 1.5
RT.BSTEP_MIN = 1.2        -- tiles: less than this is "did not cover the ground". (v0.2.18: was 2. Our walk
                          -- calls it arrived within a tile of the middle of the goal's tile, and since v0.2.16
                          -- the test stops them there, so a good walk covers 1.3 to 2.7 tiles. In Joe's
                          -- v0.2.17 run a clean walk of 1.9 was called a FAIL by this number alone.)
RT.BSTEP_FACING = 0.5     -- facing still within 60 degrees of where they faced at the start

local function bstepFacing(body)
    local x, y = body:getX(), body:getY()
    local fx, fy = body:getDotWithForwardDirection(x + 1, y), body:getDotWithForwardDirection(x, y + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then return 0, 0 end
    return fx / len, fy / len
end

local function bstepClear(c)
    local body = RT.bodies[c.id]
    if body ~= nil and body:getCurrentSquare() ~= nil then
        HN.tryOnce("rt.bstepClear", function()
            Body.setBack(body, nil)
            Body.setAim(body, nil)
        end)
    end
    more.bstep = nil
end

local function bstepStep()
    local c = more.bstep
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        more.bstep = nil
        RT.say(c.player, "BACKSTEP TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    if c.phase == "walk" then
        if st.fleeing then
            bstepClear(c)
            RT.say(c.player, "BACKSTEP TEST NOT RUN: a zombie cut in and " .. c.name .. " left. Press again somewhere quiet")
            return
        end
        local moved = math.sqrt(HN.dist2(body:getX(), body:getY(), c.x, c.y))
        if moved > 0.3 then -- under way
            local fx, fy = bstepFacing(body)
            local dot = fx * c.fx + fy * c.fy -- 1 = still facing as at the start
            c.looks = c.looks + 1
            if c.worst == nil or dot < c.worst then c.worst, c.worstAt = dot, c.looks end
            if HN.tryOnce("rt.bstepFlag", function() return body:isAnimatingBackwards() end) == true then c.flag = c.flag + 1 end
            if HN.tryOnce("rt.bstepHeld", function() return body:isAiming() end) == true then c.held = c.held + 1 end
            c.trail = c.trail .. (c.looks > 1 and ", " or "") .. HN.round(t * 10) / 10 .. " s: " .. HN.round(dot * 100)
            if c.t0 == nil then c.t0, c.m0 = t, moved end
            c.t1, c.m1 = t, moved
        end
        if body:getVariableBoolean(Body.BACK_PLAYED_VAR) == true then c.played = true end
        if rec.goalX ~= nil and t < RT.BSTEP_S then
            RT.after(0.25, bstepStep)
            return
        end
        -- the walk is over: now the stance. They are stopped where they are first, as a
        -- fall stops them (v0.2.16: on arriving too, not only out of time. Our walk calls
        -- it arrived a little short of the spot and the game walks the last of it; with
        -- the backwards walk switched off they would turn round for that last step).
        c.moved, c.walkT = moved, t
        c.arrived = rec.goalX == nil -- (the walk ended by itself; not: time ran out)
        rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
        HN.tryOnce("rt.bstepHalt", function()
            body:getPathFindBehavior2():cancel()
            body:setVariable("bPathfind", false)
            body:setMoving(false)
        end)
        Body.setBack(body, nil)
        body:setVariable(Body.AIM_PLAYED_VAR, false)
        Body.setAim(body, c.kind)
        c.phase = "aim"
        RT.after(RT.BSTEP_AIM_S, bstepStep)
        return
    end
    local aimed = body:getVariableBoolean(Body.AIM_PLAYED_VAR) == true
    bstepClear(c)
    local speed = "no pace measured"
    if c.t0 ~= nil and c.t1 > c.t0 then speed = HN.round((c.m1 - c.m0) / (c.t1 - c.t0) * 100) / 100 .. " tiles a second" end
    local detail = "(their facing was held in " .. c.held .. " of " .. c.looks .. " looks; the game's walking-backwards flag: on in " ..
        c.flag .. " of " .. c.looks .. " looks; the move played: " .. tostring(c.played == true) .. ")"
    local tiles = HN.round(c.moved * 10) / 10
    local walk
    if not c.arrived or c.moved < RT.BSTEP_MIN then
        walk = "BACKSTEP TEST FAIL: " .. c.name .. " covered only " .. tiles .. " of " .. RT.BSTEP_DIST .. " tiles in " .. HN.round(c.walkT) .. " s" ..
            (c.arrived and "" or " and never got there") .. " " .. detail
    elseif c.worst == nil or c.worst < RT.BSTEP_FACING then
        local how = "turned round to face the way they were going"
        if c.worst ~= nil and c.worst >= 0 then how = "turned side-on" end
        if c.worstAt ~= nil then how = how .. " at look " .. c.worstAt .. " of " .. c.looks end
        walk = "BACKSTEP TEST FAIL: " .. c.name .. " walked " .. tiles .. " tiles but " .. how .. " " .. detail
    else
        walk = "BACKSTEP TEST PASS: " .. c.name .. " walked " .. tiles .. " tiles backwards (" .. speed .. ") and never turned round " .. detail
    end
    local stance = "STANCE FAIL: the aiming stance did not play in " .. RT.BSTEP_AIM_S .. " s"
    if aimed then stance = "STANCE PASS: the aiming stance played" end
    RT.say(c.player, stance)
    RT.say(c.player, walk)
    if c.looks > 0 then HN.log("BACKSTEP TEST looks (the second, then how far they still faced as at the start: 100 the same way, 0 side-on, -100 right round): " .. c.trail) end
end

function RT.backstepTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Backstep test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Backstep test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or st.swinging or Goals.busy(st) then
        RT.say(player, "Backstep test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx, fy = bstepFacing(body)
    if fx == 0 and fy == 0 then fx, fy = 0, 1 end
    for i = 1, RT.BSTEP_DIST do
        local sq = getCell():getGridSquare(math.floor(bx - fx * i), math.floor(by - fy * i), bz)
        if sq == nil or not sq:isFree(false) then
            RT.say(player, "Backstep test NOT RUN: no " .. RT.BSTEP_DIST .. " free tiles straight behind " .. name .. ". Turn their back to open ground first")
            return
        end
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.bstepBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) ~= nil then HN.log("BACKSTEP TEST: " .. name .. " had no weapon and was handed a baseball bat") end
    end
    local kind = Fight.stance(Fight.weapon(id, body))
    Body.setPace(body, 0)
    Body.setQuiet(body, false)
    body:setVariable(Body.BACK_PLAYED_VAR, false)
    Body.setBack(body, kind)
    Walk.go(body, rec, st, bx - fx * RT.BSTEP_DIST, by - fy * RT.BSTEP_DIST, bz, nil, nil, "backstep test")
    more.bstep = { id = id, name = name, player = player, start = getTimestampMs(), phase = "walk", kind = kind,
        x = bx, y = by, fx = fx, fy = fy, looks = 0, flag = 0, held = 0, trail = "" }
    RT.say(player, "Backstep test: " .. name .. " walks " .. RT.BSTEP_DIST .. " tiles backwards; the answer comes in under " .. (RT.BSTEP_S + 2) .. " s")
    RT.after(0.25, bstepStep)
end

-- Carry test (v0.2.4, combat-plan.md stage 3; one press). The survivor nearest the
-- player must stand with nothing to do. A hammer is put on the floor RT.CARRY_DIST
-- tiles in front of them and they are sent to pick it up.
-- PASS: it is off the floor and on them, their load went up by its weight, and the
-- game can make the hammer again from what was written down (the way it comes back
-- after a reload, or lands on their corpse). FAIL says which of those did not hold.
-- NOT RUN: no survivor, busy, no free floor in front, or a fright came first.
-- They keep the hammer. A hammer they never reached is taken off the floor again.
-- Call rate: on command only; one look a second for at most RT.CARRY_S s.
RT.CARRY_DIST = 3
RT.CARRY_S = 25
RT.CARRY_ITEM = "Base.Hammer"

local function carryEnd(c, text)
    more.carry = nil
    HN.tryOnce("rt.carryClean", function()
        if Carry.onFloor(c.wio) then
            local sq = c.wio:getSquare()
            sq:transmitRemoveItemFromSquare(c.wio)
            c.wio:removeFromWorld()
            c.wio:removeFromSquare()
        end
    end)
    RT.say(c.player, text)
end

local function carryStep()
    local c = more.carry
    if c == nil then return end
    local body = RT.bodies[c.id]
    local rec = Store.get(c.id)
    if body == nil or rec == nil then
        carryEnd(c, "CARRY TEST NOT RUN: " .. c.name .. "'s body went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    if st.fetch == nil then
        local last = st.fetchLast or {}
        if not last.ok then
            local why = tostring(last.why)
            if why == "a fright came first" then
                carryEnd(c, "CARRY TEST NOT RUN: a fright came first. Press again when it is quiet")
            else
                carryEnd(c, "CARRY TEST FAIL: " .. c.name .. " did not pick it up (" .. why .. ")")
            end
            return
        end
        local gone = not Carry.onFloor(c.wio)
        local has = Carry.count(rec, RT.CARRY_ITEM) - c.had
        local gain = Carry.load(rec) - c.load
        local made = nil
        HN.tryOnce("rt.carryMake", function()
            local e = nil
            for i = 1, #rec.inv do if rec.inv[i].t == RT.CARRY_ITEM then e = rec.inv[i] end end
            local bag = Carry.bag(rec)
            if e == nil and bag ~= nil then
                for i = 1, #bag.n do if bag.n[i].t == RT.CARRY_ITEM then e = bag.n[i] end end
            end
            local item = e ~= nil and Carry.make(e) or nil
            made = item ~= nil and item:getFullType() == RT.CARRY_ITEM
        end)
        local line = "it is " .. (gone and "off the floor" or "STILL on the floor") .. ", they have " .. has ..
            " more hammer(s), their load went up " .. Carry.tenths(gain) .. " (the hammer weighs " .. Carry.tenths(c.w) ..
            "), made again from the record: " .. tostring(made) .. "; carrying " .. Carry.tenths(Carry.load(rec)) ..
            " of " .. Carry.limit(rec)
        HN.log("CARRY TEST: " .. line)
        if gone and has == 1 and gain > 0 and gain <= c.w + 0.001 and made == true then
            carryEnd(c, "CARRY TEST PASS: " .. c.name .. " picked up the hammer and has it on them (carrying " ..
                Carry.tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) .. ")")
        else
            carryEnd(c, "CARRY TEST FAIL: " .. line)
        end
        return
    end
    if t < RT.CARRY_S then
        RT.after(1, carryStep)
        return
    end
    st.fetch = nil
    carryEnd(c, "CARRY TEST FAIL: " .. c.name .. " did not get to the hammer in " .. RT.CARRY_S .. " s")
end

function RT.carryTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Carry test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Carry test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or st.down ~= nil or st.goal ~= nil or st.fetch ~= nil then
        RT.say(player, "Carry test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local cx, cy = math.floor(bx + fx * RT.CARRY_DIST), math.floor(by + fy * RT.CARRY_DIST)
    local sq = getCell():getGridSquare(cx, cy, bz)
    if sq == nil or not sq:isFree(false) then
        RT.say(player, "Carry test NOT RUN: no free floor " .. RT.CARRY_DIST .. " tiles in front of " .. name .. ". Turn them toward open floor first")
        return
    end
    local wio, w = nil, 0
    HN.tryOnce("rt.carryItem", function()
        local item = sq:AddWorldInventoryItem(instanceItem(RT.CARRY_ITEM), 0.5, 0.5, 0)
        wio = item:getWorldItem()
        w = item:getActualWeight()
    end)
    if wio == nil then
        RT.say(player, "Carry test NOT RUN: the hammer could not be put on the floor")
        return
    end
    more.carry = { id = id, name = name, player = player, wio = wio, w = w, start = getTimestampMs(),
        had = Carry.count(rec, RT.CARRY_ITEM), load = Carry.load(rec) }
    local ok, why = Carry.fetch(body, rec, st, wio)
    if not ok then
        carryEnd(more.carry, "CARRY TEST NOT RUN: " .. tostring(why))
        return
    end
    RT.say(player, "Carry test: a hammer " .. RT.CARRY_DIST .. " tiles in front of " .. name .. "; the answer comes in under " .. RT.CARRY_S .. " s")
    HN.log("CARRY TEST: put a hammer at " .. cx .. "," .. cy .. " and sent " .. name .. " for it")
    RT.after(1, carryStep)
end

-- What the nearest survivor carries, in the console (and the first line over your head).
function RT.carryList(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY(), true)
    if id == nil then
        RT.say(player, "No survivor nearby")
        return
    end
    local lines = Carry.list(Store.get(id))
    RT.say(player, lines[1])
    for i = 2, #lines do HN.log(lines[i]) end
    return lines
end

-- Shove test (v0.2.0, combat-plan.md stage 1; one press). Does a survivor shove a
-- zombie off by themselves? The survivor nearest the player must stand with nothing
-- to do. One real zombie is made RT.SHOVE_DIST tiles in front of them and set on them
-- (its own target, as after a hit); the survivor is turned to it and looks now.
-- Nothing is held: they are free to run, and the zombie is free to come.
-- PASS: they shoved it and it took the push (how long after it came within reach is
-- in the line). FAIL: it stood within reach and they never shoved, or the shove did
-- nothing. NOT RUN: it never got within reach in RT.SHOVE_S s (they got away, which
-- is right: press again). The zombie is removed at the end.
-- Turn Invisible on first, or the zombie turns to you.
-- Call rate: on command only; one look every RT.HIT_POLL_S for at most RT.SHOVE_S s.
-- (v0.2.2) Joe's first run: "technically he fled first". At 1.6 tiles she felt it, sprinted
-- and it never reached her: right for her, but then nothing is tested. So the zombie now
-- starts already within arm's reach (0.9 tiles): the moment they notice it they must
-- shove, and then they are free to run.
RT.SHOVE_DIST = 0.9
RT.SHOVE_S = 8

local function shoveEnd(h, text)
    local n = removeZombies(h.made)
    more.shove = nil
    RT.say(h.player, text)
    HN.log("shove test: removed " .. n .. " test zombie(s)")
end

local function shoveStep()
    local h = more.shove
    if h == nil then return end
    local body = RT.bodies[h.id]
    if body == nil then
        shoveEnd(h, "SHOVE TEST NOT RUN: " .. h.name .. "'s body went away")
        return
    end
    local z = h.made[1]
    local t = (getTimestampMs() - h.start) / 1000
    local gone = z:isDead() or z:getCurrentSquare() == nil
    if not gone and h.reachAt == nil then
        local reach = Fight.START_REACH
        if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) <= reach * reach then h.reachAt = getTimestampMs() end
    end
    local last = Fight.last
    if h.landed == nil and last ~= nil and last ~= h.before and last.id == h.id then
        h.landed = last
        h.landedAt = getTimestampMs()
    end
    if h.landed ~= nil and h.landed.hit and not gone then
        local s = zState(z)
        if Fight.PUSHED[s] or z:isStaggerBack() or z:isKnockedDown() then
            local wait = math.floor(h.landedAt - (h.reachAt or h.landedAt))
            if wait < 0 then wait = 0 end
            shoveEnd(h, "SHOVE TEST PASS: " .. h.name .. " shoved the zombie off by themselves, " .. wait ..
                " ms after it came within reach" .. (h.landed.knock and ", and knocked it down" or ""))
            return
        end
    end
    if t < RT.SHOVE_S then
        RT.after(RT.HIT_POLL_S, shoveStep)
        return
    end
    local st = RT.walkState(h.id)
    if h.landed ~= nil and h.landed.hit then
        shoveEnd(h, "SHOVE TEST FAIL: " .. h.name .. " shoved, but the zombie did not take the push")
    elseif h.landed ~= nil then
        shoveEnd(h, "SHOVE TEST FAIL: " .. h.name .. "'s shove met nothing (" .. tostring(h.landed.why) .. ")")
    elseif h.reachAt == nil then
        shoveEnd(h, "SHOVE TEST NOT RUN: the zombie was never within reach of " .. h.name .. ". Press again")
    else
        shoveEnd(h, "SHOVE TEST FAIL: the zombie stood within reach and " .. h.name .. " never shoved it (they " ..
            (st.zAware and "knew of it" or "did not know of it") .. "; it was after them: " ..
            tostring(not gone and Fight.after(z, body, h.id)) .. ")")
    end
end

function RT.shoveTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Shove test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Shove test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or not Fight.free(body, st, id) then
        RT.say(player, "Shove test NOT RUN: " .. name .. " is busy (walking, fleeing or down). Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Shove test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local zx, zy = bx + fx * RT.SHOVE_DIST, by + fy * RT.SHOVE_DIST
    local sq = getCell():getGridSquare(math.floor(zx), math.floor(zy), bz)
    if sq == nil or not sq:isFree(false) then
        RT.say(player, "Shove test NOT RUN: no free ground in front of " .. name .. ". Turn them toward open ground first")
        return
    end
    local z = HN.tryOnce("rt.shoveZombie", function()
        return createZombie(zx, zy, bz, nil, 0, IsoDirections.S)
    end)
    if z == nil then
        RT.say(player, "Shove test NOT RUN: the zombie could not be made")
        return
    end
    HN.tryOnce("rt.shoveTurn", function()
        z:faceLocationF(bx, by)
        z:setTarget(body)
        body:faceLocationF(zx, zy)
    end)
    st.zLookAt = HN.now()
    more.shove = { id = id, name = name, player = player, made = { z }, start = getTimestampMs(), before = Fight.last }
    RT.say(player, "Shove test: a zombie right on " .. name .. "; the answer comes in under " .. RT.SHOVE_S .. " s")
    HN.log("SHOVE TEST: made a zombie " .. RT.SHOVE_DIST .. " tiles in front of " .. name .. " and set it on them")
    RT.after(RT.HIT_POLL_S, shoveStep)
end
-- the survivor of a running Hit test stands still, and no zombie is sent after them
local heldBefore = Chase.holdHook -- (v0.3.42: somebody sitting in a car, HN_Ride)
Chase.holdHook = function(body)
    return (heldBefore ~= nil and heldBefore(body) == true)
        or (more.hit ~= nil and RT.bodies[more.hit.id] == body) or (more.bite ~= nil and RT.bodies[more.bite.id] == body)
        or (more.shot ~= nil and RT.bodies[more.shot.id] == body) -- (v0.2.70: the Shot test)
        or (more.weapon ~= nil and more.weapon.held == true and RT.bodies[more.weapon.id] == body)
end

-- Indoors test (v0.1.101, brain-review.md gap 3; one press). The survivor nearest the
-- player must stand indoors with nothing to do, where they can see some ground
-- outside (by a window). One real zombie is made on that ground, RT.STAY_NEAR to
-- RT.STAY_FAR tiles from them, and they are turned to see it.
-- PASS: they stay in the building (it says whether they stepped back out of its
-- sight or kept still). FAIL: they left the building, ran for it, or never noticed.
-- NOT RUN: outdoors, busy, no ground outside in view, or an outside door near them
-- stands open (then leaving is right). The zombie is removed at the end.
-- Call rate: on command only. Finding the spot: at most 13 x 13 squares read once,
-- one line check for each that is outdoors and free. Watching: one check a second
-- for RT.STAY_S s.
RT.STAY_NEAR = 4
RT.STAY_FAR = 6
RT.STAY_S = 8

local function stayEnd(c, text)
    local n = removeZombies(c.made)
    more.stay = nil
    RT.say(c.player, text)
    HN.log("indoors test: removed " .. n .. " test zombie(s)")
end

local function stayStep()
    local c = more.stay
    if c == nil then return end
    local body = RT.bodies[c.id]
    if body == nil then
        stayEnd(c, "INDOORS TEST NOT RUN: " .. c.name .. "'s body went away")
        return
    end
    local st = RT.walkState(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    local sq = body:getCurrentSquare()
    if sq == nil or sq:getRoom() == nil then
        stayEnd(c, "INDOORS TEST FAIL: " .. c.name .. " left the building (now at " .. math.floor(body:getX()) .. "," .. math.floor(body:getY()) .. ")")
        return
    end
    if st.shelter ~= nil and st.shelter.inside then c.stayed = true end
    if st.fleeing and not c.stayed then
        stayEnd(c, "INDOORS TEST FAIL: " .. c.name .. " ran for it instead of staying in")
        return
    end
    if t < RT.STAY_S then
        RT.after(1, stayStep)
        return
    end
    if c.stayed then
        local moved = math.sqrt(HN.dist2(body:getX(), body:getY(), c.x0, c.y0))
        local how = "kept still"
        if moved >= 1 then how = "stepped back " .. HN.round(moved) .. " tile(s)" end
        stayEnd(c, "INDOORS TEST PASS: " .. c.name .. " stayed in the building with a zombie outside (" .. how .. ")")
    else
        stayEnd(c, "INDOORS TEST FAIL: " .. c.name .. " never noticed the zombie (the flee test says why)")
    end
end

function RT.stayTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Indoors test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Indoors test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    local here = body:getCurrentSquare()
    if here == nil or here:getRoom() == nil then
        RT.say(player, "Indoors test NOT RUN: " .. name .. " is outdoors. Send them into a house, next to a window")
        return
    end
    if rec.goalX ~= nil or st.fleeing then
        RT.say(player, "Indoors test NOT RUN: " .. name .. " is busy (walking or fleeing). Wait until they stand still")
        return
    end
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    if Walk.openDoorOut(bx, by, bz, Flee.STAY_DOOR) ~= nil then
        RT.say(player, "Indoors test NOT RUN: an outside door near " .. name .. " stands open (then leaving is right). Shut it first")
        return
    end
    -- ground outside that they can see from where they stand, nearest ring first
    local cell = getCell()
    local sx, sy = nil, nil
    for r = RT.STAY_NEAR, RT.STAY_FAR do
        for dx = -r, r do
            for dy = -r, r do
                if sx == nil and (dx == -r or dx == r or dy == -r or dy == r) then
                    local sq = cell:getGridSquare(bx + dx, by + dy, bz)
                    if sq ~= nil and sq:getRoom() == nil and sq:isFree(false)
                            and tostring(LosUtil.lineClear(cell, bx, by, bz, bx + dx, by + dy, bz, false)) ~= "Blocked" then
                        sx, sy = bx + dx, by + dy
                    end
                end
            end
        end
    end
    if sx == nil then
        RT.say(player, "Indoors test NOT RUN: " .. name .. " can't see any ground outside within " .. RT.STAY_FAR .. " tiles. Stand them by a window")
        return
    end
    local z = HN.tryOnce("rt.stayZombie", function()
        return createZombie(sx + 0.5, sy + 0.5, bz, nil, 0, IsoDirections.S)
    end)
    if z == nil then
        RT.say(player, "Indoors test NOT RUN: the zombie could not be made")
        return
    end
    HN.tryOnce("rt.stayFace", function() body:faceLocationF(sx + 0.5, sy + 0.5) end)
    st.zLookAt = HN.now()
    more.stay = { id = id, name = name, player = player, made = { z }, start = getTimestampMs(),
                  x0 = body:getX(), y0 = body:getY() }
    local d = math.sqrt(HN.dist2(bx, by, sx, sy))
    RT.say(player, "Indoors test: a zombie outside, " .. HN.round(d) .. " tiles from " .. name .. "; the answer comes in under " .. (RT.STAY_S + 2) .. " s")
    HN.log("INDOORS TEST: made a zombie at " .. sx .. "," .. sy .. ", outside, " .. HN.round(d) .. " tiles from " .. name ..
        " and in their view; watching for " .. RT.STAY_S .. " s")
    RT.after(1, stayStep)
end

-- Way-back test (v0.1.102, brain-review.md gap 2; one press). The survivor nearest the
-- player must stand outdoors with nothing to do and RT.BACK_GOAL tiles of open ground
-- straight in front of them. They are sent to the far end, and RT.BACK_ZOMBIES real
-- zombies are made RT.BACK_AT tiles along the way. When they meet them and flee, the
-- zombies are taken away, so that they soon feel safe again; the test then says what
-- they do about going back.
-- PASS: they go round where the zombies were, or wait. FAIL: they walk straight back
-- through it, or never fled. NOT RUN: indoors, busy, no open ground, or still
-- fleeing at the end.
-- Call rate: on command only; one check a second for at most RT.BACK_S s.
RT.BACK_GOAL = 22
RT.BACK_AT = 10
RT.BACK_ZOMBIES = 2
RT.BACK_MEET_S = 30     -- they must have met the zombies by then
RT.BACK_S = 80

local function backEnd(c, text)
    local n = removeZombies(c.made)
    more.back = nil
    RT.say(c.player, text)
    HN.log("way-back test: removed " .. n .. " test zombie(s)")
end

local function backWatch()
    local c = more.back
    if c == nil then return end
    local body = RT.bodies[c.id]
    if body == nil then
        backEnd(c, "WAY-BACK TEST NOT RUN: " .. c.name .. "'s body went away")
        return
    end
    local st, rec = RT.walkState(c.id), Store.get(c.id)
    local t = (getTimestampMs() - c.start) / 1000
    if not c.fled then
        if st.fleeing then
            c.fled = true
            local n = removeZombies(c.made)
            HN.log("way-back test: " .. c.name .. " met the zombies and fled; " .. n .. " taken away, waiting for them to feel safe again")
        elseif t >= RT.BACK_MEET_S then
            backEnd(c, "WAY-BACK TEST FAIL: " .. c.name .. " never fled from the zombies on their way")
            return
        end
    elseif not st.fleeing then
        local goal = c.gx .. "," .. c.gy
        if st.bkRound then
            backEnd(c, "WAY-BACK TEST PASS: " .. c.name .. " goes back to " .. goal .. " round where the zombies were (by " ..
                tostring(rec.goalX) .. "," .. tostring(rec.goalY) .. ")")
        elseif st.bkWait then
            backEnd(c, "WAY-BACK TEST PASS: " .. c.name .. " waits instead of walking back to where the zombies were")
        elseif rec.goalX == c.gx and rec.goalY == c.gy then
            backEnd(c, "WAY-BACK TEST FAIL: " .. c.name .. " walks straight back to " .. goal .. ", through where the zombies were")
        else
            backEnd(c, "WAY-BACK TEST FAIL: " .. c.name .. " feels safe but is not going back, round, or waiting")
        end
        return
    end
    if t >= RT.BACK_S then
        backEnd(c, "WAY-BACK TEST NOT RUN: " .. c.name .. " is still fleeing after " .. RT.BACK_S .. " s (other zombies about?)")
        return
    end
    RT.after(1, backWatch)
end

function RT.backTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Way-back test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Way-back test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    local here = body:getCurrentSquare()
    if here == nil or here:getRoom() ~= nil then
        RT.say(player, "Way-back test NOT RUN: " .. name .. " is indoors. Send them out onto open ground first")
        return
    end
    if rec.goalX ~= nil or st.fleeing then
        RT.say(player, "Way-back test NOT RUN: " .. name .. " is busy (walking or fleeing). Wait until they stand still")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local cell = getCell()
    local gx, gy = math.floor(bx + fx * RT.BACK_GOAL), math.floor(by + fy * RT.BACK_GOAL)
    local zx, zy = math.floor(bx + fx * RT.BACK_AT), math.floor(by + fy * RT.BACK_AT)
    local gsq, zsq = cell:getGridSquare(gx, gy, bz), cell:getGridSquare(zx, zy, bz)
    if gsq == nil or zsq == nil or not gsq:isFree(false) or not zsq:isFree(false) or gsq:getRoom() ~= nil or zsq:getRoom() ~= nil
            or tostring(LosUtil.lineClear(cell, math.floor(bx), math.floor(by), bz, gx, gy, bz, false)) == "Blocked" then
        RT.say(player, "Way-back test NOT RUN: " .. name .. " needs " .. RT.BACK_GOAL .. " tiles of open ground straight in front of them")
        return
    end
    local made = {}
    for _ = 1, RT.BACK_ZOMBIES do
        local sq = Body.findFreeSquare(zx, zy, bz, 0, 1)
        if sq ~= nil and sq:getRoom() == nil then
            local z = HN.tryOnce("rt.backZombie", function()
                return createZombie(sq:getX() + 0.5, sq:getY() + 0.5, bz, nil, 0, IsoDirections.S)
            end)
            if z ~= nil then made[#made + 1] = z end
        end
    end
    if #made == 0 then
        RT.say(player, "Way-back test NOT RUN: the zombies could not be made")
        return
    end
    Sound.newOrder(body, st)
    Walk.goPlanned(body, rec, st, gx, gy, bz)
    more.back = { id = id, name = name, player = player, made = made, start = getTimestampMs(), fled = false, gx = gx, gy = gy }
    RT.say(player, "Way-back test: " .. name .. " is sent " .. RT.BACK_GOAL .. " tiles ahead, past " .. #made .. " zombies; the answer comes in under " .. RT.BACK_S .. " s")
    HN.log("WAY-BACK TEST: " .. name .. " sent to " .. gx .. "," .. gy .. "; made " .. #made .. " zombie(s) at " .. zx .. "," .. zy ..
        " on their way; watching for at most " .. RT.BACK_S .. " s")
    RT.after(1, backWatch)
end

-- Come-out test (v0.1.103, brain-review.md gap 4; one press). If the survivor nearest
-- the player is hiding already, it watches them. Otherwise it first runs the hide
-- test (they must stand outdoors near a house), and takes over when that ends with
-- them hiding and its zombies removed.
-- PASS: they looked out of a window first, saw nothing, and came out. FAIL: they
-- came out with no look though they knew a window, or never got to it. NOT RUN: no
-- window they know of in that house, they were found and fled, or they are still
-- hiding at the end (zombies or noise about).
-- Call rate: on command only; one check a second for at most RT.OUT_S s after the
-- hide test.
RT.OUT_S = 100

local function outEnd(c, text)
    more.out = nil
    RT.say(c.player, text)
end

local function outWatch()
    local c = more.out
    if c == nil then return end
    local body = RT.bodies[c.id]
    if body == nil then
        outEnd(c, "COME-OUT TEST NOT RUN: " .. c.name .. "'s body went away")
        return
    end
    local st = RT.walkState(c.id)
    local sh = st.shelter
    if c.phase == "hide" then
        if hide ~= nil then
            RT.after(1, outWatch) -- the hide test is still running
            return
        end
        if sh == nil or sh.stage == "going" then
            outEnd(c, "COME-OUT TEST NOT RUN: the hide test did not end with " .. c.name .. " hiding")
            return
        end
        c.phase, c.start = "watch", getTimestampMs()
        HN.log("come-out test: " .. c.name .. " is hiding and the zombies are gone; watching for at most " .. RT.OUT_S .. " s")
    end
    local t = (getTimestampMs() - c.start) / 1000
    if sh ~= nil and sh.stage == "peek" then c.wx, c.wy = sh.px, sh.py end
    if st.fleeing and sh == nil then
        outEnd(c, "COME-OUT TEST NOT RUN: " .. c.name .. " left the hiding place (found, or fled)")
        return
    end
    if not st.fleeing then
        local how = st.outHow
        local secs = math.floor(t + 0.5)
        if how == "looked out first" then
            outEnd(c, "COME-OUT TEST PASS: " .. c.name .. " looked out of the window at " .. tostring(c.wx) .. "," .. tostring(c.wy) ..
                ", saw nothing, and came out after " .. secs .. " s")
        elseif how == "the window could not be reached" then
            outEnd(c, "COME-OUT TEST FAIL: " .. c.name .. " set off for the window at " .. tostring(c.wx) .. "," .. tostring(c.wy) ..
                " but never got to it, and came out without the look")
        elseif how == "no look" or how == nil then
            outEnd(c, "COME-OUT TEST FAIL: " .. c.name .. " came out after " .. secs .. " s without looking out first")
        else
            outEnd(c, "COME-OUT TEST NOT RUN: " .. c.name .. " came out after " .. secs .. " s with no look: " .. how ..
                ". Try a house with windows")
        end
        return
    end
    if t >= RT.OUT_S then
        outEnd(c, "COME-OUT TEST NOT RUN: " .. c.name .. " is still hiding after " .. RT.OUT_S .. " s (zombies or noise about?)")
        return
    end
    RT.after(1, outWatch)
end

function RT.outTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Come-out test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Come-out test NOT RUN: no survivor nearby")
        return
    end
    local name = Store.fullName(Store.get(id))
    local sh = RT.walkState(id).shelter
    if sh ~= nil and sh.stage ~= "going" then
        more.out = { id = id, name = name, player = player, phase = "watch", start = getTimestampMs() }
        RT.say(player, "Come-out test: " .. name .. " is hiding; the answer comes in under " .. RT.OUT_S .. " s")
        RT.after(1, outWatch)
        return
    end
    -- not hiding yet: the hide test first (its own lines say why when it does not run)
    RT.hideTest(player)
    if hide == nil then
        RT.say(player, "Come-out test NOT RUN: it starts with the hide test, and that did not run")
        return
    end
    more.out = { id = id, name = name, player = player, phase = "hide", start = getTimestampMs() }
    HN.log("COME-OUT TEST: the hide test first; then watching " .. name .. " come out")
    RT.after(1, outWatch)
end

-- Drink test (v0.1.106, one press; Joe's rule: each new feature gets a button that
-- sets up the scene and says PASS or FAIL). The nearest survivor is made Thirsty
-- and thinks at once; the test watches the goal. PASS: they drank (where, and their
-- thirst before and after). FAIL: they gave up ("finds no water nearby"). NOT RUN:
-- no survivor, the body went away, or nothing came of it in RT.DRINK_S seconds.
-- Stand them in or near a house with a working tap (before the water is shut off).
-- Call rate: on command only; one look a second for at most RT.DRINK_S s.
RT.DRINK_S = 180
RT.EAT_S = 180
RT.SLEEP_S = 180

-- (v0.1.110) the drink and eat tests share one watcher. t = { key = "drink", title =
-- "Drink", TITLE = "DRINK", need = "thirst", value = 0.26, made = "Thirsty", noun =
-- "drink", secs = RT.DRINK_S }; the running test is more[t.key].
local GOAL_TESTS = {
    drink = { key = "drink", title = "Drink", TITLE = "DRINK", need = "thirst", value = 0.26, made = "Thirsty", noun = "drink" },
    eat = { key = "eat", title = "Eat", TITLE = "EAT", need = "hunger", value = 0.30, made = "Hungry", noun = "meal" },
    -- (v0.1.114) a pass is lying down on a bed (a night's sleep is too long to wait for)
    sleep = { key = "sleep", title = "Sleep", TITLE = "SLEEP", need = "fatigue", value = 0.71, made = "Tired", noun = "bed",
              lying = true },
    -- (v0.2.91) dead tired: a pass is lying down where they stand
    floor = { key = "sleep", title = "Dead tired", TITLE = "DEAD TIRED", need = "fatigue", value = 0.95, made = "Ridiculously Tired",
              noun = "lying down", lying = true, here = true },
}

-- (v0.2.94) Did the eating and drinking moves play? HN_Meal keeps the list for a test
-- (HN.Meal.seen, set when it starts). Returns true or false, and the words for it.
RT.LIE_S = 12
function RT.mealShown(id)
    local list, words, ok = HN.Meal.seen or {}, {}, true
    for i = 1, #list do
        if list[i].id == id then
            words[#words + 1] = list[i].move .. (list[i].played and "" or " (did not play)")
            if not list[i].played then ok = false end
        end
    end
    if #words == 0 then return false, "no move was shown" end
    if ok then return true, "moves shown: " .. table.concat(words, ", ") end
    return false, "a move did not play: " .. table.concat(words, ", ") .. ". New moves need the game restarted once"
end

local function goalTestEnd(c, text)
    more[c.t.key] = nil
    HN.Meal.seen = nil
    RT.say(c.player, text)
end

local function goalTestWatch(key)
    local c = more[key]
    if c == nil then return end
    local t = c.t
    if RT.bodies[c.id] == nil then
        goalTestEnd(c, t.TITLE .. " TEST NOT RUN: " .. c.name .. "'s body went away")
        return
    end
    local st = RT.walkState(c.id)
    if t.lying and st.goal ~= nil and st.goal.name == t.key and st.goal.lying ~= nil and (not t.here or st.goal.floor) then
        -- (v0.2.94) on the ground: down, over and asleep, each move handing on to the next
        if t.here and tostring(RT.bodies[c.id]:getVariableString(Goals.FLOOR_VAR)) ~= "sleep" then
            c.laidAt = c.laidAt or getTimestampMs()
            if getTimestampMs() - c.laidAt < RT.LIE_S * 1000 then return RT.after(1, function() goalTestWatch(key) end) end
            return goalTestEnd(c, t.TITLE .. " TEST FAIL: " .. c.name .. " is asleep, but the lying down did not play through (it stopped at \"" ..
                tostring(RT.bodies[c.id]:getVariableString(Goals.FLOOR_VAR)) .. "\"). New moves need the game restarted once")
        end
        goalTestEnd(c, t.TITLE .. " TEST PASS: " .. tostring(st.goal.lieText))
        return
    end
    local last = st.gLast
    if last ~= nil and last.at ~= nil and last.at >= c.startGame and last.name == t.key then
        local shown, why = RT.mealShown(c.id)
        if last.ok and not t.lying and not shown then
            goalTestEnd(c, t.TITLE .. " TEST FAIL: " .. tostring(last.text) .. ", but " .. why)
        elseif last.ok then
            goalTestEnd(c, t.TITLE .. " TEST PASS: " .. tostring(last.text) .. (t.lying and "" or "; " .. why))
        else
            goalTestEnd(c, t.TITLE .. " TEST FAIL: " .. tostring(last.text))
        end
        return
    end
    if (getTimestampMs() - c.start) / 1000 >= c.secs then
        local where = "no goal"
        if st.goal ~= nil then where = "still at it (" .. tostring(st.goal.stage) .. ")" end
        goalTestEnd(c, t.TITLE .. " TEST NOT RUN: no " .. t.noun .. " after " .. c.secs .. " s, " .. where .. ". Zombies about, or a big house?")
        return
    end
    RT.after(1, function() goalTestWatch(key) end)
end

local function goalTest(t, secs, player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, t.title .. " test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, t.title .. " test NOT RUN: no survivor nearby")
        return
    end
    local rec = Store.get(id)
    local st = RT.walkState(id)
    local name = Store.fullName(rec)
    if Goals.busy(st) then
        RT.say(player, t.title .. " test NOT RUN: " .. name .. " is busy getting away from something")
        return
    end
    if rec.gNo ~= nil then rec.gNo[t.key] = nil end -- (a rest from an earlier search does not count)
    local nowN = Needs.now()
    if Needs.value(rec, t.need, nowN) < t.value then Needs.set(rec, t.need, t.value, nowN) end
    if t.here then
        Goals.drop(st, "a test")
        st.sleepHere = true -- (HN_Goals: no bed is looked for)
    end
    Goals.news(id)
    st.gThinkAt = nil
    HN.Meal.seen = {}
    more[t.key] = { t = t, secs = secs, id = id, name = name, player = player, start = getTimestampMs(), startGame = HN.now() }
    HN.log(t.TITLE .. " TEST: " .. name .. " is made " .. t.made .. "; watching for a " .. t.noun .. ", at most " .. secs .. " s")
    RT.say(player, t.title .. " test: " .. name .. " is " .. t.made .. " now; the answer comes in under " .. secs .. " s")
    RT.after(1, function() goalTestWatch(t.key) end)
end

function RT.drinkTest(player) goalTest(GOAL_TESTS.drink, RT.DRINK_S, player) end

-- Eat test (v0.1.110): the same for food. The nearest survivor is made Hungry. PASS:
-- they ate (what, from where, hunger before and after). Stand them in or near a house
-- with food in the kitchen.
function RT.eatTest(player) goalTest(GOAL_TESTS.eat, RT.EAT_S, player) end

-- Sleep test (v0.1.114): the nearest survivor is made Tired. PASS: they lie down on a
-- bed (where, and how tired). They then sleep on; fire a shot or walk up to wake them.
function RT.sleepTest(player) goalTest(GOAL_TESTS.sleep, RT.SLEEP_S, player) end

-- Dead tired test (v0.2.91, living-plan.md L2): the nearest survivor is made Ridiculously
-- Tired and is to have no bed in reach. PASS: they lie down on the spot. They sleep on.
RT.FLOOR_S = 30
function RT.floorTest(player) goalTest(GOAL_TESTS.floor, RT.FLOOR_S, player) end

-- Starve test (v0.2.91, living-plan.md L2; one press). What the last level of hunger and
-- of thirst does to a body.
--  * On a scratch copy, at once: the clock is run on until it dies, once of thirst and
--    once of hunger. Each must take the hours the game's own sum gives for this world.
--  * On the survivor nearest you, for RT.STARVE_MIN game minutes: they are made to be
--    dying of thirst, and what they lose is weighed against the sum. Then thirst and
--    health are put back as they were.
-- PASS: all three agree. NOT RUN: nobody near, or the nearest one is hurt already.
-- Call rate: on command only; one look a second while it runs.
-- (the Pack test is further down)
RT.STARVE_MIN = 3
RT.STARVE_S = 60
function RT.starveScratch(kind)
    local now = Needs.now()
    local s = { id = "starveTest", first = "Test", last = "Copy", tr = {}, nd = { at = now, h = -100, t = -100, f = 0 } }
    -- (the other one starts far below nothing, so it stays at 0: starving takes longer than going without water, and would lose the race)
    s.nd[Needs.FIELD[kind]] = Moods.line(Needs.MOODLE[kind], 4)
    Needs.forget(s.id)
    local keep, why, at = Health.onZero, nil, nil
    Health.onZero = function(_, w) why = w end
    Health.quiet = true
    local ok, err = pcall(function()
        for m = 1, 60 * 24 * 14 do -- (a game minute at a time, as the game runs it)
            Health.advance(s, now + m)
            if s.dead then at = m / 60 break end
        end
    end)
    Health.onZero, Health.quiet = keep, nil
    Needs.forget(s.id)
    if not ok then return nil, tostring(err) end
    return at, why
end
function RT.starveSum(kind)
    local rate = kind == "thirst" and Health.PARCH or Health.STARVE
    return 100 / (rate * Health.units()) / 60
end
function RT.starveWatch()
    local c = more.starve
    if c == nil then return end
    local rec = Store.get(c.id)
    local function stop(text)
        more.starve = nil
        if rec ~= nil then
            local now = Needs.now()
            Needs.set(rec, "thirst", c.thirst, now)
            for i = 1, Health.N do Health.setPartHealth(rec, i, 100) end
        end
        RT.say(c.player, text)
    end
    if rec == nil or RT.bodies[c.id] == nil then return stop("STARVE TEST NOT RUN: " .. c.name .. " is gone") end
    local now = Needs.now()
    local mins = now - c.at
    if mins >= RT.STARVE_MIN then
        if Needs.over(rec, "thirst", now) <= 0 then return stop("STARVE TEST NOT RUN: " .. c.name .. " found a drink meanwhile. Try away from a tap") end
        for i = 1, Health.N do
            if Health.open(Health.part(rec, i)) ~= nil then return stop("STARVE TEST NOT RUN: " .. c.name .. " was hurt meanwhile") end
        end
        Health.advance(rec, now)
        local lost, want = 100 - Health.overall(rec), mins * Health.units() * Health.PARCH
        local function two(v) return tostring(HN.round(v * 100) / 100) end
        local said = c.name .. " lost " .. two(lost) .. " health in " .. two(mins) .. " game minutes of dying of thirst (the game's sum: " .. two(want) .. ")"
        if math.abs(lost - want) > want * 0.1 then return stop("STARVE TEST FAIL: " .. said) end
        return stop("STARVE TEST PASS: " .. said .. ". From full health, thirst kills in " .. two(c.dry) .. " game hours here and hunger in " .. two(c.hungry) ..
            ". " .. c.name .. " is as they were")
    end
    if (getTimestampMs() - c.start) / 1000 > RT.STARVE_S then
        return stop("STARVE TEST NOT RUN: " .. RT.STARVE_MIN .. " game minutes did not go by in " .. RT.STARVE_S .. " s")
    end
    RT.after(1, RT.starveWatch)
end
function RT.starveTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Starve test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Starve test NOT RUN: no survivor nearby") end
    local rec = Store.get(id)
    local name = Store.fullName(rec)
    if rec.hp ~= nil then return RT.say(player, "Starve test NOT RUN: " .. name .. " is hurt already, which would blur the sum. Try an unhurt one") end
    local hours = {}
    for _, kind in ipairs({ "thirst", "hunger" }) do
        local h, why = RT.starveScratch(kind)
        local want = RT.starveSum(kind)
        if h == nil then return RT.say(player, "STARVE TEST FAIL: nobody died of " .. kind .. " in two weeks" .. (why ~= nil and (" (" .. why .. ")") or "")) end
        if math.abs(h - want) > want * 0.02 + 0.05 or why ~= "of " .. kind then
            return RT.say(player, "STARVE TEST FAIL: a copy died " .. tostring(why) .. " after " .. HN.round(h * 10) / 10 .. " game hours of " .. kind ..
                "; the game's sum is " .. HN.round(want * 10) / 10)
        end
        hours[kind] = h
    end
    local now = Needs.now()
    more.starve = { id = id, name = name, player = player, at = now, start = getTimestampMs(), thirst = Needs.value(rec, "thirst", now),
        dry = hours.thirst, hungry = hours.hunger }
    Needs.set(rec, "thirst", Moods.line("Thirst", 4) + 0.02, now)
    RT.say(player, "Starve test: " .. name .. " is dying of thirst for " .. RT.STARVE_MIN .. " game minutes; the answer comes by itself")
    RT.after(1, RT.starveWatch)
end

-- Pack test (v0.2.92, living-plan.md L3; one press, anywhere with no zombies about). An
-- apple and a full bottle of water go in the nearest survivor's pockets (what food and
-- drink they had is set aside), and they are made hungry and thirsty.
-- PASS: the bottle and the apple survive being made into real things and read again
-- (what a rebuilt body, or their corpse, does with them); they eat the one and drink from
-- the other where they stand, and hunger, thirst and the bottle move by the game's sums.
-- FAIL: one of those did not. NOT RUN: nobody near, busy, or a tap they know is right here
-- (then they would walk to it, and rightly).
-- Afterwards their own things, hunger and thirst are put back. It also says how much this
-- person would take along from an endless cupboard: that is their own weighing.
-- Call rate: on command only; one look a second for at most RT.PACK_S s.
RT.PACK_S = 60
RT.PACK_FOOD, RT.PACK_BOTTLE = "Base.Apple", "Base.WaterBottle"
function RT.packHeld(rec, e)
    return Carry.best(rec, function(x) if x == e then return 1 end return nil end) ~= nil
end
-- How many of this thing they would take, one after the other, from empty pockets.
function RT.packWould(rec, e)
    local s = {}
    for k, v in pairs(rec) do s[k] = v end
    s.id, s.inv = "packTest", nil
    Carry.touch(s)
    local n = 0
    while n < 50 and HN.Pack.wants(s, {}, e, Needs.now()) do
        local one = {}
        for k, v in pairs(e) do one[k] = v end
        Carry.put(s, one)
        n = n + 1
    end
    Carry.forget(s.id)
    Needs.forget(s.id)
    return n
end
function RT.packWatch()
    local c = more.pack
    if c == nil then return end
    local rec = Store.get(c.id)
    local function stop(text)
        more.pack = nil
        HN.Meal.seen = nil
        if rec ~= nil then
            local st = RT.walkState(c.id)
            Goals.drop(st, "the test is over")
            Carry.drop(rec, c.apple)
            Carry.drop(rec, c.bottle)
            for i = 1, #c.keep do Carry.put(rec, c.keep[i]) end
            Needs.set(rec, "hunger", c.hunger)
            Needs.set(rec, "thirst", c.thirst)
        end
        RT.say(c.player, text)
    end
    if rec == nil or RT.bodies[c.id] == nil then return stop("PACK TEST NOT RUN: " .. c.name .. " is gone") end
    local function two(v) return HN.round(v * 100) / 100 end
    local now = Needs.now()
    if c.ate == nil and not RT.packHeld(rec, c.apple) then c.ate = Needs.value(rec, "hunger", now) end
    if c.drank == nil and (c.bottle.fl or 0) < c.full - 0.005 then c.drank = Needs.value(rec, "thirst", now) end
    if c.ate ~= nil and c.drank ~= nil then
        local used = c.full - (c.bottle.fl or 0)
        local said = c.name .. " ate an apple from their pockets (hunger " .. two(RT.PACK_HUNGER) .. " to " .. two(c.ate) .. ") and drank " .. two(used) ..
            " litres from a bottle (thirst to " .. two(c.drank) .. ")"
        if math.abs(RT.PACK_HUNGER - c.fill - c.ate) > 0.02 then return stop("PACK TEST FAIL: " .. said .. "; an apple fills " .. two(c.fill)) end
        if c.drank > 0.02 or math.abs(used * 0.5 - RT.PACK_THIRST) > 0.02 then return stop("PACK TEST FAIL: " .. said .. "; a litre is worth 0.5") end
        local shown, why = RT.mealShown(c.id)
        if not shown then return stop("PACK TEST FAIL: " .. said .. ", but " .. why) end
        return stop("PACK TEST PASS: " .. said .. " (" .. why .. "). From an endless cupboard they would take " .. c.apples .. " apples or " .. c.bottles .. " bottles")
    end
    if (getTimestampMs() - c.start) / 1000 >= RT.PACK_S then
        local st = RT.walkState(c.id)
        local at = st.goal ~= nil and (st.goal.name .. ", " .. tostring(st.goal.stage)) or "no goal"
        if Goals.busy(st) then return stop("PACK TEST NOT RUN: something kept " .. c.name .. " busy") end
        return stop("PACK TEST FAIL: " .. (c.ate == nil and "the apple was not eaten" or "nothing was drunk") .. " in " .. RT.PACK_S .. " s (" .. at .. ")")
    end
    RT.after(1, RT.packWatch)
end
RT.PACK_HUNGER, RT.PACK_THIRST = 0.3, 0.3
function RT.packTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Pack test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Pack test NOT RUN: no survivor nearby") end
    local rec, st, body = Store.get(id), RT.walkState(id), RT.bodies[id]
    local name = Store.fullName(rec)
    if Goals.busy(st) then return RT.say(player, "Pack test NOT RUN: " .. name .. " is busy") end
    local tap = Places.known(rec, "water", Places.now(), body:getX(), body:getY())
    if tap ~= nil and HN.dist2(body:getX(), body:getY(), tap.x, tap.y) <= HN.Pack.TAP_R * HN.Pack.TAP_R then
        return RT.say(player, "Pack test NOT RUN: " .. name .. " knows a tap right here and would use that. Try further off")
    end
    local function real(t)
        local item = instanceItem(t)
        return item ~= nil and Carry.read(item) or nil
    end
    local apple, bottle = real(RT.PACK_FOOD), real(RT.PACK_BOTTLE)
    if apple == nil or bottle == nil then return RT.say(player, "PACK TEST FAIL: the game made no apple or no bottle") end
    bottle.fl, bottle.ft, bottle.fp = bottle.fc, "Water", 0.5
    -- made into real things and read again
    local a2, b2 = Carry.read(Carry.make(apple)), Carry.read(Carry.make(bottle))
    local fill = HN.Pack.fill(apple, Needs.now(), nil)
    if Carry.odd[RT.PACK_FOOD] or Carry.odd[RT.PACK_BOTTLE] then
        return RT.say(player, "PACK TEST FAIL: an apple or a bottle could not be read cleanly (the console says why)")
    end
    local function same(a, b) return a ~= nil and b ~= nil and math.abs(a - b) < 0.01 end
    if not (fill ~= nil and a2.ok and same(a2.a, apple.a) and same(a2.h, apple.h)) then
        return RT.say(player, "PACK TEST FAIL: an apple made again is not the same (age " .. tostring(apple.a) .. " and " .. tostring(a2.a) .. ", fills " .. tostring(fill) .. ")")
    end
    if not (bottle.bt and same(b2.fl, bottle.fl) and b2.ft == "Water" and same(b2.fp, 0.5)) then
        return RT.say(player, "PACK TEST FAIL: a bottle of water made again is not the same (" .. tostring(b2.fl) .. " of " .. tostring(bottle.fl) .. " litres, " ..
            tostring(b2.ft) .. ", worth " .. tostring(b2.fp) .. " a litre, a bottle " .. tostring(bottle.bt) .. ")")
    end
    local now = Needs.now()
    local c = { id = id, name = name, player = player, start = getTimestampMs(), apple = apple, bottle = bottle, fill = fill, full = bottle.fl, keep = {},
        hunger = Needs.value(rec, "hunger", now), thirst = Needs.value(rec, "thirst", now) }
    c.apples = RT.packWould(rec, apple)
    local empty = {}
    for k, v in pairs(bottle) do empty[k] = v end
    empty.fl, empty.ft, empty.fp = nil, nil, nil
    c.bottles = RT.packWould(rec, empty)
    while true do
        local e = Carry.best(rec, function(x) if x.ok or x.cn ~= nil or x.fc ~= nil then return 1 end return nil end)
        if e == nil then break end
        Carry.drop(rec, e)
        c.keep[#c.keep + 1] = e
    end
    Carry.put(rec, apple)
    Carry.put(rec, bottle)
    Goals.drop(st, "a test")
    Needs.set(rec, "hunger", RT.PACK_HUNGER, now)
    Needs.set(rec, "thirst", RT.PACK_THIRST, now)
    Goals.news(id)
    st.gThinkAt = nil
    HN.Meal.seen = {}
    more.pack = c
    RT.say(player, "Pack test: " .. name .. " is hungry and thirsty, with an apple and a bottle in their pockets; the answer comes by itself")
    RT.after(1, RT.packWatch)
end

-- Home test (v0.2.99, living-plan.md L5; one press; near houses). For the nearest survivor it
-- is ten at night from now on (nobody else's clock changes). They have no home:
--   1. they go through houses until they find one to live in;
--   2. they shut what is open to the outside;
--   3. they are sent out into the street, and come back to the same house by themselves.
-- PASS: all three. The home they had before, if any, is given back. Call rate: on command
-- only; one look a second while it runs.
RT.HOME_S = { 170, 60, 80 }
function RT.homeWatch()
    local c = more.home
    if c == nil then return end
    local rec = Store.get(c.id)
    local function stop(text)
        more.home, HN.Home.testHour = nil, nil
        if rec ~= nil and c.old ~= nil then rec.home = c.old end
        RT.say(c.player, text)
    end
    local body = RT.bodies[c.id]
    if rec == nil or body == nil then return stop("HOME TEST NOT RUN: " .. c.name .. " is gone") end
    local st, h = RT.walkState(c.id), rec.home
    local secs = (getTimestampMs() - c.at) / 1000
    local function step() c.n, c.at = c.n + 1, getTimestampMs() return RT.after(1, RT.homeWatch) end
    local late = secs >= RT.HOME_S[c.n]
    local doing = st.goal ~= nil and (st.goal.name .. ", " .. tostring(st.goal.stage)) or "no goal"
    if c.n == 1 then
        if h ~= nil then c.b, c.spot = h.b, h.x .. "," .. h.y return step() end
        if not late and not (secs > 5 and st.goal == nil and st.gLast ~= nil and st.gLast.name == "findhome") then return RT.after(1, RT.homeWatch) end
        if st.goal == nil and st.gLast ~= nil and st.gLast.name == "findhome" then return stop("HOME TEST NOT PROVEN: " .. tostring(st.gLast.text) .. ". Try near other houses") end
        return stop("HOME TEST " .. (c.off and "NOT PROVEN" or "FAIL") .. ": " .. c.name .. " has found no home in " .. RT.HOME_S[1] .. " s (" .. doing .. ")")
    end
    if h == nil or h.b ~= c.b then return stop("HOME TEST FAIL: " .. c.name .. " did not keep the home they chose") end
    if c.n == 2 then
        if h.shut ~= nil and st.goal == nil then
            c.open = #HN.Home.chores(h.x, h.y, h.z)
            -- out into the street
            local cell, z = getCell(), h.z
            for r = 8, 16 do
                for i = 1, 8 do
                    local a = i * math.pi / 4
                    local x, y = math.floor(h.x + r * math.cos(a)), math.floor(h.y + r * math.sin(a))
                    local sq = cell:getGridSquare(x, y, z)
                    if c.out == nil and sq ~= nil and sq:isFree(false) and sq:getBuilding() == nil then c.out = { x, y } end
                end
            end
            if c.out == nil then return stop("HOME TEST NOT RUN: no free ground outside the house") end
            Walk.go(body, rec, st, c.out[1], c.out[2], z, nil, nil, "a test")
            return step()
        end
        if not late then return RT.after(1, RT.homeWatch) end
        return stop("HOME TEST FAIL: " .. c.name .. " chose a home at " .. c.spot .. " but did not shut it up for the night (" .. doing .. ")")
    end
    local inside = HN.Home.inside(rec, body)
    if not inside then c.wasOut = true end
    if c.wasOut and inside and st.goal == nil and rec.goalX == nil then
        return stop("HOME TEST PASS: " .. c.name .. " found a home at " .. c.spot .. " (worth " .. HN.round(h.q) .. "), shut it up (" .. c.open .. " thing(s) still open to the outside), was sent out and came back to it by themselves")
    end
    if not late then return RT.after(1, RT.homeWatch) end
    return stop("HOME TEST " .. (c.wasOut and "FAIL: " .. c.name .. " did not come back to their home at " .. c.spot or "NOT RUN: " .. c.name .. " could not be sent out of the house") .. " in " .. RT.HOME_S[3] .. " s (" .. doing .. ")")
end
function RT.homeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Home test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Home test NOT RUN: no survivor nearby") end
    local rec, st = Store.get(id), RT.walkState(id)
    local name = Store.fullName(rec)
    if (Goals.busy(st) and st.fetch == nil) or st.asleep then return RT.say(player, "Home test NOT RUN: " .. name .. " is busy or asleep") end
    Goals.drop(st, "a test")
    st.gLast = nil
    local c = { id = id, name = name, player = player, old = rec.home, n = 1, at = getTimestampMs() }
    rec.home = nil
    for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
    if rec.gNo ~= nil then rec.gNo.findhome, rec.gNo.gohome = nil, nil end
    for i = rec.searched ~= nil and #rec.searched or 0, 1, -1 do
        if rec.searched[i].k == "shelter" then table.remove(rec.searched, i) end
    end
    HN.Stock.quiet[id] = getTimestampMs() + 330000 -- (no shopping meanwhile: by everybody else's clock it may be noon)
    HN.Home.testHour = { id = id, hour = 22 }
    more.home = c
    st.gThinkAt = nil
    RT.say(player, "Home test: night is falling for " .. name .. ", who has no home; the answer comes by itself, in under 5 minutes")
    RT.after(1, RT.homeWatch)
end

-- Larder test (v0.2.100, living-plan.md L5; one press). The nearest survivor, who has a home
-- (or stands in a house: that will be their home for the test), has their things put aside
-- and gets nine apples.
--   1. they put those they can spare in a cupboard at home, by themselves;
--   2. what is left on them is taken away and they are made Hungry: they go to that cupboard
--      and eat.
-- PASS: both. Then the apples are taken out again and their own things given back. Call rate:
-- on command only; one look a second while it runs.
RT.LARDER_S, RT.LARDER_N = { 120, 60 }, 9
function RT.larderApples(c)
    local b = c.box
    local obj = b ~= nil and Places.onSquare(getCell():getGridSquare(b.x, b.y, b.z), "larder") or nil
    local out = {}
    if obj ~= nil then
        local box = HN.Larder.container(obj)
        local items = box:getItems()
        for i = 0, items:size() - 1 do
            if items:get(i):getFullType() == "Base.Apple" then out[#out + 1] = items:get(i) end
        end
        return out, box
    end
    return out
end
function RT.larderWatch()
    local c = more.larder
    if c == nil then return end
    local rec = Store.get(c.id)
    local function stop(text)
        more.larder, HN.Larder.test = nil, nil
        local list, box = RT.larderApples(c)
        for i = 1, #list - (c.had or 0) do box:DoRemoveItem(list[i]) end
        if rec ~= nil then
            rec.inv = c.keep
            Carry.touch(rec)
            if c.lent then rec.home = nil end
            if rec.home ~= nil and rec.home.box ~= nil then rec.home.box.food = c.food or 0 end
        end
        RT.say(c.player, text)
    end
    local body = RT.bodies[c.id]
    if rec == nil or body == nil then return stop("LARDER TEST NOT RUN: " .. c.name .. " is gone") end
    if rec.home == nil then return stop("LARDER TEST NOT RUN: " .. c.name .. " gave up their home meanwhile") end
    local st = RT.walkState(c.id)
    local late = (getTimestampMs() - c.at) / 1000 >= RT.LARDER_S[c.n]
    local doing = st.goal ~= nil and (st.goal.name .. ", " .. tostring(st.goal.stage)) or "no goal"
    c.box = c.box or rec.home.box
    local n = #RT.larderApples(c)
    if c.n == 1 then
        local on = Carry.count(rec, "Base.Apple")
        if c.box ~= nil and n - (c.had or 0) >= 1 and st.goal == nil and on + n - (c.had or 0) == RT.LARDER_N then
            c.put, c.left = n - (c.had or 0), on
            while Carry.count(rec, "Base.Apple") > 0 do Carry.remove(rec, "Base.Apple") end
            Needs.set(rec, "hunger", 0.3)
            Goals.news(c.id)
            c.n, c.at = 2, getTimestampMs()
            return RT.after(1, RT.larderWatch)
        end
        if not late then return RT.after(1, RT.larderWatch) end
        if rec.home.box == nil and c.box == nil and not (st.gLast ~= nil and st.gLast.name == "stash") then return stop("LARDER TEST NOT RUN: no cupboard at " .. c.name .. "'s home that would do") end
        return stop("LARDER TEST FAIL: " .. c.name .. " put away " .. (n - (c.had or 0)) .. " of " .. RT.LARDER_N .. " apples and has " .. on .. " (" .. doing .. ")")
    end
    if n - (c.had or 0) < c.put and st.gLast ~= nil and st.gLast.name == "eat" and st.gLast.ok then
        return stop("LARDER TEST PASS: " .. c.name .. " put " .. c.put .. " apples they could spare in the " .. tostring(c.box.w) .. " at " .. c.box.x .. "," .. c.box.y .. ", kept " .. c.left .. ", and went there when hungry: " .. tostring(st.gLast.text))
    end
    if not late then return RT.after(1, RT.larderWatch) end
    return stop("LARDER TEST FAIL: " .. c.name .. " put food away but did not go to it when hungry (" .. doing .. ")")
end
function RT.larderTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Larder test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Larder test NOT RUN: no survivor nearby") end
    local rec, st, body = Store.get(id), RT.walkState(id), RT.bodies[id]
    local name = Store.fullName(rec)
    if (Goals.busy(st) and st.fetch == nil) or st.asleep then return RT.say(player, "Larder test NOT RUN: " .. name .. " is busy or asleep") end
    local c = { id = id, name = name, player = player, keep = rec.inv, n = 1, at = getTimestampMs() }
    if rec.home == nil then
        local _, b = Places.buildingOf(body:getCurrentSquare())
        if b == nil then return RT.say(player, "Larder test NOT RUN: " .. name .. " has no home and is not in a house") end
        rec.home = { b = b, x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()), q = 0, at = Places.now() }
        c.lent = true
    end
    Goals.drop(st, "a test")
    st.gLast = nil
    if rec.home.box ~= nil then c.box, c.food = rec.home.box, rec.home.box.food end
    rec.home.noBox = nil
    c.had = #RT.larderApples(c)
    rec.inv = nil
    Carry.touch(rec)
    for _ = 1, RT.LARDER_N do Carry.put(rec, Carry.read(instanceItem("Base.Apple"))) end
    for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
    if rec.gNo ~= nil then rec.gNo.stash, rec.gNo.eat = nil, nil end
    HN.Larder.test = id
    more.larder = c
    st.gThinkAt = nil
    RT.say(player, "Larder test: " .. name .. " has nine apples and a home to keep some in; the answer comes by itself")
    RT.after(1, RT.larderWatch)
end

-- Corpse test (v0.2.101; for self-runs, no button: IT KILLS the nearest survivor). They get a
-- school bag with a bandage in it and die. PASS: one school bag on the corpse, the bandage in
-- it. (The game adds a thing or two of its own to a bag on any corpse: a pen, a book.)
RT.CORPSE_S = 25
function RT.corpseWatch()
    local c = more.corpse
    if c == nil then return end
    if not c.dead then
        c.dead = true
        local rec, body = Store.get(c.id), RT.bodies[c.id]
        if rec == nil or body == nil then more.corpse = nil return RT.say(c.player, "CORPSE TEST NOT RUN: " .. c.name .. " is gone") end
        c.seen = #HN.Bag.pictures(body)
        c.x, c.y, c.z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
        RT.die(rec, "in a test")
        return RT.after(1, RT.corpseWatch)
    end
    for dx = -2, 2 do
        for dy = -2, 2 do
            local sq = getCell():getGridSquare(c.x + dx, c.y + dy, c.z)
            local corpse = sq ~= nil and sq:getDeadBody() or nil
            local box = corpse ~= nil and corpse:getContainer() or nil
            local items = box ~= nil and box:getItems() or nil
            local bags, inside = 0, 0
            for i = 0, (items ~= nil and items:size() or 0) - 1 do
                if items:get(i):getFullType() == "Base.Bag_Schoolbag" then
                    bags = bags + 1
                    local list = items:get(i):getItemContainer():getItems()
                    inside = inside + list:size()
                    for k = 0, list:size() - 1 do
                        if list:get(k):getFullType() == "Base.Bandage" then c.own = (c.own or 0) + 1 end
                        c.what = (c.what and c.what .. ", " or "") .. tostring(list:get(k):getFullType())
                    end
                end
            end
            if bags > 0 then
                more.corpse = nil
                return RT.say(c.player, "CORPSE TEST " .. (bags == 1 and c.own == 1 and c.seen == 1 and "PASS" or "FAIL") .. ": " .. c.name .. " was seen with " .. c.seen ..
                    " bag(s) and lies there with " .. bags .. ", " .. inside .. " thing(s) in it (" .. tostring(c.what) .. ")")
            end
        end
    end
    if (getTimestampMs() - c.start) / 1000 < RT.CORPSE_S then return RT.after(1, RT.corpseWatch) end
    more.corpse = nil
    RT.say(c.player, "CORPSE TEST FAIL: no corpse with a school bag where " .. c.name .. " died")
end
function RT.corpseTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil or testBusy() then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Corpse test NOT RUN: no survivor nearby") end
    local rec = Store.get(id)
    rec.inv = nil
    local e = Carry.read(instanceItem("Base.Bag_Schoolbag"))
    e.n = { Carry.read(instanceItem("Base.Bandage")) }
    Carry.put(rec, e)
    more.corpse = { id = id, name = Store.fullName(rec), player = player, start = getTimestampMs() }
    RT.after(3, RT.corpseWatch)
end

-- Treatment test (v0.2.101, living-plan.md L6; one press). The nearest survivor's wounds and
-- things are put aside; they get a bullet in the left forearm, and tweezers, alcohol wipes, a
-- suture needle and a bandage. Nobody tells them anything. PASS: bullet out, disinfected,
-- stitched and bandaged, in that order, each in the game's time for their First Aid, with the
-- move for it seen, and what was used is used up. Then all is put back as it was. Call rate:
-- on command only; one look every quarter second while it runs.
RT.TREAT_S, RT.TREAT_PART = 60, 3
RT.TREAT_ITEMS = { "Base.Tweezers", "Base.AlcoholWipes", "Base.SutureNeedle", "Base.Bandage" }
RT.TREAT_ORDER = { "bullet", "disinfect", "stitch", "bandage" }
function RT.treatWatch()
    local c = more.treat
    if c == nil then return end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local log = Treat.log or {}
    local function stop(text)
        more.treat, Treat.log = nil, nil
        if rec ~= nil then
            if body ~= nil then Treat.cancel(body, RT.walkState(c.id)) end
            rec.hp, rec.hpAt, rec.inv = c.hp, c.hpAt, c.keep
            Carry.touch(rec)
        end
        RT.say(c.player, text)
    end
    if rec == nil or body == nil then return stop("TREATMENT TEST NOT RUN: " .. c.name .. " is gone") end
    local p, st = rec.hp ~= nil and rec.hp[RT.TREAT_PART] or nil, RT.walkState(c.id)
    local did, slow, still, broke = {}, "", "", 0
    for i = 1, #log do
        local l = log[i]
        if l.ok then
            did[#did + 1] = l.kind
            local want = Treat.time(rec, l.kind == "stitch" and "suture" or l.kind)
            if l.ms > c.times[l.kind] + 600 or l.ms < want - 1 then slow = slow .. " " .. l.kind .. " " .. HN.round(l.ms / 100) / 10 .. " s" end
            if not l.played then still = still .. " " .. l.kind end
        else broke = broke + 1 end
    end
    local order = table.concat(did, ", ")
    if #did >= #RT.TREAT_ORDER then
        if order ~= table.concat(RT.TREAT_ORDER, ", ") then return stop("TREATMENT TEST FAIL: " .. c.name .. " did it in another order: " .. order) end
        if p == nil or p.bt ~= nil or p.dw ~= nil or p.bl ~= nil or p.st == nil or p.ba == nil or p.al == nil then
            return stop("TREATMENT TEST FAIL: all done, but the arm is not as it should be: " .. Health.partText(rec, RT.TREAT_PART))
        end
        if slow ~= "" then return stop("TREATMENT TEST FAIL: not the game's time:" .. slow) end
        if still ~= "" then return stop("TREATMENT TEST FAIL: no move was seen for:" .. still) end
        local left = Carry.count(rec, "Base.SutureNeedle") + Carry.count(rec, "Base.Bandage")
        if left > 0 or Carry.count(rec, "Base.Tweezers") ~= 1 or Carry.count(rec, "Base.AlcoholWipes") ~= 1 then return stop("TREATMENT TEST FAIL: what was used up is still there, or the tweezers are gone") end
        return stop("TREATMENT TEST PASS: " .. c.name .. " treated a bullet wound: " .. order .. ", in " .. HN.round((getTimestampMs() - c.start) / 100) / 10 .. " s. The arm: " .. Health.partText(rec, RT.TREAT_PART))
    end
    if (getTimestampMs() - c.start) / 1000 < RT.TREAT_S then return RT.after(0.25, RT.treatWatch) end
    if broke > 0 or Goals.busy(st) and st.treat == nil then return stop("TREATMENT TEST NOT RUN: something kept disturbing " .. c.name) end
    return stop("TREATMENT TEST FAIL: in " .. RT.TREAT_S .. " s " .. c.name .. " did " .. (order == "" and "nothing" or order) .. " (" .. tostring(st.treatWhy) .. ")")
end
function RT.treatTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Treatment test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Treatment test NOT RUN: no survivor nearby") end
    local rec, st, body = Store.get(id), RT.walkState(id), RT.bodies[id]
    local name = Store.fullName(rec)
    if st.fetch ~= nil then st.fetch = nil end
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    if Goals.busy(st) or st.asleep then return RT.say(player, "Treatment test NOT RUN: " .. name .. " is busy or asleep") end
    Goals.drop(st, "a test")
    local c = { id = id, name = name, player = player, start = getTimestampMs(), keep = rec.inv, hp = copyPlain(rec.hp), hpAt = rec.hpAt, times = {} }
    local kit = {}
    for i = 1, #RT.TREAT_ITEMS do
        local item = instanceItem(RT.TREAT_ITEMS[i])
        if item == nil then return RT.say(player, "Treatment test FAIL: the game has no " .. RT.TREAT_ITEMS[i]) end
        kit[i] = Carry.read(item)
    end
    rec.inv, rec.hp, rec.hpAt = nil, nil, nil
    Carry.touch(rec)
    for i = 1, #kit do Carry.put(rec, kit[i]) end
    Health.wound(rec, RT.TREAT_PART, "bt", nil, nil, "the Treatment test")
    -- (their First Aid goes up as they go: the slowest each may take)
    for i = 1, #RT.TREAT_ORDER do
        local k = RT.TREAT_ORDER[i]
        c.times[k] = Treat.time(rec, k == "stitch" and "suture" or k)
    end
    st.treatAt = nil
    Treat.log = {}
    more.treat = c
    RT.say(player, "Treatment test: " .. name .. " has a bullet in the left forearm and what it takes to see to it; the answer comes in under " .. RT.TREAT_S .. " s")
    RT.after(0.25, RT.treatWatch)
end

-- Ill test (v0.2.102, living-plan.md L7; one press). The nearest survivor's things, needs,
-- wounds and traits are put aside; they are starving, with a ham gone rotten in their pocket
-- and a search behind them that found nothing. Nobody tells them anything.
--   1. they eat it, with the move for it, and have the game's 30 of poison in them;
--   2. the sickness clock (nothing else) is run on until they are Sick: they throw up, and lie
--      down, in a bed or where they are;
--   3. it is run on until it has passed: they get up again.
-- PASS: all three, by the game's sums. Then all is given back. Call rate: on command only; one
-- look a second while it runs.
RT.ILL_S, RT.ILL_FOOD = { 45, 130, 80 }, "Base.Ham"
function RT.illOn(rec, till) -- the sickness clock run on until till(poison, sickness)
    for _ = 1, 4000 do
        if till(HN.Ill.value(rec, Needs.now())) then
            HN.Ill.tick(rec, Needs.now()) -- (they feel it now, not at the next game minute)
            return true
        end
        if rec.il == nil then return false end
        rec.il.at = rec.il.at - 1
    end
    return false
end
function RT.illWatch()
    local c = more.ill
    if c == nil then return end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local st = RT.walkState(c.id)
    local function stop(text)
        more.ill = nil
        local seen = HN.Ill.seen or {}
        HN.Ill.seen, HN.Meal.seen = nil, nil
        if rec ~= nil then
            if st.goal ~= nil then Goals.drop(st, "a test") end
            HN.Ill.stopShow(st)
            rec.inv, rec.hp, rec.hpAt, rec.nd, rec.tr, rec.il, rec.gNo = c.keep, c.hp, c.hpAt, c.nd, c.tr, nil, c.gNo
            Needs.update(rec, Needs.now(), true)
            HN.Ill.tick(rec, Needs.now())
            Carry.touch(rec)
        end
        RT.say(c.player, text)
    end
    if rec == nil or body == nil then return stop("ILL TEST NOT RUN: " .. c.name .. " is gone") end
    local late = (getTimestampMs() - c.at) / 1000 >= RT.ILL_S[c.n]
    local doing = st.goal ~= nil and (st.goal.name .. ", " .. tostring(st.goal.stage)) or "no goal"
    local p, f = HN.Ill.value(rec, Needs.now())
    local lying = st.goal ~= nil and st.goal.name == "rest" and st.goal.lying ~= nil
    if c.n == 1 then
        if rec.il ~= nil and st.gLast ~= nil and st.gLast.name == "eat" then
            if p > 30.01 or p < 29 then return stop("ILL TEST FAIL: " .. c.name .. " has " .. HN.round(p * 10) / 10 .. " of poison in them; the game's sum is 30") end
            local m = HN.Meal.seen[1]
            if m == nil or not m.played then return stop("ILL TEST FAIL: " .. c.name .. " ate it, but no move was seen") end
            for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
            c.p, c.n, c.at = p, 2, getTimestampMs()
            HN.Ill.seen = {}
            RT.illOn(rec, function(_, f2) return f2 >= 76 end)
            return RT.after(1, RT.illWatch)
        end
        if not late then return RT.after(1, RT.illWatch) end
        return stop("ILL TEST " .. (Goals.busy(st) and "NOT RUN: something kept disturbing " .. c.name or "FAIL: starving, " .. c.name .. " did not eat the rotten ham") .. " (" .. doing .. ")")
    end
    if c.n == 2 then
        if lying then
            local s = HN.Ill.seen[1]
            if s == nil or s.move ~= "vomit" or not s.played then return stop("ILL TEST FAIL: " .. c.name .. " lay down, but was not seen to throw up (" .. tostring(s ~= nil and s.move or nil) .. ")") end
            c.where, c.n = st.goal.lieText, 3
            c.f = f
            c.at = getTimestampMs()
            RT.illOn(rec, function(p2, f2) return p2 <= 0 and f2 < 24 end)
            return RT.after(1, RT.illWatch)
        end
        if not late then return RT.after(1, RT.illWatch) end
        return stop("ILL TEST " .. (Goals.busy(st) and "NOT RUN: something kept disturbing " .. c.name or "FAIL: ill, " .. c.name .. " did not lie down") .. " (" .. doing .. ", sickness " .. HN.round(f) .. ")")
    end
    if not lying and st.gLast ~= nil and st.gLast.name == "rest" and st.gLast.ok then
        return stop("ILL TEST PASS: " .. c.name .. " ate a rotten ham (" .. HN.round(c.p) .. " of poison), got sick (" .. HN.round(c.f) .. " of 100), threw up, " .. tostring(c.where) .. ", and got up when it had passed")
    end
    if not late then return RT.after(1, RT.illWatch) end
    return stop("ILL TEST FAIL: it has passed, but " .. c.name .. " did not get up (" .. doing .. ", " .. tostring(st.gLast ~= nil and st.gLast.text or nil) .. ")")
end
function RT.illTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Ill test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Ill test NOT RUN: no survivor nearby") end
    local rec, st, body = Store.get(id), RT.walkState(id), RT.bodies[id]
    local name = Store.fullName(rec)
    if (Goals.busy(st) and st.fetch == nil) or st.asleep then return RT.say(player, "Ill test NOT RUN: " .. name .. " is busy or asleep") end
    if rec.inf ~= nil or rec.il ~= nil then return RT.say(player, "Ill test NOT RUN: " .. name .. " is ill or infected already") end
    local item = instanceItem(RT.ILL_FOOD)
    if item == nil then return RT.say(player, "Ill test FAIL: the game has no " .. RT.ILL_FOOD) end
    local e = Carry.read(item)
    if not e.ok then return RT.say(player, "Ill test FAIL: a fresh ham is not known for food") end
    e.a = e.om + 5 -- (five days past rotten: always one of the bad ones)
    Goals.drop(st, "a test")
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    st.gLast, st.ill = nil, nil
    local now = Needs.now()
    more.ill = { id = id, name = name, player = player, n = 1, at = getTimestampMs(), keep = rec.inv, hp = copyPlain(rec.hp), hpAt = rec.hpAt, nd = copyPlain(rec.nd), tr = rec.tr, gNo = rec.gNo }
    rec.inv, rec.hp, rec.hpAt, rec.tr = nil, nil, nil, {}
    Carry.touch(rec)
    Carry.put(rec, e)
    rec.gNo = { eat = Places.now() + 60 }
    Needs.set(rec, "thirst", 0, now)
    Needs.set(rec, "fatigue", 0, now)
    HN.Meal.seen = {}
    Needs.set(rec, "hunger", 0.85, now)
    HN.Stock.quiet[id] = getTimestampMs() + 280000
    Goals.news(id)
    st.gThinkAt = nil
    RT.say(player, "Ill test: " .. name .. " is starving and has nothing but a rotten ham; the answer comes by itself, in under 4 minutes")
    RT.after(1, RT.illWatch)
end

-- Far test (v0.2.103, living-plan.md L8; one press). Three made-up people live two game days
-- far from you, in one go (Paper.trial): the houses are the real ones round here that are not
-- loaded, the finds the game's own. PASS: each went out, ate, drank and slept, none got to the
-- last level of hunger or thirst, and none died. The world and the save are left as they are.
-- Call rate: on command only.
RT.FAR_N, RT.FAR_H = 3, 48
function RT.farTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Far test: a test is already running") end
    local list, lines, ms = Paper.trial(RT.FAR_N, RT.FAR_H, math.floor(player:getX()), math.floor(player:getY()))
    for i = 1, #lines do HN.log(lines[i]) end
    if HN.disabled["paper.plan"] or HN.disabled["paper.roll"] or HN.disabled["paper.take"] then return RT.say(player, "FAR TEST FAIL: the game's loot could not be rolled (see the console)") end
    local trips, bad = 0, nil
    for i = 1, #list do
        local c = list[i]
        trips = trips + c.trips
        local home = c.rec.home
        HN.log("FAR TEST: " .. Store.fullName(c.rec) .. ": out " .. c.trips .. " times, ate " .. c.ate .. ", drank " .. c.drank .. ", slept " .. c.slept .. " hours, worst level " .. c.worst ..
            ", carries " .. Carry.tenths(c.kg) .. " kg with food for " .. Carry.tenths(c.food / HN.Pack.FOOD_DAY) .. " days, " .. (home ~= nil and "home at " .. home.x .. "," .. home.y .. " with food for " .. Carry.tenths(c.home / HN.Pack.FOOD_DAY) .. " days" or "no home"))
        local why = c.rec.dead ~= nil and "died " .. tostring(c.rec.dead) or c.worst >= 4 and "got to the last level of hunger or thirst" or c.ate == 0 and "never ate" or c.drank == 0 and "never drank" or c.slept == 0 and "never slept" or nil
        if why ~= nil then bad = bad or Store.fullName(c.rec) .. " " .. why end
    end
    local tail = " (" .. #lines .. " lines in the console, " .. ms .. " ms for " .. RT.FAR_N * RT.FAR_H .. " hours of life, the longest " .. (list.ms or 0) .. " ms)"
    if trips == 0 then return RT.say(player, "FAR TEST NOT RUN: no house that is not loaded within " .. Paper.REACH[#Paper.REACH] .. " tiles" .. tail) end
    if bad ~= nil then return RT.say(player, "FAR TEST FAIL: " .. bad .. tail) end
    return RT.say(player, "FAR TEST PASS: " .. RT.FAR_N .. " people lived two days far away: " .. trips .. " houses gone through, all ate, drank and slept" .. tail)
end

-- (v0.2.103; self-runs only) farReal: two real people 150 tiles or so from here, left to live
-- there while the clock is moved on (hour: steps). visit: you go to where the first of them is.
-- PASS: they are there in person, and what they had put away at home is in a real cupboard.
RT.farIds = nil
function RT.farReal(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    RT.farIds = {}
    for i = 1, 2 do
        local rec = { id = Store.newId() }
        Look.newLook(rec); Look.newName(rec)
        rec.x, rec.y, rec.z = math.floor(player:getX()) + 150 * (i == 1 and 1 or -1), math.floor(player:getY()), 0
        HN.tryOnce("traits.makePerson", Traits.makePerson, rec)
        rec.born = math.floor(getGameTime():getWorldAgeHours())
        Store.add(rec)
        Needs.set(rec, "thirst", 0.2)
        Needs.set(rec, "hunger", 0.3)
        for _ = 1, i == 1 and 14 or 0 do Carry.put(rec, Carry.read(instanceItem("Base.CannedSardines"))) end -- (something to put away)
        RT.farIds[i] = rec.id
        HN.log("FAR: " .. Store.fullName(rec) .. " lives at " .. rec.x .. "," .. rec.y)
    end
end
function RT.visitWatch()
    local c = more.visit
    if c == nil then return end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local s = (getTimestampMs() - c.start) / 1000
    local settled = rec ~= nil and (rec.home == nil or (rec.home.store == nil and rec.home.owe == nil and rec.home.far == nil))
    if body ~= nil and settled and s > 5 or s > 60 or rec == nil then
        more.visit = nil
        local h = rec ~= nil and rec.home or nil
        local box = h ~= nil and h.box or nil
        local obj = box ~= nil and Places.onSquare(getCell():getGridSquare(box.x, box.y, box.z), "larder", rec) or nil
        local n = obj ~= nil and HN.Larder.container(obj):getItems():size() or 0
        local text = (rec ~= nil and Store.fullName(rec) or "nobody") .. (body ~= nil and " is there in person at " .. math.floor(body:getX()) .. "," .. math.floor(body:getY()) or " has no body") ..
            "; away they had put by " .. c.put .. " thing(s); " .. (box ~= nil and "their " .. tostring(box.w) .. " holds " .. n or "no cupboard chosen")
        local w = Sched.jobs["paper.work"]
        if w ~= nil then text = text .. "; in a house, two cupboards took " .. w.worst .. " ms at most" end
        c.player:teleportTo(c.x, c.y, c.z)
        return RT.say(c.player, "VISIT TEST " .. (body ~= nil and settled and (c.put == 0 or n > 0) and "PASS: " or "FAIL: ") .. text)
    end
    RT.after(1, RT.visitWatch)
end
function RT.visitTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    local id = RT.farIds ~= nil and RT.farIds[1] or nil
    for _, i in ipairs(RT.farIds or {}) do
        local r = Store.get(i)
        if r ~= nil and r.home ~= nil and r.home.store ~= nil and #r.home.store > 0 then id = i end
    end
    local rec = id ~= nil and Store.get(id) or nil
    if rec == nil then return RT.say(player, "Visit test NOT RUN: nobody lives far away") end
    local put = rec.home ~= nil and rec.home.store ~= nil and #rec.home.store or 0
    more.visit = { id = id, player = player, start = getTimestampMs(), x = player:getX(), y = player:getY(), z = player:getZ(), put = put }
    RT.say(player, "Visit test: off to " .. Store.fullName(rec) .. " at " .. rec.x .. "," .. rec.y)
    player:teleportTo(rec.x + 2, rec.y + 2, 0)
    RT.after(1, RT.visitWatch)
end

-- (v0.2.102; self-runs only, for pictures) The nearest survivor stands still, faces the
-- player and goes through every move of being ill, five seconds each.
function RT.illShow(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    local id = player ~= nil and RT.nearestRecordWithBody(player:getX(), player:getY()) or nil
    if id == nil then return end
    local n, moves = 0, { "stomach", "stomach2", "vomit", "cough" }
    local function nextOne()
        local rec, body, st = Store.get(id), RT.bodies[id], RT.walkState(id)
        n = n + 1
        if rec == nil or body == nil or moves[n] == nil then return end
        Goals.drop(st, "a test")
        HN.Stock.quiet[id] = getTimestampMs() + 60000
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
        if n == 1 then -- (beside the player, in the open)
            local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
            for _, d in ipairs({ { 2, 2 }, { 2, 0 }, { 0, 2 }, { 3, 1 }, { 1, 3 }, { -2, 2 }, { 2, -2 }, { -2, 0 }, { 0, -2 } }) do
                local sq = getCell():getGridSquare(px + d[1], py + d[2], pz)
                if sq ~= nil and sq:isFree(false) and tostring(LosUtil.lineClear(getCell(), px, py, pz, px + d[1], py + d[2], pz, false)) ~= "Blocked" then
                    body:setX(px + d[1] + 0.5); body:setY(py + d[2] + 0.5)
                    body:setLastX(px + d[1] + 0.5); body:setLastY(py + d[2] + 0.5)
                    break
                end
            end
        end
        body:faceLocationF(player:getX(), player:getY() + 4)
        st.ill = { at = HN.now() + 60000 }
        HN.Ill.start(body, rec, st, moves[n], HN.now())
        RT.after(5, nextOne)
    end
    nextOne()
end

-- River test (v0.2.102; self-runs only, no button: it turns ground into water for a minute,
-- by the game's own water floor). The nearest survivor, Dying of Thirst, has been through every
-- house about (as they think), and there is a pond of 5 x 5 tiles some way off. PASS: they see it, walk to its edge, drink, and have
-- the poison in them that was in it. Then the ground and their needs are put back.
RT.RIVER_S, RT.RIVER = 90, "blends_natural_02_0"
function RT.riverSpot(bx, by, bz)
    local cell = getCell()
    for r = 8, 24, 4 do
        for dx = -r, r, 4 do
            for dy = -r, r, 4 do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local list = {}
                    for x = bx + dx - 2, bx + dx + 2 do
                        for y = by + dy - 2, by + dy + 2 do
                            local sq = cell:getGridSquare(x, y, bz)
                            if sq ~= nil and sq:isOutside() and sq:isFree(false) and sq:getFloor() ~= nil and sq:getFloor():getSpriteName() ~= nil then list[#list + 1] = { sq = sq, was = sq:getFloor():getSpriteName() } end
                        end
                    end
                    if #list == 25 then return list end
                end
            end
        end
    end
    return nil
end
function RT.riverWatch()
    local c = more.river
    if c == nil then return end
    local rec, st = Store.get(c.id), RT.walkState(c.id)
    local function stop(text)
        more.river = nil
        for i = 1, #c.list do c.list[i].sq:addFloor(c.list[i].was) end
        if rec ~= nil then
            Goals.drop(st, "a test")
            rec.il, rec.places, rec.searched, rec.tr = nil, c.places, c.searched, c.tr
            for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
            HN.Ill.tick(rec, Needs.now())
        end
        RT.say(c.player, text)
    end
    if rec == nil or RT.bodies[c.id] == nil then return stop("RIVER TEST NOT RUN: " .. c.name .. " is gone") end
    if st.gLast ~= nil and st.gLast.name == "drink" and rec.il ~= nil then
        local p = HN.Ill.value(rec, Needs.now())
        local s = HN.Meal.seen ~= nil and HN.Meal.seen[1] or nil
        HN.Meal.seen = nil
        local body = RT.bodies[c.id]
        local onWater = Places.openWater(body:getCurrentSquare())
        local ok = p > 18 and p < 19.3 and s ~= nil and s.move == "tap" and s.played and not onWater
        return stop("RIVER TEST " .. (ok and "PASS: " or "FAIL: ") .. tostring(st.gLast.text) .. "; poison " .. HN.round(p * 10) / 10 .. " (the game's sum: 18.9), " .. (s ~= nil and s.played and "seen drinking" or "no move seen") .. (onWater and ", standing in the water" or ""))
    end
    if (getTimestampMs() - c.start) / 1000 < RT.RIVER_S then return RT.after(1, RT.riverWatch) end
    HN.Meal.seen = nil
    return stop("RIVER TEST FAIL: " .. c.name .. " did not drink from it (" .. (st.goal ~= nil and st.goal.name .. ", " .. tostring(st.goal.stage) or "no goal") .. ")")
end
function RT.riverTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil or testBusy() then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "River test NOT RUN: no survivor nearby") end
    local rec, st, body = Store.get(id), RT.walkState(id), RT.bodies[id]
    local name = Store.fullName(rec)
    local list = RT.riverSpot(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
    if list == nil then return RT.say(player, "River test NOT RUN: no open ground near " .. name) end
    for i = 1, #list do list[i].sq:addFloor(RT.RIVER) end
    Goals.drop(st, "a test")
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    more.river = { id = id, name = name, player = player, start = getTimestampMs(), list = list, places = rec.places, searched = rec.searched, tr = rec.tr }
    rec.inv, rec.tr, rec.il, rec.places, rec.searched, rec.gNo, st.gLast = nil, {}, nil, nil, nil, nil, nil
    Carry.touch(rec)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local _, here = Places.buildingOf(body:getCurrentSquare())
    Places.markSearched(rec, here, "water", Places.now())
    for _ = 1, 11 do
        local look, sq = Places.lookStart(x, y, z), nil
        while sq == nil do sq = Places.lookStep(look, rec, "water", Places.now()) end
        if sq == "none" then break end
        local _, b = Places.buildingOf(sq)
        Places.markSearched(rec, b, "water", Places.now())
    end
    HN.Meal.seen = {}
    Needs.set(rec, "hunger", 0)
    Needs.set(rec, "thirst", 0.9)
    Goals.news(id)
    st.gThinkAt = nil
    RT.say(player, "River test: " .. name .. " is dying of thirst beside a pond")
    RT.after(1, RT.riverWatch)
end

-- Bag test (v0.2.98; one press). The nearest survivor's things are put aside and they get a
-- hammer and a few apples to carry loose. Then bags are put on the floor near them, one
-- after the other, and nobody tells them anything:
--   1. a school bag: they go and put it on;
--   2. a big hiking bag with a bandage and a pair of shoes in it: they change over, with all
--      they have, keep the bandage, and leave the shoes and the school bag;
--   3. a satchel: they leave it (the hierarchy).
-- After each the body must show that bag and no other. PASS: all three. Their own things are
-- given back. Call rate: on command only; one look a second while it runs.
RT.BAG_S = { 40, 40, 10 }
RT.BAGS = { "Base.Bag_Schoolbag", "Base.Bag_BigHikingBag", "Base.Bag_Satchel" }
function RT.bagPut(c)
    local body = RT.bodies[c.id]
    local cell, bx, by, bz = getCell(), math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    for r = 3, 1, -1 do
        for i = 1, 4 do
            local dx, dy = ({ r, -r, 0, 0 })[i], ({ 0, 0, r, -r })[i]
            local sq = cell:getGridSquare(bx + dx, by + dy, bz)
            if sq ~= nil and sq:isFree(false) and tostring(LosUtil.lineClear(cell, bx, by, bz, bx + dx, by + dy, bz, false)) ~= "Blocked" then
                local item = instanceItem(RT.BAGS[c.n])
                if c.n == 2 then
                    item:getItemContainer():AddItem(instanceItem("Base.Bandage"))
                    item:getItemContainer():AddItem(instanceItem("Base.Shoes_Black"))
                end
                c.wio = sq:AddWorldInventoryItem(item, 0.5, 0.5, 0):getWorldItem()
                c.at = getTimestampMs()
                return true
            end
        end
    end
    return false
end
function RT.bagWatch()
    local c = more.bag
    if c == nil then return end
    local rec = Store.get(c.id)
    local function stop(text)
        more.bag = nil
        local floor = HN.Bag.track or {}
        HN.Bag.track = nil
        floor[#floor + 1] = c.wio
        for i = 1, #floor do
            local w = floor[i]
            if Carry.onFloor(w) then
                w:getSquare():transmitRemoveItemFromSquare(w)
                w:removeFromWorld()
                w:removeFromSquare()
            end
        end
        if rec ~= nil then
            rec.inv = c.keep
            Carry.touch(rec)
        end
        RT.say(c.player, text)
    end
    local body = RT.bodies[c.id]
    if rec == nil or body == nil then return stop("BAG TEST NOT RUN: " .. c.name .. " is gone") end
    local st = RT.walkState(c.id)
    local want, secs = RT.BAGS[c.n], (getTimestampMs() - c.at) / 1000
    local on = Carry.bag(rec)
    if c.n < 3 and (on == nil or on.t ~= want) then
        if secs < RT.BAG_S[c.n] then return RT.after(1, RT.bagWatch) end
        if Goals.busy(st) and st.fetch == nil then return stop("BAG TEST NOT RUN: something kept " .. c.name .. " busy") end
        return stop("BAG TEST FAIL: " .. c.name .. " did not put on the " .. want .. " in " .. RT.BAG_S[c.n] .. " s (wears " .. tostring(on ~= nil and on.t) .. ")")
    end
    if c.n == 3 and on ~= nil and on.t == RT.BAGS[2] and secs < RT.BAG_S[3] then return RT.after(1, RT.bagWatch) end
    if c.n < 3 and c.seen ~= c.n then c.seen = c.n return RT.after(1, RT.bagWatch) end -- (a second for the picture)
    -- what is on the body
    local pics, shown = HN.Bag.pictures(body), {}
    for i = 1, #pics do shown[i] = tostring(pics[i]:getItemType()) end
    local wears = c.n == 3 and RT.BAGS[2] or want
    if #shown ~= 1 or shown[1] ~= wears then return stop("BAG TEST FAIL: " .. c.name .. " wears the " .. wears .. " but the body shows " .. (#shown == 0 and "none" or table.concat(shown, " and "))) end
    if Carry.count(rec, "Base.Hammer") ~= 1 or Carry.count(rec, "Base.Apple") ~= 4 then return stop("BAG TEST FAIL: " .. c.name .. " lost things changing bags") end
    if c.n == 3 then
        if on == nil or on.t ~= RT.BAGS[2] then return stop("BAG TEST FAIL: " .. c.name .. " gave up a big hiking bag for a satchel") end
        return stop("BAG TEST PASS: " .. c.name .. " put on a school bag, changed it for a big hiking bag with all they had (load " .. table.concat(c.loads, ", ") .. "), kept the bandage in it, and left a satchel lying")
    end
    c.loads[#c.loads + 1] = Carry.tenths(Carry.load(rec))
    if c.n == 2 and (Carry.count(rec, "Base.Bandage") ~= 1 or Carry.count(rec, "Base.Shoes_Black") ~= 0) then
        return stop("BAG TEST FAIL: of what was in the bag " .. c.name .. " kept " .. Carry.count(rec, "Base.Bandage") .. " bandage(s) and " .. Carry.count(rec, "Base.Shoes_Black") .. " pair(s) of shoes")
    end
    c.n = c.n + 1
    if not RT.bagPut(c) then return stop("BAG TEST NOT RUN: no free floor near " .. c.name .. " to put a bag on") end
    RT.after(1, RT.bagWatch)
end
function RT.bagTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Bag test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Bag test NOT RUN: no survivor nearby") end
    local rec, st = Store.get(id), RT.walkState(id)
    local name = Store.fullName(rec)
    if (Goals.busy(st) and st.fetch == nil) or st.asleep then return RT.say(player, "Bag test NOT RUN: " .. name .. " is busy or asleep") end
    Goals.drop(st, "a test")
    st.fetch = nil
    if rec.goalX ~= nil then Walk.halt(RT.bodies[id], rec) end
    local c = { id = id, name = name, player = player, keep = rec.inv, n = 1, loads = {} }
    rec.inv = nil
    Carry.put(rec, Carry.read(instanceItem("Base.Hammer")))
    for _ = 1, 4 do Carry.put(rec, Carry.read(instanceItem("Base.Apple"))) end
    c.loads[1] = Carry.tenths(Carry.load(rec))
    for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
    more.bag = c
    HN.Bag.track = {}
    if not RT.bagPut(c) then
        more.bag, HN.Bag.track = nil, nil
        rec.inv = c.keep
        Carry.touch(rec)
        return RT.say(player, "Bag test NOT RUN: no free floor near " .. name .. " to put a bag on")
    end
    RT.say(player, "Bag test: three bags for " .. name .. ", one after the other; the answer comes by itself")
    RT.after(1, RT.bagWatch)
end

-- Stock test (v0.2.97, living-plan.md L4; one press; by day, near houses). The nearest
-- survivor is fed, watered and rested, their pockets are emptied, and then nobody tells
-- them anything. PASS: they set off by themselves, came by something worth having, the
-- moves for it were seen, and they stopped. What they had is given back, what they took is
-- kept. Call rate: on command only; one look a second while it runs.
RT.STOCK_S = 165
function RT.stockWatch()
    local c = more.stock
    if c == nil then return end
    local rec = Store.get(c.id)
    local function stop(text)
        local shown, why = RT.mealShown(c.id)
        more.stock, HN.Meal.seen = nil, nil
        if rec ~= nil then for i = 1, #c.keep do Carry.put(rec, c.keep[i]) end end
        if string.find(text, "TEST PASS", 1, true) ~= nil then
            if shown then text = text .. "; " .. why else text = string.gsub(text, "TEST PASS", "TEST FAIL", 1) .. ", but " .. why end
        end
        RT.say(c.player, text)
    end
    if rec == nil or RT.bodies[c.id] == nil then return stop("STOCK TEST NOT RUN: " .. c.name .. " is gone") end
    local st = RT.walkState(c.id)
    local secs = (getTimestampMs() - c.start) / 1000
    local on = st.goal ~= nil and st.goal.name == "stock"
    if on and c.off == nil then c.off = secs end
    local got = {}
    for i = 1, rec.inv ~= nil and #rec.inv or 0 do got[i] = tostring(rec.inv[i].d) end
    local what = #got .. " thing(s) (" .. table.concat(got, ", ") .. ")"
    if c.off == nil then
        if secs < 20 then return RT.after(1, RT.stockWatch) end
        if Goals.busy(st) or st.goal ~= nil then return stop("STOCK TEST NOT RUN: something else kept " .. c.name .. " busy") end
        return stop("STOCK TEST FAIL: " .. c.name .. " has empty pockets and does not go looking")
    end
    if on and secs < RT.STOCK_S then return RT.after(1, RT.stockWatch) end
    local s = HN.Stock.score(rec, st, Places.now(), RT.bodies[c.id]:getX(), RT.bodies[c.id]:getY(), rec.z)
    local said = c.name .. " set off by themselves and has " .. what .. "; how much they want to go falls from " .. HN.round(c.score) .. " to " .. HN.round(s)
    if on then -- (poor houses, a long way between: what counts is that they found things and want it less for it)
        return stop("STOCK TEST " .. (#got > 0 and s < c.score and "PASS: " or "NOT PROVEN: ") .. said .. "; still at it after " .. RT.STOCK_S .. " s")
    end
    local last = st.gLast
    if #got == 0 then return stop("STOCK TEST NOT PROVEN: " .. c.name .. " set off by themselves and found nothing (" .. tostring(last ~= nil and last.text) .. ")") end
    if s >= c.score then return stop("STOCK TEST FAIL: " .. said) end
    return stop("STOCK TEST PASS: " .. said .. ". " .. tostring(last ~= nil and last.text))
end
function RT.stockTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Stock test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Stock test NOT RUN: no survivor nearby") end
    local rec, st, body = Store.get(id), RT.walkState(id), RT.bodies[id]
    local name = Store.fullName(rec)
    if Goals.busy(st) or st.asleep then return RT.say(player, "Stock test NOT RUN: " .. name .. " is busy or asleep") end
    if Goals.isNight() then return RT.say(player, "Stock test NOT RUN: it is night, and they stay in. Try by day") end
    Goals.drop(st, "a test")
    local c = { id = id, name = name, player = player, start = getTimestampMs(), keep = rec.inv or {} }
    rec.inv = nil
    Carry.touch(rec)
    for i = 1, #Needs.KINDS do Needs.set(rec, Needs.KINDS[i], 0) end
    if rec.gNo ~= nil then rec.gNo.stock = nil end
    for i = rec.searched ~= nil and #rec.searched or 0, 1, -1 do
        if rec.searched[i].k == "supplies" then table.remove(rec.searched, i) end
    end
    c.score = HN.Stock.score(rec, st, Places.now(), body:getX(), body:getY(), rec.z)
    HN.Stock.quiet[id] = nil
    HN.Meal.seen = {}
    more.stock = c
    st.gThinkAt = nil
    RT.say(player, "Stock test: " .. name .. " has empty pockets and a quiet day; the answer comes in under 3 minutes")
    RT.after(1, RT.stockWatch)
end

-- Make one real, hostile zombie on a chosen tile (on command only; for testing what
-- survivors see). Works with no survivor about.
function RT.zombieHere(x, y, z, player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    x, y, z = math.floor(x), math.floor(y), math.floor(z or 0)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then
        RT.say(player, "Human Nature: that tile isn't loaded")
        return
    end
    local zombie = HN.tryOnce("rt.zombieHere", function()
        return createZombie(x + 0.5, y + 0.5, z, nil, 0, IsoDirections.S)
    end)
    if zombie ~= nil then
        RT.say(player, "Zombie made at " .. x .. "," .. y)
        HN.log("made a zombie at " .. x .. "," .. y .. "," .. z)
    end
end

-- Sight check (on command only): why the survivor nearest the player does or doesn't
-- see them. One console line plus text over the player.
function RT.sightTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local line = HN.tryOnce("sense.explain", Sense.explain, RT.bodies[id], Store.get(id), RT.walkState(id), player)
    if line ~= nil then RT.say(player, line) end
end

-- Sight self-test (on command only): one person, one click. See Sense.selfTest.
function RT.sightSelfTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local lines = HN.tryOnce("sense.selfTest", Sense.selfTest, RT.bodies[id], Store.get(id), RT.walkState(id), player)
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Chase test (on command only): does a zombie walk to a survivor when pointed at
-- them? Takes 12 s; the answer comes as text over the player and a console line.
function RT.chaseTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    if HN.disabled["chase.test"] or HN.disabled["chase.testStart"] then
        RT.say(player, "Chase test failed earlier and is off for this session (see the console)")
        return
    end
    local function say(text) RT.say(player, text) end
    HN.tryOnce("chase.testStart", Chase.testStart, RT.bodies[id], Store.get(id), HN.now(), say)
end

-- Noise test (on command only): do zombies come to a noise made at a survivor?
-- Takes 12 s; the answer comes as text over the player and a console line.
function RT.noiseTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    if HN.disabled["sound.test"] or HN.disabled["sound.testStart"] then
        RT.say(player, "Noise test failed earlier and is off for this session (see the console)")
        return
    end
    local function say(text) RT.say(player, text) end
    HN.tryOnce("flee.scan", Flee.scan) -- the zombies as they stand now, not a second ago
    HN.tryOnce("sound.testStart", Sound.testStart, RT.bodies[id], Store.get(id), HN.now(), say, Chase.isChasing)
end

-- Hearing self-test (on command only): one person, one click. See Sound.selfTest.
function RT.hearSelfTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local lines = HN.tryOnce("sound.selfTest", Sound.selfTest, RT.bodies[id], Store.get(id), RT.walkState(id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Cough test (on command only): the survivor nearest the player coughs now, or
-- sneezes. The noise and the sound are the real ones; zombies in reach come.
function RT.coughTest(player, kind)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local rec = Store.get(id)
    local r = HN.tryOnce("sound.coughNow", Sound.coughNow, RT.bodies[id], rec, RT.walkState(id), HN.now(), kind or "cough")
    if r == nil then return end
    RT.say(player, Store.fullName(rec) .. ": " .. (kind or "cough") .. ", " .. r .. " tiles")
end

-- Zombie self-test (on command only): one person, one click. See Flee.selfTest.
function RT.zombieSelfTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return
    end
    local lines = HN.tryOnce("flee.selfTest", Flee.selfTest, RT.bodies[id], Store.get(id), RT.walkState(id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Skills of the survivor nearest the player (on command only: test window, console).
-- Returns the record, or nil after saying why.
local function nearestRec(player)
    if not needActive() then return nil end
    player = player or getSpecificPlayer(0)
    if player == nil then return nil end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return nil
    end
    return Store.get(id), player
end

-- For the test window: the name, one row per skill (see Skills.rows), and the lines
-- saying who they are (Traits.describe).
function RT.skillRows(player)
    if not RT.active then return nil end
    player = player or getSpecificPlayer(0)
    if player == nil then return nil end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return nil end
    local rec = Store.get(id)
    local about = Traits.describe(rec)
    local needs = HN.tryOnce("needs.describe", Needs.describe, rec)
    if needs ~= nil then about[#about + 1] = needs .. ", " .. Panic.describe(RT.walkState(id)) .. ", " .. Panic.nerveText(rec) .. ", " .. Breath.describe(RT.walkState(id)) end
    local health = HN.tryOnce("health.describe", Health.describe, rec)
    if health ~= nil then about[#about + 1] = health end
    about[#about + 1] = HN.tryOnce("weather.describe", HN.Weather.describe, rec)
    -- (v0.2.14) their pressure now, and their own make-up
    local pres = HN.tryOnce("pressure.describe", Pressure.describe, RT.walkState(id))
    local make = HN.tryOnce("pressure.makeText", Pressure.makeText, rec)
    if pres ~= nil and make ~= nil then about[#about + 1] = "In a fight: " .. pres .. "; " .. make end
    -- (v0.2.54) who they hold something against
    local held = HN.tryOnce("grudge.describe", Grudge.describe, rec, Grudge.key(player))
    if held ~= nil then
        for i = 1, #held do about[#about + 1] = held[i] end
    end
    local did = HN.tryOnce("defend.describe", Defend.describe, rec, RT.walkState(id), Grudge.key(player))
    if did ~= nil then about[#about + 1] = did end
    local nature = HN.tryOnce("defend.nature", Defend.describeNature, rec, RT.walkState(id))
    if nature ~= nil then about[#about + 1] = nature end
    about[4] = about[4] .. "; " .. tostring(HN.tryOnce("stance.nature", function() return HN.Stance.NATURES[HN.Stance.nature(rec)] end)) -- (v0.2.107)
    local toward = HN.tryOnce("stance.describe", HN.Stance.describe, rec, RT.walkState(id), Grudge.key(player)) or {} -- (v0.2.107)
    for i = 1, #toward do about[#about + 1] = toward[i] end
    local bonds = HN.tryOnce("bond.describe", HN.Bond.describe, rec, Grudge.key(player)) or {} -- (v0.2.109)
    for i = 1, #bonds do about[#about + 1] = bonds[i] end
    local people = HN.tryOnce("meet.describe", HN.Meet.describe, rec, RT.walkState(id)) or {} -- (v0.2.106)
    for i = 1, #people do about[#about + 1] = people[i] end
    local party = HN.tryOnce("party.describe", HN.Party.describe, rec, Grudge.key(player)) or {} -- (v0.2.113)
    for i = 1, #party do about[#about + 1] = party[i] end
    about[#about + 1] = HN.tryOnce("mood.describe", HN.Mood.describe, rec) -- (v0.2.121)
    about[#about + 1] = HN.tryOnce("word.describe", HN.Word.describe, rec, Grudge.key(player)) -- (v0.2.118)
    about[#about + 1] = HN.tryOnce("house.describe", HN.House.describe, rec, Grudge.key(player)) -- (v0.2.115)
    about[#about + 1] = HN.tryOnce("feud.describe", HN.Feud.describe, rec, RT.walkState(id)) -- (v0.2.114)
    return Store.fullName(rec), Skills.rows(rec), about
end

-- Every skill of the nearest survivor, to the console.
function RT.skillsList(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    if not Skills.ready or #Skills.list == 0 then
        RT.say(player, "Human Nature: the game's skill list could not be read (see the console at game start)")
        return
    end
    local rows = Skills.rows(rec)
    local about = Traits.describe(rec)
    local needs = HN.tryOnce("needs.describe", Needs.describe, rec)
    if needs ~= nil then about[#about + 1] = needs end
    -- (v0.2.35) what they make of zombies, and the kinds they would know again
    local sized = HN.tryOnce("sizeup.describe", SizeUp.describe, rec)
    if sized ~= nil then
        for i = 1, #sized do about[#about + 1] = sized[i] end
    end
    local held = HN.tryOnce("grudge.describe", Grudge.describe, rec, Grudge.key(player))
    if held ~= nil then
        for i = 1, #held do about[#about + 1] = held[i] end
    end
    local did = HN.tryOnce("defend.describe", Defend.describe, rec, RT.walkState(rec.id), Grudge.key(player))
    if did ~= nil then about[#about + 1] = did end
    HN.log(Store.fullName(rec) .. ":")
    for i = 1, #about do HN.log("  " .. about[i]) end
    HN.log("skills of " .. Store.fullName(rec) .. " (" .. #rows .. "):")
    local group = nil
    for i = 1, #rows do
        local r = rows[i]
        if r.groupName ~= group then
            group = r.groupName
            HN.log("  " .. group .. ":")
        end
        local knack = ""
        if rec.kn ~= nil and rec.kn[r.id] ~= nil then knack = "  knack " .. rec.kn[r.id] end
        HN.log("    " .. Skills.rowText(r) .. knack)
    end
    local kept = Skills.kept(rec)
    for i = 1, #kept do
        HN.log("  kept, not in this game: " .. kept[i].id .. ", " .. math.floor(kept[i].xp) .. " XP")
    end
    RT.say(player, Store.fullName(rec) .. ": " .. #rows .. " skills listed in the console")
end

-- One level more in a skill, for the nearest survivor. key: the skill's id or its
-- name on screen.
function RT.skillUp(key, player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    local id = Skills.find(key)
    if id == nil then
        RT.say(player, "Human Nature: no skill called " .. tostring(key))
        return nil
    end
    local lv, why = Skills.levelUp(rec, id, "debug")
    local name = Skills.byId[id].name
    if why ~= nil then
        RT.say(player, Store.fullName(rec) .. ": " .. name .. " " .. tostring(lv) .. ", " .. why)
    else
        -- the level-up line itself comes from Skills.add (debug on); over the head only
        local text = Store.fullName(rec) .. " is now " .. name .. " " .. tostring(lv)
        if not HN.debug then HN.log(text) end
        if HaloTextHelper ~= nil then
            HN.tryOnce("rt.halo", function() HaloTextHelper.addText(player, text) end)
        end
    end
    return lv
end

-- Ears and eyes self-test (v0.1.66, on command only): checks the stage 5 rules on
-- scratch copies with each trait, in this world's light right now, then says what
-- the nearest survivor's own ears and eyes do. Nothing about them changes. Returns
-- lines; the last is the summary. A few dozen table reads and 2 game calls.
function RT.senseSelfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res = pcall(fn)
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "senses test " .. n .. " ok: " .. what
        elseif good then
            lines[#lines + 1] = "senses test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "senses test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function copy(trait) return { id = "senseTest", tr = { trait } } end
    local now = HN.now()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local function near(a, b) return math.abs(a - b) < 0.0001 end
    step("ears: Deaf hears nothing, Hard of Hearing 1/4.5 as far, Keen Hearing as far as anyone", function()
        local d, h, k, o = Sound.ears(copy("base:deaf")), Sound.ears(copy("base:hardofhearing")), Sound.ears(copy("base:keenhearing")), Sound.ears(copy("none"))
        if d ~= 0 or not near(h, 1 / 4.5) or k ~= 1 or o ~= 1 then return d .. ", " .. h .. ", " .. k .. ", " .. o end
        return true
    end)
    step("a Deaf copy of " .. Store.fullName(rec) .. " hears nothing right now", function()
        local share = Sound.dull({}, now, copy("base:deaf"))
        if share ~= 0 then return "share " .. share end
        return true
    end)
    step("close by from any side: 3.5 tiles, Keen Hearing 6.5, Hard of Hearing 2.5, Deaf 2", function()
        local a, b, c, d = Flee.feltRange(copy("none")), Flee.feltRange(copy("base:keenhearing")), Flee.feltRange(copy("base:hardofhearing")), Flee.feltRange(copy("base:deaf"))
        if a ~= 3.5 or b ~= 6.5 or c ~= 2.5 or d ~= 2 then return a .. ", " .. b .. ", " .. c .. ", " .. d end
        return true
    end)
    local day = Sense.day
    step("view: Eagle Eyed wider by day, Night Vision by night (daylight now " .. HN.round(day * 100) .. " in 100)", function()
        Sense.setEyes(copy("base:eagleeyed"))
        local ee = Sense.eyeExtra
        Sense.setEyes(copy("base:nightvision"))
        local nv = Sense.eyeExtra
        Sense.setEyes(copy("none"))
        local plain = Sense.eyeExtra
        local wantEE = math.sin(Sense.CONE_WIDEN * day * math.pi / 180)
        local wantNV = math.sin(Sense.CONE_WIDEN * (1 - day) * math.pi / 180)
        if plain ~= 0 or not near(ee, wantEE) or not near(nv, wantNV) then return "EE " .. ee .. ", NV " .. nv .. ", plain " .. plain end
        return true
    end)
    local plainR, nvR = 0, 0
    step("in this light here, Night Vision sees an unlit zombie at least as far, and never under 14 tiles (less in rain and fog)", function()
        Sense.setEyes(copy("none"))
        plainR = Sense.spotRange(body, x, y, z, now)
        Sense.setEyes(copy("base:nightvision"))
        nvR = Sense.spotRange(body, x, y, z, now)
        if nvR < plainR - 0.0001 then return "Night Vision " .. nvR .. " < " .. plainR end
        local floorR = Sense.RANGE * Sense.NV_FLOOR
        if body:isOutside() == true then floorR = floorR * Sense.weather end
        if floorR < Sense.MIN_RANGE then floorR = Sense.MIN_RANGE end
        if nvR < floorR - 0.0001 then return "only " .. nvR .. " (floor " .. floorR .. ")" end
        return true
    end)
    -- what this survivor's own ears and eyes do
    Sense.setEyes(rec)
    local own = {}
    local ears = Sound.ears(rec)
    if ears == 0 then own[#own + 1] = "deaf" elseif ears < 1 then own[#own + 1] = "hears 1/4.5 as far" end
    own[#own + 1] = "senses close zombies at " .. HN.round(Flee.feltRange(rec) * 10) / 10 .. " tiles"
    if Sense.eyeExtra > 0 then own[#own + 1] = "sees " .. HN.round(math.asin(Sense.eyeExtra) * 180 / math.pi) .. " degrees further round each side now" end
    if Sense.eyeExtra < -0.01 then own[#own + 1] = "sees " .. HN.round(-math.asin(Sense.eyeExtra) * 180 / math.pi) .. " degrees less to each side now (tired)" end
    own[#own + 1] = "sees an unlit zombie at " .. HN.round(Sense.spotRange(body, x, y, z, now)) .. " tiles here now (Night Vision: " ..
        HN.round(nvR) .. ", without: " .. HN.round(plainR) .. ")"
    lines[#lines + 1] = Store.fullName(rec) .. " (" .. Traits.traitNames(rec) .. "): " .. table.concat(own, "; ")
    lines[#lines + 1] = "SENSES TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

function RT.senseTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("rt.senseTest", RT.senseSelfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Hunger, thirst or tiredness one moodle level up for the nearest survivor (debug,
-- on command only; past the top it goes back to 0). Returns the status line.
function RT.needUp(kind, player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    if Needs.FIELD[kind] == nil then
        RT.say(player, "Human Nature: no need called " .. tostring(kind) .. " (hunger, thirst or fatigue)")
        return nil
    end
    local lv = HN.tryOnce("needs.raise", Needs.raise, rec, kind)
    if lv == nil then return nil end
    local text = Store.fullName(rec) .. ": " .. Needs.describe(rec)
    RT.say(player, text)
    return text
end

-- Frighten the nearest survivor (debug, on command only): panic to 65, Frightened.
-- It falls again by itself, at the game's rate.
function RT.frighten(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    local st = RT.walkState(rec.id)
    Panic.set(rec, st, 65)
    local text = Store.fullName(rec) .. ": " .. Panic.describe(st)
    RT.say(player, text)
    return text
end

-- Wind the nearest survivor (debug, on command only): breath to 0.2, Excessive
-- Exertion. It comes back by itself, at the game's rate, once they stand still.
function RT.winded(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    local st = RT.walkState(rec.id)
    Breath.set(rec, st, 0.2)
    local text = Store.fullName(rec) .. ": " .. Breath.describe(st)
    RT.say(player, text)
    return text
end

-- Who they are self-test (v0.1.72, on command only): see Traits.selfTest.
function RT.whoTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("traits.selfTest", Traits.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Voice self-test (v0.1.74, on command only): see Voice.selfTest.
function RT.voiceTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("voice.selfTest", Voice.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Scheduler (v0.1.105, on command only). The self-test runs a private scheduler on
-- a pretend clock (see Sched.selfTest); it needs no survivor.
function RT.schedTest(player)
    if player == nil then player = getSpecificPlayer(0) end
    local lines = HN.tryOnce("sched.selfTest", Sched.selfTest)
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
    return lines[#lines]
end

-- The job timings: printed to the console, and returned for the test window.
function RT.schedReport()
    local lines = Sched:report()
    for i = 1, #lines do HN.log(lines[i]) end
    return lines
end

-- The budget button: 1, 2, 3, 4, 6, 8 ms a frame, round and round (this session).
function RT.schedBudget()
    return Sched:nextBudget()
end

-- Breath self-test (on command only): see Breath.selfTest.
function RT.breathTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("breath.selfTest", Breath.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- (v0.1.127) Health: the nearest survivor's 17 body parts, to the console.
function RT.bodyParts(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    local text = HN.tryOnce("health.describe", Health.describe, rec)
    local rows = HN.tryOnce("health.list", Health.list, rec)
    if text == nil or rows == nil then return nil end
    HN.log("body of " .. Store.fullName(rec) .. ": " .. text)
    for i = 1, #rows do HN.log("  " .. rows[i]) end
    RT.say(player, Store.fullName(rec) .. ": " .. text .. " (all 17 parts in the console)")
    return text
end

-- (v0.1.127) Trip the nearest survivor: the fall, and the game's injury roll.
function RT.trip(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    local body, st = RT.bodies[rec.id], RT.walkState(rec.id)
    if body == nil or st == nil then return nil end
    if st.down ~= nil then
        RT.say(player, Store.fullName(rec) .. " is down already")
        return nil
    end
    HN.tryOnce("bump.fall", Bump.fall, body, rec, st, "trip", "trips (test window)")
    local text = Store.fullName(rec) .. " trips. " .. (HN.tryOnce("health.describe", Health.describe, rec) or "")
    RT.say(player, text)
    return text
end

-- (v0.1.127) Health self-test (on command only): see Health.selfTest.
function RT.healthTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("health.selfTest", Health.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Panic self-test (on command only): see Panic.selfTest.
function RT.panicTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("panic.selfTest", Panic.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id), Flee)
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Pressure test (v0.2.14, on command only): see Pressure.selfTest. Plain sums on
-- made-up numbers, then the nearest survivor's own make-up and what 1, 3 and 5
-- zombies close would do to them. Nothing is made and nobody is changed.
function RT.pressureTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("pressure.selfTest", Pressure.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Combat self-test (v0.2.73, combat-plan.md stage 11; on command only): see Gun.selfTest.
-- The sums of shooting, of gun-or-quiet-weapon and of pain, and every call made on a
-- gun asked once of a scratch pistol. Nothing is made and nobody is changed.
function RT.combatTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("gun.selfTest", Gun.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Company test (v0.2.33, combat-plan.md piece 11, stage P5; one press; it makes no
-- zombies and changes nothing). "The same fight alone and beside a trusted person":
-- the survivor nearest you must see you within Pressure.FRIEND_R tiles (Invisible off).
-- How fast their pressure builds is worked out twice from their own state right now,
-- once trusting nobody and once trusting you, and each is turned into the seconds
-- three zombies close by would take to bring them to their first line.
--  * PASS: you count as company, and beside you it builds slower.
--  * FAIL: you do not count, or it is no slower.
--  * NOT RUN: no body, they do not see you, or you are too far off.
-- Call rate: on command only; plain sums and the reads Pressure.speed already makes.
RT.COMPANY_ZOMBIES = 3
function RT.companyTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local body, st = RT.bodies[rec.id], RT.walkState(rec.id)
    local name = Store.fullName(rec)
    if body == nil then
        RT.say(player, "Company test NOT RUN: " .. name .. " has no body")
        return
    end
    if not st.seesPlayer or st.seenX == nil then
        RT.say(player, "Company test NOT RUN: " .. name .. " does not see you. Turn Invisible off and stand in front of them, within " ..
            Pressure.FRIEND_R .. " tiles")
        return
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), st.seenX, st.seenY))
    if d > Pressure.FRIEND_R then
        RT.say(player, "Company test NOT RUN: " .. name .. " sees you " .. HN.round(d) .. " tiles off. Stand within " .. Pressure.FRIEND_R)
        return
    end
    local now = HN.now()
    local had = Flee.trustPlayer[rec.id]
    local ok, alone, with, friends = pcall(function()
        Flee.trustPlayer[rec.id] = nil
        local a = Pressure.speed(rec, st, body, now)
        Flee.trustPlayer[rec.id] = true
        local w = Pressure.speed(rec, st, body, now)
        local _, n = Pressure.company(rec, st, body, now)
        return a, w, n
    end)
    Flee.trustPlayer[rec.id] = had -- whatever they thought of you before
    if not ok then
        RT.say(player, "Company test NOT RUN: the sums failed (" .. tostring(alone) .. ")")
        return
    end
    local over = RT.COMPANY_ZOMBIES * Pressure.W_NEAR - Pressure.carries(rec, body)
    if over < 0.5 then over = 0.5 end
    local up1 = Pressure.lines(Pressure.takes(rec))
    local builds, sheds = Pressure.builds(rec), Pressure.sheds(rec)
    local function secs(k)
        local t = Pressure.timeTo(up1, Pressure.rate(over, RT.COMPANY_ZOMBIES, 4, true, k, builds, sheds))
        return t ~= nil and (HN.round(t * 10) / 10) or "never"
    end
    local detail = " (" .. RT.COMPANY_ZOMBIES .. " zombies close by would bring them to their first line in " .. tostring(secs(alone)) ..
        " s alone and " .. tostring(secs(with)) .. " s beside you; it builds x" .. HN.round(alone * 100) / 100 .. " alone, x" ..
        HN.round(with * 100) / 100 .. " beside you; people they trust within " .. Pressure.FRIEND_R .. " tiles: " .. tostring(friends) .. ")"
    if friends < 1 then
        RT.say(player, "COMPANY TEST FAIL: " .. name .. " sees you " .. HN.round(d) .. " tiles off, but you do not count as company" .. detail)
    elseif with < alone then
        RT.say(player, "COMPANY TEST PASS: beside you " .. name .. "'s pressure builds slower" .. detail)
    else
        RT.say(player, "COMPANY TEST FAIL: beside you " .. name .. "'s pressure builds no slower" .. detail)
    end
end

-- Size-up test (v0.2.35, combat-plan.md piece 12, stage Z1; one press). Three zombies are
-- made RT.SIZE_DIST tiles from the survivor nearest you and set after them: a shambler, a
-- runner, and a shambler with RT.SIZE_TOUGH times an ordinary one's health. Nothing is
-- held. First the test only watches, until the chase list has measured the pace of the
-- shambler and the runner. Then it deals the shambler and the tough one a blow a second
-- with the game's own hit, and tells the survivor of each as the fight would
-- (Fight.onBlow), until the tough one has taken RT.SIZE_NEED times what puts most down.
-- Any test zombie that comes within RT.SIZE_NEAR tiles of them is taken away.
--  * PASS: they hold the runner faster than the shambler by half a level or more, the
--    shambler went down like an ordinary one, and the tough one counts for more than it.
--  * FAIL: one of those is not so. Every pace and number is in the answer.
--  * NOT RUN: no survivor, busy, Invisible off, no free ground, or the pace of one of
--    them could not be measured (it never walked two pointings in a row).
-- What they learn from the test zombies is taken back afterwards.
-- Call rate: on command only; one look every 1/4 s for at most RT.SIZE_S s.
RT.SIZE_S = 40
RT.SIZE_DIST = 12
RT.SIZE_RUNWAY = 24       -- (v0.2.38) the runner starts this far off if the ground is free: at 12 it was taken away after one look at its pace, still getting up to speed
RT.SIZE_WATCH_S = 14
RT.SIZE_TOUGH = 3
RT.SIZE_NEED = 1.5
RT.SIZE_BLOW = 15         -- the damage asked of the game's hit: about 1 health a blow (HN_Fight's sum)
RT.SIZE_BLOWS = 14
RT.SIZE_NEAR = 2.5
RT.SIZE_NAMES = { "the shambler", "the runner", "the tough one" }

local function sizeEnd(c, text)
    local n = removeZombies(c.made)
    more.size = nil
    sizeBack(c.id, c.keep, c.zs)
    RT.say(c.player, text)
    HN.log("SIZE-UP TEST: removed " .. n .. " test zombie(s); what " .. c.name .. " learned from them is taken back")
end

local function sizeNum(v) return tostring(HN.round((v or 0) * 100) / 100) end

local function sizeStep()
    local c = more.size
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        sizeEnd(c, "SIZE-UP TEST NOT RUN: " .. c.name .. " went away (if they died, the console says so)")
        return
    end
    local st = RT.walkState(c.id)
    local now = HN.now()
    local t = (now - c.start) / 1000
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local blow = c.blowing and now >= c.blowAt
    if blow then c.blowAt, c.blows = now + 1000, c.blows + 1 end
    for i = 1, 3 do
        local z = c.zs[i]
        if not c.out[i] then
            if z:isDead() or z:getCurrentSquare() == nil then
                c.out[i] = true
            else
                HN.tryOnce("rt.sizeLook", function()
                    Chase.seat(z, rec, now, bx, by, bz)
                    local w, f, tk = SizeUp.of(rec, st, z, now)
                    c.w[i], c.f[i], c.t[i] = w, f, tk
                    c.p[i] = Chase.pace(z) or c.p[i]
                    if blow and i ~= 2 then
                        local before = z:getHealth()
                        z:Hit(Fight.hands(), body, RT.SIZE_BLOW, false, 1)
                        local dead = z:isDead() == true
                        local lost = before - z:getHealth()
                        if dead then lost = before end
                        local took = Fight.onBlow ~= nil and Fight.onBlow(rec, st, z, lost, dead, now) or nil
                        c.took[i] = took or c.took[i]
                        c.hits[i] = (c.hits[i] or 0) + 1
                        if dead then
                            c.out[i], c.died[i] = true, true
                        else
                            w, f, tk = SizeUp.of(rec, st, z, now)
                            c.w[i], c.t[i] = w, tk
                        end
                    end
                    -- never left to reach them: the answer does not need it
                    if not c.out[i] and HN.dist2(bx, by, z:getX(), z:getY()) <= RT.SIZE_NEAR * RT.SIZE_NEAR
                            and (i ~= 2 or c.p[2] ~= nil) then
                        z:removeFromWorld()
                        z:removeFromSquare()
                        c.out[i] = true
                    end
                end)
            end
        end
    end
    if not c.blowing and ((c.p[1] ~= nil and c.p[2] ~= nil) or t >= RT.SIZE_WATCH_S or c.out[1] or c.out[2]) then
        if c.p[1] == nil or c.p[2] == nil then
            sizeEnd(c, "SIZE-UP TEST NOT RUN: the pace of " .. (c.p[2] == nil and "the runner" or "the shambler") ..
                " could not be measured in " .. RT.SIZE_WATCH_S .. " s (it never walked two pointings in a row). Try on open ground")
            return
        end
        c.blowing, c.blowAt = true, now
        HN.log("SIZE-UP TEST: seen moving, the shambler at " .. sizeNum(c.p[1]) .. " and the runner at " .. sizeNum(c.p[2]) ..
            " tiles a second; now the shambler and the tough one are hit")
    end
    local done = c.blowing and ((c.took[3] or 0) >= RT.SIZE_NEED or c.out[3] or c.blows >= RT.SIZE_BLOWS)
    if not done and t < RT.SIZE_S then
        RT.after(0.25, sizeStep)
        return
    end
    local detail = " (seen moving: the shambler " .. sizeNum(c.p[1]) .. ", the runner " .. sizeNum(c.p[2]) .. ", the tough one " ..
        (c.p[3] ~= nil and sizeNum(c.p[3]) or "not measured") .. " tiles a second; fast levels " .. sizeNum(c.f[1]) .. ", " .. sizeNum(c.f[2]) ..
        ", " .. sizeNum(c.f[3]) .. "; the shambler took x" .. sizeNum(c.took[1]) .. " of an ordinary one in " .. (c.hits[1] or 0) ..
        " blow(s)" .. (c.died[1] and " and died" or "") .. ", the tough one x" .. sizeNum(c.took[3]) .. " in " .. (c.hits[3] or 0) ..
        (c.died[3] and " and died" or " and is still up") .. "; " .. c.name .. " counts them " .. sizeNum(c.w[1]) .. ", " ..
        sizeNum(c.w[2]) .. " and " .. sizeNum(c.w[3]) .. ")"
    if not c.blowing then
        sizeEnd(c, "SIZE-UP TEST FAIL: no answer in " .. RT.SIZE_S .. " s" .. detail)
    elseif (c.f[2] or 0) < (c.f[1] or 0) + 0.5 then
        sizeEnd(c, "SIZE-UP TEST FAIL: " .. c.name .. " does not hold the runner faster than the shambler" .. detail)
    elseif (c.took[3] or 0) < RT.SIZE_NEED or c.died[3] then
        sizeEnd(c, "SIZE-UP TEST FAIL: the tough one was not learned to be tough" .. detail)
    elseif (c.took[1] or 0) >= RT.SIZE_NEED then
        sizeEnd(c, "SIZE-UP TEST FAIL: the shambler came out as tough as the tough one" .. detail)
    elseif not ((c.w[2] or 0) > (c.w[1] or 0) and (c.w[3] or 0) > (c.w[1] or 0)) then
        sizeEnd(c, "SIZE-UP TEST FAIL: the runner and the tough one do not both count for more than the shambler" .. detail)
    else
        sizeEnd(c, "SIZE-UP TEST PASS: " .. c.name .. " tells the three apart: the runner by its pace, the tough one by the blows it took" .. detail)
    end
end

function RT.sizeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Size-up test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Size-up test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or Goals.busy(st) then
        RT.say(player, "Size-up test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Size-up test NOT RUN: turn Invisible on first (debug menu), or the zombies go for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    -- three free squares side by side, RT.SIZE_DIST tiles off: the way they face first, then round
    local cell, spots = getCell(), nil
    for turn = 0, 7 do
        local a = turn * math.pi / 4
        local ux, uy = fx * math.cos(a) - fy * math.sin(a), fx * math.sin(a) + fy * math.cos(a)
        local found = {}
        for i = 1, 3 do
            local off = (i - 2) * 2
            local zx, zy = bx + ux * RT.SIZE_DIST - uy * off, by + uy * RT.SIZE_DIST + ux * off
            local sq = cell:getGridSquare(math.floor(zx), math.floor(zy), bz)
            if sq == nil or not sq:isFree(false) then break end
            found[i] = { zx, zy }
        end
        if #found == 3 then
            spots = found
            -- (v0.2.38) a longer run-up for the runner, if that square is free too
            local fx2, fy2 = bx + ux * RT.SIZE_RUNWAY, by + uy * RT.SIZE_RUNWAY
            local far = cell:getGridSquare(math.floor(fx2), math.floor(fy2), bz)
            if far ~= nil and far:isFree(false) then spots[2] = { fx2, fy2 } end
            break
        end
    end
    if spots == nil then
        RT.say(player, "Size-up test NOT RUN: no free ground " .. RT.SIZE_DIST .. " tiles from " .. name .. " for three zombies. Try on open ground")
        return
    end
    -- for the test they start as someone who knows nothing of zombies; what they knew is put back after
    local keep = sizeHold(rec, true)
    local now = HN.now()
    local made, zs = {}, {}
    for i = 1, 3 do
        local z = HN.tryOnce("rt.sizeZombie", function() return createZombie(spots[i][1], spots[i][2], bz, nil, 0, IsoDirections.S) end)
        if z ~= nil then
            made[#made + 1] = z
            zs[i] = z
            HN.tryOnce("rt.sizeMake" .. i, function()
                if i == 2 then z:doSprinter() else z:doShambler() end
                z:setHealth(SizeUp.TAKES * (i == 3 and RT.SIZE_TOUGH or 1))
                z:faceLocationF(bx, by)
                Chase.seat(z, rec, now, bx, by, bz)
            end)
        end
    end
    if #made < 3 then
        removeZombies(made)
        rec.zk, rec.zw, rec.zkHot = keep.zk, keep.zw, keep.hot
        RT.say(player, "Size-up test NOT RUN: the three zombies could not be made")
        return
    end
    HN.tryOnce("flee.scan", Flee.scan)
    st.zLookAt = now + 300
    more.size = { id = id, name = name, player = player, made = made, zs = zs, start = now, keep = keep, blows = 0,
        out = {}, died = {}, p = {}, f = {}, t = {}, w = {}, took = {}, hits = {} }
    RT.say(player, "Size-up test: a shambler, a runner and a tough one " .. RT.SIZE_DIST .. " tiles from " .. name ..
        "; the answer comes in under " .. RT.SIZE_S .. " s")
    HN.log("SIZE-UP TEST: made a shambler, a runner and a tough one (x" .. RT.SIZE_TOUGH .. " health) " .. RT.SIZE_DIST ..
        " tiles from " .. name .. " and set them after them; nothing is held")
    RT.after(0.25, sizeStep)
end

-- Pace test (v0.2.37, for combat-plan.md piece 12; one press; it makes no zombies). How
-- fast does a survivor's body really cover ground? The survivor nearest you walks
-- RT.PACE_DIST tiles over open ground, runs back, and sprints out again. Each stretch is
-- timed between two of the test's own looks, from RT.PACE_SKIP tiles after they set off
-- to RT.PACE_SKIP tiles before the end, so setting off and stopping are left out.
--  * PASS: all three were measured, and a walk is slower than a run is slower than a
--    sprint. The answer has the three paces in tiles a second: they set the lines
--    HN_SizeUp holds a zombie's pace against.
--  * FAIL: measured, but not in that order.
--  * NOT RUN: no survivor, busy, no open ground, interrupted, or a stretch not finished.
-- Call rate: on command only; one look every 1/4 s, three stretches of at most
-- RT.PACE_LEG_S s.
RT.PACE_DIST = 14
RT.PACE_SKIP = 2
RT.PACE_LEG_S = 25
RT.PACE_WORDS = { "walk", "run", "sprint" }

-- A straight row of `dist` free squares from this body: the way they face first, then
-- round by eighths of a turn. Returns the unit direction, or nil. On command only.
local function straightWay(body, dist)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    fx, fy = fx / len, fy / len
    local cell = getCell()
    for turn = 0, 7 do
        local a = turn * math.pi / 4
        local dx, dy = fx * math.cos(a) - fy * math.sin(a), fx * math.sin(a) + fy * math.cos(a)
        -- (v0.2.43: a wall or a fence between two free squares counts too; a Pace test once
        -- went round by a door and timed the wrong ground)
        local open, from = true, body:getCurrentSquare()
        for i = 1, dist do
            local sq = cell:getGridSquare(math.floor(bx + dx * i), math.floor(by + dy * i), bz)
            if sq == nil or not sq:isFree(false) or (from ~= nil and sq ~= from and from:isBlockedTo(sq)) then
                open = false
                break
            end
            from = sq
        end
        if open then return dx, dy end
    end
    return nil
end

local function paceEnd(c, text)
    more.pace = nil
    HN.tryOnce("rt.paceBack", function()
        local body = RT.bodies[c.id]
        if body ~= nil and body:getCurrentSquare() ~= nil then Body.setPace(body, 0) end
    end)
    RT.say(c.player, text)
end

-- The next stretch: out on the first and third, back on the second.
local function paceLeg(c, body, rec, st, now)
    c.leg = c.leg + 1
    c.sx, c.sy = body:getX(), body:getY()
    if c.leg == 2 then c.tx, c.ty = c.x0, c.y0 else c.tx, c.ty = c.x1, c.y1 end
    c.legAt, c.t0, c.m0, c.doneAt = now, nil, nil, nil
    Body.setQuiet(body, false)
    Body.setPace(body, c.leg - 1)
    Walk.go(body, rec, st, c.tx, c.ty, c.z, nil, nil, "pace test")
end

local function paceNum(v) return tostring(HN.round(v * 100) / 100) end

local function paceStep()
    local c = more.pace
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        paceEnd(c, "PACE TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local st = RT.walkState(c.id)
    local now = HN.now()
    if st.fleeing or st.down ~= nil or st.stand then
        paceEnd(c, "PACE TEST NOT RUN: " .. c.name .. " was interrupted (" ..
            (st.down ~= nil and "they fell" or "zombies about") .. "). Try again somewhere quiet")
        return
    end
    -- how far along the stretch they are: only ground covered toward its end counts
    local total = math.sqrt(HN.dist2(c.tx, c.ty, c.sx, c.sy))
    local moved = 0
    if total > 0 then moved = ((body:getX() - c.sx) * (c.tx - c.sx) + (body:getY() - c.sy) * (c.ty - c.sy)) / total end
    if c.v[c.leg] == nil then
        if c.t0 == nil and moved >= RT.PACE_SKIP then
            c.t0, c.m0 = now, moved
        elseif c.t0 ~= nil and moved >= total - RT.PACE_SKIP and now > c.t0 then
            c.v[c.leg], c.over[c.leg], c.doneAt = (moved - c.m0) * 1000 / (now - c.t0), moved - c.m0, now
        end
        if c.v[c.leg] == nil and now - c.legAt > RT.PACE_LEG_S * 1000 then
            paceEnd(c, "PACE TEST NOT RUN: " .. c.name .. " did not finish the stretch at a " .. RT.PACE_WORDS[c.leg] .. " in " ..
                RT.PACE_LEG_S .. " s (" .. paceNum(moved) .. " of " .. paceNum(total) .. " tiles). Try on open ground")
            return
        end
    end
    if c.v[c.leg] ~= nil then
        if c.leg >= 3 then
            local w, r, s = c.v[1], c.v[2], c.v[3]
            local detail = c.name .. " walks at " .. paceNum(w) .. ", runs at " .. paceNum(r) .. " and sprints at " .. paceNum(s) ..
                " tiles a second (timed over " .. paceNum(c.over[1]) .. ", " .. paceNum(c.over[2]) .. " and " .. paceNum(c.over[3]) .. " tiles)"
            if w < r and r < s then
                paceEnd(c, "PACE TEST PASS: " .. detail)
            else
                paceEnd(c, "PACE TEST FAIL: a walk should be slower than a run, and a run than a sprint: " .. detail)
            end
            return
        end
        -- the next stretch once this walk is over (or 3 s on, if the walk never says so)
        if rec.goalX == nil or now - c.doneAt > 3000 then paceLeg(c, body, rec, st, now) end
    end
    RT.after(0.25, paceStep)
end

function RT.paceTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Pace test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Pace test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or st.swinging or st.stand or Goals.busy(st) then
        RT.say(player, "Pace test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local ux, uy = straightWay(body, RT.PACE_DIST)
    if ux == nil then
        RT.say(player, "Pace test NOT RUN: no " .. RT.PACE_DIST .. " free tiles in a straight line from " .. name .. ". Try on open ground")
        return
    end
    local c = { id = id, name = name, player = player, z = bz, leg = 0, v = {}, over = {},
        x0 = bx, y0 = by, x1 = bx + ux * RT.PACE_DIST, y1 = by + uy * RT.PACE_DIST }
    more.pace = c
    paceLeg(c, body, rec, st, HN.now())
    RT.say(player, "Pace test: " .. name .. " walks " .. RT.PACE_DIST .. " tiles, runs back and sprints out again; the answer comes in under a minute")
    RT.after(0.25, paceStep)
end

-- Runner test (v0.2.38, combat-plan.md piece 12, stage Z3; one press). One runner is made
-- RT.RUNNER_DIST tiles from the survivor nearest you, down a straight row of open ground,
-- and set after them. Nothing is held and nothing is handed to them: armed or not, they
-- do what they would. On its way in they see how fast it is.
--  * PASS: after RT.RUNNER_S s, or once it is dead, it never got its teeth or nails into
--    them from behind. The answer says what they did (stood, shoved it, ran and at what
--    pace) and how fast they held it to be.
--  * FAIL: it wounded them from behind.
--  * NOT RUN: no survivor, busy, Invisible off, no open ground, or the zombie went away.
-- What they learn from the made runner is taken back afterwards.
-- Call rate: on command only; one look every 1/4 s for at most RT.RUNNER_S s.
RT.RUNNER_DIST = 20
RT.RUNNER_S = 30

local function runnerEnd(c, text)
    sizeBack(c.id, c.keep, c.made)
    local n = removeZombies(c.made)
    more.runner = nil
    RT.say(c.player, text)
    HN.log("RUNNER TEST: removed " .. n .. " test zombie(s); what " .. c.name .. " learned from it is taken back")
end

local function runnerStep()
    local c = more.runner
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        runnerEnd(c, "RUNNER TEST NOT RUN: " .. c.name .. " went away (if they died, the console says so)")
        return
    end
    local st = RT.walkState(c.id)
    local now = HN.now()
    local t = (now - c.start) / 1000
    local z = c.z
    local alive = not z:isDead() and z:getCurrentSquare() ~= nil
    local d = nil
    if alive then
        HN.tryOnce("rt.runnerLook", function()
            Chase.seat(z, rec, now, body:getX(), body:getY(), math.floor(body:getZ()))
            local _, f = SizeUp.of(rec, st, z, now)
            if f > c.f then c.f = f end
            c.p = Chase.pace(z) or c.p
        end)
        d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
        if c.closest == nil or d < c.closest then c.closest = d end
    end
    -- what they did, look by look
    if st.fleeing then
        local p = (st.fleePace or 0) + 1
        c.paces[p] = (c.paces[p] or 0) + 1
    end
    if st.stand then c.stood = true end
    local last = Fight.last
    if last ~= nil and last ~= c.seen and last.id == c.id then
        c.seen = last
        if last.stomp then c.stomps = c.stomps + 1 elseif last.weapon ~= nil then c.swings = c.swings + 1 else c.shoves = c.shoves + 1 end
        if c.first == nil then c.first = last.stomp and "a stomp" or (last.weapon ~= nil and "a swing" or "a shove") end
    end
    local bite = Fight.lastBite
    if bite ~= nil and bite ~= c.bite and bite.id == c.id then
        c.bite = bite
        if bite.what == "wound" then
            if bite.pos == 0 then c.behind = c.behind + 1 else c.front = c.front + 1 end
        end
    end
    local did = {}
    if c.stood then did[#did + 1] = "stood their ground" end
    if c.first ~= nil then
        did[#did + 1] = "met it with " .. c.first .. " (" .. c.shoves .. " shove(s), " .. c.swings .. " swing(s), " .. c.stomps .. " stomp(s))"
    end
    if c.paces[1] + c.paces[2] + c.paces[3] > 0 then
        did[#did + 1] = "got away from it: walked in " .. c.paces[1] .. " look(s), ran in " .. c.paces[2] .. ", sprinted in " .. c.paces[3]
    end
    if #did == 0 then did[1] = "did nothing about it" end
    local detail = " (" .. table.concat(did, "; ") .. "; they held it at fast level " .. tostring(HN.round(c.f * 100) / 100) ..
        (c.p ~= nil and (", seen at " .. tostring(HN.round(c.p * 100) / 100) .. " tiles a second") or ", its pace never seen") ..
        "; nearest it came " .. tostring(HN.round((c.closest or 99) * 10) / 10) .. " tiles; wounds from the front " .. c.front .. ")"
    if c.behind > 0 then
        runnerEnd(c, "RUNNER TEST FAIL: the runner got at " .. c.name .. " from behind" .. detail)
    elseif not alive and z:isDead() then
        runnerEnd(c, "RUNNER TEST PASS: " .. c.name .. " killed the runner, and it never got at them from behind" .. detail)
    elseif not alive then
        runnerEnd(c, "RUNNER TEST NOT RUN: the runner went away before the test had its answer" .. detail .. ". Press again")
    elseif t >= RT.RUNNER_S then
        runnerEnd(c, "RUNNER TEST PASS: in " .. RT.RUNNER_S .. " s the runner never got at " .. c.name .. " from behind" .. detail)
    else
        RT.after(0.25, runnerStep)
    end
end

function RT.runnerTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Runner test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Runner test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or Goals.busy(st) then
        RT.say(player, "Runner test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Runner test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local ux, uy = straightWay(body, RT.RUNNER_DIST)
    if ux == nil then
        RT.say(player, "Runner test NOT RUN: no " .. RT.RUNNER_DIST .. " free tiles in a straight line from " .. name .. ". Try on open ground")
        return
    end
    local zx, zy = bx + ux * RT.RUNNER_DIST, by + uy * RT.RUNNER_DIST
    local z = HN.tryOnce("rt.runnerZombie", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
    if z == nil then
        RT.say(player, "Runner test NOT RUN: the zombie could not be made")
        return
    end
    local now = HN.now()
    local keep = sizeHold(rec)
    HN.tryOnce("rt.runnerMake", function()
        z:doSprinter()
        z:faceLocationF(bx, by)
        Chase.seat(z, rec, now, bx, by, bz)
        body:faceLocationF(zx, zy)
    end)
    HN.tryOnce("flee.scan", Flee.scan)
    st.zLookAt = now + 300
    more.runner = { id = id, name = name, player = player, made = { z }, z = z, start = now, keep = keep, f = 0,
        paces = { 0, 0, 0 }, shoves = 0, swings = 0, stomps = 0, behind = 0, front = 0, seen = Fight.last, bite = Fight.lastBite }
    local armed = Fight.weapon(id, body) ~= nil
    RT.say(player, "Runner test: a runner " .. RT.RUNNER_DIST .. " tiles in front of " .. name .. " (" ..
        (armed and "armed" or "empty hands") .. "); the answer comes in under " .. RT.RUNNER_S .. " s")
    HN.log("RUNNER TEST: made a runner " .. RT.RUNNER_DIST .. " tiles from " .. name .. " and set it after them; nothing is held")
    RT.after(0.25, runnerStep)
end

-- (v0.2.39) Where the nearest survivor's own lines sit right now, to the console: each
-- choice that has a grey, the number in the code, and where this person's line is at the
-- moment. Nothing is changed (a line that had not been asked for yet is placed, as it
-- would have been the first time they needed it). On command only.
function RT.greyList(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return nil end
    local st = RT.walkState(rec.id)
    if st == nil then return nil end
    local now = HN.now()
    local name = Store.fullName(rec)
    local function r(v) return tostring(HN.round(v * 100) / 100) end
    local function at(key, width) return Grey.line(rec, st, key, width, now) end
    local lines, off = {}, 0
    local function add(text, u, width)
        lines[#lines + 1] = "  " .. text
        if width > 0 and math.abs(u) > width * 0.02 then off = off + 1 end
    end
    local u = at("flee.leave", Flee.LEAVE_GREY)
    add("leaves when a zombie comes within " .. r(Flee.IDLE_RADIUS * (1 + u)) .. " tiles standing about, " .. r(Flee.RADIUS * (1 + u)) ..
        " walking (the numbers: " .. Flee.IDLE_RADIUS .. " and " .. Flee.RADIUS .. ")", u, Flee.LEAVE_GREY)
    u = at("flee.pace", Flee.PACE_GREY)
    add("leaving, runs with one within " .. r(Flee.RUN_DIST * (1 + u)) .. " tiles and sprints within " .. r(Flee.SPRINT_DIST * (1 + u)) ..
        " (" .. Flee.RUN_DIST .. " and " .. Flee.SPRINT_DIST .. ")", u, Flee.PACE_GREY)
    u = at("flee.fast", SizeUp.MARGIN_GREY)
    add("trusts a pace to get them away if it is " .. r(SizeUp.MARGIN + u) .. " of a level faster than the zombie (" .. SizeUp.MARGIN .. ")", u, SizeUp.MARGIN_GREY)
    u = at("fight.stand", Pressure.STAND_GREY)
    add("takes a fight that is worth " .. (u <= 0 and (r(-u) .. " zombies less than it costs, or better") or (r(u) .. " zombies more than it costs, or better")) ..
        " (0: worth what it costs)", u, Pressure.STAND_GREY)
    u = at("fight.lines", Pressure.LINES_GREY)
    local up1, up2 = Pressure.lines(Pressure.takes(rec) * (1 + u))
    local p1, p2 = Pressure.lines(Pressure.takes(rec))
    add("makes distance at pressure " .. r(up1) .. " and breaks at " .. r(up2) .. " (their own lines: " .. r(p1) .. " and " .. r(p2) .. ")", u, Pressure.LINES_GREY)
    u = at("fight.gap", Pressure.GAP_GREY)
    add("making distance, turns to face them " .. r(Pressure.GAP_TO + u) .. " tiles off (" .. Pressure.GAP_TO .. ")", u, Pressure.GAP_GREY)
    u = at("fight.restTo", Pressure.REST_TO_GREY)
    add("out of breath, stops to rest " .. r(Pressure.REST_TO + u) .. " tiles off (" .. Pressure.REST_TO .. ")", u, Pressure.REST_TO_GREY)
    u = at("fight.rest", Pressure.REST_GREY)
    add("goes back for another rest if the last was worth " .. r((Pressure.REST_WORTH + u) * 100) .. " in 100 of a quiet one (" ..
        r(Pressure.REST_WORTH * 100) .. ")", u, Pressure.REST_GREY)
    u = at("fight.floor", Fight.FLOOR_GREY)
    add("shoves a fast one down first if a shove's chance beats their weapon's by more than " .. r(u) .. " in 100 (0)", u, Fight.FLOOR_GREY)
    -- (v0.2.40) after a blow: their habit, as odds (each blow is its own moment)
    local own = Grey.own(rec, st, "fight.back")
    local function odds(x) -- of 100 blows, how many find their line at x or over
        local t = 2 * x / Fight.BACK_GREY - own
        local p = (1 - t) / 2
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    local hold, short = odds(Fight.BACK_ONE), odds(Fight.BACK_ONE - Fight.BACK_SHORT)
    add("after a blow at one zombie, calm and fresh: holds their feet about " .. r(hold * 100) .. " times in 100, takes a short step " ..
        r((short - hold) * 100) .. ", a full step back the rest; steps to the " ..
        (Grey.own(rec, st, "fight.backSide") > 0 and "right" or "left") .. " first when straight back is shut", own, 1)
    HN.log(name .. "'s own lines right now (each sits still for about " .. HN.round(Grey.PERIOD_MS / 1000) .. " s of game time, then moves):")
    for i = 1, #lines do HN.log(lines[i]) end
    local text = name .. ": " .. off .. " of " .. #lines .. " lines sit off their number right now (the list is in the console)"
    if Grey.exact then text = name .. ": every line is held on its number (exact mode)" end
    RT.say(player, text)
    return off, #lines
end

-- Tough test (v0.2.42, combat-plan.md piece 12, stage Z4; one press). One shambler with
-- RT.TOUGH_X times an ordinary one's health is made RT.STAND_DIST tiles in front of the
-- survivor nearest you and set after them. They are handed a bat if they have no
-- weapon; nothing is held. With every blow it takes and stays up for, they ask again
-- whether the fight is worth it.
--  * PASS: they gave it up (no longer standing their ground, RT.TOUGH_LEFT tiles or more
--    from it, after landing a blow) and it never hurt them; or they killed it.
--  * FAIL: it wounded them, or they were still at it after RT.TOUGH_S s.
--  * NOT RUN: no survivor, busy, Invisible off, no open ground, no weapon to hand.
-- The answer says how many blows landed, what it had taken, and how often it was put on
-- the floor. What they learn from it is taken back afterwards.
-- Call rate: on command only; one look every 1/4 s for at most RT.TOUGH_S s.
RT.TOUGH_X = 6
RT.TOUGH_S = 150
RT.TOUGH_LEFT = 4

local function toughEnd(c, text)
    sizeBack(c.id, c.keep, c.made)
    local n = removeZombies(c.made)
    more.tough = nil
    RT.say(c.player, text)
    HN.log("TOUGH TEST: removed " .. n .. " test zombie(s); what " .. c.name .. " learned from it is taken back")
end

local function toughStep()
    local c = more.tough
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        toughEnd(c, "TOUGH TEST NOT RUN: " .. c.name .. " went away (if they died, the console says so)")
        return
    end
    local st = RT.walkState(c.id)
    local now = HN.now()
    local t = (now - c.start) / 1000
    local z = c.z
    local alive = not z:isDead() and z:getCurrentSquare() ~= nil
    local d = nil
    if alive then
        HN.tryOnce("rt.toughLook", function()
            Chase.seat(z, rec, now, body:getX(), body:getY(), math.floor(body:getZ()))
            local _, _, soaked = SizeUp.known(st, z)
            if soaked / SizeUp.TAKES > c.took then c.took = soaked / SizeUp.TAKES end
        end)
        d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
    end
    local last = Fight.last
    if last ~= nil and last ~= c.seen and last.id == c.id then
        c.seen = last
        if last.hit then
            if last.stomp then c.stomps = c.stomps + 1 elseif last.weapon ~= nil then c.swings = c.swings + 1 else c.shoves = c.shoves + 1 end
            if last.knock or last.crit then c.floored = c.floored + 1 end
        end
    end
    local bite = Fight.lastBite
    if bite ~= nil and bite ~= c.bite and bite.id == c.id then
        c.bite = bite
        if bite.what == "wound" then c.wounds = c.wounds + 1 end
    end
    if st.stand then c.stood = true end
    local blows = c.swings + c.stomps
    local detail = " (" .. c.swings .. " swing(s), " .. c.shoves .. " shove(s), " .. c.stomps .. " stomp(s); on the floor " .. c.floored ..
        " time(s); it had taken " .. tostring(HN.round(c.took * 10) / 10) .. " times what puts most down, of " .. RT.TOUGH_X ..
        "; after " .. HN.round(t) .. " s" .. (d ~= nil and (", " .. tostring(HN.round(d * 10) / 10) .. " tiles from it") or "") .. ")"
    if c.wounds > 0 then
        toughEnd(c, "TOUGH TEST FAIL: the tough one got its teeth or nails into " .. c.name .. detail)
    elseif not alive and z:isDead() then
        toughEnd(c, "TOUGH TEST PASS: " .. c.name .. " killed the tough one" .. detail)
    elseif not alive then
        toughEnd(c, "TOUGH TEST NOT RUN: the zombie went away before the test had its answer" .. detail .. ". Press again")
    elseif blows + c.shoves > 0 and c.stood and not st.stand and d >= RT.TOUGH_LEFT then
        toughEnd(c, "TOUGH TEST PASS: " .. c.name .. " gave the tough one up and left it, unhurt" .. detail)
    elseif t >= RT.TOUGH_S then
        toughEnd(c, "TOUGH TEST FAIL: " .. c.name .. (c.stood and " was still at it" or " never stood up to it") .. " after " .. RT.TOUGH_S .. " s" .. detail)
    else
        RT.after(0.25, toughStep)
    end
end

function RT.toughTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Tough test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Tough test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or Goals.busy(st) then
        RT.say(player, "Tough test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Tough test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local ux, uy = straightWay(body, RT.STAND_DIST + 1)
    if ux == nil then
        RT.say(player, "Tough test NOT RUN: no " .. (RT.STAND_DIST + 1) .. " free tiles in a straight line from " .. name .. ". Try on open ground")
        return
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.toughBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) == nil then
            RT.say(player, "Tough test NOT RUN: " .. name .. " could not be handed a bat")
            return
        end
        HN.log("TOUGH TEST: " .. name .. " had no weapon and was handed a baseball bat")
    end
    local zx, zy = bx + ux * RT.STAND_DIST, by + uy * RT.STAND_DIST
    local z = HN.tryOnce("rt.toughZombie", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
    if z == nil then
        RT.say(player, "Tough test NOT RUN: the zombie could not be made")
        return
    end
    local now = HN.now()
    local keep = sizeHold(rec)
    HN.tryOnce("rt.toughMake", function()
        z:doShambler()
        z:setHealth(SizeUp.TAKES * RT.TOUGH_X)
        z:faceLocationF(bx, by)
        Chase.seat(z, rec, now, bx, by, bz)
        body:faceLocationF(zx, zy)
    end)
    HN.tryOnce("flee.scan", Flee.scan)
    st.zLookAt = now + 300
    more.tough = { id = id, name = name, player = player, made = { z }, z = z, start = now, keep = keep, took = 0,
        swings = 0, shoves = 0, stomps = 0, floored = 0, wounds = 0, seen = Fight.last, bite = Fight.lastBite }
    RT.say(player, "Tough test: a zombie with " .. RT.TOUGH_X .. " times the health " .. RT.STAND_DIST .. " tiles in front of " .. name ..
        "; the answer comes in under " .. RT.TOUGH_S .. " s")
    HN.log("TOUGH TEST: made a shambler with " .. RT.TOUGH_X .. " times an ordinary one's health " .. RT.STAND_DIST .. " tiles from " .. name ..
        " and set it after them; nothing is held")
    RT.after(0.25, toughStep)
end

-- Kind test (v0.2.46, combat-plan.md piece 12, stage Z5; one press). Do they know a
-- dangerous kind again by its clothes? For the test the survivor nearest you knows
-- nothing of zombies. First a runner dressed in RT.KIND_OUTFIT is made RT.KIND_RUN tiles
-- off, down a straight row of open ground, and set after them; it is taken away once
-- they have seen how fast it is (or before it reaches them). Then two shamblers are
-- stood RT.KIND_STAND tiles off, neither moving and neither after them: one in the same
-- outfit, one as the game dresses it.
--  * PASS: at first sight, before either has moved, they count the one in the same
--    outfit for more than the other.
--  * FAIL: they do not.
--  * NOT RUN: no survivor, busy, Invisible off, no open ground, the game did not dress a
--    zombie as asked, or the runner's pace was never seen.
-- What they learn is taken back afterwards.
-- Call rate: on command only; one look every 1/4 s for at most RT.KIND_S s.
RT.KIND_OUTFIT = "HazardSuit"
RT.KIND_RUN = 16
RT.KIND_STAND = 8
RT.KIND_S = 30
RT.KIND_DRESS_S = 3

local function kindEnd(c, text)
    sizeBack(c.id, c.keep, c.all)
    local n = removeZombies(c.made)
    more.kind = nil
    RT.say(c.player, text)
    HN.log("KIND TEST: removed " .. n .. " test zombie(s); what " .. c.name .. " learned from them is taken back")
end

local function kindStep()
    local c = more.kind
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        kindEnd(c, "KIND TEST NOT RUN: " .. c.name .. " went away (if they died, the console says so)")
        return
    end
    local st = RT.walkState(c.id)
    local now = HN.now()
    local t = (now - c.start) / 1000
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local function num(v) return tostring(HN.round((v or 0) * 100) / 100) end
    if c.phase == 1 then
        local z = c.z1
        if z:isDead() or z:getCurrentSquare() == nil then
            kindEnd(c, "KIND TEST NOT RUN: the runner went away before they had seen how fast it is. Press again")
            return
        end
        local dressed = z:getOutfitName()
        if dressed ~= RT.KIND_OUTFIT then
            if t >= RT.KIND_DRESS_S then
                kindEnd(c, "KIND TEST NOT RUN: the game did not dress the runner as " .. RT.KIND_OUTFIT .. " (it is dressed as " .. tostring(dressed) .. ")")
                return
            end
            RT.after(0.25, kindStep)
            return
        end
        local f = 0
        HN.tryOnce("rt.kindLook", function()
            Chase.seat(z, rec, now, bx, by, bz)
            local _, lv = SizeUp.of(rec, st, z, now)
            f = lv
        end)
        c.p1 = Chase.pace(z) or c.p1
        local near = HN.dist2(bx, by, z:getX(), z:getY()) <= RT.SIZE_NEAR * RT.SIZE_NEAR
        if c.p1 ~= nil and (f >= 0.75 or near) then
            c.f1 = f
            HN.tryOnce("rt.kindAway", function()
                z:removeFromWorld()
                z:removeFromSquare()
            end)
            -- the two that stand still
            local made = 0
            for i = 1, 2 do
                local zx, zy = bx + c.ux * RT.KIND_STAND - c.uy * (i * 2 - 3), by + c.uy * RT.KIND_STAND + c.ux * (i * 2 - 3)
                local zz = HN.tryOnce("rt.kindZombie", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
                if zz ~= nil then
                    made = made + 1
                    c.made[#c.made + 1], c.all[#c.all + 1] = zz, zz
                    if i == 1 then c.z2 = zz else c.z3 = zz end
                    HN.tryOnce("rt.kindStand" .. i, function()
                        zz:doShambler()
                        if i == 1 then zz:dressInNamedOutfit(RT.KIND_OUTFIT) end
                        zz:faceLocationF(bx, by)
                    end)
                end
            end
            if made < 2 then
                kindEnd(c, "KIND TEST NOT RUN: no free ground " .. RT.KIND_STAND .. " tiles from " .. c.name .. " for the two that stand")
                return
            end
            c.phase, c.at2 = 2, now
            HN.log("KIND TEST: " .. c.name .. " saw the one dressed as " .. RT.KIND_OUTFIT .. " run at " .. num(c.p1) ..
                " tiles a second (fast level " .. num(f) .. "); it is taken away, and two shamblers stand " .. RT.KIND_STAND .. " tiles off")
        elseif near or t >= RT.KIND_S then
            kindEnd(c, "KIND TEST NOT RUN: the runner's pace was never seen" .. (near and " before it reached them" or (" in " .. RT.KIND_S .. " s")) .. ". Try on open ground")
            return
        end
        RT.after(0.25, kindStep)
        return
    end
    -- phase 2: at first sight
    local z2, z3 = c.z2, c.z3
    if z2:isDead() or z2:getCurrentSquare() == nil or z3:isDead() or z3:getCurrentSquare() == nil then
        kindEnd(c, "KIND TEST NOT RUN: one of the two went away. Press again")
        return
    end
    local k2, k3 = z2:getOutfitName(), z3:getOutfitName()
    if k2 ~= RT.KIND_OUTFIT then
        if (now - c.at2) / 1000 >= RT.KIND_DRESS_S then
            kindEnd(c, "KIND TEST NOT RUN: the game did not dress the second one as " .. RT.KIND_OUTFIT .. " (it is dressed as " .. tostring(k2) .. ")")
            return
        end
        RT.after(0.25, kindStep)
        return
    end
    if k3 == RT.KIND_OUTFIT then
        kindEnd(c, "KIND TEST NOT RUN: the game happened to dress the other one as " .. RT.KIND_OUTFIT .. " too. Press again")
        return
    end
    local w2, f2 = SizeUp.of(rec, st, z2, now)
    local w3, f3 = SizeUp.of(rec, st, z3, now)
    local detail = " (the first one dressed as " .. RT.KIND_OUTFIT .. " ran at " .. num(c.p1) .. " tiles a second, fast level " .. num(c.f1) ..
        "; standing still, the next one dressed as " .. RT.KIND_OUTFIT .. " counts " .. num(w2) .. " ordinary ones (fast level " .. num(f2) ..
        "), the one dressed as " .. tostring(k3) .. " counts " .. num(w3) .. " (" .. num(f3) .. "))"
    if Chase.pace(z2) ~= nil or Chase.pace(z3) ~= nil then
        kindEnd(c, "KIND TEST NOT RUN: one of the two was already moving, so this was not a first sight" .. detail .. ". Press again")
    elseif w2 > w3 + 0.05 then
        kindEnd(c, "KIND TEST PASS: " .. c.name .. " knows that kind again by its clothes, before it has moved" .. detail)
    else
        kindEnd(c, "KIND TEST FAIL: " .. c.name .. " takes the second one for no more than any other" .. detail)
    end
end

function RT.kindTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Kind test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Kind test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or Goals.busy(st) then
        RT.say(player, "Kind test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Kind test NOT RUN: turn Invisible on first (debug menu), or the zombies go for you")
        return
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local ux, uy = straightWay(body, RT.KIND_RUN)
    if ux == nil then
        RT.say(player, "Kind test NOT RUN: no " .. RT.KIND_RUN .. " free tiles in a straight line from " .. name .. ". Try on open ground")
        return
    end
    local zx, zy = bx + ux * RT.KIND_RUN, by + uy * RT.KIND_RUN
    local z = HN.tryOnce("rt.kindRunner", function() return createZombie(zx, zy, bz, nil, 0, IsoDirections.S) end)
    if z == nil then
        RT.say(player, "Kind test NOT RUN: the zombie could not be made")
        return
    end
    local now = HN.now()
    local keep = sizeHold(rec, true)
    HN.tryOnce("rt.kindMake", function()
        z:dressInNamedOutfit(RT.KIND_OUTFIT)
        z:doSprinter()
        z:faceLocationF(bx, by)
        Chase.seat(z, rec, now, bx, by, bz)
    end)
    HN.tryOnce("flee.scan", Flee.scan)
    st.zLookAt = now + 300
    more.kind = { id = id, name = name, player = player, made = { z }, all = { z }, z1 = z, start = now, keep = keep, phase = 1, ux = ux, uy = uy }
    RT.say(player, "Kind test: a runner dressed as " .. RT.KIND_OUTFIT .. " " .. RT.KIND_RUN .. " tiles from " .. name ..
        ", then two that stand still; the answer comes in under " .. RT.KIND_S .. " s")
    HN.log("KIND TEST: made a runner dressed as " .. RT.KIND_OUTFIT .. " " .. RT.KIND_RUN .. " tiles from " .. name ..
        " and set it after them; for the test they know nothing of zombies")
    RT.after(0.25, kindStep)
end

-- Hit-me test (v0.2.48, combat-plan.md piece 7, stage H1; one press). The proof people
-- against people rests on: does a survivor's blow land on YOU through the game's own
-- hit? Stand right in front of the survivor nearest you, within their weapon's reach
-- (they are handed a bat if they have none), with god mode off. They swing at you once.
--  * PASS: the game wounded you (the part and the wound are named) and you flinched or
--    went down.
--  * NOT PROVEN: the blow landed and you reacted, but it left no wound this time (your
--    clothes can stop it, and not every blow wounds). Press again.
--  * FAIL: the game's own hit threw and the wound roll alone had to be used, or nothing
--    worked, or you did not react. The answer says which, with the game's error.
--  * NOT RUN: no survivor, busy, too far, god mode on.
-- You are really wounded: heal yourself from the debug menu afterwards.
-- Call rate: on command only; one look every 1/4 s for at most RT.HITME_S s.
RT.HITME_S = 6

local function hitmeParts(p)
    local out = {}
    local parts = p:getBodyDamage():getBodyParts()
    for i = 0, parts:size() - 1 do
        local bp = parts:get(i)
        out[i + 1] = { sc = bp:scratched() == true, cu = bp:isCut() == true, de = bp:isDeepWounded() == true, h = bp:getHealth() }
    end
    return out
end

local function hitmeEnd(c, text)
    more.hitme = nil
    RT.say(c.player, text)
end

local function hitmeStep()
    local c = more.hitme
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        hitmeEnd(c, "HIT-ME TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local last = Fight.lastStrike
    if last == nil or last == c.seen or last.id ~= c.id then
        if (HN.now() - c.start) / 1000 >= RT.HITME_S then
            hitmeEnd(c, "HIT-ME TEST FAIL: " .. c.name .. "'s swing never landed or missed in " .. RT.HITME_S .. " s")
        else
            RT.after(0.25, hitmeStep)
        end
        return
    end
    if not last.hit and last.why ~= nil then
        hitmeEnd(c, "HIT-ME TEST NOT RUN: " .. c.name .. "'s swing met nothing: " .. last.why .. ". Stand still, right in front of them")
        return
    end
    -- (v0.2.50) one more look later: the game starts your flinch on its next frame, and
    -- "the flinch was set" is not "the flinch played". What you are doing is asked then.
    if c.landed == nil then
        c.landed = true
        RT.after(0.25, hitmeStep)
        return
    end
    local doing = nil
    pcall(function() doing = c.player:getCurrentActionContextStateName() end)
    doing = tostring(doing)
    local low = string.lower(doing)
    local flinching = string.find(low, "hitreaction", 1, true) ~= nil
    local floored = string.find(low, "falldown", 1, true) ~= nil or string.find(low, "knockeddown", 1, true) ~= nil
        or string.find(low, "onground", 1, true) ~= nil or string.find(low, "getup", 1, true) ~= nil
    -- what the game did to you: each part against how it was before
    local found = nil
    local ok = pcall(function()
        local now = hitmeParts(c.player)
        for i = 1, #now do
            local a, b = c.parts[i], now[i]
            if a ~= nil then
                local what = nil
                if b.de and not a.de then what = "a deep wound"
                elseif b.cu and not a.cu then what = "a laceration"
                elseif b.sc and not a.sc then what = "a scratch"
                elseif b.h < a.h - 0.01 then what = "hurt" end
                if what ~= nil then
                    local part = Health.PARTS[i] ~= nil and Health.PARTS[i].name or ("part " .. i)
                    found = (found ~= nil and (found .. ", ") or "") .. what .. " on the " .. part ..
                        " (its health " .. HN.round(a.h) .. " to " .. HN.round(b.h) .. ")"
                end
            end
        end
    end)
    local react = "you did not react"
    local shown = flinching or floored
    if last.down then react = "you were knocked down" elseif last.reaction ~= "" and last.reaction ~= "nil" then react = "you flinched (" .. last.reaction .. ")" end
    if not shown then react = "the game was told you " .. (last.down and "went down" or "flinched") .. ", but it never showed: you were doing \"" .. doing .. "\"" end
    local detail = " (" .. c.name .. " swung " .. tostring(last.weapon) .. (last.skin ~= nil and (", a " .. last.skin .. " blunt weapon") or "") ..
        (last.bruise and ", so the skin held" or "") .. (last.behind and " from behind" or "") .. (last.crit and ", a critical hit" or "") ..
        "; through " .. tostring(last.how) .. (last.err ~= nil and ("; the game's own hit said: " .. last.err) or "") ..
        (last.err2 ~= nil and ("; the wound roll said: " .. last.err2) or "") .. "; " .. react ..
        (ok and "" or "; your wounds could not be read") .. ")"
    if last.how ~= "the game's own hit" then
        hitmeEnd(c, "HIT-ME TEST FAIL: the game's own hit did not work from a survivor's body" .. (found ~= nil and (": " .. found) or "") .. detail)
    elseif not shown or (not last.down and (last.reaction == "" or last.reaction == "nil")) then
        hitmeEnd(c, "HIT-ME TEST FAIL: the blow went through but you did not react" .. (found ~= nil and (": " .. found) or "") .. detail)
    elseif found ~= nil then
        hitmeEnd(c, "HIT-ME TEST PASS: " .. found .. detail .. ". You are really wounded: heal from the debug menu")
    else
        hitmeEnd(c, "HIT-ME TEST NOT PROVEN: the blow landed and left no wound this time (clothes can stop it)" .. detail .. ". Press again")
    end
end

function RT.hitMeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Hit-me test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Hit-me test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or st.fleeing or st.down ~= nil or st.swinging or Goals.busy(st) then
        RT.say(player, "Hit-me test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if player:isGodMod() then
        RT.say(player, "Hit-me test NOT RUN: god mode is on, so the game heals you at once. Turn it off for this test")
        return
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.hitmeBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) == nil then
            RT.say(player, "Hit-me test NOT RUN: " .. name .. " could not be handed a bat")
            return
        end
        HN.log("HIT-ME TEST: " .. name .. " had no weapon and was handed a baseball bat")
    end
    local reach = Fight.reach(rec, Fight.weapon(id, body))
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()))
    if d > reach or math.floor(body:getZ()) ~= math.floor(player:getZ()) then
        RT.say(player, "Hit-me test NOT RUN: you are " .. HN.round(d * 10) / 10 .. " tiles from " .. name .. ". Stand within " ..
            HN.round(reach * 10) / 10 .. " tiles, right in front of them")
        return
    end
    local parts = nil
    local ok, err = pcall(function() parts = hitmeParts(player) end)
    if not ok or parts == nil then
        RT.say(player, "Hit-me test NOT RUN: your wounds could not be read (" .. tostring(err) .. ")")
        return
    end
    local seen = Fight.lastStrike
    local started, why = Fight.strike(body, rec, st, player)
    if started ~= true then
        RT.say(player, "Hit-me test NOT RUN: " .. name .. " could not swing at you (" .. tostring(why) .. ")")
        return
    end
    more.hitme = { id = id, name = name, player = player, parts = parts, seen = seen, start = HN.now() }
    RT.say(player, "Hit-me test: " .. name .. " swings at you. Stand still; the answer comes in a moment")
    HN.log("HIT-ME TEST: " .. name .. " swings at you from " .. HN.round(d * 10) / 10 .. " tiles")
    RT.after(0.25, hitmeStep)
end

-- (v0.2.51, combat-plan.md piece 7, stage H2) The one-press Struck test: the nearest
-- survivor is struck the way your own swing strikes them (the game's hit on their
-- body, with you as the one who swings), and the test looks at what came of it.
--  1. One blow: the record is hurt (or their clothes stopped it) and they flinch.
--  2. RT.STRUCK_DRY more blows that only ask the game's part to be stopped, so the
--     game's 1 in 30 crawler roll would have had its chances.
--  3. One critical blow: they are knocked down, by us.
--  4. Half a second later: the body is not a crawler, is not after you, lost no health
--     of its own, and the game was stopped on every blow.
-- PASS, FAIL (it says which of these went wrong) or NOT RUN. They are really hurt by
-- two blows. Call rate: on command only.
RT.STRUCK_DRY = 30

local function struckEnd(c, text)
    more.struck = nil
    -- (v0.2.59) what they thought of you before the test is put back, and they do not
    -- act on the test's blows
    local rec, st, body = Store.get(c.id), RT.walkState(c.id), RT.bodies[c.id]
    if rec ~= nil then
        rec.gr = c.keep
        Flee.trustPlayer[c.id] = c.keepTrust
    end
    if st ~= nil then
        if st.away ~= nil and body ~= nil then HN.tryOnce("rt.struckStop", Body.setPace, body, 0) end
        st.away, st.foe = nil, nil
    end
    RT.say(c.player, text)
end

local function struckCheck()
    local c = more.struck
    if c == nil then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then
        struckEnd(c, "STRUCK TEST NOT PROVEN: " .. c.name .. " died of it. Try on someone healthy")
        return
    end
    local bad = {}
    local function no(t) bad[#bad + 1] = t end
    if c.err ~= nil then no("the game's hit threw (" .. c.err .. ")") end
    if c.stopped ~= c.blows then no("the game's part was stopped on " .. c.stopped .. " of " .. c.blows .. " blows") end
    if c.left ~= nil then no("the game's zombie reaction was left on them (" .. c.left .. ")") end
    if not c.hurt and not c.clothes then no("the first blow left no mark on them") end
    if not c.flinched then no("they did not flinch at the first blow") end
    if not c.fell then no("the critical blow did not knock them down") end
    local ok, err = pcall(function()
        if body:isCrawling() or body:isBecomeCrawler() then no("the body became a crawler") end
        if c.targeted or body:getTarget() == c.player then no("the body is after you as a zombie") end
        if body:getHealth() < c.health - 0.001 then no("the body itself lost health (" .. HN.round(c.health * 100) / 100 .. " to " .. HN.round(body:getHealth() * 100) / 100 .. ")") end
    end)
    if not ok then no("the body could not be read (" .. tostring(err) .. ")") end
    local what = c.hurt and c.what or "their clothes stopped the first blow"
    if #bad == 0 then
        struckEnd(c, "STRUCK TEST PASS: " .. c.name .. " was struck " .. c.blows .. " times with " .. c.weapon .. ": " .. what ..
            ", they flinched, the critical blow knocked them down, and the body is no crawler and not after you. They are really hurt")
    else
        struckEnd(c, "STRUCK TEST FAIL: " .. table.concat(bad, "; ") .. " (" .. c.name .. ", " .. c.weapon .. ": " .. what .. ")")
    end
end

function RT.struckTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Struck test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Struck test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep then
        RT.say(player, "Struck test NOT RUN: " .. name .. " is down or asleep. Wait until they stand")
        return
    end
    -- what you hold, if it is a weapon to hit with; else a baseball bat
    local item = nil
    pcall(function()
        local h = player:getPrimaryHandItem()
        if h ~= nil and instanceof(h, "HandWeapon") and not h:isRanged() and h:getType() ~= "BareHands" then item = h end
    end)
    if item == nil then item = HN.tryOnce("rt.struckBat", instanceItem, RT.WEAPON_ITEM) end
    if item == nil then
        RT.say(player, "Struck test NOT RUN: no weapon could be made for the test")
        return
    end
    local c = { id = id, name = name, player = player, blows = 0, weapon = tostring(item:getDisplayName()), keep = rec.gr, keepTrust = Flee.trustPlayer[id] }
    local ok, err = pcall(function() c.health = body:getHealth() end)
    if not ok then
        RT.say(player, "Struck test NOT RUN: the body could not be read (" .. tostring(err) .. ")")
        return
    end
    local stopped0 = RT.hitsStopped or 0
    local function blow(crit)
        c.blows = c.blows + 1
        RT.noTrace = true
        local ok2, err2 = pcall(function()
            player:setCriticalHit(crit == true)
            -- (v0.2.52) as your real swing does just before its hit: a zombie's reaction
            body:setHitReaction("HeadLeft")
            body:setStaggerBack(true)
            body:Hit(item, player, 1, false, 1)
            local r = body:getHitReaction()
            if c.left == nil and r ~= nil and r ~= "" and RT.walkState(id) ~= nil and RT.walkState(id).down == nil then c.left = tostring(r) end
            if c.left == nil and body:isStaggerBack() then c.left = "a stagger" end
        end)
        pcall(function() player:setCriticalHit(false) end)
        RT.noTrace = nil
        if not ok2 and c.err == nil then c.err = tostring(err2) end
    end
    -- 1. one blow
    st.shoulder = nil
    RT.lastStruck = nil
    blow(false)
    local ls = RT.lastStruck
    c.hurt = ls ~= nil and ls.id == id and ls.w ~= nil
    c.clothes = ls ~= nil and ls.id == id and ls.w == nil
    c.what = c.hurt and (tostring(Health.WOUND_WORDS[ls.w]) .. " on the " .. tostring(ls.part)) or nil
    c.flinched = st.shoulder ~= nil
    -- 2. blows that only ask for the game's part to be stopped
    if Store.get(id) ~= nil then
        RT.struckDry = true
        for _ = 1, RT.STRUCK_DRY do blow(false) end
        RT.struckDry = nil
    end
    -- 3. a critical blow
    if Store.get(id) ~= nil and RT.walkState(id) ~= nil then
        blow(true)
        local st2 = RT.walkState(id)
        c.fell = st2 ~= nil and st2.down ~= nil
    end
    c.stopped = (RT.hitsStopped or 0) - stopped0
    -- asked now as well as later: our own upkeep may take a zombie's target off again
    pcall(function() c.targeted = body:getTarget() == player end)
    more.struck = c
    RT.say(player, "Struck test: " .. name .. " is struck " .. c.blows .. " times; the answer comes in a moment")
    HN.log("STRUCK TEST: " .. name .. " is struck " .. c.blows .. " times with " .. c.weapon)
    RT.after(0.5, struckCheck)
end

-- (v0.2.54, combat-plan.md piece 7, stage H3) The one-press Grudge test. The nearest
-- survivor is struck once the way your own swing strikes them, with two stand-ins
-- looking on: one who sees you and one who does not (people on paper only, gone after).
--  1. No zombie about: the one struck holds it against you, the one who saw it holds a
--     share, the one who could not see holds nothing; and it is weaker a week on.
--  2. A zombie right there (the test says so): struck again, nobody holds it against
--     you, and it is noted as an accident.
-- What they thought of you before the test is put back after. They are really hurt by
-- two blows. PASS, FAIL (which part) or NOT RUN. Call rate: on command only.
function RT.grudgeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Grudge test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Grudge test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep then
        RT.say(player, "Grudge test NOT RUN: " .. name .. " is down or asleep. Wait until they stand")
        return
    end
    local item = nil
    pcall(function()
        local h = player:getPrimaryHandItem()
        if h ~= nil and instanceof(h, "HandWeapon") and not h:isRanged() and h:getType() ~= "BareHands" then item = h end
    end)
    if item == nil then item = HN.tryOnce("rt.grudgeBat", instanceItem, RT.WEAPON_ITEM) end
    if item == nil then
        RT.say(player, "Grudge test NOT RUN: no weapon could be made for the test")
        return
    end
    local who, now = Grudge.key(player), Grudge.now()
    local keep, keepTrust, realNear = rec.gr, Flee.trustPlayer[id], RT.zombieRightThere
    local saw = { rec = { first = "One who", last = "saw it" }, st = { seesPlayer = true } }
    local blind = { rec = { first = "One who", last = "could not see" }, st = { seesPlayer = false } }
    local bad, err = {}, nil
    local function no(t) bad[#bad + 1] = t end
    local function blow()
        RT.noTrace = true
        local ok, e2 = pcall(function()
            player:setCriticalHit(false)
            body:Hit(item, player, 1, false, 1)
        end)
        RT.noTrace = nil
        if not ok and err == nil then err = tostring(e2) end
    end
    local a, b, c, later, acc = 0, 0, 0, 0, false
    local ok, e3 = pcall(function()
        RT.grudgeExtra = { saw, blind }
        -- 1. no zombie about
        rec.gr = nil
        RT.zombieRightThere = function() return false end
        blow()
        a, b, c = Grudge.level(rec, who, now), Grudge.level(saw.rec, who, now), Grudge.level(blind.rec, who, now)
        later = Grudge.level(rec, who, now + 7 * 24 * 60)
        if a <= 0 then no(name .. " holds nothing against you after being struck") end
        if b <= 0 then no("the one who saw it holds nothing against you") end
        if b >= a and a > 0 then no("the one who only saw it holds as much as the one struck") end
        if c > 0 then no("the one who could not see holds it against you") end
        if a > 0 and later >= a then no("it is no weaker a week on") end
        -- 2. a zombie right there
        rec.gr, saw.rec.gr, blind.rec.gr = nil, nil, nil
        RT.zombieRightThere = function() return true end
        if Store.get(id) ~= nil then
            blow()
            if Grudge.holds(rec, who, now) then no(name .. " holds it against you though a zombie was right there") end
            if Grudge.holds(saw.rec, who, now) then no("the one who saw it holds it against you though a zombie was right there") end
            acc = rec.gr ~= nil and rec.gr[who] ~= nil and rec.gr[who].accAt ~= nil
            if not acc then no("the accident was not noted") end
        end
    end)
    RT.grudgeExtra, RT.zombieRightThere = nil, realNear
    if Store.get(id) ~= nil then
        rec.gr = keep
        Flee.trustPlayer[id] = keepTrust
        -- (v0.2.59) and they do not act on the test's blows
        local st2 = RT.walkState(id)
        if st2 ~= nil then
            if st2.away ~= nil then HN.tryOnce("rt.grudgeStop", Body.setPace, body, 0) end
            st2.away, st2.foe = nil, nil
        end
    end
    if not ok then no("the test itself failed (" .. tostring(e3) .. ")") end
    if err ~= nil then no("the game's hit threw (" .. err .. ")") end
    if Store.get(id) == nil then
        RT.say(player, "GRUDGE TEST NOT PROVEN: " .. name .. " died of it. Try on someone healthy")
    elseif #bad == 0 then
        RT.say(player, "GRUDGE TEST PASS: struck, " .. name .. " held it against you (" .. HN.round(a) .. ", " .. Grudge.word(a) .. "; " .. HN.round(later) ..
            " a week on), one who saw it held a share (" .. HN.round(b) .. "), one who could not see held nothing; with a zombie right there it was let go as an accident." ..
            " What they thought of you before is put back. They are really hurt")
    else
        RT.say(player, "GRUDGE TEST FAIL: " .. table.concat(bad, "; "))
    end
end

-- (v0.2.59, combat-plan.md piece 7, stage H4) The one-press Self-defence test. The
-- nearest survivor is struck twice the way your own swing strikes them; the test says
-- what kind of person they are for each blow, so both answers are seen.
--  1. Made weak (timid, empty hands, badly hurt, the weaker): struck, they must choose
--     to get away, with a reason, and be further from you RT.DEFEND_S seconds later.
--  2. Made strong (hot-tempered, steady, well armed, healthy, the stronger): struck,
--     they must turn on you, with a reason, and not run.
-- What they thought of you before the test is put back, and they stop. They are really
-- hurt by two blows. PASS, FAIL (which part) or NOT RUN. Call rate: on command only;
-- one look after RT.DEFEND_S s.
RT.DEFEND_S = 4
RT.DEFEND_WEAK = { temper = 10, nerve = 10, armed = false, theirWd = 0, theirHp = 30, theirBody = 2, scared = false, anger = 0 }
RT.DEFEND_STRONG = { temper = 90, nerve = 90, armed = true, theirWd = 3, theirHp = 100, theirBody = 14, scared = false, anger = 0 }

local function defendEnd(c, text)
    more.defend = nil
    Defend.testInputs = nil
    RT.zombieRightThere = c.realNear
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if rec ~= nil then
        rec.gr = c.keep
        Flee.trustPlayer[c.id] = c.keepTrust
    end
    if st ~= nil then
        st.away, st.foe = nil, nil
        if body ~= nil then
            HN.tryOnce("rt.defendStop", function()
                Body.setPace(body, 0)
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
            end)
        end
    end
    RT.say(c.player, text)
end

local function defendBlow(c, body)
    RT.noTrace = true
    local ok, err = pcall(function()
        c.player:setCriticalHit(false)
        body:Hit(c.item, c.player, 1, false, 1)
    end)
    RT.noTrace = nil
    if not ok and c.err == nil then c.err = tostring(err) end
end

local function defendStep()
    local c = more.defend
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        defendEnd(c, "SELF-DEFENCE TEST NOT PROVEN: " .. c.name .. " died of it or went away. Try on someone healthy")
        return
    end
    local who = Grudge.key(c.player)
    local bad = {}
    local function no(t) bad[#bad + 1] = t end
    -- 1. were they getting away, and are they further off?
    local d1 = math.sqrt(HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY()))
    if c.did1 ~= "away" then no("made weak, they chose to " .. tostring(c.did1) .. " (" .. tostring(c.why1) .. ")") end
    if st.down == nil and d1 < c.d0 + 1 then no("made weak, they did not get further from you (" .. HN.round(c.d0 * 10) / 10 .. " tiles, then " .. HN.round(d1 * 10) / 10 .. ")") end
    -- 2. made strong, struck again
    st.away, st.foe = nil, nil
    rec.gr = nil
    Defend.testInputs = RT.DEFEND_STRONG
    st.shoulder = nil
    defendBlow(c, body)
    local did2, why2 = nil, nil
    if Store.get(c.id) ~= nil and rec.gr ~= nil and rec.gr[who] ~= nil then did2, why2 = rec.gr[who].did, rec.gr[who].why end
    if Store.get(c.id) == nil then
        defendEnd(c, "SELF-DEFENCE TEST NOT PROVEN: " .. c.name .. " died of it. Try on someone healthy")
        return
    end
    if did2 ~= "fight" then no("made strong, they chose to " .. tostring(did2) .. " (" .. tostring(why2) .. ")") end
    if did2 == "fight" and (st.foe == nil or st.away ~= nil) then no("made strong, they chose to fight but are not turned on you") end
    if c.err ~= nil then no("the game's hit threw (" .. c.err .. ")") end
    if #bad == 0 then
        defendEnd(c, "SELF-DEFENCE TEST PASS: made weak, " .. c.name .. " got away from you (" .. tostring(c.why1) .. "; " .. HN.round(c.d0 * 10) / 10 .. " tiles, then " ..
            HN.round(d1 * 10) / 10 .. "); made strong, they turned on you (" .. tostring(why2) .. "). What they thought of you before is put back. They are really hurt")
    else
        defendEnd(c, "SELF-DEFENCE TEST FAIL: " .. table.concat(bad, "; "))
    end
end

function RT.defendTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Self-defence test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Self-defence test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep or st.fleeing then
        RT.say(player, "Self-defence test NOT RUN: " .. name .. " is down, asleep or running from zombies. Wait until they stand")
        return
    end
    local item = nil
    pcall(function()
        local h = player:getPrimaryHandItem()
        if h ~= nil and instanceof(h, "HandWeapon") and not h:isRanged() and h:getType() ~= "BareHands" then item = h end
    end)
    if item == nil then item = HN.tryOnce("rt.defendBat", instanceItem, RT.WEAPON_ITEM) end
    if item == nil then
        RT.say(player, "Self-defence test NOT RUN: no weapon could be made for the test")
        return
    end
    local who = Grudge.key(player)
    local c = { id = id, name = name, player = player, item = item, keep = rec.gr, keepTrust = Flee.trustPlayer[id], realNear = RT.zombieRightThere,
        d0 = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY())) }
    more.defend = c
    rec.gr = nil
    RT.zombieRightThere = function() return false end
    Defend.testInputs = RT.DEFEND_WEAK
    st.shoulder = nil
    defendBlow(c, body)
    if Store.get(id) == nil then
        defendEnd(c, "SELF-DEFENCE TEST NOT PROVEN: " .. name .. " died of it. Try on someone healthy")
        return
    end
    if rec.gr ~= nil and rec.gr[who] ~= nil then c.did1, c.why1 = rec.gr[who].did, rec.gr[who].why end
    RT.say(player, "Self-defence test: " .. name .. " is struck as someone weak; the answer comes in " .. RT.DEFEND_S .. " s")
    HN.log("SELF-DEFENCE TEST: " .. name .. " is struck as someone weak, then as someone strong")
    RT.after(RT.DEFEND_S, defendStep)
end

-- (v0.2.60, combat-plan.md piece 7, stage H5) The one-press Duel test. The nearest
-- survivor (who must see you) is made strong, handed a bat if their hands are empty,
-- and struck once the way your own swing strikes them. They should turn on you, come at
-- you and land a blow. (v0.2.65, piece 14, stage G1) Then they should give ground at
-- least once (a step back from you, weapon up), and when the test makes them badly
-- hurt they should break off and get away. Stand still. You are really hit (god mode
-- on or off, as you like).
--  * PASS: a blow of theirs landed on you, they gave ground, and they broke off when
--    made badly hurt.
--  * FAIL: they did not turn on you, never landed a blow in RT.DUEL_S s (it says what
--    they were doing), never gave ground, or did not break off.
-- What they thought of you before is put back. Call rate: on command only; one look
-- every half second for at most RT.DUEL_S s.
RT.DUEL_S = 25

local function duelEnd(c, text)
    more.duel = nil
    Defend.testInputs, Defend.testBackedOff, Defend.testHurt = nil, nil, nil
    RT.zombieRightThere = c.realNear
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if rec ~= nil then
        rec.gr = c.keep
        Flee.trustPlayer[c.id] = c.keepTrust
    end
    if st ~= nil then
        st.away, st.foe = nil, nil
        if body ~= nil then
            HN.tryOnce("rt.duelStop", function()
                Body.setBack(body, nil)
                Body.setPace(body, 0)
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
            end)
        end
    end
    RT.say(c.player, text)
end

local function duelStep()
    local c = more.duel
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        duelEnd(c, "DUEL TEST NOT PROVEN: " .. c.name .. " died or went away")
        return
    end
    local now = HN.now()
    local secs = (now - c.start) / 1000
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY()))
    local doing = HN.round(d * 10) / 10 .. " tiles from you" .. (st.swinging and ", mid-swing" or "") .. (rec.goalX ~= nil and ", walking" or ", standing") ..
        (st.foe == nil and ", no longer turned on you" or "") .. (st.away ~= nil and ", getting away" or "") .. (st.down ~= nil and ", down" or "")
    if c.landedAt == nil then
        local last = Fight.lastStrike
        if last ~= nil and last ~= c.seen and last.id == c.id and last.person and last.hit then
            c.landedAt = secs
            c.blow = tostring(last.weapon) .. (last.crit and ", a critical hit" or "") .. ", through " .. tostring(last.how)
            c.landAt = now
            HN.log("DUEL TEST: " .. c.name .. " landed a blow on you after " .. HN.round(secs * 10) / 10 .. " s; now watching for a step back")
        elseif st.foe == nil then
            duelEnd(c, "DUEL TEST FAIL: " .. c.name .. " stopped before landing a blow (" .. doing .. ")")
            return
        elseif secs >= RT.DUEL_S then
            duelEnd(c, "DUEL TEST FAIL: " .. c.name .. " never landed a blow on you in " .. RT.DUEL_S .. " s (" .. doing .. ")")
            return
        end
    elseif c.hurtAt == nil then
        -- gave ground yet? (their own count of steps back from you)
        local backs = st.foe ~= nil and st.foe.backs or 0
        if st.foe == nil then
            duelEnd(c, "DUEL TEST FAIL: " .. c.name .. " landed a blow, then stopped before the test was done (" .. doing .. "). Were you knocked down?")
            return
        elseif backs >= 1 then
            c.backs = backs
            Defend.testInputs = RT.DEFEND_WEAK
            Defend.testHurt = true
            c.hurtAt = now
            HN.log("DUEL TEST: " .. c.name .. " gave ground; now made badly hurt")
        elseif now - c.landAt > 8000 then
            duelEnd(c, "DUEL TEST FAIL: " .. c.name .. " landed a blow but never gave ground in 8 s (" .. doing .. ")")
            return
        end
    else
        if st.foe == nil and st.away ~= nil then
            duelEnd(c, "DUEL TEST PASS: " .. c.name .. " turned on you (" .. tostring(c.why) .. "), landed a blow after " .. HN.round(c.landedAt * 10) / 10 .. " s (" .. c.blow ..
                "), gave ground, and broke off to get away when made badly hurt. What they thought of you before is put back. You are really hit")
            return
        elseif now - c.hurtAt > 3000 then
            duelEnd(c, "DUEL TEST FAIL: " .. c.name .. " landed a blow and gave ground but did not break off when made badly hurt (" .. doing .. ")")
            return
        end
    end
    RT.after(0.5, duelStep)
end

function RT.duelTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Duel test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Duel test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep or st.fleeing or st.swinging then
        RT.say(player, "Duel test NOT RUN: " .. name .. " is down, asleep, mid-swing or running from zombies. Wait until they stand")
        return
    end
    if not st.seesPlayer then
        RT.say(player, "Duel test NOT RUN: " .. name .. " does not see you. Stand in front of them, Invisible off")
        return
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.duelBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) == nil then
            RT.say(player, "Duel test NOT RUN: " .. name .. " could not be handed a bat")
            return
        end
        HN.log("DUEL TEST: " .. name .. " had no weapon and was handed a baseball bat")
    end
    local item = nil
    pcall(function()
        local h = player:getPrimaryHandItem()
        if h ~= nil and instanceof(h, "HandWeapon") and not h:isRanged() and h:getType() ~= "BareHands" then item = h end
    end)
    if item == nil then item = HN.tryOnce("rt.duelWeapon", instanceItem, RT.WEAPON_ITEM) end
    if item == nil then
        RT.say(player, "Duel test NOT RUN: no weapon could be made for the test")
        return
    end
    local who = Grudge.key(player)
    local c = { id = id, name = name, player = player, keep = rec.gr, keepTrust = Flee.trustPlayer[id], realNear = RT.zombieRightThere,
        seen = Fight.lastStrike, start = HN.now() }
    more.duel = c
    rec.gr = nil
    RT.zombieRightThere = function() return false end
    Defend.testInputs = RT.DEFEND_STRONG
    st.shoulder = nil
    RT.noTrace = true
    local ok, err = pcall(function()
        player:setCriticalHit(false)
        body:Hit(item, player, 1, false, 1)
    end)
    RT.noTrace = nil
    if Store.get(id) == nil then
        duelEnd(c, "DUEL TEST NOT PROVEN: " .. name .. " died of it. Try on someone healthy")
        return
    end
    if not ok then
        duelEnd(c, "DUEL TEST FAIL: the game's hit threw (" .. tostring(err) .. ")")
        return
    end
    if st.foe == nil then
        local g = rec.gr ~= nil and rec.gr[who] or nil
        duelEnd(c, "DUEL TEST FAIL: made strong and struck, " .. name .. " did not turn on you (" .. tostring(g ~= nil and g.did or "no choice made") .. ": " .. tostring(g ~= nil and g.why or "") .. ")")
        return
    end
    c.why = rec.gr[who].why
    RT.say(player, "Duel test: " .. name .. " is struck and should come at you. Stand still; the answer comes in under " .. RT.DUEL_S .. " s")
    HN.log("DUEL TEST: " .. name .. " is made strong and struck; they turned on you (" .. tostring(c.why) .. ")")
    RT.after(0.5, duelStep)
end

-- (v0.2.61, combat-plan.md piece 7, stage H6, first half) The one-press Shove-over
-- test. The nearest survivor is shoved twice the way your own shove lands on them; the
-- test fixes the odds, so both answers are seen at once.
--  1. No chance of flooring them: they stay on their feet (pushed back or standing
--     their ground), and nothing is held against you.
--  2. A certain floor: they go down, and that is held against you.
-- What they thought of you before is put back; they get up by themselves. PASS, FAIL
-- (which part) or NOT RUN. Call rate: on command only.
function RT.shoveOverTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Shove-over test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Shove-over test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep then
        RT.say(player, "Shove-over test NOT RUN: " .. name .. " is down or asleep. Wait until they stand")
        return
    end
    local hands = HN.tryOnce("rt.shoveHands", instanceItem, "Base.BareHands")
    if hands == nil then
        RT.say(player, "Shove-over test NOT RUN: the game's bare hands could not be made")
        return
    end
    local who = Grudge.key(player)
    local keep, keepTrust, realNear, realChance = rec.gr, Flee.trustPlayer[id], RT.zombieRightThere, Bump.shoveDownChance
    local bad, err = {}, nil
    local function no(t) bad[#bad + 1] = t end
    local function shove()
        RT.noTrace = true
        local ok, e2 = pcall(function()
            player:setDoShove(true)
            body:Hit(hands, player, 1, false, 1)
        end)
        pcall(function() player:setDoShove(false) end)
        RT.noTrace = nil
        if not ok and err == nil then err = tostring(e2) end
    end
    local ok, e3 = pcall(function()
        rec.gr = nil
        RT.zombieRightThere = function() return false end
        -- 1. no chance
        Bump.shoveDownChance = function() return 0 end
        st.shoulder = nil
        shove()
        if st.down ~= nil then no("with no chance of it, they went down") end
        if Grudge.holds(rec, who) then no("a push that left them standing is held against you") end
        -- 2. certain
        Bump.shoveDownChance = function() return 100 end
        st.shoulder = nil
        if st.down == nil then
            shove()
            if st.down == nil then no("with a certain floor, they stayed up") end
            if not Grudge.holds(rec, who) then no("being shoved over is not held against you") end
        end
    end)
    Bump.shoveDownChance, RT.zombieRightThere = realChance, realNear
    if Store.get(id) ~= nil then
        rec.gr = keep
        Flee.trustPlayer[id] = keepTrust
        local st2 = RT.walkState(id)
        if st2 ~= nil then st2.away, st2.foe = nil, nil end
    end
    if not ok then no("the test itself failed (" .. tostring(e3) .. ")") end
    if err ~= nil then no("the game's hit threw (" .. err .. ")") end
    if #bad == 0 then
        local real = HN.round(Bump.shoveDownChance(rec, st, Bump.strengthOf(player), Bump.fitnessOf(player), Bump.moodsOf(player), false))
        RT.say(player, "SHOVE-OVER TEST PASS: with no chance " .. name .. " kept their feet and held nothing against you; with a certain floor they went down and held it against you." ..
            " Your real chance on them from the front: " .. real .. " in 100. What they thought of you before is put back")
    else
        RT.say(player, "SHOVE-OVER TEST FAIL: " .. table.concat(bad, "; "))
    end
end

-- (v0.2.62, combat-plan.md piece 7, stage H7) The one-press Pinned test. The nearest
-- survivor is knocked down (no wound), and once they lie there the test acts as if you
-- stood on them, with the odds fixed, so both answers are seen:
--  1. No chance: they stay down, and nothing happens to you.
--  2. Certain: you are staggered (the game's own stagger starts on you), wherever you
--     are standing.
-- Stand clear of walls. PASS, FAIL (which part) or NOT RUN. Call rate: on command
-- only; one look every quarter second for at most RT.PIN_S s.
RT.PIN_S = 8

local function pinEnd(c, text)
    more.pin = nil
    Bump.pinChance = c.realChance
    RT.say(c.player, text)
end

local function pinStep()
    local c = more.pin
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        pinEnd(c, "PINNED TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local d = st.down
    if d == nil or d.phase ~= "down" then
        if (HN.now() - c.start) / 1000 >= RT.PIN_S or (d == nil and c.wasDown) then
            pinEnd(c, "PINNED TEST NOT RUN: " .. c.name .. " was never lying on the ground long enough (" .. tostring(d ~= nil and d.phase or "up") .. ")")
        else
            if d ~= nil then c.wasDown = true end
            RT.after(0.25, pinStep)
        end
        return
    end
    local p = c.player
    local bad = {}
    local function no(t) bad[#bad + 1] = t end
    if p:isBumped() or p:isOnFloor() then
        pinEnd(c, "PINNED TEST NOT RUN: you are staggering or down yourself. Stand still and press again")
        return
    end
    -- 1. no chance
    Bump.pinChance = function() return 0 end
    d.pinAt, d.pinSaid = nil, nil
    local threw = Bump.stoodOn(p, body, rec, st, HN.now())
    if threw or p:isBumped() then no("with no chance of it, they threw you off") end
    if st.down == nil then no("with no chance of it, they got up") end
    -- 2. certain
    Bump.pinChance = function() return 1 end
    if st.down ~= nil then
        st.down.pinAt = nil
        threw = Bump.stoodOn(p, body, rec, st, HN.now())
        local kind = nil
        pcall(function() kind = p:getBumpType() end)
        if not threw then no("with a certain throw, they did not throw you off") end
        if threw and kind ~= "stagger" then no("they threw you off but the game's stagger did not start on you (bump type " .. tostring(kind) .. ")") end
    end
    Bump.pinChance = c.realChance
    if #bad == 0 then
        local hp = 100
        pcall(function() hp = p:getBodyDamage():getOverallBodyHealth() end)
        local real = HN.round(Bump.pinChance(rec, st, Bump.strengthOf(p), Bump.fitnessOf(p), hp) * 100)
        pinEnd(c, "PINNED TEST PASS: with no chance " .. c.name .. " stayed pinned; with a certain throw you were staggered off and they get up. Their real chance against you: " ..
            real .. " in 100 a try, one try every " .. Bump.PIN_TRY_MS / 1000 .. " s")
    else
        pinEnd(c, "PINNED TEST FAIL: " .. table.concat(bad, "; "))
    end
end

function RT.pinTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Pinned test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Pinned test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.asleep or st.swinging then
        RT.say(player, "Pinned test NOT RUN: " .. name .. " is asleep or mid-swing")
        return
    end
    if st.down == nil then
        HN.tryOnce("rt.pinFall", Bump.fall, body, rec, st, "knockback", "is put on the ground for the Pinned test", nil)
        if st.down == nil then
            RT.say(player, "Pinned test NOT RUN: " .. name .. " could not be put on the ground")
            return
        end
    end
    more.pin = { id = id, name = name, player = player, start = HN.now(), realChance = Bump.pinChance }
    RT.say(player, "Pinned test: " .. name .. " is put on the ground; the answer comes when they lie there")
    HN.log("PINNED TEST: " .. name .. " is put on the ground")
    RT.after(0.25, pinStep)
end

-- (v0.2.63, combat-plan.md piece 7, stage H6, second half) The one-press Shove-me
-- test. Stand right in front of the nearest survivor, within arm's reach. They shove
-- you twice, with the odds fixed so both answers are seen:
--  1. No chance of flooring you: you stagger back (the game's stagger starts on you).
--  2. A certain floor: you are knocked down.
-- No wound either time. PASS, FAIL (which part) or NOT RUN. Call rate: on command
-- only; one look every quarter second for at most RT.SHOVEME_S s.
RT.SHOVEME_S = 25

local function shovemeEnd(c, text)
    more.shoveme = nil
    Fight.shovePersonChance = c.realChance
    RT.say(c.player, text)
end

local function shovemeStep()
    local c = more.shoveme
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        shovemeEnd(c, "SHOVE-ME TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local p = c.player
    local secs = (HN.now() - c.start) / 1000
    local last = Fight.lastStrike
    local landed = last ~= nil and last ~= c.seen and last.id == c.id and last.shove
    if c.phase == 1 then
        if landed then
            c.seen = last
            if not last.hit then
                shovemeEnd(c, "SHOVE-ME TEST NOT RUN: the first shove met nothing (" .. tostring(last.why or last.how) .. "). Stand still, right in front of them")
                return
            end
            local kind = nil
            pcall(function() kind = p:getBumpType() end)
            c.first = tostring(last.how)
            if last.how ~= "a stagger" or kind ~= "stagger" then
                shovemeEnd(c, "SHOVE-ME TEST FAIL: with no chance of a fall, the shove gave " .. tostring(last.how) .. " (the game's bump on you: " .. tostring(kind) .. ")")
                return
            end
            c.phase = 2
        end
    elseif c.phase == 2 then
        -- when you and they are both ready again: the certain one
        local reeling = true
        pcall(function() reeling = p:isBumped() or p:isOnFloor() end)
        if not reeling and not st.swinging and (st.fightRestAt == nil or HN.now() >= st.fightRestAt) then
            -- (v0.2.64, Joe's first run: the stagger carried him out of reach, and the
            -- second shove could not start) they step up to you first
            local d2 = HN.dist2(body:getX(), body:getY(), p:getX(), p:getY())
            if d2 > Fight.REACH * Fight.REACH then
                if c.walkAt == nil or HN.now() - c.walkAt >= 1000 then
                    c.walkAt = HN.now()
                    Walk.go(body, rec, st, math.floor(p:getX()), math.floor(p:getY()), math.floor(body:getZ()), nil, nil, "Shove-me test")
                end
            else
                if rec.goalX ~= nil then
                    HN.tryOnce("rt.shovemeHalt", function()
                        rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                        body:getPathFindBehavior2():cancel()
                        body:setVariable("bPathfind", false)
                        body:setMoving(false)
                    end)
                end
                Fight.shovePersonChance = function() return 100 end
                local ok, why = Fight.shoveAt(body, rec, st, p)
                if ok == true then
                    c.phase = 3
                elseif why ~= "they are not free to" then
                    shovemeEnd(c, "SHOVE-ME TEST NOT RUN: the second shove could not start (" .. tostring(why) .. ")")
                    return
                end
            end
        end
    elseif c.phase == 3 then
        if landed then
            c.seen = last
            c.second = tostring(last.how)
            c.phase = 4
            c.landAt = HN.now()
        end
    elseif c.phase == 4 and HN.now() - c.landAt >= 250 then
        local down = false
        pcall(function() down = p:isKnockedDown() or p:isOnFloor() end)
        if c.second == "a knock-down" and down then
            shovemeEnd(c, "SHOVE-ME TEST PASS: with no chance of a fall " .. c.name .. " shoved you back (a stagger); with a certain one you were knocked down. No wound either time")
        else
            shovemeEnd(c, "SHOVE-ME TEST FAIL: with a certain fall, the shove gave " .. tostring(c.second) .. (down and "" or ", and you are not down"))
        end
        return
    end
    if secs >= RT.SHOVEME_S then
        shovemeEnd(c, "SHOVE-ME TEST FAIL: not finished in " .. RT.SHOVEME_S .. " s (stopped at part " .. c.phase .. " of 4)")
        return
    end
    RT.after(0.25, shovemeStep)
end

function RT.shoveMeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Shove-me test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Shove-me test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.asleep or st.fleeing or st.down ~= nil or st.swinging then
        RT.say(player, "Shove-me test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()))
    if d > Fight.REACH or math.floor(body:getZ()) ~= math.floor(player:getZ()) then
        RT.say(player, "Shove-me test NOT RUN: you are " .. HN.round(d * 10) / 10 .. " tiles from " .. name .. ". Stand within " .. Fight.REACH .. " tiles, right in front of them")
        return
    end
    local c = { id = id, name = name, player = player, start = HN.now(), seen = Fight.lastStrike, phase = 1, realChance = Fight.shovePersonChance }
    Fight.shovePersonChance = function() return 0 end
    local ok, why = Fight.shoveAt(body, rec, st, player)
    if ok ~= true then
        Fight.shovePersonChance = c.realChance
        RT.say(player, "Shove-me test NOT RUN: " .. name .. " could not shove you (" .. tostring(why) .. ")")
        return
    end
    more.shoveme = c
    RT.say(player, "Shove-me test: " .. name .. " shoves you twice. Stand still; the answer comes in a moment")
    HN.log("SHOVE-ME TEST: " .. name .. " shoves you from " .. HN.round(d * 10) / 10 .. " tiles")
    RT.after(0.25, shovemeStep)
end

-- (v0.2.63, combat-plan.md piece 7, stage H8) The one-press Hostile test. The nearest
-- survivor (who must see you, within Defend.HOSTILE_R tiles) is handed a bat if their
-- hands are empty and treated as hostile by nature for the test.
--  1. Made weak against you: nothing must start (never against someone clearly stronger).
--  2. Made strong: they must warn you first, and not come at you yet.
--  3. You are still there when the warning runs out: they come at you.
-- Then it is all called off before a blow lands, and put back as it was. Stand still.
-- PASS, FAIL (which part) or NOT RUN. Call rate: on command only; one look every half
-- second for under RT.HOSTILE_S s.
RT.HOSTILE_S = 14

local function hostileEnd(c, text)
    more.hostile = nil
    Defend.testHostile, Defend.testInputs = nil, nil
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if rec ~= nil then rec.hosAt = c.keepAt end
    if st ~= nil then
        st.warn, st.foe, st.away = nil, nil, nil
        if body ~= nil then
            HN.tryOnce("rt.hostileStop", function()
                Body.setPace(body, 0)
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
            end)
        end
    end
    RT.say(c.player, text)
end

local function hostileStep()
    local c = more.hostile
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        hostileEnd(c, "HOSTILE TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local now = HN.now()
    if c.phase == 1 then
        if st.warn ~= nil or st.foe ~= nil then
            hostileEnd(c, "HOSTILE TEST FAIL: made weak against you, " .. c.name .. " started it anyway")
            return
        end
        if now - c.at >= 2500 then
            Defend.testInputs = RT.DEFEND_STRONG
            c.phase, c.at = 2, now
        end
    elseif c.phase == 2 then
        if st.foe ~= nil then
            hostileEnd(c, "HOSTILE TEST FAIL: made strong, " .. c.name .. " came at you with no warning")
            return
        end
        if st.warn ~= nil then
            c.phase, c.at = 3, now
        elseif now - c.at >= 3500 then
            hostileEnd(c, "HOSTILE TEST FAIL: made strong, armed and seeing you, " .. c.name .. " gave no warning in 3.5 s" ..
                (st.seesPlayer and "" or " (they no longer see you)"))
            return
        end
    elseif c.phase == 3 then
        if st.foe ~= nil and st.foe.hostile then
            hostileEnd(c, "HOSTILE TEST PASS: made weak against you, " .. c.name .. " left you alone; made strong, they warned you off first, and came at you " ..
                HN.round((now - c.at) / 100) / 10 .. " s later when you had not left. Called off before a blow, and put back as it was")
            return
        end
        if st.warn == nil then
            hostileEnd(c, "HOSTILE TEST FAIL: the warning ended without them coming at you (did you move away?)")
            return
        end
        if now - c.at >= Defend.WARN_MS + 3500 then
            hostileEnd(c, "HOSTILE TEST FAIL: " .. c.name .. " warned you but never came at you")
            return
        end
    end
    if (now - c.start) / 1000 >= RT.HOSTILE_S then
        hostileEnd(c, "HOSTILE TEST FAIL: not finished in " .. RT.HOSTILE_S .. " s (stopped at part " .. c.phase .. " of 3)")
        return
    end
    RT.after(0.5, hostileStep)
end

function RT.hostileTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Hostile test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Hostile test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.asleep or st.fleeing or st.down ~= nil or st.swinging or st.foe ~= nil or st.away ~= nil then
        RT.say(player, "Hostile test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()))
    if not st.seesPlayer or d > Defend.HOSTILE_R then
        RT.say(player, "Hostile test NOT RUN: " .. name .. " must see you, within " .. Defend.HOSTILE_R .. " tiles (you are " .. HN.round(d * 10) / 10 ..
            " away" .. (st.seesPlayer and "" or ", and they do not see you") .. "). Invisible off")
        return
    end
    if Flee.countNear(body:getX(), body:getY(), math.floor(body:getZ()), Defend.ZOMBIE_R) > 0 then
        RT.say(player, "Hostile test NOT RUN: a zombie is within " .. Defend.ZOMBIE_R .. " tiles of " .. name .. ". Nobody starts on a person with zombies about")
        return
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.hostileBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) == nil then
            RT.say(player, "Hostile test NOT RUN: " .. name .. " could not be handed a bat")
            return
        end
        HN.log("HOSTILE TEST: " .. name .. " had no weapon and was handed a baseball bat")
    end
    more.hostile = { id = id, name = name, player = player, start = HN.now(), at = HN.now(), phase = 1, keepAt = rec.hosAt }
    rec.hosAt = nil
    Flee.trustPlayer[id] = nil
    Defend.testHostile = true
    Defend.testInputs = { temper = 50, nerve = 50, armed = true, theirWd = 0, yourWd = 3, theirHp = 30, yourHp = 100, theirBody = 2, yourBody = 14, anger = 0, scared = false }
    RT.say(player, "Hostile test: " .. name .. " is treated as hostile. Stand still; the answer comes in under " .. RT.HOSTILE_S .. " s")
    HN.log("HOSTILE TEST: " .. name .. " is treated as hostile by nature: first weak against you, then strong")
    RT.after(0.5, hostileStep)
end

-- (v0.2.66, combat-plan.md piece 14, stage G2) The one-press Get-away test. The
-- nearest survivor (who must see you) is made weak and struck once the way your own
-- swing strikes them, so they get away. The test then watches how the getting away
-- ends. Stand still. Best run beside a building or a corner.
--  * PASS: they ended out of your sight or behind a shut door, and their other needs
--    waited meanwhile.
--  * NOT PROVEN: they got clear by distance alone (open ground, no cover near).
--  * FAIL: still getting away after RT.GETAWAY_S s (it says what they were doing), or
--    they never started.
-- What they thought of you before is put back. They are really hurt by one blow.
-- Call rate: on command only; one look every half second for at most RT.GETAWAY_S s.
RT.GETAWAY_S = 30

local function getawayEnd(c, text)
    more.getaway = nil
    Defend.testInputs = nil
    RT.zombieRightThere = c.realNear
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if rec ~= nil then
        rec.gr = c.keep
        Flee.trustPlayer[c.id] = c.keepTrust
    end
    if st ~= nil then
        st.away, st.foe = nil, nil
        if body ~= nil then HN.tryOnce("rt.getawayStop", Body.setPace, body, 0) end
    end
    RT.say(c.player, text)
end

local function getawayStep()
    local c = more.getaway
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        getawayEnd(c, "GET-AWAY TEST NOT PROVEN: " .. c.name .. " died or went out of range")
        return
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY()))
    if st.away ~= nil then
        c.legs = c.legs + ((st.away.legAt ~= c.legAt) and 1 or 0)
        c.legAt = st.away.legAt
        if st.away.hid then c.hidLegs = c.hidLegs + 1 end
        if not Goals.busy(st) then c.needsRan = true end
        if (HN.now() - c.start) / 1000 >= RT.GETAWAY_S then
            getawayEnd(c, "GET-AWAY TEST FAIL: " .. c.name .. " was still getting away after " .. RT.GETAWAY_S .. " s (" .. HN.round(d * 10) / 10 ..
                " tiles from you" .. (st.seesPlayer and ", still seeing you" or ", not seeing you") .. (rec.goalX ~= nil and ", walking" or ", standing") .. ")")
            return
        end
        RT.after(0.5, getawayStep)
        return
    end
    local how = tostring(st.awayHow)
    local tail = " (" .. HN.round(d * 10) / 10 .. " tiles from you, " .. c.legs .. " leg(s)). What they thought of you before is put back. They are really hurt"
    if c.needsRan then
        getawayEnd(c, "GET-AWAY TEST FAIL: while getting away their other needs were not held" .. tail)
    elseif how == "behind a shut door" or how == "out of your sight" then
        getawayEnd(c, "GET-AWAY TEST PASS: " .. c.name .. " got " .. how .. tail)
    else
        getawayEnd(c, "GET-AWAY TEST NOT PROVEN: " .. c.name .. " got clear by distance alone; no cover was used. Try it beside a building or a corner" .. tail)
    end
end

function RT.getAwayTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Get-away test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Get-away test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep or st.fleeing or st.swinging then
        RT.say(player, "Get-away test NOT RUN: " .. name .. " is down, asleep, mid-swing or running from zombies. Wait until they stand")
        return
    end
    if not st.seesPlayer then
        RT.say(player, "Get-away test NOT RUN: " .. name .. " does not see you. Stand in front of them, Invisible off")
        return
    end
    local item = nil
    pcall(function()
        local h = player:getPrimaryHandItem()
        if h ~= nil and instanceof(h, "HandWeapon") and not h:isRanged() and h:getType() ~= "BareHands" then item = h end
    end)
    if item == nil then item = HN.tryOnce("rt.getawayBat", instanceItem, RT.WEAPON_ITEM) end
    if item == nil then
        RT.say(player, "Get-away test NOT RUN: no weapon could be made for the test")
        return
    end
    local c = { id = id, name = name, player = player, keep = rec.gr, keepTrust = Flee.trustPlayer[id], realNear = RT.zombieRightThere,
        start = HN.now(), legs = 0, hidLegs = 0 }
    more.getaway = c
    rec.gr = nil
    st.awayHow = nil
    RT.zombieRightThere = function() return false end
    Defend.testInputs = RT.DEFEND_WEAK
    st.shoulder = nil
    RT.noTrace = true
    local ok, err = pcall(function()
        player:setCriticalHit(false)
        body:Hit(item, player, 1, false, 1)
    end)
    RT.noTrace = nil
    if Store.get(id) == nil then
        getawayEnd(c, "GET-AWAY TEST NOT PROVEN: " .. name .. " died of it. Try on someone healthy")
        return
    end
    if not ok then
        getawayEnd(c, "GET-AWAY TEST FAIL: the game's hit threw (" .. tostring(err) .. ")")
        return
    end
    if st.away == nil then
        getawayEnd(c, "GET-AWAY TEST FAIL: made weak and struck, " .. name .. " did not start to get away")
        return
    end
    RT.say(player, "Get-away test: " .. name .. " is struck and should get away. Stand still; the answer comes in under " .. RT.GETAWAY_S .. " s")
    HN.log("GET-AWAY TEST: " .. name .. " is made weak and struck")
    RT.after(0.5, getawayStep)
end

-- (v0.2.67, combat-plan.md piece 14, stage G3) The one-press Witness test. The nearest
-- survivor (who must see you) is treated as having just seen you strike someone, three
-- times over, with their nature fixed by the test each time. Nobody is hurt.
--  1. Timid: they must leave at once.
--  2. Steady but unarmed and no kinder than most: they must only keep clear.
--  3. Steady, kind and armed (handed a bat if need be): they must step in with a
--     warning; and when "you strike again", come at you.
-- Then it is all called off and put back. PASS, FAIL (which part) or NOT RUN.
-- Call rate: on command only.
function RT.witnessTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Witness test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Witness test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep or st.fleeing or st.swinging or st.away ~= nil or st.foe ~= nil or st.warn ~= nil then
        RT.say(player, "Witness test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not st.seesPlayer then
        RT.say(player, "Witness test NOT RUN: " .. name .. " does not see you. Stand in front of them, Invisible off")
        return
    end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.witnessBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
    end
    local who, now = Grudge.key(player), HN.now()
    local keep, keepTrust = rec.gr, Flee.trustPlayer[id]
    local bad = {}
    local function no(t) bad[#bad + 1] = t end
    local function calm()
        st.away, st.foe, st.warn = nil, nil, nil
        rec.gr = { [who] = { h = 8, at = Grudge.now(), n = 1, k = "saw", what = "a test" } }
        HN.tryOnce("rt.witnessStop", function()
            Body.setPace(body, 0)
            rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
            body:getPathFindBehavior2():cancel()
            body:setVariable("bPathfind", false)
        end)
    end
    more.witness = true -- (their lines sit exactly on the numbers while a test runs)
    local r1, r2, r3, r4 = nil, nil, nil, nil
    local ok, err = pcall(function()
        calm()
        Defend.testInputs = { temper = 50, nerve = 10, kindness = 50, armed = false, theirWd = 0, yourWd = 1, theirHp = 100, yourHp = 100, theirBody = 7.5, yourBody = 7.5, anger = 0, scared = false }
        r1 = Defend.witness(body, rec, st, player, now, 30, false)
        if r1 ~= "left" or st.away == nil then no("timid, they should have left at once (" .. tostring(r1) .. ")") end
        calm()
        Defend.testInputs = { temper = 50, nerve = 70, kindness = 50, armed = false, theirWd = 0, yourWd = 1, theirHp = 100, yourHp = 100, theirBody = 7.5, yourBody = 7.5, anger = 0, scared = false }
        r2 = Defend.witness(body, rec, st, player, now, 8, false)
        if r2 ~= "clear" or st.away ~= nil or st.warn ~= nil or rec.gr[who].shy ~= true then no("steady, unarmed and no kinder than most, they should only have kept clear (" .. tostring(r2) .. ")") end
        calm()
        Defend.testInputs = { temper = 50, nerve = 90, kindness = 90, armed = true, theirWd = 3, yourWd = 1, theirHp = 100, yourHp = 100, theirBody = 10, yourBody = 7.5, anger = 0, scared = false }
        r3 = Defend.witness(body, rec, st, player, now, 8, false)
        if r3 ~= "stepped in" or st.warn == nil or not st.warn.guard or st.foe ~= nil then no("steady, kind and armed, they should have stepped in with a warning (" .. tostring(r3) .. ")") end
        if r3 == "stepped in" then
            r4 = Defend.witness(body, rec, st, player, now, 8, false)
            if r4 ~= "came at you" or st.foe == nil or st.warn ~= nil then no("you struck again after they stepped in, and they did not come at you (" .. tostring(r4) .. ")") end
        end
    end)
    more.witness = nil
    Defend.testInputs = nil
    calm()
    if Store.get(id) ~= nil then
        rec.gr = keep
        Flee.trustPlayer[id] = keepTrust
    end
    if not ok then no("the test itself failed (" .. tostring(err) .. ")") end
    if #bad == 0 then
        RT.say(player, "WITNESS TEST PASS: seeing you strike someone, " .. name .. " as a timid one left at once; as a steady unarmed one only kept clear; as a steady, kind, armed one" ..
            " stepped in with a warning, and came at you when you struck again. Called off and put back; nobody was hurt")
    else
        RT.say(player, "WITNESS TEST FAIL: " .. table.concat(bad, "; "))
    end
end

-- (v0.2.68, combat-plan.md piece 14, stage G4) The one-press Amends test. For the
-- nearest survivor (who must see you) the test sets what they hold against you, then
-- counts the deed "you killed a zombie that was after them" by hand. Nobody is hurt
-- and no zombie is needed.
--  1. A middling grudge (20): one deed takes 10 off; two more leave nothing, never
--     less than nothing.
--  2. A really bad one (80): deeds never take it below the share that never goes.
--  3. They do not see you: the deed is not counted (asked through the same door the
--     game's zombie deaths come through).
-- What they thought of you before is put back. PASS, FAIL (which part) or NOT RUN.
-- Call rate: on command only.
function RT.amendsTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Amends test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Amends test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if not st.seesPlayer then
        RT.say(player, "Amends test NOT RUN: " .. name .. " does not see you. Stand in front of them, Invisible off")
        return
    end
    local who, now = Grudge.key(player), Grudge.now()
    local keep = rec.gr
    local bad = {}
    local function no(t) bad[#bad + 1] = t end
    local a1, a2, a3, b1 = nil, nil, nil, nil
    local ok, err = pcall(function()
        rec.gr = { [who] = { h = 20, at = now, n = 1, k = "struck", what = "a test" } }
        RT.deedSaved(id, rec, st, player)
        a1 = Grudge.level(rec, who, now)
        RT.deedSaved(id, rec, st, player)
        a2 = Grudge.level(rec, who, now)
        local again = RT.deedSaved(id, rec, st, player)
        a3 = Grudge.level(rec, who, now)
        if math.abs(a1 - 10) > 0.01 then no("one deed should leave 10 of 20, and left " .. HN.round(a1)) end
        if a2 ~= 0 then no("two deeds should leave nothing of 20, and left " .. HN.round(a2)) end
        if a3 ~= 0 or again then no("a third deed changed something when nothing was held") end
        rec.gr = { [who] = { h = 80, at = now, n = 1, k = "struck", what = "a test" } }
        for _ = 1, 10 do RT.deedSaved(id, rec, st, player) end
        b1 = Grudge.level(rec, who, now)
        if math.abs(b1 - 20) > 0.01 then no("ten deeds should leave the 20 of 80 that never goes, and left " .. HN.round(b1)) end
        -- unseen: through the door the game's zombie deaths come through
        rec.gr = { [who] = { h = 20, at = now, n = 1, k = "struck", what = "a test" } }
        local realAfter = Fight.onto
        Fight.onto = function() return true end
        local was = st.seesPlayer
        st.seesPlayer = false
        local stand = { getAttackedBy = function() return player end }
        pcall(RT.onZombieDead, stand)
        local unseen = Grudge.level(rec, who, now)
        st.seesPlayer = was
        pcall(RT.onZombieDead, stand)
        local seen = Grudge.level(rec, who, now)
        Fight.onto = realAfter
        if math.abs(unseen - 20) > 0.01 then no("a deed they could not see was counted") end
        if math.abs(seen - 10) > 0.01 then no("a deed they could see, of a zombie after them, was not counted (" .. HN.round(seen) .. ")") end
    end)
    if Store.get(id) ~= nil then rec.gr = keep end
    if not ok then no("the test itself failed (" .. tostring(err) .. ")") end
    if #bad == 0 then
        RT.say(player, "AMENDS TEST PASS: for " .. name .. ", killing a zombie that was after them took 10 off a grudge of 20, two more left nothing (never less);" ..
            " a really bad one (80) could not be mended below the 20 that never goes; a deed they could not see was not counted. Put back as it was")
    else
        RT.say(player, "AMENDS TEST FAIL: " .. table.concat(bad, "; "))
    end
end

---------------------------------------------------------------------------
-- Guns (v0.2.70, combat-plan.md piece 15): the one-press tests
---------------------------------------------------------------------------
Gun.others = function() return RT.bodies end
-- (v0.2.71) the Shot and Reload tests work the gun by hand: no choosing of their own meanwhile
Gun.holdHook = function(id)
    return (more.shot ~= nil and more.shot.id == id) or (more.reload ~= nil and more.reload.id == id) or (more.swap ~= nil and more.swap.id == id)
end
RT.GUN_ITEM, RT.GUN_ROUND, RT.GUN_MAG = "Base.Pistol", "Base.Bullets9mm", "Base.9mmClip"

-- Hand the survivor a pistol with n rounds in its magazine and one chambered, loose
-- rounds, and a spare magazine of k. Returns the gun's pocket entry, or nil.
local function gunKit(rec, n, loose, k)
    local ok = pcall(function()
        local g = instanceItem(RT.GUN_ITEM)
        g:setCurrentAmmoCount(n)
        g:setContainsClip(true)
        g:setRoundChambered(n >= 0 and true or false)
        Carry.put(rec, Carry.read(g))
        for _ = 1, loose do Carry.put(rec, Carry.read(instanceItem(RT.GUN_ROUND))) end
        if k ~= nil then
            local m = instanceItem(RT.GUN_MAG)
            m:setCurrentAmmoCount(k)
            Carry.put(rec, Carry.read(m))
        end
    end)
    if not ok then return nil end
    return Gun.carried(rec)
end

-- Hand the nearest survivor things for the pack (v0.2.93; a test tool, on command only;
-- Joe: "how do i force him to pick up a bottle"). what: "bottle" = an empty water bottle,
-- "can" = a can of beans and a can opener. They go in their pockets even if they would
-- not have picked them up themselves; what they do with them is their own.
RT.HAND = { bottle = { "Base.WaterBottle" }, can = { "Base.TinOpener", "Base.TinnedBeans" } }
function RT.handThings(player, what)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Hand things NOT DONE: no survivor nearby") end
    if testBusy() then return RT.say(player, "Hand things NOT DONE: a test is running") end
    local rec = Store.get(id)
    local given = {}
    for _, t in ipairs(RT.HAND[what]) do
        local item = instanceItem(t)
        if item == nil then return RT.say(player, "Hand things NOT DONE: the game has no " .. t) end
        local e = Carry.read(item)
        if what == "bottle" then e.fl, e.ft, e.fp = nil, nil, nil end -- (the game puts something in a new one)
        given[#given + 1] = e
    end
    local names = {}
    for i = 1, #given do
        Carry.put(rec, given[i])
        names[i] = tostring(given[i].d)
    end
    local hint = what == "bottle" and "Near a tap, press the Drink test: after drinking they fill it"
        or "Press Hungrier until they are Hungry: they open it and eat"
    RT.say(player, Store.fullName(rec) .. " now has: " .. table.concat(names, ", ") .. ". " .. hint)
end

-- Hand the nearest survivor a loaded gun (v0.2.75; a test tool, on command only). Any
-- gun they carry is taken away first, so the one handed over is the one they use. The
-- gun is full, with a round chambered if it has a chamber; with it go RT.GIVE_LOOSE
-- loose rounds of the kind the gun itself says it takes, and a full spare magazine if
-- it takes one. Nothing is hard-coded but the gun's name: the rounds and the magazine
-- are asked of the gun. For watching, in free play, what no one-press test shows: the
-- rifle stance, a pump worked after every shot, loading round by round.
RT.GIVE_LOOSE = 12
function RT.giveGun(player, fullType)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Hand a gun NOT DONE: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if testBusy() or st.swinging or st.gun ~= nil or Gun.out[id] then
        RT.say(player, "Hand a gun NOT DONE: a test is running, or " .. name .. " is busy with a gun or mid-swing")
        return
    end
    local text = nil
    local ok, err = pcall(function()
        local g = instanceItem(fullType)
        if g == nil or not g:isRanged() then error("the game has no gun called " .. tostring(fullType), 0) end
        local took = 0
        while true do
            local old = Gun.carried(rec)
            if old == nil then break end
            Carry.drop(rec, old)
            took = took + 1
        end
        local max, at, mt = g:getMaxAmmo(), g:getAmmoType():getItemKey(), g:getMagazineType()
        local hasMag = mt ~= nil and mt ~= ""
        g:setCurrentAmmoCount(max)
        if hasMag then g:setContainsClip(true) end
        if g:haveChamber() then g:setRoundChambered(true) end
        g:setJammed(false)
        Carry.put(rec, Carry.read(g))
        for _ = 1, RT.GIVE_LOOSE do
            local r = instanceItem(at)
            if r ~= nil then Carry.put(rec, Carry.read(r)) end
        end
        if hasMag then
            local m = instanceItem(mt)
            if m ~= nil then
                m:setCurrentAmmoCount(max)
                Carry.put(rec, Carry.read(m))
            end
        end
        local e = Gun.has(rec)
        local ready, spare = Gun.stock(rec, e)
        text = name .. " now carries " .. tostring(e.d) .. ": " .. ready .. " round(s) ready and " .. spare .. " more (" .. tostring(at) ..
            (hasMag and (", magazine " .. tostring(mt)) or ", no magazine") .. "; reloads as \"" .. Gun.reloadType(g) .. "\")" ..
            (took > 0 and ("; the gun they had was taken away") or "")
    end)
    if not ok then
        RT.say(player, "Hand a gun NOT DONE: " .. tostring(err))
        return
    end
    RT.say(player, text)
end

-- Gun test (stage U1). The nearest survivor is handed a pistol (10 in the magazine,
-- one chambered), 5 loose rounds and a spare magazine of 7.
--  * PASS: their pockets hold all of it with the right numbers; the gun made again
--    from what is saved has the same rounds, chambered round and magazine; drawn, it
--    is in their hand with the handgun stance; put away, their hands are as before.
--  * FAIL: which of those went wrong. They keep the gun and the rounds afterwards.
-- Call rate: on command only.
function RT.gunTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Gun test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Gun test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep or st.swinging then
        RT.say(player, "Gun test NOT RUN: " .. name .. " is down, asleep or mid-swing")
        return
    end
    local bad = {}
    local function no(t) bad[#bad + 1] = t end
    local e = nil
    local ok, err = pcall(function()
        local had = Gun.carried(rec)
        e = gunKit(rec, 10, 5, 7)
        if e == nil then
            no("the pistol could not be made or put in their pockets")
            return
        end
        if had ~= nil then e = Gun.carried(rec) end
        if not e.g or e.am == nil then no("the gun was not read as a gun with rounds in it") end
        if Carry.count(rec, RT.GUN_ROUND) < 5 then no("the loose rounds are not in their pockets (" .. Carry.count(rec, RT.GUN_ROUND) .. ")") end
        local mag = Carry.best(rec, function(x) if x.t == RT.GUN_MAG then return x.am or 0 end return nil end)
        if mag == nil or (mag.am or 0) < 7 then no("the spare magazine did not keep its 7 rounds (" .. tostring(mag ~= nil and mag.am or "none") .. ")") end
        if e.at ~= RT.GUN_ROUND then no("the round it takes was read as " .. tostring(e.at) .. ", not " .. RT.GUN_ROUND) end
        if e.mt ~= RT.GUN_MAG then no("the magazine it takes was read as " .. tostring(e.mt) .. ", not " .. RT.GUN_MAG) end
        -- made again from what is saved
        local again = Carry.make(e)
        if again == nil then
            no("the gun could not be made again from what is saved")
        else
            if again:getCurrentAmmoCount() ~= e.am then no("made again, it has " .. tostring(again:getCurrentAmmoCount()) .. " rounds, not " .. tostring(e.am)) end
            if again:isRoundChambered() ~= (e.ch == true) then no("made again, its chambered round is wrong") end
            if again:isContainsClip() ~= (e.cl == true) then no("made again, its magazine is wrong") end
        end
        -- drawn, and put away
        local h = Gun.draw(body, rec, st)
        if h == nil or not h.gun then
            no("drawn, the gun is not in their hand")
        else
            if h.kind ~= "handgun" then no("the pistol was taken for a " .. tostring(h.kind)) end
            if body:getVariableString(Body.HOLD_VAR) ~= "handgun" then no("the handgun's held-low stance was not set") end
            if body:getVariableString(Body.AIM_VAR) == "handgun" then no("just drawn, with nobody to aim at, it is pointed") end
            local can, why = Gun.canFire(h.item)
            if not can then no("loaded and chambered, it cannot fire (" .. tostring(why) .. ")") end
        end
        local back = Gun.holster(body, rec, st)
        if back ~= nil and back.gun then no("put away, the gun is still in their hand") end
        if body:getVariableString(Body.HOLD_VAR) == "handgun" or body:getVariableString(Body.AIM_VAR) == "handgun" then no("put away, the stance is still on") end
    end)
    if not ok then no("the test itself failed (" .. tostring(err) .. ")") end
    if #bad == 0 then
        RT.say(player, "GUN TEST PASS: " .. name .. " carries a pistol (" .. tostring(e.am) .. " in it, one chambered, magazine in), " .. Carry.count(rec, RT.GUN_ROUND) ..
            " loose rounds and a spare magazine; made again from what is saved it is the same; drawn it is in hand, held low, and put away again. They keep it")
    else
        RT.say(player, "GUN TEST FAIL: " .. table.concat(bad, "; "))
    end
end

-- Shot test (stage U2). Turn Invisible on. The nearest survivor (handed a loaded pistol
-- if they carry no gun) draws it; a zombie is made RT.SHOT_DIST tiles off on clear
-- ground and they fire until one shot hits, at most RT.SHOT_MAX shots.
--  * PASS: a shot hit by the roll, the zombie's health fell (or it died), a round went,
--    and the noise was made at the gun's radius. The chance of each shot is printed.
--  * NOT PROVEN: every shot missed by the roll (it says the odds). Press again.
--  * FAIL: no shot at all in RT.SHOT_S s (it says why not), a hit that took no health,
--    no round used, or no noise.
-- The zombie is removed after. Call rate: on command only; one look every quarter
-- second for at most RT.SHOT_S s.
RT.SHOT_DIST, RT.SHOT_MAX, RT.SHOT_S = 6, 8, 25

local function shotEnd(c, text)
    more.shot = nil
    removeZombies(c.made)
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body ~= nil and rec ~= nil and st ~= nil then
        Fight.cancel(c.id)
        HN.tryOnce("rt.shotHolster", Gun.holster, body, rec, st)
    end
    RT.say(c.player, text)
end

local function shotStep()
    local c = more.shot
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        shotEnd(c, "SHOT TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local now = HN.now()
    local z = c.z
    local last = Gun.last
    if last ~= nil and last ~= c.seen and last.id == c.id then
        c.seen = last
        c.shots = c.shots + 1
        c.odds = (c.odds ~= nil and (c.odds .. ", ") or "") .. tostring(last.chance)
        if last.radius ~= nil then c.radius = last.radius end
        if last.hit then
            c.hits = c.hits + 1
            c.hurt = c.hurt or last.dead == true or (last.before ~= nil and last.after ~= nil and last.after < last.before - 0.0001)
            c.health = (last.before ~= nil and last.after ~= nil) and (HN.round(last.before * 100) .. " to " .. HN.round(last.after * 100) .. " hundredths") or "unknown"
        elseif last.why ~= "a miss" then
            c.blocked = tostring(last.why)
        end
    end
    local h = Fight.held[c.id]
    local left = (h ~= nil and h.gun) and (h.item:getCurrentAmmoCount() + ((h.item:haveChamber() and h.item:isRoundChambered()) and 1 or 0)) or 0
    local gone = z:isDead() or z:getCurrentSquare() == nil
    if c.hits > 0 or gone or c.shots >= RT.SHOT_MAX or (now - c.start) / 1000 >= RT.SHOT_S then
        if st.swinging then
            RT.after(0.25, shotStep) -- (let the move finish before judging)
            if (now - c.start) / 1000 < RT.SHOT_S + 3 then return end
        end
        local used = c.rounds0 - left
        local noise = Sound.lastShot ~= nil and Sound.lastShot ~= c.noise0 and Sound.lastShot.id == c.id
        local tail = " (" .. c.shots .. " shot(s), odds " .. tostring(c.odds) .. " in 100; " .. used .. " round(s) used; heard to " .. tostring(c.radius) .. " tiles)"
        if c.shots == 0 then
            shotEnd(c, "SHOT TEST FAIL: " .. c.name .. " never fired in " .. RT.SHOT_S .. " s (" .. tostring(c.whyNot) .. ")")
        elseif c.hits == 0 then
            shotEnd(c, "SHOT TEST NOT PROVEN: every shot missed" .. (c.blocked ~= nil and (" or was stopped: " .. c.blocked) or " by the roll") .. tail .. ". Press again")
        elseif not c.hurt then
            shotEnd(c, "SHOT TEST FAIL: a shot hit but the zombie lost no health (" .. tostring(c.health) .. ")" .. tail)
        elseif used < c.shots then
            shotEnd(c, "SHOT TEST FAIL: " .. c.shots .. " shots but only " .. used .. " round(s) left the gun" .. tail)
        elseif not noise then
            shotEnd(c, "SHOT TEST FAIL: the shot made no noise for zombies to hear" .. tail)
        else
            shotEnd(c, "SHOT TEST PASS: " .. c.name .. " hit the zombie with a " .. tostring(c.gunName) .. " from " .. RT.SHOT_DIST .. " tiles; its health " .. tostring(c.health) .. tail)
        end
        return
    end
    -- fire when they can; rack when the gun wants it
    if not st.swinging and st.gun == nil and (st.fightRestAt == nil or now >= st.fightRestAt) then
        if h == nil or not h.gun then
            h = Gun.draw(body, rec, st)
        end
        if h ~= nil and h.gun then
            local ok, why = Gun.fire(body, rec, st, z)
            if not ok then
                c.whyNot = tostring(why)
                if not Gun.reload(body, rec, st, now) and why ~= "they are not free to" then c.stuck = (c.stuck or 0) + 1 end
            end
        else
            c.whyNot = "the gun would not come to hand"
        end
    end
    RT.after(0.25, shotStep)
end

function RT.shotTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Shot test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Shot test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or not Fight.free(body, st, id) then
        RT.say(player, "Shot test NOT RUN: " .. name .. " is busy (walking, fleeing or down). Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, "Shot test NOT RUN: turn Invisible on first (debug menu), or the zombie goes for you")
        return
    end
    local ux, uy = straightWay(body, RT.SHOT_DIST)
    if ux == nil then
        RT.say(player, "Shot test NOT RUN: no " .. RT.SHOT_DIST .. " free tiles in a straight line from " .. name .. ". Try on open ground")
        return
    end
    if Gun.carried(rec) == nil and gunKit(rec, 14, 0, nil) == nil then
        RT.say(player, "Shot test NOT RUN: " .. name .. " could not be handed a pistol")
        return
    end
    local h = Gun.draw(body, rec, st)
    if h == nil then
        RT.say(player, "Shot test NOT RUN: the gun would not come to " .. name .. "'s hand")
        return
    end
    if not Gun.canFire(h.item) then
        -- an unloaded gun of their own: load it for the test
        pcall(function()
            h.item:setCurrentAmmoCount(math.max(h.item:getCurrentAmmoCount(), 5))
            h.item:setJammed(false)
            if h.item:haveChamber() then h.item:setRoundChambered(true) end
            Gun.sync(h)
        end)
    end
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local z = HN.tryOnce("rt.shotZombie", function() return createZombie(bx + ux * RT.SHOT_DIST, by + uy * RT.SHOT_DIST, bz, nil, 0, IsoDirections.S) end)
    if z == nil then
        Gun.holster(body, rec, st)
        RT.say(player, "Shot test NOT RUN: the zombie could not be made")
        return
    end
    more.shot = { id = id, name = name, player = player, z = z, made = { z }, start = HN.now(), seen = Gun.last, shots = 0, hits = 0,
        noise0 = Sound.lastShot, gunName = h.name,
        rounds0 = h.item:getCurrentAmmoCount() + ((h.item:haveChamber() and h.item:isRoundChambered()) and 1 or 0) }
    RT.say(player, "Shot test: a zombie " .. RT.SHOT_DIST .. " tiles from " .. name .. "; they fire until one hits. The answer comes in under " .. RT.SHOT_S .. " s")
    HN.log("SHOT TEST: made a zombie " .. RT.SHOT_DIST .. " tiles from " .. name .. ", who holds " .. tostring(h.name) .. " with " .. more.shot.rounds0 .. " round(s) ready")
    RT.after(0.5, shotStep)
end

-- Reload test (stage U3). The nearest survivor is handed a pistol that is empty (the
-- magazine in it has no rounds, nothing chambered) and 6 loose rounds. Their own guns,
-- magazines and rounds wait outside their pockets until the answer (v0.2.76). They should eject, fill a magazine round by round, insert it,
-- and rack.
--  * PASS: the gun can fire again, 6 rounds are in it (5 in the magazine, one
--    chambered), none are left loose, and it took about the game's time for those
--    steps at their Reloading level. The time is printed.
--  * FAIL: not ready in RT.RELOAD_S s, or the rounds do not add up.
-- Call rate: on command only; one look every quarter second for at most RT.RELOAD_S s.
RT.RELOAD_S = 30

-- (v0.2.76) what the Reload test sets aside: any gun, and the test's own kind of
-- magazine and loose round (on RT, not a local: this file is at Lua's limit of 200)
function RT.reloadAside(x)
    if x.g or x.t == RT.GUN_ROUND or x.t == RT.GUN_MAG then return 1 end
    return nil
end

local function reloadEnd(c, text)
    more.reload = nil
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body ~= nil and rec ~= nil and st ~= nil then HN.tryOnce("rt.reloadHolster", Gun.holster, body, rec, st) end
    -- (v0.2.76) their own guns come back only now: put back sooner, the fuller one was
    -- picked up again part way and the test counted its rounds (seen in game 2026-12-24)
    if rec ~= nil and c.keep ~= nil then
        for i = 1, #c.keep do Carry.put(rec, c.keep[i]) end
    end
    RT.say(c.player, text)
end

local function reloadStep()
    local c = more.reload
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        reloadEnd(c, "RELOAD TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local now = HN.now()
    local h = Fight.held[c.id]
    if h == nil or not h.gun then
        reloadEnd(c, "RELOAD TEST FAIL: the gun left their hand half way (" .. tostring(st.gun ~= nil and st.gun.doing or "idle") .. ")")
        return
    end
    if st.gun == nil then
        local can = Gun.canFire(h.item)
        if can then
            local secs = (now - c.start) / 1000
            local ready = h.item:getCurrentAmmoCount() + 1
            local loose = Carry.count(rec, RT.GUN_ROUND) - c.loose0
            if ready ~= 6 then
                reloadEnd(c, "RELOAD TEST FAIL: it can fire, but holds " .. ready .. " rounds where 6 went in (" .. loose .. " of the test's rounds still loose)")
            elseif loose ~= 0 then
                reloadEnd(c, "RELOAD TEST FAIL: it holds 6 but " .. loose .. " of the test's rounds are unaccounted for in their pockets")
            elseif secs < c.want * 0.6 or secs > c.want * 1.6 + 2 then
                reloadEnd(c, "RELOAD TEST FAIL: it took " .. HN.round(secs * 10) / 10 .. " s where the game's timings come to about " .. HN.round(c.want * 10) / 10 .. " s")
            else
                reloadEnd(c, "RELOAD TEST PASS: " .. c.name .. " ejected the empty magazine, filled one with 6 rounds, put it in and racked: 5 in the magazine and one chambered, in " ..
                    HN.round(secs * 10) / 10 .. " s (the game's timings: about " .. HN.round(c.want * 10) / 10 .. " s at their Reloading level)")
            end
            return
        end
        if not Gun.reload(body, rec, st, now) then
            local _, why = Gun.wants(rec, h)
            reloadEnd(c, "RELOAD TEST FAIL: the reload stopped before the gun could fire (" .. tostring(why) .. ")")
            return
        end
    end
    if (now - c.start) / 1000 >= RT.RELOAD_S then
        reloadEnd(c, "RELOAD TEST FAIL: not ready in " .. RT.RELOAD_S .. " s (doing: " .. tostring(st.gun ~= nil and st.gun.doing or "nothing") .. ")")
        return
    end
    RT.after(0.25, reloadStep)
end

function RT.reloadTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Reload test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Reload test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or st.down ~= nil or st.asleep or st.swinging or st.gun ~= nil then
        RT.say(player, "Reload test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    -- the test's own pistol: any gun they already carry, and any magazine or loose
    -- round of the test's kind, is set aside until the test ends (v0.2.76: a spare
    -- magazine or their own loose rounds would go into the test's gun)
    local keep = {}
    while true do
        local g = Carry.best(rec, RT.reloadAside)
        if g == nil or not Carry.drop(rec, g) then break end
        keep[#keep + 1] = g
    end
    local loose0 = Carry.count(rec, RT.GUN_ROUND)
    local e = nil
    pcall(function()
        local g = instanceItem(RT.GUN_ITEM)
        g:setCurrentAmmoCount(0)
        g:setContainsClip(true)
        g:setRoundChambered(false)
        e = Carry.read(g)
        Carry.put(rec, e)
        for _ = 1, 6 do Carry.put(rec, Carry.read(instanceItem(RT.GUN_ROUND))) end
    end)
    if e == nil then
        for i = 1, #keep do Carry.put(rec, keep[i]) end
        RT.say(player, "Reload test NOT RUN: the pistol could not be made")
        return
    end
    -- (v0.2.76) theirs wait outside their pockets until the test ends (reloadEnd)
    local h = Gun.draw(body, rec, st)
    if h == nil or not h.gun then
        for i = 1, #keep do Carry.put(rec, keep[i]) end
        RT.say(player, "Reload test NOT RUN: the gun would not come to " .. name .. "'s hand")
        return
    end
    local speed, rack = Gun.reloadSpeed(rec, st, false), Gun.reloadSpeed(rec, st, true)
    local want = (Gun.TIMES.eject + 6 * Gun.TIMES.fill + Gun.TIMES.insert) / speed / 1000 + Gun.TIMES.rack / rack / 1000
    more.reload = { id = id, name = name, player = player, start = HN.now(), want = want, loose0 = loose0, keep = keep }
    RT.say(player, "Reload test: " .. name .. " has an empty pistol and 6 loose rounds; the answer comes in under " .. RT.RELOAD_S .. " s")
    HN.log("RELOAD TEST: " .. name .. " holds an empty pistol; 6 loose rounds in their pockets; the game's timings come to about " .. HN.round(want * 10) / 10 .. " s")
    RT.after(0.25, reloadStep)
end

-- Gunfight test (v0.2.71, stage U4). Turn Invisible on. The nearest survivor, standing
-- with nothing to do, is handed a bat if they have no weapon and a loaded pistol with a
-- spare magazine if they carry no gun. Then:
--  1. One zombie is made RT.STAND_DIST tiles in front of them and set after them. They
--     should keep to the quiet weapon; the reason is printed.
--  2. As soon as that choice is seen, more are made beside it: as many as it takes to
--     be over what this person's weapon and nerve carry (four to six in all: it says
--     how many). They should draw the gun (the reason is printed), and fire.
--  * PASS: quiet weapon for one, gun for the lot, and a shot fired.
--  * FAIL: the gun for one zombie; no gun for the lot in RT.GUNFIGHT_DRAW_S s; drawn
--    but no shot. Each with their own reason for the choice.
--  * NOT RUN: busy, no open ground, or the first zombie never came to be known as
--    after them.
-- Nothing is held: they fight as they would. The zombies are removed after.
-- Call rate: on command only; one look every quarter second for at most RT.GUNFIGHT_S s.
RT.GUNFIGHT_S, RT.GUNFIGHT_ONE_S, RT.GUNFIGHT_DRAW_S, RT.GUNFIGHT_FIRE_S = 45, 12, 10, 12

local function gunfightEnd(c, text)
    more.gunfight = nil
    local n = removeZombies(c.made)
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body ~= nil and rec ~= nil and st ~= nil and Gun.out[c.id] then
        Fight.cancel(c.id)
        HN.tryOnce("rt.gunfightHolster", Gun.holster, body, rec, st)
    end
    RT.say(c.player, text)
    HN.log(c.tag .. ": removed " .. tostring(n) .. " test zombie(s)")
end

local function gunfightZombie(c, rec, i, now)
    local s = c.spots[i]
    local z = HN.tryOnce("rt.gunfightZombie", function() return createZombie(s[1], s[2], c.bz, nil, 0, IsoDirections.S) end)
    if z == nil then return false end
    c.made[#c.made + 1] = z
    HN.tryOnce("rt.gunfightTurn", function()
        z:doShambler() -- (v0.2.85: a save with runners gave the Coming test one that was on them before the gun was out)
        z:faceLocationF(c.bx, c.by)
        Chase.seat(z, rec, now, c.bx, c.by, c.bz)
    end)
    return true
end

local function gunfightStep()
    local c = more.gunfight
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        gunfightEnd(c, c.tag .. " NOT RUN: " .. c.name .. " went away")
        return
    end
    local now = HN.now()
    local ch = Gun.choice[c.id]
    local fresh = ch ~= nil and ch.at ~= nil and ch.at > c.mark
    local why = tostring(ch ~= nil and ch.why or "no choice was made")
    local since = (now - c.phaseAt) / 1000
    if c.phase == 1 then
        if Gun.out[c.id] then
            gunfightEnd(c, c.tag .. " FAIL: " .. c.name .. " drew the gun for one zombie (" .. why .. ")")
            return
        end
        if fresh and ch.after >= 1 then
            c.quietWhy = why
            local ok = true
            for i = 1, c.want do
                if i ~= c.first then ok = gunfightZombie(c, rec, i, now) and ok end
            end
            if not ok then
                gunfightEnd(c, c.tag .. " NOT RUN: the further zombies could not be made")
                return
            end
            HN.tryOnce("flee.scan", Flee.scan)
            st.zLookAt = now + 300
            c.phase, c.phaseAt, c.mark = 2, now, now
            HN.log(c.tag .. ": one zombie, and " .. c.name .. " keeps to the quiet weapon (" .. why .. "). " .. (c.want - 1) .. " more are made beside it")
        elseif since >= RT.GUNFIGHT_ONE_S then
            gunfightEnd(c, c.tag .. " NOT RUN: the zombie was never known to be after " .. c.name .. " in " .. RT.GUNFIGHT_ONE_S .. " s (" .. why .. "). Press again")
            return
        end
    elseif c.phase == 2 then
        if Gun.out[c.id] then
            c.drawWhy, c.drawDist = why, ch ~= nil and ch.dist or nil
            c.phase, c.phaseAt, c.seen = 3, now, Gun.last
        elseif since >= c.drawS then
            if fresh and ch.after >= c.want then
                gunfightEnd(c, c.tag .. " FAIL: with " .. ch.after .. " after them " .. c.name .. " never drew the gun (" .. why .. ")")
            else
                gunfightEnd(c, c.tag .. " NOT PROVEN: all " .. c.want .. " were never after " .. c.name .. " at once (" .. why .. "). Press again")
            end
            return
        end
    else
        local last = Gun.last
        if last ~= nil and last ~= c.seen and last.id == c.id and c.far then
            local from = HN.round((last.dist or 0) * 10) / 10
            local shot = (last.hit and "a hit" or tostring(last.why)) .. " (" .. tostring(last.chance) .. " in 100)"
            local drew = "drew the gun with the nearest " .. tostring(HN.round((c.drawDist or 0) * 10) / 10) .. " tiles off (" .. tostring(c.drawWhy) .. ")"
            if (last.dist or 0) <= Pressure.NEAR then
                gunfightEnd(c, c.tag .. " FAIL: " .. c.name .. " " .. drew .. ", but the first shot only went with one " .. from .. " tiles off: " .. shot)
            else
                gunfightEnd(c, c.tag .. " PASS: " .. c.name .. " saw " .. c.want .. " coming from " .. c.far .. " tiles off, " .. drew .. ", and fired from " .. from .. " tiles: " .. shot)
            end
            return
        end
        if last ~= nil and last ~= c.seen and last.id == c.id then
            gunfightEnd(c, c.tag .. " PASS: " .. c.name .. " kept to the quiet weapon for one zombie (" .. tostring(c.quietWhy) .. "), drew the gun for " .. c.want .. " (" ..
                tostring(c.drawWhy) .. "), and fired from " .. tostring(HN.round((last.dist or 0) * 10) / 10) .. " tiles: " .. (last.hit and "a hit" or tostring(last.why)) ..
                " (" .. tostring(last.chance) .. " in 100)")
            return
        end
        if not Gun.out[c.id] then
            gunfightEnd(c, c.tag .. " FAIL: " .. c.name .. " drew the gun and put it away again without a shot (" .. why .. ")")
            return
        end
        if since >= RT.GUNFIGHT_FIRE_S then
            gunfightEnd(c, c.tag .. " FAIL: " .. c.name .. " drew the gun but never fired in " .. RT.GUNFIGHT_FIRE_S .. " s (walking: " .. tostring(rec.goalX ~= nil) ..
                ", standing their ground: " .. tostring(st.stand == true) .. ", busy with the gun: " .. tostring(st.gun ~= nil and st.gun.doing or "no") .. ")")
            return
        end
    end
    if (now - c.start) / 1000 >= c.totalS then
        gunfightEnd(c, c.tag .. " FAIL: no answer in " .. c.totalS .. " s (" .. why .. ")")
        return
    end
    RT.after(0.25, gunfightStep)
end

-- Threat test (v0.2.83). Invisible off; stand in front of the nearest survivor, within
-- RT.THREAT_R tiles, so they see you. The test stands in for your aim: for them it is
-- as if you held a gun on them (it cannot hold your mouse button; everything after
-- that is their own doing, by their own nature).
--  * PASS, one of two ways: they backed away from you; or they warned you to lower it
--    (their own gun pointed at you if they carry one), the test lowered it, and they
--    stood easy. Which, and why, is printed.
--  * FAIL: nothing in RT.THREAT_REACT_S s; or still warning you, or come at you, after
--    it was lowered.
--  * NOT RUN: nobody near, busy, or they do not see you.
-- To try the real thing by hand: hold your aim on a survivor with a weapon in hand and
-- read the console for "backs away from you" or "warns you to lower it".
-- Call rate: on command only; one look every quarter second for at most RT.THREAT_S s.
RT.THREAT_S, RT.THREAT_REACT_S, RT.THREAT_R = 16, 6, 6
function RT.threatEnd(c, text)
    more.threat = nil
    Defend.testAim = nil
    RT.say(c.player, text)
end
function RT.threatStep()
    local c = more.threat
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        RT.threatEnd(c, "THREAT TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local now = HN.now()
    local last = Defend.lastThreat
    if c.phase == 1 then
        if last ~= nil and last ~= c.seen and last.id == c.id then
            if last.did == "away" then
                RT.threatEnd(c, "THREAT TEST PASS: " .. c.name .. " took the gun on them as meant and backed away from you (" .. tostring(last.why) .. ")")
                return
            end
            c.why, c.gun = last.why, Gun.out[c.id] == true
            c.phase, c.at = 2, now
            Defend.testAim = nil
            HN.log("THREAT TEST: " .. c.name .. " warned you to lower it (" .. tostring(last.why) .. ")" .. (c.gun and ", their own gun pointed at you" or "") .. ". The test lowers it")
        elseif (now - c.at) / 1000 >= RT.THREAT_REACT_S then
            RT.threatEnd(c, "THREAT TEST FAIL: " .. c.name .. " did nothing in " .. RT.THREAT_REACT_S .. " s with a gun on them (they see you: " .. tostring(st.seesPlayer == true) ..
                "; getting away already: " .. tostring(st.away ~= nil) .. "; in a fight with you: " .. tostring(st.foe ~= nil) .. "; warning you: " .. tostring(st.warn ~= nil) .. ")")
            return
        end
    else
        local told = c.name .. " warned you to lower it (" .. tostring(c.why) .. ")" .. (c.gun and ", their own gun pointed at you" or "")
        if st.foe ~= nil then
            RT.threatEnd(c, "THREAT TEST FAIL: " .. told .. ", and came at you though it was lowered")
            return
        end
        if st.warn == nil then
            if Gun.out[c.id] then
                RT.threatEnd(c, "THREAT TEST FAIL: " .. told .. "; it was lowered and they stood easy, but their gun is still out")
            else
                RT.threatEnd(c, "THREAT TEST PASS: " .. told .. "; it was lowered and they stood easy")
            end
            return
        end
        if (now - c.at) / 1000 >= RT.THREAT_REACT_S then
            RT.threatEnd(c, "THREAT TEST FAIL: " .. told .. ", and is still warning you " .. RT.THREAT_REACT_S .. " s after it was lowered")
            return
        end
    end
    if (now - c.start) / 1000 >= RT.THREAT_S then
        RT.threatEnd(c, "THREAT TEST FAIL: no answer in " .. RT.THREAT_S .. " s")
        return
    end
    RT.after(0.25, RT.threatStep)
end
function RT.threatTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Threat test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Threat test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.asleep or st.fleeing or st.down ~= nil or st.swinging or st.foe ~= nil or st.away ~= nil or st.warn ~= nil then
        RT.say(player, "Threat test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()))
    if not st.seesPlayer or d > RT.THREAT_R then
        RT.say(player, "Threat test NOT RUN: " .. name .. " must see you, within " .. RT.THREAT_R .. " tiles (you are " .. HN.round(d * 10) / 10 ..
            " away" .. (st.seesPlayer and "" or ", and they do not see you") .. "). Invisible off")
        return
    end
    local now = HN.now()
    st.threat, st.threatEnd = nil, nil
    more.threat = { id = id, name = name, player = player, start = now, at = now, phase = 1, seen = Defend.lastThreat }
    Defend.testAim = "gun"
    RT.say(player, "Threat test: for " .. name .. " it is as if you held a gun on them; the answer comes in under " .. RT.THREAT_S .. " s")
    RT.after(0.25, RT.threatStep)
end

-- Swap test (v0.2.81). The nearest survivor, standing still, is handed a bat and a
-- loaded pistol if they have none. The gun is drawn, then put away again, each shown as
-- two moves (the weapon in hand put away, the other taken out).
--  * PASS: both ways, what the body holds went old weapon, empty hands, new weapon, in
--    that order; the moves named were the ones for where each weapon is carried; and
--    each way took about a second. All of it is printed.
--  * FAIL: a step missing, or the wrong weapon in hand at the end, and which.
--  * NOT RUN: nobody near, busy, or not standing still.
-- Call rate: on command only; one look every tenth of a second for at most RT.SWAP_S s.
RT.SWAP_S = 8
function RT.swapEnd(c, text)
    more.swap = nil
    RT.say(c.player, text)
end
-- What the body holds now, as a word: "old", "empty", "new" or "other".
function RT.swapSeen(c, body)
    local it = body:getPrimaryHandItem()
    if it == nil then return "empty" end
    if c.old ~= nil and it == c.old.item then return "old" end
    local h = Fight.held[c.id]
    if h ~= nil and it == h.item then return "new" end
    return "other"
end
function RT.swapStep()
    local c = more.swap
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        RT.swapEnd(c, "SWAP TEST NOT RUN: " .. c.name .. " went away")
        return
    end
    local now = HN.now()
    local saw = RT.swapSeen(c, body)
    if c.seen[#c.seen] ~= saw then c.seen[#c.seen + 1] = saw end
    if not st.swinging and now - c.at >= 300 then
        -- this way is over
        local order = table.concat(c.seen, ", ")
        local last = Fight.lastSwap or {}
        local secs = HN.round((now - c.at) / 100) / 10
        local h = Fight.held[c.id]
        local want = c.way == 1 and "old, empty, new" or "old, empty, new"
        local line = (c.way == 1 and "drawing" or "putting it away") .. ": " .. tostring(last.away) .. " then " .. tostring(last.out) .. ", the hands held " .. order .. ", in " .. secs .. " s"
        if order ~= want then
            RT.swapEnd(c, "SWAP TEST FAIL: " .. c.name .. " " .. line .. " (wanted " .. want .. ")")
            return
        end
        if last.away ~= "away" .. Fight.place(c.old) or h == nil or last.out ~= "out" .. Fight.place(h) then
            RT.swapEnd(c, "SWAP TEST FAIL: " .. c.name .. " " .. line .. ": not the moves for where those weapons are carried")
            return
        end
        if c.way == 1 then
            if not h.gun then
                RT.swapEnd(c, "SWAP TEST FAIL: " .. c.name .. " " .. line .. ", but it is not the gun they hold")
                return
            end
            c.line1 = line
            -- and back
            c.way, c.at, c.seen, c.old = 2, now, {}, h
            Gun.holster(body, rec, st)
            if not Fight.showSwap(body, rec, st, h) then
                RT.swapEnd(c, "SWAP TEST FAIL: " .. c.name .. " " .. line .. "; putting it away again was not shown")
                return
            end
            c.seen[1] = RT.swapSeen(c, body) -- (what the hands show as it starts)
        else
            if h.gun then
                RT.swapEnd(c, "SWAP TEST FAIL: " .. c.name .. " " .. line .. ", but they still hold the gun")
                return
            end
            RT.swapEnd(c, "SWAP TEST PASS: " .. c.name .. " " .. c.line1 .. "; " .. line .. ". " .. tostring(h.name) .. " is back in hand")
            return
        end
    end
    if (now - c.start) / 1000 >= RT.SWAP_S then
        RT.swapEnd(c, "SWAP TEST FAIL: no answer in " .. RT.SWAP_S .. " s (the hands held " .. table.concat(c.seen, ", ") .. ")")
        return
    end
    RT.after(0.1, RT.swapStep)
end
function RT.swapTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Swap test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Swap test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.fleeing or st.down ~= nil or st.asleep or st.swinging or st.gun ~= nil or st.foe ~= nil then
        RT.say(player, "Swap test NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if Gun.out[id] then HN.tryOnce("rt.swapHolster", Gun.holster, body, rec, st) end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.standBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
    end
    if Gun.has(rec) == nil and gunKit(rec, 10, 0, nil) == nil then
        RT.say(player, "Swap test NOT RUN: " .. name .. " could not be handed a pistol")
        return
    end
    local old = Fight.held[id]
    if old == nil or old.item == nil then
        RT.say(player, "Swap test NOT RUN: " .. name .. " has no weapon in hand to put away")
        return
    end
    local now = HN.now()
    local h = Gun.draw(body, rec, st)
    if h == nil or not h.gun then
        RT.say(player, "Swap test NOT RUN: the gun would not come to " .. name .. "'s hand")
        return
    end
    if not Fight.showSwap(body, rec, st, old) then
        HN.tryOnce("rt.swapHolster", Gun.holster, body, rec, st)
        RT.say(player, "Swap test NOT RUN: " .. name .. " is not free to change weapons where they stand (walking, or in the middle of something)")
        return
    end
    more.swap = { id = id, name = name, player = player, start = now, at = now, way = 1, old = old, seen = {} }
    more.swap.seen[1] = RT.swapSeen(more.swap, body) -- (what the hands show as it starts)
    RT.say(player, "Swap test: " .. name .. " puts away " .. tostring(old.name) .. " and draws " .. tostring(h.name) .. ", then back; the answer comes in under " .. RT.SWAP_S .. " s")
    RT.after(0.05, RT.swapStep)
end

-- Coming test (v0.2.79). All the Gunfight test's zombies at once, RT.COMING_DIST tiles
-- off instead of RT.STAND_DIST, and no single zombie first: do they see the lot coming
-- and shoot before it arrives?
--  * PASS: they drew and fired with the nearest still further off than Pressure.NEAR.
--    It says how far off the nearest was when the gun came up and when the shot went.
--    A poor shot is right to wait until they are nearer, so there is longer to draw
--    (RT.COMING_DRAW_S).
--  * FAIL: no gun; or the first shot only when one was on top of them.
-- (As first built it made one zombie, waited, then the rest: the one walked up to them
-- meanwhile, and the "PASS" was a shot from half a tile. Seen in the first self-run.)
RT.COMING_DIST, RT.COMING_DRAW_S, RT.COMING_S = 14, 30, 70
function RT.comingTest(player) return RT.gunfightTest(player, RT.COMING_DIST) end

function RT.gunfightTest(player, dist)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    local far = dist ~= nil and dist ~= RT.STAND_DIST
    dist = dist or RT.STAND_DIST
    local Name, tag = far and "Coming test" or "Gunfight test", far and "COMING TEST" or "GUNFIGHT TEST"
    if testBusy() then
        RT.say(player, Name .. ": a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, Name .. " NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if rec.goalX ~= nil or st.goal ~= nil or st.asleep or st.treat ~= nil or Goals.busy(st) then
        RT.say(player, Name .. " NOT RUN: " .. name .. " is busy. Wait until they stand still")
        return
    end
    if not player:isInvisible() then
        RT.say(player, Name .. " NOT RUN: turn Invisible on first (debug menu), or the zombies go for you")
        return
    end
    if Gun.out[id] then HN.tryOnce("rt.gunfightHolster", Gun.holster, body, rec, st) end
    if Fight.weapon(id, body) == nil then
        HN.tryOnce("rt.standBat", function()
            Carry.put(rec, Carry.read(instanceItem(RT.WEAPON_ITEM)))
            Fight.arm(body, rec)
        end)
        if Fight.weapon(id, body) == nil then
            RT.say(player, Name .. " NOT RUN: " .. name .. " could not be handed a bat")
            return
        end
        HN.log(tag .. ": " .. name .. " had no weapon and was handed a baseball bat")
    end
    local e = Gun.has(rec)
    if e == nil then
        e = gunKit(rec, 15, 0, 15)
        if e == nil then
            RT.say(player, Name .. " NOT RUN: " .. name .. " could not be handed a pistol")
            return
        end
        HN.log(tag .. ": " .. name .. " had no gun and was handed a loaded pistol and a spare magazine")
    else
        -- their own gun, loaded for the test: to ten, or as many as it holds (v0.2.80: a
        -- shotgun or a revolver was being given ten)
        local full = 10
        pcall(function() full = math.min(10, instanceItem(e.t):getMaxAmmo()) end)
        if (e.am or 0) < full then
            e.am = full
            Carry.touch(rec)
        elseif (e.am or 0) > full then
            e.am = full
            Carry.touch(rec)
        end
    end
    local now = HN.now()
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(bx + 1, by)
    local fy = body:getDotWithForwardDirection(bx, by + 1)
    local len = math.sqrt(fx * fx + fy * fy)
    if len < 0.01 then fx, fy, len = 0, 1, 1 end
    -- (v0.2.79) how many it takes before the gun is the cheapest thing to do, by this
    -- person's own numbers here and now, and one more
    Pressure.weigh(body, rec, st, now)
    local q = Gun.inputs(body, rec, st, now, Gun.has(rec), RT.STAND_DIST, 0, false) -- (close up, also for the Coming test: that is where a poor shot will draw)
    q.other = Pressure.hurt(rec)
    local want = Gun.drawAt(q)
    if want == nil then
        RT.say(player, Name .. " NOT RUN: with their numbers here and now " .. name .. " would not bring the gun out for any number up to " .. Gun.DRAW_MAX ..
            " (" .. q.ready .. " round(s) ready and " .. q.spare .. " more, " .. q.chance .. " in 100 at " .. RT.STAND_DIST .. " tiles, heard to " .. math.floor(q.radius) .. " tiles)")
        return
    end
    want = want + 1
    if want < 2 then want = 2 end
    -- (the two helpers measure by RT.STAND_DIST: it is this test's distance while they run)
    local keepDist = RT.STAND_DIST
    RT.STAND_DIST = dist
    local ux, uy = standWay(body, st, fx / len, fy / len, nil, now, want)
    local c = { id = id, name = name, player = player, made = {}, start = now, phaseAt = now, mark = now, phase = 1, bx = bx, by = by, bz = bz, spots = {},
        want = want, first = math.floor((math.min(want, 5) + 1) / 2), tag = tag, drawS = far and RT.COMING_DRAW_S or RT.GUNFIGHT_DRAW_S,
        totalS = far and RT.COMING_S or RT.GUNFIGHT_S, far = far and dist or nil }
    if ux ~= nil then
        for i = 1, want do
            local zx, zy = standSpot(i, want, bx, by, ux, uy)
            c.spots[i] = { zx, zy }
        end
    end
    RT.STAND_DIST = keepDist
    if ux == nil then
        RT.say(player, Name .. " NOT RUN: no open ground for " .. dist .. " tiles any way from " .. name .. " with room for " .. want .. " zombies")
        return
    end
    if far then
        -- the whole lot at once: no single zombie first
        local ok = true
        for i = 1, want do ok = gunfightZombie(c, rec, i, now) and ok end
        if not ok then
            removeZombies(c.made)
            RT.say(player, Name .. " NOT RUN: the zombies could not be made")
            return
        end
        c.phase = 2
    elseif not gunfightZombie(c, rec, c.first, now) then
        RT.say(player, Name .. " NOT RUN: the zombie could not be made")
        return
    end
    HN.tryOnce("rt.standFace", function() body:faceLocationF(bx + ux * dist, by + uy * dist) end)
    HN.tryOnce("flee.scan", Flee.scan)
    st.zLookAt = now + 300
    st.gunAt = nil
    Gun.choice[id] = nil
    more.gunfight = c
    if far then
        RT.say(player, Name .. ": " .. want .. " zombies " .. dist .. " tiles in front of " .. name .. "; the answer comes in under " .. c.totalS .. " s")
        HN.log(tag .. ": made " .. want .. " zombies " .. dist .. " tiles in front of " .. name .. " and set them after them; nothing is held")
    else
        RT.say(player, Name .. ": one zombie " .. dist .. " tiles in front of " .. name .. ", then " .. (want - 1) .. " more; the answer comes in under " .. c.totalS .. " s")
        HN.log(tag .. ": made one zombie " .. dist .. " tiles in front of " .. name .. " and set it after them; nothing is held")
    end
    RT.after(0.25, gunfightStep)
end

-- Shoot-me test (v0.2.72, stage U5). God mode off, Invisible off. Stand 3 to 8 tiles
-- from a survivor who can see you, with nothing between you. They are handed a loaded
-- pistol if they carry no gun, made sure of themselves, and struck (as the Duel test
-- does), so they turn on you. They should draw the gun on you and shoot from where
-- they stand. The test ends at the first round that hits you.
--  * PASS: they drew on you, a round hit you through the game's own hit, and the
--    wound is named. It says how far they moved first and the odds of each shot.
--  * NOT PROVEN: every shot missed by the roll (RT.SHOOTME_SHOTS at most), or a round
--    hit and your clothes stopped it. Press again.
--  * FAIL: they did not turn on you, never drew, never fired (it says what they were
--    doing), or the game's own hit threw with a gun (it says what the game said).
-- You are really shot: heal from the debug menu. What they thought of you before is
-- put back. Call rate: on command only; one look every quarter second for at most
-- RT.SHOOTME_S s.
RT.SHOOTME_S, RT.SHOOTME_SHOTS = 30, 8

local function shootmeEnd(c, text)
    more.shootme = nil
    Defend.testInputs = nil
    RT.zombieRightThere = c.realNear
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if rec ~= nil then
        rec.gr = c.keep
        Flee.trustPlayer[c.id] = c.keepTrust
    end
    if st ~= nil then
        st.away, st.foe = nil, nil
        if body ~= nil then
            Fight.cancel(c.id)
            HN.tryOnce("rt.shootmeStop", function()
                if Gun.out[c.id] then Gun.holster(body, rec, st) end
                Body.setPace(body, 0)
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
            end)
        end
    end
    RT.say(c.player, text)
end

local function shootmeStep()
    local c = more.shootme
    if c == nil then return end
    local body, rec, st = RT.bodies[c.id], Store.get(c.id), RT.walkState(c.id)
    if body == nil or rec == nil or st == nil then
        shootmeEnd(c, "SHOOT-ME TEST NOT PROVEN: " .. c.name .. " died or went away")
        return
    end
    local now = HN.now()
    local secs = (now - c.start) / 1000
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY()))
    local moved = math.sqrt(HN.dist2(body:getX(), body:getY(), c.x0, c.y0))
    if Gun.out[c.id] and c.drewAt == nil then c.drewAt = secs end
    local doing = HN.round(d * 10) / 10 .. " tiles from you, gun " .. (Gun.out[c.id] and "up" or "not up") .. (st.swinging and ", firing" or "") ..
        (rec.goalX ~= nil and ", walking" or ", standing") .. (st.gun ~= nil and (", busy with the gun: " .. tostring(st.gun.doing)) or "") ..
        (st.foe == nil and ", no longer turned on you" or "") .. (st.away ~= nil and ", getting away" or "") ..
        (st.foe ~= nil and st.foe.gunBlock ~= nil and (", holding fire: " .. tostring(st.foe.gunBlock)) or "") .. (st.seesPlayer and "" or ", not seeing you")
    local last = Gun.last
    if last ~= nil and last ~= c.seen and last.id == c.id and last.atPlayer then
        c.seen = last
        c.shots = c.shots + 1
        c.odds = (c.odds ~= nil and (c.odds .. ", ") or "") .. tostring(last.chance)
        if c.movedFirst == nil then c.movedFirst = moved end
        if last.hit then
            local tail = " (shot " .. c.shots .. ", odds " .. c.odds .. " in 100, from " .. HN.round((last.dist or d) * 10) / 10 .. " tiles; they had moved " ..
                HN.round(c.movedFirst * 10) / 10 .. " tiles; " .. tostring(last.weapon) .. (last.crit and ", a critical hit" or "") .. "; through " .. tostring(last.how) ..
                (last.err ~= nil and ("; the game's own hit said: " .. last.err) or "") .. (last.err2 ~= nil and ("; the wound roll said: " .. last.err2) or "") ..
                "; " .. (last.down and "you were knocked down" or ("your reaction: " .. tostring(last.reaction))) .. ")"
            if last.how ~= "the game's own hit" then
                shootmeEnd(c, "SHOOT-ME TEST FAIL: the game's own hit did not work with a gun from a survivor's body" .. (last.wound ~= nil and (": " .. last.wound) or "") .. tail)
            elseif last.wound ~= nil then
                shootmeEnd(c, "SHOOT-ME TEST PASS: " .. c.name .. " drew on you and shot you: " .. last.wound .. tail .. ". You are really wounded: heal from the debug menu")
            else
                shootmeEnd(c, "SHOOT-ME TEST NOT PROVEN: the round hit and left no wound (clothes can stop a bullet)" .. tail .. ". Press again")
            end
            return
        end
        if c.shots >= RT.SHOOTME_SHOTS then
            shootmeEnd(c, "SHOOT-ME TEST NOT PROVEN: " .. c.shots .. " shots and every one missed by the roll (odds " .. c.odds .. " in 100). Press again, nearer")
            return
        end
    end
    if st.foe == nil then
        shootmeEnd(c, "SHOOT-ME TEST FAIL: " .. c.name .. " stopped before a round hit you (" .. doing .. "). Were you knocked down?")
        return
    end
    if secs >= RT.SHOOTME_S then
        if c.shots > 0 then
            shootmeEnd(c, "SHOOT-ME TEST NOT PROVEN: " .. c.shots .. " shot(s) in " .. RT.SHOOTME_S .. " s and none hit (odds " .. c.odds .. " in 100; " .. doing .. "). Press again, nearer")
        elseif c.drewAt == nil then
            shootmeEnd(c, "SHOOT-ME TEST FAIL: " .. c.name .. " turned on you but never drew the gun in " .. RT.SHOOTME_S .. " s (" .. doing .. ")")
        else
            shootmeEnd(c, "SHOOT-ME TEST FAIL: " .. c.name .. " drew the gun but never fired in " .. RT.SHOOTME_S .. " s (" .. doing .. ")")
        end
        return
    end
    RT.after(0.25, shootmeStep)
end

function RT.shootMeTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Shoot-me test: a test is already running")
        return
    end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Shoot-me test NOT RUN: no survivor nearby")
        return
    end
    local body, rec = RT.bodies[id], Store.get(id)
    local name = Store.fullName(rec)
    local st = RT.walkState(id)
    if st.down ~= nil or st.asleep or st.fleeing or st.swinging or st.gun ~= nil then
        RT.say(player, "Shoot-me test NOT RUN: " .. name .. " is down, asleep, busy or running from zombies. Wait until they stand")
        return
    end
    if player:isGodMod() then
        RT.say(player, "Shoot-me test NOT RUN: turn god mode off first, or the game will not wound you")
        return
    end
    if not st.seesPlayer then
        RT.say(player, "Shoot-me test NOT RUN: " .. name .. " does not see you. Stand in front of them, Invisible off")
        return
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()))
    if d < 2 or d > 10 then
        RT.say(player, "Shoot-me test NOT RUN: stand 3 to 8 tiles from " .. name .. " (you are " .. HN.round(d * 10) / 10 .. ")")
        return
    end
    local e = Gun.has(rec)
    if e == nil then
        e = gunKit(rec, 14, 0, nil)
        if e == nil then
            RT.say(player, "Shoot-me test NOT RUN: " .. name .. " could not be handed a pistol")
            return
        end
        HN.log("SHOOT-ME TEST: " .. name .. " had no gun and was handed a loaded pistol")
    elseif (e.am or 0) < 8 then
        e.am = 8 -- (their own gun, loaded for the test)
        Carry.touch(rec)
    end
    local item = HN.tryOnce("rt.shootmeWeapon", instanceItem, RT.WEAPON_ITEM)
    if item == nil then
        RT.say(player, "Shoot-me test NOT RUN: no weapon could be made for the test")
        return
    end
    local who = Grudge.key(player)
    local c = { id = id, name = name, player = player, keep = rec.gr, keepTrust = Flee.trustPlayer[id], realNear = RT.zombieRightThere,
        seen = Gun.last, start = HN.now(), shots = 0, x0 = body:getX(), y0 = body:getY() }
    more.shootme = c
    rec.gr = nil
    RT.zombieRightThere = function() return false end
    Defend.testInputs = RT.DEFEND_STRONG
    st.shoulder = nil
    RT.noTrace = true
    local ok, err = pcall(function()
        player:setCriticalHit(false)
        body:Hit(item, player, 1, false, 1)
    end)
    RT.noTrace = nil
    if Store.get(id) == nil then
        shootmeEnd(c, "SHOOT-ME TEST NOT PROVEN: " .. name .. " died of the test's blow. Try on someone healthy")
        return
    end
    if not ok then
        shootmeEnd(c, "SHOOT-ME TEST FAIL: the game's hit threw (" .. tostring(err) .. ")")
        return
    end
    if st.foe == nil then
        local g = rec.gr ~= nil and rec.gr[who] or nil
        shootmeEnd(c, "SHOOT-ME TEST FAIL: made sure of themselves and struck, " .. name .. " did not turn on you (" .. tostring(g ~= nil and g.did or "no choice made") .. ": " .. tostring(g ~= nil and g.why or "") .. ")")
        return
    end
    RT.say(player, "Shoot-me test: " .. name .. " is struck and should shoot you from where they stand. Stand still; the answer comes in under " .. RT.SHOOTME_S .. " s")
    HN.log("SHOOT-ME TEST: " .. name .. " is made sure of themselves and struck; they turned on you (" .. tostring(rec.gr[who].why) .. "), " .. HN.round(d * 10) / 10 .. " tiles off")
    RT.after(0.25, shootmeStep)
end

-- Needs self-test (on command only): see Needs.selfTest.
function RT.needsTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("needs.selfTest", Needs.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Learning self-test (on command only): see Learn.selfTest.
function RT.learnTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("learn.selfTest", Learn.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Goals self-test (on command only): see Goals.selfTest.
function RT.goalsTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("goals.selfTest", Goals.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- Console shortcuts: HumanNature.spawn(), .list(), .walkTo(x, y, z), .removeAll()
-- Living self-test (on command only): see HN_Living.lua.
function RT.livingTest(player)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("living.selfTest", HN.Living.selfTest, RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- (v0.2.123) Interaction and dialogue self-tests (on command only): see HN_Social.lua.
function RT.socialTest(player, what)
    local rec
    rec, player = nearestRec(player)
    if rec == nil then return end
    local lines = HN.tryOnce("social." .. what, HN.Social[what], RT.bodies[rec.id], rec, RT.walkState(rec.id))
    if lines == nil then return end
    for i = 1, #lines - 1 do HN.log(lines[i]) end
    RT.say(player, lines[#lines])
end

-- The people a test made are taken out again, body, record and all.
function RT.dropPeople(ids)
    for i = 1, #ids do
        local id = ids[i]
        if Store.get(id) ~= nil then
            parkBody(id, nil)
            Store.remove(id)
            RT.walk[id] = nil
            Skills.forget(id)
            Needs.forget(id)
            RT.retryAt[id], RT.backoff[id] = nil, nil
        end
    end
end

-- Day test (v0.2.104, living-plan.md L9; one press; near houses, Invisible and god mode on).
-- RT.DAY_N new people are made round you and live RT.DAY_H game hours on fast forward, with
-- nobody telling them anything. Every ten game minutes it looks at each: how hungry and thirsty,
-- asleep or not, in their home at night or not. It counts what the console says happened
-- (RT.DAY_COUNT) and measures the mod's work, as the Stress test does.
--  * FAIL: a Lua error, a background job switched off, someone dead of hunger or thirst, or at
--    the last level of either at the end, somebody Ridiculously Tired for two hours who never slept, or fewer
--    than half of those alive who ate, or drank. (One of them may well find no food, or need
--    little sleep: that is people. Half of them is us.)
--  * PASS otherwise, with the numbers.
-- Everyone it made is taken out again and the speed set back. Call rate: on command only.
RT.DAY_N, RT.DAY_H, RT.DAY_SPEED = 12, 25, 20
RT.DAY_COUNT = { { "meals", " eats " }, { "drinks", " drinks " }, { "things taken", " packs " }, { "homes chosen", " their home" }, { "came home", "heads home" }, { "lay down to sleep", " to sleep" }, { "rested", "wakes up rested" },
    { "ill", " is ill" }, { "stuck", " is stuck" }, { "could not get there", "can't get to" }, { "could not get home", "can't get home" }, { "gave a room up", "can't get into" }, { "found nothing about", " nearby; will look again" }, { "deaths", " dies " }, { "greetings", " says hello" }, { "talks among them", " talks to " }, { "went to see somebody", " company" }, { "fell out", " faces " }, { "moved in with somebody", " moves in with " }, { "switched off", "disabled for this session" } }
function RT.daySpeed(n)
    UIManager.getSpeedControls():SetCurrentGameSpeed(n == 1 and 1 or 3)
    getGameTime():setMultiplier(n)
end
function RT.dayEnd()
    local c = more.day
    more.day, HN.countHook, RT.inPlay = nil, nil, nil
    RT.daySpeed(1)
    local busy = RT.stressRead(c.mark)
    local errs, bad, off = getLuaDebuggerErrorCount() - c.errs, nil, 0
    local report = RT.schedReport()
    for i = 2, #report do if string.find(report[i], "| OFF after", 1, true) ~= nil then off = off + 1 end end
    local alive, homes, slept, fed, wet = 0, 0, 0, 0, 0
    for i = 1, #c.ids do
        local rec, p = Store.get(c.ids[i]), c.p[c.ids[i]]
        local why = nil
        if rec ~= nil then
            alive = alive + 1
            if rec.home ~= nil then homes = homes + 1 end
            if p.home > 0 then slept = slept + 1 end
            local h, t = Needs.level(rec, "hunger"), Needs.level(rec, "thirst")
            if h >= 4 or t >= 4 then why = "ends the day " .. (t >= 4 and "dying of thirst" or "starving")
            elseif p.slept == 0 and p.f >= 12 then why = "was dead tired and never slept" end
            if p.ate > 0 then fed = fed + 1 end
            if p.drank > 0 then wet = wet + 1 end
        elseif p.why ~= nil and (string.find(p.why, "of hunger", 1, true) ~= nil or string.find(p.why, "of thirst", 1, true) ~= nil) then
            why = "died " .. p.why
        end
        HN.log("DAY TEST: " .. p.name .. ": ate " .. p.ate .. ", drank " .. p.drank .. ", slept " .. HN.round(p.slept / 6) .. " h (" .. HN.round(p.home / 6) .. " at home), worst hunger " .. p.h .. " and thirst " .. p.t ..
            (rec ~= nil and ", carries " .. Carry.tenths(Carry.load(rec)) .. " kg" .. (rec.home ~= nil and ", home at " .. rec.home.x .. "," .. rec.home.y or ", no home") or ", " .. tostring(p.why or "gone")))
        if why ~= nil then bad = bad or p.name .. " " .. why end
    end
    if bad == nil and alive > 0 and math.min(fed, wet) * 2 < alive then bad = "only " .. fed .. " ate and " .. wet .. " drank" end
    local list = {}
    for i = 1, #RT.DAY_COUNT do list[i] = RT.DAY_COUNT[i][1] .. " " .. c.n[i] end
    HN.log("DAY TEST: " .. table.concat(list, ", "))
    RT.dropPeople(c.ids)
    local tail = ": " .. alive .. " of " .. #c.ids .. " people alive after " .. RT.DAY_H .. " hours, " .. homes .. " with a home, " .. slept .. " slept in it, at " .. HN.round(RT.DAY_H * 3600 / math.max(1, (getTimestampMs() - c.mark.t) / 1000) / 24) .. " times normal speed (one-hour days); " .. busy
    if errs > 0 then return RT.say(c.player, "DAY TEST FAIL: " .. errs .. " Lua error(s) meanwhile" .. tail) end
    if off > 0 then return RT.say(c.player, "DAY TEST FAIL: " .. off .. " background job(s) switched off" .. tail) end
    if bad ~= nil then return RT.say(c.player, "DAY TEST FAIL: " .. bad .. tail) end
    return RT.say(c.player, "DAY TEST PASS" .. tail)
end
function RT.dayWatch()
    local c = more.day
    if c == nil then return end
    local now = Needs.now()
    if now >= c.nextAt then
        c.nextAt = c.nextAt + 10
        local night = Goals.isNight()
        for i = 1, #c.ids do
            local rec, p = Store.get(c.ids[i]), c.p[c.ids[i]]
            if rec ~= nil then
                p.h, p.t = math.max(p.h, Needs.level(rec, "hunger")), math.max(p.t, Needs.level(rec, "thirst"))
                if Needs.level(rec, "fatigue") >= 4 then p.f = p.f + 1 end -- (ten minutes more dead on their feet)
                if Needs.asleep(rec) then
                    p.slept = p.slept + 1
                    if rec.home ~= nil and (RT.bodies[rec.id] ~= nil and HN.Home.inside(rec, RT.bodies[rec.id]) or RT.bodies[rec.id] == nil and Paper.atHome(rec)) then p.home = p.home + 1 end
                end
            end
        end
        if c.night ~= night then
            c.night = night
            HN.log("DAY TEST: " .. (night and "night falls" or "it is day"))
        end
    end
    if getGameTime():getTrueMultiplier() < RT.DAY_SPEED then RT.daySpeed(RT.DAY_SPEED) end -- (the game drops out of fast forward by itself)
    if now >= c.till then return RT.dayEnd() end
    RT.after(5, RT.dayWatch)
end
function RT.dayTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then return RT.say(player, "Day test: a test is already running") end
    if RT.settling() then return RT.say(player, "Day test NOT RUN: the world is still settling. Try again in a few seconds") end
    local c = { player = player, ids = {}, p = {}, n = {}, byName = {}, errs = getLuaDebuggerErrorCount() }
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    for _ = 1, RT.DAY_N do
        local sq = Body.findFreeSquare(x, y, z, 4, 25)
        local rec = sq ~= nil and RT.newPerson(sq) or nil
        if rec ~= nil then
            local p = { name = Store.fullName(rec), ate = 0, drank = 0, slept = 0, home = 0, h = 0, t = 0, f = 0 }
            c.ids[#c.ids + 1], c.p[rec.id], c.byName[p.name] = rec.id, p, p
        end
    end
    if #c.ids == 0 then return RT.say(player, "Day test NOT RUN: no free ground about") end
    for i = 1, #RT.DAY_COUNT do c.n[i] = 0 end
    HN.countHook = function(msg)
        for i = 1, #RT.DAY_COUNT do
            if string.find(msg, RT.DAY_COUNT[i][2], 1, true) ~= nil then c.n[i] = c.n[i] + 1 end
        end
        for name, p in pairs(c.byName) do
            if string.sub(msg, 1, #name) == name then
                if string.find(msg, " eats ", 1, true) ~= nil then p.ate = p.ate + 1 end
                if string.find(msg, "drinks", 1, true) ~= nil then p.drank = p.drank + 1 end
                local d = string.find(msg, " dies ", 1, true)
                if d ~= nil then p.why = string.sub(msg, d + 6) end
            end
        end
    end
    local now = Needs.now()
    c.till, c.nextAt, c.night = now + RT.DAY_H * 60, now + 10, Goals.isNight()
    more.day, RT.inPlay = c, true -- (v0.2.107)
    Sched.cWorst = 0
    c.mark = RT.stressMark()
    RT.say(player, "Day test: " .. #c.ids .. " people live " .. RT.DAY_H .. " hours on fast forward; the answer comes in a few minutes")
    RT.daySpeed(RT.DAY_SPEED)
    RT.after(5, RT.dayWatch)
end

-- Stress test (v0.2.88; one press; Invisible on and god mode on, or the crowd comes for
-- you). What the mod costs with a crowd about, in ms, never in frames a second (v0.3.44,
-- Joe: "zoom affects fps, dont use fps as a measure"). Stand still and leave the zoom alone.
-- Three readings at the same spot: RT.STRESS_CALM_S s as things stand; then with
-- RT.STRESS_PEOPLE new survivors 3 to 14 tiles off and RT.STRESS_ZOMBIES zombies 14 to 24
-- tiles off, RT.STRESS_S s; then, with all of them taken away again, as long as the first.
-- RT.STRESS_WAIT_S s go by before each, so that making and taking away is in none of them.
-- The game's limit on the frame rate is lifted meanwhile (it would hide what fits under it), and
-- put back.
--  * Our work: ms a frame on average, the worst frame, how many frames had no room left, and how
--    late work was at most (it waits a frame, or more).
--  * The game's: how long a whole frame took. With the people less without them is what they cost
--    in all, ours and the game's (it draws them and moves them).
--  * Spikes: how many whole frames took 5, 16, 50, 200 ms or more, and what was behind those of 16 and
--    more: a job of ours by name, or "not ours". With the people and without them, for a minute each.
--  * FAIL: a Lua error counted by the game meanwhile, or a background job switched off. NOT RUN: the
--    zoom changed on the way.
--  * PASS otherwise, with the numbers: whether they are good enough is for a person.
-- Call rate: on command only; a few timers; it reads the scheduler's running totals and
-- adds nothing to any frame.
-- Game calls (javap, 42.23): getPerformance() -> PerformanceSettings.isFramerateUncapped() /
-- setFramerateUncapped(boolean); Core.getZoom(int).
RT.STRESS_PEOPLE, RT.STRESS_ZOMBIES, RT.STRESS_CALM_S, RT.STRESS_S, RT.STRESS_WAIT_S = 20, 40, 30, 60, 6
function RT.stressMark()
    Sched.cWorst, Sched.cLate = 0, 0
    Sched:probeStart()
    return { t = getTimestampMs(), f = Sched:frameNo(), w = Sched.cWork, o = Sched.cOver }
end
-- What went on since that mark, how long a frame took (ms), and the spikes (HN_Sched, probeStop).
function RT.stressRead(m)
    local ms, frames = getTimestampMs() - m.t, Sched:frameNo() - m.f
    if ms <= 0 then ms = 1 end
    if frames < 1 then frames = 1 end
    local ms2 = Sched.Class.ms2
    local p, spikes = Sched:probeStop()
    return "our work " .. ms2((Sched.cWork - m.w) / frames) .. " ms a frame (" .. HN.round((Sched.cWork - m.w) / ms * 10000) / 10 .. " ms a second), worst frame " ..
        HN.round(Sched.cWorst * 10) / 10 .. " ms, " .. (Sched.cOver - m.o) .. " of " .. frames .. " frames had no room left, at most " .. HN.round(Sched.cLate) ..
        " ms late; a whole frame took " .. ms2(ms / frames) .. " ms; " .. spikes, ms / frames, p,
        { work = (Sched.cWork - m.w) / frames, worst = Sched.cWorst, full = Sched.cOver - m.o, frames = frames, late = Sched.cLate }
end
local function stressCap(c, back)
    HN.tryOnce("rt.stressCap", function()
        local p = getPerformance()
        if back then p:setFramerateUncapped(c.uncapped) else c.uncapped = p:isFramerateUncapped() == true p:setFramerateUncapped(true) end
    end)
end
function RT.stressEnd() -- the third reading is done
    local c = more.stress
    if c == nil then return end
    more.stress, RT.inPlay = nil, nil
    local after, msAfter, pAfter = RT.stressRead(c.mark)
    stressCap(c, true)
    local errs = getLuaDebuggerErrorCount() - c.errs
    local without = (c.msCalm + msAfter) / 2
    local ms2 = Sched.Class.ms2
    local d = c.msBusy - without
    HN.log("STRESS TEST: before: " .. c.calm)
    HN.log("STRESS TEST: with them: " .. c.busy)
    HN.log("STRESS TEST: after: " .. after)
    local detail = ": " .. #c.ids .. " more survivors and " .. c.zombies .. " zombies cost " .. (d < 0 and "-" or "") .. ms2(math.abs(d)) .. " ms a frame in all (" ..
        ms2(c.msBusy) .. " with them, " .. ms2(c.msCalm) .. " before, " .. ms2(msAfter) .. " after); frames of " .. Sched.Class.BIG_MS .. " ms or more: " .. (c.pBusy.ours + c.pBusy.game) .. " with them (" .. c.pBusy.ours .. " ours), " ..
        (c.pCalm.ours + c.pCalm.game + pAfter.ours + pAfter.game) .. " without (" .. (c.pCalm.ours + pAfter.ours) .. " ours); " .. c.busy .. "; " .. c.alive .. " of " .. #c.ids .. " still stood at the end; zoom " .. c.zoom
    if errs > 0 then
        RT.say(c.player, "STRESS TEST FAIL: " .. errs .. " Lua error(s) meanwhile" .. detail)
    elseif #c.off > 0 then
        RT.say(c.player, "STRESS TEST FAIL: " .. #c.off .. " background job(s) switched off (" .. c.off[1] .. ")" .. detail)
    elseif getCore():getZoom(0) ~= c.zoom then
        RT.say(c.player, "STRESS TEST NOT RUN: the zoom changed on the way, so the readings can't be compared" .. detail)
    else
        RT.say(c.player, "STRESS TEST PASS" .. detail)
    end
end
function RT.stressGone() -- the second reading is done: away with them
    local c = more.stress
    if c == nil then return end
    c.busy, c.msBusy, c.pBusy = RT.stressRead(c.mark)
    c.alive, c.off = 0, {}
    for i = 1, #c.ids do
        local b = RT.bodies[c.ids[i]]
        if b ~= nil and Body.isAlive(b) then c.alive = c.alive + 1 end
    end
    local lines = RT.schedReport()
    for i = 2, #lines do
        if string.find(lines[i], "| OFF after", 1, true) ~= nil then c.off[#c.off + 1] = lines[i] end
    end
    local nz = removeZombies(c.made)
    RT.dropPeople(c.ids)
    HN.log("STRESS TEST: removed " .. tostring(nz) .. " test zombie(s) and " .. #c.ids .. " test survivor(s)")
    RT.after(RT.STRESS_WAIT_S, function()
        if more.stress ~= c then return end
        c.mark = RT.stressMark()
        RT.after(RT.STRESS_CALM_S, RT.stressEnd)
    end)
end
function RT.stressFill() -- the first reading is done: here they come
    local c = more.stress
    if c == nil then return end
    c.calm, c.msCalm, c.pCalm = RT.stressRead(c.mark)
    local player = c.player
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    for _ = 1, RT.STRESS_PEOPLE do
        local sq = Body.findFreeSquare(x, y, z, 3, 14)
        if sq ~= nil then
            local rec = RT.newPerson(sq)
            if rec ~= nil then c.ids[#c.ids + 1] = rec.id end
        end
    end
    for _ = 1, RT.STRESS_ZOMBIES do
        local sq = Body.findFreeSquare(x, y, z, 14, 24)
        if sq ~= nil then
            local zom = HN.tryOnce("rt.stressZombie", function() return createZombie(sq:getX() + 0.5, sq:getY() + 0.5, z, nil, 0, IsoDirections.S) end)
            if zom ~= nil then c.made[#c.made + 1] = zom end
        end
    end
    c.zombies = #c.made
    HN.log("STRESS TEST: made " .. #c.ids .. " survivors and " .. c.zombies .. " zombies; measuring for " .. RT.STRESS_S .. " s")
    RT.after(RT.STRESS_WAIT_S, function()
        if more.stress ~= c then return end
        c.mark = RT.stressMark()
        RT.after(RT.STRESS_S, RT.stressGone)
    end)
end
function RT.stressTest(player)
    if not needActive() then return end
    player = player or getSpecificPlayer(0)
    if player == nil then return end
    if testBusy() then
        RT.say(player, "Stress test: a test is already running")
        return
    end
    if RT.settling() then
        RT.say(player, "Stress test NOT RUN: the world is still settling. Try again in a few seconds")
        return
    end
    RT.inPlay = true -- (v0.2.107: people take notice of each other as in play)
    local c = { player = player, ids = {}, made = {}, zombies = 0, errs = getLuaDebuggerErrorCount(), zoom = getCore():getZoom(0) }
    more.stress = c
    stressCap(c, false)
    RT.say(player, "Stress test: stand still and leave the zoom alone for two and a half minutes. " .. RT.STRESS_PEOPLE .. " survivors and " .. RT.STRESS_ZOMBIES ..
        " zombies come and go; the answer shows over your head")
    RT.after(RT.STRESS_WAIT_S, function()
        if more.stress ~= c then return end
        c.mark = RT.stressMark()
        RT.after(RT.STRESS_CALM_S, RT.stressFill)
    end)
end

HN.spawn = function() return RT.spawnNear(getSpecificPlayer(0)) end
HN.list = RT.list
-- Movement log switch and probe (pathfinding Stage 0, see HN_Move.lua)
HN.moveLog = function(on)
    Move.set(on)
    local how = "off"
    if Move.detail then how = "on, with detail lines" elseif Move.on then how = "on" end
    HN.log("movement log " .. how)
end
HN.moveProbe = function() Move.probe(RT.bodies) end
-- Room-and-door map of the building you stand in (route-map-proposal.md, step 1)
HN.routeMap = function()
    local p = getSpecificPlayer(0)
    if p ~= nil then RouteMap.describe(p:getX(), p:getY(), p:getZ()) end
end
HN.walkTo = function(x, y, z) RT.walkTo(x, y, z or 0, getSpecificPlayer(0)) end
HN.removeAll = RT.removeAll
HN.overFence = function() RT.routeTest("fence", getSpecificPlayer(0)) end
HN.throughWindow = function() RT.routeTest("window", getSpecificPlayer(0)) end
HN.takeStairs = function() RT.routeTest("stairs", getSpecificPlayer(0)) end
HN.fleeTest = function() RT.fleeTest(getSpecificPlayer(0)) end
HN.escapeTest = function() RT.escapeTest(getSpecificPlayer(0)) end

-- (v0.1.98, Joe's pick "never in someone's face") Is a person right behind this
-- survivor, about to come through the door whose near side is (nx, ny)? You, if they
-- have seen you in the last few seconds, or another survivor, within Walk.BEHIND_R of
-- that square and nearer it than the survivor is. Once per door they go through: a
-- few reads per survivor with a body.
RT.BEHIND_SEEN_MS = 3000
Walk.someoneBehind = function(body, rec, st, nx, ny, z)
    local r2 = Walk.BEHIND_R * Walk.BEHIND_R
    local bx, by = body:getX(), body:getY()
    local cx, cy = nx + 0.5, ny + 0.5
    local p = getSpecificPlayer(0)
    if p ~= nil and math.floor(p:getZ()) == z and st.seenAt ~= nil and HN.now() - st.seenAt <= RT.BEHIND_SEEN_MS then
        local d2 = HN.dist2(p:getX(), p:getY(), cx, cy)
        if d2 <= r2 and d2 < HN.dist2(p:getX(), p:getY(), bx, by) then return true end
    end
    for id, other in pairs(RT.bodies) do
        if id ~= rec.id and other ~= body and math.floor(other:getZ()) == z then
            local d2 = HN.dist2(other:getX(), other:getY(), cx, cy)
            if d2 <= r2 and d2 < HN.dist2(other:getX(), other:getY(), bx, by) then return true end
        end
    end
    return false
end
HN.hideTest = function() RT.hideTest(getSpecificPlayer(0)) end
HN.allyTest = function() RT.allyTest(getSpecificPlayer(0)) end
HN.creepTest = function() RT.creepTest(getSpecificPlayer(0)) end
HN.stayTest = function() RT.stayTest(getSpecificPlayer(0)) end
HN.backTest = function() RT.backTest(getSpecificPlayer(0)) end
HN.outTest = function() RT.outTest(getSpecificPlayer(0)) end
HN.hitTest = function() RT.hitTest(getSpecificPlayer(0)) end
HN.shoveTest = function() RT.shoveTest(getSpecificPlayer(0)) end
HN.carryTest = function() RT.carryTest(getSpecificPlayer(0)) end
HN.biteTest = function() RT.biteTest(getSpecificPlayer(0)) end
HN.downTest = function() RT.downTest(getSpecificPlayer(0)) end -- (v0.2.22)
HN.turnTest = function() RT.turnTest(getSpecificPlayer(0)) end
HN.bandageTest = function() RT.bandageTest(getSpecificPlayer(0)) end
HN.weaponTest = function() RT.weaponTest(getSpecificPlayer(0)) end
HN.standTest = function() RT.standTest(getSpecificPlayer(0)) end
HN.crowdTest = function() RT.crowdTest(getSpecificPlayer(0)) end
HN.alarmTest = function() RT.alarmTest(getSpecificPlayer(0)) end
HN.pressureTest = function() RT.pressureTest(getSpecificPlayer(0)) end
HN.backstepTest = function() RT.backstepTest(getSpecificPlayer(0)) end
HN.stompTest = function() RT.stompTest(getSpecificPlayer(0)) end -- (v0.2.17)
HN.kiteTest = function() RT.kiteTest(getSpecificPlayer(0)) end -- (v0.2.20)
HN.wallTest = function() RT.wallTest(getSpecificPlayer(0)) end
HN.gapTest = function() RT.gapTest(getSpecificPlayer(0)) end -- (v0.2.26)
HN.carryList = function() RT.carryList(getSpecificPlayer(0)) end
-- Goals: HumanNature.drinkTest() makes the nearest survivor Thirsty and watches them
-- find a drink; HumanNature.goalsTest() runs the goals self-test.
HN.drinkTest = function() RT.drinkTest(getSpecificPlayer(0)) end
HN.eatTest = function() RT.eatTest(getSpecificPlayer(0)) end
HN.sleepTest = function() RT.sleepTest(getSpecificPlayer(0)) end
HN.floorTest = function() RT.floorTest(getSpecificPlayer(0)) end
HN.starveTest = function() RT.starveTest(getSpecificPlayer(0)) end
HN.packTest = function() RT.packTest(getSpecificPlayer(0)) end
HN.goalsTest = function() RT.goalsTest(getSpecificPlayer(0)) end
HN.sightCheck = function() RT.sightTest(getSpecificPlayer(0)) end
HN.sightTest = function() RT.sightSelfTest(getSpecificPlayer(0)) end
HN.zombieTest = function() RT.zombieSelfTest(getSpecificPlayer(0)) end
HN.chaseTest = function() RT.chaseTest(getSpecificPlayer(0)) end
HN.noiseTest = function() RT.noiseTest(getSpecificPlayer(0)) end
HN.hearTest = function() RT.hearSelfTest(getSpecificPlayer(0)) end
HN.cough = function(kind) RT.coughTest(getSpecificPlayer(0), kind) end
HN.zombieAt = function(x, y, z) RT.zombieHere(x, y, z, getSpecificPlayer(0)) end
-- Skills: HumanNature.skills() lists the nearest survivor's; HumanNature.skillUp("Woodwork")
-- or skillUp("Carpentry") gives them one level more.
HN.skills = function() RT.skillsList(getSpecificPlayer(0)) end
HN.skillUp = function(key) return RT.skillUp(key, getSpecificPlayer(0)) end
-- Learning: HumanNature.xp100(true/false) speeds XP up 100 times for testing;
-- HumanNature.learnTest() runs the learning self-test on the nearest survivor.
HN.xp100 = function(on) return Learn.setFast(on ~= false) end
HN.learnTest = function() RT.learnTest(getSpecificPlayer(0)) end
-- HumanNature.senseTest(): the ears and eyes self-test on the nearest survivor.
HN.senseTest = function() RT.senseTest(getSpecificPlayer(0)) end
-- Needs: HumanNature.needUp("hunger" / "thirst" / "fatigue") raises one moodle level
-- for the nearest survivor; HumanNature.needsTest() runs the needs self-test.
HN.needUp = function(kind) return RT.needUp(kind, getSpecificPlayer(0)) end
HN.needsTest = function() RT.needsTest(getSpecificPlayer(0)) end
-- Panic: HumanNature.frighten() sets the nearest survivor's panic to 65 (Frightened);
-- HumanNature.panicTest() runs the panic self-test.
HN.frighten = function() return RT.frighten(getSpecificPlayer(0)) end
HN.panicTest = function() RT.panicTest(getSpecificPlayer(0)) end
-- Breath: HumanNature.winded() sets the nearest survivor's breath to 20 (Excessive
-- Exertion); HumanNature.breathTest() runs the breath self-test.
HN.winded = function() return RT.winded(getSpecificPlayer(0)) end
HN.breathTest = function() RT.breathTest(getSpecificPlayer(0)) end
-- (v0.1.127) Health: HumanNature.body() lists the nearest survivor's 17 parts;
-- HumanNature.trip() trips them (the fall and the injury roll);
-- HumanNature.healthTest() runs the health self-test.
HN.body = function() return RT.bodyParts(getSpecificPlayer(0)) end
HN.trip = function() return RT.trip(getSpecificPlayer(0)) end
HN.healthTest = function() RT.healthTest(getSpecificPlayer(0)) end
-- HumanNature.whoTest(): draws 100 scratch people and checks each set of traits.
HN.whoTest = function() RT.whoTest(getSpecificPlayer(0)) end
HN.voiceTest = function() RT.voiceTest(getSpecificPlayer(0)) end
-- Scheduler: HumanNature.schedTest() runs its self-test; HumanNature.jobs() prints
-- every background job's rate and timings; HumanNature.budget(ms) sets the budget.
HN.schedTest = function() return RT.schedTest(getSpecificPlayer(0)) end
HN.jobs = function() RT.schedReport() end
HN.budget = function(ms)
    if type(ms) == "number" and ms >= 1 then Sched.budgetMs = ms end
    HN.log("background work budget: " .. Sched.budgetMs .. " ms a frame")
end

print(HN.TAG .. " loaded v" .. HN.VERSION)

return RT
