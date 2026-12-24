# Living: session notes (v0.2.90 to v0.2.104)

Paste this into a new session to restore context. Project: Human Nature, Joe's Project Zomboid B42 NPC mod (Lua only, NPCs on zombie bodies). Folder: `C:\Users\josep\Zomboid\Workshop\HumanNature`. Read `CLAUDE.md` and `KAHLUA-LUA51.md` first. The design, with a dated note for every build, is `living-plan.md`. The game's own rules and numbers are in the header comment of each module.

## 1. Where we are

- **Living is complete**: stages L1 to L9 of `living-plan.md` are built (v0.2.104, 2026-12-23).
- Tests, from the folder, with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`: `C:\lua51\lua5.1 tests/test_bootstrap1.lua` (5184 of 5184) and `tests/test_testwindow.lua` (389 of 389). About 15 seconds.
- In game, one press each: Living self-test, Day test, Far test, Ill, Treatment, Home, Larder, Stock, Bag, Pack, Drink, Eat, Sleep, Dead tired, Starve.
- Joe's rule for all of it (2026-12-23): "We stay true to vanilla and when we can't, we use real world logic."

## 2. How it is put together

| File | What it holds |
| --- | --- |
| `HN_Needs.lua`, `HN_Moods.lua` | Hunger, thirst, tiredness: worked out from the time gone by; the moodles read off them |
| `HN_Health.lua`, `HN_Treat.lua` | Wounds over time, healing, going bad, dying; treating them |
| `HN_Ill.lua` | Poison and sickness; bad water and bad food; being seen to be ill |
| `HN_Goals.lua` | What to do now: scores, the search through houses, using a thing, lying down |
| `HN_Places.lua` | What they know: places, houses gone through, what is on a square |
| `HN_Carry.lua`, `HN_Pack.lua`, `HN_Bag.lua` | What they carry: read off real items and made into them again; food, tins, bottles; backpacks |
| `HN_Meal.lua` | Eating, drinking, filling and looting shown |
| `HN_Stock.lua` | Going out for what they are short of |
| `HN_Home.lua`, `HN_Larder.lua` | A home, shut up at night; food kept there |
| `HN_Paper.lua` | All of it for survivors with no body, once a game hour |
| `HN_Living.lua` | The self-test for the lot |

## 3. Rules that held up

- **Ask the rule, not the world.** The sums about a person (what to eat, what to take, how ill) know nothing of bodies or squares, so near and far use the same ones.
- **Work it out from the time gone by.** Nothing slow is counted up on a timer.
- **What is on their body is over when the body goes** (`Goals.leaveBody`). Their session state is not saved and must not outlive the body it was about.
- **A thing that can't be done must not win.** A need that has just been looked into with nothing found scores 0, and nothing else may treat it as pressing (`Goals.pressing`).
- **The best so far is kept in mind.** A chair when they want a bed, bad water when they want water: noted, and settled for at the end.
- **Look at what happens after PASS.** A test can pass and the game fall over a moment later.

## 4. Game facts that cost time

- `Bob_Asleep` lies at the height of a mattress; on the ground use the ground clips.
- The game's "bed" flag is on toilets, stools and tables too.
- Food rolled into a container that is in no world asks its fridge, every frame, whether it is plugged in. Take it out and off the process list at once, or the game drops to its menu.
- `OnFillContainer` is also fired for bodies ("Zombie", "Zombie Bag") and bags ("Container"), and can hand over a loot list instead of a container.
- `SetCurrentGameSpeed` alone puts the speed back to 1; the button sets the multiplier after it.
- `HN.now()` runs with play, not with the world's clock: with one-hour days a game minute is 2.5 seconds of it.
- An infected wound makes nobody ill in the game. Settled: nor here.
- Corpses get extra loot in their bags from the game.

## 5. Testing without Joe

`bash tools/autotest.sh "<steps>" [seconds]`, as in `session-notes/combat.md`. New since: `shot:<name>`, `clock`, `speed:<1-4>`, `hour:8.99` (a moment later the hour strikes, which far-away life runs on), `corpse`, `river`, `do:farReal` and `visit`, `do:illShow`. One run at a time: the script refuses a second until the first has put the "last save played" note back.

- The day: `do:removeAll wait:2 god:on invisible:on hour:8 wait:2 day quit` with 1200. About 6 minutes.
- Someone new for the tests that follow: `place:3`.

What four Day tests showed (12 people, 25 hours; the last in a fresh copy of the world, the others in one that many tests had emptied):

| | Before the review | Fixes in, first | second | Last |
| --- | --- | --- | --- | --- |
| Alive | 7 | 10 | 11 | 12 |
| With a home | 7 | 10 | 9 | 12 |
| Slept in it | 5 | 6 | 3 | 10 |
| Meals | 12 | 18 | 18 | 23 |
| Work, ms a second | 62 | 67 | 88 | 36 |

The place matters as much as the code: compare runs in the same world. For a fresh one, move `Saves/Sandbox/HN_AutoTest` away; the script makes a new copy. "is stuck" is written about 400 to 500 times in such a day (6 to 8 a played minute, as in the Stress test); what counts is that nobody is stuck in one spot for ever.

## 6. Open, for Joe

- Survivors on fast forward die to zombies more easily than at normal speed: they look and react by the frame. Not a fault of Living; worth knowing when he plays on fast forward.
- His to change, all numbers at the top of their files: how desperate before bad water (`Ill.LINE`), how much is worth carrying (`Pack`), how strong the pull of home is (`Home.PULL`).
- Not built: weather and colds, cooking, foraging, sharing a home, treating someone else, danger while far away. Most wait for Interaction and groups.
