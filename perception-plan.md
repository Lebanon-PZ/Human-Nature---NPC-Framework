# Perception plan: what a survivor sees and hears

Written 2026-12-17 for Human Nature v0.1.15. Pathfinding is in (v0.1.14). This is the next system: survivors notice the player, zombies and noise, and react.

## In very simple words

- A survivor has eyes on the front of their head. They see what is in front of them, not behind.
- Walls block eyes. No seeing through walls.
- Far things are not seen. Close things are felt even from behind (footsteps).
- They look about once a second, not all the time. If nobody is near, they hardly look at all.
- They only *think* when something changes: "I see you now" or "I lost you". In between, nothing runs.
- Ears come later: a loud noise tells them where to look.

## What we learned first (read only, nothing copied)

- Superb Survivors gives every survivor a full look-around over all nearby characters on its own timer. It is the known slow part of that mod. Lesson: never scan the world per survivor.
- ProjectSurvivors and Bandits Week One ask the game one question per pair, "is the line between these two blocked?", and only after a cheap distance check. Lesson: distance first, the line check last.
- A-Life listens to the game's own noise event and keeps just the newest noise (place, loudness, time). Each survivor reads that one note when it next thinks. Lesson: hearing costs almost nothing if the noise is written down once and shared.
- Checked in the 42.23 game code: the game's "can see" for a body is only a straight line check through walls and doors. It has no "facing" and no "darkness". We add those ourselves with plain math.

## Sight

A survivor sees a target when all of these are true. They are checked cheapest first, and the first "no" stops the check.

| Order | Check | Number | Cost |
| --- | --- | --- | --- |
| 1 | Close enough | 40 tiles by day, less in the dark and bad weather (see Ranges) | plain math |
| 2 | Floors | same floor, or one up or down | plain math |
| 3 | In front (front half; half the range at the edge of their view), or very close | 3 tiles = noticed from any side | 1 game call |
| 4 | Nothing in the way | the game's line check | 1 game call (the dear one) |

Later stages change the numbers, not the order: dark, rain and fog shorten the range; sneaking shortens it and the 3-tile "felt" ring.

## Ranges (v0.1.22, Joe: "tiles are about 1x1 m, be realistic")

One tile is one metre. These are what a person with normal eyes notices.

First, how far survivors exist at all (v0.1.22). The game keeps a square of the world loaded around you: at most 152 tiles across on a big screen (about 76 tiles each way), 104 across on a small one. A body can't exist outside it. Survivors now have bodies across that whole square, less a safety strip at its edge: out to about 65 tiles from you on a big screen, about 40 on a small one. (Before: 30 to 40 tiles.) "150 tiles" is the width of that square, so 150 tiles away from you isn't possible: the game hasn't loaded the ground there.

| When | They notice you at | Why |
| --- | --- | --- |
| Clear day, looking your way | 70 tiles | Real eyes see further still. 70 is the cap, because no survivor has a body further from you than that |
| At the edge of their view (more than about 60 degrees to the side) | half the range | The corner of the eye misses far, still things |
| Behind them | not at all | Until you're close enough to hear |
| Heavy rain | 49 | Rain blurs, it doesn't hide |
| Thick fog | 17 | Dense fog really does cut sight to metres |
| Night, no light on you | 10 | A dark shape on dark ground |
| Night, under a street light, in a lit room, or holding a light | 70 | A lit figure in the dark stands out |
| Sneaking | 0.7 of the range, only before they've noticed you | Low and slow is easier to miss, but not invisible |
| Close, from any side | 3 (1.5 sneaking) | Footsteps |
| Flashlight beam on their back at night | 15 | The pool of light around their feet |
| Lantern glow on their back at night | 5 | |
| Never under | 3 | |

Dark, fog and the close-up numbers are real distances, so they stayed put when the day range grew. Only what daylight and light allow got longer.

Cost of the longer range, and how it's paid for: by day every survivor with a body is in range. So a player more than 40 tiles away is looked for only every 4 s, 12 to 40 tiles every 2 s, within 12 tiles about every second. Bodies are real game characters, and about four times the ground now holds them.

## Night sight: the rest of real life (v0.1.23)

| Thing | What happens | How often it runs |
| --- | --- | --- |
| Moonlight | The game does have a moon and clouds. A full moon in a clear sky lifts unlit night sight from 10 tiles to 30. Clouds take it away. Outdoors only | Read with the weather, once per 10 s for everyone |
| Movement | Moving catches the corner of the eye: at the edge of their view a still player gets half the range, walking 3/4, running all of it. In the dark a still shape is harder to pick out (x0.8), a running one easier (x1.25). Running feet are felt at 6 tiles, not 3 | 1 to 3 game calls per look, only for a player in range |
| The light, not you | At night your flashlight throws a pool of light about 6 tiles ahead. A survivor within 30 tiles who can see that pool notices "a light", turns to it and remembers the spot. They have not seen you | 2 line checks, only at night when your beam is on and they didn't see you; once per 30 s per survivor at most |
| Muzzle flash | A shot at night lights you fully for 2.5 s, and counts as a light on the back of anyone within 15 tiles | Only when a shot is fired |
| Lightning | Lights everyone outdoors as by day for 2.5 s | Only when lightning strikes |
| Fires and car headlights | Already covered: the game keeps them in the same list as street lights. (Barbecues are not in it.) | Nothing new |
| Their own eyes | A survivor standing in a lit room or under a lamp sees only 0.6 as far into the dark | Once per 4 s per survivor, only at night with a player in range |
| Silhouette | Unlit, but with an outdoor light behind you as they look: your shape shows at up to 35 tiles | Plain math over the few lamps near you |
| Closed curtains | Already covered: the game's own line check looks at curtains, and we use that check | Nothing new |

A shot or a lightning strike also wakes every survivor to look on the next pass, instead of waiting for their own timer.

Not built: noticing a lit *window* as a thing to go and look at. That's a reaction to a place, not seeing you, so it belongs with stage 5.

## Quick test for one person (about 2 minutes)

1. Spawn a survivor. Stand 8 to 15 tiles straight in front of them, in the open, Invisible off.
2. Right-click, Human Nature (debug), **Sight self-test**. It runs 14 checks in one go and shows `SIGHT TEST: 14 of 14 OK` over your head. It sets day, night, full moon, fog, a gunshot flash, lightning and "back turned" by itself for a moment, so you don't have to wait for night or weather. Any `FAIL` or `ERROR` line is in the console.
3. Three things only your eyes can judge:
   - They turn to face you when they notice you.
   - Walk off behind a building: after 5 s, `loses sight of you`.
   - At night, flashlight on, shine it on their back from 8 tiles: they turn round.

What the self-test can't do: prove the numbers feel right. It proves every rule runs in your game without an error and gives sensible answers.

## Hearing (later stage)

- The game already tells mods about every noise zombies can hear (shots, alarms, smashed glass, shouts): place, how far it carries, how loud.
- We write down only the newest few noises in one shared list. Survivors don't listen one by one.
- A survivor hears a noise if they stand inside how far it carries. Walls don't block sound, they just make it "somewhere over there".
- To verify at that stage: exactly what the noise event hands us in 42.23 (A-Life uses it on 42.20; not yet checked in the 42.23 code).

## How often things run (call rates)

Everything rides on the watchdog that already runs about once a second. No new loop, nothing per frame.

| Check | How often | Why that rate |
| --- | --- | --- |
| Is a player within 70 tiles (plain math) | at most once a second per survivor with a body; every 4 s when no player is within 40 tiles | Walking speed is about 1 tile a second, so nothing changes faster |
| Facing check (1 game call) | only when a player is in range, at most once a second | Skipped for everyone far away |
| Line check (1 game call) | only when in range and in front: once a second within 12 tiles, every 2 s from 12 to 40, every 4 s beyond 40, every 2 s once seen | The dear call. Far targets change slowly; a seen target only needs "still there?" |
| Turn to look (1 game call) | only when the survivor stands still and the player moved more than half a tile since the last turn | Think only on change |
| Log line | only on change: noticed, lost sight | Lost sight waits 5 s unseen, so the log can't flicker |
| Staggering | survivors take turns: half start on odd seconds, half on even | 40 survivors never all check in the same pass |
| Zombies (stage 3) | reuses the one shared zombie list HN_Flee already makes once a second | No second pass over zombies, ever |
| Noises (stage 4) | zero until a noise happens; then one small note per noise, read on the survivor's next turn | Events, not polling |

Worst case, 40 survivors with bodies all near the player: about 20 to 40 line checks a second in total. With nobody near: plain math only.

Survivors with no body (far away, on paper) don't see or hear anything. They cost nothing.

## How a survivor reacts

Stage 1 has one reaction: turn and look. The rest come in later stages.

- **Calm**: nothing noticed.
- **Noticed**: turns to face the player and keeps watching while standing still. A walking or fleeing survivor notices too, but keeps going.
- Later: **curious** (go and look at a noise), **wary** (zombies seen far off: keep distance), **alert** (danger close: flee, the code we already have).

## Stages (each has an in-game test)

1. **Notices the player and turns to look, logged.** (v0.1.15, built; works in Joe's game, Dec 17)
   Test: spawn a survivor, wait for them to stop. Walk up from the front: `notices you`. Walk behind a wall for 5 s: `loses sight of you`. Sneak up from behind: nothing until 3 tiles.
2. **Fair sight.** Dark, weather and sneaking shorten sight. Remembers where they last saw you. (v0.1.17, built)
   - Sight = range x light x weather x sneak. The numbers are in the Ranges table above (v0.1.21).
   - Weather only counts when you are outside. Sneaking only helps before they've seen you.
   - Light shows you (Joe's call, Dec 18, v0.1.18): at night a flashlight that is on gives you away at the full range. Standing in lamp or fire light does too, by how bright it is. Costs nothing by day.
   - Lit areas (Joe's test, Dec 18, v0.1.19): street lights and switched-on room lights count too, read straight from the lamps and switches. A street light only lights someone outside; an indoor lamp only its own room; a room light needs power. Call rate: the light on a player is worked out once every 2 s and shared by all survivors; the game's full lamp list is walked once every 10 s; all of it only at night with a survivor in range.
   - Call rate: light and weather are read once every 10 s for everyone (they change over game minutes). Outside and sneaking: 2 game calls per look, only for a player already in range. Last seen spot: three numbers stored on a look that sees you; nothing runs for it.
   - A light shone on them (Joe, Dec 18, v0.1.20): at night a survivor with their back turned notices your flashlight beam landing on them, and turns round. A lantern is felt from close by on any side. Walls block it. Only asked at night, for a survivor facing away with you close.
   Test: same walk at night and crouched; the notice line says `(sight 10 tiles: dark)`. Walk off: `loses sight of you, last seen at x,y`, and they face that spot. The debug Sight check shows the limit and why.
3. **Sees zombies.** Uses the shared zombie list; flees only from zombies they can see or that are very close, and logs zombies seen far off. (3a built in v0.1.24; the Zombie self-test gave 10 of 10 OK in game, the by-eye checks are still to do; 3b waits, see "Stage 3 design".)
   Test: zombie behind a wall: no flee. Zombie in view at 10 tiles: `sees a zombie`.
4. **Hears noise.** Turns toward a shot, alarm or smashed window and remembers the spot.
   Test: fire a gun 15 tiles behind a survivor: they turn to it, `hears a noise`.
5. **Reactions.** Calm, curious, wary, alert: go look at a noise, back away from a horde, stop looking after a while.
   Test: one debug line per change of mood, and the survivor acts it out.
6. **Sees other survivors.** Needed before groups and politics.
   Test: two survivors meet: both log the other, once.

## Stage 3 design: zombies (written after v0.1.23, 3a built in v0.1.24)

**Split in two (Joe's OK).** Parts of this design need things that don't exist yet.

- **3a, built in v0.1.24: seeing.** Felt within 3 tiles; seen within 30 in front with a clear line, by the same light rules as the player; a clump counts as one; remembered 20 s; glance back while fleeing; when they stop after getting away they turn to face where the zombies were. They leave only for zombies they know about. Standing about they leave at 7 tiles, walking somewhere at 5. Pace (v0.1.28, Joe: "too close, they sprint until far enough, then run"): sprint within 3 tiles or with zombies on three sides; run within 4.5 tiles or on two sides (sides count zombies within 6); otherwise walk. A sprint is held until the nearest is 6.5 tiles off, a run until 9, then 2 s more, and it eases one step at a time, so sprint always drops to a run first. Edge cases built: jumped from behind means a sprint at once; starting to sprint picks a fresh flee spot; cornered (a zombie close and under a tile gained in 3 s) tries one side, the other, then back past them; zombies all round means heading for a side with none. The pace choice sits in two small functions so tiredness can plug in later without touching the rest. (Numbers retuned in v0.1.27 after Joe's test: 10, 6 and 5 were too jumpy, and 10 s of memory too short.) Same floor only. Debug "Zombie self-test".
- **3b, waits for "zombies chase survivors":** how fast a zombie is closing and the time-to-reach rule, a sprint limit (waits for survivor stats), telling sprinter zombies apart (not yet checked that Lua can read it), going round zombies instead of straight away, indoors counting as sides shut, zombies on other floors.

The sections below are the full design; where 3a differs, the list above is what the game does today.

### In very simple words

- A survivor only knows about a zombie they have seen, felt close by, or (if Joe says yes) heard.
- No fixed zombie count decides anything. They judge the moment: is it coming at me, how long have I got, is my way out open, what was I doing. Plenty of time: walk. Time running short: run. Nearly caught or boxed in: sprint.
- They don't count every zombie. They look at the few nearest, and a clump standing together is seen as one clump.

### What we learned first (read only, nothing copied)

- Bandits Week One picks walk, run or sprint from how far the enemy is and how tired the body is. Lesson: pace is distance plus tiredness, decided when a move order is made, not every frame.
- A-Life keeps its own list of which zombies are sprinters and caps that list. Lesson: read a zombie's speed only when it matters, and never keep a per-zombie table that can grow without limit.
- Checked in the 42.23 game code: a zombie has a speed type (sprinter, fast shambler, shambler), a crawling flag and a "target" it is chasing. To check before building: which of these Lua can read (the speed type is a plain field, so it may need the walk-type animation variable instead).
- The game has a player sprint animation. We have walk and run rules for our bodies; sprint needs one new rule file, same pattern as the run.

### Seeing a zombie

Same four checks as for the player, cheapest first: distance, floors, in front, line clear. Differences:

| Thing | Rule | Why |
| --- | --- | --- |
| How far zombies matter | 30 tiles. Beyond that they are ignored | A zombie 50 m off is no danger, and it keeps the checks few |
| Light | Zombies carry no light. Night 10 tiles, full moon 30, a zombie under a street light or in a lit room as by day | Same eyes, same rules |
| Felt close | 3 tiles from any side, no line check | Shuffling and groaning right behind you |
| Which zombies get looked at | The 4 nearest inside range, nearest first | The near ones decide what to do |
| Clumps | Once one zombie is seen, every zombie within 4 tiles of it counts as seen with it | You see a group as a group. Plain math, no extra line checks |
| Speed type | Read only for a zombie just seen | 1 game call, a handful per second at most |
| Memory | A seen zombie or clump stays known for 20 s after it's out of view (10 s until v0.1.27) | So turning to run doesn't make them forget it |
| While fleeing | They glance back: facing is ignored, walls still block | Someone running away knows what's behind them |
| Crawlers | Count as half a zombie | Slow and low |

### What they do: walk, run or sprint

Joe's call: no fixed "this many zombies = run" table. Pace comes from what is going on around them and what they are doing. So a survivor asks three plain questions, and the answers pick the pace.

**1. How long until one reaches me?**
Distance to the nearest known zombie, divided by how fast it is closing. Closing is measured, not guessed: the distance at this look against the distance at the last look. A zombie standing still or wandering off is not closing, so it gives "plenty of time" however near it is (outside grab range). A sprinter closes fast, so it gives little time without any special sprinter rule.

**2. Is my way out open?**
The ground around them is cut into four quarters. A quarter with known zombies within 10 tiles is shut. Indoors, a room counts as two quarters already shut. This is where numbers matter: one zombie shuts one quarter, a horde spread across the street shuts three.

**3. What am I doing?**

| Doing | Effect |
| --- | --- |
| Standing about | Leaves early, at a walk. Nothing to finish |
| Walking somewhere | Keeps going if the zombies aren't closing and aren't near the way ahead; otherwise goes round |
| Already fleeing | Keeps the pace until things are better |
| Later: looting, working, eating | Finishes if there's time, drops it if not |
| Later: hurt, loaded down, with others | Leaves earlier; matches the slowest of the group |

**The pace**

| Situation | Pace |
| --- | --- |
| Plenty of time (not closing, or more than about 15 s away) and a way out | Walk |
| Under about 15 s, or it keeps closing while they walk | Run |
| Under about 4 s, grab range (2 tiles), or only one quarter left open | Sprint |
| Run or sprint has opened the gap again | Drops back a pace |

Rules that go with it:

- **No sprint limit for now.** Joe's call: tiredness comes when survivors get stats like a player's. Until then sprint limits itself: it is only picked while time is short, and drops to a run once the gap opens.
- **No flicker.** Pace goes up at once. It comes down only after things have been better for 5 s.
- **Calm again** as now: nothing known within 10 tiles for 10 s, then back to what they were doing.
- **Where to go.** As now: away from the middle of the known zombies. New: only *known* zombies push them, so a zombie behind a wall doesn't.
- Later, not this stage: fighting instead of fleeing, sneaking past zombies that haven't noticed anyone, brave and cowardly people using different numbers, zombies chasing and biting survivors.

### How often it runs

| Check | How often | Why that rate |
| --- | --- | --- |
| The shared zombie list | Once a second, as now. Adds nothing but keeping each zombie's handle beside its position | One pass over zombies, ever |
| Pick the nearest 4 for one survivor | Plain math, once a second when a zombie is within 12 tiles, every 2 s for 12 to 30 tiles, never when none is within 30 | A zombie covers about a tile a second |
| Line checks | At most 4 per survivor per look, and at most 40 in one pass for everyone; the rest wait a second, nearest danger first | The dear call. Caps the worst case whatever the horde size |
| Speed type | Once per newly seen zombie | Only sprinters change the answer |
| Closing speed and open quarters | Plain math on the shared list at each look; one game call for "am I indoors" | No new pass, no line checks |
| Pace choice | Only when what they know changes, and at most every 2 s | Think on change |
| New flee spot | At most every 4 s, as now | |

Survivors take turns as with player sight: half on odd seconds, half on even. A survivor with no zombie within 30 tiles costs one pass of plain math and no game calls.

### Quick test for one person

A debug "Zombie self-test", same pattern as the Sight self-test: it fakes each row of the pace table for the nearest survivor and prints OK or FAIL for each. By eye: spawn one zombie 15 tiles in front of a survivor (they walk away), then 10 zombies (they run), then stand a zombie behind a wall (nothing).

## Joe's calls (not settled, I won't decide these)

- (Settled: pace depends on the situation and what they're doing, not a fixed zombie count. Sprint limit waits for survivor stats.)
- (Settled: sprinter zombies are handled after zombies can chase survivors, not before. The plan for then: read each seen zombie's speed type once (the game exposes its walk type; checked in the 42.23 code, not yet tried in game), stretch the leave and sprint distances about three times for a sprinter, and head for something that blocks it (a door to shut, a fence, a window) instead of trying to outrun it. Skipped entirely when the sandbox has no sprinters.)
- Stage 3: the two time numbers (run under about 15 s, sprint under about 4 s). Tune by feel in game.

- The numbers in the Ranges table (set realistic on your ask, Dec 18). Say if any feels wrong in game.
- Moonlight: should a bright moon let them see further at night than a dark one? Not in yet.
- What should a stranger do when they notice you: watch, greet, hide, warn you off? (Stage 5, ties into relations.)
- (Settled Dec 18: yes, a flashlight or fire at night makes you easier to see.)
- Should survivors flee from zombies they can't see but can hear? (Stage 3.)
