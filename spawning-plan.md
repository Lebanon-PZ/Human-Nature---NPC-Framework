# Spawning plan: who is in the world, and who comes later

Started 2026-12-25 on the branch `night/spawning`, cut from `night/all` (v0.3.30). Joe's word that day: "Start spawning".

## Why

Until now survivors only came from the test menu. A player who installed the mod met nobody.

## What Joe has decided

- Everything organic. Nothing spawns big. No ready-made group bigger than a pair. No kingdoms.
- Some people start as pairs.
- People who come later are from outside Knox County, so it feels like people drifting in.
- Nobody ever appears on loaded ground or in sight.

## Stages

| Stage | What | State |
| --- | --- | --- |
| S1 | The start: loners and pairs already living in real houses | built |
| S2 | Newcomers walking in from the edge of the map along roads | built |
| S3 | Balance, and two sandbox options | built |
| S4 | In-game tests: World self-test, Spawn test, Journey test, Month test | built |
| S5 | Presets, a number of your own, and a world of 1,500 that costs no more per person | built |
| S6 | Together for a reason: groups of up to four with one story, and they can tell it | built |

All in `HN_Spawn.lua` (rules), `HN_SpawnTest.lua` (tests).

### S1. The start

- **Where:** the game keeps a list of every building of the whole map (and of map mods) from the moment a world starts. A house is picked from it by dice. So no list of towns is needed, and a town with many houses gets more people, as in life.
- **Which house:** one the game calls a home, with a bedroom, that nobody lives in, that you have not been in, and that is not loaded. Not within 150 tiles of where you start. Where the dead are thick, less often: fewer people lasted there.
- **Near you:** a few households are put in your own part of the map (150 to 900 tiles from where you start), so that you meet somebody in the first week: 4 in a desolate world, 7 in a lived-in one, 14 at most. They are made first. The rest are anywhere on the map. (His to change: `Spawn.NEAR_HOUSES`.)
- **Who:** made as every survivor is: the game's own professions, traits and skills, a name, a nature, a past from a Knox town.
- **Together for a reason** (S6; Joe, 2026-12-25: "Groups should have a backstory, and a reason why they are together at spawn. Like family, coworkers, friends, whatever. They can talk about it"): about half the households are one person, a third are two, and a few are three or four. Whoever lives together is family, friends, people from one workplace, or neighbors. Never more than four, and no factions.
- **Supplies:** they go through their own house first, by the game's own loot dice, exactly as a far survivor goes through any house. So what they have is what such a house holds. What they can spare goes in their larder.
- **Not all at once:** in slices of 2 thousandths of a second, ten times a second, after your spawn has settled (Spawn Selector). 200 people are there within seconds, 1,500 within a few minutes; there is no freeze at the start.
- **Once:** how many were made is in the save. Loading the world again makes nobody twice.

### S2. Newcomers

- They come in at the edge of the built map (the box round every building: the game's own bounds take in 64,000 tiles of made-up wilderness each way), never within 300 tiles of you. From there they make for the first road that lies inward: in the game's own map almost no road runs all the way out.
- Alone, or as a pair who travel together.
- They carry a traveller's kit: a little food, water, perhaps a weapon and a bandage.
- Their past is from outside Knox County (`Past.townHook`).
- A pair who came together live together once the one who leads has found a home.
- They walk inward along the road with the travel code (`Travel.arrive`): real time, tired, hungry, in danger like anybody. They settle when they find a house good enough, as far survivors already do.

### S3. Balance

- The world leans toward a number: the one chosen for the start.
- Once a game day: the fewer people there are compared with that number, the likelier somebody arrives. Full: nobody comes. Half empty: about half the chosen rate.
- So a death is not replaced at once. The world thins, and fills slowly.
- **Sandbox options**, with plain explanations (Joe, 2026-12-25: "25 is low. Probably gonna want to have presets for the players"):
  - How full the world is: nobody, desolate (40), sparse (100), lived in (200, the default), busy (300), crowded (450), or a number of your own up to 450. (450 is the most there can be since 2026-12-25, Joe's call for the release; it was 400, 800 and 1,500.)
  - Newcomers: off, rarely, now and then, often. A share of the number above each day, times how empty the world is.

### S5. A big world

Joe wants a stress test with 1,500 people. Three things grew faster than the number of people and are fixed:

- far-away people looking for somebody to meet looked at everybody (`HN_FarFolk`): now only at those in the squares round them;
- once a game minute the game was asked about every home (`HN_Needs`): now only about homes within 110 tiles of a player;
- that once-a-minute pass was one piece of work: past 300 people it is done 300 at a time.

`tests/test_scale.lua [people] [hours]` measures it at the desk. In the game: the buttons "World of 300" and "World of 1500" on the World page.

### S4. Tests

- Desk: `tests/test_spawn.lua`.
- In game, one press each: World self-test (asks the game for every call the living world and spawning make), Spawn test, Journey test, Month test.

## Call rates

- `spawn.start`: ten times a game second until the start people are made and have been through their houses, then one compare. A slice of 2 ms: households (each up to 8 picks from the building list, a few game calls each, and one or two people made), then cupboards.
- `needs.rest`: four times a game second: one compare, unless there are over 300 people (then 300 of them a pass).
- `spawn.hour`: once a game hour: two compares; once a game day a dice roll; an arrival (rare): up to 8 looks at the map's edge and one or two people made.
- Everybody made here is a record on paper. Bodies are built only near you, as before.

## Dated notes

- 2026-12-25: plan written; checked first that nothing spawned naturally on `night/all` or `main` (only the test menu made people: `RT.newPerson`).
- 2026-12-25: two readers who had not written it went through the code. Fixed from what they proved: the edge of the map (the game's bounds are -250 to 250 cells whatever the map; newcomers would have been made 64,000 tiles out, where nobody could ever meet them); "your part of the map" (the game's building lookup reads the whole map's size where it should read the box's, so a wide box came back with only its north-west corner); newcomers due at the wrong hour (the world's age counts from seven in the morning); the second of a pair without the home's tap; one failure ending the start for good; the Month test leaving things in the save.
- 2026-12-25, later: presets and a number of your own; the start in slices; the three things that grew faster than the people; `tests/test_scale.lua`; the World of N buttons.
- 2026-12-25, evening: first run in the game, by itself: World self-test, Spawn test, Journey test, Month test and World of 300 all PASS, no errors. What it showed is in `MORNING-spawning.md`. Fixed from it: the way in is the best of eight spots on the edge (only one in twelve has a road inward), the edge never lies off the map, and two names that were set before they were declared (the map's size was never forgotten between worlds).

### S6. Together for a reason (`HN_Band.lua`, `writing/kin.txt`)

- **One story each group:** why they are together, where they were when it started, the town they share (family and neighbors), and whom they lost together. Kept once in the save; each member tells it in their own voice, always the same way.
- **What each is to each:** sister, brother, cousin, wife, husband, friend, neighbor, or just somebody from work. A family has one surname.
- **It matters:** they trust each other for good, by how near they are: partners and family most, then friends, then neighbors, then people from work. Everything that reads trust follows by itself: who shares food, who comes along when a household flees, who moves out after a quarrel. So a family holds through a week that parts people who only worked together.
- **Later groups** get no written story. Theirs is what happened: when they met, and what the other did that counts most (killed one of the dead that had them, treated them, fed them, fought beside them).
- **In talk:** "Who are they to you?", then "Where were you when it started?" and "Did you lose anybody?". 72 lines in three voices.

- 2026-12-25, night: S6 built on Joe's word. Where it touches other branches: `tools/talk.lua` (one more file in two lists), `HN_Runtime.lua` (one line that loads `HN_Band`), the two built talk files (run `lua5.1 tools/talk.lua` after joining), and `rec.kin`, which Groups (recruiting, merging) and Radio (missing people) could read to know who belongs to whom.
