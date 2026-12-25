# Spawning: where it stands

Branch `night/spawning`, worktree `C:\Users\josep\Zomboid\hn-night\spawning`, cut from `night/all` (v0.3.30). Nothing pushed. The version number is not bumped.

## Checked first

Nothing put survivors in the world without the test menu, on `night/all` or on `main`. `RT.newPerson` (the spawn button and tests) was the only maker.

## Built

| What | Where |
| --- | --- |
| People at the start: loners and pairs in real houses, a quarter within 900 tiles of you, nobody within 150 | `HN_Spawn.lua` |
| Newcomers from the edge of the built map, to the first road inward, from outside Knox County | `HN_Spawn.lua` |
| Balance: the emptier the world, the likelier an arrival; none when full | `HN_Spawn.lua` |
| Two sandbox options with explanations | `sandbox-options.txt`, `Sandbox.json` |
| The real size of the map (the box round its buildings) | `HN_Roads.lua` |
| Four test buttons on a new World page | `HN_SpawnTest.lua` |
| Plan, two lessons (286, 287) | `spawning-plan.md`, `LESSONS.md` |

## Desk checks

- `tests/test_spawn.lua`: 104 pass. Every deliberate break (37 of them) was caught, bar one that a second check covers anyway.
- All other test files green. The one failure in the main file is the reload clips, which are git-ignored and not in a fresh worktree.
- Two readers who had not written it found six real faults. All fixed, each with a check that fails without the fix. They are listed in `spawning-plan.md`.

## Game tests

See the dated note at the end of this file.

## For whoever joins this

- **Self-runs:** the natural start does not run while a self-running test is in progress (`HN.Auto.run`), so other tests keep the world to themselves. Afterwards it does: a test save gets 25 people. `do:removeAll` takes them away.
- **The Month test** refuses to run unless the world has no survivors.
- `tests/all_body.lua` got a building list and real dice for the start. In that tiny map (40 houses, hours three seconds long) the start ends at 18 of 25: the others loot every house first. That is the map, not a fault.
- Not done: a pair on paper forget each other's faces after 210 days without a real meeting (their trust stays). Rare; left.

## Joe's calls

1. **How many is "some"?** 25 by default on a map with tens of thousands of houses. One household in four is put within 900 tiles of where you start, so about 6 people are in your town. Is that the right feel for day 1?
2. **The near share** (a quarter near you) is a gameplay choice, not a real-world one.
3. **Newcomers** at "now and then": about one arrival every two days into an empty world, fewer as it fills. With "none" at the start the world still fills to 12 unless newcomers are off.
4. **Trips and far-away deaths** are untouched, as asked.
