# Human Nature: Bootstrap 2 (v0.1.6)

Stage 1 (Walkers), first two pieces. Bootstrap 1: spawn, look, walk, doors, save and reload. Bootstrap 2: windows, low fences, stairs, keeping away from zombies. Single player only. Fresh saves only. Built and checked against game 42.23.0.

## What it does
- One debug command spawns a survivor on a zombie body 2-4 tiles from you. Random human look (skin, outfit, hair), a name from the game's name lists.
- The body is quiet: `setUseless(true)` (no hearing, no spotting, no target, no wander), `setNoTeeth(true)` (can't bite even with a target) and invulnerable. It carries the animation variable `HumanNature` as its tag (not ModData).
- It walks to the near side of the nearest closed, unlocked door within 8 tiles, opens it, then walks through to the far side. With no door nearby it walks 4-6 tiles to an open spot. A walk that stalls looks for a closed door toward its goal within 6 tiles and goes via that.
- Windows are handled like doors: walk to the near side, open it, walk on; the body climbs through by itself. Low fences: the body climbs them by itself while walking. Stairs: for a goal on another floor it walks to the stairs first.
- A zombie within 6 tiles makes a survivor walk about 12 tiles the other way; after 10 s with nothing within 10 tiles it goes back to what it was doing. It runs while fleeing.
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
| Movement log | at most every 2 s per survivor with a goal, only while the log is on | records route found/failed, arrival, stuck; standing survivors cost nothing |

## Console lines
- Loaded: `[HumanNature] loaded v0.1.6`
- Running: `[HumanNature] running (single player, debug tools true)`
- Spawn: `[HumanNature] spawned <name> (n1, ...) at x,y,z; walking via x,y through the door at ...`
- Spawn while Spawn Selector clears zombies: `[HumanNature] Spawn Selector is clearing zombies near your new spawn; <name>'s body is built in N s`
- Route: `[HumanNature] <name> plans a way to x,y: N steps, M stops, through the window at x,y` (on a "send here" order or when a walk stalls); `<name> can't get from x,y to x,y; looking for another way`; `<name> finds no way to x,y (reason)`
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
- Movement log (on in debug, or `HumanNature.moveLog(true)`, or the debug menu): `[move] <name>: send here order to x,y,z`, `[move] <name>: route found, N tiles to walk` (adds `; it ends at x,y, short of the goal` when the game's route stops early), `[move] <name>: the game found no route to x,y (standing N tiles away)`, `[move] <name>: the game's walk ended at its target x,y`, summary `[move] <name>: send here to x,y arrived after N s, N tiles walked, N routes, N failed, N stuck` (or `gave up`)
- Probe (`HumanNature.moveProbe()` or the debug menu): `[probe] <name>: at x,y, state ..., target x,y, path length N, moving by path ..., started ..., cancelled ..., bPathfind ..., bMoving ...`
- Trouble: `[HumanNature] <call> failed, disabled for this session: ...`

Lua console shortcuts: `HumanNature.moveLog(true)`, `HumanNature.moveProbe()`, `HumanNature.overFence()`, `HumanNature.throughWindow()`, `HumanNature.takeStairs()`, `HumanNature.fleeTest()`, `HumanNature.spawn()`, `HumanNature.list()`, `HumanNature.walkTo(x, y, z)`, `HumanNature.removeAll()`, `HumanNature.testA()`, `HumanNature.testB()`, `HumanNature.testC()`.

## Known gaps
Versions restarted at 0.1 on 2026-12-16; v0.1.x and v0.2.x numbers below are old test builds.

- Bodies made in roughly the first 30 s of a new game vanished (old v0.1.0 and v0.1.1 tests). Cause found on 2026-12-16 (new v0.1.2): not the game but the mod Spawn Selector, which removes all zombies near a new spawn for a while. The old 45 s wait after every load is gone; bodies now wait only while Spawn Selector is clearing. The 5-60 s rebuild wait stays as a safety net for any other mod that clears zombies.
- Zombies set to None does not block NPC bodies: Test A passed in v0.1.1 (run 51 s after loading).
- The zombie pathfinder won't route through a closed door; v0.1.2 walks to the door first.
- v0.1.3 test: walkers idled 2-6 tiles from goals with no door in the way. Cause found in the jar: for a clear line, vanilla picks a straight-line walk state that sends useless zombies straight to idle. v0.1.4 forces the pathfinder state after every walk order. Not yet tested in game.
- v0.1.3 test: one brain pass took 2557 ms in the zombies-None world. Suspected: the game builds each body from scratch there. v0.1.4 logs any body build over 100 ms.
- NPCs stay solid (Joe's call).
- Survivors walk without footstep sounds for now.
- v0.1.4: route planner. The zombie pathfinder treats closed doors and windows as walls, so a "send here" order with a barricaded window in the way just failed. Now the order is planned first: the cheapest way on the survivor's floor, counting doors and windows it can open or smash, skipping barricades, locked outside doors, walls and furniture. A way through that can't be reached is dropped and another is planned. v0.1.5: v0.1.4 failed in game (the survivor didn't move) because the game's zombie pathfinder goes straight through anything a zombie can bang on, barricades included, so it walked into the barricade and stopped. Now the survivor walks the plan in short hops (a stop at every turn, at each door or window, and at least every 3 squares), opening doors and windows at the stops; a hop that can't be walked is marked and the way is planned again. Climbing through a window onto furniture uses the player's own crawl-and-climb-down moves (not yet checked in game that the body ends up on the far side).
- v0.1.1 (after the first Bootstrap 2 game test): fences and windows are climbed with the player's own climb animations (our rule files in climbfence and climbwindow; falls and lunges still use the zombie ones). A climb no longer counts as stuck, so no new walk order lands mid-climb. Doors open without the game's own door toggle, which threw an error for every door a body opened in 42.23. Double and garage doors stay shut for now. Windows that are locked for good get smashed (Joe's call): smash sound, a noise zombies hear, house alarm, glass on the floor. v0.1.3: the survivor stops next to the window, faces it and swings with the player's own smash animation (our rules idle/HN_HumanSmashWindow.xml and pathfind/HN_HumanSmashWindowWalk.xml); the glass breaks when the swing lands, and the walk goes on when the swing ends.
- A door or window that won't open is logged once with the reason and not tried again on that walk. Route choice skips locked exterior doors (many front doors are locked).
- Multiplayer: NPCs are off. Test C prints what the code shows about MP.
- If the game crashes before saving, the engine may keep the body as a plain zombie. On the next load the mod removes a zombie with the same outfit within 12 tiles of the record before rebuilding.
