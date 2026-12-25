# Spawning: where it stands

Branch `night/spawning`, worktree `C:\Users\josep\Zomboid\hn-night\spawning`, cut from `night/all` (v0.3.30). Nothing pushed. The version number is not bumped.

## Checked first

Nothing put survivors in the world without the test menu, on `night/all` or on `main`. `RT.newPerson` (the spawn button and tests) was the only maker.

## Built

| What | Where |
| --- | --- |
| People at the start: loners and pairs in real houses, a few households within 900 tiles of you, nobody within 150 | `HN_Spawn.lua` |
| Newcomers from the edge of the built map, to the first road inward, from outside Knox County | `HN_Spawn.lua` |
| Balance: the emptier the world, the more arrive; none when full | `HN_Spawn.lua` |
| Presets, a number of your own (up to 1,500), and how often newcomers come | `sandbox-options.txt`, `Sandbox.json` |
| The real size of the map (the box round its buildings) | `HN_Roads.lua` |
| A big world costs the same per person as a small one | `HN_FarFolk.lua`, `HN_Needs.lua` |
| Six test buttons on a new World page | `HN_SpawnTest.lua` |
| Plan, three lessons (286 to 288) | `spawning-plan.md`, `LESSONS.md` |

## The presets (Joe picks the numbers and the default)

| Preset | People at the start | Households sure to be within 900 tiles of you | Newcomers a game month, once a tenth have died ("now and then") | Work, against "lived in" |
| --- | --- | --- | --- | --- |
| Nobody | 0 | 0 | the world fills toward 12 | none |
| Desolate | 40 | 4 | 3 households | a fifth |
| Sparse | 100 | 6 | 7 | half |
| Lived in (default) | 200 | 7 | 15 | 1 |
| Busy | 400 | 10 | 30 | 2 |
| Crowded | 800 | 13 | 60 | 4 |
| My own number | 0 to 1,500 | up to 14 | by the same rule | by the number |

- "How far to the nearest one" depends on the real map and where you start. The desk has no real map. The Spawn test and the World of N buttons print it in the game.
- Near you means 150 to 900 tiles from where you start: about 6 to 10 people in a lived-in world, before anybody else's house happens to be there too.
- Newcomers: "rarely" is 0.4 of the column, "often" 2.4 times it.

## How a player notices each thing

Three ways count: people say it, the world shows it, the screen shows it.

| Thing | People say it | The world shows it | The screen shows it |
| --- | --- | --- | --- |
| People living in houses at the start | They tell where they are from, when they open up to you (a Knox town) | You walk into a town and somebody lives there: a person at home, shut doors at night, their food in one cupboard and the rest of the house four fifths empty | Nothing. Only a console line says the world was filled |
| Pairs | **Nothing yet.** No line says "my sister" or "my wife" | Two people in one house, same surname for a brother and sister, who stick up for each other | Their names over their heads, if you know them |
| Newcomers | They say the town they come from, outside Knox County | Somebody walking the road inward, alone or two together, with a pack | Nothing |
| Travel | **Nothing yet** from the travellers themselves | People on the road; an empty house where somebody lived; a note on the floor saying who left, why and which way | The note is a sheet of paper you can read |
| The dead far away, deaths | **Nothing yet** in talk | A corpse in their clothes with their things; a walker in the clothes of somebody you knew; a camp of empty tins | Nothing |
| News | Survivors pass it to each other over the radio (the Radio chat's part uses it). Whether you hear that in the radio window I have not checked. Face to face: **nothing yet** | See above | Perhaps the radio window: not checked |
| A fuller or emptier world (presets) | | How many people you meet | The sandbox page, with an explanation for each choice |

**The gaps, plainly:** nobody tells you their news face to face, nobody says what the person they live with is to them, and a traveller cannot tell you where they are going or why. The words exist (`News.lines`, `rec.kin`, `rec.tv.why`); the talk does not use them yet. That is the talk's side (UI and Interaction), and I did not build screens of my own.

## What a big world costs (desk, plain Lua: only the columns against each other mean anything)

`lua5.1 tests/test_scale.lua <people> 24`: every part of the mod switched on, a day of far-away life.

| People | Filled in (game seconds: made, then through their houses) | Work a game hour | Per person | The mod's memory | Save |
| --- | --- | --- | --- | --- | --- |
| 100 | 1 + 4 | 33 ms | 0.33 ms | 0.9 MB | 0.2 MB |
| 300 | 3 + 13 | 103 ms | 0.34 ms | 3 MB | 0.6 MB |
| 700 | 8 + 32 | 290 ms | 0.41 ms | 7 MB | 1.3 MB |
| 1,500 | 18 + 69 | 455 ms | 0.30 ms | 14 MB | 2.5 MB |

Before the fixes 1,500 people cost 1,750 ms a game hour (1.17 ms a person, and rising with the number).

- The fill times are the best case: on the desk a slice always makes its 6 households. In the game a slice stops after 2 ms, so expect a few times longer. Still no freeze.
- Console lines: about 800 a game hour at 1,500 people.

## What would give first, and at what number

Nothing broke at 1,500 on the desk. In this order I would expect trouble in the game:

1. **The groups' hourly pass** (`Group.hour`) is one piece of work that cannot be spread: 3 ms at 100 people, 21 ms at 1,500 on the desk. In the game that could be a short hitch once a game hour in a crowded world. It is the Groups chat's code; I left it alone.
2. **The hour's work has to fit in the hour.** It is done 2 ms a frame. With one-hour days a game hour is 150 seconds, which leaves room for several thousand people. With very short days (15 minutes) a game hour is 37 seconds, and somewhere over a thousand people the hours could start to queue. Only the game can say where.
3. **The weather's hourly job** stops at 1,000 people an hour (seen in the numbers: 1,001 calls with 1,500 people). The Weather chat's code; whether that is on purpose I do not know.

## Desk checks

- `tests/test_spawn.lua`: 129 pass. `tests/test_scale.lua`: passes at 100, 300, 700 and 1,500.
- Deliberate breaks: 64 in all. Three slipped through, and each of those is covered by a second guard (a house is refused both as lived in and as gone through).
- All other test files green. The one failure in the main file is the reload clips, which are git-ignored and not in a fresh worktree.
- Two readers who had not written it found six real faults. All fixed. They are listed in `spawning-plan.md`.

## Game tests

Not run: the game was in use the whole time. The order, for whoever has the game free:

`HN_SRC=/c/Users/josep/Zomboid/hn-night/spawning bash /c/Users/josep/Zomboid/hn-night/run-game.sh "do:removeAll wait:2 god:on invisible:on hour:10 wait:3 worldSelf spawnStart month do:removeAll wait:2 journey do:removeAll wait:2 world300 quit" 1500`

- **World self-test** matters most: it asks the game for every call made on ground that is not loaded, and prints the real size of the map, how many buildings are homes, and whether a way in is found at the edge.
- **World of 1500** is the way to the stress test's world: `do:removeAll wait:2 world1500`, then leave it running.

## For whoever joins this

- **Self-runs:** the natural start does not run while a self-running test is in progress, so other tests keep the world to themselves. Afterwards it does: a test save gets 200 people. `do:removeAll` takes them away.
- **The Month test** refuses to run unless the world has no survivors.
- `tests/all_body.lua` now makes its houses in towns of 40 when asked for more (`ALL_HOUSES`), has a building list, and real dice for the start.
- Changed outside my own files, each a small change with a desk check: `HN_FarFolk.lua` (who is looked at), `HN_Needs.lua` (the once-a-minute pass), `HN_World.lua` (two jobs).
- Not done: a pair on paper forget each other's faces after 210 days without a real meeting (their trust stays).

## Joe's calls

1. **The presets:** the six numbers, their names, and the default (lived in, 200).
2. **How many near you** at the start (4 to 14 households by the size of the world).
3. **Newcomers:** how fast "now and then" is.
4. **Trips and far-away deaths** are untouched, as asked.
