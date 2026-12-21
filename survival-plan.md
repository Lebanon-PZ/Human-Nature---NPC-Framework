# Survival plan: food, water, sleep and a place to stay

Written 2026-12-18 for Human Nature v0.1.55. Design only, nothing built. **On hold:** the needs and progression module comes first (`needs-progression-plan.md`). That module now owns the three numbers (this plan's stage 1) and reads them as the game's four moodle levels, not the three lines used below. This plan stays as the next step: acting on the needs (finding food, water, a bed and a home, and the goal picker). When it is picked up, its goals should read skills, traits and moodles from that module and follow its rule: same as a player wherever the game has a rule.

A need only matters if someone acts on it. So this plan is two things: the needs, and a small **goal picker** that turns "hungry" into "go and find food".

## In very simple words

1. Every survivor has three numbers: **hunger, thirst, tiredness**. 0 is fine, 100 is as bad as it gets. They live in the survivor's record, so they are saved and they exist even when the survivor has no body.
2. The numbers are not counted up all the time. We write down "thirst was 20 at 9:00" and work out the rest only when someone asks. Once a game minute we ask one cheap question per survivor: "has anything crossed a line yet?"
3. Each number has three lines: **a bit, a lot, badly** (peckish, hungry, starving). Crossing a line is news. News makes the survivor think.
4. Thinking is the **goal picker**: it gives each thing they could do a score (drink, eat, sleep, go home, find a home, carry on) and picks the highest. It runs only on news, never on a timer that matters.
5. Danger is not a goal. Running from a zombie and turning to a noise stay exactly as they are, and they always win. The goal waits, and is picked up again when they feel safe.
6. To act, a survivor uses what they **know**: a short list of places (a tap here, a cupboard with food there, a bed, home). If they know nothing, they go and **search the nearest building**, kitchen first.
7. **Home** is a building they have picked: where they go at dusk, sleep, and feel safe.
8. A survivor far from any player has no body. They eat, drink and sleep **on paper**: a roll, a line in the log, the numbers go down. No walking, no searching.

## What we learned first

### From the game code (42.23 jar, read with `javap`, and the game's own Lua)

Food:

- A food item (`Food`) answers: `getHungChange()` (how much it fills, a negative number), `getThirstChange()`, `isRotten()`, `isFresh()`, `isFrozen()`, `isPoison()`, `isbDangerousUncooked()`, `isSpice()`, `getCalories()`.
- A player's hunger runs from 0 to 1 and a food's fill is on the same scale. Ours runs 0 to 100, so a food fills a survivor as much as it fills a player: fill x 100.
- How fast a player's hunger and thirst rise is set in `defines.lua` (`HungerIncrease`, `ThirstIncrease`, half or less asleep) and is tied to game time, not real time (`GameTime.getDeltaMinutesPerDay`). By my sum a player gets through most of the hunger scale in a game day. Ours is set to match: about three meals a day.

Containers and loot:

- **Loot is already there.** The game fills a container the moment its square loads (`LoadGridsquarePerformanceWorkaround.ItemPicker`), not when a player opens it. So a cupboard 60 tiles from the player has its food in it. A container that was somehow missed says so (`isExplored()` is false), and the game's own Lua fills it then with `ItemPicker.fillContainer(container, player)`. We do the same.
- A thing on a square can hold one or more containers (a fridge has two): `obj:getContainerCount()`, `obj:getContainerByIndex(i)`.
- What is in one: `container:getItems()`, or just the food: `container:getItemsFromCategory("Food")`. Taking one out: `container:DoRemoveItem(item)`, then `setDrawDirty(true)` so an open loot window updates.
- **A trap we stepped round.** A room has a ready-made list of its containers (`IsoRoom:getContainer()`) and one of its water sources (`getWaterSources()`). They look perfect. But the one piece of game code that fills them (`IsoBuilding.FillContainers`) is never run by anything, so in play they are empty. We look at the room's squares ourselves.

Water:

- A tap, sink, bath or barrel answers `hasWater()`, `getFluidAmount()`, `isTaintedWater()`, and gives water with `useFluid(amount)`. The game's own "drink from the tap" uses the same calls.
- `hasWater()` already knows about the water being shut off, pipes to a rain barrel, and the little water left in a fixture after shut-off. We don't need to know why a tap is dry, only that it is.
- A river or lake square is tainted water. So is a rain barrel.

Rooms and buildings:

- `getWorld():getMetaGrid():getBuildingsIntersecting(x, y, w, h, list)` hands back every building that touches a rectangle in **one call**. No walking over squares to find the nearest house.
- A building lists its rooms, and every room has a name: `kitchen`, `bedroom`, `bathroom`, `livingroom` and so on (`RoomDef:getName()`). The room-and-door map (`HN_RouteMap.lua`) already reads these. A kitchen is where to look for food first.
- `BuildingDef:isResidential()`, `isShop()`, `isUserDefined()` (a room a player built), `isAlarmed()`.
- A bed: `square:getBed()` (the game's own check for the bed flag).

Time:

- `Events.EveryOneMinute` fires once per game minute, `EveryTenMinutes` and `EveryHours` likewise. They follow the game clock, so fast-forward and day length are already handled.
- `getGameTime():getWorldAgeHours()` is the world's age. Needs use this, in whole minutes (the fraction drifts).
- While the player sleeps the game runs very fast: a game minute can be about a twentieth of a second. So whatever runs each game minute must be almost nothing.

Bodies:

- A zombie body has a real inventory (`getInventory()`), like any character.
- The zombie animation set has `sitting`, `onground` and `eatbody`. We already add our own rule files for idle, walk, run, sprint and sneak, using the player's animations. Eating, drinking and lying down need new rule files of the same kind.

### From other NPC mods (read only, nothing copied)

- ProjectSurvivors is the closest: hunger and thirst as numbers in the record, checked every 10 game minutes; real items eaten; "weak" at the extreme, never dead. It only looks for food inside a base the player marked, which is why it never has to search. Its survivors with no body are frozen.
- A-Life's companions work the numbers out from the time that has gone by, only when asked. That is the idea in point 2 above.
- Two rules worth taking: after a failed try, **leave that spot alone for a while**; and **never start eating with a zombie near**.
- Lessons they paid for:
  - A follower died of thirst standing next to the player, and players reported it as a bug.
  - Fixed "a meal fills this much" fell behind when the need rate was turned up, and a whole crew starved at once.
  - A job that runs "every game minute" ran 20 times a second while the player slept.
  - A search that finds nothing and starts again at once, for ever. One mod stopped hunger outside the base just to avoid it.
  - A zombie body near a corpse may try to eat it.

## The needs

### The numbers

One small table in the record, `rec.nd`:

| Field | Meaning |
| --- | --- |
| `h`, `t`, `s` | hunger, thirst, tiredness, as they stood at `at` |
| `at` | the game minute they were last worked out |
| `lh`, `lt`, `ls` | the line each one is past: 0 none, 1 a bit, 2 a lot, 3 badly |
| `due` | the game minute the next line will be crossed, if nothing changes |
| `asleep` | true while sleeping (rates change) |

To read a number now: `value = stored + rate x minutes since at`. That is the whole "tick".

### How they rise, and what fills them

All per game hour. One table, `Needs.RATE`, and one hook per number (`Needs.rate(rec, which)`), so a trait, running, heat or a cold can change it later.

| Need | Awake | Asleep | A bit | A lot | Badly | What fills it |
| --- | --- | --- | --- | --- | --- | --- |
| Hunger | +3.5 | +1.75 | 30 (after about 9 h) | 55 (16 h) | 80 (23 h) | Food: its own fill x 100 |
| Thirst | +5 | +2.5 | 30 (6 h) | 55 (11 h) | 80 (16 h) | A drink: to 0 at a tap; a drink item by its own value |
| Tiredness | +5.5 | -12.5 in a bed, -10 on a floor | 60 (11 h) | 80 (15 h) | 95 (17 h) | Sleep |

So an ordinary day is: up about 16 hours, a drink three times, a meal two or three times, 7 to 8 hours of sleep. Close to a player.

The numbers are a first guess to be tuned in game. They sit in one table for that reason.

### At the extremes (baseline)

- Hunger or thirst **badly**: they can't sprint (`Flee.canSprint`, the hook left for this), and the need outranks nearly everything.
- Tiredness **badly**: can't sprint; they sleep where they are if it is calm, home or not.
- Nobody dies of a need in this plan. See Joe's calls.

### Shelter

Shelter is not a number. It is a fact with a clock:

- **Home**: `rec.home` = a building's id and a spot inside it. One at a time.
- **Feels safe** is worked out, not stored: inside home, no zombie known or heard for 10 game minutes, and the door they came in by is shut.
- Wanting shelter grows with the hour: nothing at noon, a pull at dusk, strong at night. Rain and cold plug in later (`Needs.shelterPull`).

## What a survivor knows: places

A survivor only uses what they have found. `rec.places` is a short list, **8 at most**, oldest out first:

| Field | Meaning |
| --- | --- |
| `k` | what it is: `food`, `water`, `bed` |
| `x`, `y`, `z` | where to stand to use it |
| `b` | the building's id |
| `n` | food only: how many good items were left when last seen |
| `at` | game hour it was last seen |
| `no` | game hour until which to leave it alone (after a failed try, or a zombie there) |

And `rec.searched`: the last 6 buildings they went through, with the hour, so they don't search the same empty house twice in a day.

Places are learned by being there. Later a group can share them, and that is the hook for "she knows where the water is".

## Finding things

### In the building they are in: searching a room

1. Pick the room: for food `kitchen` first, then pantry-like rooms, then the rest. For water `bathroom`, then `kitchen`. For a bed `bedroom`. The list of room names is one table (`Places.ROOMS`), so a mod can add its own.
2. Walk into it with the walking we have (`Walk.goPlanned`: it already plans through doors and windows with the room map).
3. Standing in it, look through its squares **a few at a time**: 10 squares per pass, so a 30-square kitchen takes three seconds. It also looks like someone going through a kitchen.
4. For each square: its objects; for each object: is it a container, a tap, a bed? A container's food is read once (`getItemsFromCategory("Food")`), at most 10 items looked at.
5. Good food = not rotten, not frozen, not poison, not a spice, not dangerous raw, and it fills something. Best = the one that fills closest to what they need, fresh food before food that keeps. Cans and bottles come in a later stage.
6. What is found goes into `rec.places`. Nothing is taken that isn't eaten or carried.

Cost of one room: about 30 squares x 4 to 8 game calls, **once per room searched**, spread over seconds, and only while that survivor is standing in the room.

### Further off: picking a building

1. One call: every building within 40 tiles (`getBuildingsIntersecting`).
2. Plain math on the answer: nearest first, houses before shops, skip the ones in `rec.searched`, skip rooms a player built, skip any with a known zombie.
3. Walk to its door (the walking does the rest), then search as above.
4. Nothing within 40 tiles: try 80. Still nothing: give up for an hour of game time and say so in the log.

Runs **once when a search starts**, a few times a game day per survivor.

### Giving up, so nobody loops for ever

- A place that failed (empty, can't get in, zombie there) is left alone for 2 game hours.
- A building searched and found empty is not searched again for a game day.
- At most 3 buildings per search. Then they wait an hour.
- Two survivors don't go for the same cupboard: the second picks another.

## Eating, drinking, sleeping

- **Never with danger near.** No eating, drinking or lying down while fleeing, or with a zombie known within 10 tiles. If one turns up halfway, they stop and Flee takes over.
- **Eat**: stand by the container, take the item out, a few seconds, hunger goes down by its fill. The item is gone from the world.
- **Drink**: stand at the tap, a few seconds, water leaves the tap, thirst to 0. Tainted water (river, barrel) only when thirst is badly.
- **Carry**: once fed, they take up to 3 food items and fill a bottle if they have one. Real items in the body's inventory, mirrored in the record as a list of item names, so they are still there after the body is removed and rebuilt.
- **Sleep**: in a bed at home if there is one, else on the floor of the room furthest from the outside door. Tiredness falls while `asleep`. They wake when: rested; a zombie is seen, felt or heard (Flee and Sound already run, so this is free); a loud noise; hunger or thirst reaches badly.
- They prefer the night: at night they turn in at "a bit" tired, by day only at "a lot".

## The goal picker

### What it is

A list of goals, each with a **score** from 0 to 100. The highest wins.

| Goal | Score (baseline) |
| --- | --- |
| Drink | thirst line 1: 35, line 2: 65, line 3: 92 |
| Eat | hunger line 1: 30, line 2: 60, line 3: 88 |
| Sleep | tired line 1: 20 by day, 55 at night; line 2: 70; line 3: 90 |
| Go home | 0 by day, 40 at dusk, 50 at night |
| Find a home (has none) | 25 by day, 60 from dusk |
| Carry on (a walk order, or stay put) | 10 |

Then small changes, all plain math on numbers already in hand:

- Something they carry or know of nearby: +10 (it is easy, do it now).
- Nothing known and a search needed: -10.
- The goal they are already on: +15, so they don't flip between two things.

A goal is a small table: `name`, `score(rec, st)`, `start`, `step`, `stop`. Goals are registered in a list (`Goals.add`), so later systems and add-ons put their own in: fight, follow, trade, guard.

Each score is a function for the same reason as the hooks in sound: **baseline now, traits later**. A greedy person scores Eat higher. A nervous one scores Go home higher.

### When it thinks

Only on news:

- a need crosses a line
- the goal in hand finishes or fails
- they feel safe again after danger
- the hour turns dusk, night or dawn
- their body has just been built
- an order arrives

Plus one slow safety net: every 10 game minutes per survivor, spread out so no two think in the same pass.

One think = about 6 scores, each a few table reads. **No game calls.**

### Needs against danger

Reactions are not scored. They are reflexes and stay where they are:

- Seeing or feeling a zombie (`HN_Flee`), hearing one (`HN_Sound`), turning to a noise: unchanged, same rates, and they act at once.
- While a reflex has them, the goal is **paused**, not dropped. Its walk stops; what it was doing is kept.
- When they feel safe, that is news: the picker runs, and usually picks the same goal up again.
- The reflexes already remember "where I was going" (`prevGoalX`). With a goal in hand, the goal's own `start` takes over from that, so a survivor who fled from a kitchen goes back for the food, not just to the spot.
- A need at "badly" changes one reflex: they will go past a zombie they only hear behind a wall. Seen zombies always win.

### An example

Maria is 30 tiles from a house at 4 pm. Thirst crosses "a bit". News. Scores: Drink 35 - 10 (knows no water) = 25, Carry on 10. Drink wins. She picks the house, walks, searches the bathroom, finds a tap, drinks. Done: news. Hunger is 22, nothing over 10. She stays. At dusk: news. Find a home 60. She looks at the house she is in: no zombie seen, it has a bedroom. It becomes home. Night: Sleep 55. She shuts the door, lies down. A zombie bangs on the window: Sound wakes her, Flee takes her out the back. Calm: news. Go home 50, but home has a zombie known: left alone for 2 hours. Find a home 60.

## Far survivors: on paper

A survivor with no body (past the loaded area, or the player is elsewhere) runs the same numbers. When a line is crossed:

- Food or water in their pack: used. One log line.
- None: a roll. They "went looking" for 1 to 3 game hours, and found some or didn't (`Needs.paperOdds`, baseline 7 in 10; later it falls as the world empties, and a group's stock feeds it). Found: the need drops and a couple of ordinary items go in the pack list. Not found: try again in 2 hours.
- Tired at night: asleep for 7 to 8 hours, on paper.
- Nothing in the world is touched. No containers, no walking.

When a body is built, it gets the items in the record's pack list, and the numbers are whatever they are. When it is removed, the list is written back. So a survivor who walks out of view hungry comes back hungry, or fed, never reset.

## How often things run (call rates)

| What | How often | Why that often | Cost |
| --- | --- | --- | --- |
| "Has a line been crossed?" | once a game minute, every survivor | needs change slowly; a minute is finer than anyone can see | one compare per survivor. 300 survivors while the player sleeps: a few thousand compares a second |
| Working a number out | when a line is crossed, or when they eat, drink, sleep or wake | nothing changes in between | a little math, a few times a game day per survivor |
| Goal picker | on news; safety net every 10 game minutes | think only on change | about 6 scores of plain math, no game calls |
| The goal in hand, survivor with a body | the watchdog pass they already get, once a second | "am I there yet?" changes at walking speed | one small function, mostly one compare |
| Searching a room | 10 squares a pass, at most 2 survivors a pass | spread so a big room never lands in one frame | 40 to 80 calls a pass, only while someone is searching |
| Picking a building | once when a search starts | the answer doesn't change while walking there | one game call, then math |
| Eating, drinking | once, at the end of a few seconds' wait | it is one event | 3 to 6 calls |
| Asleep | the passes they already get | Flee and Sound are the alarm clock | one compare more |
| Far survivors | on a crossed line only | on paper | one roll |
| Saving | on change only | the record is the save | about 12 numbers, 8 places, 6 buildings, a few item names per survivor |

Nothing runs every frame. Nothing new loops over zombies, squares or items on a timer.

## Stages

Each is small, ends with something to see in game, and gets its own version, tests and lesson.

### Stage 1: the three numbers

Hunger, thirst and tiredness in the record, worked out from the time gone by, with the lines and the once-a-game-minute check. Survivors with and without a body. Nothing acts on them yet.

**Test in game:** spawn a survivor, fast-forward 6 game hours. Console: `<name> is getting thirsty`. The test window (K) shows their three numbers and has "Make hungry", "Make thirsty", "Make tired". Save, reload: same numbers. Walk far away and back: the numbers went on rising.

### Stage 2: the goal picker, and the first full loop (a drink)

**Built in v0.1.106** (`HN_Goals.lua`, `HN_Places.lua`), with part of stage 4 (from outside, the nearest building within 40 tiles; known places; giving up for an hour after 3 buildings) so a survivor standing in the street can drink too. Scores by the game's four Thirst levels (35, 65, 85, 95). They drink as a player does (`ISTakeWaterAction`): thirst x 2 of water from the sink (`useFluid`), thirst falls by half of what they drank. Clean water only (call 5's pick). No new animation: they stand at the sink 5 game seconds, facing it, with the player's drinking sound. Joe's open calls 1, 4 and 5 were taken at the picks below; nothing here kills anyone (call 2). Test window: "Drink test" (one press, PASS or FAIL) and "Goals self-test" (also in "Run all checks").

The picker, the goal list, pausing for danger. One real goal: drink from a tap **in the building they are standing in**. Room search for taps only.

**Test in game:** spawn a survivor in a house, press "Make thirsty". They walk to the bathroom or kitchen, stand at the sink, and the console says `<name> drinks at the sink`. Thirst is 0 in the window. Do it again with a zombie in the house: they leave first, and come back for the drink when calm.

### Stage 3: eating from a cupboard

Room search for containers, choosing good food, taking it out, eating it.

**Test in game:** survivor in a house with food, "Make hungry". They go to the kitchen, and the console names what they ate. Open that cupboard: the item is gone. Empty every cupboard first: `<name> finds nothing to eat here`.

**Built in v0.1.110** (`HN_Goals.lua`, `HN_Places.lua`), on the drink's search (Joe's test of the drink passed on 2026-12-20). Eat scores by the game's four Hunger levels (Peckish 30, Hungry 60, Very Hungry 80, Starving 92), so drink wins over eat at the same level. Food rooms first: kitchen, pantry, storage, dining, living room. Good food as the game's "eat" sees it: category Food, it fills, not rotten, frozen, poison, a spice or alcohol, not dangerous raw unless cooked, and not a closed can (cans wait for a can opener). Of the good food in the container (at most 10 items a container looked at), the one whose fill is nearest their hunger, food that goes off before food that keeps. A container nobody has opened is filled first, exactly as the game does for a player, and only once (the game's own loader does the same). They stand at it as long as the game's eating takes (one to three eating loops of about 4 s by the fill) with the item's own eating sound, played again as it ends; then the item leaves the container for good, hunger falls by its fill and thirst by its thirst change. One whole item at a time; still Peckish, they eat again. Console: `<name> eats Soup from the counter (hunger 30 to 5)`; an empty house: `finds no food in this building`. Not yet: two survivors avoiding the same cupboard, cans, cooking, carrying food. Test window: "Eat test" (one press, PASS or FAIL).

**v0.1.111 (Joe's eat test: "hows he know where the food and drink is? he has to find it. but he already knew"):** a survivor knows a room's name only once they have stood in it (`rec.rooms`, at most 60, saved). In a house they don't know they go through the room they are in and then the nearest rooms; kitchen-first (or bathroom-first) applies only to rooms they have been in, and a room they know isn't a place for it comes after the rooms they haven't seen. Still known without seeing: where a building's rooms lie, not what they are. Joe's plan for later (2026-12-20): survivors keep food and drink on them or at a base (stage 5 and the home stages).

**v0.1.112 (Joe: "his viewcone should've shown him the obvious kitchen in front of him before he checked bedrooms"; and: the room search matters most in big buildings, where nothing is obvious):** a room they can see counts as known (`Know.seeRooms`: a few of its squares in view and range with a clear line, the same line check as doors and windows). As a search starts they look round (every side, up to 16 line checks); while it goes on, a glance ahead once a second (the view cone, up to 4). A suitable room seen mid-search takes over if it suits better than the room in hand (`sees a kitchen and goes there to look for food`); a kitchen being gone through is not left for a living room. After each room the next is picked again from where they stand. With nothing in view they still go room by room, nearest first, and container by container.

**v0.1.118 (Joe: "it doesnt have to shut every window and make sure things are always perfect, lights matter more for the house, and windows for the rooms, but even then, traits and the actual situation later will dictate"):** the room they sleep in: door, windows, curtains, its light. The rest of the house: only lights, only at night, the 4 nearest. At most 8 things, nearest first; one they can't get to is skipped; after 90 game seconds they leave the rest and lie down. `Goals.choreHook` (nil) is where traits and the situation will decide what a person bothers with.

**v0.1.117 (Joe: "do npc's only check kitchens? it is possible to find food in other places"):** every room is searched, kitchen-like ones first; four limits are lifted. Up to 30 rooms a building (was 8), on every floor, nearest floor first, upstairs before the basement (`Places.floors`; "goes upstairs to look for food"). Up to 40 food items looked at in one container (was 10; while going through a room they stop at the first good one). Food lying on the floor counts (`getWorldObjects`; taken as the game's own pick-up does): `finds food on the floor`, `eats Apple off the floor`. Water and beds get the other floors too.

### Stage 4: looking further

Picking a building, walking to it, searching it; the list of known places; giving-up rules.

**Test in game:** survivor in a field 30 tiles from a house, "Make thirsty". They walk to the house and drink. Make them thirsty again later: they go straight back to the same tap. In a house with dry taps: they try the next house, then wait an hour.

### Stage 5: carrying food and water

A small pack of real items, kept in the record across a body being removed and rebuilt. Eating from the pack first.

**Test in game:** after a meal the survivor takes food with them. "Make hungry" in a field: they eat from the pack where they stand. Walk away until the body is gone and come back: the pack is the same.

### Stage 6: sleep

Lying down, tiredness falling, waking on danger or noise, preferring the night.

**Test in game:** "Make tired" at night in a house: they go to the bed and lie down. Fire a shot outside: they wake. Leave them: they get up in the morning.

**Built in v0.1.114** (`HN_Goals.lua`, beds in `HN_Places.lua`, rule file `idle/HN_HumanSleep.xml`), on the same search as food and water (bedrooms first, rooms in view or been in). A bed is found as the game's sleep menu finds one (the "bed" flag; its quality from `BedType`, none = average). Sleep scores as on paper: Drowsy 55 at night and 0 by day, Tired 70, Very Tired 90, Ridiculously Tired 97. At the bed they lie down on the middle of its two squares, along it, in the player's own sleeping pose (`Bob_Asleep`), and rest at a sleeping player's pace for that bed. Asleep, their eyes are shut (no seeing zombies or players; a zombie right beside them is still felt). A sound felt within 10 tiles wakes them (a faint one never does), then they react to it as anyone would and stay up 2 game minutes before lying down again. Any walk (fleeing, stepping aside, your order) gets them up first. Only Very Hungry or Parched beats sleeping on. Rested (tiredness 1 or less): they wake and get up. Test window: "Sleep test" (PASS when they lie down). Not yet: sleeping on the floor when there is no bed, getting into and out of bed with the player's own moves, two survivors in one bed, a home bed (stage 7).

**v0.1.115 (Joe's first sleep test, 2026-12-20: no sleep, a crash, chickens heard as people; and his calls):** lying down crashed (`setLx` is not a body method; `setLastX`), and the job went off for the session; the test said PASS anyway (fixed: asleep only once the body is really down). The game's "bed" flag is also on couches, chairs, tents and sleeping bags (Joe: "couches and chairs and sleeping bags and tents work as well as cars", with their own modifiers): all are used, with their `BedType`; a chair is a fallback (they look on for a real bed and settle for the chair only if there is none) and they sleep sitting in it (`Bob_SatChair`). Cars: not yet. Before sleeping they make the room safe (Joe: "sleeping should be a safety check thing ... they shut blinds if they need, and turn off lights to avoid detection"): no sleep with a zombie known within 20 tiles; the room's open doors and windows shut, curtains drawn, lights off, walking to each. The rest of the house and locking up wait for a home. Farm animals are heard as animals, not people (to the game an animal is a kind of player).

### Stage 7: home

Picking a home, going back at dusk, shutting the door, feeling safe, leaving a home that has gone bad.

**Test in game:** leave a survivor alone for a game day near houses. At dusk they go into one, shut the door and sleep there. Next evening they come back to the same house. Put zombies in it: they find another.

### Stage 8: far survivors on paper

**Built in v0.1.107** (`HN_Paper.lua`, and sleep in `HN_Needs.lua`), ahead of stages 3 to 7: it touches nothing in the world, so it could go in before drinking was tried in game. Once a game hour each survivor with no body gets one look. The worst need wins, scored like the goal picker (thirst 35/65/85/95, hunger 30/60/80/92, sleep 70/90/97 from Tired, Drowsy 55 at night and 0 by day). A search takes 1 to 3 hours and finds something 7 times in 10 (seeded dice, so a reload rolls the same); nothing found: again in 2 hours. Sleep is at a sleeping player's rates in an ordinary bed; they wake rested, or Very Hungry or Parched. A body being built wakes them and ends a search. Not built: the pack, the odds falling over time. Tested by a 20-person, two-day simulation in the needs self-test.

Rolls for food, water and sleep with no body, and the handover both ways.

**Test in game:** spawn three survivors, drive away, fast-forward two game days, come back. All three are alive, none is at 100, and the console shows what each did on paper.

### Stage 9: the extremes, a self-test, and a review

No sprinting when badly off, the hooks checked one by one, a one-click "Survival self-test" in the test window, and a read-through of the whole module as a stranger.

### Later, with other systems

- Cans (need an opener), bottles and drink items, cooking.
- Foraging (Joe, 2026-12-20: a player who finds nothing obvious searches rooms and containers, and forages too). Outdoors food from the game's foraging, as a player gets it; a goal of its own once eating from buildings is settled.
- Rivers, rain barrels, getting ill from bad water.
- Food going off in the pack.
- Sharing places and food in a group; stock; stealing and what a group thinks of it.
- Death from hunger and thirst, with health and wounds.
- Cold, rain and heat pulling them indoors.

## Not yet proven (to be tried in game, in the stage named)

- Stage 1: how often `EveryOneMinute` fires while the player sleeps, and that the game-minute stamp never goes backwards.
- Stage 2: that `useFluid` takes water from a tap for us as it does for a player, and what a "drink" should take.
- Stage 2: a standing "drinking" look on a zombie body. If no animation works, they stand at the sink for a few seconds.
- Stage 3: that a cupboard far from the player really is filled (the code says so). That an open loot window updates when a survivor takes something.
- Stage 3: an eating look on a zombie body.
- Stage 3: that the game's name for the food group is `"Food"` (`getItemsFromCategory`). If not, we read `getItems()` and ask each item.
- Stage 4: `getBuildingsIntersecting` called from Lua with a list we make.
- Stage 5: what the game does to a body's inventory when the body is removed.
- Stage 6: lying down on a zombie body (v0.1.114 tries the player's `Bob_Asleep` on the bed's middle; if it looks wrong, the way they face or the spot is one line each in `Goals.lieDown`). If it can't be made to look right, they sit.
- Stage 6: whether a body lying near a corpse tries to eat it.

## Joe's calls (open)

1. **Real food or paper food near the player?** My pick: real. A survivor with a body takes real items from real cupboards, so a house they went through is emptier when you get there. On paper only when far away.
2. **Can a survivor die of hunger or thirst?** My pick: not yet. Badly off means slower and desperate. Death comes with health and wounds, with clear warning first.
3. **How fast should needs rise?** My pick: about a player's: two or three meals and three drinks a day.
4. **Will they take from your things?** My pick: never from rooms a player built, for now. Whether a stranger steals from you belongs with groups and politics.
5. **Bad water (river, rain barrel)?** My pick: only when badly thirsty, and no illness until health exists.
