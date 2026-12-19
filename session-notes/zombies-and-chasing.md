# Zombies and chasing: session notes (after v0.1.23, up to v0.1.31)

Paste this into a new session to restore context. Project: Human Nature, Joe's Project Zomboid B42 NPC mod (Lua only, NPCs on zombie bodies). Folder: `C:\Users\josep\Zomboid\Workshop\HumanNature`. Read `CLAUDE.md`, `KAHLUA-LUA51.md`, `pathfinding-sight.md` (how sight and chasing are put together, kept up to date), `perception-plan.md` (stage 3), `chasing-plan.md` (the chasing design and Joe's calls), `LESSONS.md` (lessons 29-36 are this work), and the two older notes in this folder first.

## 1. Where we are

- Current version: **v0.1.31**. Everything up to it is committed and **pushed** to GitHub (Joe's OK). One commit waits: this notes file.
- **Chasing step 1 is built (v0.1.32, 2026-12-18)**: zombies notice and follow survivors, no bites. Built as in section 6. Harness only: 514 of 514. Not yet seen in game. Next: "seconds until it reaches me" pace and sprinter rules.
- **v0.1.33: zombie sight by the sandbox Sight setting** (Joe's call), replacing 10 by day / 6 at night. Game sums in the `HN_Chase.lua` header. `IsoZombie.sight` is a field: readable only in debug (`getClassFieldVal` throws "Not in debug"), so for settings 4 and 5 sight comes from `zombie:getID()`. Later, not built: skills and crouching behind something low cut how far a survivor is seen; `Chase.stealth` is the hook. Harness: 540 of 540.
- **v0.1.34: giving up by zombie memory, not distance** (Joe: chasing is senses, memory and pathfinding, not just distance). The game drops a target when time since last sensed passes `memory` (1250/800/500/25 by the Memory setting, 48 a second); no distance rule. Ours: sensed = within own sight (or 15 tiles of a running survivor) plus clear line, every 2 s; out of senses the zombie is pointed at the last sensed spot. Sight kind and memory are fixed per chase slot when the zombie starts. `Chase.update(now, bodies, states)`. Harness: 560 of 560. Hearing is still not built.
- **v0.1.35: hard stop at 80 tiles straight-line** (Joe's call, a safety net against a zombie locked on for good): `Chase.LOSE_DIST = 80`, checked before memory. Harness: 562 of 562.
- **v0.1.36: review of zombie sight, four fixes**: notice checks alternate between the nearest 3 and the next ring out (`st.cSweep`, `st.cFloor2`); pause time added back to `cSeen` (`Chase.PAUSE_MS`); facing needed to keep sensing while following; `cX` cleared while waiting at the last spot. Harness: 574 of 574. 
- **v0.1.37, Joe's calls on the gaps**: eating zombie = half sight before the 10 to 20 clamp (`getEatBodyTarget()`, `sightEat`); inactive = `getGameTime():isZombieInactivityPhase()` (global, every 10 s), a look works 25 in 100 (`ZombRand`), not within 3 tiles or when hearing a runner; memory on our own game clock (`clock`, real ms x `getGameTime():getTrueMultiplier()`, gaps over 3 s add nothing); `Flee.paused(st, ms)` called by the watchdog after a gap over `RT.PAUSE_MS`. `IsoZombie.inactive` is a field (not readable), but it is the same for all zombies, so the GameTime call is enough. `OnTick` does not fire while paused (there is a separate `OnTickEvenPaused`). Harness: 598 of 598. Deferred by Joe: chance per look (until skills), other floors (sound module).
- **Step 1 seen in game at v0.1.35 (2026-12-18):** three zombies noticed a survivor at 6, 12 and 16 tiles, followed her, went to where she was last seen, and two forgot her about 50 s later. No Human Nature errors in the log. Not yet tried: Poor and Eagle sight worlds, Memory Long or None, the 80-tile stop.
- Tests, from the folder, with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`:
  - `C:\lua51\lua5.1 tests/test_bootstrap1.lua`: 454 of 454 pass.
  - `C:\lua51\lua5.1 tests/test_testwindow.lua`: 71 of 71 pass.
- In game (Joe's logs): Zombie self-test 10 of 10 at v0.1.24 (it has 12 steps since v0.1.28, not re-run). Chase test OK twice at v0.1.31. `sees a zombie` and `walks away` seen working. No Human Nature errors in any log; start-up errors are pzopt and other mods.
- **Not yet seen in game:** the sprint animation on a survivor body, run and sprint paces (no zombie got close in his sessions), the look-back after fleeing, the test window's buttons one by one, "Make a zombie here".

- **Sight module working (2026-12-18, v0.1.37):** zombies notice, follow, go to the last seen spot and forget survivors; survivors see zombies and get away. Joe confirmed it in game. Pushed to GitHub main. How it is put together: `pathfinding-sight.md`.

## 2. What was built

| Version | What a player notices |
| --- | --- |
| 0.1.24 | Survivors react only to zombies they have seen or felt (stage 3a) |
| 0.1.25 | Debug: make a zombie on a chosen tile |
| 0.1.26 | Floating test window, key K, changeable in Options, Mods |
| 0.1.27 | Calmer: leave and run later, remember longer, turn and watch after getting away |
| 0.1.28 | Sprint: walk, run, sprint with hold distances; cornered, jumped from behind, zombies all round |
| 0.1.29 | Debug: chase test (does a zombie come when pointed?) |
| 0.1.30 | Fix: fleeing survivor called "stuck" in the same instant; fairer chase test |
| 0.1.31 | Chase test tries a second way to start an idle zombie |

Files: `HN_Flee.lua` (seeing zombies, leaving, pace), `HN_Chase.lua` (only the chase test so far), `HN_TestWindow.lua` (client), `HN_DebugMenu.lua` (now 3 entries), `HN_Sense.lua` (`Sense.world`, `Sense.spotRange` added), `HN_Body.lua` (`setPace`), `AnimSets/zombie/pathfind/HN_HumanSprint.xml`, `HN_Walk.lua` (order grace).

## 3. The rules as they stand (HN_Flee.lua)

Knowing about a zombie:
- Felt within 3 tiles, any side, no line check.
- Seen within 30 tiles (less in dark, fog, rain: same light numbers as the player, via `Sense.spotRange`), front half, clear line. Edge of view: 3/4 of range.
- A seen zombie leaves a known spot. Any zombie within 4 tiles of a fresh spot is known (a clump = one line check). Up to 6 spots per survivor. Memory 20 s.
- While fleeing they glance back (facing ignored, walls still block). When they stop after fleeing they turn to face the freshest spot.
- Same floor only.

Leaving and pace:
- Standing: leave at 7 tiles. Walking somewhere: at 5. Flee spot 12 tiles away. Calm after 10 s with nothing known within 10.
- Sprint within 3 tiles or zombies on three sides. Run within 4.5 or on two sides (sides count zombies within 6). Else walk.
- Hold: sprint until 6.5 tiles, run until 9, then 2 s more, one step down at a time.
- `Flee.paceFor(best2, sides, cur)` picks the pace; `Flee.canSprint(body, rec, st)` always true (the hook for tiredness).
- Cornered (zombie within the leave distance, under 1 tile gained in 3 s, not climbing): try one side, the other, then back past them; hold the new way 8 s.
- Zombies all round: head for a side with none.

Call rates: one shared zombie scan a second. Look per survivor every 1 s with a zombie within 12 tiles, else 2 s. At most 4 line checks per survivor per look, 40 per pass for everyone. Facing read with 2 game calls per look, then plain math.

## 4. Joe's calls this session

- Pace depends on the situation and what they are doing, not a fixed zombie count.
- No sprint limit until survivors have stats like a player's.
- Fleeing was too sensitive at 10/6 tiles and running at 5: now 7/5 and the ladder above.
- "If a zombie gets too close they sprint until far enough, then run."
- Sprinter zombies: after chasing. Plan: read speed type once per seen zombie, stretch distances about three times, head for a door, fence or window.
- Zombie hits on survivors: same as on a player. Bite always infects, scratch by chance (read the exact chances from the game code when building; Joe remembers about 12%).
- Death: they turn, following the sandbox Transmission, Mortality and Reanimate settings.
- Players and survivors are targeted equally. (Safety rule kept: never pull a zombie off a player it is already chasing.)
- **Bites switch on only once survivors can fight back.** Until then zombies follow but never hurt.
- The context menu was hard to use: test commands live in the floating window now.
- Still open: the step 1 numbers (notice at 10 tiles by day, 6 at night; give up after 10 s or 20 tiles; 8 per survivor, 40 in all).

## 5. Game facts found (42.23 jar, `javap`)

- `IsoZombie`: `getSpeedType()`, `getWalkType()` (starts with "sprint" for sprinters, "slow" for shamblers), `getTarget()`, `setTarget(obj)`, `isCrawling()`, `spotted(obj, bool)`, `addAggro`, `clearAggroList`, `pathToCharacter(chr)`.
- `pathToSound(x, y, z)` is on `IsoGameCharacter`. It is `PathFindBehavior2.pathToSound` plus `pathToAux`, the same end as `pathToLocation`. With a clear line `pathToAux` picks `WalkTowardState`, else the route finder (`PathFindState`).
- In game: a pointed zombie went `ZombieIdleState` to `WalkTowardState` or `PathFindState`, climbed a fence, thumped a door. About 0.4 tiles a second. Re-pointing every 2 s is fine. Once, at one spot, a zombie stayed idle for two whole tests; cause unknown. The push (`setVariable("bPathfind", true)`, `setMoving(false)`) is the backup and has not yet been needed in game.
- The game's own attack (`AttackState.animEvent`) calls `target:getBodyDamage():AddRandomDamageFromZombie`. A zombie body may not have player-style body damage, so our own hit is the safe way.
- `IsoGameCharacter`: `isOutside()`, `CanSee(obj)`, `setHealth`, `Kill`, `isInvulnerable`.
- `PZAPI.ModOptions:create(id, name)`, `options:addKeyBind(id, name, key, tooltip)`, `option:getValue()`. The game loads saved mod keys when the options screen is built; we also call `PZAPI.ModOptions:load()` at game start.
- `ISSelectCursor:new(character, ui, callback)` calls `ui:onSquareSelected(square)` and needs `ui.cursor` set; arm with `getCell():setDrag(cursor, playerNum)`.
- Sandbox: `SandboxVars.ZombieLore.Transmission`, `Mortality`, `Reanimate`.
- Main plan doc says zombie attacks on bodies must be our own ("Being attacked by zombies: Faked").

## 6. Step 1 as I was about to build it (not built)

In `HN_Chase.lua`, riding the watchdog's one pass a second.

Notice (per survivor every 2 s, staggered; plain math over the shared zombie list first):
- Zombie on the same floor within 10 tiles by day, sliding to 6 at night. A running or sprinting survivor (`st.fleePace >= 1`) is noticed at 15 with no facing needed.
- Take the nearest 3 not already chasing. Skip one that has a target (`getTarget() ~= nil`).
- Further than 3 tiles and not loud: the survivor must be in front of the zombie (2 facing calls on the zombie, then math).
- Line clear: `body:CanSee(zombie)`. At most 20 line checks a pass for all.
- Caps: 8 chasers per survivor, 40 in all, in fixed reused slots. Nothing written on the zombie (no ModData).

Follow (per chasing zombie every 2 s):
- Drop it if dead or gone, if it has picked up a target, if the survivor has no body, if over 20 tiles away, or after 10 s with no clear line.
- Only point it while it is in `ZombieIdleState`, `WalkTowardState` or `PathFindState` (leave climbing, thumping, eating, on the ground alone).
- `Chase.point(zombie, x, y, z, push)`: push only when it gained under 0.3 tiles since the last pointing and is over 2 tiles away.
- Debug lines: `a zombie notices <name>`, `a zombie loses <name>`.

Needed wiring: `HN_Flee.lua` must hand out its scan arrays (they are local now); the watchdog calls a per-pass `Chase.update` and a per-survivor notice; skip the chase test's own zombie and held survivor; `Chase.reset` already runs at game start.

Tests planned: in front or not, wall, player target, night, loud survivor, re-pointing follows a moving survivor, losing it (wall 10 s, 20 tiles, death, body removed), both caps, the line-check budget, the push, climbing left alone, no ModData. Then a break-it check per rule.

After step 1: "seconds until it reaches me" pace and sprinter rules on the survivor side. Then fighting (a later stage). Then bites, infection and turning.

## 7. Things that went wrong (don't repeat)

- **A test that measures two things.** The first chase test measured the gap between zombie and survivor; she walked away, so it said FAIL while the zombie was coming. Hold everything still but the thing asked about, and make a check print what it saw.
- **Judged in the same pass.** A walk order given by fleeing was called stuck later in that same pass (`Walk.progress` right after `Flee.update`). Fixed with `Walk.ORDER_GRACE_MS = 100`. A 1.5 s grace broke seven older walk tests.
- **Stale module in the tests.** `HN_Flee` was not on the test's reload list, so an old copy with its own timers lived on. New modules must go in `MODS` in `tests/test_bootstrap1.lua` (`HN_Flee`, `HN_Chase` are there now).
- **200 locals.** The main test chunk is at Lua's limit. New sections are wrapped as `(function() ... end)();` and the semicolon matters when another `(function` follows.
- **Mixed line ends.** `HN_Runtime.lua` uses Windows line ends, most other mod files don't. Scripted edits must match the file's own line ends and check each piece exists before writing.
- **nil compared with a number.** `st.fleePace` is nil until the pace first rises: use `or 0`.
- **Memory carries between test parts.** With 20 s memory, an earlier part's zombie was still known in the next part. Give a part a fresh state (`HN.RT.walk[rec.id] = nil`).
- **The test body can't move.** In the harness a fleeing body stays put, so after 3 s it counts as cornered and walks give up after a few seconds. Tests allow for that.

## 8. Debug commands

- Test window: K (with Debug tools on). Buttons for everything, including "Make zombies on tiles", "Zombie self-test", "Chase test: does a zombie come?".
- Right-click menu: open the window, send nearest survivor here, make a zombie here.
- Console: `HumanNature.zombieTest()`, `.chaseTest()`, `.zombieAt(x, y, z)`, `.sightTest()`, `.sightCheck()`, plus the older ones in the other notes.
- For the chase test: Invisible cheat on, so the zombie doesn't hunt the player.

## 9. Still open from before

- README and LESSONS in the repo mention Joe's name and our test sessions; he was asked earlier if he wants them cleaned and hasn't answered.
- Local branch `backup-before-reword` can be deleted once Joe is happy.
- `CLAUDE.md` has an uncommitted change and `art/` has two untracked files; neither is mine, both left alone.
