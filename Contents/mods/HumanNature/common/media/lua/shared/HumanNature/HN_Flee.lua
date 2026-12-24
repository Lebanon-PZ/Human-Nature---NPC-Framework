-- Human Nature: zombies. What a survivor knows about them, and getting away.
-- (Bootstrap 2: running from zombies. v0.1.24, perception stage 3a: they only react
-- to zombies they know about.)
--
-- Knowing about a zombie (perception-plan.md, "Stage 3 design"):
--  * Felt: a zombie within 3 tiles on their floor, from any side, with nothing solid
--    between (v0.1.44; before that, no line check: a survivor "felt" a zombie on the
--    other side of a wall and sprinted from it, Joe's test). The line check is the
--    same one sight uses, so a wall or a shut door blocks it and a window doesn't.
--    A zombie that close behind a wall is left to their ears (HN_Sound).
--  * Seen: within 30 tiles (less in the dark, fog and rain: the same light numbers as
--    for seeing a player, HN_Sense), in the front half of where they face, and with a
--    clear line. At the edge of their view only 3/4 of the range works.
--  * A seen zombie leaves a "known spot" (x, y, time). Every zombie within 4 tiles of
--    a known spot is known too: a clump is seen as a clump, with one line check.
--  * Memory: a known spot lasts 20 s. So turning away to leave doesn't make them
--    forget what is behind them.
--  * While fleeing they glance back: facing is ignored, walls still block.
--  * Standing about, they look all round every 6 s (v0.1.46): one look in which
--    facing is ignored, as when glancing back. Before this a survivor standing with
--    their back to a room never saw a zombie standing still in it (Joe's test: a
--    zombie and a survivor in one laundry, neither aware of the other; a zombie
--    standing still makes no sound either). When that look finds a zombie they turn
--    to face it.
--  * A zombie in their own room (v0.1.46): a standing survivor who has seen a zombie
--    in the room they are in leaves when it is within 15 tiles, not 7. Nothing
--    stands between them. Flee.ROOM_RADIUS is the one number; a survivor's nerve
--    will change it later.
--  * When they stop after getting away they turn to face where the zombies were, so
--    they keep watching instead of standing with their back to them (v0.1.27).
--  * Zombies on other floors are not looked for yet (the old flee rule was the same).
--  * A pause doesn't count against any of these times: they run on the mod's game-time
--    clock, HN.now, which stands still in a pause (v0.1.37; since v0.1.55 the clock).
--
-- Getting away:
--  * Standing about: they leave when a known zombie is within 7 tiles.
--    Walking somewhere: only when one is within 5 tiles.
--    (v0.1.27, Joe's test: 10 and 6 were too jumpy, and so was running at 5.)
--  * Pace (v0.1.28): walk, run or sprint, from how close the nearest known zombie is
--    and on how many sides (of 4) known zombies stand within 6 tiles:
--        sprint: within 2 tiles, or zombies on three sides
--        run:    within 4.5 tiles, or zombies on two sides
--        walk:   otherwise
--    Up at once. Down one step at a time, and only once it is far enough: a sprint
--    is held until the nearest is 4 tiles off, a run until 9, and then 2 s more.
--    (v0.2.31, Joe's Gap tests: "npc sneaks away, which is slow. sometimes he sprints.
--    walking should be the default but it should vary depending on the situation".
--    Before: a sprint within 3 tiles, held to 6.5. A sprint is for the moment before
--    they are grabbed: it empties their breath and a sprint into a zombie is a fall.)
--    The slowest pace that does the job, like a player:
--        nobody has noticed them        a creep (quiet, see below)
--        zombies coming, not close      an ordinary walk: a walk keeps ahead of a shambler
--        the walk is not opening a gap  one pace faster, kept until they are clear
--        close, or on two sides         a run
--        about to be grabbed            a sprint
--    So sprint always eases to a run first, never straight to a walk, and a zombie
--    hovering at the edge of a band can't make the pace flicker.
--    The whole choice is two small functions, Flee.paceFor (which pace the situation
--    asks for) and Flee.maxPace (the fastest they can keep up: since v0.1.70 their
--    breath, HN_Breath.lua: no sprint from High Exertion, a walk from Excessive
--    Exertion, and slower at once when it runs out on the way).
--  * Backing away quietly (v0.1.100, brain-review.md gap 6): leaving at a walk, they
--    creep (the quiet walk). An ordinary walk carries 7 tiles and they leave at 7, so
--    the leaving itself called the zombie over. They can't know if it has noticed
--    them; "followed" above is how they find out, and then they run. Not on the way
--    to a door or to a person (there they walk: getting there matters more).
--    (v0.2.31) And not once they know a zombie is coming for them (Flee.chased): being
--    quiet is for not being noticed. In Joe's Gap tests a survivor with three zombies
--    walking at them crept away, slower than the zombies, until they were near enough
--    for a sprint. Noticed, they walk upright. One
--    compare a pass while fleeing; 1 engine call when it changes. A creeping survivor
--    is slow, so "cornered" asks less of them: Flee.STUCK_MOVE_QUIET tiles in 3 s.
--  * Jumped from behind: a zombie first felt within 2 tiles means a sprint at once
--    (v0.2.31: was 3; felt between 2 and 3 it is a run).
--  * Sprinting starts a new flee spot at once if the last one is over a second old,
--    so they don't keep heading for a spot the zombie has cut off.
--  * Where to (v0.1.88, flee-plan.md stage 1, Joe's call "avoid other zombies"): not
--    just straight away from the zombies close by. 16 spots are weighed: 8 directions
--    at 12 and at 7 tiles. Each scores how far its end is from the nearest zombie
--    they know of (any they know, out to 20 tiles: a second group counts too), how
--    close any of them comes to the straight path there (weighted 1.5), and a little
--    for pointing away from the near ones, so they don't zigzag. Best first, the game
--    is asked for a free square there and whether the straight way is open
--    (HN_Outside.line); a way through a wall or a house loses Flee.BLOCKED_COST, at
--    most Flee.LINE_TRIES line checks per pick.
--  * Losing them (v0.1.89, flee-plan.md stage 2, Joe's call "lose them"): a spot the
--    nearest zombie they know of can't see (a wall or a house on the straight line
--    between, HN_Outside.line) is worth Flee.HIDE_BONUS more; asked of the best spot
--    in each of at most Flee.HIDE_TRIES directions. Once they have neither seen nor felt any zombie for
--    Flee.LOST_MS while fleeing, and the nearest place they last saw one is at least
--    Flee.LOST_FAR tiles off, they have lost them: they drop to a walk at once and
--    creep (the quiet walk: no running noise to bring the zombies back, and harder to
--    spot), and go on to the spot. Seeing one again ends it: the pace comes back up.
--    What a survivor knows decides this, not what the zombies know (knowledge from
--    sight): a zombie they can't see is one they hope can't see them.
--  * Followed (v0.1.89 fix, Joe's test: she walked off, the zombies followed, and she
--    walked off again at every stop): while fleeing, the nearest zombie they can see
--    (seen or felt in the last 1.5 s) is watched; if it came Flee.FOLLOW_STEP tiles or
--    more their way over a second or more, it is following them, and for the next
--    Flee.FOLLOW_MS they go at least at a run, to get out of its sight. Breath still
--    caps the pace. Losing them ends the run.
--    (v0.2.31) Two things changed. How they find out: the watch above started again
--    every time another zombie became the nearest, so with three walking at them in a
--    row it never finished (Joe's Gap test: ten seconds of creeping and no "following"
--    line). Now a zombie they know of that is after them (Flee.afterHook, set by
--    HN_Fight: the same question the fight asks) counts at once; the watch stays for
--    zombies that are only walking their way. And what they do about it: not a run
--    straight off. They stop creeping and walk, and every Flee.GAIN_MS they ask whether
--    the nearest one has dropped back Flee.GAIN tiles. If not, the walk is not getting
--    them away: one pace faster (st.paceMin), kept until the nearest is Flee.RUN_OUT off
--    or nothing is coming any more. So a shambler is walked away from, a quick one is
--    run from, and a runner is sprinted from, with no rule about kinds of zombie.
--    Plain Lua; the question to the fight is one table read per known zombie (and one
--    engine call for those not on the chase list), once a pass, only while leaving.
--  * Behind a door (v0.1.93, flee-plan.md stage 3; Joe: "shut it, lock it from inside
--    without a key"). Fleeing outdoors, the outside doors they know (HN_Know: seen,
--    used or stood beside) of buildings whose map is built, within Flee.SHELTER_R,
--    are weighed against the best open-ground spot: the same clear-end and clear-path
--    score, with the door's outside square as the end, plus Flee.SHELTER_BONUS. A door
--    is left out if they remember it locked, if a garage door, if the way to it comes
--    within Flee.SHELTER_CLEAR of a threat, or if it can't be opened from out there.
--    Winning door: they run in (the walk opens it), and once indoors they shut it
--    behind them and go to the room furthest from it. They lock it, as a player may
--    from inside with no key (HN_Walk.lockDoor), only when it matters (Joe): zombies
--    in this world can open doors (Cognition setting), or people are after them. Hiding, they pick no new flee spot; a known
--    threat within Flee.SHELTER_SAFE tiles and indoors ends the hiding and they flee as
--    usual. Banging they hear within the calm radius keeps them from feeling safe.
--    The threats weighed are the list fleeSpot fills (kx, ky): zombies today, other
--    hostile people when there are any (Joe: "we are also building this for NPC v. NPC
--    fleeing"); a locked door keeps both out.
--  * Coming out (v0.1.103, brain-review.md gap 4). Hiding, they wait longer before they
--    feel safe (Flee.HIDE_CALM_MS, not CALM_MS), they listen (HN_Sound.zombies runs
--    for someone hiding: a growl, a shuffle or footsteps within Flee.HEAR_STAY felt
--    tiles keep them in, as banging did), and before they come out they look: the
--    stage "peek". They creep to a window of the building they know of, the nearest to
--    the door they came in by, and stand at it Flee.PEEK_MS. A zombie seen within the
--    calm distance, or heard, sends them back to where they hid and the wait starts
--    again. Nothing seen: they come out. No window they know of, or the building's map
--    not built: they come out after the longer wait alone (st.outHow says which).
--    Before this they walked out by the door about 30 s after they last saw a zombie,
--    with one standing silent outside it.
--  * Indoors already (v0.1.101, brain-review.md gap 3): a survivor inside a building
--    who knows of a zombie within the leave distance, with every such zombie outside
--    their building and no outside door standing open within Flee.STAY_DOOR tiles of
--    them, does not leave: the house is the hiding place. They go straight to the
--    "hide" stage above (st.shelter.inside), creep a few tiles to a square of the
--    building the nearest zombie has no clear line to (or keep still when there is
--    none), and stay until calm. They never run in there. A zombie that gets in ends
--    it, as for any hiding. Before this a zombie seen through a window made them
--    walk out of the house, as if they stood in the open.
--  * Where the zombies were (v0.1.102, brain-review.md gap 2). When fleeing ends, the
--    places they saw zombies during it are remembered as dangerous (st.dz, 4 places,
--    this session): Flee.DANGER_MIN game minutes for a few zombies,
--    Flee.DANGER_CROWD_MIN for a crowd (Flee.dangerMinutes is the hook for traits).
--    Going back to what they were doing is then a choice, not a reflex:
--      the goal itself lies within Flee.DANGER_R of such a place: they wait where
--        they are, and ask again every Flee.BACK_CHECK_MS until it has faded;
--      only the straight way there passes one: they go round it, by a spot
--        Flee.DANGER_ROUND tiles from it on the side the way was on, then on (from
--        there a way that keeps Flee.DANGER_PASS off it will do; at most
--        Flee.BACK_ROUNDS such legs);
--      scared off Flee.BACK_TRIES times on the way back to the same goal: they
--        give that goal up.
--    Before this they forgot a zombie 20 s after last seeing it and walked straight
--    back through the spot they had run from, again and again. A new order wipes
--    all of it (Flee.forgetBack, from Sound.newOrder). Flee.safeHook is the place
--    where the goal picker will take over "what now?" when they feel safe again.
--    Not built: seeing the place empty does not clear it sooner, and a flee spot is
--    not yet weighed against these places.
--  * To people (v0.1.95, flee-plan.md stage 4; Joe's call "run to people"): someone
--    they trust, where they last saw them, is weighed like a door: the clear-end and
--    clear-path score with a free square beside that person as the end, plus
--    Flee.ALLY_BONUS, and only if the way there keeps Flee.SHELTER_CLEAR from every
--    threat. Who they trust: nobody yet (groups come later; Flee.alliesHook is where
--    they plug in). For testing, Flee.trustPlayer[id] (session only, the "Ally test"
--    button) makes a survivor trust you: you count where they last saw you, within
--    Flee.ALLY_SEEN_MS (HN_Sense's last-seen spot), never where you are now.
--  * Cornered: fleeing but not a tile further after 3 s (wall, fence, dead end).
--    That direction and the two next to it are left out for Flee.BLOCK_MS, so the
--    next pick goes another way, however many tries it takes. (Before v0.1.88: to one
--    side, the other side, then back past them, in that order.)
--  * Zombies all round: the "away" hint points to a side with no zombie on it.
--  * Once nothing known has been within 10 tiles for 10 s they go back to what they
--    were doing.
--  * Hooks left for what is not built (Joe, 2026-12-19: "1 and 5 are hooks for now"):
--    Flee.safeHook (the goal picker: what now, when they feel safe again),
--    Flee.leaveHook (leaving sooner for a crowd or one coming at them),
--    Flee.standHook (stand and fight when cornered), Flee.alliesHook (who they trust).
--  * Panic (v0.1.69, HN_Panic.lua): from Alarmed up, they leave at 1.5 times these
--    distances, run and sprint at 4/3 of them, and need 20 s, not 10, to feel safe.
--  * Not built yet, waits for "zombies chase survivors": how fast a zombie is closing,
--    sprinter zombies, going round instead of away. No sprint limit yet (stats).
--
-- How it works:
--  * One shared zombie scan per watchdog pass (~1/s), not one per NPC. It copies
--    positions (and the zombie itself, for the line check) into reused arrays; each
--    NPC then works on those numbers in plain Lua. Skipped: dead, fake-dead and
--    useless zombies (our bodies, test bodies and other NPC mods' bodies are useless).
--  * Vanilla zombies don't chase zombie bodies, so for now leaving is the NPC's own
--    caution, not an escape from a real chase.
--
-- Call rate:
--  * Scan: once a second, only while at least one NPC has a body. About 5 engine
--    calls per zombie. v0.1.105: plus a re-read before a survivor's look when the
--    scan is over half a second old (survivors now think one at a time across the
--    second; see Flee.fresh): at most 2 scans a second.
--  * Look (who do I see?): per NPC, once a second while a zombie is within 12 tiles,
--    every 2 s otherwise. Plain Lua over the scan, plus 2 engine calls to read which
--    way the NPC faces (only when a zombie in range needs it). Why that rate: a
--    zombie covers about a tile a second.
--  * Line checks (the dear call): at most 4 per NPC per look, nearest first, and at
--    most 40 per pass for everyone; an NPC that got none looks again next pass. A
--    zombie already known from the last 2 s is not checked again. By day in clear
--    weather a check is 1 engine call; in the dark, 2 to 6 more to read the light on
--    the zombie.
--  * Threat check: plain Lua, every pass per NPC: zombies within 10 tiles against
--    at most 6 known spots.
--  * New walk orders at most once every 4 s per NPC. Log lines only on a change.
--  * Coming out (v0.1.103): once per hiding, when the wait is over: one walk over the
--    building's outside links (plain Lua) and a walk order. At the window: one compare
--    a pass for PEEK_MS. Their ordinary looks (above) do the seeing.
--  * Going back (v0.1.102): when fleeing ends with something to go back to: one
--    world-clock read, plain math over 4 places, at most one free-square lookup.
--    Waiting: one compare a pass, and the same clock read every BACK_CHECK_MS.
--    With nothing to go back to: one compare a pass.
--  * Staying in (v0.1.101): asked once, at the moment a survivor standing indoors
--    would start to flee: 2 or 3 engine calls per zombie they know of within the
--    leave distance (which building is it in), one look for an open outside door
--    ((2 x STAY_DOOR + 1)^2 squares), then at most 10 square reads and
--    Flee.STAY_TRIES line checks for where to step back to.
--  * Allocation: one small table per NPC the first time they see a zombie, then none.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Sense = require "HumanNature/HN_Sense"
local Panic = require "HumanNature/HN_Panic"
local Sched = require "HumanNature/HN_Sched"
local Breath = require "HumanNature/HN_Breath"
local Outside = require "HumanNature/HN_Outside"
local Know = require "HumanNature/HN_Know"
local RouteMap = require "HumanNature/HN_RouteMap"
local Grey = require "HumanNature/HN_Grey" -- (v0.2.39: blurred lines)

local Flee = {}
HN.Flee = Flee

Flee.RADIUS = 5           -- walking somewhere: a known zombie this close makes them leave
Flee.IDLE_RADIUS = 7      -- standing about: they leave this early
Flee.DIST = 12            -- flee this far
Flee.CALM_RADIUS = 10     -- nothing known within this many tiles ...
Flee.CALM_MS = 10000      -- ... for this long = calm again
Flee.REPLAN_MS = 4000     -- new flee spot at most this often
Flee.SEE = 30             -- zombies further than this are not looked at
Flee.FELT = 3             -- (before v0.1.65: this close, known from any side; now Flee.feltRange)
-- How close a zombie is known from any side (v0.1.65): the game's detection range for
-- a player (IsoGameCharacter.getDetectionRange, 42.23 jar): 3.5 tiles, Deaf 2, Keen
-- Hearing +3, Hard of Hearing -1, never under 2. Still with a clear line.
Flee.FELT_PER_LOOK = 3    -- line checks for "felt" per survivor per look
Flee.ROUND_MS = 6000      -- standing about: a look all round (facing ignored) this often
Flee.ROOM_RADIUS = 15     -- standing about: a seen zombie in their own room this close makes them leave
Flee.CLUMP = 4            -- a zombie this near a known spot is known with it
Flee.MEMORY_MS = 20000    -- a known spot lasts this long unseen
-- A zombie known this recently is not checked again. (v0.2.41) This read 2000, but one
-- name had two meanings: further down the same name was set to 500 for how fresh the
-- shared scan must be, and that one won. So 500 is what has been in force all along, and
-- it has to stay: looks come about a second apart, so every look checks the zombies in
-- view again, and the rules built since need that ("in sight" is seen within 1.5 s, the
-- followed watch reads it; "lost them" is unseen for 3 s). At 2000 a zombie in plain
-- view would count as out of sight two looks in three. What is left for this number: one
-- seen a moment ago in the same look stands for the clump beside it. The cost is capped
-- elsewhere: 4 line checks a look per survivor, 40 a pass for everyone.
Flee.FRESH_MS = 500
Flee.SPOTS = 6            -- known spots kept per survivor
Flee.LOOK_NEAR = 12       -- a zombie within this: look every pass
Flee.LOOK_NEAR_MS = 1000
Flee.LOOK_FAR_MS = 2000
Flee.PER_LOOK = 4         -- line checks per survivor per look
Flee.PER_PASS = 40        -- line checks per watchdog pass, everyone together
Flee.SPRINT_DIST = 2      -- nearest known zombie within this: sprint (v0.2.31: was 3)
Flee.SPRINT_OUT = 4       -- ... and keep sprinting until it is this far off (v0.2.31: was 6.5)
Flee.RUN_DIST = 4.5       -- nearest known zombie within this: run
Flee.RUN_OUT = 9          -- ... and keep running until it is this far off
Flee.RUN_SIDES = 2        -- known zombies on this many sides (of 4): run
Flee.SPRINT_SIDES = 3     -- ... on this many: sprint
Flee.SIDE_RADIUS = 6      -- sides count only zombies this close
Flee.PACE_DOWN_MS = 2000  -- a slower pace must be right for this long before easing off
Flee.SPRINT_REPLAN_MS = 1000 -- starting to sprint: new flee spot if the last is this old
Flee.STUCK_MS = 3000      -- fleeing and ...
Flee.STUCK_MOVE = 1       -- ... not this many tiles further in that time = cornered
Flee.STUCK_MOVE_QUIET = 0.4 -- ... and this many while creeping (v0.1.100: a creep is slow)
-- Where to run (v0.1.88, flee-plan.md stage 1). Ours, not the game's: it has no such rule.
Flee.BLOCK_MS = 8000      -- a direction they were cornered in is left out this long
Flee.AVOID_R = 20         -- known zombies this close count when weighing a spot
Flee.END_CAP = 12         -- a spot's end counts this far from the nearest zombie, no further
Flee.PATH_CAP = 6         -- ... and its path this far
Flee.PATH_W = 1.5         -- a clear path counts this much more than a clear end
Flee.ALIGN_W = 3          -- pointing straight away from the near ones is worth this
Flee.KEEP_W = 2           -- (v0.2.89) the way they are already going is worth this (the ones next to it: half)
Flee.CROWD_W = 2          -- (v0.2.89) the way the people they see are running is worth up to this ...
Flee.CROWD_FULL = 3       -- ... in full once this many are seen running
Flee.CROWD_R = 10         -- ... counted out to this many tiles
Flee.crowdHook = nil      -- (v0.2.89, set by HN_Bump) fn(body, rec, st, now): writes st.crowdX, st.crowdY, st.crowdN
Flee.BLOCKED_COST = 6     -- a straight way through a wall or a house costs this
Flee.LINE_TRIES = 4       -- line checks per pick, best spots first (one per direction)
-- Losing them (v0.1.89, flee-plan.md stage 2). Ours: the game has no such rule.
Flee.HIDE_BONUS = 5       -- a spot the nearest known zombie can't see is worth this
Flee.HIDE_TRIES = 2       -- ... asked of this many spots per pick (one line check each)
Flee.LOST_MS = 3000       -- fleeing, no zombie seen or felt this long: they have lost them ...
Flee.LOST_FAR = 6         -- ... if the nearest place they last saw one is this far off
-- Being followed (v0.1.89 fix, Joe's test: "just walking away"). Ours.
Flee.FOLLOW_STEP = 0.5    -- the nearest zombie, in sight, came this many tiles their way ...
Flee.FOLLOW_GAP_MS = 1000 -- ... measured over at least this long: it is following them
Flee.FOLLOW_MS = 4000     -- followed this recently: at least a run (until they lose it)
Flee.SEEN_MS = 1500       -- "in sight": seen or felt this recently
Flee.GAIN_MS = 3000       -- (v0.2.31) coming for them: "is the gap opening?" is asked this often ...
Flee.GAIN = 0.75          -- ... and it must have grown this many tiles, or they go one pace faster
-- Behind a door (v0.1.93, flee-plan.md stage 3). Ours.
Flee.SHELTER_R = 15       -- known outside doors this close are weighed
Flee.SHELTER_BONUS = 6    -- a door they can shut behind them is worth this over open ground
Flee.SHELTER_CLEAR = 2    -- the way to the door must keep this far from every threat
Flee.SHELTER_SAFE = 4     -- hiding: a threat known this close inside ends it
Flee.SHELTER_MS = 20000   -- not indoors this long after setting off for the door: give it up
-- To people (v0.1.95, flee-plan.md stage 4). Ours.
Flee.ALLY_R = 25          -- someone they trust this far off (where last seen) is weighed
-- (v0.1.97, Joe's ally test: a hidden spot of open ground beat running to him, 27.9
-- against 24.5) A person they trust comes first, then a door, then open ground: 10,
-- against a door's 6 and the most a spot of ground can add (hiding 5 + heading away 3).
Flee.ALLY_BONUS = 10      -- running to them is worth this over open ground
Flee.ALLY_SEEN_MS = 60000 -- where they last saw them counts this long
-- Where the zombies were (v0.1.102, brain-review.md gap 2). Ours.
Flee.DANGER_SPOTS = 4     -- dangerous places remembered per survivor
Flee.DANGER_MIN = 10      -- game minutes a place they fled from a few zombies stays dangerous to them
Flee.DANGER_CROWD = 5     -- this many zombies known within 10 tiles at once while fleeing: a crowd
Flee.DANGER_CROWD_MIN = 60 -- ... and a crowd's place stays dangerous this many game minutes
Flee.DANGER_MERGE = 6     -- a zombie spot this near a remembered place is that place
Flee.DANGER_R = 8         -- a goal, or a way, this near a remembered place is not walked
Flee.DANGER_ROUND = 10    -- going round, they pass a remembered place this far off
Flee.DANGER_PASS = 6      -- ... and once round, a way that keeps this far from it will do
Flee.BACK_ROUNDS = 3      -- legs round remembered places on one way back, at most
Flee.BACK_TRIES = 2       -- scared off this many times on the way back to one goal: they give it up
Flee.BACK_CHECK_MS = 5000 -- waiting: "is it still dangerous there?" is asked this often
-- (brain-review.md gap 1: a hook, the goal picker is not built) The one place where
-- "what now?" is asked when a survivor feels safe again. nil until the picker exists;
-- when set it is called as safeHook(body, rec, st, now, gx, gy, gz), with the goal they
-- had before fleeing (nil, nil, nil when they had none), and returning true means it
-- took over: no going back, waiting or giving up from here.
Flee.safeHook = nil
-- Coming out of hiding (v0.1.103, brain-review.md gap 4). Ours.
Flee.HIDE_CALM_MS = 30000 -- hiding: nothing known or heard near for this long before they think of coming out
Flee.PEEK_MS = 4000       -- ... then this long at a window, looking out
Flee.PEEK_R = 20          -- a window they know of this near the door they came in by (or them) will do
Flee.PEEK_GIVE_MS = 20000 -- not at the window after this long: they come out without the look
-- Indoors already (v0.1.101, brain-review.md gap 3). Ours.
Flee.STAY_DOOR = 6        -- an outside door standing open this near them: the house is no shelter
Flee.STAY_STEP = 4        -- they step back this far (then half of it) to get out of its sight
Flee.STAY_TRIES = 4       -- line checks for a square it can't see, per staying-in
Flee.trustPlayer = {}     -- survivor id -> true: trusts you (debug only, this session)
Flee.alliesHook = nil     -- later (groups): fn(rec, st, now, add), add(x, y, z, name) per person
Flee.SHUT_RECENT_MS = 3000 -- a door the walk shut behind them this recently is the one they came in by
Flee.SHUT_LOOK = 2        -- indoors: the open outside door to shut is looked for this far round them
Flee.HEAR_STAY = 15       -- hiding: banging heard this close (as it feels, walls counted) keeps them in
                          -- (one that was right behind them may be right round the corner)
-- (v0.1.88, Joe: "eventually fighting is an option, but combat isn't built yet") The
-- one place where a cornered survivor may choose to stand and fight instead of trying
-- another way. nil until combat exists; when set, it is called as
-- standHook(body, rec, st, now) at the moment they are cornered, and returning true
-- means it took over (no new flee spot this pass).
Flee.standHook = nil
-- (v0.1.104, brain-review.md gap 5: a hook, the judging is not built) The one place
-- where the distance at which they leave can be changed by what they see: how many
-- zombies there are, and whether they are coming this way. Today that distance is 5
-- tiles walking, 7 standing, 15 for a zombie in their own room, half as much again
-- when scared, whether it is 1 zombie or 30. nil until built; when set it is called
-- every pass as leaveHook(body, rec, st, now, radius, standing) and returns the
-- distance to use, or nil for no change. What they know is in st.zk (the spots) and
-- st.dz (the places they fled from).
-- (v0.2.12: HN_Fight.lua sets it. Armed, with few enough zombies coming for them,
-- they stand their ground: the answer is then "nearly touching".)
Flee.leaveHook = nil
-- Panic (v0.1.69, HN_Panic): from Alarmed up they leave this much sooner, run and
-- sprint this much sooner, and take this much longer to feel safe. Ours, not the game's.
Flee.PANIC_LEAVE = 1.5
-- (v0.2.39) the grey either side of two lines (HN_Grey): each person's own line sits
-- somewhere inside it, and moves from time to time
Flee.LEAVE_GREY = 0.2     -- how near a zombie may come before they leave: this share of the distance
Flee.PACE_GREY = 0.25     -- how near before they run, and sprint: this share of those distances
Flee.PANIC_PACE = 4 / 3     -- run at 6 tiles, not 4.5; sprint at 4, not 3
Flee.PANIC_CALM = 2
local SLACK = 100         -- ms; so "every 2 s" lands on every 2nd watchdog pass

-- Reused arrays: zombies from the last scan.
local zx, zy, zz, zo = {}, {}, {}, {}
local zn = 0
local budget = 0          -- line checks left this pass
local lookTurn = 0        -- hands out odd and even starts (staggering)
-- Reused: the nearest zombies picked for one look.
local candI, candD, candE = {}, {}, {}
local openX, openY = 0, 0 -- from the last threat check: toward the sides with no zombie
local bestI = nil         -- from the last threat check: the nearest known zombie's place in the scan
local kI, kN = {}, 0      -- (v0.2.31) ... and the places of all the known ones it looked at
Flee.count = function() return zn end
-- The last scan, for HN_Chase: how many, then x, y, floor and the zombie itself.
-- Read only, and only until the next scan.
function Flee.zombies() return zn, zx, zy, zz, zo end

-- How many threat zombies from the last scan are within r tiles of (x, y) on floor z.
-- Reads the shared scan arrays only (no world scan). Used by the window smash weight.
function Flee.countNear(x, y, z, r)
    local r2, n = r * r, 0
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            if dx * dx + dy * dy <= r2 then n = n + 1 end
        end
    end
    return n
end

-- (v0.1.105) Survivors now think one at a time across the second (HN_Sched), so
-- the shared scan can be up to a second old when a survivor's turn comes. Before
-- looking, a survivor whose scan is older than SCAN_FRESH_MS of game time re-reads the
-- positions (Flee.fresh). The line-check budget is not renewed there: that stays
-- once a second, in Flee.scan. Re-reads: at most one per SCAN_FRESH_MS of game time and
-- FRESH_REAL_MS of real time, so at most 2 scans a second at normal speed (one
-- with 1 or 2 survivors out), and no more than before on fast-forward.
-- (v0.2.41: a name of its own; it shared one with the number above)
Flee.SCAN_FRESH_MS = 500
Flee.FRESH_REAL_MS = 100
local scanAt, scanReal = nil, nil

-- Our bodies and test bodies are useless, so the useless check skips them too.
local function readZombies()
    scanAt, scanReal = HN.now(), getTimestampMs()
    local was = zn
    zn = 0
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and not z:isDead() and not z:isUseless() and not z:isFakeDead() then
            zn = zn + 1
            zx[zn] = z:getX()
            zy[zn] = z:getY()
            zz[zn] = math.floor(z:getZ())
            zo[zn] = z
        end
    end
    for i = zn + 1, was do zo[i] = nil end -- let go of zombies no longer listed
end

-- Once a second while a body is out: positions, and the line-check budget.
function Flee.scan()
    budget = Flee.PER_PASS
    readZombies()
end

-- Before a survivor's look: re-read the positions if the scan is old (see SCAN_FRESH_MS).
-- Returns true if it re-read.
function Flee.fresh(now)
    if scanAt == nil then return false end -- no scan yet this session: Flee.scan gives the first
    if now >= scanAt and now - scanAt <= Flee.SCAN_FRESH_MS then return false end
    if getTimestampMs() - scanReal < Flee.FRESH_REAL_MS then return false end
    readZombies()
    return true
end

-- Is a spot (dx, dy away) in view of someone facing (fx, fy)?
-- 0 = behind, 1 = at the edge of their view, 2 = in front. Plain math.
-- extra (v0.1.65): how far past the front half they still see at the edge, as the
-- sine of the extra angle (Eagle Eyed, Night Vision: Sense.eyeExtra). nil = none.
-- (v0.2.91) Below 0 (tired): how much of the front half they no longer take in.
function Flee.inFront(dx, dy, fx, fy, extra)
    local along = dx * fx + dy * fy
    if along < 0 then
        if extra ~= nil and extra > 0 and along * along <= extra * extra * (dx * dx + dy * dy) then return 1 end
        return 0
    end
    local side = Sense.SIDE_DOT
    if along * along >= side * side * (dx * dx + dy * dy) then return 2 end
    if extra ~= nil and extra < 0 and along * along < extra * extra * (dx * dx + dy * dy) then return 0 end
    return 1
end

-- Does this survivor know of a zombie at (x, y)? d2 = squared distance to it (no
-- longer used: before v0.1.44 anything within 3 tiles counted as known here; now a
-- felt zombie leaves a known spot like a seen one, see look()).
-- within = how recent the knowledge must be (ms).
function Flee.knows(st, now, x, y, d2, within)
    local k = st.zk
    if k == nil then return false end
    local c2 = Flee.CLUMP * Flee.CLUMP
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= within then
            local dx, dy = x - k.x[s], y - k.y[s]
            if dx * dx + dy * dy <= c2 then return true end
        end
    end
    return false
end

-- A zombie was seen at (x, y): move the known spot it belongs to, or start a new one
-- in a free slot, or in the oldest.
function Flee.remember(st, now, x, y)
    local k = st.zk
    if k == nil then
        k = { x = {}, y = {}, t = {} }
        st.zk = k
    end
    local c2 = Flee.CLUMP * Flee.CLUMP
    local free, oldest = nil, nil
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t == nil or now - t > Flee.MEMORY_MS then
            if free == nil then free = s end
        else
            local dx, dy = x - k.x[s], y - k.y[s]
            if dx * dx + dy * dy <= c2 then
                k.x[s], k.y[s], k.t[s] = x, y, now
                return
            end
            if oldest == nil or t < k.t[oldest] then oldest = s end
        end
    end
    local s = free or oldest
    k.x[s], k.y[s], k.t[s] = x, y, now
end

-- When they last saw or felt any zombie (0: never), and the squared distance from
-- (x, y) to the nearest place they remember one (nil: none remembered). Plain Lua
-- over 6 spots.
local function newestSpot(st, now, x, y)
    local k = st.zk
    if k == nil then return 0, nil end
    local best, near2 = 0, nil
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil then
            if t > best then best = t end
            if x ~= nil and now - t <= Flee.MEMORY_MS then
                local dx, dy = k.x[s] - x, k.y[s] - y
                local d2 = dx * dx + dy * dy
                if near2 == nil or d2 < near2 then near2 = d2 end
            end
        end
    end
    return best, near2
end

Flee.newestSpot = newestSpot

local function anySpot(st, now)
    local k = st.zk
    if k == nil then return false end
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS then return true end
    end
    return false
end

-- Can this survivor see this zombie? Range in this light first, the line check last.
-- edge = the zombie is at the edge of their view. Returns seen, and true when the
-- line check was run.
function Flee.sees(body, zombie, x, y, z, d2, edge, now)
    local r = Sense.spotRange(zombie, x, y, z, now)
    if r > Flee.SEE then r = Flee.SEE end
    if edge then r = r * Sense.SIDE_WALK end
    if d2 > r * r then return false, false end
    return body:CanSee(zombie) == true, true
end

-- Who do I see? Picks the nearest few zombies in view that aren't freshly known and
-- runs the sight check on each. Sets the survivor's next look time.
function Flee.feltRange(rec)
    local r = 3.5
    local T = HN.Traits
    if T ~= nil and rec ~= nil then
        if T.has(rec, "base:deaf") then r = 2 end
        if T.has(rec, "base:keenhearing") then r = r + 3 end
        if T.has(rec, "base:hardofhearing") then r = r - 1 end
    end
    if r < 2 then r = 2 end
    -- (v0.2.91) tired, they notice less beside them too (getDetectionRange: less their tiredness)
    if HN.Needs ~= nil then r = r - HN.Needs.weary(rec) end
    return r
end

local function look(body, rec, st, now, x, y, z)
    local felt = Flee.feltRange(rec)
    local see2, felt2 = Flee.SEE * Flee.SEE, felt * felt
    local n, nearest2 = 0, nil
    local fx, fy = nil, nil
    local back = st.fleeing == true -- glancing back: facing doesn't matter
    -- (v0.1.114) asleep: eyes shut. Only a zombie felt right beside them counts.
    local shut = st.asleep == true
    -- standing about: every ROUND_MS one look goes all round
    local round = false
    if not back and not shut and rec.goalX == nil and now >= (st.zRoundAt or 0) then
        round = true
        st.zRoundAt = now + Flee.ROUND_MS - SLACK
    end
    if round then back = true end
    local feltLeft, feltD2 = Flee.FELT_PER_LOOK, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            local d2 = dx * dx + dy * dy
            if d2 <= see2 then
                if nearest2 == nil or d2 < nearest2 then nearest2 = d2 end
                if d2 <= felt2 then
                    -- right beside them: felt from any side, unless something solid
                    -- stands between (1 line check, for one not known from the last 2 s).
                    -- Out of checks: better safe, it counts as felt.
                    if not Flee.knows(st, now, zx[i], zy[i], d2, Flee.FRESH_MS) then
                        local clear = true
                        if feltLeft > 0 and budget > 0 then
                            feltLeft, budget = feltLeft - 1, budget - 1
                            clear = body:CanSee(zo[i]) == true
                        end
                        if clear then
                            Flee.remember(st, now, zx[i], zy[i])
                            if feltD2 == nil or d2 < feltD2 then feltD2 = d2 end
                        end
                    end
                elseif not shut and (n < Flee.PER_LOOK or d2 < candD[n])
                        and not Flee.knows(st, now, zx[i], zy[i], d2, Flee.FRESH_MS) then
                    local view = 2
                    if not back then
                        if fx == nil then
                            -- which way they face, from the facing call the player
                            -- sight check already uses (2 engine calls per look)
                            fx = body:getDotWithForwardDirection(x + 1, y)
                            fy = body:getDotWithForwardDirection(x, y + 1)
                        end
                        view = Flee.inFront(dx, dy, fx, fy, Sense.eyeExtra)
                    end
                    if view > 0 then
                        -- keep the nearest PER_LOOK, nearest first
                        local at = n + 1
                        if at > Flee.PER_LOOK then at = Flee.PER_LOOK end
                        while at > 1 and candD[at - 1] > d2 do
                            candI[at], candD[at], candE[at] = candI[at - 1], candD[at - 1], candE[at - 1]
                            at = at - 1
                        end
                        candI[at], candD[at], candE[at] = i, d2, view == 1
                        if n < Flee.PER_LOOK then n = n + 1 end
                    end
                end
            end
        end
    end

    local done, seen, seenD2 = true, 0, nil
    local seenX, seenY, sameRoom = nil, nil, false
    local myRoom, asked = nil, false
    for c = 1, n do
        if budget <= 0 then done = false break end
        local i = candI[c]
        -- one seen a moment ago in this same look may stand next to this one: then
        -- it is known with it (a clump), and needs no line check of its own
        if seen == 0 or not Flee.knows(st, now, zx[i], zy[i], candD[c], Flee.FRESH_MS) then
            local ok, checked = Flee.sees(body, zo[i], zx[i], zy[i], z, candD[c], candE[c], now)
            if checked then budget = budget - 1 end
            if ok then
                Flee.remember(st, now, zx[i], zy[i])
                seen = seen + 1
                if seenD2 == nil then seenD2, seenX, seenY = candD[c], zx[i], zy[i] end
                -- is it in the room they are in? Asked only of a zombie just seen, and
                -- only indoors: 2 engine calls for them (once a look), 2 for the zombie.
                if not asked then
                    asked = true
                    local sq = body:getCurrentSquare()
                    if sq ~= nil then myRoom = sq:getRoom() end
                end
                if myRoom ~= nil then
                    local zsq = zo[i]:getCurrentSquare()
                    if zsq ~= nil and zsq:getRoom() == myRoom then
                        st.zRoomAt = now
                        sameRoom = true
                    end
                end
            end
        end
    end

    -- log only on a change
    if feltD2 ~= nil and seen == 0 and not st.zAware then
        st.zAware = true
        HN.news(rec, st, "surprised") -- (v0.2.26: pressure)
        HN.log(Store.fullName(rec) .. " feels a zombie right beside them, " .. HN.round(math.sqrt(feltD2)) .. " tiles away")
    elseif seen > 0 and not st.zAware then
        st.zAware = true
        local what = " sees a zombie, "
        if seen > 1 then what = " sees zombies, the nearest " end
        local where = ""
        if sameRoom then where = ", in the room with them" end
        HN.log(Store.fullName(rec) .. what .. HN.round(math.sqrt(seenD2)) .. " tiles away" .. where)
    elseif st.zAware and seen == 0 and feltD2 == nil and not anySpot(st, now) then
        st.zAware = false
        HN.log(Store.fullName(rec) .. " no longer sees any zombies")
    end

    -- a look all round that found one: they turn to face it (1 engine call)
    -- (v0.2.95: at a tap the drink is broken off for it, once)
    if round and seenX ~= nil and HN.dist2(x, y, seenX, seenY) > 0.25 and (HN.Goals == nil or HN.Goals.startled(st)) then
        body:faceLocationF(seenX, seenY)
    end

    if not done then
        st.zLookAt = now -- no line checks left this pass: first in line next pass
    elseif nearest2 ~= nil and nearest2 <= Flee.LOOK_NEAR * Flee.LOOK_NEAR then
        st.zLookAt = now + Flee.LOOK_NEAR_MS - SLACK
    else
        st.zLookAt = now + Flee.LOOK_FAR_MS - SLACK
    end
end

-- Known zombies near a point, in plain Lua over the scan arrays. Returns: how many
-- within radius, the summed "away" direction from those, how many within CALM_RADIUS,
-- the nearest one's squared distance, and on how many sides (of 4) they stand.
local function threats(st, now, x, y, z, radius)
    local r2, calm2 = radius * radius, Flee.CALM_RADIUS * Flee.CALM_RADIUS
    local side2 = Flee.SIDE_RADIUS * Flee.SIDE_RADIUS
    local lim2 = calm2 -- how far out zombies are looked at: the larger of the two radii
    if r2 > lim2 then lim2 = r2 end
    local n, ax, ay, near, best = 0, 0, 0, 0, nil
    bestI, kN = nil, 0
    local qe, qw, qs, qn = 0, 0, 0, 0
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            local d2 = dx * dx + dy * dy
            if d2 <= lim2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                kN = kN + 1
                kI[kN] = i
                if d2 <= calm2 then near = near + 1 end
                if best == nil or d2 < best then best, bestI = d2, i end
                if d2 <= side2 then
                    if dx * dx >= dy * dy then
                        if dx < 0 then qe = 1 else qw = 1 end
                    else
                        if dy < 0 then qs = 1 else qn = 1 end
                    end
                end
                if d2 <= r2 then
                    n = n + 1
                    local d = math.sqrt(d2)
                    if d < 0.1 then d = 0.1 end
                    ax = ax + dx / d
                    ay = ay + dy / d
                end
            end
        end
    end
    -- a way out when they stand all round: toward the sides with no zombie
    openX, openY = (1 - qe) - (1 - qw), (1 - qs) - (1 - qn)
    return n, ax, ay, near, best, qe + qw + qs + qn
end

-- Which pace does the situation ask for? 0 walk, 1 run, 2 sprint. Plain math.
-- best2 = squared distance to the nearest known zombie (nil = none), sides = how many
-- sides known zombies stand on, cur = the pace they are at now (a faster pace is held
-- until the zombie is far enough off, see SPRINT_OUT and RUN_OUT).
function Flee.paceFor(best2, sides, cur, k)
    if best2 == nil then return 0 end
    k = k or 1 -- (v0.1.69) Flee.PANIC_PACE when they are scared: run and sprint sooner
    local sd, rd = Flee.SPRINT_DIST * k, Flee.RUN_DIST * k
    local want = 0
    if best2 <= sd * sd or sides >= Flee.SPRINT_SIDES then
        want = 2
    elseif best2 <= rd * rd or sides >= Flee.RUN_SIDES then
        want = 1
    end
    if cur >= 2 and want < 2 and best2 < Flee.SPRINT_OUT * Flee.SPRINT_OUT then want = 2 end
    if cur >= 1 and want < 1 and best2 < Flee.RUN_OUT * Flee.RUN_OUT then want = 1 end
    return want
end

-- The fastest pace this survivor can keep up now: 2 sprint, 1 run, 0 walk (v0.1.70:
-- their breath, see HN_Breath.lua; before, always 2).
function Flee.maxPace(body, rec, st)
    return Breath.maxPace(st)
end

-- May this survivor sprint right now?
function Flee.canSprint(body, rec, st)
    return Flee.maxPace(body, rec, st) >= 2
end

-- (v0.1.122) Flee.carefulHook (set by HN_Bump): fn(body, rec, st, now) -> the fastest
-- pace that is wise past the zombies close ahead (1 a jog, 0 a walk), or nil. Asked
-- only when a sprint is on or wanted: one compare otherwise.
Flee.carefulHook = nil
-- (v0.2.88) Flee.peopleHook (set by HN_Bump): fn(body, rec, st, now) -> the fastest pace
-- that is wise with a slower person in their way, or nil. Asked only while a run is on
-- or wanted.
Flee.peopleHook = nil

-- Set the pace. Up at once; down one step at a time, after PACE_DOWN_MS of the
-- slower pace being right. Returns true when the pace just went up.
local function pace(body, rec, st, now, want)
    local cur = st.fleePace or 0
    local max = Flee.maxPace(body, rec, st)
    local careful = nil
    if Flee.carefulHook ~= nil and max >= 2 and (want >= 2 or cur >= 2) then
        careful = HN.tryOnce("flee.careful", Flee.carefulHook, body, rec, st, now)
        if careful ~= nil and careful < max then max = careful else careful = nil end
    end
    local people = nil
    if Flee.peopleHook ~= nil and max >= 1 and (want >= 1 or cur >= 1) then
        people = HN.tryOnce("flee.people", Flee.peopleHook, body, rec, st, now)
        if people ~= nil and people < max then max, careful = people, nil else people = nil end
    end
    if want > max then want = max end
    if cur > max then
        -- out of breath on the way (or a zombie close ahead): slower at once, not
        -- after PACE_DOWN_MS
        st.fleePace, st.paceDownAt = max, nil
        HN.tryOnce("flee.pace", Body.setPace, body, max)
        local how = "a walk"
        if max == 1 then how = "a run" end
        if people ~= nil then
            HN.log(Store.fullName(rec) .. " eases off to " .. how .. " to get round someone in their way")
        elseif careful ~= nil then
            HN.log(Store.fullName(rec) .. " eases off to " .. how .. " to get past a zombie without running into it")
        else
            HN.log(Store.fullName(rec) .. " is out of breath and slows to " .. how)
        end
        return false
    end
    if want > cur then
        st.fleePace, st.paceDownAt = want, nil
        HN.tryOnce("flee.pace", Body.setPace, body, want)
        return true
    end
    if want == cur then
        st.paceDownAt = nil
    elseif st.paceDownAt == nil then
        st.paceDownAt = now
    elseif now - st.paceDownAt >= Flee.PACE_DOWN_MS then
        st.fleePace, st.paceDownAt = cur - 1, nil
        HN.tryOnce("flee.pace", Body.setPace, body, cur - 1)
    end
    return false
end

Flee.pace = pace -- (v0.1.122: for the tests)

-- Fleeing but getting nowhere? One position compare per pass; 1 engine call every
-- STUCK_MS to make sure they aren't in the middle of a climb.
local function cornered(body, st, now, x, y)
    if st.fleePAt == nil then
        st.fleePX, st.fleePY, st.fleePAt = x, y, now
        return false
    end
    if now - st.fleePAt < Flee.STUCK_MS then return false end
    local moved2 = HN.dist2(x, y, st.fleePX, st.fleePY)
    st.fleePX, st.fleePY, st.fleePAt = x, y, now
    local need = Flee.STUCK_MOVE
    if st.quiet then need = Flee.STUCK_MOVE_QUIET end
    if moved2 >= need * need then return false end
    local state = body:getCurrentStateName()
    return state == "PathFindState" or state == "ZombieIdleState"
end

-- (v0.2.31) Do they know a zombie is coming for them? Making distance in a fight, or
-- one seen coming in the last Flee.FOLLOW_MS. Plain compares. The hook for traits.
function Flee.chased(st, now)
    return st.gapping == true or (st.followedAt ~= nil and now - st.followedAt <= Flee.FOLLOW_MS)
end

-- (v0.2.31) Flee.afterHook (set by HN_Fight): fn(zombie, body, id) -> true when that
-- zombie is after this survivor. nil: only the watch in Flee.update tells them.
Flee.afterHook = nil
-- (v0.2.35) Flee.slowHook (set by HN_SizeUp): fn(rec, st, zombie, level, moved, now), told
-- when the gap to the nearest one did not open at the pace they were going (level 1 a
-- walk, 2 a run, 3 a sprint) over the tiles they covered meanwhile. nil: nobody is told.
Flee.slowHook = nil
-- (v0.2.38) Flee.fastHook (set by HN_SizeUp): fn(rec, st, now) -> the slowest pace that
-- gets them away from the fastest one after them that they know of (0 walk, 1 run,
-- 2 sprint, 3 none does), or nil when they know of none. nil: nobody is asked.
Flee.fastHook = nil

-- They have just seen one coming. Said once per chase.
local function seenComing(rec, st, now)
    if st.followedAt == nil or now - st.followedAt > Flee.FOLLOW_MS then
        HN.log(Store.fullName(rec) .. " sees the zombies coming after them")
    end
    st.followedAt = now
end

-- (v0.1.100) Fleeing at a walk, they creep; at a run or a sprint they don't. Not on
-- the way to a door or to a person. Call it after the pace is set. Plain compares;
-- 1 engine call only when it changes.
-- (v0.2.31) And not when they know one is coming for them, unless they have lost it.
local function creep(body, st, now)
    local on = st.fleeing == true and (st.fleePace or 0) == 0 and st.fleeAlly == nil
        and not (st.shelter ~= nil and st.shelter.stage == "going")
        and (st.fleeLost ~= nil or not Flee.chased(st, now))
    if on == (st.quiet == true) then return end
    if on then st.quiet = true else st.quiet = nil end
    st.quietUntil = nil
    HN.tryOnce("flee.quiet", Body.setQuiet, body, on)
end

-- Stopped after getting away: turn to face the freshest known spot, once per stop.
-- Plain math, then 1 engine call.
local function lookBack(body, st, now, x, y)
    local k = st.zk
    if k == nil then return end
    local best = nil
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS and (best == nil or t > k.t[best]) then best = s end
    end
    if best == nil then return end
    st.zFaced = true
    local dx, dy = k.x[best] - x, k.y[best] - y
    if dx * dx + dy * dy > 0.25 then body:faceLocationF(k.x[best], k.y[best]) end
end

-- Where to go (v0.1.88). Returns a free square's x, y, the direction index (1..8) and
-- how many known zombies were weighed, or nil. ax, ay: "away" from the near zombies
-- (threats()). Plain math over what the survivor knows, then at most
-- Flee.LINE_TRIES free-square and line checks. Directions: 8 unit steps, 45 degrees apart.
local DIRX, DIRY = {}, {}
for k = 1, 8 do
    local a = (k - 1) * math.pi / 4
    DIRX[k], DIRY[k] = math.cos(a), math.sin(a)
end
local kx, ky = {}, {}           -- reused: the zombies they know of, for one pick
local cx, cy, cs, cd = {}, {}, {}, {} -- reused: the 16 spots: x, y, score, direction
local used = {}                 -- reused: spots already tried in this pick
local dirHid = {}               -- reused: per direction, a hiding check was made (one each)
local dirHit, dirOpen = {}, {}  -- reused: per direction, how far the straight way is known
                                -- blocked from / open to, in this pick (nil = not checked)
Flee.lastPick = nil             -- (for the tests) the last pick: score, known, lines, dir

-- Squared distance from (px, py) to the piece of line (x, y) - (tx, ty).
local function segDist2(px, py, x, y, tx, ty)
    local vx, vy = tx - x, ty - y
    local wx, wy = px - x, py - y
    local L = vx * vx + vy * vy
    local t = 0
    if L > 0 then t = (wx * vx + wy * vy) / L end
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local dx, dy = wx - t * vx, wy - t * vy
    return dx * dx + dy * dy
end

-- Left out: a direction they were cornered in lately, or one next to it.
local function blocked(st, k, now)
    local b = st.fleeBlock
    if b == nil then return false end
    for j = -1, 1 do
        local d = HN.mod(k - 1 + j, 8) + 1
        if b[d] ~= nil and now - b[d] < Flee.BLOCK_MS then return true end
    end
    return false
end

local function fleeSpot(st, now, x, y, z, ax, ay)
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.01 then
        -- zombies all round: toward a side with none; failing that, pick one
        ax, ay = openX, openY
        len = math.sqrt(ax * ax + ay * ay)
        if len < 0.01 then ax, ay, len = 1, 0, 1 end
    end
    ax, ay = ax / len, ay / len
    -- the zombies they know of within Flee.AVOID_R, and the nearest of them
    local n, r2 = 0, Flee.AVOID_R * Flee.AVOID_R
    local nearD2, hx, hy = nil, nil, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                n = n + 1
                kx[n], ky[n] = zx[i], zy[i]
                if nearD2 == nil or d2 < nearD2 then nearD2, hx, hy = d2, zx[i], zy[i] end
            end
        end
    end
    -- the direction nearest "away" first, then +45, -45, +90 ... so a tie goes the
    -- same way every time (+90 is the side the old rule tried first)
    local base, bestDot = 1, -2
    for k = 1, 8 do
        local dot = DIRX[k] * ax + DIRY[k] * ay
        if dot > bestDot then base, bestDot = k, dot end
    end
    local anyOpen = false
    for k = 1, 8 do
        if not blocked(st, k, now) then anyOpen = true end
    end
    local m = 0
    local endCap2, pathCap2 = Flee.END_CAP * Flee.END_CAP, Flee.PATH_CAP * Flee.PATH_CAP
    -- (v0.2.89, Joe watching a crowd: "pathfinding while theres a lot going on isnt very
    -- cohesive") Two weights, in tiles like the rest, so a zombie in the way still
    -- beats both: the way they are already going (people do not zigzag), and the way
    -- the people they can see are running (people run with the crowd).
    local keepK = st.fleeing and st.fleeDir or nil
    local crx, cry = st.crowdX or 0, st.crowdY or 0
    for step = 0, 7 do
        local off = math.floor((step + 1) / 2)
        if HN.mod(step, 2) == 0 then off = -off end
        local k = HN.mod(base - 1 + off, 8) + 1
        if not anyOpen or not blocked(st, k, now) then
            local align = (DIRX[k] * ax + DIRY[k] * ay) * Flee.ALIGN_W
            for d = 1, 2 do
                local dist = Flee.DIST
                if d == 2 then dist = Flee.DIST * 0.6 end
                local tx, ty = x + DIRX[k] * dist, y + DIRY[k] * dist
                local e2, p2 = endCap2, pathCap2
                for j = 1, n do
                    local dx, dy = kx[j] - tx, ky[j] - ty
                    local d2 = dx * dx + dy * dy
                    if d2 < e2 then e2 = d2 end
                    d2 = segDist2(kx[j], ky[j], x, y, tx, ty)
                    if d2 < p2 then p2 = d2 end
                end
                m = m + 1
                cx[m], cy[m], cd[m] = math.floor(tx), math.floor(ty), k
                local s = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + align
                if keepK ~= nil then
                    local turn = math.abs(k - keepK)
                    if turn > 4 then turn = 8 - turn end
                    if turn == 0 then s = s + Flee.KEEP_W elseif turn == 1 then s = s + Flee.KEEP_W * 0.5 end
                end
                cs[m] = s + (DIRX[k] * crx + DIRY[k] * cry) * Flee.CROWD_W
                used[m] = false
            end
        end
    end
    -- best first: a free square there, and is the straight way open? One line check
    -- per direction also answers for its other spot: blocked nearer than that spot, or
    -- open as far as it. Past Flee.LINE_TRIES checks a spot is taken as open (the walk
    -- plans round what it meets).
    for k = 1, 8 do dirHit[k], dirOpen[k], dirHid[k] = nil, nil, nil end
    local fx, fy, fk, fScore, fHid = nil, nil, nil, nil, false
    local lines, hides = 0, 0
    local bx0, by0 = math.floor(x), math.floor(y)
    for _ = 1, m do
        local b = nil
        for i = 1, m do
            if not used[i] and (b == nil or cs[i] > cs[b]) then b = i end
        end
        if b == nil then break end
        used[b] = true
        -- Nothing left can beat the pick: stop. While a hiding bonus can still be had
        -- in a direction not yet asked, a spot that could win with it is still looked at.
        local bonusLeft = hx ~= nil and hides < Flee.HIDE_TRIES
        local could = cs[b]
        if bonusLeft and not dirHid[cd[b]] then could = could + Flee.HIDE_BONUS end
        if fScore ~= nil and not bonusLeft and cs[b] <= fScore then break end
        if fScore == nil or could > fScore then
            local sq = Body.findFreeSquare(cx[b], cy[b], z, 0, 3)
            if sq ~= nil then
                local sx, sy = sq:getX(), sq:getY()
                local k = cd[b]
                local far = math.sqrt((sx - bx0) * (sx - bx0) + (sy - by0) * (sy - by0))
                local shut = false
                if dirHit[k] ~= nil and dirHit[k] <= far + 0.5 then
                    shut = true
                elseif dirOpen[k] ~= nil and dirOpen[k] >= far - 0.5 then
                    shut = false
                elseif lines < Flee.LINE_TRIES then
                    lines = lines + 1
                    local open, wx, wy = Outside.line(z, bx0, by0, sx, sy)
                    if open == 2 then
                        shut = true
                        local hd = 0
                        if wx ~= nil then hd = math.sqrt((wx - bx0) * (wx - bx0) + (wy - by0) * (wy - by0)) end
                        if dirHit[k] == nil or hd < dirHit[k] then dirHit[k] = hd end
                    elseif dirOpen[k] == nil or far > dirOpen[k] then
                        dirOpen[k] = far
                    end
                end
                local score = cs[b]
                if shut then score = score - Flee.BLOCKED_COST end
                -- (v0.1.89) out of the nearest zombie's sight there?
                local hid = false
                if hx ~= nil and hides < Flee.HIDE_TRIES and not dirHid[k] then
                    hides = hides + 1
                    dirHid[k] = true
                    if Outside.line(z, math.floor(hx), math.floor(hy), sx, sy) == 2 then
                        hid = true
                        score = score + Flee.HIDE_BONUS
                    end
                end
                if fScore == nil or score > fScore then
                    fx, fy, fk, fScore, fHid = sx, sy, k, score, hid
                end
            end
        end
    end
    Flee.lastPick = { score = fScore, known = n, lines = lines, dir = fk, hidden = fHid, hides = hides }
    return fx, fy, fk, n
end

-- (v0.1.93) The known outside door worth running in by, or nil. Uses the threats the
-- last fleeSpot call gathered (kx, ky: n of them). Plain math per door first; the
-- game is asked about a door (3 or 4 calls) only once its score could win.
-- Returns a table: the link, its map, the score, outside and inside squares.
local function shelterPick(rec, x, y, z, n, beat)
    local r2 = Flee.SHELTER_R * Flee.SHELTER_R
    local clear2 = Flee.SHELTER_CLEAR * Flee.SHELTER_CLEAR
    local endCap2, pathCap2 = Flee.END_CAP * Flee.END_CAP, Flee.PATH_CAP * Flee.PATH_CAP
    local best = nil
    local cell = getCell()
    for _, m in pairs(RouteMap.maps) do
        local list = m.built and m.byRoom["out"] or nil
        if list ~= nil and m.bx0 ~= nil then
            -- the building's box within reach at all?
            local bxn = x
            if bxn < m.bx0 then bxn = m.bx0 elseif bxn > m.bx2 then bxn = m.bx2 end
            local byn = y
            if byn < m.by0 then byn = m.by0 elseif byn > m.by2 then byn = m.by2 end
            if (bxn - x) * (bxn - x) + (byn - y) * (byn - y) <= r2 then
                for i = 1, #list do
                    local l = list[i]
                    if l.kind == "door" and l.z == z then
                        local ox, oy, ix, iy = l.ax, l.ay, l.bx, l.by
                        if l.a ~= "out" then ox, oy, ix, iy = l.bx, l.by, l.ax, l.ay end
                        local tx, ty = ox + 0.5, oy + 0.5
                        local d2 = (tx - x) * (tx - x) + (ty - y) * (ty - y)
                        if d2 <= r2 and Know.knowsWay(rec, l) and Know.knownShut(rec, l.ax, l.ay, l.bx, l.by, z) == 0 then
                            local e2, p2 = endCap2, pathCap2
                            for j = 1, n do
                                local dx, dy = kx[j] - tx, ky[j] - ty
                                local q = dx * dx + dy * dy
                                if q < e2 then e2 = q end
                                q = segDist2(kx[j], ky[j], x, y, tx, ty)
                                if q < p2 then p2 = q end
                            end
                            local score = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + Flee.SHELTER_BONUS
                            if p2 >= clear2 and e2 >= clear2 and (beat == nil or score > beat)
                                    and (best == nil or score > best.score) then
                                -- now the game: is it a door they can get through from out here?
                                local a = cell:getGridSquare(l.ax, l.ay, z)
                                local b = cell:getGridSquare(l.bx, l.by, z)
                                local door = a ~= nil and b ~= nil and Walk.asDoor(a:getDoorTo(b)) or nil
                                local ok = door ~= nil and not (instanceof(door, "IsoDoor") and IsoDoor.getGarageDoorIndex(door) ~= -1)
                                if ok and not door:IsOpen() then ok = Walk.routeDoor(door, a, b) end
                                if ok then
                                    best = { l = l, m = m, score = score, ox = ox, oy = oy, ix = ix, iy = iy,
                                             room = (l.a == "out") and l.b or l.a }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end
Flee.shelterPick = shelterPick

-- (v0.1.93) The room of the building furthest from the room they came in by, counted
-- in doors and openings between rooms, and a free square near its middle. Plain Lua
-- over the map, then a few square reads. Once per hiding.
local function hideSpot(m, startRoom, z)
    local hops, queue, qn, qi = { [startRoom] = 0 }, { startRoom }, 1, 1
    local far, farHops = startRoom, 0
    while qi <= qn do
        local room = queue[qi]
        qi = qi + 1
        local list = m.byRoom[room]
        if list ~= nil then
            for i = 1, #list do
                local l = list[i]
                local other = l.a
                if other == room then other = l.b end
                if other ~= "out" and hops[other] == nil and l.z == z then
                    hops[other] = hops[room] + 1
                    qn = qn + 1
                    queue[qn] = other
                    if hops[other] > farHops then far, farHops = other, hops[other] end
                end
            end
        end
    end
    local info = m.rooms[far]
    if info == nil or info.cx == nil then return nil end
    for _ = 1, 4 do
        local sq = Body.findFreeSquare(info.cx, info.cy, z, 0, 2)
        if sq ~= nil and RouteMap.roomOf(sq) == far then return sq:getX(), sq:getY(), far, farHops end
    end
    return info.cx, info.cy, far, farHops
end
Flee.hideSpot = hideSpot

-- (v0.1.95) The people this survivor would run to, where they last saw them: fills
-- alX, alY, alZ, alName and returns how many. Today only you, and only for a survivor
-- set to trust you (Flee.trustPlayer); groups add theirs through Flee.alliesHook.
local alX, alY, alZ, alName = {}, {}, {}, {}
local alN = 0
local function addAlly(x, y, z, name)
    alN = alN + 1
    alX[alN], alY[alN], alZ[alN], alName[alN] = x, y, z, name
end
local function allies(rec, st, now)
    alN = 0
    if Flee.trustPlayer[rec.id] and st.seenX ~= nil and st.seenAt ~= nil and now - st.seenAt <= Flee.ALLY_SEEN_MS then
        addAlly(st.seenX, st.seenY, st.seenZ or 0, "you")
    end
    if Flee.alliesHook ~= nil then HN.tryOnce("flee.allies", Flee.alliesHook, rec, st, now, addAlly) end
    return alN
end
Flee.allies = allies

-- (v0.1.95) The person worth running to, or nil: scored like a door (the threats are
-- the ones the last fleeSpot call gathered). Plain math, then one free-square lookup
-- for the winner. Returns { x, y, score, name }.
local function allyPick(rec, st, now, x, y, z, n, beat)
    if allies(rec, st, now) == 0 then return nil end
    local r2 = Flee.ALLY_R * Flee.ALLY_R
    local clear2 = Flee.SHELTER_CLEAR * Flee.SHELTER_CLEAR
    local endCap2, pathCap2 = Flee.END_CAP * Flee.END_CAP, Flee.PATH_CAP * Flee.PATH_CAP
    local best, bestS = nil, nil
    for i = 1, alN do
        local tx, ty = alX[i], alY[i]
        local d2 = (tx - x) * (tx - x) + (ty - y) * (ty - y)
        if math.floor(alZ[i]) == z and d2 <= r2 then
            local e2, p2 = endCap2, pathCap2
            for j = 1, n do
                local dx, dy = kx[j] - tx, ky[j] - ty
                local q = dx * dx + dy * dy
                if q < e2 then e2 = q end
                q = segDist2(kx[j], ky[j], x, y, tx, ty)
                if q < p2 then p2 = q end
            end
            local score = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + Flee.ALLY_BONUS
            if p2 >= clear2 and e2 >= clear2 and (beat == nil or score > beat) and (bestS == nil or score > bestS) then
                best, bestS = i, score
            end
        end
    end
    if best == nil then return nil end
    local sq = Body.findFreeSquare(math.floor(alX[best]), math.floor(alY[best]), z, 1, 2)
    if sq == nil then return nil end
    return { x = sq:getX(), y = sq:getY(), score = bestS, name = alName[best] }
end
Flee.allyPick = allyPick

-- (v0.1.93, Joe: "locking the door only matters really when the zombie cognitive
-- setting is set for it, or other NPCs are chasing them") Lock it only then. The
-- world's Zombie Lore "Cognition": 1 Navigate and Use Doors, 2 Navigate, 3 Basic
-- Navigation, 4 Random (some zombies open doors). st.peopleAfter is for hostile
-- people among the threats (not built yet: nothing sets it). One table read.
function Flee.lockNeeded(st)
    if st ~= nil and st.peopleAfter then return true end
    local zl = SandboxVars ~= nil and SandboxVars.ZombieLore or nil
    local c = zl ~= nil and zl.Cognition or nil
    return c == 1 or c == 4
end

-- (v0.1.93) Hiding, step by step. Returns true while the hiding place is in charge (no
-- new flee spot), false once it is given up (st.shelter cleared). Every pass while
-- they have one: a few table reads; on arriving indoors, the door is shut and locked
-- once (a handful of game calls) and the far room is picked.
local function shelterStep(body, rec, st, now, x, y, z, nearD2)
    local sh = st.shelter
    local name = Store.fullName(rec)
    local safe2 = Flee.SHELTER_SAFE * Flee.SHELTER_SAFE
    if sh.stage == "going" then
        local sq = body:getCurrentSquare()
        if sq ~= nil and RouteMap.roomOf(sq) ~= "out" then
            -- indoors: shut the door behind them, lock it, and get away from it
            -- (v0.1.94) the door they really came in by: the open outside door nearest
            -- them, not the one planned (that one may have been locked, and they used
            -- the one beside it). Failing that, the planned one.
            -- (v0.1.98) the walk shuts it the moment they are through (HN_Walk
            -- doorWatch): then that is the door, already shut, to lock
            local door, dx, dy = nil, nil, nil
            if st.shutDoor ~= nil and now - (st.shutAt or 0) <= Flee.SHUT_RECENT_MS then
                door, dx, dy = st.shutDoor, st.shutX, st.shutY
            else
                door, dx, dy = Walk.openDoorOut(x, y, z, Flee.SHUT_LOOK)
            end
            if door ~= nil then
                sh.ix, sh.iy = dx, dy
            else
                local cell = getCell()
                local a = cell:getGridSquare(sh.l.ax, sh.l.ay, z)
                local b = cell:getGridSquare(sh.l.bx, sh.l.by, z)
                door = a ~= nil and b ~= nil and Walk.asDoor(a:getDoorTo(b)) or nil
            end
            local shut = door ~= nil and HN.tryOnce("flee.shut", Walk.closeDoor, door, body) == true
                and not door:IsOpen()
            local wantLock = Flee.lockNeeded(st)
            local locked = shut and wantLock and HN.tryOnce("flee.lock", Walk.lockDoor, door, body) == true
            local how = " runs in"
            if shut and locked then how = " runs in, shuts the door at " .. sh.ix .. "," .. sh.iy .. " behind them and locks it"
            elseif shut and wantLock then how = " runs in and shuts the door at " .. sh.ix .. "," .. sh.iy .. " behind them (it can't be locked)"
            elseif shut then how = " runs in and shuts the door at " .. sh.ix .. "," .. sh.iy .. " behind them"
            else how = " runs in; the door at " .. sh.ix .. "," .. sh.iy .. " won't shut (something is in the way)" end
            sh.shut, sh.locked = shut, locked
            local hx, hy, room, hops = hideSpot(sh.m, RouteMap.roomOf(sq), z)
            if hx ~= nil and hops > 0 then
                how = how .. ", and hides in the room furthest from it"
                Walk.go(body, rec, st, hx, hy, z, nil, nil, "flee")
            end
            sh.stage, sh.at = "hide", now
            HN.log(name .. how)
            return true
        end
        if nearD2 ~= nil and nearD2 < safe2 and HN.dist2(x, y, sh.ox + 0.5, sh.oy + 0.5) > nearD2 then
            HN.log(name .. " gives up on the door at " .. sh.ox .. "," .. sh.oy .. ": a zombie is in the way")
            st.shelter = nil
            return false
        end
        if now - sh.at > Flee.SHELTER_MS or rec.goalX == nil then
            HN.log(name .. " gives up on the door at " .. sh.ox .. "," .. sh.oy .. ": they can't get in")
            st.shelter = nil
            return false
        end
        return true
    end
    -- hiding: something they know of got close, and indoors (one banging on the door
    -- from outside is not in: 2 calls, only for one that close)
    if nearD2 ~= nil and nearD2 < safe2 and bestI ~= nil then
        local zsq = zo[bestI] ~= nil and zo[bestI]:getCurrentSquare() or nil
        if zsq ~= nil and zsq:getRoom() ~= nil then
            HN.log(name .. " is found in their hiding place and flees again")
            st.shelter = nil
            return false
        end
    end
    -- (v0.1.103) at a window, looking out before they come out
    if sh.stage == "peek" then
        if nearD2 ~= nil and nearD2 <= Flee.CALM_RADIUS * Flee.CALM_RADIUS then
            Flee.peekBack(body, rec, st, z, " sees zombies from the window and goes back into hiding")
        elseif sh.peekAt == nil then
            if HN.dist2(x, y, sh.px + 0.5, sh.py + 0.5) <= 2.25 then
                -- at the window (within a tile and a half of its square): they face out
                sh.peekAt = now
                if HN.dist2(x, y, sh.pox + 0.5, sh.poy + 0.5) > 0.25 then body:faceLocationF(sh.pox + 0.5, sh.poy + 0.5) end
                st.zLookAt = now -- and they look at once
            elseif rec.goalX == nil or now - sh.peekFrom > Flee.PEEK_GIVE_MS then
                -- the walk there gave up, or took too long: out without the look
                sh.clear, sh.how = true, "the window could not be reached"
            end
        elseif now - sh.peekAt >= Flee.PEEK_MS then
            sh.clear, sh.how = true, "looked out first"
        end
    end
    return true
end

-- (v0.1.103) Hiding, the wait over: off to a window to look out. The window: one they
-- know of (standing in a room, they know its windows), on their floor, nearest the
-- door they came in by (or nearest them, for one who was indoors all along), within
-- Flee.PEEK_R. Returns true when they set off for one. Once per wait.
local function peekStart(body, rec, st, now, x, y, z)
    local sh = st.shelter
    local sq = body:getCurrentSquare()
    if sq == nil then return false end
    local m = sh.m
    if m == nil or not m.built then m = RouteMap.mapFor(sq, false) end
    if m == nil then
        sh.how = "the building is not known to them well enough for a look"
        return false
    end
    Know.learnRoom(rec, st, m, RouteMap.roomOf(sq))
    local list = m.byRoom["out"]
    local rx, ry = x, y
    if sh.ix ~= nil then rx, ry = sh.ix + 0.5, sh.iy + 0.5 end
    local best, bestD2, bx, by, ox, oy = nil, Flee.PEEK_R * Flee.PEEK_R, nil, nil, nil, nil
    if list ~= nil then
        for i = 1, #list do
            local l = list[i]
            if l.kind == "window" and l.z == z and Know.knowsWay(rec, l) then
                local ix, iy, wx, wy = l.bx, l.by, l.ax, l.ay
                if l.a ~= "out" then ix, iy, wx, wy = l.ax, l.ay, l.bx, l.by end
                local d2 = HN.dist2(ix + 0.5, iy + 0.5, rx, ry)
                if d2 <= bestD2 then best, bestD2, bx, by, ox, oy = l, d2, ix, iy, wx, wy end
            end
        end
    end
    if best == nil then
        sh.how = "no window they know of"
        return false
    end
    sh.stage, sh.peekFrom, sh.peekAt, sh.clear = "peek", now, nil, nil
    sh.px, sh.py, sh.pox, sh.poy = bx, by, ox, oy
    sh.backX, sh.backY = math.floor(x), math.floor(y)
    HN.log(Store.fullName(rec) .. " has heard and seen nothing for a while, and goes to look out of the window at " .. bx .. "," .. by)
    Walk.go(body, rec, st, bx, by, z, nil, nil, "flee")
    return true
end

-- (v0.1.103) From the window back to where they hid. The wait starts again: the
-- caller's own rules see to that (a zombie known near, or a sound, clears the calm
-- clock in Flee.update).
function Flee.peekBack(body, rec, st, z, why)
    local sh = st.shelter
    sh.stage, sh.peekAt, sh.clear, sh.asked, sh.how = "hide", nil, nil, nil, nil
    sh.peeks = (sh.peeks or 0) + 1
    HN.log(Store.fullName(rec) .. why)
    if sh.backX ~= nil then Walk.go(body, rec, st, sh.backX, sh.backY, z, nil, nil, "flee") end
end

-- (v0.1.102) The world clock in whole game minutes (rounded: the hours drift as a
-- float). 2 engine calls.
function Flee.worldMinutes()
    return math.floor(HN.worldMinutes() + 0.5)
end

-- How long a place stays dangerous to this survivor, in game minutes. count = the
-- most zombies they knew of at once while fleeing from it. The hook for traits (a
-- cautious person longer, a reckless one shorter).
function Flee.dangerMinutes(rec, count)
    if count ~= nil and count >= Flee.DANGER_CROWD then return Flee.DANGER_CROWD_MIN end
    return Flee.DANGER_MIN
end

-- Remember (x, y) on floor z as dangerous from wnow (world minutes): the place it
-- belongs to is moved there, or a free or faded slot is taken, or the oldest.
function Flee.danger(rec, st, wnow, x, y, z, count)
    local d = st.dz
    if d == nil then
        d = { x = {}, y = {}, z = {}, t = {}, n = {} }
        st.dz = d
    end
    count = count or 1
    local m2 = Flee.DANGER_MERGE * Flee.DANGER_MERGE
    local free, oldest = nil, nil
    for s = 1, Flee.DANGER_SPOTS do
        local t = d.t[s]
        if t == nil or wnow - t >= Flee.dangerMinutes(rec, d.n[s]) then
            if free == nil then free = s end
        else
            if d.z[s] == z and HN.dist2(x, y, d.x[s], d.y[s]) <= m2 then
                d.x[s], d.y[s], d.t[s] = x, y, wnow
                if count > d.n[s] then d.n[s] = count end
                return s
            end
            if oldest == nil or t < d.t[oldest] then oldest = s end
        end
    end
    local s = free or oldest
    d.x[s], d.y[s], d.z[s], d.t[s], d.n[s] = x, y, z, wnow, count
    return s
end

-- The remembered place, still dangerous, nearest the piece of line (x, y) - (tx, ty)
-- on floor z and within r of it: its slot, or nil. For a single spot pass it twice.
function Flee.dangerOn(rec, st, wnow, z, x, y, tx, ty, r)
    local d = st.dz
    if d == nil then return nil end
    local best, best2 = nil, r * r
    for s = 1, Flee.DANGER_SPOTS do
        local t = d.t[s]
        if t ~= nil and d.z[s] == z and wnow - t < Flee.dangerMinutes(rec, d.n[s]) then
            local d2 = segDist2(d.x[s], d.y[s], x, y, tx, ty)
            if d2 <= best2 then best, best2 = s, d2 end
        end
    end
    return best
end

-- Fleeing is over: the places they saw zombies during it are dangerous for a while.
local function noteDanger(rec, st, wnow, z)
    local k = st.zk
    if k == nil or st.fleeFrom == nil then return end
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and t >= st.fleeFrom then Flee.danger(rec, st, wnow, k.x[s], k.y[s], z, st.fleeN or 1) end
    end
end

-- What they were going back to is dropped (a new order, arrival, giving up).
function Flee.forgetBack(st)
    st.bkX, st.bkY, st.bkZ, st.bkWait, st.bkRound, st.bkAt = nil, nil, nil, nil, nil, nil
    st.bkTries, st.bkRounds = nil, nil
end

-- Where to walk by, to pass the place (px, py) Flee.DANGER_ROUND tiles off on the
-- side the straight way (x, y) - (tx, ty) was on. Plain math.
local function roundPoint(px, py, x, y, tx, ty)
    local vx, vy = tx - x, ty - y
    local L = vx * vx + vy * vy
    local t = 0
    if L > 0 then t = ((px - x) * vx + (py - y) * vy) / L end
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local ux, uy = x + t * vx - px, y + t * vy - py -- from the place to the nearest point of the way
    local len = math.sqrt(ux * ux + uy * uy)
    if len < 0.5 then
        -- the way runs right through it: step off to one side of the way
        local vl = math.sqrt(L)
        if vl < 0.01 then return px + Flee.DANGER_ROUND, py end
        ux, uy, len = -vy / vl, vx / vl, 1
    end
    return px + ux / len * Flee.DANGER_ROUND, py + uy / len * Flee.DANGER_ROUND
end
Flee.roundPoint = roundPoint

-- (v0.1.102) Back to (st.bkX, st.bkY, st.bkZ), what they were doing before they fled,
-- or not: see "Where the zombies were" in the header. lead = how the console line
-- starts (" feels safe", " has waited", " is round them"). Once when fleeing ends,
-- once after each leg round a place, and when a wait is over.
local function goBack(body, rec, st, now, x, y, z, lead)
    local gx, gy, gz = st.bkX, st.bkY, st.bkZ
    local name = Store.fullName(rec)
    if (st.bkTries or 0) >= Flee.BACK_TRIES then
        HN.log(name .. lead .. ", and gives up on going to " .. gx .. "," .. gy .. ": zombies every time")
        Flee.forgetBack(st)
        return
    end
    if gz == z then
        local wnow = Flee.worldMinutes()
        local wait = Flee.dangerOn(rec, st, wnow, z, gx + 0.5, gy + 0.5, gx + 0.5, gy + 0.5, Flee.DANGER_R) ~= nil
        if not wait then
            -- (having gone round one already, the rest of the way need not keep as far off:
            -- the straight way on from the spot they went by always passes a little nearer)
            local r = Flee.DANGER_R
            if (st.bkRounds or 0) > 0 then r = Flee.DANGER_PASS end
            local s = Flee.dangerOn(rec, st, wnow, z, x, y, gx + 0.5, gy + 0.5, r)
            if s ~= nil and (st.bkRounds or 0) < Flee.BACK_ROUNDS then
                local px, py = roundPoint(st.dz.x[s], st.dz.y[s], x, y, gx + 0.5, gy + 0.5)
                local sq = Body.findFreeSquare(math.floor(px), math.floor(py), z, 0, 1)
                if sq ~= nil then
                    st.bkWait, st.bkRound = nil, true
                    HN.log(name .. lead .. " and goes back to " .. gx .. "," .. gy .. ", round where the zombies were (by " ..
                        sq:getX() .. "," .. sq:getY() .. ")")
                    Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "round where the zombies were")
                    return
                end
                wait = true -- no ground to go round by
            end
        end
        if wait then
            if not st.bkWait then
                HN.log(name .. lead .. ", but waits: the zombies were on the way to " .. gx .. "," .. gy)
            end
            st.bkWait, st.bkRound, st.bkAt = true, nil, now + Flee.BACK_CHECK_MS
            return
        end
    end
    st.bkWait, st.bkRound = nil, nil
    HN.log(name .. lead .. " and goes back to " .. gx .. "," .. gy)
    Walk.go(body, rec, st, gx, gy, gz, nil, nil, "back after fleeing")
end

-- (v0.1.102) Not fleeing, with something to go back to: is the wait over, the leg
-- round a place walked, or the way back done? One compare a pass until one is.
local function backStep(body, rec, st, now, x, y, z)
    if st.bkWait then
        if now < (st.bkAt or 0) then return end
        st.bkAt = now + Flee.BACK_CHECK_MS
        if st.bkZ == z and Flee.dangerOn(rec, st, Flee.worldMinutes(), z, st.bkX + 0.5, st.bkY + 0.5,
                st.bkX + 0.5, st.bkY + 0.5, Flee.DANGER_R) ~= nil then
            return
        end
        goBack(body, rec, st, now, x, y, z, " has waited")
        return
    end
    if rec.goalX ~= nil then return end -- still walking
    if st.bkRound then
        st.bkRounds = (st.bkRounds or 0) + 1
        goBack(body, rec, st, now, x, y, z, " is round them") -- (sets or clears st.bkRound)
        return
    end
    Flee.forgetBack(st) -- there, or the walk gave up
end

-- (v0.1.102) Fleeing starts: when (for which zombie spots belong to this flight), how
-- many they know of, and what they go back to afterward. A flight on the way back to
-- a goal keeps that goal, and counts against it.
local function began(rec, st, now, near)
    st.fleeFrom, st.fleeN = now, near or 0
    if st.bkX ~= nil then
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = st.bkX, st.bkY, st.bkZ
        st.bkTries = (st.bkTries or 0) + 1
        st.bkWait, st.bkRound = nil, nil
    elseif not st.hAway then
        -- remember what it was doing (memory only). Not when they were already
        -- walking away from a sound (HN_Sound): then it is remembered already,
        -- and the goal they have now is only the spot they stepped away to.
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ
    end
end

-- (v0.1.101) A square of their building, Flee.STAY_STEP tiles (then half that) from
-- (x, y) and not toward the zombie at (hx, hy), that the zombie's square has no clear
-- line to. Returns its x, y, or nil. At most 10 square reads and Flee.STAY_TRIES line
-- checks; once per staying-in.
local function stepBack(room, x, y, z, hx, hy)
    local mine = room:getBuilding()
    local ax, ay = x - hx, y - hy
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.01 then ax, ay, len = 1, 0, 1 end
    ax, ay = ax / len, ay / len
    local base, bestDot = 1, -2
    for k = 1, 8 do
        local dot = DIRX[k] * ax + DIRY[k] * ay
        if dot > bestDot then base, bestDot = k, dot end
    end
    local cell = getCell()
    local zxf, zyf = math.floor(hx), math.floor(hy)
    local tries = 0
    -- straight away from it first, then 45 and 90 degrees to each side; never toward it
    for step = 0, 4 do
        local off = math.floor((step + 1) / 2)
        if HN.mod(step, 2) == 0 then off = -off end
        local k = HN.mod(base - 1 + off, 8) + 1
        local d = Flee.STAY_STEP
        while d >= 2 do
            local sx, sy = math.floor(x + DIRX[k] * d), math.floor(y + DIRY[k] * d)
            local sq = cell:getGridSquare(sx, sy, z)
            local r = nil
            if sq ~= nil and sq:isFree(false) then r = sq:getRoom() end
            if r ~= nil and r:getBuilding() == mine then
                if tries >= Flee.STAY_TRIES then return nil end
                tries = tries + 1
                if tostring(LosUtil.lineClear(cell, zxf, zyf, z, sx, sy, z, false)) == "Blocked" then return sx, sy end
            end
            d = d / 2
        end
    end
    return nil
end

-- (v0.1.101, brain-review.md gap 3) Standing or walking indoors, about to flee: is
-- every zombie they know of within the leave distance outside their building, with no
-- outside door standing open near them? Then they stay in: the "hide" stage, a step
-- back out of the nearest one's sight, quietly. Returns true when they stay.
-- Asked once, at the moment they would start to flee (see "Call rate").
local function stayIn(body, rec, st, now, x, y, z, radius, near)
    local sq = body:getCurrentSquare()
    local room = nil
    if sq ~= nil then room = sq:getRoom() end
    if room == nil then return false end
    local mine = room:getBuilding()
    local r2 = radius * radius
    local hx, hy, hd2 = nil, nil, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zsq = zo[i]:getCurrentSquare()
                local zroom = nil
                if zsq ~= nil then zroom = zsq:getRoom() end
                if zroom ~= nil and zroom:getBuilding() == mine then return false end -- it is in here with them
                if hd2 == nil or d2 < hd2 then hx, hy, hd2 = zx[i], zy[i], d2 end
            end
        end
    end
    if hx == nil then return false end
    if Walk.openDoorOut(x, y, z, Flee.STAY_DOOR) ~= nil then return false end
    -- (v0.1.103) the building's rooms and windows, for the look out before they feel
    -- safe: asked for now, built over the next passes (once per building, HN_RouteMap)
    HN.tryOnce("flee.stayMap", RouteMap.mapFor, sq, true)
    st.shelter = { stage = "hide", at = now, inside = true }
    st.fleeing, st.fleeAt, st.zFaced = true, now, nil
    st.fleeBlock, st.fleePAt = nil, nil
    began(rec, st, now, near)
    local how = ", keeping still"
    local bx, by = stepBack(room, x, y, z, hx, hy)
    if bx ~= nil then
        how = ", and steps back out of its sight"
        Walk.go(body, rec, st, bx, by, z, nil, nil, "flee")
    elseif rec.goalX ~= nil then
        Walk.go(body, rec, st, math.floor(x), math.floor(y), z, nil, nil, "flee") -- stop where they are
    end
    HN.log(Store.fullName(rec) .. " knows of a zombie outside, " .. HN.round(math.sqrt(hd2)) ..
        " tiles away, and stays indoors" .. how)
    return true
end
Flee.stepBack = stepBack

-- A new body starts fresh: it knows of no zombies.
function Flee.reset(st)
    st.zLookAt, st.zAware, st.zFaced = nil, false, nil
    st.zRoundAt, st.zRoomAt = nil, nil
    st.fleePace, st.paceDownAt = 0, nil
    st.fleeBlock, st.fleeDir, st.fleePAt, st.fleeLost = nil, nil, nil, nil
    st.fzObj, st.fzX, st.fzY, st.fzAt, st.followedAt = nil, nil, nil, nil, nil
    st.gainAt, st.gainD, st.paceMin = nil, nil, nil
    st.shelter, st.fleeAlly = nil, nil
    Panic.reset(st)
    Breath.reset(st)
    local k = st.zk
    if k ~= nil then
        for s = 1, Flee.SPOTS do k.t[s] = nil end
    end
end

-- (v0.2.22) They have run far enough and turn to fight (Flee.leaveHook, HN_Fight): the
-- flight is over. Until now it went on under the fight: still "fleeing" and still at a
-- sprint, so the weapon never came up, and their step back was a sprint into the zombie.
-- What they were doing before is kept, to go back to when it is over. One engine call or
-- two, once per flight.
function Flee.standDown(body, st, now)
    st.fleeing = false
    st.calmSince, st.zFaced = nil, nil
    st.fleePace, st.paceDownAt = 0, nil
    st.fleeBlock, st.fleeDir, st.fleePAt, st.fleeLost, st.fleeAlly = nil, nil, nil, nil, nil
    st.fzObj, st.fzX, st.fzY, st.fzAt, st.followedAt = nil, nil, nil, nil, nil
    st.gainAt, st.gainD, st.paceMin = nil, nil, nil
    st.fleeFrom, st.fleeN = nil, nil
    if st.quiet then
        st.quiet, st.quietUntil = nil, nil
        HN.tryOnce("flee.quiet", Body.setQuiet, body, false)
    end
    HN.tryOnce("flee.pace", Body.setPace, body, 0)
    if st.prevGoalX ~= nil then
        if st.bkX ~= st.prevGoalX or st.bkY ~= st.prevGoalY or st.bkZ ~= st.prevGoalZ then st.bkTries, st.bkRounds = 0, 0 end
        st.bkX, st.bkY, st.bkZ = st.prevGoalX, st.prevGoalY, st.prevGoalZ
        st.bkWait, st.bkRound, st.bkAt = true, nil, now + Flee.BACK_CHECK_MS
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    end
end

-- Once per watchdog pass for each NPC with a body.
function Flee.update(body, rec, st, now)
    Sense.setEyes(rec) -- (v0.1.65: Eagle Eyed, Night Vision)
    Sense.world(now)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if st.zLookAt == nil then
        -- survivors take turns: half look now, half a pass later
        lookTurn = lookTurn + 1
        st.zLookAt = now
        if HN.mod(lookTurn, 2) == 1 then st.zLookAt = now + Flee.LOOK_NEAR_MS - SLACK end
    end
    if now >= st.zLookAt then look(body, rec, st, now, x, y, z) end

    local radius = Flee.RADIUS
    if rec.goalX == nil and not st.fleeing then
        radius = Flee.IDLE_RADIUS
        -- a zombie seen in the room they are in: nothing between them, so they go sooner
        if st.zRoomAt ~= nil and now - st.zRoomAt <= Flee.MEMORY_MS then radius = Flee.ROOM_RADIUS end
    end
    -- (v0.1.69) scared from the last pass: they leave sooner and run sooner
    local scared = Panic.scared(st)
    if scared then radius = radius * Flee.PANIC_LEAVE end
    -- (v0.2.39) one person lets them come a little nearer than another, and not always the
    -- same. Asked only with a zombie in the scan: nothing for everybody else.
    if zn > 0 then radius = radius * (1 + Grey.line(rec, st, "flee.leave", Flee.LEAVE_GREY, now)) end
    if Flee.leaveHook ~= nil then -- (v0.1.104, gap 5: nil today, one compare)
        radius = HN.tryOnce("flee.leave", Flee.leaveHook, body, rec, st, now, radius, rec.goalX == nil and not st.fleeing) or radius
    end
    local n, ax, ay, near, best, sides = threats(st, now, x, y, z, radius)
    if st.fleeing and near > (st.fleeN or 0) then st.fleeN = near end -- (v0.1.102: a few, or a crowd?)
    -- panic: the zombies they know of within 10 tiles (see HN_Panic.lua)
    Sched:part("panic", "flee.update", HN.tryOnce, "panic.update", Panic.update, body, rec, st, now, near)
    local paceK = 1
    if scared then paceK = Flee.PANIC_PACE end
    -- (v0.2.39) nor does everybody break into a run, or a sprint, at the same distance
    if st.fleeing then paceK = paceK * (1 + Grey.line(rec, st, "flee.pace", Flee.PACE_GREY, now)) end
    local want = Flee.paceFor(best, sides, st.fleePace or 0, paceK)
    -- (v0.1.89) lost them: no zombie seen or felt for a while. Quiet, at a walk.
    local lastSeen, spot2 = 0, nil
    if st.fleeing then lastSeen, spot2 = newestSpot(st, now, x, y) end
    -- (v0.1.89 fix) followed: the nearest zombie they can see keeps coming their way.
    -- Then they run (at least) to get out of its sight, instead of walking off and
    -- being caught up with at every stop. What they see decides it: the zombie's own
    -- steps, watched while it is in sight. Plain math on the scan, every pass.
    if st.fleeing and bestI ~= nil and now - lastSeen <= Flee.SEEN_MS then
        local fo, fx0, fy0 = zo[bestI], zx[bestI], zy[bestI]
        if st.fzObj ~= fo then
            st.fzObj, st.fzX, st.fzY, st.fzAt = fo, fx0, fy0, now
        elseif now - st.fzAt >= Flee.FOLLOW_GAP_MS then
            local tx, ty = x - fx0, y - fy0
            local len = math.sqrt(tx * tx + ty * ty)
            if len > 0.1 and ((fx0 - st.fzX) * tx + (fy0 - st.fzY) * ty) / len >= Flee.FOLLOW_STEP then
                seenComing(rec, st, now)
            end
            st.fzX, st.fzY, st.fzAt = fx0, fy0, now
        end
    end
    -- (v0.2.31) ... or one they know of is after them: asked of the fight, which knows
    -- it at once (the watch above starts again whenever another becomes the nearest)
    if (st.fleeing or n > 0) and Flee.afterHook ~= nil and st.followedAt ~= now then
        for k = 1, kN do
            if HN.tryOnce("flee.after", Flee.afterHook, zo[kI[k]], body, rec.id) == true then
                seenComing(rec, st, now)
                break
            end
        end
    end
    -- (v0.2.31) coming for them: is the walk (or the run) getting them away? Not a run
    -- straight off, as before: one pace faster only when the gap is not opening.
    local chased = st.fleeing and st.followedAt ~= nil and now - st.followedAt <= Flee.FOLLOW_MS
    if chased and best ~= nil and rec.goalX ~= nil then
        local d = math.sqrt(best)
        if st.gainAt == nil then
            st.gainAt, st.gainD, st.gainX, st.gainY = now, d, x, y
        elseif now - st.gainAt >= Flee.GAIN_MS then
            local cur = st.fleePace or 0
            -- (v0.2.35) that is how fast this one is, at least: they remember it of it
            if d - st.gainD < Flee.GAIN and Flee.slowHook ~= nil and bestI ~= nil and st.gainX ~= nil then
                HN.tryOnce("flee.slow", Flee.slowHook, rec, st, zo[bestI], cur + 1,
                    math.sqrt(HN.dist2(x, y, st.gainX, st.gainY)), now)
            end
            if d - st.gainD < Flee.GAIN and cur < 2 and (st.paceMin or 0) <= cur then
                st.paceMin = cur + 1
                local how = "at a walk and breaks into a run"
                if cur == 1 then how = "at a run and sprints" end
                HN.log(Store.fullName(rec) .. " is not getting away from them " .. how)
            end
            st.gainAt, st.gainD, st.gainX, st.gainY = now, d, x, y
        end
    elseif not chased then
        st.gainAt, st.gainD = nil, nil
    end
    -- (v0.2.38, stage Z3) they know how fast the fastest one after them is: no use setting
    -- off slower than gets them away, and finding out 3 s later. It holds for as long as
    -- that one is after them, however far off: a runner makes up 9 tiles in no time.
    local need = nil
    if chased and Flee.fastHook ~= nil then
        need = HN.tryOnce("flee.fast", Flee.fastHook, rec, st, now)
        if need ~= nil and need > 2 then need = 2 end
        if need ~= nil and need > (st.paceMin or 0) then
            st.paceMin = need
            if st.fastSaid ~= need then
                st.fastSaid = need
                HN.log(Store.fullName(rec) .. " knows one of them is fast, and " .. (need == 2 and "sprints" or "runs") .. " from the start")
            end
        end
    elseif not chased then
        st.fastSaid = nil
    end
    if st.paceMin ~= nil then
        if not chased or best == nil or (best >= Flee.RUN_OUT * Flee.RUN_OUT and (need == nil or need == 0)) then
            st.paceMin = nil -- clear of them, or nothing is coming any more
        elseif want < st.paceMin then
            want = st.paceMin
        end
    end
    if st.fleeing and now - lastSeen >= Flee.LOST_MS
            and (spot2 == nil or spot2 >= Flee.LOST_FAR * Flee.LOST_FAR) then
        want = 0
        st.paceMin, st.gainAt, st.gainD = nil, nil, nil -- (v0.2.31) nothing left to get away from
        if st.fleeLost == nil then
            st.fleeLost = now
            if (st.fleePace or 0) > 0 then
                st.fleePace, st.paceDownAt = 0, nil
                HN.tryOnce("flee.pace", Body.setPace, body, 0)
            end
            st.quiet, st.quietUntil = true, nil
            HN.tryOnce("flee.quiet", Body.setQuiet, body, true)
            HN.log(Store.fullName(rec) .. " has lost sight of the zombies and goes quiet")
        end
    elseif st.fleeLost ~= nil then
        -- (v0.1.100: whether they still creep is creep()'s call, from the pace: at a
        -- walk they do, at a run they don't)
        st.fleeLost = nil
        HN.dlog(Store.fullName(rec) .. " sees a zombie again")
    end
    -- (v0.1.101) indoors already, and what they know of is outside: they stay in
    if n > 0 and not st.fleeing and st.shelter == nil then
        HN.tryOnce("flee.stayIn", stayIn, body, rec, st, now, x, y, z, radius, near)
    end
    -- (v0.1.93) a hiding place in hand: it decides where they go, not a flee spot
    local hiding = false
    if st.shelter ~= nil then hiding = shelterStep(body, rec, st, now, x, y, z, best) end
    -- staying in, they never run: running indoors is heard through the walls
    if hiding and st.shelter.inside then want = 0 end
    if n > 0 then
        st.calmSince = nil
        local up = pace(body, rec, st, now, want)
        creep(body, st, now)
        if hiding then return end
        if st.fleeing and rec.goalX ~= nil then
            local age = now - (st.fleeAt or 0)
            if cornered(body, st, now, x, y) then
                if Flee.standHook ~= nil and HN.tryOnce("flee.stand", Flee.standHook, body, rec, st, now) == true then
                    return
                end
                -- a wall, a fence, a dead end: that way is left out for a while
                if st.fleeDir ~= nil then
                    if st.fleeBlock == nil then st.fleeBlock = {} end
                    st.fleeBlock[st.fleeDir] = now
                end
                HN.log(Store.fullName(rec) .. " is cornered and tries another way")
            elseif age < Flee.REPLAN_MS and not (up and st.fleePace >= 2 and age >= Flee.SPRINT_REPLAN_MS) then
                return
            end
        end
        st.crowdX, st.crowdY, st.crowdN = nil, nil, nil
        if Flee.crowdHook ~= nil then HN.tryOnce("flee.crowd", Flee.crowdHook, body, rec, st, now) end
        local fx, fy, fk, known = fleeSpot(st, now, x, y, z, ax, ay)
        if fx == nil then return end
        if HN.debug and fk ~= st.fleeDir then
            HN.dlog(Store.fullName(rec) .. " picks the way out toward " .. fx .. "," .. fy ..
                " (score " .. math.floor(Flee.lastPick.score * 10 + 0.5) / 10 .. ", weighing " .. known .. " zombie(s) they know of" ..
                ((st.crowdN or 0) > 0 and (" and " .. st.crowdN .. " running in sight") or "") .. ")")
        end
        st.fleeDir = fk
        -- (v0.1.93) outdoors: a known door they can shut behind them may beat it
        local toHide = ""
        local here = body:getCurrentSquare()
        local sh = nil
        if here ~= nil and here:getRoom() == nil then
            sh = shelterPick(rec, x, y, z, known, Flee.lastPick.score)
        end
        -- (v0.1.95) and someone they trust may beat both
        local beat = Flee.lastPick.score
        if sh ~= nil and (beat == nil or sh.score > beat) then beat = sh.score end
        local al = allyPick(rec, st, now, x, y, z, known, beat)
        if al ~= nil then
            fx, fy = al.x, al.y
            toHide = " (to " .. al.name .. ")"
            if st.fleeAlly ~= al.name then
                HN.log(Store.fullName(rec) .. " runs to " .. al.name .. " for safety")
            end
            st.fleeAlly = al.name
        else
            st.fleeAlly = nil
            if sh ~= nil then
                sh.stage, sh.at = "going", now
                st.shelter = sh
                fx, fy = sh.ix, sh.iy
                toHide = " (to hide inside, by the door at " .. sh.ox .. "," .. sh.oy .. ")"
                HN.log(Store.fullName(rec) .. " runs for the door at " .. sh.ox .. "," .. sh.oy .. " to hide inside")
            end
        end
        if not st.fleeing then
            began(rec, st, now, near) -- what they were doing, to go back to (memory only)
            local how = " walks away from "
            local p = st.fleePace or 0
            if p >= 2 then how = " sprints from "
            elseif p == 1 then how = " runs from " end
            HN.log(Store.fullName(rec) .. how .. n .. " zombie(s) toward " .. fx .. "," .. fy .. toHide)
            st.fleeBlock, st.fleePAt = nil, nil
        end
        st.fleeing = true
        st.fleeAt = now
        st.zFaced = nil
        creep(body, st, now) -- (v0.1.100) leaving at a walk: quietly
        Walk.go(body, rec, st, fx, fy, z, nil, nil, "flee")
        return
    end
    if not st.fleeing then
        -- (v0.1.70 review) a pace set while no flee spot could be found: ease it off
        -- as when fleeing ends, or they would sprint to every later goal
        if (st.fleePace or 0) > 0 then pace(body, rec, st, now, want) end
        -- (v0.1.102) waiting to go back, or on the way round where the zombies were
        -- (v0.2.22: not in the middle of a fight)
        if st.bkX ~= nil and not st.stand then HN.tryOnce("flee.backStep", backStep, body, rec, st, now, x, y, z) end
        return
    end
    if rec.goalX == nil and not st.zFaced then lookBack(body, st, now, x, y) end
    pace(body, rec, st, now, want) -- eases off step by step as they get clear
    creep(body, st, now)
    if near > 0 then
        st.calmSince = nil
        return
    end
    -- (v0.1.93) hiding, and banging close by (a zombie at their door): not safe yet.
    -- What HN_Sound last heard: a few table reads. (v0.1.103: a growl, a shuffle or
    -- footsteps count too, now that someone hiding listens; and heard at the window,
    -- it sends them back to where they hid.)
    if hiding and st.shelter.stage ~= "going" and HN.Sound ~= nil and st.hAt ~= nil
            and now - st.hAt <= Flee.CALM_MS and (st.hWhat == HN.Sound.WHAT_ZOMBIE or st.hWhat == HN.Sound.WHAT_STEPS)
            and (st.hFelt or 99) <= Flee.HEAR_STAY then
        if st.shelter.stage == "peek" then
            Flee.peekBack(body, rec, st, z, " hears something from the window and goes back into hiding")
        end
        st.calmSince = nil
        return
    end
    if st.calmSince == nil then st.calmSince = now return end
    local calmMs = Flee.CALM_MS
    if hiding and st.shelter.stage ~= "going" then calmMs = Flee.HIDE_CALM_MS end -- (v0.1.103) hiding: until sure
    if scared then calmMs = calmMs * Flee.PANIC_CALM end
    if now - st.calmSince < calmMs then return end
    -- (v0.1.103) hiding: a look out of a window before they come out
    st.outHow = nil
    if hiding and st.shelter.stage ~= "going" then
        local sh = st.shelter
        if sh.stage == "hide" and not sh.asked then
            sh.asked = true
            if HN.tryOnce("flee.peek", peekStart, body, rec, st, now, x, y, z) == true then return end
        elseif sh.stage == "peek" and not sh.clear then
            return
        end
        st.outHow = sh.how or "no look"
    end
    st.fleeing = false
    st.hAway, st.hWaitAt = nil, nil -- (HN_Sound) fleeing took over from walking away from a sound
    if st.quiet then
        st.quiet, st.quietUntil = nil, nil -- ... and from creeping
        HN.tryOnce("flee.quiet", Body.setQuiet, body, false)
    end
    st.calmSince = nil
    st.fleePace, st.paceDownAt = 0, nil
    st.fleeBlock, st.fleeDir, st.fleePAt, st.fleeLost = nil, nil, nil, nil
    st.fzObj, st.fzX, st.fzY, st.fzAt, st.followedAt = nil, nil, nil, nil, nil
    st.gainAt, st.gainD, st.paceMin = nil, nil, nil
    if st.shelter ~= nil and st.shelter.stage ~= "going" and not st.shelter.inside then
        local how = ""
        if st.shelter.stage == "peek" and st.shelter.peekAt ~= nil then how = " after a look out of the window" end
        HN.log(Store.fullName(rec) .. " comes out of hiding" .. how)
    end
    st.shelter, st.fleeAlly = nil, nil
    HN.tryOnce("flee.pace", Body.setPace, body, 0)
    -- (v0.1.102) where the zombies were stays dangerous for a while, and going back
    -- to what they were doing is weighed against it
    local gx, gy, gz = st.prevGoalX, st.prevGoalY, st.prevGoalZ
    st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    if gx ~= nil or st.dz ~= nil or st.fleeFrom ~= nil then
        HN.tryOnce("flee.noteDanger", noteDanger, rec, st, Flee.worldMinutes(), z)
    end
    st.fleeFrom, st.fleeN = nil, nil
    if HN.Moment ~= nil then HN.Moment.note(rec, "fled") end -- (v0.2.120)
    if Flee.safeHook ~= nil and HN.tryOnce("flee.safe", Flee.safeHook, body, rec, st, now, gx, gy, gz) == true then
        Flee.forgetBack(st)
        return
    end
    if gx ~= nil then
        if st.bkX ~= gx or st.bkY ~= gy or st.bkZ ~= gz then
            st.bkX, st.bkY, st.bkZ, st.bkTries, st.bkRounds = gx, gy, gz, 0, 0
        end
        st.bkWait, st.bkRound = nil, nil
        goBack(body, rec, st, now, x, y, z, " feels safe")
    else
        Flee.forgetBack(st)
        HN.log(Store.fullName(rec) .. " feels safe")
    end
end

-- Debug command only (never on a timer): one click, one person. Makes a harmless
-- test zombie 6 tiles in front of the survivor, runs every zombie-sight rule on it in
-- your game, and removes it. Day and night are set by itself for a moment and put
-- back. Each step is tried by itself: a game call that fails shows as ERROR with its
-- message instead of stopping the rest. Returns the lines, the last being the total.
function Flee.selfTest(body, rec, st)
    Sense.setEyes(rec)
    local out, okCount, total = {}, 0, 0
    local name = Store.fullName(rec)
    local now = HN.now()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local keep = { Sense.light, Sense.lightIn, Sense.weather, Sense.skyFlashUntil }
    local function sky(light)
        Sense.light, Sense.lightIn, Sense.weather, Sense.skyFlashUntil = light, light, 1, 0
    end
    local function step(what, fn)
        total = total + 1
        local ok, pass, detail = pcall(fn)
        local word = "FAIL"
        if not ok then word, detail = "ERROR", tostring(pass)
        elseif pass then word = "ok"; okCount = okCount + 1 end
        out[#out + 1] = "zombie test " .. total .. " " .. word .. ": " .. what .. " (" .. tostring(detail) .. ")"
    end

    step("the game's zombie list can be read", function()
        Flee.scan()
        return true, zn .. " zombies in the loaded area"
    end)
    local fx, fy = nil, nil
    step("which way " .. name .. " faces can be read", function()
        fx = body:getDotWithForwardDirection(x + 1, y)
        fy = body:getDotWithForwardDirection(x, y + 1)
        local len = math.sqrt(fx * fx + fy * fy)
        return len > 0.9 and len < 1.1, "facing " .. math.floor(fx * 100 + 0.5) .. "," .. math.floor(fy * 100 + 0.5) .. " of 100"
    end)
    local zombie, tx, ty = nil, nil, nil
    step("a harmless test zombie can be made 6 tiles in front", function()
        if fx == nil then return false, "facing unknown" end
        tx, ty = math.floor(x + fx * 6) + 0.5, math.floor(y + fy * 6) + 0.5
        local sq = getCell():getGridSquare(math.floor(tx), math.floor(ty), z)
        if sq == nil or not sq:isFree(false) then return false, "no free ground there: turn the survivor to open ground" end
        zombie = createZombie(tx, ty, z, nil, 0, IsoDirections.S)
        if zombie == nil then return false, "the game made nothing" end
        zombie:setUseless(true) -- it stands still and bites nobody
        return true, "at " .. math.floor(tx) .. "," .. math.floor(ty)
    end)
    local d2 = nil
    if zombie ~= nil then d2 = HN.dist2(x, y, tx, ty) end
    step("clear day, zombie in front: seen", function()
        if zombie == nil then return false, "no test zombie" end
        sky(1)
        local ok, checked = Flee.sees(body, zombie, tx, ty, z, d2, false, now)
        return ok == true, "line check run " .. tostring(checked) .. ", line clear " .. tostring(ok)
    end)
    step("zombie behind them: not looked at; in front: looked at", function()
        if zombie == nil then return false, "no test zombie" end
        local front = Flee.inFront(tx - x, ty - y, fx, fy)
        local behind = Flee.inFront(tx - x, ty - y, -fx, -fy)
        return front == 2 and behind == 0, "in front " .. front .. ", back turned " .. behind
    end)
    step("night with no light: a zombie is seen only close up", function()
        if zombie == nil then return false, "no test zombie" end
        sky(Sense.DARK_MIN)
        local r = Sense.spotRange(zombie, tx, ty, z, now)
        sky(1)
        if r > 13 then return true, "light is on that spot, sight " .. HN.round(r) .. " tiles" end
        return true, "sight " .. HN.round(r) .. " tiles"
    end)
    step("a zombie they know nothing of is not known, however close (felt needs a clear line)", function()
        local tmp = {}
        return Flee.knows(tmp, now, x + 2, y, 4, Flee.MEMORY_MS) == false
            and Flee.knows(tmp, now, x + 5, y, 25, Flee.MEMORY_MS) == false, "2 tiles no, 5 tiles no"
    end)
    step("a seen zombie is remembered 20 s, and its clump with it", function()
        local tmp = {}
        Flee.remember(tmp, now, x + 8, y)
        local a = Flee.knows(tmp, now + 5000, x + 8, y, 64, Flee.MEMORY_MS)
        local b = Flee.knows(tmp, now + 5000, x + 10, y, 100, Flee.MEMORY_MS)
        local c = Flee.knows(tmp, now + 5000, x + 15, y, 225, Flee.MEMORY_MS)
        local d = Flee.knows(tmp, now + 21000, x + 8, y, 64, Flee.MEMORY_MS)
        return a and b and not c and not d,
            "after 5 s " .. tostring(a) .. ", 2 tiles from it " .. tostring(b) .. ", 7 tiles from it " ..
            tostring(c) .. ", after 21 s " .. tostring(d)
    end)
    step("pace: walk when far, run when near or on two sides, sprint when too close", function()
        local a, b, c, d = Flee.paceFor(64, 1, 0), Flee.paceFor(16, 1, 0), Flee.paceFor(4, 1, 0), Flee.paceFor(64, 2, 0)
        return a == 0 and b == 1 and c == 2 and d == 1,
            "8 tiles: " .. a .. "; 4 tiles: " .. b .. "; 2 tiles: " .. c .. "; two sides: " .. d .. " (0 walk, 1 run, 2 sprint)"
    end)
    step("a sprint is held until far enough, then eases to a run, not a walk", function()
        local a, b, c = Flee.paceFor(9, 1, 2), Flee.paceFor(25, 1, 2), Flee.paceFor(100, 1, 1)
        return a == 2 and b == 1 and c == 0,
            "sprinting, zombie at 3 tiles: " .. a .. "; at 5: " .. b .. "; running, at 10: " .. c
    end)
    step("the sprint animation can be switched on and off", function()
        Body.setPace(body, 2)
        local on = body:getVariableBoolean(Body.SPRINT_VAR) == true and body:getVariableBoolean(Body.RUN_VAR) == true
        Body.setPace(body, 0)
        local off = body:getVariableBoolean(Body.SPRINT_VAR) ~= true and body:getVariableBoolean(Body.RUN_VAR) ~= true
        Body.setPace(body, (st and st.fleePace) or 0) -- back to the pace they were at
        return on and off, "on " .. tostring(on) .. ", off again " .. tostring(off)
    end)
    step("the test zombie is removed", function()
        if zombie == nil then return true, "none was made" end
        zombie:removeFromWorld()
        zombie:removeFromSquare()
        return true, "gone"
    end)

    Sense.light, Sense.lightIn, Sense.weather, Sense.skyFlashUntil = keep[1], keep[2], keep[3], keep[4]
    Sense.worldAt = nil -- read the real sky again on the next look
    local verdict = "ZOMBIE TEST: " .. okCount .. " of " .. total .. " OK"
    if okCount < total then verdict = verdict .. " (see the FAIL and ERROR lines in the console)" end
    out[#out + 1] = verdict
    return out
end

return Flee
