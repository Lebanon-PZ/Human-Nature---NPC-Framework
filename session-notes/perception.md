# Perception: session notes (Dec 17-18, 2026)

Paste this into a new session to restore context. Project: Human Nature, Joe's Project Zomboid B42 NPC mod (Lua only, NPCs on zombie bodies). Folder: `C:\Users\josep\Zomboid\Workshop\HumanNature`. Read `CLAUDE.md`, `KAHLUA-LUA51.md`, `perception-plan.md` (the design and stages), `LESSONS.md` (lessons 20-28 are this work) and `session-notes/Pathfinding1.md` first.

## 1. Where we are

- Current version: **v0.1.23**. Everything is committed and **pushed** to GitHub (Joe's OK, Dec 18). Nothing waits.
- We are mid-way through `perception-plan.md`. **Stages 1 and 2 are built.** Next is **stage 3: survivors see zombies.**
- Tests: `C:\lua51\lua5.1 tests/test_bootstrap1.lua` from the folder, with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`. 354 of 354 pass.
- In game (Joe's log, v0.1.23): the Sight self-test gave 14 of 14 OK, and both survivors noticed him at night by moonlight. No Human Nature errors. (Start-up errors in his log come from the pzopt mod, not ours.)

## 2. What was built (all in `HN_Sense.lua`, wired in `HN_Runtime.lua`)

| Version | What a player notices |
| --- | --- |
| 0.1.15 | Survivors notice you and turn to look (stage 1) |
| 0.1.16 | Debug "Sight check"; a note when the Invisible cheat hides you |
| 0.1.17 | Night, fog, rain and sneaking shorten sight; last seen spot (stage 2) |
| 0.1.18 | A held light shows you at night |
| 0.1.19 | Street lights and lit rooms show you at night |
| 0.1.20 | A flashlight beam on a survivor's back makes them turn |
| 0.1.21 | Realistic sight distances (1 tile = 1 m); corner-of-the-eye rule |
| 0.1.22 | Bodies exist across the whole loaded area; sight ranges raised to match |
| 0.1.23 | Moonlight, movement, the flashlight's pool of light, muzzle flash, lightning, a lit survivor's eyes, silhouette; one-click Sight self-test |

## 3. Decisions (Joe's calls)

- Yes, light shows you at night: flashlight, street lights, room lights, fires (Dec 18).
- A light shone on a survivor's back is noticed (Dec 18).
- Ranges must be realistic, 1 tile = about 1 m (Dec 18). Numbers are in the Ranges table in `perception-plan.md`.
- Bodies should exist across the game's loaded area ("150 tiles"). Found: 150 is the *width* of the loaded square (19 chunks x 8 tiles = 152), so it reaches about 76 tiles each way from the player. Bodies now go out to about 65 tiles on a big screen (Joe's is 3440x1440), about 40 on 1366x768.
- All eight night-sight gaps were to be built (Dec 18). Seven are in; "a lit window draws them over" is left for stage 5 because it is a reaction, not seeing the player.
- Commit messages are public and written for players, like patch notes (Dec 18). Rule is in `CLAUDE.md`. The 9 older messages were reworded before the push.
- Joe is one person and can't test everything by hand: give him quick one-click tests. The debug "Sight self-test" is the pattern to follow.

## 4. The rules as they stand

Order of checks, cheapest first: distance, floors (same or one apart), in front, line clear.

- Range by day 70 tiles. Corner of the eye (more than 60 degrees off centre): half for a still player, 3/4 walking, all of it running. Behind: not seen.
- Heavy rain 49, thick fog 17 (weather only counts for a player outside), unlit night 10, full moon in a clear sky 30 (outdoors only).
- Lit at night (held light, street light or fire in reach, lit room with power, muzzle flash, lightning outdoors): 70.
- Sneaking x0.7 and felt ring 1.5, only before they've noticed you. In the dark: still x0.8, running x1.25.
- Felt from any side at 3 tiles (6 when running). Beam on the back 15, lantern glow 5. Floor 3.
- A survivor standing in light sees 0.6 as far into the dark. An unlit player with an outdoor light behind them shows at up to 35.
- The flashlight's pool of light (6 tiles ahead of the player) can be noticed within 30 tiles without seeing the player: "notices a light", once per 30 s.
- Lost sight after 5 s unseen; they face the last seen spot.

Call rates: rides on the 1/s watchdog. Each survivor has their own timer: every pass within 12 tiles, every 2 s to 40 tiles or once seen, every 4 s beyond 40 or nobody in range. Light and weather read once per 10 s for all. Light on a player worked out once per 2 s and shared. The game's lamp list walked once per 10 s per player. Shots and lightning are events and wake everyone to look.

## 5. Game facts found in the 42.23 jar (checked with `javap`, no CFR on this PC)

- `IsoGameCharacter.CanSee(obj)` is only `LosUtil.lineClear` between the two squares and "not Blocked". No facing, light or distance. `testVisionAdjacent` looks at `IsoCurtain`, so curtains are handled by the line check.
- `getDotWithForwardDirection(x, y)` uses the look vector (the drawn angle): 1 ahead, 0 at the side, -1 behind.
- `faceLocationF(x, y)` sets facing; it warns if asked to face the body's own spot. `ZombieIdleState` never changes facing.
- Light: `IsoGridSquare.getLightLevel(playerNum)` (what that player's game draws), `IsoPlayer.getTorchStrength()`, `isTorchCone()`, `getTorchDot()` (0.5 to 0.75 in item scripts; light distance 5 to 25).
- Lamps: `IsoCell.getLamppostPositions()` (a Stack of `IsoLightSource`: `getX/Y/Z`, `getRadius`, `isActive`). Fires, fireplaces and car headlights add their lights to this same list. Barbecues don't.
- Room lights: `IsoRoom.getLightSwitches()`, `IsoLightSwitch.isActivated()`, power from `sq:haveElectricity()` or `sq:hasGridPower()`. `IsoRoomLight` is not exposed to Lua.
- Sky: `getClimateManager()`: `getDayLightStrength`, `getFogIntensity`, `getRainIntensity`, `getCloudIntensity`. Moon: `getClimateMoon():getMoonFloat()` (0 to 1).
- Events: `OnPlayerAttackFinished(player, weapon)` with `weapon:isRanged()`; `OnThunderEvent(x, y, strike, light, rumble)`; `OnWorldSound` exists but its arguments are **not yet checked** (needed for stage 4, hearing).
- Movement: `isPlayerMoving`, `isRunning`, `isSprinting`, `isSneaking`, `isOutside`, `isInvisible`.
- Loaded area: `IsoChunkMap.CalcChunkWidth`: 8 tiles per chunk, 13 x 1.5 chunks scaled by screen size, at most 19 (152 tiles), 13 at 1366x768.
- `LosUtil.lineClear(cell, x0, y0, z0, x1, y1, z1, false)` is callable from Lua; compare `tostring(result) ~= "Blocked"`.

## 6. Things that went wrong (don't repeat)

- **Nothing happened in game, no error**: Joe had the Invisible debug cheat on. The code now says so. Check the cheat first when "nothing happens".
- **Name clash**: sight memory was stored as `st.lastX/lastY`, which the walking code already uses for stuck checks. 13 walk tests failed with no error. Sight fields are now `st.seenX/seenY/seenZ`. Check existing `st.` names before adding one (`HN_Walk`, `HN_Flee`, `HN_Move` all share that table).
- **Shares hide real distances**: night was "0.25 of day sight". Raising day sight would have silently raised night sight. Night is now written `10 / 70`.
- **A tie in time**: "already looked since the flash" used `>=`; a look in the same millisecond as a flash was missed. It is `>` now.
- **The game's brightness number alone** didn't show a player under a street light. Lamps and switches are now checked directly as well.
- **A break-it check that doesn't change the file** looks like a pass. The mod's Lua files use Windows line ends; confirm the swap landed (the fail count must move).

## 7. How the tests are set up

- The perception section is `-- 12.` near the end of `tests/test_bootstrap1.lua`, inside a `do ... end` block.
- Rule tests first set fixed round numbers (`S.RANGE = 20`, `DARK_MIN = 0.4` and so on), so retuning real numbers doesn't break them. A separate block restores the real numbers and checks them against the plan's table.
- Fakes for the player, sky, moon, lamps, rooms and `LosUtil` are globals near the top (`playerTorch`, `playerLight`, `playerMove`, `playerOutside`, `playerSneaking`, `climate`, `moonVal`, `lampList`, `sightBlocked`, `losBlocked`).
- Break-it checks: copy `common/media/lua` to the scratch folder, change one line, run with `HN_LUA` pointing at the copy. In that copy the 19 animation-rule tests always fail (no AnimSets there): 19 failures is the baseline.

## 8. Debug commands

- Menu: right-click, Human Nature (debug). Console: `HumanNature.sightTest()` (self-test, stand 8-15 tiles straight in front of a survivor, Invisible off), `HumanNature.sightCheck()` (one line on why the nearest survivor does or doesn't see you), plus the older ones in `session-notes/Pathfinding1.md`.

## 9. Next steps

1. **Stage 3: sees zombies.** Reuse the shared zombie scan in `HN_Flee` (one scan per second, never a second pass). Flee only from zombies they can see or that are very close; log zombies seen far off. Open call for Joe: should survivors flee from zombies they can hear but not see?
2. Stage 4: hears noise (check `OnWorldSound`'s arguments in the jar first). Stage 5: reactions (calm, curious, wary, alert), including the lit-window idea. Stage 6: sees other survivors.
3. Still to confirm in game: that the game leaves far-off bodies alone (watch for `was taken by the game` lines), and that the distances feel right in play.
4. Open: the README and LESSONS files in the repo still mention Joe's name and our test sessions; he was asked if he wants them cleaned up and hasn't answered.
5. A local branch `backup-before-reword` holds the old commit wording. It is not on GitHub and can be deleted once Joe is happy.
