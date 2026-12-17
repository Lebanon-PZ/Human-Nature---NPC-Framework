# Reference notes: how other NPC mods handle the foundation

Read-only study of the mods in `C:\Users\josep\Zomboid\alife-source`, 2026-12-16, against Bootstrap 1 (v0.1.3). These are ideas in my own words; no code was copied. Each idea we took was checked in the 42.23 jar before use.

| Piece | What they do | What Human Nature does now |
| --- | --- | --- |
| Making a body | ProjectSurvivors (PS) uses the same `createZombie` call we use, then turns off random dressing, makes it useless, gives it no teeth and god mode, and dresses it from the record | Same calls. Added no teeth and the random-dressing switch in v0.1.3 |
| Tagging a body | PS writes a ModData marker on the body. A-Life sets an animation variable (`ALifeActor`) and also uses ModData | Animation variable `HumanNature` only. Our rule forbids body ModData |
| Look | PS stores skin, hair, beard and hair color and puts them back; colors kept strictly between 0 and 1 | Same idea, built before reading theirs. PS also sets the beard color; we don't yet |
| Save | PS removes every body at OnSave and lets them come back after; one ModData root with a schema number and upgrade steps | Same |
| Range | PS builds within 42 tiles, removes past 45, and also checks distance to the edge of the loaded area (builds 14+ inside, removes within 10). A-Life measures the same edge distance | 30/40 tiles plus the same edge rule (added v0.1.3) |
| Teleport | PS removes all bodies when the player jumps 40+ tiles at once | Covered by the edge rule: after a jump the bodies are near or past the edge and get removed |
| Leftover bodies | PS sweeps every 3 s for quiet bodies that aren't its own. A-Life remembers where a body was lost and removes plain zombies that appear there for 30 minutes, because a lost body can come back as a plain zombie in the NPC's clothes | Sweep every 10 s: our tag only (never other mods' bodies), plus plain zombies in a person's clothes within 15 tiles of them |
| Losing a body | A-Life waits 2 s before calling a body lost, allows 3 misses, and logs place facts (edge distance, nearby chunks loaded) | One loss line with square, death, list, state and edge distance; rebuild waits 5-60 s; 45 s settle after loading |
| Start-up | PS waits 3 s after start, A-Life 5 s | 45 s, from our own tests: bodies built in the first ~30 s were lost. Cause still unknown; the edge distance in the loss line should show if it is the loaded-area check |
| Walk orders | After every walk order PS forces the pathfinder state (`bPathfind` on, not moving). The jar shows why: the straight-line state vanilla picks for a clear line sends useless zombies straight to idle | Same, from v0.1.4, after the v0.1.3 test showed walkers idling 2-6 tiles from open goals |
| Doors | PS does not trust the engine pathfinder with closed doors: it builds its own route over squares with a cost for closed doors. It opens a door by trying it and checking it opened, and treats interior doors as openable even if flagged locked | Walk to the near side first, then through (v0.1.2). Try-then-check and the interior-door rule added v0.1.3 |
| Stuck | PS moves a body boxed in for 10 s to the nearest open square and has give-up timers for doors and detours | 3 s without moving = retry, look for a door toward the goal, give up after 4 tries. No "move to open square" rescue yet |
| Fences | PS has its own vault handling for its human animations | The game makes a walking zombie body climb a low fence it bumps; nothing extra needed (Bootstrap 2) |
| Windows | PS opens a window by trying it and checking it opened | Same, at the near side, like doors. The game climbs the body through an open window by itself |
| Stairs | PS finds stairs within 25 tiles when the target is on another floor, walks to them first, then on | Same idea within 15 tiles (Bootstrap 2) |
| Fleeing | PS flees when hurt (within 4 tiles, 7 tiles away, 5 s at most) and runs with its own animation set | Flee from any zombie within 6 tiles, 12 tiles away, back to the old goal after 10 s calm. Walking speed until we have human animations |
| Human look | PS gives bodies human actions through its own anim set files that reuse the player's animations, switched on by one variable | Same idea, our own four rule files (idle, wait, walk, run) using Bob_Idle/Bob_Walk/Bob_Run, priority 20, switched on by the HumanNature tag (v0.2.1) |
| Zombie voice | PS and A-Life stop the voice sound after it starts | We point the voice at a name with no sound, so it never starts (v0.2.1) |
| MP owner | A-Life keeps each body's walk order on the server and has the owning client (where the body isn't remote) carry it out. Week One's movement lives in main Bandits, which isn't in the folder | Single player only for now. Test C prints the code reading plus A-Life's design as evidence |

## Not taken (and why)
- PS turns bodies non-solid (`setSolid(false)`) so the player can walk through them. Joe decided 2026-12-16: NPCs stay solid.
- PS's own door pathfinding graph is large (thousands of lines). Our two-leg route is enough for Bootstrap 1; a real route planner belongs with the brain work.
- A stuck "move to open square" rescue: worth adding in Stage 1, after the basics pass in game.
