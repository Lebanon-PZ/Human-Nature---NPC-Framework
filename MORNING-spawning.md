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

- "How far to the nearest one" depends on the real map and where you start. In the one game run so far (40 people, the test world's town) the nearest was 275 tiles away and 11 people were within 900.
- Near you means 150 to 900 tiles from where you start: about 6 to 10 people in a lived-in world, before anybody else's house happens to be there too.
- Newcomers: "rarely" is 0.4 of the column, "often" 2.4 times it.

## How a player notices each thing

Three ways count: people say it, the world shows it, the screen shows it.

| Thing | People say it | The world shows it | The screen shows it |
| --- | --- | --- | --- |
| People living in houses at the start | They tell where they are from, when they open up to you (a Knox town) | You walk into a town and somebody lives there: a person at home, shut doors at night, their food in one cupboard and the rest of the house four fifths empty | Nothing. Only a console line says the world was filled |
| People who are together | Ask "Who are they to you?": "My sister Anna and my cousin Tom. Family. We were at a family cookout when it started." Then where they were, and whom they lost | Two to four people in one house, one surname in a family, who stick up for each other | The talk window |
| Newcomers | They say the town they come from, outside Knox County | Somebody walking the road inward, alone or two together, with a pack | Nothing |
| Travel | **Nothing yet** from the travellers themselves | People on the road; an empty house where somebody lived; a note on the floor saying who left, why and which way | The note is a sheet of paper you can read |
| The dead far away, deaths | **Nothing yet** in talk | A corpse in their clothes with their things; a walker in the clothes of somebody you knew; a camp of empty tins | Nothing |
| News | Survivors pass it to each other over the radio (the Radio chat's part uses it). Whether you hear that in the radio window I have not checked. Face to face: **nothing yet** | See above | Perhaps the radio window: not checked |
| A fuller or emptier world (presets) | | How many people you meet | The sandbox page, with an explanation for each choice |

**The gaps, plainly:** nobody tells you their news face to face, and a traveller cannot tell you where they are going or why. (Who the people they live with are to them: built since, see below.) The words exist (`News.lines`, `rec.kin`, `rec.tv.why`); the talk does not use them yet. That is the talk's side (UI and Interaction), and I did not build screens of my own.

## Together for a reason (built 2026-12-25, night)

Joe: "Groups should have a backstory, and a reason why they are together at spawn. Like family, coworkers, friends, whatever. They can talk about it."

- **At the start:** of 100 households about 52 are one person, 32 two, 11 three and 5 four. Whoever lives together is family (4 in 10), friends, people from one workplace, or neighbors. No factions, nothing bigger than four.
- **One story between them:** where they were when it started, the town they share, whom they lost. Each tells it in their own voice.
- **It counts:** family and partners trust each other most, then friends, neighbors, people from work. Sharing food, coming along, moving out after a quarrel all go by trust, so a family holds where workmates part.
- **Later groups** tell what happened: when they met and what the other did for them.
- **Not run in the game yet.** At the desk: 28 checks, 13 deliberate breaks all caught, and the talk tool says all 473 threads are sound.

Sample lines (names filled in):

| Who | Voice | Line |
| --- | --- | --- |
| Family | rough | My sister Anna and my cousin Tom. Family. We were at a family cookout when it started. |
| Family | sweet | My sister Anna and my cousin Tom. Family. I don't know what I'd do alone. |
| Friends | rough | My friend Dale. Friends since before. We were at a ball game when it hit. |
| From work | rough | Carla and Pete. From work. I never liked them much. Still here, though. |
| From work | sweet | Carla and Pete. We only knew each other from work. Funny, isn't it? |
| Neighbors | sweet | My neighbor Earl. We lived side by side. Now we're all we have. |
| Where | plain | We were at the diner. We heard it on the radio first. |
| Lost | sweet | We lost our mother, Ruth. I still set a place sometimes. |
| Met later | rough | Dale killed one that had me. I owe them. We met 5 days ago. |
| Met later | sweet | I was hurt. Carla sat up with me all night. We met yesterday. |
| Met later | rough | Anna. We met today. It works. So far. |
| The last one left | sweet | They're all gone. I still talk to them. |

**Where this touches other branches:** `tools/talk.lua` (my file added to two lists), one line in `HN_Runtime.lua`, and the two built talk files, which must be rebuilt after joining (`lua5.1 tools/talk.lua`). Groups (recruiting, merging) and Radio (missing people) add their own writing files, so the words do not collide; they could read `rec.kin` and the shared story to know who belongs to whom. I did not look further into their branches than which files they change.

**Built on the other chat's word:** "family stays through hunger, coworkers may split" and "later groups tell what really happened" came to me as part of an offer Joe answered with "Yes, build all four". I could not see the offer itself. If that is not what he meant, both are small to take out.

## What a big world costs (desk, plain Lua: only the columns against each other mean anything)

`lua5.1 tests/test_scale.lua <people> 24`: every part of the mod switched on, a day of far-away life.

| People | Filled in (game seconds: made, then through their houses) | Work a game hour | Per person | The mod's memory | Save |
| --- | --- | --- | --- | --- | --- |
| 100 | 1 + 4 | 33 ms | 0.33 ms | 0.9 MB | 0.2 MB |
| 300 | 3 + 13 | 103 ms | 0.34 ms | 3 MB | 0.6 MB |
| 700 | 8 + 32 | 290 ms | 0.41 ms | 7 MB | 1.3 MB |
| 1,500 | 18 + 69 | 455 ms | 0.30 ms | 14 MB | 2.5 MB |

Before the fixes 1,500 people cost 1,750 ms a game hour (1.17 ms a person, and rising with the number).

- The fill times are the best case: on the desk a slice always makes its 6 households. In the game a household takes about 4 ms, so a slice makes one: 300 people took 23 seconds.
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

## Game tests (run by itself, 2026-12-25, in the night's own game folder: no errors from the mod)

| Test | Result | What the game said |
| --- | --- | --- |
| World self-test | PASS | Every call answered. The built map is 15,700 by 15,400 tiles with 9,976 buildings; 125 of 300 picked at random are homes (so about 4,000 homes). The game's own bounds are cells -250 to 250, as the reader said |
| Spawn test (40 people) | PASS | 27 households, 13 of them pairs, 11 people in your part of the map, the nearest 275 tiles from you. About 4 ms a household, the slowest 8 ms |
| Journey test | PASS | Got a body 62 tiles from the player after 57 seconds on paper, then walked 21 tiles along the route on their own legs with the goal "travel" |
| Month test | PASS | 13 people at the start and 119 newcomers into an empty world leaning toward 200: 127 alive after 30 days, 39 with a home, 490 journeys, 198 traces, 247 pieces of news. 31 seconds for the month |
| World of 300 | PASS | All 300 made in 23 game seconds, through their houses after 107. The longest slice 25 ms, once |

**What the game showed that the desk could not:**

- **Only one spot in twelve on the map's edge has a road within 1,500 tiles straight inward.** One look would have had nearly everybody arrive across the fields. Fixed after this run: eight spots are looked at for each arrival and the one nearest a road is taken (twelve looks cost 4 ms). Not yet run in the game.
- **The outermost building stands 42 tiles from the map's corner**, so the edge came out 22 tiles off the map. Fixed after this run: never past the corner.
- **A household takes about 4 ms to make in the game**, twice the 2 ms a slice may take, so a slice makes one. 300 people take 23 seconds, 1,500 should take about two minutes. One slice took 25 ms: a single long frame, once.
- **Far-away life costs about 0.6 ms a person a game hour in the game** (the month: 31 seconds for about 70 people over 720 hours, loot rolled in one go). That is twice the desk. 200 people: about a tenth of a second of work per game hour, done 2 ms a frame. 1,500: under a second.
- **Newcomers were slow to settle:** 26 of 119 had a home at the end of the month. Most had come in far from any road and spent their first days walking in. The gate fix should help; the next run will say.
- **The dead were not met once** in that month: the test world has almost no zombies (the map's number where the player stood was 0). So danger far away is still proven only on the desk.

Still to run: the same order again with the gate fix, and `world1500` for the real time to fill a world of 1,500.

`HN_SRC=/c/Users/josep/Zomboid/hn-night/spawning bash /c/Users/josep/Zomboid/hn-night/run-game.sh "do:removeAll wait:2 god:on invisible:on hour:10 wait:3 worldSelf month spawnStart do:removeAll wait:2 journey do:removeAll wait:2 world1500 quit" 2400`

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

## START HERE (written 2026-12-25, evening, for a fresh chat)

**Where it stands:** natural spawning is built and passes in the game: people at the start, newcomers from the map's edge, presets, group stories. All on `night/spawning`, local commits only, nothing pushed, version number not bumped. Joe has not played it yet.

**The 16:17 run that failed was not a code fault.** Two chats started a test game in the same seconds. Each copies its own branch into the one shared game folder first (`run-game.sh`, a mirror copy), so the game loaded a mix: another branch's core (it said v0.3.40) with this branch's spawning file and no story file. Hence `require("HumanNature/HN_Band") failed`. How to tell next time: the line `[HumanNature] loaded v...` in the game log must say this branch's number (0.3.30).

**Taking a turn in the game (the coordinator's rule, plus Joe's):**

1. `mkdir /c/Users/josep/Zomboid/hn-night/GAME-LOCK`. If it fails, somebody has the turn: wait.
2. Write your chat's name and the time in a file inside.
3. Holding it, close every open Zomboid (Joe, 2026-12-25: "Close all open zomboid instances before opening a test one"). Without it, close nothing.
4. Run: `HN_SRC=/c/Users/josep/Zomboid/hn-night/spawning bash /c/Users/josep/Zomboid/hn-night/run-game.sh "<steps>" <seconds>`
5. Close your window, remove the folder.

The saved game log (`hn-night/console-<run>.txt`) is cut off at the front on a long run. The whole log of a run is in `game-home/Logs/logs_<date>_<time>/..._DebugLog.txt` once the next game has started.

## Game run of 2026-12-25, 18:31 (run 1798252262): all four passed, no errors naming the mod

Steps: `do:removeAll wait:2 god:on invisible:on hour:10 wait:3 worldSelf month spawnStart do:removeAll wait:2 world300 quit`

| Test | Result | What the game said |
| --- | --- | --- |
| World self-test | PASS | 12 things asked of the game, all answered |
| Month test | PASS | 133 people, 121 of them newcomers; after 30 days 125 alive, **86 with a home** (26 of 119 before the road fix); 592 journeys, 133 back home; 198 traces; 501 pieces of news; 58 seconds, the slowest hour 341 ms |
| Spawn test (40 people) | PASS | 25 households, 25 people living with somebody they know, 7 people in your part of the map, the nearest 286 tiles away; slowest household 10 ms. **10 groups with a story: 5 family, 2 friends, 2 neighbors, 1 work.** One said: "My friend Laquita. We go back years. We just never split up." |
| World of 300 | PASS | 300 made in 19 game seconds (184 slices, the longest 17 ms), through their houses after 106 |

**Now proven in the game:** the road fix for newcomers (three times as many found a home), the map's edge, group stories made at the start and said in words, a natural start of 300.

**One fault the Month test showed, fixed the same evening:** some rooms on the map name a loot list the game does not have. When somebody far away went through such a house, the game logged an error (four in that month; nothing broke, the cupboard just came up empty). Such lists are never picked now. Proven in the game at 18:57 (run 1798253864): the Month test again, PASS with `errors +0`, 129 people, 89 of 120 with a home. The Month test did not count these as a failure because the game swallows the error: read the step's `errors +N` in the run's report, not only PASS.

**Still not proven in the game:**

- The talk itself: nobody has opened the talk window on a survivor and asked "Who are they to you?". The Spawn test proves the line can be said, not how it reads in a conversation. Needs Joe's eyes.
- Danger far away: the test world has no zombies, so the dead were met 0 times again.
- The presets as a sandbox choice (the tests ask for a number directly), and a world of 1,500 (for the Merge and Test chat, after the merge).
- Hungry coworkers splitting, family staying: desk only.

