# Pathfinding1: session notes (Dec 16-17, 2026)

Paste this into a new session to restore context. Project: Human Nature, Joe's Project Zomboid B42 NPC mod (Lua only, NPCs on zombie bodies). Folder: `C:\Users\josep\Zomboid\Workshop\HumanNature`. Read `CLAUDE.md`, `KAHLUA-LUA51.md`, `pathfinding-plan.md`, `route-map-proposal.md`, `README.md` and `LESSONS.md` there first.

## 1. Main topics

- Bootstrap 2 in-game test results and fixes (windows, fences, climbs, doors, stairs, flee).
- Human-looking climbs and window smashing (player animations on zombie bodies).
- The "survivors show up late" bug: found and fixed (it was the Spawn Selector mod).
- Git rules, the Lessons rule, pushing to GitHub (login fixed).
- Pathfinding: several attempts, Joe's pathfinding plan (Word doc, now `pathfinding-plan.md`), lining the code up with the plan, weighted window choices, loops and back-and-forth fixes.
- A room-and-door map (GPS-style planning and the route cache): proposal approved, step 1 built.

## 2. Decisions (Joe's calls)

- Git (Dec 16): commit every finished step locally right away; push only at a milestone and only on Joe's OK. Each report says what was committed and how many commits wait to be pushed. In `CLAUDE.md`.
- Lessons (Dec 16): each finished step adds a plain-words Lua lesson to `LESSONS.md` (what we built, the idea, real snippet, why it works, what went wrong, one thing to try); one line in the chat report. In `CLAUDE.md`. Lessons 1-18 written.
- Windows locked for good: smashed, but only as the last resort, with a weight of 30 plus 3 per zombie within 6 tiles (future: "is the loot worth the zombies"). Smash uses the player's swing animation.
- Broken window with glass still in the frame costs more (12) than one with the glass cleared (6). Removing glass becomes an action later.
- Follow `pathfinding-plan.md`: the game finds routes; our Lua layer picks waypoints and handles doors and windows. Route costs in extra tiles: open door 0, closed door 2, open/cleared broken window 6, closed window 8, glass in frame 12, smash 30 + 3 per zombie; barricades never.
- Movement log (plan Stage 0): one summary line a minute; per-walk detail lines only on request.
- Room-and-door map (route-map-proposal.md), approved ("do whatever you think is best"):
  - Plan over rooms and doors, not squares (tens of links, under 1 ms); the game still walks the feet.
  - The layout is read fresh from the game each session (nothing saved).
  - Each survivor keeps their own memory of what they've seen (locked doors, boarded windows) in their own save record.
  - A door or window seen locked or barricaded stays marked for 1 game hour, then is checked again.
  - Build a building's map only when a survivor needs it: never at load, never on every walk order.
- Joe prefers caveman-simple chat talk (asked Dec 17).

## 3. Key information

### Versions (all committed locally)
- v0.1.1 human climbs, door crash fix. v0.1.2 Spawn Selector fix (45 s load wait removed). v0.1.3 smash swing. v0.1.4/0.1.5 Lua route search and short hops (later removed). v0.1.6 movement log and probe. v0.1.7 lined up with the plan, weighted smash. v0.1.8 open doors and broken windows count as ways through. v0.1.9 glass weight. v0.1.10 loop guard, faster decisions. v0.1.11 reuse costs more instead of being banned; smash only as the last resort; crash after give-up fixed. v0.1.12 room-and-door map step 1. v0.1.13 map built only on need.
- Current: v0.1.13. Pushed to GitHub up to v0.1.6 plus the plan doc; 9 commits wait to be pushed.
- Not yet tested in game: v0.1.10 to v0.1.13. Confirmed in game: v0.1.8 (door, then window when the door is locked).

### Files
- `Contents/mods/HumanNature/common/media/lua/shared/HumanNature/`: `HN_Core` (version, log, fail-once guard), `HN_Store` (save root), `HN_Look`, `HN_Body`, `HN_Walk` (walking, doors, windows, smash, stuck checks, way-through search), `HN_Flee` (shared zombie scan, `countNear`), `HN_Move` (movement log, probe), `HN_RouteMap` (room-and-door map), `HN_Runtime` (loop, watchdog, Spawn Selector guard, commands), `HN_Tests`.
- `client/HumanNature/HN_DebugMenu.lua`: right-click "Human Nature (debug)".
- Animation rules: `media/AnimSets/zombie/{idle,pathfind,climbfence,climbwindow}/HN_Human*.xml` (walk, run, idle, fence and window climbs, obstacle climb, smash swing), all conditioned on the `HumanNature` animation variable.
- Docs: `pathfinding-plan.md`, `route-map-proposal.md`, `LESSONS.md`, `README.md`, `KAHLUA-LUA51.md`.
- Tests: run `C:\lua51\lua5.1 tests/test_bootstrap1.lua` from the folder. Currently 207/207 pass. Mutation checks are done by hand on a scratch copy with `HN_LUA` pointing at it.

### Game facts found in the 42.23 jar (decompiled with CFR)
- `IsoDoor.ToggleDoor` crashes for zombie bodies (calls `isLocalPlayer` on a null player) after opening. So we use `ToggleDoorSilent` plus `RecalcAllWithNeighbours`, `setSquareChanged`, a redraw and the sound. Double and garage doors are left alone. `IsoThumpable.ToggleDoor` is safe.
- `canBeOpenFromInside` is player-only: locked doors stay shut for bodies (except hoppable half doors).
- Zombie path requests set `canThump = true`: the game's routes go straight through doors, windows and barricades. This is why bodies walk into barricades and stop.
- `PathFindBehavior2` is exposed to Lua (`getTargetX/Y`, `getPathLength`, `hasStartedMoving`, `isGoalNone`, ...). Success and failure both end in idle; on failure the body is far from the target.
- `IsoWindow`: `smashWindow()` (sound, noise, alarm, pathfinder update) plus `addBrokenGlass(chr)`; `isPermaLocked`, `isInvincible`, `isGlassRemoved`.
- Animation `SetVariable` events work for any character and variable name (used for the smash hit timing).
- Buildings: `sq:getBuilding():getDef()` gives a BuildingDef (`getID`, `getRooms`); RoomDef has `getRects` (RoomRect `getX/getY/getW/getH`; `getX2` is one past the end), `getZ`, `getName`. All exposed to Lua.
- The Spawn Selector mod removes all zombies near a new spawn (30 tiles while its picker is open, 20 tiles for 15 s after arrival). That was the "bodies vanish after load" bug.
- Seen once: a Java exception inside an existing method logged a stack trace but the Lua went on to the next line.

### GitHub
- Repo `Lebanon-PZ/Human-Nature---NPC-Framework`. The saved git login is a fine-grained token without this repo. Fixed with `credential.useHttpPath true` in this repo's local git config; Joe signed in once, and command-line pushes from here now work.

### Useful commands (Lua console in debug mode)
- `HumanNature.routeMap()`, `HumanNature.moveLog(true / false / "detail")`, `HumanNature.moveProbe()`, `HumanNature.spawn()`, `HumanNature.walkTo(x, y, z)`, `HumanNature.list()`. The debug menu has the same items.

## 4. Open questions and next steps

- Joe to test v0.1.10 to v0.1.13 in game (store-to-store walk, the map debug item) and send console.txt.
- Route map step 2: plan "send here" walks over the map (cheapest chain of doors and windows), and build a building's map only when that planner needs it. Then step 3 (check each door at its stop, repair and replan, per-survivor memory with the 1-hour recheck), step 4 (keep planned routes as a route cache), step 5 (between buildings through "outside").
- Push the 9 waiting commits when Joe says so (milestone rule).
- Open from the plan: tall fences (needs a tall-fence climb animation on the body), fence worth-it check, group moves, danger-aware routes, far travel handoff.
- Later ideas from Joe: glass removal as an action; loot-against-risk choice for smashing.
- Known limits: `findWayThrough` looks only within 6 tiles and uses straight-line distance; long multi-room routes need the route map. A full test pass of Bootstrap 1 and 2 is still the first milestone.

## 5. Update, Dec 17 (v0.1.14)

- Joe's v0.1.13 test: survivor shut in a bathroom (door locked) looped and gave up. Cause: the look-around drops any door or window whose far side isn't closer to the goal, so the broken window to the outside was never considered.
- v0.1.14 = route map step 2: a stuck walk plans over rooms and doors (`RouteMap.plan`, `Walk.planHop`), walks stop by stop, replans from each new room, drops stops it can't reach. Map built on first stuck in a building; rooms keyed by `getIDString()` (numeric ids overflow Lua numbers). Look-around stays as fallback.
- Tests 223/223. Not yet tested in game: v0.1.14. 10 commits wait to be pushed.
