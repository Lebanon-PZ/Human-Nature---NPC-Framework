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
-- v0.1.64, quiet feet (needs-progression-plan.md stage 4): a survivor's footstep
-- noise follows the game's own sum for a player (IsoGameCharacter.DoFootstepSound
-- and its getLightfootMod, getNimbleMod, getSneakSpotMod, 42.23 jar). RADIUS holds
-- the distances at level 0 with no traits; Sound.stepShare is the share of that for
-- this survivor:
--    Lightfooted level 0 0.99, 1 0.9, 2 0.79, 3 0.71, 4 0.65, 5 0.59, 6 0.52,
--      7 0.45, 8 0.37, 9 0.3, 10 0.2 (taken as a share of the 0.99 at level 0)
--    Graceful x0.6, Clumsy x1.2
--    Nimble: x (2 - the Nimble share: 1 at level 0, 1.1 .. 1.5 at 1 .. 10)
--    creeping: x the Sneaking share (0.95 .. 0.4, as a share of the 0.95 at level 0)
--  The radius is rounded up, as the game does, and a creeping survivor's noise is
--  never under 1 tile. Left out: shoes (survivors keep theirs on), and the game's
--  roll that sends a sneaking footstep's noise only on some steps (ours is sent at
--  most every 2 s already). Call rate: inside the footstep check (every 2 s per
--  moving survivor): 3 table reads and a short trait loop.
--
-- v0.1.40, stage 3: survivors hear the game's noise.
--  * The game fires OnWorldSound(x, y, z, radius, volume, source) for every noise it
--    makes, at that moment (WorldSound.init in the 42.23 jar): a player's footsteps,
--    shots, shouts, hits, building, alarms, engines, zombies banging on doors, and
--    the noises we make above. One listener writes each into a short shared list of
--    8 reused slots: place, how far it carries, how loud, when, and who made it (a
--    player, a survivor, a thing, a zombie). A noise from the same maker, within 3
--    tiles of one written in the last second, refreshes that slot: a running player
--    or an engine is one note, not twenty.
--  * Which noises are ours: Sound.make marks the moment it calls the game (the
--    event fires inside that call), so the listener knows the maker.
--  * Each survivor reads the list on the pass they already have once a second. The
--    list carries a counter that goes up with every note; a survivor keeps the
--    number they last read. Same number = nothing new = one compare, done.
--  * Heard = inside how far the noise carries for a person: the noise's radius
--    x 1.5 (Sound.EARS). Joe's call, v0.1.41: the same rules as a zombie, sneaking
--    and walking included, but people hear better than the dead. A zombie with
--    Normal hearing gets x 1 and one with Pinpoint x 3; a person sits between. So a
--    walking player (7) is heard at about 10 tiles, a sneaking one (1 to 3, and the
--    game only makes that noise on some steps) at 1 to 4, a shout (30) at 45. A
--    floor counts as 3 tiles. Then the game's wall rule: the
--    distance share (d2 / r2) x 1.2 when noise and listener are in different rooms,
--    x 1.4 more when one of them is outdoors, and it must stay under 1
--    (WorldSoundManager.getSoundAttract). The rooms are only looked up for a noise
--    near the edge of its reach: closer than that it is heard whatever the walls.
--  * Of several new noises the one that matters most wins: volume x (1 - share),
--    the game's own measure for zombies.
--  * What they do (stage 3): remember roughly where it was (the miss grows with
--    distance, up to a quarter of it), and, if they are standing about, turn toward
--    it and look at once. A walking or fleeing survivor keeps going. Going to look
--    for the cause belongs to the later brain work.
--  * Not heard: their own noise; a thing's noise within 2 tiles (the window they
--    just smashed). No noise is too quiet to be written down (v0.1.40 dropped
--    those under 3 tiles; v0.1.41 doesn't).
--
-- v0.1.42, stage 4: survivors hear zombies, tell sounds apart, and judge distance
-- through walls. This is the baseline; a survivor's traits will change the numbers
-- later, through Sound.nerve and Sound.dull and nowhere else.
--  * What a sound tells them (Sound.STEPS, ZOMBIE, PERSON, THING):
--      footsteps: someone is there, a person or a zombie, they can't tell
--      a growl, or banging on a door: a zombie, for sure
--      a voice, a shout, a shot: a person, for sure
--      glass, an alarm, an engine: something happened
--    From the game's noise event: a player's noise that carries under 20 tiles is
--    footsteps (they don't know it is a person until they look), 20 and over is a
--    person; a survivor's shout is a person; a zombie's noise is banging (the game
--    makes it at 20 tiles when a zombie thumps a door, IsoDoor.Thump). Other
--    survivors' footsteps are not written down at all for now: a group would keep
--    turning to look at each other until survivors can recognise each other.
--  * Zombies themselves make no game noise by groaning or shuffling, so those come
--    from the zombie list HN_Flee already scanned (all in felt distance, see below):
--      a growl carries 8 tiles. Any zombie growls only now and then: 35 looks in
--        100, moving or standing, so one standing still can go unnoticed a while.
--      a moving zombie's footsteps carry 6 tiles, and are always heard.
--      a moving zombie within 4 tiles is known for a zombie by its shuffle alone.
--    (v0.1.42 to v0.1.46 had the growl at 4 tiles. Joe's test: a zombie standing
--    idle behind a wall, growling, was never heard; through a wall 4 felt tiles is
--    under 3 real ones. v0.1.47: 8.) A zombie they already know of by sight is not
--    listened for: sound never beats sight.
--  * Felt distance: a wall makes a sound duller, so it seems further off and less
--    urgent. Real distance x 1 with nothing between (same room, or both outdoors),
--    x 1.5 through one wall (next room, or indoors to outdoors), x 2 through two
--    (different buildings), plus 3 tiles per floor. Counting the real walls on the
--    line would cost a game call per tile; the rooms and buildings both stand in
--    are 2 to 4 lookups, and tell none, one or two walls apart. Every reaction and
--    console line uses the felt distance, and the spot is known less exactly the
--    further it feels.
--  * A crowd: 5 or more unseen zombies within earshot feel half as far, and are
--    known for zombies whatever was heard.
--  * Dull ears (Sound.dull): rain and fog by the game's own sum for zombies
--    (1 - rain x 0.33 - fog x 0.1, IsoGameCharacter.getWeatherHearingMultiplier),
--    and half while they run or sprint (their own feet).
--  * What they do (Sound.react), the baseline of an ordinary careful person:
--      fleeing zombies they can see: nothing. The sight rules own them.
--      any sound, standing about: turn toward it and look at once.
--      a zombie for sure, on their floor, nothing solid between, felt within 4
--        tiles: walk about 5 tiles away from it, at most every 4 s. Never faster
--        than a walk: running is loud. Walking away makes a little noise too,
--        which may bring the zombie after them; that is accepted.
--      the same but getting closer (v0.1.50): they go already at 8 tiles. "Closer"
--        = it now feels 1.5 tiles nearer than the furthest it sounded in the last
--        few seconds. A sound that stays put is watched, not fled.
--      behind a wall, or on another floor (v0.1.50): they turn and keep still,
--        however close. Walking makes noise and it can't come through a wall.
--      banging within 10 tiles while they are indoors (v0.1.50): it is on their
--        building and knows they are there. They go, wall or not; the walk code
--        picks the way out.
--      in the middle of smashing a window: they finish the swing first.
--    When nothing has sounded close for 10 s they go back to what they were doing.
--    A heard zombie's spot is kept for 20 s (st.hzX, hzY, hzZ, hzAt, hzFelt).
--
-- v0.1.52, Joe's calls on the gaps the review left (2026-12-18):
--  * A quiet walk. A survivor walking away from a sound, or going on past a zombie
--    they know is near, creeps: the player's own sneak walk (Body.setQuiet,
--    HN_HumanSneak.xml), no footstep sound, and footstep noise of 2 tiles (1
--    indoors) where a walk makes 7. Running or sprinting ends it at once.
--  * Not walking into one they know of. A walking survivor who hears a sure zombie
--    that feels within 8 tiles and lies on their way (within 60 degrees of the line
--    to where they are going, and not beyond it) stops where they are. Only one
--    they KNOW is there: a zombie that made no sound can still be walked into.
--    When it has been quiet 10 s they go on. If it keeps sounding, after 30 s they
--    go on anyway, creeping, and are not stopped again for a minute.
--  * Gunfire and shouting (a person for sure), the baseline until traits: standing,
--    they turn and look and remember the spot (st.hpX, hpY, hpZ, hpAt). Walking
--    toward it, within 20 felt tiles: they stop and wait as above, then go on (not
--    creeping). They never go toward it on purpose. Sound.wary is the hook.
--  * A new order (Sound.newOrder) wipes what they were going back to. Before, a
--    survivor who stepped aside for a sound and was then sent somewhere new went
--    back to the OLD place once it was quiet.
--  * Outdoor walls and fences. Rooms can't tell a wall between two outdoor spots,
--    so for a zombie with no room wall between, one line check (the same one sight
--    uses) asks if something solid stands between: if so the sound feels 1.2 times
--    as far, and they keep still as behind any wall. A fence you can see through
--    blocks no line, so it muffles nothing: it depends on the fence. At most 3 line
--    checks per survivor per listen.
--  * A crowd is a rough idea, not a count: "several zombies" (5 or more), "many"
--    (10 or more). Zombies behind walls are part of the impression.
--  * Faint sounds. Past the distance a sound is heard clearly, up to 1.5 times as
--    far, it is barely heard: half the time, as "something faint", with twice the
--    miss on where. They turn toward it; it never makes them walk away or stop.
--
-- v0.1.54, coughs and sneezes (Joe's call: zombies hear them, as loud as a player's):
--  * Now and then a survivor coughs or sneezes, as anyone does. The noise is the
--    game's own for a player: a cough carries 35 tiles (loudness 40), a sneeze 20
--    (25). Zombies in reach come; other survivors hear a person. A player only
--    coughs when sick or a smoker; a survivor's baseline is rare instead: one roll a
--    minute, 2 in 100, so about once in 50 minutes each. Sound.coughChance is the
--    hook for traits and sickness.
--  * Creeping (they know a zombie is near), they cough into their sleeve: the
--    game's muffled cough, 20 tiles.
--  * The player hears it: the game's male or female cough or sneeze, played from
--    the body. No animation (a zombie body has none for it).
--
-- v0.2.23, Joe: "remove the whole turn to noise thing, as that was more of a debug
-- thing. If we should keep it, keep it". Kept only where a careful person would really
-- look round (Sound.turnTo): a zombie for sure, or footsteps, a voice or a noise that
-- feels within Sound.TURN_R tiles. No longer for something faint, an animal, or
-- anything far off (those are still heard and remembered), and never while they stand
-- their ground: it turned them away from the zombie they were fighting.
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
--  * Sound.cough: once per watchdog pass per survivor; one compare until a roll is
--    due (once a minute), then one roll. A cough itself: about 4 engine calls, about
--    once in 50 minutes per survivor. Not while a test holds them.
--  * The listener: whenever the game makes a noise, which can be several times a
--    second (it can't be slower: the event is the only time the noise is told). So
--    it is small: with no survivor body out, one compare. Otherwise at most 2
--    engine calls (who made it), one clock read, and plain math over 8 slots.
--  * Sound.hear: once per watchdog pass per survivor with a body. Nothing new: one
--    compare. Something new: 3 engine calls (where am I) and plain math over 8
--    slots; up to 5 more (two room lookups) only for a noise near the edge of its
--    reach; 1 to turn.
--  * Sound.zombies (hearing zombies nearby): once per watchdog pass per survivor;
--    their own timer lets the real work run every 2 s, every second once something
--    was heard (a zombie covers about a tile a second). Not at all while they flee,
--    except (v0.1.103) while they hide: someone hiding listens.
--    Plain math over the zombie list first; then, only for the nearest 3 unseen
--    zombies within 8 tiles, 3 to 6 engine calls each (which room, which building,
--    is it moving). So at most about 20 calls per survivor per look, and none when
--    no unseen zombie is that close.
--    Since v0.1.52 one more per zombie with no room wall between: a line check.
--  * Weather for the ears: read once every 10 s for everyone (3 engine calls).
--  * Noise test: nothing unless one is running. While it runs: one compare per
--    pass, and at the end about 3 engine calls per counted zombie (40 at most).
--  * No allocation after load.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"

local Sound = {}
HN.Sound = Sound

-- How far each kind of noise carries, in tiles, outdoors. Volume is the same number
-- (the game does the same for a player's footsteps and shout).
Sound.RADIUS = { walk = 7, run = 11, sprint = 14, shout = 30, sneak = 2,
                 cough = 35, sneeze = 20, muffled = 20 }
-- How loud, where it is not the same number: a cough, sneeze and a muffled one as
-- the game makes them for a player (BodyDamage, IsoGameCharacter.triggerCough).
Sound.VOLUME = { cough = 40, sneeze = 25, muffled = 20 }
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

Sound.EARS = 1.5            -- a person hears a noise this many times as far as a Normal zombie
Sound.NOTES = 8             -- noises kept in the shared list (reused)
Sound.MERGE = 3             -- a noise by the same maker this near one ...
Sound.MERGE_MS = 1000       -- ... this recent refreshes it instead of taking a new slot
Sound.NOTE_MS = 3000        -- a note older than this is news to nobody
Sound.OWN = 2               -- a thing's noise this close is their own doing (a smashed window)
Sound.LOUD = 20             -- a noise carrying this far is called loud in the console
Sound.ROOM = 1.2            -- the game's muffle: noise and listener in different rooms
Sound.INOUT = 1.4           -- ... and more when one of them is outdoors
Sound.MISS = 4              -- where it was is known to within distance / this
Sound.COUGH_MS = 60000      -- a cough or sneeze is rolled for once this often per survivor
Sound.COUGH_CHANCE = 2      -- ... this often in 100: about once in 50 minutes
Sound.SNEEZE_SHARE = 35     -- ... and this many in 100 of those are sneezes
Sound.HEAR_LOG_MS = 10000   -- the console line for the same kind of maker, at most this often
Sound.PLAYER, Sound.SURVIVOR, Sound.THING, Sound.ZOMBIE = 1, 2, 3, 4 -- who made a noise
-- what a sound tells the one who hears it (stage 4). Not the same numbers as "who".
Sound.WHAT_STEPS, Sound.WHAT_ZOMBIE, Sound.WHAT_PERSON, Sound.WHAT_THING = 1, 2, 3, 4
Sound.JOLT_MS = 5000        -- (v0.2.26) gunfire going on is one shock, not one a shot
Sound.TURN_R = 8            -- (v0.2.23) a sound that feels this near is worth looking round for
Sound.WHAT_FAINT = 5        -- barely heard: something, somewhere over there
Sound.WHAT_ANIMAL = 6       -- (v0.1.115) a farm animal: a hen, a cow. To the game an animal is a
                            -- player (IsoAnimal extends IsoPlayer, 42.23), so it is asked first
Sound.FAINT = 1.5           -- a sound is barely heard up to this many times its clear distance
Sound.FAINT_CHANCE = 50     -- ... this often, in 100
Sound.WALL_THIN = 1.2       -- something solid between two spots with no room wall between (an outdoor wall, a tall fence)
Sound.MANY = 10             -- this many unseen zombies in earshot are "many"; CROWD (5) are "several"
Sound.WAY_ZOMBIE = 8        -- baseline wariness: a sure zombie on their way, felt this close, stops a walking survivor
Sound.WAY_PERSON = 20       -- ... and a shout or a shot on their way, this close
Sound.WAY_COS = 0.5         -- "on their way" = within 60 degrees of the line to where they are going
Sound.PATIENCE_MS = 30000   -- stopped for a sound that keeps on: after this long they go on anyway
Sound.PASS_MS = 60000       -- ... and are not stopped again, and creep, for this long
Sound.PERSON_R = 20         -- a player's noise carrying this far is a voice or a shot: a person for sure
Sound.STEPS_R = 6           -- a moving zombie's footsteps are heard this far (felt distance)
Sound.GROWL_R = 8           -- a zombie's growl is heard this far (felt distance)
Sound.GROWL_CHANCE = 35     -- a zombie growls this often, in 100 looks
Sound.CLOSE_R = 4           -- a moving zombie this close is known for a zombie by its shuffle
Sound.PER_HEAR = 3          -- unseen zombies listened to per survivor per look, nearest first
Sound.WALL1 = 1.5           -- one wall between: a sound feels this many times as far
Sound.WALL2 = 2             -- two walls (different buildings)
Sound.CROWD = 5             -- this many unseen zombies in earshot ...
Sound.CROWD_FELT = 0.5      -- ... feel this share as far
Sound.RAIN = 0.33           -- the game's sum: heaviest rain takes this share of hearing ...
Sound.FOG = 0.1             -- ... and thickest fog this share
Sound.RUN_DULL = 0.5        -- running or sprinting: they hear this share as far
Sound.WEATHER_MS = 10000    -- the weather for the ears is read this often
Sound.ZHEAR_MS = 2000       -- listening for zombies: this often ...
Sound.ZHEAR_NEAR_MS = 1000  -- ... and this often once something was heard
Sound.MOVE_AT = 4           -- baseline nerve: a sure zombie felt this close makes them walk away
Sound.CLOSING = 1.5         -- a sound this many tiles nearer than its furthest lately is coming closer
Sound.CLOSING_NERVE = 2     -- ... and then they go at this many times their nerve
Sound.EPISODE_MS = 6000     -- "lately": no zombie sound for this long starts the measuring afresh
Sound.SAME = 3              -- a zombie sound within this of the last one is the same zombie (it moves ~1 tile a look)
Sound.KNOCK_R = 10          -- banging this near, while they are indoors, is on their building
-- (v0.2.11, brain-review.md gap 7; Joe, 2026-12-20: "loud noise yes") A loud noise
-- brings zombies, so they get away from it. Ours, to tune in play:
Sound.ALARM_R = 40          -- a thing's noise carrying this far is an alarm, or as bad (a smashed window carries about 20)
Sound.SHOT_R = 40           -- a person's noise carrying this far is gunfire (a shout carries 30)
Sound.LOUD_NEAR = 25        -- baseline: heard this close (as it feels), they leave
Sound.LOUD_AWAY = 15        -- ... this many tiles the other way, each time
Sound.DANGER = 1000000      -- added to a zombie noise's weight, so it beats any other noise heard with it
Sound.AWAY = 5              -- ... this many tiles
Sound.AWAY_MS = 4000        -- ... at most this often
Sound.HEARD_MS = 20000      -- a heard zombie's spot is kept this long
Sound.CALM_MS = 10000       -- nothing close for this long: back to what they were doing
Sound.on = false            -- a survivor body is out (set by the watchdog): the listener works
Sound.bodies = nil          -- record id -> body, the runtime's own table (set by HN_Runtime at load)
Sound.seq = 0               -- goes up with every note written

Sound.TEST_MS = 12000       -- the noise test lasts this long
Sound.TEST_CAME = 1         -- a zombie this many tiles nearer the noise by then "came"
Sound.TEST_MAX = 40         -- zombies counted, at most
Sound.test = nil            -- the running test, or nil
Sound.sent = 0              -- noises sent this session (for the tests and the test window)

-- Recent footstep noises: place, floor, how far it carried, when, whose. Reused slots.
local gX, gY, gZ, gR, gT, gId = {}, {}, {}, {}, {}, {}
-- The noise test's zombies and how far each stood from the noise. Reused.
local tZ, tD = {}, {}
-- The shared list of noises heard about: place, how far it carries, how loud, when,
-- who made it, which survivor (ours only), and its number. Reused slots.
local nX, nY, nZ, nR, nV, nT, nWho, nId, nSeq = {}, {}, {}, {}, {}, {}, {}, {}, {}
local nWhat = {}            -- ... and what it tells a listener (Sound.WHAT_*)
local making = nil          -- the survivor whose noise is being made right now, or nil
local makingSteps = false   -- ... and it is footstep noise
-- The states in which a zombie is on its feet and moving, so its footsteps can be
-- heard (names from zombie/ai/states in the 42.23 jar). Anything else, lying, sitting,
-- standing idle, makes no footsteps. v0.1.42 to v0.1.50 took "not idle" for moving,
-- so a zombie lying on the ground was heard walking.
local MOVING = { WalkTowardState = true, WalkTowardNetworkState = true, PathFindState = true,
                 LungeState = true, LungeNetworkState = true, ThumpState = true,
                 AttackState = true, AttackNetworkState = true, StaggerBackState = true,
                 ClimbOverFenceState = true, ClimbOverWallState = true, ClimbThroughWindowState = true,
                 BumpedState = true, ZombieGetUpState = true }
-- Reused: the nearest unseen zombies picked for one listen (index, distance squared
-- with floors, flat distance squared).
local hI, hD, hF = {}, {}, {}
local earWeather, earWeatherAt = 1, nil -- rain and fog on hearing; next read (ms)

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
-- someone close just made it (see the header). Returns the radius sent; nil when
-- nothing was sent because nobody could hear it; false when someone close already
-- made this noise.
-- At most 2 engine calls: indoors or not, and the noise itself.
-- Quiet feet (v0.1.64, see the header).
Sound.LIGHTFOOT = { [0] = 0.99, 0.9, 0.79, 0.71, 0.65, 0.59, 0.52, 0.45, 0.37, 0.3, 0.2 }
Sound.NIMBLE = { [0] = 1, 1.1, 1.14, 1.18, 1.22, 1.26, 1.3, 1.34, 1.38, 1.42, 1.5 }
Sound.SNEAK = { [0] = 0.95, 0.9, 0.8, 0.75, 0.7, 0.65, 0.6, 0.55, 0.5, 0.45, 0.4 }
Sound.STEP_KINDS = { walk = true, run = true, sprint = true, sneak = true }

local function lv(rec, id)
    local S = HN.Skills
    if S == nil or rec == nil then return 0 end
    local l = S.level(rec, id)
    if l < 0 then return 0 elseif l > 10 then return 10 end
    return l
end

-- The share of the level-0 footstep distance this survivor's steps carry.
function Sound.stepShare(rec, kind)
    local m = Sound.LIGHTFOOT[lv(rec, "Lightfoot")] / Sound.LIGHTFOOT[0]
    local T = HN.Traits
    if T ~= nil and rec ~= nil then
        if T.has(rec, "base:graceful") then m = m * 0.6 end
        if T.has(rec, "base:clumsy") then m = m * 1.2 end
    end
    m = m * (2 - Sound.NIMBLE[lv(rec, "Nimble")])
    if kind == "sneak" then m = m * Sound.SNEAK[lv(rec, "Sneak")] / Sound.SNEAK[0] end
    return m
end

-- How far this survivor's footsteps of this kind carry, outdoors (rounded up).
function Sound.stepRadius(rec, kind)
    local r = math.ceil(Sound.RADIUS[kind] * Sound.stepShare(rec, kind) - 0.0001)
    if kind == "sneak" and r < 1 then r = 1 end
    return r
end

function Sound.make(body, rec, st, kind, now, x, y, z, shared)
    local radius = Sound.RADIUS[kind]
    if radius == nil then return nil end
    if shared and Sound.STEP_KINDS[kind] then radius = Sound.stepRadius(rec, kind) end
    if shared then
        if not Sound.zombieWithin(x, y, z, radius * Sound.hearing()) then return nil end
        if body:isOutside() ~= true then radius = math.floor(radius * Sound.INDOORS) end
        if radius <= 0 then return nil end
        if groupMade(now, x, y, z, radius, rec.id) then return false end
        groupNote(now, x, y, z, radius, rec.id)
    end
    -- "making" tells our own listener whose noise this is: the game fires its noise
    -- event inside this call. Cleared whatever happens.
    making, makingSteps = rec.id, shared == true
    local volume = Sound.VOLUME[kind] or radius
    local ok, err = pcall(addSound, nil, math.floor(x), math.floor(y), math.floor(z), radius, volume)
    making = nil
    if not ok then error(err, 0) end
    Sound.sent = Sound.sent + 1
    -- one console line per survivor per change of noise, not one every 2 s
    if st == nil or st.nKind ~= kind or st.nRadius ~= radius or not shared then
        if st ~= nil and shared then st.nKind, st.nRadius = kind, radius end
        HN.log(Store.fullName(rec) .. " makes noise (" .. kind .. ", " .. radius .. " tiles)")
    end
    return radius
end

-- (v0.2.70, combat-plan.md piece 15) A survivor's gunshot: the game's noise call with no
-- source (a noise whose source is a zombie body draws no zombies), at the gun's own
-- radius and volume, and marked as this survivor's so our own listeners know whose it
-- was (to everyone else it is gunfire, as a player's is). Call rate: once per shot.
function Sound.shot(body, rec, st, radius, volume)
    if radius == nil or radius <= 0 then return nil end
    making, makingSteps = rec.id, false
    local ok, err = pcall(function()
        getWorldSoundManager():addSound(nil, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), radius, volume or radius, true)
    end)
    making = nil
    if not ok then error(err, 0) end
    Sound.sent = Sound.sent + 1
    Sound.lastShot = { id = rec.id, radius = radius, volume = volume }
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
        if Sound.stepHook ~= nil then Sound.stepHook(body, rec, st, nil, now, x, y, z) end
        return
    end
    local pace = st.fleePace or 0
    local kind = "walk"
    if pace >= 2 then kind = "sprint" elseif pace == 1 then kind = "run"
    elseif st.quiet then kind = "sneak" end
    -- v0.1.62: what they did these 2 s, for XP (HN_Learn sets this; plain math there)
    if Sound.stepHook ~= nil then Sound.stepHook(body, rec, st, kind, now, x, y, z) end
    if Sound.make(body, rec, st, kind, now, x, y, z, true) == nil then st.nKind = nil end
end

---------------------------------------------------------------------------
-- Coughs and sneezes (v0.1.54). See the header.
---------------------------------------------------------------------------

-- The baseline: how likely a cough or sneeze is at each roll, in 100. The hook for
-- traits (a smoker, a cold, a dusty house); nothing else changes the rate.
function Sound.coughChance(body, rec, st)
    return Sound.COUGH_CHANCE
end

-- The voice clip for each kind, from the game's own voice sets.
local CLIP = { cough = "Cough", sneeze = "SneezeHeavy", muffled = "MuffledCough" }

-- Cough or sneeze now: the noise zombies hear, and the sound a player hears.
-- 1 to 2 engine calls for the noise, 2 for the sound effect (its own guard: a
-- failing sound must never stop the noise).
function Sound.coughNow(body, rec, st, now, kind)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local sent = Sound.make(body, rec, st, kind, now, x, y, z, false)
    local voice = "VoiceMale"
    if rec.female then voice = "VoiceFemale" end
    HN.tryOnce("sound.coughClip", function()
        body:getEmitter():playSound(voice .. CLIP[kind])
    end)
    return sent
end

-- Once per watchdog pass for each survivor with a body: one compare until a roll is
-- due, one roll a minute (see "Call rate" in the header).
function Sound.cough(body, rec, st, now)
    if st.cAt == nil then
        -- a new body waits one to two minutes, so a group built together doesn't roll together
        st.cAt = now + Sound.COUGH_MS + ZombRand(Sound.COUGH_MS)
        return
    end
    if now < st.cAt then return end
    st.cAt = now + Sound.COUGH_MS - SLACK
    if ZombRand(100) >= Sound.coughChance(body, rec, st) then return end
    local kind = "cough"
    if ZombRand(100) < Sound.SNEEZE_SHARE then kind = "sneeze" end
    if st.quiet then kind = "muffled" end -- creeping: into their sleeve
    Sound.coughNow(body, rec, st, now, kind)
end

---------------------------------------------------------------------------
-- Stage 3 (v0.1.40): survivors hear the game's noise.
---------------------------------------------------------------------------

-- The listener. Runs whenever the game makes a noise (see "Call rate").
local function listen(x, y, z, radius, volume, source)
    if not Sound.on then return end
    local who, id, what = Sound.THING, nil, Sound.WHAT_THING
    if making ~= nil then
        -- other survivors' footsteps are not news to anyone for now (see the header)
        if makingSteps then return end
        who, id, what = Sound.SURVIVOR, making, Sound.WHAT_PERSON
    elseif source ~= nil then
        if instanceof(source, "IsoAnimal") then
            who, what = Sound.THING, Sound.WHAT_ANIMAL
        elseif instanceof(source, "IsoPlayer") then
            who, what = Sound.PLAYER, Sound.WHAT_STEPS
            if radius >= Sound.PERSON_R then what = Sound.WHAT_PERSON end
        elseif instanceof(source, "IsoZombie") then
            who, what = Sound.ZOMBIE, Sound.WHAT_ZOMBIE
            -- A survivor's body is a zombie to the game. If one bumps a door or a
            -- barricade the game makes the same thump noise with the body as its
            -- source (IsoDoor.Thump takes whoever thumps). That is a survivor's
            -- noise, not a zombie banging (v0.1.51). Plain Lua over our own bodies.
            if Sound.bodies ~= nil then
                for rid, b in pairs(Sound.bodies) do
                    if b == source then
                        who, id, what = Sound.SURVIVOR, rid, Sound.WHAT_THING
                        break
                    end
                end
            end
        end
    end
    local now = HN.now()
    -- the same maker again, close to a note from the last second: refresh that note
    local at, free, oldest = nil, nil, nil
    local m2 = Sound.MERGE * Sound.MERGE
    for s = 1, Sound.NOTES do
        local t = nT[s]
        if t == nil then
            if free == nil then free = s end
        else
            if nWho[s] == who and nId[s] == id and nZ[s] == z and now - t <= Sound.MERGE_MS and now >= t then
                local dx, dy = x - nX[s], y - nY[s]
                if dx * dx + dy * dy <= m2 then at = s break end
            end
            if oldest == nil or t < nT[oldest] then oldest = s end
        end
    end
    if at ~= nil then
        -- a quiet step right after a shout from the same spot must not hide the shout
        if nR[at] > radius then radius, what = nR[at], nWhat[at] end
        if nV[at] > volume then volume = nV[at] end
    else
        at = free or oldest
    end
    Sound.seq = Sound.seq + 1
    nX[at], nY[at], nZ[at], nR[at], nV[at], nT[at] = x, y, z, radius, volume, now
    nWho[at], nId[at], nSeq[at], nWhat[at] = who, id, Sound.seq, what
end

Sound.onWorldSound = function(x, y, z, radius, volume, source)
    HN.tryOnce("sound.listen", listen, x, y, z, radius, volume, source)
end
Events.OnWorldSound.Add(Sound.onWorldSound)

-- The room a square is in, or nil for outdoors or not loaded. 2 engine calls.
local function roomAt(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return nil end
    return sq:getRoom()
end

-- How many times as far a sound feels for what stands between two spots, by the
-- rooms they are in (nil = outdoors): 1, WALL1 or WALL2. Up to 2 engine calls, only
-- when both are indoors in different rooms.
local function wallsBetween(myRoom, room)
    if room == myRoom then return 1 end
    if room == nil or myRoom == nil then return Sound.WALL1 end
    if room:getBuilding() == myRoom:getBuilding() then return Sound.WALL1 end
    return Sound.WALL2
end
Sound.wallsBetween = wallsBetween

-- Rain and fog on everyone's ears, by the game's own sum for zombies. Read once
-- every WEATHER_MS: 3 engine calls.
function Sound.weather(now)
    if earWeatherAt ~= nil and now < earWeatherAt then return earWeather end
    earWeatherAt = now + Sound.WEATHER_MS
    local cm = getClimateManager()
    local w = 1 - cm:getRainIntensity() * Sound.RAIN - cm:getFogIntensity() * Sound.FOG
    if w < 0.1 then w = 0.1 end
    earWeather = w
    return w
end

-- How well this survivor hears right now, as a share: the weather, half while they
-- run or sprint, and their ears (v0.1.65, Sound.ears). rec may be nil (self-tests).
function Sound.dull(st, now, rec)
    local share = Sound.weather(now)
    if (st.fleePace or 0) >= 1 then share = share * Sound.RUN_DULL end
    return share * Sound.ears(rec)
end

-- Their ears (v0.1.65, needs-progression-plan.md stage 5), from the game's own rule
-- for a player (42.23 jar): Deaf hears nothing (FMODParameterUtils skips a deaf
-- listener); Hard of Hearing hears a sound as if 4.5 times as far away
-- (IsoGameCharacter.getHearDistanceModifier, applied to the listener's distance), so
-- 1 / 4.5 as far. Keen Hearing changes nothing here: in the game it widens what is
-- sensed close by (see Flee.feltRange). Call rate: with each hearing check; a short
-- trait loop.
Sound.HARD_OF_HEARING = 4.5
function Sound.ears(rec)
    local T = HN.Traits
    if T == nil or rec == nil then return 1 end
    if T.has(rec, "base:deaf") then return 0 end
    if T.has(rec, "base:hardofhearing") then return 1 / Sound.HARD_OF_HEARING end
    return 1
end

-- This survivor's nerve: how close a sure zombie must feel before they walk away
-- from it. The other place traits will plug in (brave, nervous, panicky).
function Sound.nerve(body, rec, st)
    return Sound.MOVE_AT
end

-- Creeping on or off (the quiet walk). 1 engine call, only on a change.
function Sound.quiet(body, st, on)
    on = on == true
    if (st.quiet == true) == on then return end
    if on then st.quiet = true else st.quiet, st.quietUntil = nil, nil end
    HN.tryOnce("sound.quiet", Body.setQuiet, body, on)
end

-- The walk order for walking away from a sound: quietly. Its own function so the
-- self-test can watch the decision without the survivor going anywhere.
function Sound.walkAway(body, rec, st, gx, gy, gz)
    Sound.quiet(body, st, true)
    Walk.go(body, rec, st, gx, gy, gz, nil, nil, "heard a zombie")
end

-- Stop where they stand (a walk order to their own tile). Also its own function
-- for the self-test.
function Sound.halt(body, rec, st, x, y, z)
    Walk.go(body, rec, st, math.floor(x), math.floor(y), z, nil, nil, "waits for a sound")
end

-- How close (felt) a sound on a walking survivor's way must be to stop them. The
-- third place traits will plug in (bold, careful). A zombie for sure, or a person
-- for sure (a shout, a shot); nothing else stops anyone.
function Sound.wary(body, rec, st, what)
    if what == Sound.WHAT_ZOMBIE then return Sound.WAY_ZOMBIE end
    if what == Sound.WHAT_PERSON then return Sound.WAY_PERSON end
    return 0
end

-- Is the spot (sx, sy) on the way from (x, y) to where they are going? Within 60
-- degrees of that line, and not further than the goal (plus 2 tiles). Plain math.
function Sound.onTheWay(rec, x, y, sx, sy)
    if rec.goalX == nil then return false end
    local gx, gy = rec.goalX + 0.5 - x, rec.goalY + 0.5 - y
    local tx, ty = sx - x, sy - y
    local g2, t2 = gx * gx + gy * gy, tx * tx + ty * ty
    if g2 < 1 or t2 < 0.01 then return false end
    local dot = gx * tx + gy * ty
    if dot <= 0 then return false end
    if dot * dot < Sound.WAY_COS * Sound.WAY_COS * g2 * t2 then return false end
    local reach = math.sqrt(g2) + 2
    return t2 <= reach * reach
end

-- A new order from outside (the player's command now, their own plans later): what
-- they were going back to is forgotten, and so is any waiting or creeping.
function Sound.newOrder(body, st)
    st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    st.hAway, st.hWaitAt, st.hPassUntil = nil, nil, nil
    if Flee.forgetBack ~= nil then Flee.forgetBack(st) end -- (v0.1.102) ... and any waiting to go back after fleeing
    Sound.quiet(body, st, false)
end

-- (v0.2.11) Is this a loud noise to get away from? Returns how close (as it feels) it
-- makes them leave (0 = it doesn't), and the word for it. r = how far the noise
-- carries. The one hook for traits (bold, careful, hard of hearing is already in "felt").
function Sound.loud(body, rec, st, what, who, r)
    if r == nil then return 0 end
    if what == Sound.WHAT_PERSON and r >= Sound.SHOT_R then return Sound.LOUD_NEAR, "gunfire" end
    if what == Sound.WHAT_THING and r >= Sound.ALARM_R then return Sound.LOUD_NEAR, "an alarm" end
    return 0
end

-- (v0.2.23) Do they look round for this sound (see the header)? The hook for traits.
function Sound.turnTo(body, rec, st, what, felt)
    if st.stand or what == Sound.WHAT_FAINT or what == Sound.WHAT_ANIMAL then return false end
    return what == Sound.WHAT_ZOMBIE or felt <= Sound.TURN_R
end

-- What a survivor does about a sound (see "What they do" in the header). what =
-- Sound.WHAT_*, felt = how far it feels, hx, hy, hz = roughly where, x, y, z = where
-- they stand, who = who made it (nil for a zombie from the zombie list), wall = the
-- wall factor between them (1 = nothing solid), knows = the zombie knows they are
-- there (it is banging on the building they are in), sx, sy = where the sound
-- really came from (only used to tell one source from another; nil = hx, hy).
-- Returns "" or the end of the console line.
-- (v0.1.114) Sound.wakeHook (set by the goals, HN_Goals): asleep, a sound near enough
-- wakes them, and they then react as anyone would; one further off they sleep through.
Sound.wakeHook = nil
Sound.callHook = nil -- (v0.2.111) fn(body, rec, st, now, x, y, z, felt) -> what they do about your shout, in words, or nil
function Sound.react(body, rec, st, now, what, felt, hx, hy, hz, x, y, z, who, wall, knows, sx, sy, loud)
    if st.asleep then
        local woke = Sound.wakeHook ~= nil and HN.tryOnce("sound.wake", Sound.wakeHook, body, rec, st, now, felt, what) == true
        if not woke then return " but sleeps on" end
    end
    -- (v0.2.26: pressure) an alarm or gunfire close by weighs on a fight, whatever they do
    -- about it; a shot jolts them, once in Sound.JOLT_MS however many are fired
    local din, dinWord = Sound.loud(body, rec, st, what, who, loud)
    if din > 0 and felt <= din then
        if dinWord == "gunfire" and (st.loudAt == nil or now - st.loudAt >= Sound.JOLT_MS) then HN.news(rec, st, "shot") end
        st.loudAt = now
    end
    if st.fleeing then return "" end -- running from zombies they can see: sight owns them
    local still = false
    if what == Sound.WHAT_PERSON then
        st.hpX, st.hpY, st.hpZ, st.hpAt = hx, hy, hz, now -- where a person sounded (for later)
        if who == Sound.PLAYER and (loud or 0) < Sound.SHOT_R and Sound.callHook ~= nil then -- (v0.2.111: you shouted, HN_Signs)
            local how = HN.tryOnce("sound.call", Sound.callHook, body, rec, st, now, hx, hy, hz, felt)
            if how ~= nil then return how end
        end
    end
    -- (v0.2.11) An alarm or gunfire close by: zombies will come to it, so they get away
    -- from it, whatever they were doing (that is given up, not gone back to: it was
    -- next to the noise). At a plain walk: nothing they do is heard over it. While it
    -- keeps sounding close they keep going, a stretch at a time.
    local loudNear, loudWord = Sound.loud(body, rec, st, what, who, loud)
    if loudNear > 0 and felt <= loudNear then
        st.hCloseAt = now
        -- (T7) in a fight with somebody, or with friends in one, or with a part in what the group does: the
        -- noise is no reason to walk out of it
        if HN.Skirmish ~= nil and HN.Skirmish.ON and (st.feud ~= nil and st.feud.mode == "fight" or st.foe ~= nil or st.part ~= nil and st.part.plan ~= nil or HN.Skirmish.mateFights(rec, st, now)) then return "" end
        if st.smash ~= nil then return "" end -- mid-swing at a window: they finish the swing first
        if now - (st.hAwayAt or -Sound.AWAY_MS) < Sound.AWAY_MS then return "" end
        local ax, ay = x - (hx + 0.5), y - (hy + 0.5)
        local len = math.sqrt(ax * ax + ay * ay)
        if len < 0.1 then ax, ay, len = 1, 0, 1 end
        local sq = Body.findFreeSquare(math.floor(x + ax / len * Sound.LOUD_AWAY), math.floor(y + ay / len * Sound.LOUD_AWAY), z, 0, 3)
        if sq == nil then return " and finds no way to get away from it" end
        st.hAway, st.hAwayAt, st.hWaitAt = true, now, nil
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
        Sound.quiet(body, st, false)
        Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "away from a loud noise")
        return " and gets away from it: " .. loudWord .. " brings zombies"
    end
    -- (v0.2.18) At a zombie on the floor (HN_Fight, finishing it off): the fight owns them,
    -- as sight owns one who is running. In Joe's first Stomp test (v0.2.17) she had
    -- started toward the floored zombie, heard it groan two tiles off, and walked away
    -- from the sound; it got up. A zombie heard is no news to someone standing over one:
    -- they do not step away, stop, or turn from what they are doing. (An alarm or
    -- gunfire, above, still gets them out.) One compare for everyone else.
    if st.finishing then return "" end
    -- a sound that would stop them, heard again while they wait: still not quiet
    local wary = Sound.wary(body, rec, st, what)
    if st.hWaitAt ~= nil and felt <= wary then st.hCloseAt = now end
    if what == Sound.WHAT_ZOMBIE then
        -- Is it getting closer? The furthest it has sounded lately is kept; a sound
        -- that is now CLOSING tiles nearer than that is coming their way.
        -- Only against the same source: a sound from somewhere else (another zombie)
        -- starts the measuring afresh, or two zombies standing still at different
        -- distances would pass for one coming closer (v0.1.51).
        local closing = false
        sx, sy = sx or hx, sy or hy
        local same = st.hzSX ~= nil and HN.dist2(sx, sy, st.hzSX, st.hzSY) <= Sound.SAME * Sound.SAME
        if same and st.hzAt ~= nil and st.hzFar ~= nil and now - st.hzAt <= Sound.EPISODE_MS then
            if felt > st.hzFar then st.hzFar = felt end
            closing = st.hzFar - felt >= Sound.CLOSING
        else
            st.hzFar = felt
        end
        st.hzSX, st.hzSY = sx, sy
        st.hzX, st.hzY, st.hzZ, st.hzAt, st.hzFelt = hx, hy, hz, now, felt
        -- Do they go? (v0.1.50, three questions on top of "how close")
        --  * it knows they are there (banging on their building): go, whatever is between
        --  * something solid between them, or another floor: stay and keep still.
        --    Walking makes noise, and it can't come through a wall
        --  * nothing between: go when it feels within their nerve; and already at
        --    twice that when it is getting closer
        local nerve = Sound.nerve(body, rec, st)
        local go = false
        local why = ""
        if knows then
            go, why = true, " (it knows they are there)"
        elseif hz == z and (wall or 1) <= 1 then
            if felt <= nerve then
                go = true
            elseif closing and felt <= nerve * Sound.CLOSING_NERVE then
                go, why = true, " (it is coming closer)"
            end
        elseif felt <= nerve then
            still = true -- close, but behind something: keep still
        end
        -- (v0.2.18) standing their ground (HN_Fight): they have chosen to face what is
        -- coming, so hearing it does not walk them off. Where it sounded is still noted
        -- above. (v0.2.23: nor do they turn to it: the one they are fighting comes first.)
        -- (v0.3.4) nor those who were asked to go in and fight it (HN_Ask)
        local asked = HN.Ask ~= nil and HN.Ask.helping(st) or st.part ~= nil -- (T6: or has a part in what the group does)
        if go and (st.stand or asked) then go = false end
        if go and HN.Skirmish ~= nil and HN.Skirmish.mateFights(rec, st, now) then go = false end -- (T7: not while friends of theirs are in it)
        if go then
            st.hCloseAt = now
            if st.smash ~= nil then
                return "" -- mid-swing at a window: they finish the swing first
            elseif now - (st.hAwayAt or -Sound.AWAY_MS) >= Sound.AWAY_MS then
                -- walk away from it: a free spot about AWAY tiles the other way
                local ax, ay = x - (hx + 0.5), y - (hy + 0.5)
                local len = math.sqrt(ax * ax + ay * ay)
                if len < 0.1 then ax, ay, len = 1, 0, 1 end
                local sq = Body.findFreeSquare(math.floor(x + ax / len * Sound.AWAY), math.floor(y + ay / len * Sound.AWAY), z, 0, 2)
                if sq ~= nil then
                    if not st.hAway then
                        -- remember what they were doing (memory only); HN_Flee keeps
                        -- it if they end up fleeing for real
                        st.hAway = true
                        if st.prevGoalX == nil then st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ end
                    end
                    st.hAwayAt = now
                    st.hWaitAt = nil -- (no longer just waiting)
                    st.hzFar = felt -- "closer" has to be earned again from here
                    Sound.walkAway(body, rec, st, sq:getX(), sq:getY(), z)
                    return " and walks away from it" .. why
                end
            elseif st.hAway then
                return ""
            end
        elseif still then
            st.hCloseAt = now -- it is still close: no going back to what they were doing yet
        end
    end
    -- Walking somewhere, and a zombie or a person they KNOW of is on their way: stop
    -- and wait (v0.1.52). Not while already stepping aside for a sound, not mid-swing,
    -- and not for a minute after they waited it out and went on.
    if rec.goalX ~= nil and not st.hAway and st.smash == nil and felt <= wary and not (HN.Ask ~= nil and HN.Ask.helping(st))
            and now >= (st.hPassUntil or 0) and Sound.onTheWay(rec, x, y, sx or hx + 0.5, sy or hy + 0.5) then
        st.hAway, st.hWaitAt, st.hCloseAt = true, now, now
        if st.prevGoalX == nil then st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ end
        Sound.halt(body, rec, st, x, y, z)
        return " and stops: it is on their way"
    end
    -- standing about: turn toward it and look at once, if it is worth it. Not when they
    -- are already watching the player who made it.
    if rec.goalX == nil and Sound.turnTo(body, rec, st, what, felt) and not (who == Sound.PLAYER and st.seesPlayer == true)
            and HN.dist2(x, y, hx + 0.5, hy + 0.5) > 0.25 then
        -- (v0.2.95) at a tap: only a zombie is worth looking up for, once
        if HN.Goals ~= nil and HN.Goals.fixed(st) and (what ~= Sound.WHAT_ZOMBIE or not HN.Goals.startled(st)) then
            return ", but stays at the tap"
        end
        body:faceLocationF(hx + 0.5, hy + 0.5)
        st.senseAt = now
        -- and their next look for zombies is now too (v0.1.51): they turned to see
        -- what it is, so they shouldn't wait a second or two to look
        if who ~= Sound.PLAYER then st.zLookAt = now end
        if still then return ", turns toward it and keeps still" end
        return " and turns toward it"
    end
    if still then
        -- one walking somewhere is not keeping still: say what they do (v0.1.51)
        if rec.goalX ~= nil then return " and keeps walking" end
        return " and keeps still"
    end
    return ""
end

-- The words for the console: how far it feels and what is between.
local function howFar(felt, wall, floors)
    local out = ", about " .. HN.round(felt) .. " tiles away"
    if floors > 0 then out = out .. " on another floor"
    elseif wall >= Sound.WALL2 then out = out .. " through walls"
    elseif wall > 1 then out = out .. " through a wall" end
    return out
end

-- Does this survivor hear anything new? Once per watchdog pass for each survivor
-- with a body (see "Call rate"). What they heard is left in st.hAt (when), st.hWho
-- (who made it) and st.hX, st.hY, st.hZ (roughly where).
-- (v0.3.2, the first Walk-together test: a hurt friend called "wait!", and the one in front took it
-- for a stranger's noise and walked off to get away from it) The steps and voices of those they go
-- with are no news. Sound.oursHook (HN_Pace): fn(rec, who, id) -> true. A shot is heard
-- as ever, whoever it was. (v0.3.3: their coughs and sneezes neither: the one in front sneezed,
-- and four friends stopped to find out who that was.) Of you: up to a raised voice; a shout is a call.
Sound.OURS_R, Sound.OURS_YOU = 39, 15
Sound.oursHook = nil
function Sound.hear(body, rec, st, now)
    local last = st.hSeq
    if last == Sound.seq then return end
    st.hSeq = Sound.seq
    if last == nil then return end -- a new body: what was made before it is not news
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local own2 = Sound.OWN * Sound.OWN
    local edge = Sound.ROOM * Sound.INOUT
    local ears = Sound.EARS * Sound.dull(st, now, rec)
    if ears <= 0 then return end -- deaf: nothing is heard (v0.1.65)
    local myRoom, asked = nil, false
    local best, bestW, bestD2 = nil, 0, 0
    local faint, faintShare, faintD2 = nil, 0, 0 -- the nearest barely-heard one, if none is heard clearly
    local faint2 = Sound.FAINT * Sound.FAINT
    -- On fast-forward one watchdog pass can cover 2 to 4 game seconds (HN_Runtime):
    -- a note made just after the last pass must still be news at this one.
    local news = Sound.NOTE_MS
    if HN.watchGap + 1000 > news then news = HN.watchGap + 1000 end
    for s = 1, Sound.NOTES do
        local who = nWho[s]
        if nT[s] ~= nil and nSeq[s] > last and now - nT[s] <= news
                and not (who == Sound.SURVIVOR and nId[s] == rec.id)
                and not (Sound.oursHook ~= nil and nR[s] <= (who == Sound.PLAYER and Sound.OURS_YOU or Sound.OURS_R) and (who == Sound.SURVIVOR or who == Sound.PLAYER) and HN.tryOnce("sound.ours", Sound.oursHook, rec, who, nId[s]) == true) then
            local dx, dy, dz = x - nX[s], y - nY[s], (z - nZ[s]) * Sound.FLOOR
            local flat2 = dx * dx + dy * dy
            local d2 = flat2 + dz * dz
            local r2 = nR[s] * ears
            r2 = r2 * r2
            if d2 <= r2 and not (who == Sound.THING and d2 <= own2) then
                local share = d2 / r2
                if share * edge >= 1 then
                    -- near the edge of its reach: walls decide (the game's rule)
                    if not asked then
                        asked = true
                        local sq = body:getCurrentSquare()
                        if sq ~= nil then myRoom = sq:getRoom() end
                    end
                    local room = roomAt(nX[s], nY[s], nZ[s])
                    if room ~= myRoom then
                        share = share * Sound.ROOM
                        if room == nil or myRoom == nil then share = share * Sound.INOUT end
                    end
                end
                if share < 1 then
                    local w = nV[s] * (1 - share)
                    -- a zombie's noise comes first: a louder harmless noise (an
                    -- engine, an alarm) must not drown out banging (v0.1.51)
                    if nWhat[s] == Sound.WHAT_ZOMBIE then w = w + Sound.DANGER end
                    if best == nil or w > bestW then best, bestW, bestD2 = s, w, flat2 end
                elseif faint == nil or share < faintShare then
                    faint, faintShare, faintD2 = s, share, flat2 -- muffled away by walls: barely heard
                end
            elseif d2 > r2 and d2 <= r2 * faint2 and not (who == Sound.THING and d2 <= own2) then
                -- past where it is heard clearly, up to FAINT times as far: barely heard
                local share = d2 / r2
                if faint == nil or share < faintShare then faint, faintShare, faintD2 = s, share, flat2 end
            end
        end
    end
    local isFaint = false
    if best == nil and faint ~= nil and Sound.FAINT > 1 and ZombRand(100) < Sound.FAINT_CHANCE then
        best, bestD2, isFaint = faint, faintD2, true
    end
    if best == nil then return end

    local who, what = nWho[best], nWhat[best]
    if isFaint then what = Sound.WHAT_FAINT end
    -- how far it feels: the real distance, stretched for the walls and floors between
    if not asked then
        local sq = body:getCurrentSquare()
        if sq ~= nil then myRoom = sq:getRoom() end
    end
    local wall = wallsBetween(myRoom, roomAt(nX[best], nY[best], nZ[best]))
    local floors = math.abs(z - nZ[best])
    local felt = math.sqrt(bestD2) * wall + floors * Sound.FLOOR
    -- roughly where: the further off it feels, the bigger the miss
    local hx, hy = nX[best], nY[best]
    local off = math.floor(felt / Sound.MISS)
    if isFaint then off = off * 2 end -- twice as rough for something barely heard
    if off > 0 then
        hx = hx + ZombRand(off * 2 + 1) - off
        hy = hy + ZombRand(off * 2 + 1) - off
    end
    st.hAt, st.hWho, st.hWhat, st.hFelt, st.hX, st.hY, st.hZ = now, who, what, felt, hx, hy, nZ[best]
    -- banging close by while they are indoors: it is at their building, it knows
    -- (not when it sounds from inside another building: two walls)
    local knows = not isFaint and who == Sound.ZOMBIE and myRoom ~= nil and wall < Sound.WALL2 and bestD2 <= Sound.KNOCK_R * Sound.KNOCK_R
    local how = Sound.react(body, rec, st, now, what, felt, hx, hy, nZ[best], x, y, z, who, wall, knows, nX[best], nY[best], nR[best])
    if st.hLogWhat ~= what or now - (st.hLogAt or 0) >= Sound.HEAR_LOG_MS then
        st.hLogWhat, st.hLogAt = what, now
        local name = "a noise"
        if what == Sound.WHAT_STEPS then name = "footsteps"
        elseif what == Sound.WHAT_ZOMBIE then name = "banging"
        elseif what == Sound.WHAT_PERSON then name = "a person"
        elseif what == Sound.WHAT_FAINT then name = "something faint"
        elseif what == Sound.WHAT_ANIMAL then name = "an animal"
        elseif nR[best] >= Sound.LOUD then name = "a loud noise" end
        HN.log(Store.fullName(rec) .. " hears " .. name .. howFar(felt, wall, floors) .. how)
    end
end

-- Listening for zombies nearby: their footsteps and growls come from the zombie
-- list, not from the game's noise (see the header). Once per watchdog pass for
-- each survivor with a body; the real work runs every 1 or 2 s.
function Sound.zombies(body, rec, st, now)
    -- sound never beats sight; HN_Flee brings them back. (v0.1.103) But someone hiding
    -- listens: what they hear keeps them in (HN_Flee reads st.hAt, st.hWhat, st.hFelt;
    -- Sound.react itself still does nothing for a fleeing survivor).
    if st.fleeing and not (st.shelter ~= nil and st.shelter.stage ~= "going") then return end
    if st.zhAt ~= nil and now < st.zhAt then return end
    st.zhAt = now + Sound.ZHEAR_MS - SLACK
    local zn, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = nil, nil, nil
    local best, bestFelt, bestWhat, bestWall, count = nil, 0, nil, 1, 0
    local faint, faintFelt, faintWall = nil, 0, 1 -- the nearest barely-heard one, if none is heard clearly
    if zn > 0 then
        x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
        local dull = Sound.dull(st, now, rec)
        local far = Sound.STEPS_R
        if Sound.GROWL_R > far then far = Sound.GROWL_R end
        far = far * dull * Sound.FAINT -- (out to where a sound is still barely heard)
        local far2, n, want = far * far, 0, Sound.PER_HEAR
        for i = 1, zn do
            local dx, dy, dz = x - zx[i], y - zy[i], (z - zz[i]) * Sound.FLOOR
            local flat2 = dx * dx + dy * dy
            local d2 = flat2 + dz * dz
            -- one they know of by sight (or feel right beside them) is not listened for
            if d2 <= far2 and not (zz[i] == z and Flee.knows(st, now, zx[i], zy[i], flat2, Flee.MEMORY_MS)) then
                count = count + 1
                if n < want or d2 < hD[n] then
                    local at = n + 1
                    if at > want then at = want end
                    while at > 1 and hD[at - 1] > d2 do
                        hI[at], hD[at], hF[at] = hI[at - 1], hD[at - 1], hF[at - 1]
                        at = at - 1
                    end
                    hI[at], hD[at], hF[at] = i, d2, flat2
                    if n < want then n = n + 1 end
                end
            end
        end
        if n > 0 then
            local myRoom = nil
            local mySq = body:getCurrentSquare()
            if mySq ~= nil then myRoom = mySq:getRoom() end
            local growl, close, steps = Sound.GROWL_R * dull, Sound.CLOSE_R * dull, Sound.STEPS_R * dull
            for c = 1, n do
                local i = hI[c]
                local zombie = zo[i]
                local room = nil
                local sq = zombie:getCurrentSquare()
                if sq ~= nil then room = sq:getRoom() end
                local wall = wallsBetween(myRoom, room)
                -- No room wall between them (same room, or both outdoors): is something
                -- solid in the line all the same? An outdoor wall or a tall fence
                -- muffles a little; a fence you can see through doesn't. 1 line check.
                if wall <= 1 and zz[i] == z and body:CanSee(zombie) ~= true then wall = Sound.WALL_THIN end
                local felt = math.sqrt(hF[c]) * wall + math.abs(z - zz[i]) * Sound.FLOOR
                if felt <= far then
                    local state = zombie:getCurrentStateName()
                    local moving = state ~= nil and MOVING[state] == true
                    local eating = state == "ZombieEatBodyState"
                    local growls = eating or ZombRand(100) < Sound.GROWL_CHANCE
                    local what = nil
                    -- a zombie eating a body is loud and unmistakable; else a growl, now
                    -- and then; else a moving zombie's shuffle close by; else its
                    -- footsteps. One standing still and not growling makes no sound.
                    if felt <= growl and growls then
                        what = Sound.WHAT_ZOMBIE
                    elseif moving and felt <= close then
                        what = Sound.WHAT_ZOMBIE
                    elseif moving and felt <= steps then
                        what = Sound.WHAT_STEPS
                    elseif (growls or moving) and ZombRand(100) < Sound.FAINT_CHANCE then
                        -- past clear hearing (felt <= far is still within FAINT times
                        -- it for a growl; footsteps reach less far): barely heard
                        if growls or felt <= steps * Sound.FAINT then
                            if faint == nil or felt < faintFelt then faint, faintFelt, faintWall = i, felt, wall end
                        end
                    end
                    if what ~= nil and (best == nil or felt < bestFelt) then
                        best, bestFelt, bestWhat, bestWall = i, felt, what, wall
                    end
                end
            end
        end
    end
    if best == nil and faint ~= nil then
        best, bestFelt, bestWhat, bestWall = faint, faintFelt, Sound.WHAT_FAINT, faintWall
    end
    if best ~= nil then
        st.zhAt = now + Sound.ZHEAR_NEAR_MS - SLACK -- something is there: listen closely
        local isFaint = bestWhat == Sound.WHAT_FAINT
        -- a crowd is an impression, not a count: several (CROWD or more), many (MANY)
        local crowd = count >= Sound.CROWD and not isFaint
        st.hCrowd = 0
        if crowd then
            bestFelt, bestWhat = bestFelt * Sound.CROWD_FELT, Sound.WHAT_ZOMBIE
            st.hCrowd = 1
            if count >= Sound.MANY then st.hCrowd = 2 end
        end
        local floors = math.abs(z - zz[best])
        -- roughly where (twice as rough for something barely heard)
        local hx, hy = math.floor(zx[best]), math.floor(zy[best])
        local off = math.floor(bestFelt / Sound.MISS)
        if isFaint then off = off * 2 end
        if off > 0 then
            hx = hx + ZombRand(off * 2 + 1) - off
            hy = hy + ZombRand(off * 2 + 1) - off
        end
        st.hAt, st.hWho, st.hWhat, st.hFelt, st.hX, st.hY, st.hZ = now, Sound.ZOMBIE, bestWhat, bestFelt, hx, hy, zz[best]
        local how = Sound.react(body, rec, st, now, bestWhat, bestFelt, hx, hy, zz[best], x, y, z, nil, bestWall, false, zx[best], zy[best])
        if st.zLogWhat ~= bestWhat or string.find(how, "walks away", 1, true) ~= nil or now - (st.zLogAt or 0) >= Sound.HEAR_LOG_MS then
            st.zLogWhat, st.zLogAt = bestWhat, now
            local name = "footsteps"
            if st.hCrowd == 2 then name = "many zombies"
            elseif st.hCrowd == 1 then name = "several zombies"
            elseif isFaint then name = "something faint"
            elseif bestWhat == Sound.WHAT_ZOMBIE then name = "a zombie" end
            HN.log(Store.fullName(rec) .. " hears " .. name .. howFar(bestFelt, bestWall, floors) .. how)
        end
    end
    -- (No forgetting what was last said on a silent look: a zombie growls now and
    -- then, and each growl after a silence used to be a new console line. v0.1.51)
    -- they walked away from a sound and nothing has sounded close since: back to
    -- what they were doing
    if st.hAway and st.hWaitAt ~= nil and now - st.hWaitAt >= Sound.PATIENCE_MS
            and now - (st.hCloseAt or 0) < Sound.CALM_MS then
        -- stopped for a sound on their way that keeps on: they have waited long
        -- enough, and go on anyway. Past a zombie they creep; past people they walk.
        st.hAway, st.hWaitAt = nil, nil
        st.hPassUntil = now + Sound.PASS_MS
        if st.prevGoalX ~= nil then
            local how = "goes on"
            if st.hzAt ~= nil and now - st.hzAt <= Sound.HEARD_MS then
                Sound.quiet(body, st, true)
                st.quietUntil = now + Sound.PASS_MS
                how = "creeps on"
            end
            HN.log(Store.fullName(rec) .. " has waited long enough and " .. how .. " to " .. st.prevGoalX .. "," .. st.prevGoalY)
            Walk.go(body, rec, st, st.prevGoalX, st.prevGoalY, st.prevGoalZ, nil, nil, "on past a sound")
        end
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    elseif st.hAway and now - (st.hCloseAt or 0) >= Sound.CALM_MS then
        st.hAway, st.hWaitAt = nil, nil
        Sound.quiet(body, st, false) -- no more creeping
        if st.prevGoalX ~= nil then
            HN.log(Store.fullName(rec) .. " hears nothing more and goes back to " .. st.prevGoalX .. "," .. st.prevGoalY)
            Walk.go(body, rec, st, st.prevGoalX, st.prevGoalY, st.prevGoalZ, nil, nil, "back after a sound")
        else
            HN.log(Store.fullName(rec) .. " hears nothing more")
        end
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    elseif st.quiet and not st.hAway and st.quietUntil ~= nil and now >= st.quietUntil then
        Sound.quiet(body, st, false) -- crept on for a minute: an ordinary walk again
    end
end

-- A new body has made no noise yet, and what was made before it is not news to it.
function Sound.reset(st)
    st.nAt, st.nX, st.nY, st.nKind, st.nRadius = nil, nil, nil, nil, nil
    st.hSeq, st.hAt, st.hWho, st.hX, st.hY, st.hZ, st.hLogWhat, st.hLogAt = nil, nil, nil, nil, nil, nil, nil, nil
    st.hWhat, st.hFelt, st.zhAt, st.zLogWhat, st.zLogAt = nil, nil, nil, nil, nil
    st.hzX, st.hzY, st.hzZ, st.hzAt, st.hzFelt = nil, nil, nil, nil, nil
    st.hAway, st.hAwayAt, st.hCloseAt, st.hzFar, st.hzSX, st.hzSY = nil, nil, nil, nil, nil, nil
    st.hWaitAt, st.hPassUntil, st.quiet, st.quietUntil, st.hCrowd = nil, nil, nil, nil, nil -- (a new body is not creeping)
    st.hpX, st.hpY, st.hpZ, st.hpAt = nil, nil, nil, nil
    st.cAt = nil
end

-- A new game: no test and no recent noise carries over.
function Sound.resetAll()
    Sound.test = nil
    Sound.sent = 0
    for s = 1, Sound.SLOTS do gT[s] = nil end
    for s = 1, Sound.NOTES do nT[s], nSeq[s] = nil, nil end
    Sound.seq, Sound.on, making, makingSteps = 0, false, nil, false
    earWeatherAt = nil
    for i = 1, Sound.TEST_MAX do tZ[i] = nil end
end

---------------------------------------------------------------------------
-- Hearing self-test (debug command only, never on a timer): one click, one person.
-- Runs every walk-away rule on the survivor nearest the player with made-up sounds,
-- in your game, and says what they decided each time. Nobody is moved: the walk
-- order is watched, not given, and the rules run on a scratch memory, not the
-- survivor's own. The survivor may turn on the spot. The last two steps use the
-- real game: the room lookup, the weather, and one tiny real noise (1 tile) to
-- prove the game's noise event reaches us. Each step is tried by itself: a game
-- call that fails shows as ERROR with its message instead of stopping the rest.
-- Returns the lines, the last being the total.
---------------------------------------------------------------------------
function Sound.selfTest(body, rec, st)
    local out, okCount, total = {}, 0, 0
    local name = Store.fullName(rec)
    local now = HN.now()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local tx, ty = math.floor(x), math.floor(y)
    local realWalk, went = Sound.walkAway, false
    Sound.walkAway = function() went = true end
    local realHalt, stopped = Sound.halt, false
    Sound.halt = function() stopped = true end
    local who = { id = rec.id } -- stands about, has no goal
    local walker = { id = rec.id, goalX = tx, goalY = ty - 20, goalZ = z } -- is walking 20 tiles north
    -- one made-up sound: what it tells them, how far it feels, tiles north of them,
    -- floors up, the wall factor, and whether the zombie knows they are there
    local function hear(mem, t, what, felt, north, up, wall, knows, src)
        went = false
        local how = Sound.react(body, who, mem, t, what, felt, tx, ty - north, z + up, x, y, z, src, wall, knows)
        return went, how
    end
    local function step(what, fn)
        total = total + 1
        local ok, pass, detail = pcall(fn)
        local word = "FAIL"
        if not ok then word, detail = "ERROR", tostring(pass)
        elseif pass then word = "ok"; okCount = okCount + 1 end
        out[#out + 1] = "hearing test " .. total .. " " .. word .. ": " .. what .. " (" .. tostring(detail) .. ")"
    end
    local Z, STEPS = Sound.WHAT_ZOMBIE, Sound.WHAT_STEPS

    step("a growl 3 tiles off, nothing between: " .. name .. " walks away", function()
        local w, how = hear({}, now, Z, 3, 3, 0, 1, false, nil)
        return w == true, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("a growl 6 tiles off that stays put: they turn and watch", function()
        local mem = {}
        local w1 = hear(mem, now, Z, 6, 6, 0, 1, false, nil)
        local w2 = hear(mem, now + 1000, Z, 6, 6, 0, 1, false, nil)
        local w3, how = hear(mem, now + 2000, Z, 6, 6, 0, 1, false, nil)
        return not w1 and not w2 and not w3, "walked away " .. tostring(w1 or w2 or w3) .. "; '" .. how .. "'"
    end)
    step("a growl coming closer, 7.5 then 5.9 tiles: they go before it is close", function()
        local mem = {}
        local w1 = hear(mem, now, Z, 7.5, 7, 0, 1, false, nil)
        local w2, how = hear(mem, now + 1000, Z, 5.9, 6, 0, 1, false, nil)
        return not w1 and w2 == true, "at 7.5: " .. tostring(w1) .. ", at 5.9: " .. tostring(w2) .. "; '" .. how .. "'"
    end)
    step("a growl 2 tiles off behind a wall (feels 3): they keep still", function()
        local w, how = hear({}, now, Z, 3, 2, 0, Sound.WALL1, false, nil)
        return not w and string.find(how, "keeps still", 1, true) ~= nil, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("a growl on the floor above: they keep still", function()
        local w, how = hear({}, now, Z, 4, 1, 1, 1, false, nil)
        return not w and string.find(how, "keeps still", 1, true) ~= nil, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("banging on the building they are in: it knows, they go, wall or not", function()
        local w, how = hear({}, now, Z, 6, 4, 0, Sound.WALL1, true, Sound.ZOMBIE)
        return w == true and string.find(how, "it knows", 1, true) ~= nil, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("footsteps 3 tiles off (could be anyone): they turn, they don't go", function()
        local w, how = hear({}, now, STEPS, 3, 3, 0, 1, false, nil)
        return not w and how == " and turns toward it", "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("already fleeing zombies they can see: sounds change nothing", function()
        local w, how = hear({ fleeing = true }, now, Z, 3, 3, 0, 1, false, nil)
        return not w and how == "", "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("walking away again only after 4 s", function()
        local mem = {}
        local w1 = hear(mem, now, Z, 3, 3, 0, 1, false, nil)
        local w2 = hear(mem, now + 2000, Z, 3, 3, 0, 1, false, nil)
        local w3 = hear(mem, now + 4000, Z, 3, 3, 0, 1, false, nil)
        return w1 and not w2 and w3, "at 0 s " .. tostring(w1) .. ", 2 s " .. tostring(w2) .. ", 4 s " .. tostring(w3)
    end)
    -- one made-up sound for the one walking north: returns stopped, walked away, the words
    local function hearWalking(mem, t, what, felt, north, wall)
        went, stopped = false, false
        local how = Sound.react(body, walker, mem, t, what, felt, tx, ty - north, z, x, y, z, nil, wall, false)
        return stopped, went, how
    end
    step("walking north, a zombie they know of 6 tiles north behind a wall: they stop", function()
        local s1, w1, how = hearWalking({}, now, Z, 6, 4, Sound.WALL1)
        return s1 == true and not w1, "stopped " .. tostring(s1) .. "; '" .. how .. "'"
    end)
    step("walking north, a zombie they know of 6 tiles south: they keep walking", function()
        local s1, w1, how = hearWalking({}, now, Z, 6, -4, Sound.WALL1)
        return not s1 and not w1, "stopped " .. tostring(s1) .. ", walked away " .. tostring(w1) .. "; '" .. how .. "'"
    end)
    step("something faint: they don't turn, go or stop", function()
        local w, how = hear({}, now, Sound.WHAT_FAINT, 3, 3, 0, 1, false, nil)
        local s1, w1 = hearWalking({}, now, Sound.WHAT_FAINT, 3, 3, 1)
        return not w and not s1 and not w1 and how == "", "walked away " .. tostring(w) .. ", stopped " .. tostring(s1) .. "; '" .. how .. "'"
    end)
    step("the creeping walk can be switched on and off", function()
        local was = body:getVariableBoolean(Body.SNEAK_VAR) == true
        Body.setQuiet(body, true)
        local on = body:getVariableBoolean(Body.SNEAK_VAR) == true
        Body.setPace(body, 1) -- running must end it
        local ranOff = body:getVariableBoolean(Body.SNEAK_VAR) ~= true
        Body.setPace(body, (st and st.fleePace) or 0) -- back to the pace they were at
        Body.setQuiet(body, was)
        return on and ranOff, "on " .. tostring(on) .. ", ended by running " .. tostring(ranOff)
    end)
    step("a new order wipes the place they were going back to", function()
        local mem = { prevGoalX = 1, prevGoalY = 2, prevGoalZ = 0, hAway = true, hWaitAt = now }
        local realQuiet = Body.setQuiet
        Body.setQuiet = function() end -- (don't touch the real survivor's walk)
        Sound.newOrder(body, mem)
        Body.setQuiet = realQuiet
        return mem.prevGoalX == nil and mem.hAway == nil and mem.hWaitAt == nil, "old place forgotten " .. tostring(mem.prevGoalX == nil)
    end)
    step("the game answers: their room, the weather, the zombie list", function()
        local room = nil
        local sq = body:getCurrentSquare()
        if sq ~= nil then room = sq:getRoom() end
        local wall = wallsBetween(room, room)
        local ears = Sound.dull({}, now)
        local zn = Flee.zombies()
        local where = "outdoors"
        if room ~= nil then where = "indoors" end
        return wall == 1 and ears > 0 and ears <= 1, where .. ", hearing at " .. math.floor(ears * 100 + 0.5) .. " in 100, " .. zn .. " zombies in the last scan"
    end)
    step("the game tells us about a real noise (one tiny 1-tile noise is made)", function()
        local before, wasOn = Sound.seq, Sound.on
        Sound.on = true
        addSound(nil, tx, ty, z, 1, 1)
        Sound.on = wasOn
        return Sound.seq == before + 1, "noises written down: " .. before .. " before, " .. Sound.seq .. " after"
    end)

    Sound.walkAway, Sound.halt = realWalk, realHalt
    local verdict = "HEARING TEST: " .. okCount .. " of " .. total .. " OK"
    if okCount < total then verdict = verdict .. " (see the FAIL and ERROR lines in the console)" end
    out[#out + 1] = verdict
    return out
end

---------------------------------------------------------------------------
-- The noise test (debug command only).
---------------------------------------------------------------------------

-- Is this body the survivor of the running noise test? The watchdog holds them
-- still, and HN_Chase lets no zombie notice or follow them meanwhile.
function Sound.holds(body)
    if Sound.test == nil then return false end
    -- The test's step failed and was switched off for the session: nothing will ever
    -- end the test, so end it here, or its survivor stays frozen (v0.1.51).
    if HN.disabled["sound.test"] then
        Sound.test = nil
        return false
    end
    return Sound.test.body == body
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
        math.floor(tenths / 10) .. "." .. HN.mod(tenths, 10) .. " tiles nearer"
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
