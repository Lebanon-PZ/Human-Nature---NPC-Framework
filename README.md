# Human Nature: Bootstrap 2 (v0.1.22)

Stage 1 (Walkers), first two pieces. Bootstrap 1: spawn, look, walk, doors, save and reload. Bootstrap 2: windows, low fences, stairs, keeping away from zombies. Single player only. Fresh saves only. Built and checked against game 42.23.0.

## What it does
- One debug command spawns a survivor on a zombie body 2-4 tiles from you. Random human look (skin, outfit, hair), a name from the game's name lists.
- The body is quiet: `setUseless(true)` (no hearing, no spotting, no target, no wander), `setNoTeeth(true)` (can't bite even with a target) and invulnerable. It carries the animation variable `HumanNature` as its tag (not ModData).
- It walks to the near side of the nearest closed, unlocked door within 8 tiles, opens it, then walks through to the far side. With no door nearby it walks 4-6 tiles to an open spot. A walk that stalls looks for a closed door toward its goal within 6 tiles and goes via that.
- Windows are handled like doors: walk to the near side, open it, walk on; the body climbs through by itself. Low fences: the body climbs them by itself while walking. Stairs: for a goal on another floor it walks to the stairs first.
- A zombie within 6 tiles makes a survivor walk about 12 tiles the other way; after 10 s with nothing within 10 tiles it goes back to what it was doing. It runs while fleeing.
- Perception stage 1 (v0.1.15, perception-plan.md): a survivor notices you when you are within 20 tiles, on their floor or one up or down, in front of them (or within 3 tiles on any side), and nothing blocks the line between you. A standing survivor turns to look and keeps watching as you move; a walking or running one notices but keeps going. Not verified in game yet.
- Perception stage 2 (v0.1.17): sight is 20 tiles times light (night 0.4), weather (fog up to -60%, rain up to -30%, only when you are outside) and sneaking (0.6, with the felt ring down from 3 tiles to 1.5, only before they have seen you), never under 4 tiles. Light and weather are read once per 10 s for everyone. A survivor keeps the spot where they last saw you and faces it when they lose you. Lamps and flashlights do not count yet (open call). Stage 1 works in game (Joe, Dec 17); stage 2 is not verified in game yet.
- Survivors look and sound human: human skin, the player's own idle, walk and run animations (our rule files in media/AnimSets/zombie, matched only by the HumanNature tag), and no zombie groans (their voice is pointed at a name with no sound).
- Bodies are built as soon as the world is running. The one exception is the mod Spawn Selector: in a new game it removes every zombie near the player while its spawn picker is open and for 15 s after you arrive, so bodies wait until then (plus 3 s). A spawn in that window makes the person at once; the body appears when the clearing is over.
- The person lives in one global ModData root, `HumanNature`, schema 1. No ModData is written on the body.
- Before every save the body is removed, so the save holds only the record. After a reload the same person comes back with the same name, outfit, skin, hair and tile.
- The body is removed when you go 40+ tiles away or it gets within 10 tiles of the loaded-area edge, and rebuilt when you are within 30 and it is 14+ tiles inside the loaded area.
- Every ~10 s a sweep removes leftover tagged bodies, and plain zombies wearing a person's clothes within 15 tiles of that person. Other mods' NPC bodies are never touched.

## Files
| File | What it holds |
| --- | --- |
| `Contents/mods/HumanNature/42/mod.info` | id HumanNature, versionMin 42.23.0 |
| `common/media/sandbox-options.txt` | page "Human Nature": Survivors on, Debug tools |
| `lua/shared/HumanNature/HN_Core.lua` | version, log, fail-once guard, settings |
| `HN_Store.lua` | the ModData root, schema, upgrade step |
| `HN_Look.lua` | random look, dress and rebuild |
| `HN_Body.lua` | make, quiet and remove a zombie body |
| `HN_Walk.lua` | walking, doors, stuck retries, route planner |
| `HN_Move.lua` | movement log and pathfinder probe (pathfinding Stage 0) |
| `HN_RouteMap.lua` | room-and-door map of buildings (route-map-proposal.md, step 1: map only) |
| `HN_Runtime.lua` | the loop, watchdog, save hooks, commands |
| `HN_Tests.lua` | Week 1 tests A, B, C |
| `lua/client/HumanNature/HN_DebugMenu.lua` | right-click "Human Nature (debug)" menu |
| `tests/test_bootstrap1.lua` | harness test: `lua5.1 tests/test_bootstrap1.lua` |

## Call rates
| Loop | How often | Why |
| --- | --- | --- |
| OnTick | counter only, every frame | the cheapest way to get a real-time beat |
| Brain pass | every 15 frames (~4/s at 60 FPS) | opens a door 1 tile ahead before a walking body reaches it |
| Watchdog | every 4th pass (~1/s) | build/remove bodies by range and loaded edge, re-quiet, save tile, stuck checks |
| Flee check | each watchdog pass (~1/s), only while a body is out | one shared scan of loaded zombies, then a cheap check per survivor |
| Sweep | every 10th watchdog pass (~10 s) | one pass over loaded zombies: strays and plain copies in an NPC's clothes |
| OnSave | once per save | remove bodies before the map is written |
| Debug menu | once per right-click | returns at once when debug is off |
| Load log | once a real minute, debug only | passes per minute and slowest pass |
| Room-and-door map | only when a survivor needs a building (from route map step 2 on) or on the debug command; never at load or per walk order; a few rooms per brain pass while one waits | room edges only, once per building per session |
| Seeing the player | rides on the watchdog: per survivor with a body, every pass (about 1 s) while a player is within 12 tiles and unseen, every 2 s when seen, beyond 12 tiles, or nobody in range; survivors take turns | plain math first; at most 1 facing call and 1 line check per look; a turn only when the player moved half a tile; a log line only on a change |
| Movement log | at most every 2 s per survivor with a goal, only while the log is on | records route found/failed, arrival, stuck; standing survivors cost nothing |

## Console lines
- Loaded: `[HumanNature] loaded v0.1.22`
- Body range (v0.1.22, Joe): bodies now exist across the game's loaded area (at most 152 tiles across, IsoChunkMap.CalcChunkWidth), built 14+ tiles inside its edge and removed within 10 tiles of it: out to about 65 tiles from the player on a 1080p or larger screen, about 40 on 1366x768. This replaces the 30/40-tile range in the notes above; 75/80 remain only as a backstop. Sight ranges reset to match: clear day 70, edge of view 35, heavy rain 49, thick fog 17, unlit night 10, lit at night 70; an unseen player past 40 tiles is checked every 4 s. Not verified in game: whether the game leaves far bodies alone (watch for `was taken by the game` lines).
- Realistic ranges (v0.1.21, Joe: 1 tile is about 1 m): clear day 40 tiles (the body range), half that at the edge of their view (past 60 degrees off centre), heavy rain 30, thick fog 16, unlit night 10, lit at night 40, sneaking x0.7, felt at 3 (1.5 sneaking), beam on the back 15, never under 3. Supersedes the 20/8/14/12 numbers in the notes above. The sight check says `at the edge of their view, limit N`. Not verified in game.
- Light on their back (v0.1.20, Joe): at night `<name> notices your light on them, N tiles away and turns to look` when your flashlight beam lands on a survivor facing away, or a beamless light (lantern) is close. The sight check adds `your held light lands on them true/false`. Not verified in game.
- Lit areas (v0.1.19, Joe's v0.1.18 test: a flashlight showed him, street lights and room lights did not): at night an active street light or lamp within its radius (outdoor lamps light only someone outside, indoor lamps only their own room) and a switched-on room light with power also show you. Worked out once per 2 s per player and shared; the cell's light-source list is walked once per 10 s. The sight check adds `light parts: held light N, square N, room light N, lamps N (N light sources within 30 tiles)`. Not verified in game.
- Light shows you (v0.1.18, Joe): at night a held light that is on gives the full 20 tiles, `... (your light shows you)`; lamp or fire light on your square counts by brightness, `(sight N tiles: dark but some light is on you)`. The sight check adds `sky light N of 100, light on you N of 100 (your square reads N)`. Not verified in game: what a dark square reads at night.
- Fair sight (v0.1.17): a short sight is named in the notice line, `... and turns to look (sight 8 tiles: dark)` (also `bad weather`, `you were sneaking`); losing sight says where, `<name> loses sight of you, last seen at x,y`. The sight check line shows the current limit and the last seen spot.
- Sight check (v0.1.16, debug menu or `HumanNature.sightCheck()`): `[HumanNature] <name> sight check: N tiles away (limit 20); floors apart N (limit 1); you are in front (N of 100); you invisible false; line clear true; sees you now true`. With the Invisible debug cheat on: `<name> would notice you, but you are invisible (debug cheat). Turn Invisible off to be seen`, once a session.
- Sight (v0.1.15): `[HumanNature] <name> notices you, N tiles away and turns to look` (or `, but keeps walking` / `, but keeps running`); `[HumanNature] <name> loses sight of you` after 5 s unseen. In debug mode the same text shows over your character.
- Running: `[HumanNature] running (single player, debug tools true)`
- Spawn: `[HumanNature] spawned <name> (n1, ...) at x,y,z; walking via x,y through the door at ...`
- Spawn while Spawn Selector clears zombies: `[HumanNature] Spawn Selector is clearing zombies near your new spawn; <name>'s body is built in N s`
- Another way through (when a walk is stuck): `[HumanNature] <name> heads for the window at x,y first` (or door; a window locked for good adds ` to smash it (weight N, N zombies near)`); `<name> can't reach the window at x,y; looking for another way`; `<name> finds no other door or window within 6 tiles`; it also says `heads for the open door` / `heads for the broken window`; debug adds `<name> looked within 6 tiles: door 10911,9819 (score 7), window at 10909,9816 (barricaded), ...`
- Door: `[HumanNature] <name> opened a door at x,y`
- Arrived: `[HumanNature] <name> arrived at x,y (doors opened: 1, windows opened: 0, windows smashed: 0)`
- Save: `[HumanNature] save: removed 1 bodies before saving; 1 people saved (schema 1)`
- Reload: `[HumanNature] save root loaded: 1 people (schema 1)`
- Tests: `[HumanNature] TEST A RESULT: ...` (same for B and C)
- Body lost: `[HumanNature] <name>'s body was taken by the game N s after it was built, N s after the world loaded (square ..., dead ..., in zombie list ..., useless ..., same outfit ..., state ...); next body in 5 s`
- Stuck: `[HumanNature] <name> is stuck, retry 1 (state ..., N tiles from the goal)`
- Sweep: `[HumanNature] removed a leftover Human Nature body at x,y` / `removed a plain zombie wearing <name>'s clothes at x,y`
- Windows/stairs: `<name> opened a window at x,y`, `<name> heads for the stairs at x,y first`
- Smash: `<name> smashed a window at x,y (it was locked for good)`; if the swing animation did not play it adds `; the smash animation did not play` (the window still breaks after 3 s). Debug: `<name> starts smashing the window at x,y`
- Won't open (once per door or window per walk): `<name> can't open the window at x,y: locked for good and can't be broken` (or `barricaded`; doors: `locked`, `a double door (not handled yet)`, `a garage door (not handled yet)`)
- Climbing (debug only, once per climb): `<name> is climbing (ClimbThroughWindowState, outcome success)`; `obstacle` means furniture on the far side, `fall` means no floor
- Fleeing: `<name> runs from N zombie(s) toward x,y`, `<name> feels safe and goes back to x,y`
- Slow build: `[HumanNature] building <name>'s body took N ms`
- Movement log (pathfinding plan Stage 0; on in debug, or `HumanNature.moveLog(true)`, or the debug menu): one line a minute, `[HumanNature] move: N route requests, N checks, avg N.N ms, slowest N ms, N stuck, N gave up, N arrived (last minute)`; a check over 15 ms is named at once (`[move] slow check: ...`). Detail lines per walk with `HumanNature.moveLog("detail")`: `[move] <name>: send here order to x,y,z`, `route found, N tiles to walk`, `the game found no route to x,y (standing N tiles away)`, and a summary per walk.
- Probe (`HumanNature.moveProbe()` or the debug menu): `[probe] <name>: at x,y, state ..., target x,y, path length N, moving by path ..., started ..., cancelled ..., bPathfind ..., bMoving ...`
- Trouble: `[HumanNature] <call> failed, disabled for this session: ...`

Lua console shortcuts: `HumanNature.routeMap()`, `HumanNature.moveLog(true)`, `HumanNature.moveProbe()`, `HumanNature.overFence()`, `HumanNature.throughWindow()`, `HumanNature.takeStairs()`, `HumanNature.fleeTest()`, `HumanNature.spawn()`, `HumanNature.list()`, `HumanNature.walkTo(x, y, z)`, `HumanNature.removeAll()`, `HumanNature.testA()`, `HumanNature.testB()`, `HumanNature.testC()`.

## Known gaps
Versions restarted at 0.1 on 2026-12-16; v0.1.x and v0.2.x numbers below are old test builds.

- Bodies made in roughly the first 30 s of a new game vanished (old v0.1.0 and v0.1.1 tests). Cause found on 2026-12-16 (new v0.1.2): not the game but the mod Spawn Selector, which removes all zombies near a new spawn for a while. The old 45 s wait after every load is gone; bodies now wait only while Spawn Selector is clearing. The 5-60 s rebuild wait stays as a safety net for any other mod that clears zombies.
- Zombies set to None does not block NPC bodies: Test A passed in v0.1.1 (run 51 s after loading).
- The zombie pathfinder won't route through a closed door; v0.1.2 walks to the door first.
- v0.1.3 test: walkers idled 2-6 tiles from goals with no door in the way. Cause found in the jar: for a clear line, vanilla picks a straight-line walk state that sends useless zombies straight to idle. v0.1.4 forces the pathfinder state after every walk order. Not yet tested in game.
- v0.1.3 test: one brain pass took 2557 ms in the zombies-None world. Suspected: the game builds each body from scratch there. v0.1.4 logs any body build over 100 ms.
- NPCs stay solid (Joe's call).
- Survivors walk without footstep sounds for now.
- v0.1.7 (lined up with pathfinding-plan.md): the Lua route search from v0.1.4/v0.1.5 is gone; the game finds routes. When a walk gets stuck (for example at a barricade, which the game's zombie routes walk straight into), the survivor looks within 6 tiles for another door or window that gets it closer, walks to the side it is on, and opens it. Costs from the plan: door 2, window 8, so doors win unless a window is more than 6 tiles closer. Windows locked for good are smashed only when chosen, with a weight of 30 plus 3 for each zombie within 6 tiles (Joe, Dec 17), so a survivor picks a quieter window or a door when it can; later this weight becomes the "is the loot worth the zombies" choice. A window it can't reach is dropped and the next one tried. v0.1.8 (Joe's test: stuck at a barricade with an open door and a smashed window a few tiles away): open doors (cost 0) and open or smashed windows (cost 6) count as ways through too; after opening or reaching one, the survivor steps through to its far side before heading for the goal, so the game's route can't turn back to the barricade. v0.1.9 (Joe): a smashed window with glass still in the frame costs 6 more (12 in all) than one with the glass cleared, so a clean one wins when it's close; removing glass becomes an action later. v0.1.10 (Joe: long walks loop, decisions slow): each door or window is used once per walk, a walk tries at most 5 ways through and then gives up (`gave up walking to x,y (tried 5 ways through)`), and when the game gives up on a route (the survivor stands idle, more than 1.5 tiles short) that counts as stuck after 1 second instead of 3. v0.1.11 (Joe's strip-mall test: back and forth, then a smash with an open door 4-6 tiles away): a way through already used is no longer shut, it costs 8 more per use, and the one just crossed costs 20 more (so no going straight back); smashing is only chosen when there is no other way through at all; and a walk that gave up no longer sends one more path order (that crashed and switched walking off for the session). Stuck lines now say where the survivor stands. v0.1.12: room-and-door map, step 1 of route-map-proposal.md: each building a survivor walks in gets a map of its rooms and the doors and windows between them (debug line `[route map] building N (name): N rooms, N doors, N windows, N to the outside, built in N ms`; the debug menu or `HumanNature.routeMap()` lists every link of the building you stand in). Walking doesn't use it yet. v0.1.13 (Joe): a building is mapped only when a survivor needs it, not at load and not on every walk order; for now only the debug command builds one. v0.1.14 (Joe's v0.1.13 test: shut in a bathroom with a locked door, the survivor looped and gave up, because the look-around only counted doors and windows that lead toward the goal and so never saw the broken window leading outside): route map step 2. A stuck walk now plans over rooms and doors: this room, the places its doors and windows lead to (outside is a place too), on to the goal's room; the cheapest chain wins, with the same costs as before and a smash only when no other chain exists. Lines: `<name> plans a way with N stops: window x,y, then door x,y`, one per stop as the plan is redone from each new room. After stepping through a stop the next one is planned at once (no waiting to get stuck), and only once the survivor stands on the far side. A stop that can't be reached or opened is dropped and the way planned again. A building is mapped the first time a survivor is stuck in it or heading into it (debug line `is working out the building's rooms and doors`); once mapped, a send-here order plans straight away. The 6-tile look-around stays as the fallback (same room, open ground, another floor). Rooms and buildings are now keyed by the game's exact id text, because the numeric ids are too big for a Lua number. Joe's v0.1.8 test: through the door, and through a window when the door was locked.
- v0.1.1 (after the first Bootstrap 2 game test): fences and windows are climbed with the player's own climb animations (our rule files in climbfence and climbwindow; falls and lunges still use the zombie ones). A climb no longer counts as stuck, so no new walk order lands mid-climb. Doors open without the game's own door toggle, which threw an error for every door a body opened in 42.23. Double and garage doors stay shut for now. Windows that are locked for good get smashed (Joe's call): smash sound, a noise zombies hear, house alarm, glass on the floor. v0.1.3: the survivor stops next to the window, faces it and swings with the player's own smash animation (our rules idle/HN_HumanSmashWindow.xml and pathfind/HN_HumanSmashWindowWalk.xml); the glass breaks when the swing lands, and the walk goes on when the swing ends.
- A door or window that won't open is logged once with the reason and not tried again on that walk. Route choice skips locked exterior doors (many front doors are locked).
- Multiplayer: NPCs are off. Test C prints what the code shows about MP.
- If the game crashes before saving, the engine may keep the body as a plain zombie. On the next load the mod removes a zombie with the same outfit within 12 tiles of the record before rebuilding.
