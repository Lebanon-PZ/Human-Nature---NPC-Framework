# Morning report: Living World

Branch `night/living-world`, worktree `C:\Users\josep\Zomboid\hn-night\living-world`. Nothing pushed. The game was never started. The night stopped early: the usage limit was reached part way through the last stage.

## Done

| Stage | File | State |
| --- | --- | --- |
| Plan | `living-world-plan.md` | written, committed |
| W1 roads, towns, zombie numbers from the game's map | `HN_Roads.lua` | built, desk-checked, committed |
| W5 news: seen, told, old, wrong; the Radio's way in | `HN_News.lua` | built, desk-checked, committed |
| W3 the dead, heat, falls far away | `HN_Happen.lua` | built, desk-checked |
| W2 travel for a reason, real route, real time | `HN_Travel.lua` | built, desk-checked |
| W4 traces: body, walker, camp, note | `HN_Trace.lua` | built, 1 check failing |
| W6 walking on and off your screen | `HN_Travel.lua`, `HN_World.lua` | built, desk-checked |
| Joined to the mod | `HN_World.lua`, small edits to `HN_Paper.lua`, `HN_Folk.lua` | built, 1 check failing |

Desk checks: `lua5.1 tests/test_livingworld.lua` gives 233 passed, 2 failed. The main test file: 6789 passed, 1 failed (the upper-body reload clips, which are git-ignored and not in a fresh worktree: not this branch's).

## Not done

- **Two failing desk checks, not looked into** (ran out of allowance):
  - "a kind that cannot be made is said once and waits; the others are made" (section 5, traces).
  - "switched off: everybody who knew them knows at once, as before, and no trace" (section 6).
  They may be faults in the checks or in the code. Whoever picks this up: run the file and start there.
- No mutation checks yet for Happen, Travel, Trace, World (Roads and News have them).
- No in-game test buttons (World self-test, Journey test, Month test were planned in `HN_WorldTest.lua`).
- No fresh-eyes review.
- Lessons: only W1 is written (`LESSONS-living-world.md`, its own file to avoid six chats editing the end of `LESSONS.md`).
- The plan's stage table still says "planned" for W2 to W7.

## A 30-day desk run (12 people, one town, two roads)

9 alive, 7 with a home. 50 journeys begun, 46 ended, 13 back home, 1 household moved on for good, 4 walked by the player. The dead met 81 times: 41 slipped away, 29 ran, 5 caught, 11 stood (8 won, 3 hurt), 0 dragged down. 1 fall. Nobody was ever jumped onto loaded ground.

**For Joe to judge:** 50 journeys a month for 12 people looks like too many, and 3 deaths in a month with no spawning yet may be too many too. The numbers are at the top of `HN_Travel.lua` (`Travel.LINE`, `Travel.PUSH`, `Travel.HOLD`) and `HN_Happen.lua` (`Happen.RISK`).

## Picks made while Joe slept (his to change)

- Deaths from zombies far away are on. Before, nobody met a zombie on paper.
- People know of a death only if they were within 40 tiles, or when somebody tells them. Before, everyone who knew the dead knew at once.
- People who follow somebody, or live with the player, never go off on their own.
- A household flees together: whoever would come along comes, the rest stay. A note is left.
- A far death by a bite leaves a walker in their clothes; any other leaves a corpse with their things.
- Places are told by direction and walking time ("half a day's walk north of here"), not by town name: map mods have no town list.
- News lines are plain English in `HN_News.lua`, not in the talk files (those are another chat's).

## Game tests wanted (Merge and Test)

1. Load a world: no errors from `roads.read`, `roads.dead`, `roads.inMap` in console.txt (these ask the game for zones, zombie numbers and map size on unloaded ground).
2. A far survivor sets out: console shows "sets out for food", later "gets where they were going".
3. Stand on a road a traveller uses: do they walk in from the edge with a body, keep to the road, and leave at the far edge? (The goal "travel" is new and unproven on real legs.)
4. A far death: go there. Is the corpse there, dressed as them, with their things? A bitten one: a walker in their clothes that the sweep leaves alone?
5. A household that fled: is the note on the floor, readable?
6. A camp: empty tins on the ground where somebody slept in the open.

## Needs human eyes

- Travellers walking the road past you: does it look like somebody going somewhere?
- The walker left by a bitten survivor is silent (its voice stays muted). Right or wrong?
- The note's wording, and the news lines.

## Hooks left for the other chats

- Radio: `News.of(rec)`, `News.read(piece, x, y)`, `News.hear(rec, piece, "radio")`, `News.top(rec, n)`.
- Groups: `Travel.reasonHook`, `Travel.holdHook`, `Happen.riskHook`, `Happen.heatHook`, `News.kinds`. Expected from Groups: who counts as one group.
- Spawning: `Travel.arrive(rec, x, y)`.
