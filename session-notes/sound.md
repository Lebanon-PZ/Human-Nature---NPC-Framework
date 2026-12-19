# Sound and hearing: session notes (v0.1.38 to v0.1.53, 2026-12-18)

Paste this into a new session to restore context. Project: Human Nature, Joe's Project Zomboid B42 NPC mod (Lua only, NPCs on zombie bodies). Folder: `C:\Users\josep\Zomboid\Workshop\HumanNature`. Read `CLAUDE.md`, `KAHLUA-LUA51.md`, `sound-plan.md` (the design, the stages, Joe's calls, the review), `pathfinding-sight.md`, the header of `HN_Sound.lua`, `LESSONS.md` (lessons 43 to 56 are this work), and the older notes in this folder first.

## 1. Where we are

- Current version: **v0.1.53**. Pushed to GitHub up to v0.1.50. Waiting to be pushed: v0.1.51, v0.1.52, v0.1.53 and two notes commits (and this file).
- The sound module is **stages 1 to 4 of `sound-plan.md`, built and seen in game**, plus a review and Joe's calls on its gaps.
- Tests, from the folder, with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`:
  - `C:\lua51\lua5.1 tests/test_bootstrap1.lua`: 939 of 939. Sections 16 to 22 are this work.
  - `C:\lua51\lua5.1 tests/test_testwindow.lua`: 75 of 75.
- **Other sessions edit this same folder.** v0.1.45, v0.1.48 and v0.1.49 (doors, fences, `HN_Walk.lua`, `HN_RouteMap.lua`) came from them. Before editing: `git status`, `git log`, and read the version in `HN_Core.lua` again right before bumping it. Never commit `CLAUDE.md` or `art/` (not ours).

## 2. What was built

| Version | What a player notices |
| --- | --- |
| 0.1.38 | Footsteps: step sound events in the walk, run and sprint animation rules. No Lua per step |
| 0.1.39 | Zombies hear survivors: real game noise by pace; a group shares one noise; the noise test button; the 15-tile stand-in removed |
| 0.1.40 | Survivors hear the game's noise (shots, shouts, footsteps): one listener, a shared list of 8, a counter for "anything new?" |
| 0.1.41 | People's ears: 1.5 times a Normal zombie's reach; sneaking no longer ignored |
| 0.1.42 | Survivors hear zombies: footsteps, growls, what a sound tells them, felt distance through walls and floors, crowds, dull ears, walking away |
| 0.1.43 | A body taken by a zombie clear comes back in about a second (was 5 s and more) |
| 0.1.44 | "Felt within 3 tiles" needs a clear line: no more sprinting from a zombie behind a wall |
| 0.1.46 | Standing survivors look all round every 6 s; a zombie in their own room makes them leave within 15 tiles; an idle zombie sets off at once after noticing |
| 0.1.47 | A growl carries 8 felt tiles (was 4) |
| 0.1.50 | Three walk-away questions (does it know, is a wall between, is it closing); the one-click Hearing self-test |
| 0.1.51 | Review: ten defects fixed |
| 0.1.52 | Joe's calls on the gaps: creeping, stopping when a known zombie or gunfire is on their way, fences, rough crowds, faint sounds, a new order wipes the old goal |
| 0.1.53 | Hearing self-test has 16 steps |

Files: `HN_Sound.lua` (new: all of noise and hearing), `HN_Flee.lua` (felt needs a line, look round, room rule, hooks for `hAway` and creeping), `HN_Chase.lua` (stand-in gone, first-pointing push, `Chase.holds` covers both tests), `HN_Runtime.lua` (wiring, `noiseTest`, `hearSelfTest`, quick rebuild, `Sound.bodies`), `HN_Body.lua` (`stepSound`, `setQuiet`), `HN_TestWindow.lua` (two buttons), `AnimSets/zombie/pathfind/HN_HumanSneak.xml` (new) and step events in `HN_HumanWalk/Run/Sprint.xml`.

## 3. The rules as they stand (all in `HN_Sound.lua`; the header has the detail)

Noise survivors make (zombies hear it by the game's own rules):
- Walk 7 tiles, run 11, sprint 14, creeping 2; half indoors. At most once per 2 s per moving survivor, only with a zombie in reach, and survivors within 5 tiles share one noise. Source is always nil.

What survivors hear:
- The game's noise through `OnWorldSound`, at 1.5 times a Normal zombie's reach. A player's noise under 20 tiles is "footsteps", 20 and over "a person". A zombie's is "banging".
- Zombies from the scan: a growl 8 felt tiles (35 looks in 100), a moving zombie's footsteps 6, its shuffle known for a zombie within 4. Eating: always heard. Lying or sitting: silent.
- Felt distance = real x 1 (nothing between), x 1.2 (outdoor wall or tall fence, by line check), x 1.5 (one room wall), x 2 (other building), plus 3 per floor.
- A crowd (5 or more unseen in earshot) feels half as far: "several", or "many" from 10.
- Past clear hearing, up to 1.5 times as far: "something faint", half the time.
- Dull ears: rain and fog by the game's sum, half while running.

What they do (the baseline; traits plug into `Sound.nerve`, `Sound.dull`, `Sound.wary`):
- Fleeing zombies they can see: sounds change nothing.
- Any sound, standing: turn toward it and look at once.
- A sure zombie, nothing between, felt within 4: creep about 5 tiles away, at most every 4 s. Getting closer: already at 8.
- Behind a wall or on another floor: turn and keep still.
- Banging within 10 tiles while they are indoors (not in another building): it knows, they go.
- Walking, and a sure zombie within 8 (or a shout or shot within 20) is on their way: stop. Quiet 10 s: go on. Still sounding after 30 s: go on anyway (creeping past a zombie), and not stopped again for a minute.
- A new order wipes the place they were going back to.

## 4. Joe's calls this session

- Sound is planned first, built in small stages, each with an in-game test. Reports under 100 words.
- Survivors hear by a zombie's rules, sneaking and walking included, but people hear better: 1.5 "feels right for now, might balance".
- **Baseline now, traits later**: build the ordinary careful person and leave one small function per number a trait could change. (Saved in memory.)
- What a sound is matters: footsteps (a person or a zombie?), a growl (a zombie), speech or a shot (a person).
- Distance should depend on the walls between.
- All six gaps I listed for stage 4, plus the two smaller ones: yes.
- "When she decides to walk away needs more logic": the three questions (v0.1.50).
- On the review's gaps: quiet walk yes; only stop for a zombie they know of; gunfire to be extrapolated now and expanded with traits; fences muffle "ever so slightly, depends on the fence"; crowds "a rough idea, no exacts"; far-off sounds "barely hear them but it should affect".
- **Fast-forward should be smooth, but don't build it now** (his last word, 2026-12-18). The plan for it is in `sound-plan.md`.
- He wants a one-click test for new behaviour where possible.
- Coughs and sneezes: in, as loud as a player's (35 tiles). Built in v0.1.54, after these notes.

## 5. Game facts found (42.23 jar, `javap`)

- `addSound(source, x, y, z, radius, volume)` (Lua global) -> `WorldSoundManager.addSound`. A noise lives 16 updates. Radius 0 or less: nothing.
- `WorldSound.init` sets `sourceIsZombie = source instanceof IsoZombie`; `getSoundAttract` returns 0 for those. So a body as source = silent to zombies. Pass nil.
- `WorldSound.init` fires `OnWorldSound(x, y, z, radius, volume, source)` for every noise, including ours (inside the `addSound` call).
- `IsoZombie.RespondToSound`: only with no recent target; reach = radius x hearing (Pinpoint 3, Normal 1, Poor 0.45) x hat and weather; different room x 1.2, in/out x 1.4 on the distance share; a floor = 3 tiles. Useless zombies return early.
- A player's footsteps: `IsoGameCharacter.DoFootstepSound(float)`: walk about 7, run 11, sprint 14, half indoors, on every other step. Shout 30 (megaphone 90), whisper 6, hit 5, cough 35.
- `IsoDoor.Thump` (and thumpables, windows, barricades) adds a noise of 20 with the thumper as source. A survivor's body can be that thumper.
- Animation events: `PlaySound` (any named sound from the body's emitter, registered for every character) and `Footstep` (on a zombie: `ZombieFootstepsCombined`, only with a listener within 15 tiles). Sound names: `HumanFootstepsCombined`; voices `VoiceMale...` / `VoiceFemale...` (ShoutHey, WhisperPsst, PainFrom..., Death..., ClimbWindow, Cough and so on). No spoken words exist.
- `IsoZombie.addFootstepParametersIfNeeded()` gives a zombie the step sound's parameters.
- `IsoRoom.getBuilding()`. Zombie state names are in `zombie/ai/states` (the `MOVING` set in `HN_Sound.lua` lists the walking ones).
- `IsoGameCharacter.getWeatherHearingMultiplier`: 1 - rain x 0.33 - fog x 0.1.
- The debug "remove all zombies" (several menus) removes our bodies too; we don't hook it, we rebuild.

## 6. Things that went wrong (don't repeat)

- **Two numbers multiplied behind my back.** Growl 4 tiles x wall 1.5 meant a growl through a wall was heard under 3 tiles. Work out the worst mix by hand.
- **An old stand-in outlived the real thing.** "Felt within 3 tiles" ignored walls and had no console line. When adding a real system, hunt for the stand-ins it replaces; give every rule a console line.
- **"Others" included themselves.** The group rule silenced a lone walker every other time: their own 2 s old noise counted. Notes now carry whose they are.
- **`instanceof IsoZombie` is true for our bodies.** Always ask "is it one of ours?" (`Sound.bodies`).
- **"Not idle" is not "moving".** List what counts (the `MOVING` set), so anything new is "not" until we say so.
- **A test that passed before its fix.** Timing aliasing: listening once a second when the code waits two after a miss. A new test must fail on the old code first.
- **A script that stopped halfway and "all pass" all the same.** Check the test total went up after adding tests.
- **Random spots broke exact log checks.** The heard spot has a random miss; assert on what matters ("keeps still"), not the whole sentence.
- **Test worlds leak.** A leftover zombie from an earlier part made a survivor walk off mid window-smash. That one was a real missing rule, but check `fresh()` resets what a part depends on.

## 7. Debug commands

- Test window (K): "Noise test: do zombies hear?" (12 s, Invisible on), "Hearing self-test" (16 steps, moves nobody).
- Console: `HumanNature.noiseTest()`, `HumanNature.hearTest()`, plus the older ones.
- Console lines to look for: `makes noise (walk, 7 tiles)`, `hears footsteps / a zombie / banging / a person / a noise / something faint / several zombies / many zombies, about N tiles away` with `through a wall`, `through walls`, `on another floor`, and endings `and turns toward it`, `and walks away from it`, `(it knows they are there)`, `(it is coming closer)`, `turns toward it and keeps still`, `and stops: it is on their way`; `hears nothing more (and goes back to x,y)`; `has waited long enough and creeps on / goes on to x,y`; `feels a zombie right beside them`; `sees a zombie, N tiles away, in the room with them`.

## 8. Still open

- **Stage 6, voices** (grunt on climbing, "hey" on first seeing a player, a scream, the talk pipe). Needs Joe's call on coughs and sneezes.
- **Smooth fast-forward**: built in v0.1.55, after these notes (Joe's go-ahead the same day). Joe, in game: works. Coughs and sneezes (v0.1.54) also seen in game: both buttons work, and another survivor heard a cough 30 tiles away as a person.
- Not yet seen in game: the creeping walk by eye; the group noise test; the horde frame-rate test; a zombie on another floor; a crowd; stopping for a zombie on the way; `hears nothing more`.
- Not measured: whether the game plays step sound effects for bodies far from the player, and at what cost.
- Later, with other systems: where to go (an exit, not a dead end), fighting, groups, traits.
- From before, still open: README and LESSONS mention Joe's name and test sessions; local branch `backup-before-reword`; `CLAUDE.md` and `art/` have changes that aren't ours.
