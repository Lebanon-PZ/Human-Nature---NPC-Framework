# Pathfinding and sight: how the module is put together

Reference for Human Nature v0.1.46. Read this before touching who-sees-whom or zombies following survivors. It says where each rule lives, what data it keeps, how often it runs, and which game facts it leans on. The reasons and history are in `chasing-plan.md`, `perception-plan.md`, `LESSONS.md` (lessons 29 to 42) and the header comment of each file.

How survivors themselves walk (routes, doors, windows, stuck checks) is a different module: see `pathfinding-plan.md` and `HN_Walk.lua`, `HN_Move.lua`, `HN_RouteMap.lua`.

## 1. In simple words

There are three kinds of "seeing", each in its own file:

| Who senses whom | File | What comes of it |
| --- | --- | --- |
| A zombie senses a survivor | `HN_Chase.lua` | The zombie follows them, then forgets them |
| A survivor senses a zombie | `HN_Flee.lua` | The survivor leaves, runs or sprints |
| A survivor sees a player | `HN_Sense.lua` | The survivor turns to look; light and weather numbers shared by all |

All three work the same way:

1. Plain math first (distance, same floor), on numbers already read.
2. Then cheap game calls (which way is it facing?).
3. The line check (`CanSee`, is there a wall between?) last, and capped.

Nothing runs every frame. Everything rides on the watchdog's one pass a second.

## 2. Files

All in `Contents/mods/HumanNature/common/media/lua/shared/HumanNature/`.

| File | Role in this module |
| --- | --- |
| `HN_Runtime.lua` | The watchdog. Registers everything below as scheduler jobs, in a fixed order, once a second of game time. |
| `HN_Sched.lua` | The scheduler (v0.1.105): the one OnTick hook, the 2 ms budget, staggering survivors across the second, job timings, the mod's clock read (`HN.tick`, in `HN_Core.lua`). |
| `HN_Flee.lua` | The one shared zombie scan. Survivors knowing about zombies, leaving, pace. `Flee.inFront` (the facing math everyone uses). |
| `HN_Chase.lua` | Zombies noticing survivors, following them, memory. Zombie sight sums. The chase test. |
| `HN_Sense.lua` | Survivors seeing players. Light and weather for survivors' eyes (`Sense.world`, `Sense.spotRange`). |
| `HN_Body.lua` | `setPace` (walk, run, sprint), `isAlive`. |
| `HN_Walk.lua` | Flee orders go through `Walk.go`. |

Who requires whom: `HN_Chase` requires `HN_Flee` (for the scan and `inFront`) and `HN_Store`. `HN_Flee` requires `HN_Sense`. `HN_Runtime` requires all. Nothing requires `HN_Runtime`.

## 3. One watchdog pass, in order

Since v0.1.105 these are scheduler jobs (`HN_Sched.lua`, registered at the end of the loop section of `HN_Runtime.lua`), once a second of game time (since v0.1.55; see "Clocks"). Steps 1 to 5 are jobs for everyone, run in that order in one frame. Step 6 is a group of per-survivor jobs: the group visits **one survivor at a time, spread across the second** (40 survivors = one every 25 ms), and runs the list below for that survivor before the next. All of it shares a 2 ms budget a frame; what doesn't fit waits for the next frame. On fast-forward a survivor is visited at most 10 times a real second (as before).

1. Read the players (`players` job). `now` is the mod's clock, `HN.now()`. Player positions are read again, at most once a frame, in a frame where a survivor's turn comes (`freshPlayers`), so a survivor late in the second sees where you are now.
2. (Before v0.1.55 a pause check here moved every stored time on. The game-time clock made it unneeded.)
3. Chase test step (only while the debug test runs; `debug tests` job).
4. `Flee.scan()`: one walk over the game's zombie list into reused arrays, and the line-check budget for the second (only if any survivor has a body). A survivor whose turn comes when the scan is over half a second old re-reads the positions first (`Flee.fresh`; not the budget): at most 2 scans a second.
5. `Chase.update(now, RT.bodies, RT.walk)`: look after zombies that are already following.
6. For each survivor with a body (one job each, in this order; `body` first checks the body is still there and in range, and if not the rest skip this survivor):
   - `Flee.update`: who do I see, should I leave, how fast
   - `Chase.notice`: do zombies near me notice me
   - `Sound.steps`: footstep noise zombies can hear (every 2 s; see `sound-plan.md`). Since v0.1.62 it also tells `HN_Learn` what they did these 2 s, for XP (running, creeping past zombies it reads from the shared scan; a zombie in a chase seat for them, `Chase.chasing`, doesn't count)
   - `Sound.zombies`: do I hear a zombie I can't see (every 1 or 2 s; not while fleeing, except, since v0.1.103, while hiding). May turn them or walk them a few tiles away
   - `Sound.cough`: a cough or sneeze now and then (one roll a minute)
   - `Sound.hear`: did I hear a new noise (one compare when nothing is new); a standing survivor turns toward it if it is a zombie or feels within 8 tiles (`Sound.turnTo`, v0.2.23: not for faint sounds or animals, not while standing their ground)
   - `Sense.update`: do I see a player
   - walking upkeep

The order matters. `Flee.update` sets the survivor's pace (`st.fleePace`) before `Sound.steps` reads it to pick walk, run or sprint noise. `Chase.update` runs before the survivors so the line-check budget is fresh.

Each job is guarded by the scheduler: the first error logs one line, the 3rd switches that job off for the session (one more line, and `HN.disabled[name]`). Calls inside a job keep their own `HN.tryOnce` guards (panic, breath, the tests). Every job is timed by name: test window "Show job timings", or `HumanNature.jobs()` in the Lua console.

## 4. Shared pieces

**The zombie scan** (`Flee.scan`). Fills `zx, zy, zz, zo` (x, y, floor, the zombie itself) and `zn` (how many). Skips dead, fake-dead and useless zombies; our own bodies and test bodies are useless, so they are skipped too. Others read it with `Flee.zombies()`, which returns `zn, zx, zy, zz, zo`. Read only, and only until the next scan.

**Facing** (`Flee.inFront(dx, dy, fx, fy)`). Returns 0 behind, 1 edge of view, 2 in front. `fx, fy` come from two game calls: `obj:getDotWithForwardDirection(x + 1, y)` and `(x, y + 1)`.

**The survivor's state table** (`st`, from `RT.walkState(id)`, this session only, never saved). Fields this module uses:

| Field | Set by | Meaning |
| --- | --- | --- |
| `zk` | Flee | known zombie spots: `{ x = {}, y = {}, t = {} }`, 6 slots |
| `zLookAt`, `zAware`, `zFaced` | Flee | next look time, "knows of a zombie", turned to look back |
| `fleeing`, `fleeAt`, `fleePace`, `paceDownAt`, `calmSince` | Flee | leaving, last flee order, pace 0/1/2, easing off, calm timer |
| `fleeTurn`, `fleeTurnAt`, `fleePAt`, `fleePX`, `fleePY` | Flee | cornered: which way was tried, and the progress check |
| `prevGoalX/Y/Z` | Flee, Sound | what they were doing before fleeing, or before walking away from a sound |
| `dz`, `fleeFrom`, `fleeN` | Flee | dangerous places (where they fled from zombies), when this flight began, the most zombies known at once in it |
| `bkX/Y/Z`, `bkWait`, `bkRound`, `bkAt`, `bkTries`, `bkRounds` | Flee | the goal they are going back to after fleeing; waiting; on a leg round a place; next "still dangerous?" check; times scared off; legs walked |
| `hAway`, `hAwayAt`, `hCloseAt` | Sound | walking away from a heard zombie; while `hAway` is set Flee keeps the goal already remembered |
| `hAt`, `hWhat`, `hFelt`, `hX/Y/Z`, `hzX/Y/Z`, `hzAt` | Sound | the last thing heard, and the last zombie heard |
| `cNoticeAt` | Chase | next "do zombies notice me" check |
| `cSweep`, `cFloor2` | Chase | every other check looks past the zombies tried last time |
| `senseAt`, `seesPlayer`, `seenAt`, `seenX/Y/Z`, ... | Sense | seeing the player |

**Clocks.** One, since v0.1.55: game time, `HN.now()` in `HN_Core.lua`. Every timer and memory reads it.

- `HN.now()` = real time + `HN.offset`. `HN.tick`, once per brain pass, moves the offset: on fast-forward it adds the gap since the last pass (speed - 1) times (`GameTime.getTrueMultiplier`: 1, 5, 20, 40); in a pause, or after no pass for over 3 s (`OnTick` does not fire while paused), it takes the whole gap off. At normal speed with no pause the offset is 0.
- Chase's memory clock (`clock` in `HN_Chase.lua`) adds the game time between its passes.
- Real time stays only for the spawn guard, build timing, the load line and test delays (`RT.after`).
- **Pace.** A brain pass every 15 frames at normal speed; on fast-forward every 15 / speed frames, never under 6 (10 a second at 60 fps). The watchdog runs when 875 ms of game time have passed since the last one: about every 4th brain pass at x1, 5 a second at x5, every brain pass at x20 and x40 (covering 2 or 4 game seconds; `HN.watchGap`). A pass costs the same at any speed; only their number grows, at most 2.5 times.

## 5. Zombies sense survivors (`HN_Chase.lua`)

### 5.1 Noticing: `Chase.notice(body, rec, st, now)`

Runs per survivor every 2 s (`NOTICE_MS`), half the survivors on each pass.

1. Stop if 40 zombies chase already (`MAX`) or 8 chase this survivor (`PER_SURVIVOR`).
2. Plain math over the scan: same floor, within the furthest sight any zombie may have, not already chasing, not the chase test's zombie. Keep the nearest 3 (`PER_NOTICE`). Every other check starts past the furthest one tried last time (`cSweep`, `cFloor2`), so three hopeless near zombies can't block one further off.
3. For each of the 3, cheapest first:
   - `getTarget() ~= nil`: it is after a player. Skip it. Never pull a zombie off a player.
   - (Before v0.1.64: within 3 tiles from any side, otherwise front half, yes or no.)
   - Since v0.1.64, the game's chance roll (`IsoZombie.spottedNew`; Joe's call 5): eating check (half its sight), then `Chase.spotTick` works out the game's chance per tick from facing (never with its back to them past 0.45 tiles; x32 when they are dead ahead), the light on their square, x3 within about 4.5 tiles unless they creep, the Sneaking share when they creep (level 0 0.95 to 10 0.4, x1.2), sight kind (Eagle x2.5, Poor x0.45), inactive (x0.25), Inconspicuous x0.8, Conspicuous x1.2, eating x0.5; then `/400`. One look stands for the ticks of the time since the last (2 s = 96 ticks): `1 - (1 - chance) ^ ticks`, one roll (`Chase.roll`). Then the line check.
   - Line check: `body:CanSee(zombie)`. At most 20 a pass for everyone (`PER_PASS`); whoever got none is first next pass.
4. Noticed: the zombie takes a seat (see 5.4). Log: `a zombie notices <name>, N tiles away`.

### 5.2 How far a zombie sees: `Chase.world(now)`

Read once every 10 s for everyone. The game's own sums (`IsoZombie.updateVisionRadius`, `getVisionRadiusAdjusted`):

```
tiles = 20 - the larger of (darkness x 5) and (rain x 2.5 + fog x 7)
Eagle x 1.75, Poor x 0.35, eating a body x 0.5
then kept between 10 and 20
darkness = 1 - the smaller of daylight and ambient light
```

| Sight | Clear day | Full night | Thickest fog | Eating, day |
| --- | --- | --- | --- | --- |
| Eagle | 20 | 20 | 20 | 17.5 |
| Normal | 20 | 15 | 13 | 10 |
| Poor | 10 | 10 | 10 | 10 |

Results: `sightR[1..3]` and `sightEat[1..3]` (1 Eagle, 2 Normal, 3 Poor). `Chase.sightRange(kind, eating)` reads them.

**Which kind a zombie is** (`Chase.sightOf(zombie)`): from `SandboxVars.ZombieLore.Sight`. 1, 2, 3 are fixed for everyone. 4 (Random) and 5 (Random between Normal and Poor) are rolled per zombie by the game into a field a mod can't read outside debug mode. So for 4 and 5 we take `zombie:getID() % 3 + 1` or `% 2 + 2`: a steady answer per zombie with the same spread, but not the game's own roll.

**Inactive zombies:** `getGameTime():isZombieInactivityPhase()`, the same answer for every zombie (the world's Day/Night Zombie Speed Effect). While true the chance is x0.25 (v0.1.64; before, a look worked 25 times in 100).

**The hook for later:** `Chase.stealth(body, rec, st)` returns the share of a zombie's sight range that works on this survivor. Always 1: since v0.1.64 sneaking works through the chance, as in the game, not through range. Crouching behind something low (the game's `getObstacleMod`) would go in the chance.

### 5.3 Following and forgetting: `Chase.update(now, bodies, states)`

Runs once a pass; each chasing zombie is handled every 2 s (`POINT_MS`).

1. Advance the memory clock (see section 4).
2. For each seat that is due, drop the zombie if: it is dead or gone; the survivor's body is gone or held by a test (the chase test or the noise test); it has a target (it went for a player).
3. **Does it still sense them?** Same rule as noticing: within its own sight (its kind was fixed when it sat down), eating rule, the chance roll over the time since its last look, then the line check. If yes: write down the time (`cSeen`) and the spot (`cLX, cLY, cLZ`).
4. More than 80 tiles apart in a straight line (`LOSE_DIST`): drop, `(too far)`. This is only a safety net.
5. Memory ran out (`clock - cSeen >= cMem`): drop, `(it forgot them)`.
6. Otherwise point it at the last sensed spot (see 5.5).

**Memory** (`Chase.memoryOf`, `Chase.memoryMs`): from `SandboxVars.ZombieLore.Memory`. The game's numbers are 1250 Long, 800 Normal, 500 Short, 25 None, counted 48 a second at normal speed: about 26 s, 17 s, 10 s, half a second. Settings 5 and 6 are random per zombie: `floor(id / 3) % 4 + 1` and `% 3 + 2` (divided by 3 so memory doesn't just follow sight).

There is no distance rule in the game, and none here except the 80-tile net. A survivor past a zombie's sight simply stops being sensed, and memory does the rest.

### 5.4 The chase list

40 fixed seats, reused. Nothing is written on the zombie (no ModData). All are plain tables indexed by seat number:

| Table | Holds |
| --- | --- |
| `cZ`, `cId`, `cName` | the zombie, the survivor's record id and name |
| `cAt` | next time this seat is handled |
| `cSeen` | memory-clock time it last sensed its survivor |
| `cKind`, `cMem` | its sight kind and memory, fixed when it sat down |
| `cLX`, `cLY`, `cLZ` | the spot where it last sensed them |
| `cX`, `cY` | where the zombie stood at the last pointing (for the push) |
| `slotOf[zombie]` | its seat number: "already chasing?" in one lookup |

**Pace (v0.2.35, for `HN_SizeUp.lua`).** `cT[s]` is when the zombie stood at `cX, cY`, and `cPace[s]` the best pace seen of it, in tiles a second. At each pointing where it is walking and was walking at the one before (1 to 5 s apart, `Chase.PACE_MIN_MS`, `Chase.PACE_MAX_MS`), the ground between is divided by the time; under 0.1 tiles a second (`Chase.PACE_MOVING`) is not a pace. `Chase.pace(zombie)` is a table read; nil for one not chasing or not yet watched for two pointings. The last step (inside `Chase.LAST`) clears `cX`, so a lunge at arm's length is never measured.

Only `add()` and `drop()` change `cZ` and `slotOf`, always together. `Chase.reset()` empties everything at game start.

### 5.5 Steering the zombie (the pathfinding part)

We never move a zombie. We tell it where to go and the game walks it there, fences, doors and all.

- `Chase.point(zombie, x, y, z, push)` calls `zombie:pathToSound(x, y, z)`: the game's "walk to this noise".
- It is pointed at the **last sensed spot**, not at the survivor. While it senses them these are the same. Out of its senses it goes to the corner they went round and waits.
- Only pointed while in `ZombieIdleState`, `WalkTowardState` or `PathFindState`. Climbing, thumping, eating or on the ground: left alone, seat kept.
- Within 1 tile of the spot (`REACH`): not pointed.
- **The last step** (v0.2.24, `Chase.close`): one that senses its survivor and is 0.75 to 1.5 tiles off is sent to their exact spot by the route finder (`PathFindBehavior2.pathToLocationF`). Sent to the tile, the straight walk ends as soon as the zombie is on that tile (`WalkTowardState.execute`, with no target), which can be out of biting reach (0.8).
- **The push** (`setVariable("bPathfind", true)`, `setMoving(false)`): if it moved under 0.3 tiles since the last pointing and is still over 2 tiles off; and whenever it is found standing idle over 2 tiles off (v0.1.46: only with its very first pointing; v0.2.21: always). The stale position is wiped while it waits or is busy, so a wait is never read as "stuck".
- **Kept in the route finder** (v0.2.21, `push = "keep"`): a zombie walking in `PathFindState` gets `bPathfind` put straight back on after `pathToSound`, and its moving flag left on. Without that a clear line swapped it to the straight walk, `PathFindState.exit` switched moving off, and it stood until the next push: 2 s walking, 2 s standing, for the whole chase.
- **Letting go at a fence** (v0.2.124, `Chase.onState`, `Chase.afterHit`): a zombie that is hit has the survivor for the game's own target. If it leaps a fence or window with that target (`fenceLunge.xml`, `windowLunge.xml`, event `CheckAttack`), `IsoGameCharacter.attackFromWindowsLunge` reads the target's moodles, `nil` on a zombie body, and the player is thrown out to the menu. So a zombie that starts to climb (`OnAIStateChange`), or is hit while it climbs, lets go of a target that is a zombie body; its seat keeps it after them. Rate: one table lookup per change of state. In game: the Leap test (Sight page).
- **Left alone** (v0.2.21): one that is walking and already heading for that very tile (`getPathTargetX/Y/Z`).
- **Its target is the survivor** (v0.2.21; after a blow, or in the tests): it knows where they are and does not forget, and it is pointed like the others. Before, it was left to the game, which never steers a zombie after a survivor.

## 6. Survivors sense zombies (`HN_Flee.lua`)

`Flee.update(body, rec, st, now)`, once a pass per survivor.

- **Felt:** a zombie within 3.5 tiles (v0.1.65, the game's detection range for a player: Keen Hearing 6.5, Hard of Hearing 2.5, Deaf 2; `Flee.feltRange`; before, 3) on their floor, from any side, with a clear line (v0.1.44: a wall or shut door between blocks it; a window doesn't). It leaves a known spot like a seen zombie. At most 3 line checks per look for this; out of checks, it counts as felt. A zombie that close behind a wall is left to their ears (`HN_Sound.lua`).
- **Seen:** within 30 tiles (less in dark, fog and rain, via `Sense.spotRange`), front half, clear line. Edge of view: 3/4 of the range.
- **Known spots:** a seen zombie leaves a spot (x, y, time). Any zombie within 4 tiles of a fresh spot is known too, so a clump costs one line check. 6 spots, 20 s memory.
- While fleeing they glance back (facing ignored, walls still block).
- **Looking all round** (v0.1.46): standing about, one look every 6 s (`Flee.ROUND_MS`) ignores facing, and they turn to face a zombie it finds. Without it a survivor with their back to a room never saw a zombie standing still in it.
- **A zombie in their own room** (v0.1.46): a standing survivor who has seen a zombie in the room they are in (`st.zRoomAt`) leaves when it is within 15 tiles (`Flee.ROOM_RADIUS`), not 7. Two room lookups, only for a zombie just seen, only indoors.
- **Leaving:** standing, at 7 tiles; walking somewhere, at 5. Calm after 10 s with nothing known within 10.
- **Where to** (v0.1.88, `flee-plan.md` stage 1, local `fleeSpot`): 16 spots, 8 directions at 12 and 7 tiles. Score = distance from the spot to the nearest known zombie (capped at 12) + 1.5 x the closest any known zombie comes to the straight path (capped at 6) + 3 x how much it points away from the near ones. Known = `Flee.knows`, out to 20 tiles (`Flee.AVOID_R`), so a second group counts. Best first: a free square there (`Body.findFreeSquare`), then `Outside.line` from where they stand; a way through a wall or house costs 6. One line check per direction answers for its other spot too; at most 4 a pick (`Flee.LINE_TRIES`), after that a spot counts as open. `Flee.lastPick` holds the last pick's score, how many zombies were weighed, line checks and direction (for tests and debug).
- **Pace** (`Flee.paceFor`): sprint within 2 tiles or zombies on three sides; run within 4.5 or on two sides; held until 4 and 9 tiles, then eased one step at a time (v0.2.31; before, sprint within 3 and held to 6.5). `Flee.canSprint` is the hook for tiredness.
- **Coming for them** (v0.2.31, `Flee.chased`, `st.followedAt`): they know it when a zombie they know of is after them (`Flee.afterHook`, which is `Fight.after`: on the chase list for them, or has them as its target), asked of each known zombie the threat check looked at until one says yes, once a pass while leaving; or when the nearest one in sight came 0.5 tiles their way in a second (the v0.1.89 watch, which starts again whenever another zombie becomes the nearest). It lasts 4 s past the last yes. Then: no creeping (see below), and every 3 s (`Flee.GAIN_MS`) they ask whether the nearest has dropped back 0.75 tiles (`Flee.GAIN`). If not, one pace faster (`st.paceMin`), kept until the nearest is 9 tiles off, nothing is coming, or they lose sight of them. Before v0.2.31 "followed" meant a run at once.
- **Losing them** (v0.1.89, `flee-plan.md` stage 2): in the pick, a spot the nearest known zombie can't see (`Outside.line` from that zombie says 2: a wall or a house between) is worth 5 more (`Flee.HIDE_BONUS`); one such check per direction, at most 2 a pick (`Flee.HIDE_TRIES`). While fleeing, no zombie seen or felt for 3 s (`Flee.LOST_MS`, from the known spots' times, `Flee.newestSpot`) and the nearest remembered spot at least 6 tiles off (`Flee.LOST_FAR`): lost them (`st.fleeLost`). They drop to a walk at once and creep (`st.quiet`, `Body.setQuiet`; quieter steps and the sneak factor in `Chase.spotTick`). Seeing one again ends it. What the survivor knows decides it, not the chase list.
- **What is known of the ground is shared** (v0.3.44, `HN_Outside.lua`): the game's answers about a square (room, solid, open) and its two edges (open, low fence, gate, wall) are kept by floor for 5 s of game time (`Outside.KEEP_MS`) and used by every line check and every search, whoever asks. Only answers are kept, never a square object (the game uses those again for other places), and nothing about a square that is not loaded. A door opened or shut meanwhile is noticed up to 5 s later. `Outside.asked` = squares the last search had to ask the game about, `Outside.looked` = all of them. `Outside.find` also keeps, for each square, where one can step from it (`steps`). Measured in the game's own Lua engine at the desk: about 3 ms for a search round a house, 4.3 before; in the game with debug on it is two to three times that, and a search of 600 squares or more is still felt as a hitch (open: spread it over frames). After changing the ground by hand in a test: `Outside.forget()`.
- **Followed** (v0.1.90, Joe's test: she walked off, the zombies followed, and she walked off again at every stop): while fleeing, the nearest known zombie (`threats()` keeps its place in the scan, `bestI`), if seen or felt in the last 1.5 s, is watched by its own steps: 0.5 tiles or more their way over a second or more (`Flee.FOLLOW_STEP`, `Flee.FOLLOW_GAP_MS`) means it is following, and for 4 s (`Flee.FOLLOW_MS`) they go at least at a run (`st.followedAt`; breath still caps it). Losing them ends it.
- **Backing away quietly** (v0.1.100, `brain-review.md` gap 6, local `creep`): fleeing at a walk they creep (`st.quiet`, `Body.setQuiet`), because an ordinary walk carries 7 tiles and they leave at 7, so the leaving called the zombie over. A run or sprint ends it, and it comes back when the pace eases to a walk. (v0.2.31) Not while they know a zombie is coming for them (`Flee.chased`: seen coming in the last 4 s, or making room in a fight), unless they have lost sight of it: then they walk upright. Not on the way to a door (`st.shelter` stage "going") or to a person (`st.fleeAlly`). A creeping survivor counts as cornered only under 0.4 tiles gained in 3 s (`Flee.STUCK_MOVE_QUIET`), not 1. One-press check: test window "Creep test" (`RT.creepTest`).
- **Indoors already** (v0.1.101, `brain-review.md` gap 3, locals `stayIn`, `stepBack`): a survivor inside a building, about to flee, whose known zombies within the leave distance all stand outside that building (`IsoRoom.getBuilding`, 2 or 3 calls per such zombie), and with no outside door standing open within 6 tiles (`Flee.STAY_DOOR`, `Walk.openDoorOut`), stays in. They go straight to the hide stage (`st.shelter = { stage = "hide", inside = true }`), creep to a square of their building 4 or 2 tiles off that the nearest zombie has no clear line to (`LosUtil.lineClear` from its square, at most 4 checks, `Flee.STAY_TRIES`; never toward it), or keep still, and remember where they were going. Staying in, the pace is always a walk. A zombie inside the building, or an open outside door, and they flee as before; one that gets in within 4 tiles ends it like any hiding. Asked once, at the moment they would start to flee. One-press check: test window "Indoors test" (`RT.stayTest`).
- **Where the zombies were** (v0.1.102, `brain-review.md` gap 2; `Flee.danger`, `Flee.dangerOn`, locals `noteDanger`, `goBack`, `backStep`, `began`): when fleeing ends, each spot where they saw a zombie during it (the known spots newer than `st.fleeFrom`) becomes a dangerous place in `st.dz` (4 slots: x, y, floor, world minute, the most zombies known at once, `st.fleeN`; spots within 6 tiles merge). It lasts 10 game minutes, 60 for a crowd of 5 or more (`Flee.dangerMinutes`, the hook for traits; the world clock, `Flee.worldMinutes`). Going back to the old goal (`st.bkX, bkY, bkZ`) is then weighed: the goal within 8 tiles of such a place (`Flee.DANGER_R`): wait (`st.bkWait`), asked again every 5 s; only the straight way passes one: walk by a spot 10 tiles from it on the side the way was on (`roundPoint`, `st.bkRound`), then on, where keeping 6 off will do (`Flee.DANGER_PASS`), at most 3 legs; scared off twice on the way back to the same goal (`st.bkTries`): the goal is given up. A flight that starts while waiting or on the way back keeps the old goal. `Sound.newOrder` wipes it (`Flee.forgetBack`). `Flee.safeHook(body, rec, st, now, gx, gy, gz)` is asked first when they feel safe: the goal picker's way in (set by `HN_Goals.lua` since v0.1.106: with a goal in hand it takes over and the goal walks on, or looks elsewhere if its place is within `Flee.DANGER_R` of a dangerous place; with none it returns nil and all of the above runs as before). One-press check: test window "Way-back test" (`RT.backTest`).
- **Behind a door** (v0.1.93, `flee-plan.md` stage 3, `shelterPick`, `shelterStep`, `hideSpot`): fleeing outdoors, each outside door they know (`Know.knowsWay`, not remembered locked, not a garage door) of a built building map within 15 tiles is scored like a flee spot with its outside square as the end, plus 6 (`Flee.SHELTER_BONUS`); the way to it must keep 2 tiles from every threat (`Flee.SHELTER_CLEAR`). The game is asked about a door (can it be opened from out there) only once its score could win. If a door beats the best spot (`st.shelter`, stage "going"), they walk to its inside square; indoors, `Walk.closeDoor` shuts the open outside door nearest them (`Walk.openDoorOut`, 2 tiles round: the door they really came in by, v0.1.94), or the planned one (the game's checks, "Close" sound; a double door with `IsoDoor.toggleDoubleDoor`; never a garage door) and `Walk.lockDoor` locks it with no key, as `ISLockDoor` allows a player standing on a square that isn't exterior (no CustomLock), but only when `Flee.lockNeeded`: the Zombie Lore Cognition setting is 1 (use doors) or 4 (random), or `st.peopleAfter` (hostile people, for later). Then to the room most doors away (`hideSpot`: a walk over the map's rooms; room middles stored by `RouteMap` as `cx, cy`). Stage "hide": no new flee spots; a known threat within 4 tiles and indoors ends it; banging heard within 15 felt tiles in the last 10 s (`st.hWhat` from `HN_Sound`) keeps calm away. Given up if a threat steps between them and the door, or not indoors in 20 s.
- **Coming out** (v0.1.103, `brain-review.md` gap 4; `shelterStep` stage "peek", local `peekStart`, `Flee.peekBack`): hiding (stage "hide", behind a door or indoors all along), calm needs 30 s, not 10 (`Flee.HIDE_CALM_MS`; doubled when scared), and they listen: `Sound.zombies` runs for someone hiding, and a growl, shuffle or footsteps within 15 felt tiles in the last 10 s (`st.hAt`, `st.hWhat`, `st.hFelt`) clear the calm clock, as banging did. When the wait is over they look out: the window they know of (`Know.knowsWay`; standing in a room they know its windows, `Know.learnRoom`) on their floor nearest the door they came in by (or nearest them), within 20 tiles (`Flee.PEEK_R`), from the building's map (`RouteMap.mapFor`; staying in asks for it to be built). They creep to its inside square, face out, and stand 4 s (`Flee.PEEK_MS`); their ordinary looks do the seeing. A zombie known within 10 tiles, or a zombie sound: back to where they hid (`sh.backX, backY`), the wait starts again. Nothing: they come out. No window known, no map, or not at the window within 20 s (or the walk gave up): out without the look; `st.outHow` says which. One-press check: test window "Come-out test" (`RT.outTest`: runs the hide test first unless they are hiding already).
- **Doors behind them** (v0.1.98, `HN_Walk` `doorWatch`, run first in `Walk.step`, every brain pass): the square they stand on is kept; when it changes (up to 2 squares), the edges between are asked for an open door (along x then y, and y then x). Joe's rules: a door they opened (`st.lastOpened`) is shut behind them; going into a building by an outside door, shut whatever; fleeing, every door shut; never when someone is right behind (`Walk.someoneBehind`, from `HN_Runtime`: you if seen in the last 3 s, or another survivor, within 4 tiles of the near side and nearer it); never a garage door. The door shut is kept (`st.shutDoor`), and hiding locks that one.
- **To people** (v0.1.95, `flee-plan.md` stage 4, `allies`, `allyPick`): someone they trust, at the spot they last saw them (for you: `HN_Sense`'s `st.seenX/Y/Z`, `st.seenAt`, within 60 s, `Flee.ALLY_SEEN_MS`), within 25 tiles (`Flee.ALLY_R`) and on their floor, is scored like a door with a free square beside them as the end, plus 10 (`Flee.ALLY_BONUS`; 5 until v0.1.97, when a hidden spot of open ground beat Joe in his test); the way must keep 2 tiles from every threat. It must beat both the best spot and the best door. Trust: nobody yet; `Flee.trustPlayer[id]` (debug, session only, the Ally test) or `Flee.alliesHook(rec, st, now, add)` for groups later. `st.fleeAlly` names who they run to.
- **Hooks for what is not built** (Joe, 2026-12-19: "1 and 5 are hooks for now"): `Flee.safeHook(body, rec, st, now, gx, gy, gz)`, asked when they feel safe again, true = it took over what happens next (the goal picker's way in; v0.1.102). `Flee.leaveHook(body, rec, st, now, radius, standing)`, asked every pass once set, returns the leave distance to use or nil (for leaving sooner from a crowd, or from one coming at them; v0.1.104). `leaveHook` nil: one compare; `safeHook` is the goals' since v0.1.106 (see above). A hook that throws is switched off for the session and the baseline goes on.
- **Cornered:** under 1 tile gained in 3 s: that direction and the two next to it are left out for 8 s (`st.fleeBlock`, `Flee.BLOCK_MS`); with every way left out, all are tried again. `Flee.standHook` (nil until combat exists) is asked first and may take over: the place for "stand and fight".
- Line checks: 4 per survivor per look, 40 per pass for everyone.

## 7. Survivors see players (`HN_Sense.lua`)

`Sense.update(body, rec, st, now, players)`. 70 tiles by day times light, weather and sneaking, never under 3. Front half, or 3 tiles from any side. Same floor or one up or down. The header of `HN_Sense.lua` has the full rules (held lights, lamps, moon, muzzle flash, lightning, silhouette).

What the other two borrow from it:

- `Sense.world(now)`: light and weather for survivors' eyes, read once every 10 s.
- `Sense.spotRange(obj, x, y, z, now)`: how far an unlit thing at that spot can be seen. `HN_Flee` uses it for zombies.

**Asleep** (v0.1.114, `st.asleep`, set by `HN_Goals.lua`): eyes shut. `Flee` looks only for zombies felt right beside them (no seen candidates, no looking round); `Sense.update` returns at once (no players seen). Hearing still runs: `Sound.react` asks `Sound.wakeHook` first, and a sound felt within `Goals.WAKE_FELT` that isn't faint wakes them; any `Walk.go` asks `Walk.wakeHook` and gets them off the bed before the walk starts.

**Rooms** (v0.1.112, `Know.seeRooms` in `HN_Know.lua`): during a search for food or water, a room counts as known when a few of its squares (per rect: the one nearest them and the middle) are in range (`Sense.RANGE` x `Sense.lightIn`, capped at `Know.SEE_WAY`) and in view (`Flee.inFront`, half range at the edge), with a clear line (`LosUtil.lineClear`, as for doors and windows). Every side as the search starts (`Know.SEE_START` checks), the cone once a game second after (`Know.SEE_GLANCE`). Known rooms live in `rec.rooms` (also learned by standing in them, `Places.seeRoom`). The goals use them to pick the next room (`HN_Goals.lua`).

Zombie sight does **not** use these. It has its own sums in `Chase.world`, because a zombie's eyes follow the game's zombie rules, not a person's.

**Eyes** (v0.1.65): `Sense.setEyes(rec)` at the start of each survivor's sight checks. Eagle Eyed widens the view by 18 degrees each side times daylight, Night Vision by 18 times darkness (the game's 36-degree cone change); extra view counts as the edge of their view (`Flee.inFront`'s 5th argument, `Sense.eyeExtra`). Night Vision: the light their eyes work with is never under 0.2 (the game's ambient floor), so an unlit zombie on a dark night is seen at 14 tiles, not 3. Short Sighted waits for gear (a player who picks it starts with glasses on). **Tiredness** (v0.2.91): narrows the view by 36 degrees each side times how tired they are (0 to 1), 18 more right at the top (the game's 72 and 36 for the whole cone); `Sense.eyeExtra` is then below 0, and what lies past it counts as behind them. Straight ahead is always seen. What they feel beside them (`Flee.feltRange`) comes in by up to a tile too. Read from `Needs.weary`: one line of math per look, no game call. One click: test window "Ears and eyes self-test" or `HumanNature.senseTest()` (v0.1.66): 5 rule checks in this world's light, `SENSES TEST: 5 of 5 OK`, and one line on what the nearest survivor's own ears and eyes do. **Panic** (v0.1.69, `HN_Panic.lua`): the game's sum for a player (+7 per zombie newly known within 10 tiles, x2 Cowardly, x0.3 Brave, none Desensitized; falls 1.8 a second, faster per month survived; v0.1.73: times 1.5 - nerve/100, their hidden nerve; Agoraphobic outdoors +15 a second). From Alarmed (30) up, `Flee.update` leaves at 1.5 times its distances, runs and sprints at 4/3 of them, and needs 20 s, not 10, to feel safe. **Breath** (v0.1.70, `HN_Breath.lua`): the game's Endurance sum, moved every 2 s from the footstep check (`Sound.stepHook`). `Flee.maxPace` reads it: no sprint from High Exertion (under 0.5), a walk from Excessive Exertion (under 0.25), and a fleeing survivor slows at once when they cross a line. With Fitness 5 a sprint lasts about 34 s from fresh. All at once (v0.1.67): test window "Run all checks" or `HumanNature.checkAll()` runs the sight, zombie, hearing, learning, ears-and-eyes, (v0.1.68) needs, (v0.1.69) panic and (v0.1.70) breath self-tests, then the chase test, the noise test and a walk through the nearest door, on one survivor, and prints one PASS/FAIL list (`HN_Checks.lua`; on command only, about a minute).

## 8. Numbers at a glance

| What | Number | Where |
| --- | --- | --- |
| Zombie sight | 10 to 20 tiles, by setting, light, weather | `Chase.world` |
| Zombie notices from any side | 0.45 tiles (v0.1.64; was 3) | `Chase.BESIDE` |
| Zombie hears a survivor | walk 7, run 11, sprint 14, creep 2 tiles at Lightfooted 0, half indoors, times the world's Hearing; Lightfooted, Graceful, Clumsy, Nimble and Sneaking scale it (v0.1.64) | `Sound.RADIUS`, `Sound.stepShare` (`HN_Sound.lua`) |
| Zombie memory | about 26 / 17 / 10 / 0.5 s | `Chase.MEMORY` |
| Safety net | 80 tiles | `Chase.LOSE_DIST` |
| Zombies per survivor / in all | 8 / 40 | `Chase.PER_SURVIVOR`, `Chase.MAX` |
| Inactive zombie's chance | x0.25 | `Chase.spotTick` |
| Survivor sees a zombie | 30 tiles | `Flee.SEE` |
| Survivor feels a zombie | 3.5 tiles, clear line (Keen 6.5, Hard of Hearing 2.5, Deaf 2) | `Flee.feltRange` |
| Survivor's zombie memory | 20 s | `Flee.MEMORY_MS` |
| Survivor leaves at | 7 standing, 5 walking | `Flee.IDLE_RADIUS`, `Flee.RADIUS` |
| Survivor sees a player | 70 tiles by day | `Sense.RANGE` |
| A pause is | the game paused, or no pass for 3 s | `HN.PAUSE_MS` |

## 9. How often things run

| What | How often | Cost |
| --- | --- | --- |
| Zombie scan | once a second, if any body is out; plus a re-read before a survivor's look when the scan is over half a second old (at most 2 a second) | about 5 game calls per zombie |
| Survivor looks for zombies | 1 s with a zombie within 12 tiles, else 2 s | math, 2 facing calls, up to 4 line checks |
| Do zombies notice this survivor | 2 s | math, then 1 to 5 calls for each of the nearest 3 |
| Each chasing zombie | 2 s | about 9 to 15 calls, one a line check (v0.2.21: up to 3 more to ask where it is heading, and no new route when it is already heading there) |
| Zombie sight sums, settings, inactive | 10 s, for everyone | 6 calls |
| Game speed for the memory clock | once a pass, only while a zombie is chasing | 2 calls |
| Survivor looks for a player | 1, 2 or 4 s by distance | see `HN_Sense.lua` |
| Picking a flee spot | when fleeing starts, then at most every 4 s (1 s when a sprint starts) | 16 spots x known zombies in plain math; a few free-square lookups; at most 4 line checks, plus at most 2 hiding checks |
| Lost them? | every pass while fleeing | 6 numbers compared; 2 calls when it changes |
| Which room they stand in (`Places.seeRoom`) | 1 game s per survivor with a body | 2 calls; 2 more when the room changes |
| Shoving a zombie off (`Fight.react`, v0.2.1, the `fight.react` job) | every 250 ms of game time per survivor | one compare for a survivor who knows of no zombie; else plain math over the zombie scan, 3 reads per zombie within 2.5 tiles, one line check before a shove |
| Finishing a floored zombie (`Fight.finishOff`, v0.2.17, inside `Fight.react`) | nothing of its own: rides the same 250 ms pass | one more game call (is it on the floor) for each zombie within 2.5 tiles. With one of theirs on the floor: a count over the zombie scan with a memory check for each within 8 tiles, at most once a second, and at most one walk order a second. A floored zombie is up again in seconds, and the pass they already have is fast enough |
| The fighting walk (`Fight.walkStep`, `Fight.backOff`, v0.2.20, inside `Fight.react`) | nothing of its own: rides the same 250 ms pass | two compares for anyone not standing their ground. Standing: 2 or 3 variable calls only when the stance changes (weapon up, backwards walk, neither). At most one look behind per blow (`Fight.backSpot`): up to 3 ways x 2 squares, a few game calls a square, plus 8 square reads for the dead-end check; then one walk order. While backing up, one facing call a pass. The walk itself is the game's path walker, no Lua. A zombie covers its reach in under half a second, so the step is decided in the pass they already have |
| Zombies biting survivors (`Fight.bitten`, v0.2.6, in the `fight.react` job) | every 250 ms of game time per survivor | one compare with no zombies about; else plain math over the zombie scan, 3 reads per zombie within 2.5 tiles, one line check per bite started (at most 3 a look). A bite in the air: one variable read a frame for that zombie |
| The dead who get up (`RT.onCorpse`, v0.2.8, on the game's `OnDeadBodySpawn`) | once per corpse the game makes | one compare unless one of ours died in the last minute; then 4 reads of the corpse. The infection itself has no timer: it is worked out when health is asked |
| Bandaging (`Treat.step`, v0.2.9, the `treat.step` job) | every 250 ms of game time per survivor | one or two compares for anyone unhurt or carrying nothing; for the hurt, a look over 17 parts and their pockets at most every 2 s; while bandaging, one clock compare and one state read a look |
| Looking for things on the floor (`Carry.look`, v0.2.10, in the `carry.step` job) | at most every 2 s of game time, only for a survivor with nothing else to do | 30 squares a look, nearest first (2 game calls a square); for a square with a wanted thing on it, one read of the thing and one line check. Knowledge from sight: only what the line check says they could see |
| What is in their hand (`Fight.arm`, v0.2.10, in the `carry.step` job) | once a game second per survivor | two compares unless what they carry changed; then a look over their things and 2 to 4 body calls |
| Getting away from an alarm or gunfire (`Sound.loud`, v0.2.11, inside `Sound.react`) | only when a noise is news to them | one compare for an ordinary noise; for a loud one close by, one free-square search and one walk order, at most every 4 s |
| Stand or run (`Fight.stands`, v0.2.12, through `Flee.leaveHook`, inside the `flee.update` job) | once a game second per survivor | one table read for anyone empty-handed, or with no zombies about; armed: plain math over the shared zombie scan, a memory check for each zombie within 8 tiles, one or two game calls for each of those, and one call to turn to the nearest. While they stand their ground the distance at which they leave is 0.01 of a tile, so no flight starts |
| Pressure (`Pressure.update`, v0.2.14, a part of the `flee.update` job, after `Flee.update`) | once a game second per survivor | six compares for anyone with no pressure who has seen no zombie in 20 s; else plain math over the shared zombie scan, 2 game calls for each zombie they know of within 20 tiles and 3 or 4 more for each within 8. Nothing reads the number yet (`combat-plan.md`, piece 11) |
| A swing in the air (`Fight.onTick`, v0.2.0, `HN_Fight.lua`) | every frame, but one compare unless a survivor is mid-shove; then a clock read and one or two animation-variable reads a frame for the second it lasts | the moment of impact is one frame of the move |
| Easing off a sprint past a zombie (`Bump.carefulPace`, v0.1.122) | each flee pace pass (about 1 s) while a sprint is on or wanted | plain math over the known zombie spots |
| Is one coming for them (`Flee.afterHook`, v0.2.31, inside `Flee.update`) | once a pass (about 1 s), only while leaving or with a known zombie inside their leaving distance | one table read per known zombie the threat check looked at, and one game call for those not on the chase list; stops at the first yes |
| Is the gap opening (`st.gainAt`, v0.2.31, inside `Flee.update`) | compared once a pass while one is coming; acted on every 3 s | one square root and two compares |
| A chasing zombie's pace (`Chase.pace`, v0.2.35, inside `Chase.update`) | at each pointing, every 2 s per chasing zombie | one square root and a compare |
| Their own leave line and pace lines (`Grey.line`, v0.2.39, inside `Flee.update`) | once a second per survivor, only with a zombie in the scan (the pace line only while leaving) | two table reads; two seeded rolls when a line is re-placed, about every 40 s |
| The pace a known fast one calls for (`Flee.fastHook`, v0.2.38, inside `Flee.update`) | once a second per survivor, only leaving and followed | one compare (the level is kept by pressure's weighing) |
| The gap watch tells the sizing-up (`Flee.slowHook`, v0.2.35) | at most every 3 s per survivor, only leaving and followed with the gap not opening | one square root and a few sums |
| A body's turning speed (`Body.turn`, v0.2.31, inside `Body.keepQuiet`) | once a watchdog pass per body | one game read; one game call only when the game has set it back |
| Rooms seen while searching (`Know.seeRooms`) | once when a building search starts, then 1 game s while it goes on | table math, at most 16 then 4 line checks |

With no zombie near any survivor: the scan and plain math only.

## 10. Game facts this leans on (42.23 jar, read with `javap`)

- Vanilla zombies never target a zombie body. That is why we do the noticing ourselves.
- `IsoGameCharacter.CanSee(obj)` is `LosUtil.lineClear` between the two squares. No facing, light or distance; we add those. It respects closed curtains.
- `IsoGameCharacter.pathToSound(x, y, z)` ends in `pathToAux`, the same place as `pathToLocation`. A clear line picks `WalkTowardState`, otherwise the route finder (`PathFindState`).
- `IsoZombie.sight`, `memory` and `inactive` are fields, not methods. A mod can only read fields through reflection, and `LuaManager.validateReflectionAccess` throws "Not in debug" in a normal game. Hence the id-number stand-in for random settings.
- `IsoZombie.DoZombieStats` sets sight and memory from the sandbox, rolling for the random settings.
- `IsoZombie.updateInternal`: `timeSinceSeenFlesh` grows by `GameTime.getMultiplier()` a frame; past `memory` the target is dropped. `getMultiplierFromTimeDelta` is delta x 0.8 x 60 = 48 a second at normal speed.
- `IsoZombie.spottedNew`: past the vision radius the chance to spot is zero. Inside it there is a chance roll, changed by sight kind (Eagle x 2.5, Poor x 0.45), inactive (x 0.25), sneaking, running, traits and low obstacles (`getObstacleMod`). Since v0.1.64 we roll it too (all but low obstacles, hats and vehicles); see 5.1.
- `IsoZombie.updateActiveState` calls `makeInactive(GameTime.isZombieInactivityPhase())`: one answer for all zombies.
- `GameTime.getTrueMultiplier()` is the speed setting: 1, 5, 20 or 40.
- `VirtualZombieManager` keeps zombie objects and hands them out again. `IsoZombie.resetForReuse` and `clearVariables` wipe most of one, but **not** `useless`, the "zombies don't attack" cheat or `isAiming` (read 2026-12-21). So `Body.release` must run for every body we let go of. The shared scan (`Flee.zombies`) leaves out useless zombies.
- `OnTick` is not fired while paused (there is a separate `OnTickEvenPaused`).
- Callable from Lua and used here on a zombie: `getTarget`, `getID`, `getEatBodyTarget`, `getCurrentStateName`, `getDotWithForwardDirection`, `isDead`, `getCurrentSquare`, `pathToSound`, `setVariable`, `setMoving`, `getPathTargetX/Y/Z`.
- Switching between walks (`actiongroups/zombie`, read 2026-12-21): `PathFindState.exit` and `WalkTowardState.exit` both set `bMoving` false, so a direct change from the route finder to the straight walk ends in `ZombieIdleState`. While a new route is worked out a body keeps walking toward its old next step (`updateWhileRunningPathfind`).

## 11. Left out on purpose (Joe's calls, 2026-12-18)

- **Chance per look.** Built in v0.1.64 (Joe's call 5).
- **Other floors.** Sight is same floor only, both ways. The sound module will cover other floors.
- **Hearing.** Zombies hearing survivors is in `HN_Sound.lua` since v0.1.39 (see `sound-plan.md`): a moving survivor makes real game noise and the game's zombies walk to it by themselves. The old stand-in (`Chase.LOUD`, a runner noticed at 15 tiles) is gone. Survivors hearing the game's noise (shots, shouts, a player's footsteps) is in the same file since v0.1.40; hearing zombies, felt distance through walls and the baseline reactions since v0.1.42. All of it is described in `sound-plan.md` and the header of `HN_Sound.lua`.
- **Skills:** Sneaking and the spotting traits since v0.1.64. **Crouching behind something low:** not built.
- **Bites.** Zombies follow but never hurt, until survivors can fight back.
- Small ones: hats over a zombie's eyes.

## 12. Console lines and tests

Console lines (debug on), each only on a change:

- `a zombie notices <name>, N tiles away`
- `a zombie loses <name> (it forgot them)` / `(too far)` / `(it went for a player)` / `(the zombie is gone)` / `(they are gone)`
- `<name> sees a zombie, N tiles away`, `<name> feels a zombie right beside them, N tiles away`, `<name> no longer sees any zombies`
- `<name> walks away from / runs from / sprints from N zombie(s) toward x,y`, `<name> is cornered and tries another way`, `<name> feels safe`

`(too far)` should never show in normal play. If it does, memory let a chase slip and it is worth a look.

Harness tests, run from the project folder with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`:

- `C:\lua51\lua5.1 tests/test_bootstrap1.lua` (1793 checks). Section 12 is player sight, 13 survivors seeing zombies, 14 the chase test, 15 zombies noticing and following, 16 footsteps, 17 noise, 18 hearing, 19 hearing zombies, 20 looking round and the same-room rule, 21 the sound review, 22 creeping, stopping on the way, faint sounds, 23 coughs and sneezes, 24 the game-time clock and fast-forward pace, 25 to 28 skills, who survivors are and learning, 29 the flee test's report, 30 the spotting roll and quiet feet, 31 ears and eyes, 32 "Run all checks", 33 hunger, thirst and tiredness, 34 panic, 35 breath, 36 the who-they-are self-test, 37 voices, 38 a building that changes, 39 where to run (the flee spot), 40 losing them and the escape test, 41 hiding behind a door and the hide test, 42 running to people and the ally test, 43 the % rule (HN.mod), 44 doors behind them, 45 backing away quietly, 46 staying indoors, 47 where the zombies were, 48 coming out of hiding, 49 the hooks; door rules (double doors, gates, locked doors) are in section 2 (not part of this module; see `needs-progression-plan.md`).
- `C:\lua51\lua5.1 tests/test_testwindow.lua` (137 checks).

In game: test window (K), "Make zombies on tiles", with Invisible on so the zombie doesn't hunt the player.

The flee test ("Zombie by the nearest survivor", v0.1.63) answers 4 s later: `flee test: after 4 s <name> KNOWS / does NOT know of the zombie, fleeing ...; it is N tiles away, in front / at the edge of their view / behind them, same floor, line clear ...; here they can see an unlit zombie at N tiles (daylight N in 100, indoors N, weather N); why: ...`. The why names the first rule that stopped them: another floor, a wall, too dark, behind them (they look all round every 6 s).

## 13. Before changing anything here

1. Say how often the new code runs and why, in the file header.
2. Keep the order: math, cheap calls, line check last. Spend no game call the math could have saved.
3. Nothing on the zombie. Per-zombie facts go in the seat tables, and only while it is chasing.
4. A rule used both to notice and to keep sensing must be the same rule in both places.
5. Any new stored time reads `HN.now()` (game time), never `getTimestampMs()`, unless it measures our own cost.
6. Write the test, then break the rule on purpose and see the test fail.
7. New game call: check it exists in the jar first. A field is not callable.

## 14. Getting away in a crowd (v0.2.88 and v0.2.89, 2026-12-24)

Found by the Stress test (`RT.stressTest`: 20 survivors and 40 zombies for a minute). Joe: "They kept running straight into others", "pathfinding while theres a lot going on isnt very cohesive".

| Rule | Where | Numbers |
| --- | --- | --- |
| A runner slows for a person in their way: a jog, or a walk when they are close. Not for someone going the same way as fast; not with a zombie on their heels | `Bump.peoplePace`, asked by Flee's `pace()` through `Flee.peopleHook` | `PERSON_PASS` 0.75, `PERSON_CROSS` 1.5 (moving across or toward), `PERSON_NEAR` 1.5, `AHEAD` 4 (x `PERSON_SPRINT` 1.5 at a sprint), `SAME_WAY` 0.5 |
| Only the one behind runs into the one in front | `Bump.onTick` (`Bump.behind`) | |
| The way they are going is kept unless another is clearly better | `fleeSpot`, `Flee.KEEP_W` 2 (the ways next to it: half) | In tiles, like the rest of the sum |
| The way the people they see are running counts | `Bump.crowdWay` through `Flee.crowdHook`; `fleeSpot`, `Flee.CROWD_W` 2 | Full at `CROWD_FULL` 3 people, out to `CROWD_R` 10 tiles, line of sight only |

Call rates: `peoplePace` once a second while they run (plain math over the built bodies). `crowdWay` once per pick of a way out (every 4 s at most, 1 s as a sprint starts), with one line-of-sight call for each person near and fleeing. Nothing per frame.

In game, two Stress runs before and after: trips over a person 18 to 10, changes of way out 248 to 172, stuck 7 to 1. Cost unchanged: 243 frames a second calm, about 235 with the crowd, about 60 ms of the mod's work a second. The worst frames (60 to 90 ms) are the test itself making 60 bodies at once.

Left for later: moving as a group (needs groups and trust), and steering round moving people (the game's pathfinder ignores them).
