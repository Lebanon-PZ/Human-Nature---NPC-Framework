# Living world plan: life away from you

Started 2026-12-25 (night job, branch `night/living-world`). Follows `living-plan.md` (L8, life far away) and `interaction-plan.md` (P12, far people meet each other).

## What exists already

- **On paper, once a game hour** (`HN_Paper`): a survivor with no body eats and drinks what they carry, goes to a real house when they run out, loots it with the game's own dice, picks a home, sleeps, treats wounds, lies down when ill.
- **Far people meet** (`HN_FarFolk`): two within 90 tiles may meet. It goes well, badly, or a nod. They may move in together or travel together.
- **What was missing**: nobody goes anywhere. A trip to a house is a jump there and a jump back. Nothing dangerous happens far away, nothing is left behind where something happened, and nobody learns what happened elsewhere.

## The rules for all of it

- Organic. Things happen because of how the world stands (a need, a danger, who is where), never from a list of random events. No kingdoms.
- People know only what they saw or were told (Joe, 2026-12-19).
- Vanilla first, then real-world logic (Joe, 2026-12-23): roads, towns and zombie numbers are read from the game's own map.
- Weigh, don't cap; grey, not black and white: reasons are weighed against each other, and each person's line sits in a slightly different place.
- Nothing runs every frame. Each stage states how often its code runs.
- Groups (how groups feel about each other, trade, war) belong to the Groups chat. Radio belongs to the Radio chat. This plan leaves hooks for both (see the end).

## Stages

| Stage | What | File | State |
| --- | --- | --- | --- |
| W1 | The map on paper: roads, towns, how thick the dead are | `HN_Roads.lua` | planned |
| W2 | Travel: a reason, a real route, real time, tired and hurt | `HN_Travel.lua` | planned |
| W3 | Things that happen: the dead, falls, deaths, a place overrun, moving on | `HN_Happen.lua` | planned |
| W4 | Traces: a body, a walker in their clothes, an empty camp, a note | `HN_Trace.lua` | planned |
| W5 | News: seen or told, passed on by talking, old and wrong | `HN_News.lua` | planned |
| W6 | On and off screen: paper and real match, nobody pops in | `HN_Travel.lua`, `HN_World.lua` | planned |
| W7 | Self-test, one-press tests, review | `HN_World.lua`, `HN_WorldTest.lua` | planned |

(The table is kept up to date; dated notes at the bottom say what each build did.)

### W1. The map on paper (`HN_Roads`)

The game knows every road of the map without loading it: its "Nav" zones (5,800 in the vanilla map, and map mods bring their own). Towns are "TownZone" zones. How thick the dead are is stored per map chunk.

- The map is cut into squares of 16 tiles. For each: is there road in it, is it town.
- Read one map cell (256 tiles) at a time, the first time somebody needs it, kept for the session.
- A route: the cheapest way over those squares, roads cheap, open country dearer. So people keep to roads but can cut across when the road goes the wrong way.
- Worked out a bit at a time, so a long route never lands in one frame.

Call rate: one map cell read once a session (one game call, then a pass over its zones). A route: once a trip, a few hundred steps a quarter second until done.

### W2. Travel (`HN_Travel`)

**Why somebody leaves** (weighed once a game day each, at an hour of their own):

| Reason | Comes from | Where to |
| --- | --- | --- |
| Food | houses round them are picked clean; trips came back empty | a place they know of or were told of; else down the road |
| Danger | the dead thick where they live; attacked at home; somebody they fear near by | away from it, along the road |
| Somebody | one they are close to is not here | where they last saw them, or were told they are |
| Restless | no home, a curious or ambitious nature | down a road they have not been along |
| Home | the reason is over and they have a home | back |

A cautious person needs more to leave; a loner leaves sooner; somebody hurt, ill or with a full larder stays.

**The trip**: a real route (W1). Each game hour awake they cover what a walk covers in that time, less when they limp, carry a lot, or are tired. They sleep on the way, drink and eat from their pockets, and stop at real houses near the road when they run out (the paper life as before). Each hour walked tires them a little more than staying in.

**At the end**: by the reason. Food: they loot there. Danger: they look for a house to live in. Somebody: they meet, or find nobody and ask round. Then home again, if they still have one.

Those who share a home or travel together decide together: whoever goes along is asked (`HN_Party`, `HN_House`), the rest stay.

Call rate: per survivor with no body, once a game hour: a few sums. The daily weighing: once a game day each.

### W3. Things that happen (`HN_Happen`)

Nothing is drawn from a deck. Each thing has a cause in the world:

- **The dead.** Risk each hour somebody is out of doors, from the game's own zombie numbers for that spot, the hour, how careful and quiet they are, how many they are, and what happened there lately. They slip away, fight, get hurt, or die of it. A wound is a real wound (`HN_Health`): a bite kills in the days after, as near you.
- **Noise brings more.** A fight with a gun, or a death, raises the heat of that place for some days. Heat adds to the risk there. This is how a place becomes overrun: because of what happened in it.
- **A fall.** Walking tired, in the dark, heavily loaded: a sprain or a cut now and then.
- **Moving on.** People whose place got too hot leave it (W2, "danger"), with whoever lives with them.
- **Finds.** A house with a lot in it, or one picked clean, is remembered and talked about (W5).
- **Meetings.** As before (`HN_FarFolk`), but now travellers pass people who live along the road.

Nobody is safe by rule, and nobody is doomed by rule. All numbers are Joe's to change, at the top of the file.

Call rate: per survivor with no body, once a game hour: a handful of sums, one game call for the zombie number (kept per spot for the session).

### W4. Traces (`HN_Trace`)

What happened leaves something where it happened, kept in the save until you get there:

| Trace | Left by | What you find |
| --- | --- | --- |
| Body | a death far away | their corpse, in their clothes, with what they carried |
| Walker | a death by a bite | a zombie in their clothes |
| Camp | a night in the open | a few things on the ground: empty tins, a bottle |
| Left home | a household moving on | a note saying who, when, why and which way |
| Looted shelves | a house gone through | four things in five gone (built in L8) |

A trace is made real only on loaded ground you cannot see at that moment, so nothing appears in front of you. Until then it is one line in the save.

Call rate: every 5 game seconds, one compare per waiting trace (at most 200). Making one real: once.

### W5. News (`HN_News`)

- **A piece of news** is small: what, where, when, about whom, how they know (saw it, or who told them), how many mouths it came through.
- **Seen**: a death beside them, the dead thick somewhere, a full or empty house, somebody met on the road, a household that left.
- **Told**: when two get on (a good meeting, an evening at home, travelling together), each passes on what matters most. Only that. Nobody knows what nobody told them.
- **Old**: every kind goes stale at its own pace (a sighting in days, a death never).
- **Wrong**: each telling can bend it: the place drifts, the number grows, "hurt" becomes "dead". A careless or dishonest teller bends it more.
- **Used**: reasons to travel read it (food there, danger there, somebody was seen there). News that turns out false costs the teller trust.

**For the Radio chat**: `News.of(rec)` gives what one person knows; `News.read(piece, x, y)` gives it in plain words with place, age and how sure; `News.hear(rec, piece, "radio")` lets a listener learn it.

Call rate: when something happens or two talk. Nothing by the clock.

### W6. On and off screen

- A traveller's place is worked out from the time, not jumped once an hour, whenever their way comes near you. So they walk in from the edge of the loaded ground, along the road, and get a body there (the existing rule: 14 tiles inside the edge, out of sight).
- With a body they keep walking the same route, and lose the body again at the far edge. The trip goes on, on paper.
- A trip to a house (L8) that you walk in on: on the way there they are on the way, not in the house.
- Nobody is put on, or taken off, ground you have loaded by a jump.

Call rate: once a game second, one compare per traveller (a handful).

### W7. Tests

- Desk checks: `tests/test_livingworld.lua` (its own file; uses the same fake game as the main test).
- In game: World self-test (asks the game for every new call), Journey test, Month test. Listed in `MORNING-living-world.md`. This branch did not start the game: the Merge and Test chat runs them.

## Hooks for the other chats

- **Groups**: `Travel.reasonHook(rec, add)` adds a reason to leave (a war, a trade run). `Happen.riskHook(rec, x, y, risk)` changes the danger for somebody (a guarded camp). `News.kinds` takes new kinds of news (a raid, a deal). Expected from Groups: who counts as one group (`HN.Group.of(rec)` or similar) so that a group travels and hears as one.
- **Radio**: the three News calls above.
- **Spawning** (not built, Joe's call): `Travel.arrive(rec, x, y)` puts a newcomer on the road at the map edge, walking in.

## Dated notes

- 2026-12-25: plan written. Picks made while Joe slept are listed in `MORNING-living-world.md`.
