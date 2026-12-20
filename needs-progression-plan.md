# Needs and progression: skills, traits, moodles and needs

Written 2026-12-18 for Human Nature v0.1.55. Design only, nothing built.

One module: **who a survivor is, what state they are in, and how they change.** Skills and traits are who they are. Needs (hunger, thirst, tiredness, breath, panic) are the state they are in. Moodles are how that state is read. Progression is all of it changing over time.

Order of work (Joe, 2026-12-18): **this module, then survival** (`survival-plan.md`, written, on hold: it becomes the part where survivors act on their needs), **then base building, then fighting**.

Joe's calls this plan is built on (2026-12-18):

- Survivors have **every skill the player has**. If a mod adds a skill, survivors get it too.
- Skills that come from things survivors **already do** (sneaking, quiet feet, running) go up **now**, as they do them.
- Skills for crafting, building and the like go up later, from actually doing those things, when those systems exist. The way in is built now.
- **Survivors are to be as much like players as they can be.**
- **Traits and moodles too.** Traits decide how a survivor acts, and there will be a lot of combinations. A survivor has a set number of trait points; every trait costs or gives back points; a sandbox setting can add or take points. All of that together decides how many traits a survivor can have.
- **This whole module covers needs and progression.**

## The rule: same as a player

Wherever the game has a rule for a player, a survivor follows the same rule with the same numbers: the same skills, the same XP cost per level, the same things that give XP and at the same speed, the same effect per level, the same professions, the same traits bought with the same points, the same needs rising at the same speed, the same moodles at the same levels.

A survivor's body is a zombie body, and some things a player's body does it can't. Where that is so, this plan says so and names the nearest stand-in. Today there are six:

| A player | A survivor | Why |
| --- | --- | --- |
| XP by a dice roll each second | the average of those rolls, added every 2 s | same speed over time, nothing to roll, rides on a check that already runs |
| A zombie rolls a chance to spot them | see Joe's call 4: the same roll, or yes-or-no at a shorter range | our zombies decide by range and line today |
| The game's endurance stat | our own breath number, same idea, the game's rates | a zombie body's endurance is not run by the game |
| Run speed set by the game from Sprinting | set by us on the body, if it will take it | a zombie body moves by its animation |
| What a trait does is written into the game's code, trait by trait | we write the same effect, with the same number, for each trait as the system it touches exists | it is code, not a list we can read |
| Moodle levels come from a table inside the game | the same numbers, written into our own table | that table is not open to mods |

## In very simple words

1. When a world starts we ask the game for its list of skills. We keep no list of our own. Carpentry, Aiming, a skill from some mod: all of them come in the same way.
2. A survivor's record holds **XP** for each skill they have any in. Nothing else. The level is worked out from the XP with the game's own "how much XP is level 3" numbers, so a survivor's Carpentry 3 is the same thing as yours.
3. There is one door for getting better: "this survivor did this, give them this much XP in that skill". Everything uses it: running today, hammering a plank later.
4. There is one door for using a skill: "what level is she in this?" It is a table read, so anything can ask as often as it likes.
5. What a level **does** is taken from the game's own numbers wherever a survivor does what a player does: level 5 quiet feet makes a survivor's footsteps carry 59% as far, exactly as for you.
6. Skills survivors can use today get their effect today: **Sneaking, Lightfooted, Sprinting, Fitness**. The others are stored, shown, and waiting for the system that needs them.
7. Nothing new runs on a timer. XP rides on checks that already run.
8. **Traits** come from the game's list too, mod traits included. A new survivor gets a profession and then buys traits with points, the way you do at character creation. Bad traits give points back, so some people end up with two traits and some with eight.
9. **Needs** are numbers that rise and fall: hunger, thirst, tiredness, breath, panic. Later: pain, cold, stress.
10. **Moodles** are the same ones a player has (Hungry, Tired, Panicked, Out of Breath), at the same four levels. A survivor has no icons on screen; the moodle is a level our code reads off the need behind it.
11. They fit together like this: **skills and traits change the needs; the needs set the moodles; the moodles and traits change what the survivor does.** A cowardly person panics faster, and a panicked person runs sooner. That is how a trait "decides how they act" without a special rule for every trait.

## One module, four parts

| Part | What it is | Saved in the record | Changes when |
| --- | --- | --- | --- |
| Skills | what they are good at | XP per skill | they do things |
| Traits | who they are | a profession and a short list of traits | rarely: a few follow Fitness and Strength |
| Needs | the state they are in | hunger, thirst, tiredness (breath and panic are not saved) | all the time, slowly; worked out only when asked |
| Moodles | the state, read as a level 0 to 4 | nothing: worked out from the needs | a need crosses a line |

What is **not** in this module: doing something about a need. Finding food, a tap, a bed and a home, and the goal picker that chooses between them, stay in `survival-plan.md`. That plan's first stage (the three numbers) moves here, and its "a bit, a lot, badly" lines become the game's own four moodle levels.

## What we learned first

### From the game code (42.23 jar, read with `javap`, and the game's own Lua)

The list:

- The game keeps every skill in one list, `PerkFactory.PerkList`, and its own skills window is built by walking it (`ISCharacterInfo.lua`). A skill added by a mod is in that list. So is ours for the asking.
- Each entry answers `getId()` (its fixed name, like `Woodwork`), `getName()` (the name on screen, like Carpentry, in the player's language), `getParent()` (its group: Combat, Crafting, Survival, Physical, Agility) and `isPassiv()` (Fitness and Strength).
- Group headings are in the same list. The game tells them apart the same way we will: a real skill has a parent that isn't `Perks.None`.
- Today's list has about 40 real skills: the weapon skills, Aiming, Reloading, Carpentry, Cooking, Electrical, First Aid, Farming, Fishing, Foraging, Trapping, Tracking, Mechanics, Metalworking, Tailoring, the new crafts (Masonry, Pottery, Carving, Knapping, Glassmaking, Blacksmithing), Husbandry, Butchering, and Fitness, Strength, Sprinting, Lightfooted, Nimble, Sneaking.

XP and levels:

- 10 levels. What each level costs is in the skill itself: `getTotalXpForLevel(n)`. Fitness and Strength cost about 20 times more than the rest. We ask the game; we copy no numbers.
- A zombie body does have the game's own skill calls (`getPerkLevel`, `getXp():AddXP`). We don't use them. A body is removed and rebuilt all the time; the record is the person. (Already the plan doc's line: skills are numbers in the record, and the engine never sees them.)
- When a player gains XP the game scales it: a skill with no profession behind it learns at a **quarter** speed, one with a profession boost at full speed, 1.33 or 1.66. Then the world's XP multiplier.

What gives a player XP without crafting (the rules we mirror):

- **Fitness and Sprinting:** while running or sprinting and not out of breath, once a second, a 1 in 20 chance of 1 XP each (`XpUpdate.lua`).
- **Sneaking and Lightfooted:** inside a zombie's own "can I see them?" check. A sneaking, moving player near a zombie that could not see them gets a small chance of 1 XP in each, per zombie, per check (`IsoZombie.spottedNew`). It works out to roughly 3 XP a minute per zombie nearby.
- **Strength:** walking with a pack over half full; landing a hit. **Weapon skills, Aiming:** hitting and shooting.
- **Nimble:** only moving while aiming a weapon.
- Fitness and Strength slowly go down in a player who does nothing.

What a level does, in the game's own numbers (`IsoGameCharacter`, all read):

| Skill | Level 0 | 5 | 10 | What the number is |
| --- | --- | --- | --- | --- |
| Sneaking | 0.95 | 0.65 | 0.4 | share of a zombie's chance to spot them while sneaking |
| Lightfooted | 0.99 | 0.59 | 0.2 | share of footstep noise |
| Sprinting | 0.9 | 1.3 | 1.6 | running speed |
| Nimble | 1.0 | 1.26 | 1.5 | speed while aiming |
| Fitness: effort | 0.9 | 0.6 | 0.43 | how fast running wears them out |
| Fitness: recovery | 0.7 | 1.2 | 1.6 | how fast they get their breath back |
| Fitness: tiredness | 1.0 | 0.85 | 0.75 | how fast they get sleepy |
| Strength: hitting | 0.75 | 1.0 | 1.25 | damage and shove |
| Strength: carrying | 0.8 | 1.58 | 2.5 | weight |
| Carpentry: barricade | 1.0 | 1.22 | 1.5 | strength of a barricade |
| Carpentry: time | 0.7 | 0.5 | 0.2 | time to put one up |
| Carpentry: hammer noise | 1.0 | 0.4 | 0.4 | how far hammering carries |
| Aiming | level 1: +1 | +3 | +5 | hit chance steps |

Traits and professions:

- The game lists its traits (`CharacterTraitDefinition.getTraits()`, 97 today) and professions (`CharacterProfessionDefinition.getProfessions()`). Ones added by mods are in the same lists.
- Each trait answers: its name on screen (`getLabel()`), its cost in points (`getCost()`: good traits cost, bad traits give back), whether it is free (`isFree()`: it comes with a profession), which traits it can't go with (`getMutuallyExclusiveTraits()`), and which skills it boosts (`getXpBoosts()`).
- Each profession answers: its cost (`getCost()`), the traits it grants, and the skills it boosts.
- Points at character creation (`CharacterCreationProfession.lua`): the profession's points, plus the world's free points (`SandboxVars.CharacterFreePoints`), minus what the chosen traits cost. There is also a world setting that makes each further bad trait give back less (`NegativeTraitsPenalty`). The total must not end below 0.
- The game adds and removes some traits by itself as a player changes: Strong, Stout, Weak, Feeble by Strength level; Athletic, Fit, Unfit, Out of Shape by Fitness level (`XpUpdate.lua`).
- What a trait **does** is not in any list. It is written into the game's code where it applies. For the things survivors already do, we found each place:

| Trait | Where the game reads it | Our hook |
| --- | --- | --- |
| Graceful, Clumsy | footstep noise | `Sound.stepShare` |
| Inconspicuous, Conspicuous | a zombie's chance to spot them | `Chase.stealth` |
| Keen Hearing, Hard of Hearing, Deaf | how far they hear | `Sound.dull` |
| Eagle Eyed, Short Sighted, Night Vision | how they see | `Sense.spotRange` |
| Athletic, Asthmatic, Overweight, Out of Shape and the like | how fast running wears them out | breath |
| Fast Learner, Slow Learner | XP speed | `Skills.learn` |
| Brave, Cowardly, Desensitized, Agoraphobic, Claustrophobic, Hemophobic, Adrenaline Junkie | panic | the Panic moodle |
| Smoker, Prone to Illness | stress, catching colds | `Sound.coughChance` |
| Light Eater, Hearty Appetite, High Thirst, Low Thirst, Needs Less Sleep, Needs More Sleep, Insomniac, Night Owl | hunger, thirst and sleep rates | `Needs.rate` |
| Burglar, Dextrous, Gymnast, All Thumbs | climbing | later |
| Strong, Weak, Thick Skinned, Fast Healer, Pacifist and the like | hitting, wounds | fighting |

Needs and moodles:

- 26 kinds of moodle (`MoodleType`): Endurance, Tired, Hungry, Thirst, Panic, Stress, Sick, Has a Cold, Pain, Injured, Bleeding, Wet, the cold and heat ones, Heavy Load, Bored, Unhappy, Angry, Drunk and a few more.
- Each is a level from 0 to 4, set by where a number stands against four lines. The lines, from the game: Hungry at 0.15, 0.25, 0.45, 0.70 of the hunger scale; Thirst 0.12, 0.25, 0.70, 0.84; Tired 0.6, 0.7, 0.8, 0.9; Endurance when breath falls to 0.75, 0.5, 0.25, 0.1; Panic 6, 30, 65, 80 of 100; Heavy Load at 1, 1.25, 1.5, 1.75 times what they can carry.
- How fast a player's hunger, thirst and tiredness rise is in `defines.lua` and tied to game time. A player gets through most of the hunger scale in a game day. The traits above change the rates.
- A zombie body has no moodles and no needs of its own. The game runs them for players only.

### From other NPC mods (read only, nothing copied)

- None of them reads the game's whole skill list. All keep a short fixed list. So a modded skill never reaches their NPCs.
- The best one stores XP and gets the level from the game's own curve. We do the same.
- Only one gives XP for moving about, and only for Fitness from running, by a timer and a chance. None gives XP for sneaking.
- Lessons they paid for:
  - Skills that are stored and shown but never read anywhere. A player sees "Cooking 4" and it means nothing.
  - One skill setting shared by every NPC in the world.
  - A pile of forced level-ups at spawn, picked by a random draw with an off-by-one mistake, so one skill could never be picked.
  - XP checks that run every tick.

## The skill list

Read once when a world starts (`OnGameStart`, after every mod has loaded):

- Walk the game's list once. For each real skill keep: its id, its on-screen name, its group, whether it is passive.
- The XP cost of each level is asked for **the first time a skill is used**, then kept: 10 calls per skill, once per session.
- Console line: `41 skills found (2 from mods)`.

Cost: about 4 calls per skill, once per world load. Nothing after.

A skill from a mod that is later removed: its XP stays in the record, untouched and unused, and comes back if the mod does.

## What is saved for skills

In the survivor's record:

| Field | Meaning |
| --- | --- |
| `rec.sk` | XP per skill, by the skill's id: `{ Sneak = 212.5, Woodwork = 40 }`. A skill with no XP has no entry |
| `rec.kn` | what they have a knack for, by id: 1, 2 or 3. Empty for most skills |

For most survivors: a handful of numbers. (Traits and needs add a profession, a few trait names and three numbers: see their sections.)

Not saved, worked out when first asked and kept for the session: each survivor's **level** in each skill they have.

## One door in, one door out

### Using a skill

- `Skills.level(rec, id)`: 0 to 10. A table read.
- `Skills.share(rec, what)`: the game's number for a thing a skill changes: `"footsteps"`, `"spot"`, `"runSpeed"`, `"effort"`, `"recovery"`, `"sleepy"`, `"hit"`, `"carry"`, `"barricade"`, and so on. One small table per effect, filled from the game's numbers above. A table read.

Each system asks through these two and nothing else. A trait, later, changes the answer in one place.

### Getting better

- `Skills.add(rec, id, xp, why)`: the only way XP goes in.
  1. Scale it: knack (a quarter with none, as for a player with no profession), the world's XP setting, and one hook for traits (`Skills.learn`: fast learner, slow learner).
  2. Add it to `rec.sk`.
  3. One compare: has it passed the next level? If so: the level goes up, one console line (`Maria is now Sneaking 2`), and anyone who asked to be told is told (the plan doc's event: only when it happens).
- XP stops at the level 10 total.

A caller never thinks about levels, curves or multipliers. Hammering a plank will be one line: `Skills.add(rec, "Woodwork", 3, "barricade")`.

## Gaining now: the skills survivors already use

All of it hangs on **one check that already runs**: the footstep check in `HN_Sound.lua`, every 2 seconds per survivor with a body. It already knows "did they move" and "walking, running, sprinting or creeping". No new timer, no new game calls.

| Skill | Gains when | How much (before scaling) | Where the rule is from |
| --- | --- | --- | --- |
| Fitness | they ran or sprinted these 2 s, and still have breath | 0.1 XP | the game: 1 in 20 a second, 1 XP |
| Sprinting | the same | 0.1 XP | the game |
| Sneaking | they crept and moved these 2 s, with a zombie within 15 tiles that hasn't noticed them | 0.1 XP per such zombie, 4 counted at most | the game: about 3 XP a minute per zombie |
| Lightfooted | the same | the same | the game |
| Nimble | not yet | none | the game gives it only for moving while aiming a weapon, so it comes with fighting |

We add the average the game's dice would give, instead of rolling: same speed over time, no luck, nothing to roll.

The zombies for Sneaking come from the shared zombie scan that is already built once a second: plain math over it, only for a survivor who is creeping.

So a survivor who has crept past a lot of zombies is better at it than one who never has. That is the point: skills come from what happened to them.

### Later, through the same door

| Skill | Will gain from | Comes with |
| --- | --- | --- |
| Strength | walking loaded; hits | survival (carrying), fighting |
| Cooking, Foraging, Fishing, Trapping, Farming | cooking a meal, finding food | survival and after |
| First Aid | bandaging | fighting and wounds |
| Carpentry, Masonry, Metalworking and the crafts | each plank, wall, weld | base building |
| Weapon skills, Aiming, Reloading, Maintenance | hits, shots, reloads | fighting |
| Any skill | books, being taught | later |

Survivors with no body (far away) gain nothing yet, because on paper they do nothing yet. When paper life exists (survival stage 8), each paper event (a search, a flight) hands in a little XP through the same door.

## What skills change now

Four effects, each in a hook that is already there or one line away:

| Skill | Changes | How | Hook |
| --- | --- | --- | --- |
| Lightfooted | how far their footsteps carry | the walk, run, sprint and creep distances times the game's share: 0.99 at level 0, 0.2 at 10 | new: `Sound.stepShare`, in the one place the radius is picked |
| Sneaking | how well zombies see them while creeping | a zombie's sight range on them times the game's share: 0.95 at 0, 0.4 at 10 | `Chase.stealth` (left for exactly this) |
| Fitness | how long they can run and sprint | **breath** (the player's endurance, kept by us): a number from 100 down. Running and sprinting use it up at the game's effort rate; walking and standing bring it back at the game's recovery rate. Out of breath: no sprint, then no run | `Flee.canSprint` (left for exactly this) |
| Sprinting | how fast they run | the game's run speed share on the body, if a body will take it. Not proven: see below | `Body.setPace` |

Breath is not saved. It lives in the session state like pace does, and a rebuilt body starts fresh.

Fitness also slows tiredness (the game's "sleepy" share), in stage 8.

Every other skill has no effect yet, and the plan says so openly. To avoid "Cooking 4 that means nothing", the test window marks each skill **in use** or **waiting**.

## Traits

### The lists

Read once when a world starts, with the skills: every trait and every profession the game knows, mod ones included. For each trait we keep its id, name, cost, what it can't go with, what it grants and what it boosts. Console line: `97 traits and 20 professions found (3 from mods)`, with whatever the real counts are.

### Who a survivor is: a profession, then traits bought with points

Done once, when the survivor is made. The same sum as character creation:

1. **A profession**, from the game's list. Which ones are common is one table (`Traits.COMMON`: most people are not surgeons). It sets the points to start with, the traits that come free with it, and its skill boosts.
2. **Points** = the profession's points + the world's free points setting. The "bad traits give back less" setting is followed too.
3. **Buy traits.** Draw from the game's list at random. A good trait spends points, a bad one gives points back. A trait that can't go with one they have is skipped. Stop when a few draws in a row fit nowhere, and never end below 0.
4. **Skills from it all**: each boost from the profession and the traits becomes starting levels and a faster learning rate in that skill, exactly as for a player. Fitness and Strength start at 5 before traits move them.

So how many traits a survivor has falls out of the points, as it does for you: someone who took two heavy flaws can afford more strengths. With 97 traits and their costs there are a great many different people.

One hook, `Traits.weight(trait)`, says how likely each trait is to be drawn. Baseline: all the same.

Saved: `rec.prof` (the profession's id) and `rec.tr` (a short list of trait ids). Nothing else.

### Traits that change by themselves

As in the game: when Strength or Fitness changes level, the traits tied to it are swapped (Weak, Feeble, Stout, Strong; Unfit, Out of Shape, Fit, Athletic). It runs on a level-up only.

### What a trait does

Two ways, both through doors that exist:

- **It changes a number.** Graceful makes footsteps quieter, Keen Hearing lengthens hearing, Cowardly makes panic rise faster, Hearty Appetite makes hunger rise faster. One line in the hook for that number, using the game's own figure.
- **It changes a choice.** A few traits are about what a person decides: a Pacifist avoids a fight, a Smoker wants cigarettes. Those go in as scores in the goal picker (`survival-plan.md`) when it exists.

Asking is free: `Traits.has(rec, id)` is a table read.

A trait gets its effect when the system it touches exists, the same as skills. Until then it is held, shown, and marked **waiting**.

**A trait from a mod**: it is in the list, it can be drawn, it costs its points, it shows by its name, and its skill boosts work, because all of that is data. What it does beyond that lives in that mod's own code, written for a player, and we can't read it. An add-on can tell us (`Traits.effect(id, hook, fn)`); otherwise it stays **waiting**.

## Needs

A need is a number about a survivor's state. All of them work the same way, and none is counted up on a timer.

| Need | Scale | Rises | Falls | Saved |
| --- | --- | --- | --- | --- |
| Hunger | 0 to 100 | with game time, at a player's rate | eating | yes |
| Thirst | 0 to 100 | with game time, at a player's rate | drinking | yes |
| Tiredness | 0 to 100 | while awake | sleeping | yes |
| Breath | 100 down to 0 | falls while running and sprinting | walking and standing | no |
| Panic | 0 to 100 | zombies they know of, more and closer | feeling safe | no |

- **The slow three** (hunger, thirst, tiredness) are written down as "it was 20 at 9:00" and worked out from the time gone by only when asked. Once a game minute, one compare per survivor: "has a line been crossed?" This is the part of `survival-plan.md` that moves here, unchanged except that the lines are the game's four.
- **The fast two** (breath, panic) change in seconds, so they are moved on the once-a-second pass a survivor with a body already gets. A survivor with no body has full breath and no panic.
- Each need has one hook for its rate (`Needs.rate(rec, which)`), and that is where traits and skills plug in: Hearty Appetite, Fitness, Cowardly.
- Nothing in this module makes a survivor eat, drink or sleep. Until survival is built, hunger, thirst and tiredness rise to the top and stay there, with nothing bad happening. They are there to be read.

## Moodles

A moodle is a level from 0 to 4 read off one need, the same list and the same lines as a player's. It is never stored: it is worked out only when the need crosses a line.

- `Moods.level(rec, kind)`: 0 to 4. A table read.
- When a level changes: one console line in the game's own words (`Maria is Very Hungry`), and whoever asked to be told is told. This is the "news" the goal picker in `survival-plan.md` thinks on.
- The lines are our own table of the game's numbers (`Moods.LINES`), by moodle id. An add-on can add lines for a moodle of its own.

Which moodles are live depends on which needs exist:

| Moodle | The need behind it | Live with |
| --- | --- | --- |
| Endurance | breath | this plan, stage 6 |
| Panic | panic | this plan, stage 7 |
| Hungry, Thirst, Tired | hunger, thirst, tiredness | this plan, stage 8 |
| Has a Cold | a cold, driving the coughs and sneezes already built | later (weather, illness) |
| Heavy Load | what they carry against Strength | survival (carrying) |
| Pain, Injured, Bleeding | wounds | fighting |
| Wet, the cold and heat ones | weather | later |
| Stress, Bored, Unhappy, Angry | mood | talk and groups |

### Panic

A player panics at the sight of zombies, more with more of them and the closer they are, less if Brave or Desensitized, more if Cowardly. Panic falls again when the danger is gone.

A survivor gets the same number. It rises from the zombies they **already know about** (the list `HN_Flee` keeps: no new looking), and falls when they feel safe.

Then the reactions read it. Today a survivor leaves at 7 tiles and picks a pace by distance alone. With panic:

- Calm (level 0 or 1): as today.
- Panicked (level 2 and up): leaves sooner, runs sooner, takes longer to feel safe.
- Brave people stay near level 0 with one zombie about. Cowardly people reach level 3 fast.

This is the first place "traits decide how they act" shows in play, and it needs no rule per trait: the trait moves panic, panic moves the behaviour. The exact rise and fall follow the game's own sum, to be read from the jar in that stage.

## How often things run (call rates)

| What | How often | Why that often | Cost |
| --- | --- | --- | --- |
| Reading the skill list | once per world load | the list can't change in play | about 4 calls per skill |
| A skill's XP costs | once per skill per session, when first used | most skills are never used in a session | 10 calls |
| "What level?" and "what share?" | whenever anything asks | it is how every system reads skills | a table read, no game calls |
| XP for moving | inside the footstep check, every 2 s per moving survivor with a body | that check already knows the pace | 1 or 2 adds and a compare |
| XP for creeping near zombies | the same check, only while creeping | needs "is a zombie near that hasn't noticed" | plain math over the zombie scan already made |
| Level up | when XP passes a level | rare | one console line, a few table writes |
| Breath | the once-a-second pass each survivor already gets | sprint limits are felt in seconds | one add and a compare |
| Reading the trait and profession lists | once per world load | they can't change in play | about 6 calls per trait |
| Picking a profession and traits | once per survivor, ever | it is who they are | math and table reads |
| "Has this trait?" and "what moodle level?" | whenever anything asks | it is how every system reads them | a table read, no game calls |
| Hunger, thirst, tiredness: "has a line been crossed?" | once a game minute, every survivor | they change slowly; a minute is finer than anyone can see | one compare per survivor; the math only when a line is crossed |
| Panic | the once-a-second pass each survivor with a body already gets | fear is felt in seconds | math on the zombies they already know of |
| A moodle changing level | when the need behind it crosses a line | nothing changes in between | one console line, a few table writes |
| Saving | on change only | the record is the save | one number per skill they have XP in, a profession, a few trait names, three needs |

Nothing runs every frame. Nothing new loops over zombies, squares or items.

## Stages

Each is small, ends with something to see in game, and gets its own version, tests and lesson.

### Stage 1: every skill, in the record

**Built in v0.1.56** (`HN_Skills.lua`). Read from the jar while building it: `getTotalXpForLevel(n)` is the sum of the costs of levels 1 to n, so level n is reached at exactly that total; the player's own XP code caps at `getTotalXpForLevel(10)` and levels up at `getTotalXpForLevel(level + 1)`. A skill added by a mod is marked by the game (`isCustom()`), which is how the console line counts "from mods". Still to see in game: that a mod's skill is in the list at world start, and that our Carpentry costs match the player's skills window.

The list read from the game, XP per skill in the record, levels from the game's own costs, the two doors (`Skills.level`, `Skills.add`), level-up lines. No gains and no effects yet.

**Test in game:** load a world. Console: `41 skills found`, and with a mod that adds a skill, one more, named. Open the test window (K): "Skills" lists every skill for the nearest survivor, in your game's language. Press "+1 level" on Carpentry: `<name> is now Carpentry 1`. Save, reload: still 1.

### Stage 2: who they are

The trait and profession lists read from the game. A profession and traits bought with points at spawn, with the starting levels and learning rates that follow.

**Built in v0.1.58** (`HN_Traits.lua`), with Joe's calls 1, 2 and 6 and his personality call (below). Read from the jar while building it: the game's own starting-skill rule (`IsoGameCharacter.applyTraits`): Fitness and Strength 5, add every boost from the profession and every trait, keep it between 0 and 10, set XP to that level's total; the knack saved for later learning speed is the level, at most 3. A trait or profession's id prints as its registry name (`base:Brave`); one not starting `base:` is a mod's. Still to see in game: the real counts in the console line, and that mod traits show with a name other than `base:`.

**Test in game:** console: the traits and professions line. Spawn five survivors: the window shows five different people, each with a profession, their traits, the points sum (`8 + 0 free - 6 spent = 2 left`) and the skills that came from them. Change the world's free points and spawn again: more or fewer traits. Reload: the same people.

### Stage 3: getting better by doing

**Built in v0.1.62** (`HN_Learn.lua`, `Skills.gain` and `Skills.learn` in `HN_Skills.lua`, `Traits.follow`), with Joe's call 3: exactly a player's rate. Read from the 42.23 jar and the game's Lua while building it:
- Running (`XpUpdate.onPlayerMove`, `IsoPlayer.isRandXp`): 1 in 20 a REAL second for 1 XP in Fitness and in Sprinting; we add the average, 0.05 a real second. On fast-forward a player gains no faster, and neither do survivors.
- Sneaking (`IsoZombie.spottedNew`): per zombie that could not see a sneaking, moving player, 1 in 1100 per tick scaled to game time: 48/1100 = 0.0436 XP a game second per zombie, in Sneak and in Lightfoot. Ours: zombies within 15 tiles on their floor not following them, 4 at most.
- Learning speed (`IsoGameCharacter$XP.AddXP`): knack none x0.25, 1 x1 (Sprinting x1.25), 2 x1.33, 3 x1.66; Sprinting, Fitness, Strength never slowed; Fitness, Strength never sped up; Fast Learner x1.3, Slow Learner x0.7, Pacifist x0.75 on weapons and Aiming, Crafty x1.3 on Crafting; then `SandboxVars.MultiplierConfig.Global` if `GlobalToggle`, else the skill's own entry. This settles "the name the world's XP setting is read by".
- The traits that follow Fitness and Strength (`XpUpdate.levelPerk`): 0-1, 2-4, 6-8, 9-10. The game also runs it on a new character's starting levels, so a fitness instructor with Fitness 9 starts Athletic.
- Left out until the thing exists: breath ("not out of breath" always holds), sleep (no XP while asleep), skill books, the protein bonus.

XP for Fitness, Sprinting, Sneaking and Lightfooted from running and creeping, by the game's own rules. Fast Learner and Slow Learner. Traits that follow Fitness and Strength. A debug switch "XP x100" so a level can be seen in a minute.

**Test in game:** switch on "XP x100". Put a zombie near a survivor so they run: `<name> is now Sprinting 1`. Put one behind a wall so they creep away: Sneaking and Lightfooted go up. A one-click self-test covers the rules.

### Stage 4: quiet feet and sneaking matter

**Built in v0.1.64**, with Joe's call 5: the game's chance roll. Read from the 42.23 jar while building it:
- Footsteps (`IsoGameCharacter.DoFootstepSound`): radius = volume x 1.4 x Graceful 0.6 x Clumsy 1.2 x Lightfooted (0 0.99, 1 0.9, 2 0.79, 3 0.71, 4 0.65, 5 0.59, 6 0.52, 7 0.45, 8 0.37, 9 0.3, 10 0.2) x (2 - Nimble share) x (sneaking: the Sneaking share) x 10, rounded up, at least 1 when sneaking, half indoors. Ours: `Sound.stepShare` on the old level-0 distances.
- Spotting (`IsoZombie.spottedNew`): see the header of `HN_Chase.lua` and `pathfinding-sight.md` 5.1. The Sneaking share is 0.95 at 0 to 0.4 at 10, then x1.2 (the plan's table left out the x1.2).
- What changed in play: a zombie with its back to a survivor no longer notices them by sight within 3 tiles (the game has no such rule); hearing still works.
- Not built: low cover, hats, the roll that sends a sneaking footstep's noise only on some steps.

Lightfooted, Graceful and Clumsy scale footstep noise. Sneaking, Inconspicuous and Conspicuous scale how well zombies see them.

**Test in game:** set Lightfooted to 10. The console line reads `makes noise (walk, 1 tile)` where it read 7, and the noise test's zombies don't come. Give a survivor Clumsy: louder. Set Sneaking to 10: a zombie that noticed a creeping survivor at 15 tiles now needs 6.

### Stage 5: ears and eyes

**Built in v0.1.65.** Read from the 42.23 jar while building it:
- Hearing: Deaf hears nothing (the game gives a deaf player no sound listener). Hard of Hearing hears a sound as if 4.5 times as far (`getHearDistanceModifier`), so 1/4.5 as far: `Sound.ears`, in `Sound.dull`. Keen Hearing doesn't change how far a noise carries; it widens what is sensed close by from any side (`getDetectionRange`: 3.5 tiles, Keen +3, Hard -1, Deaf 2): `Flee.feltRange`, which replaces our old fixed 3 tiles.
- Sight: Eagle Eyed and Night Vision widen the view cone by 36 degrees, Eagle Eyed times daylight, Night Vision times darkness (`LightingJNI.calculateVisionCone`). Night Vision keeps the dark a player sees in at 0.2 at least (`RenderSettings`). Ours: `Sense.setEyes`.
- Waiting: Short Sighted (its sight effect is in the game's native lighting code, which a mod can't read; its aiming effect comes with fighting) and Eagle Eyed's aiming bonus.

Keen Hearing, Hard of Hearing and Deaf on what survivors hear. Eagle Eyed, Short Sighted and Night Vision on what they see.

**Test in game:** the hearing self-test with a Deaf survivor: they hear nothing and turn to nothing. With Keen Hearing: the same growl is heard from further. At night, a Night Vision survivor sees a zombie a normal one misses.

### Stage 6: breath, fitness and speed

**Built in v0.1.70** (`HN_Breath.lua`, read by `Flee.maxPace`). Joe's call 4, 2026-12-19: yes, like a player, Fitness decides how long. Read from the 42.23 jar (`IsoPlayer.updateEndurance`, `getPacingMod`, `getPathSpeed`, `IsoGameCharacter.getRecoveryMod`, `defines.lua`):
- Per frame x `getMultiplier()` (48 a second at x1): running 0.000052, sprinting 0.000455, x the build (1.4; Overweight 2.9; Athletic 0.8) x 2.3 x the Fitness pace (0.9 at Fitness 0 down to 0.43 at 10) x 0.5 x the lungs (0.7; Asthmatic 1). Fresh to High Exertion by sprinting: 23 s at Fitness 0, 34 s at 5, 47 s at 10.
- Back up standing still: 0.000031 x Endurance Regen (Very Fast 1.8 .. Very Slow 0.4) x the Fitness recovery (0.7 at 0, 1.2 at 5, 1.6 at 10; Obese x0.4, Overweight x0.7, Very Underweight x0.7, Emaciated x0.3) x (1 - tiredness x 0.85). Walking: a quarter of that x (1 - tiredness), but from High Exertion walking costs 0.000052 / 7 a frame.
- The Endurance moodle: under 0.75, 0.5, 0.25, 0.1. A player slows (x0.95, 0.9, 0.8, 0.6). A survivor's body moves by its animation, so the stand-in is the pace: no sprint from High Exertion, a walk from Excessive Exertion. Setting the body's speed is still not proven.
- Left out: Heavy Load, body heat, sitting, food. Tiredness still uses full breath for its own rate (stage 8): breath changes in seconds, tiredness is worked out from the time.

The moodle part, with its first need: breath, the Endurance moodle, the sprint and run limit, recovery, and the traits that change them. Run speed by Sprinting, if a body can be made to take it.

**Test in game:** Fitness 0: a fleeing survivor sprints a few seconds, drops to a run, then a walk: `<name> is Out of Breath`. Fitness 10: they keep going far longer. Stand still: breath comes back.

### Stage 7: panic

**Built in v0.1.69** (`HN_Panic.lua`, read by `Flee.update`). Read from the 42.23 jar (`BodyDamage.UpdatePanicState`, `IncreasePanic`, `ReducePanic`, `IsoGameCharacter.updateInternal`):
- Panic rises only when the number of zombies in view goes up: +7 for each new one (`panicIncreaseValue`), x2 Cowardly, x0.3 Brave (both multiply). Desensitized: always 0.
- Every other moment it falls 0.06 a frame at 30 frames a second (1.8 a second), plus as much again per month survived, at most 5 months.
- Agoraphobic not in a room: +0.5 a frame (15 a second). Claustrophobic in a room under 70 tiles: +0.6 x (1 - size/70) a frame. Hemophobic (bleeding), cars and pills wait for the systems they need.
- So with the game's sum one zombie makes a player Nervous for under a second, five at once make them Alarmed for a few seconds, and Cowardly people get there with three.
- Nerve (v0.1.73, Joe's call 2026-12-19): the rise is also times (1.5 - nerve / 100), the hidden number rolled at birth. Nerve 50 is the game's sum; 0 panics x1.5, 100 x0.5. So two people with the same traits react differently.
- Ours: "zombies in view" is the zombies they know of within 10 tiles; months survived count from the day they appeared. From Alarmed up they leave at 1.5 times the distance, run and sprint at 4/3 of it, and need 20 s, not 10, to feel safe. These three numbers are a first guess, for Joe to tune.

The panic number, the Panic moodle, Brave, Cowardly and the other fear traits, and the reactions reading it.

**Test in game:** two survivors side by side, one Brave, one Cowardly, one zombie at 10 tiles. The Cowardly one's line reads `is Panicked` and they run; the Brave one walks off later. With five zombies both run.

### Stage 8: hunger, thirst and tiredness

**Built in v0.1.68** (`HN_Needs.lua`, `HN_Moods.lua`). Read from the 42.23 jar and `defines.lua` while building it:
- Per game second a player's need grows by exactly the `ZomboidGlobals` rate (the frame step is rate x `getMultiplier()` x `getDeltaMinutesPerDay()`, and those two make one game second whatever the day length), times the world's Stats Decrease (Very Fast 2, Fast 1.6, Normal 1, Slow 0.8, Very Slow 0.65).
- Hunger: 0.0000096 a second times the appetite, which is (1 - hunger), x1.5 Hearty Appetite, x0.75 Light Eater. So hunger slows as it fills and is worked out as 1 - (1 - h) e^(-kt). Peckish after 4.7 game hours, Hungry 8.3, Very Hungry 17.3, Starving 34.8.
- Thirst: 0.000008 a second, x2 High Thirst, x0.5 Low Thirst. Slightly Thirsty after 4.2 hours.
- Tiredness: 0.0000345 a second times (1 - breath, never under 0.3), x0.7 Needs Less Sleep, x1.3 Needs More Sleep. With full breath, Drowsy after 16.1 hours awake.
- The moodle lines (`MoodleStat`): as in "What we learned first". The names come from `getText("Moodles_Hungry_lvl2")`, with the English words kept as a fallback.
- Left out until survivors have them: running (hunger a third, thirst x1.2), sitting, body heat, being well fed, sleep. Insomniac and Night Owl change sleep, so they wait for sleep.
- Start: 0, like a new player. Each survivor keeps the game minute their next moodle line is reached; once a game minute, one compare each.

The three slow needs as numbers in the record, worked out from the time gone by, their moodles at the game's four levels, and the eating, drinking and sleeping traits on their rates. Survivors with and without a body. Nothing acts on them yet: that is survival.

**Test in game:** spawn a survivor, fast-forward 4 game hours. Console: `<name> is Thirsty`, later `is Peckish`. The window shows the three numbers and their moodles, with "Make hungry", "Make thirsty", "Make tired". A Hearty Appetite survivor gets there first. Save, reload: same numbers. Walk far away and back: they went on rising.

### Stage 9: self-test, review, and the guide for later systems

**Done in v0.1.70 and v0.1.71:** "Run all checks" in the test window runs every self-test (skills learning, ears and eyes, needs, panic, breath, and the older sight, zombie and hearing ones) and prints one list. The guide is the section "Guide for later systems" below. The read-through was done by a second reader on the new needs, panic, breath and checks files. It found and v0.1.71 fixed: winded walking cost 5 to 40 times too much at fast-forward (the game's one per-frame sum not scaled by speed); a sprint set when no flee spot was found was kept for every later walk; breath and panic lost time at fast-forward on slow PCs (their gap caps, now 15 s); a stuck "Run all checks" could block the button until reload (now dropped after 5 minutes); the panic self-test's scratch copies told listeners; a wrong need name from the console switched the buttons off. Kept on purpose: tiredness uses full breath for its rate.

A one-click self-test for the module, a read-through as a stranger, and a short guide: for survival, building and fighting, which skill, trait, need and moodle to ask for and which game number to read.

### Later, with other systems

- Acting on needs (food, water, sleep, home, the goal picker): `survival-plan.md`, next.
- XP from crafting, building, fighting, cooking, foraging: each as its system arrives.
- The traits, needs and moodles for weight, wounds, weather, illness and mood: each as its system arrives.
- Books, and teaching between people.
- Fitness and Strength fading in the idle.
- Skills on paper for far survivors.
- Showing all this to the player: an info window with the game's own trait and moodle icons, and in talk ("she was a carpenter").
- Jobs and group roles that look at who is best at what.

## Guide for later systems (stage 9, v0.1.70)

For whoever builds survival, building, fighting, talk or groups. Everything below is a table read or plain math unless it says otherwise, so it can be asked as often as needed. Never store skill levels, moodle levels, panic or breath elsewhere: ask.

**Who they are** (`HN_Traits.lua`)
- `Traits.has(rec, "base:brave")`: does this survivor have a trait. Ids are the game's, lower case.
- `Traits.personality(rec, "nerve")`: 0 to 100 (nerve, caution, kindness, trust, temper, ambition). Nothing reads these yet; panic (nerve, caution), fighting (temper), talk and trading (kindness, trust) and groups (ambition) should.
- `rec.prof`, `Traits.profName(rec)`: the job.

**Skills** (`HN_Skills.lua`)
- `Skills.level(rec, "Woodwork")`: 0 to 10. The game's skill ids.
- `Skills.gain(rec, id, xp, why)`: XP the way a player gets it (knack, Fast and Slow Learner, Pacifist, Crafty and the world's XP setting all apply). Use this one, not `Skills.add`, for anything a survivor does. Fitness and Strength gains move their traits by themselves (`Traits.follow`).
- `Skills.listen(fn)`: `fn(rec, id, new, old)` on every level up.

**Needs** (`HN_Needs.lua`), saved, for survivors with or without a body
- `Needs.value(rec, "hunger" | "thirst" | "fatigue", Needs.now())`: 0 to 1, the game's scale. `Needs.now()` is one game call; read it once per decision.
- `Needs.level(rec, kind)`: the Hungry, Thirst or Tired moodle, 0 to 4.
- Eating, drinking, sleeping: `Needs.set(rec, kind, newValue)`. A food item's own hunger change is on the same 0 to 1 scale (`Food:getHungChange()` is negative: add it).
- Sleep (v0.1.107): `Needs.sleep(rec, bed, now)` and `Needs.wake(rec, now)`; `Needs.asleep(rec)`. While asleep the three follow a sleeping player (42.23 `IsoPlayer.updateStats_Sleeping`): tiredness falls 0.7 / 5 a game hour to 0.3, then 0.3 / 7 (Needs Less Sleep, Needs More Sleep, Insomniac, Night Owl and the bed, `Needs.BED`, change it); hunger and thirst rise at `HungerIncreaseWhileAsleep` and `ThirstSleepingIncrease`, about a tenth and an eighth of awake. `Needs.minutesDown` says when tiredness falls past a line. The game's delay before sleep starts is left out.
- `Moods.listen(fn)`: `fn(rec, "Hungry", level, old)` whenever a moodle changes. This is the news the goal picker in `survival-plan.md` should wake on, instead of polling.

**Panic** (`HN_Panic.lua`), session only, survivors with a body
- `Panic.level(st)` 0 to 4, `Panic.scared(st)` (Alarmed or worse), `st.panic` 0 to 100. `st = RT.walkState(rec.id)`.
- New fears go in `Panic.update` as one more `p = p + ...`: the game's figure for that fear, if it has one.

**Breath** (`HN_Breath.lua`), session only, survivors with a body
- `Breath.get(st)` 1 to 0, `Breath.maxPace(st)` (2 sprint, 1 run, 0 walk). Anything that makes a survivor run must ask `Flee.maxPace(body, rec, st)` first.
- Fighting: a swing costs breath in the game too; add it in `Breath` from the game's numbers, not in the fighting code.
- Carrying: the game's Heavy Load moodle multiplies the cost (1.5, 1.9, 2.3, 2.8); `Breath.drain` is the one hook.

**Testing what you add**
- Each module has a one-click self-test returning lines with a last line "XXX TEST: n of m OK". Add yours to `Checks.STAGES` and `quick` in `HN_Checks.lua`, and "Run all checks" lists it.
- Harness sections 25 to 35 in `tests/test_bootstrap1.lua` show how each part is faked.

## Handover: what whoever builds this needs to know

Written so a new session, or another model, can pick this up with no memory of the chat it came from.

**Read first, in this order:** `CLAUDE.md` (the rules: call rates, commits, short reports, lessons), `KAHLUA-LUA51.md`, this file, `pathfinding-sight.md`, then the header comment of `HN_Runtime.lua`, `HN_Store.lua`, `HN_Sound.lua` and `HN_Flee.lua`. All mod code is in `Contents/mods/HumanNature/common/media/lua/shared/HumanNature/` (the test window is in `client/HumanNature/HN_TestWindow.lua`).

**Don't start before:** Joe has said OK to stage 1. His open calls (last section) are his: ask, don't pick. Stage 1 needs none of them. Stage 2 needs calls 1, 2 and 6; stage 3 call 3; stage 4 call 5; stage 6 call 4.

**How the mod is put together (what new code must fit into):**

- A survivor is a record in one saved table (`Store.records()`, `rec`). The body is a zombie object that is removed and rebuilt often; nothing is ever stored on it. Session-only state is `st = RT.walkState(id)`.
- Everything runs from `HN_Runtime.lua`: a brain pass every 15 frames, and `watchdog(now)` once a game second, which calls each module for each survivor with a body, each call wrapped in `HN.tryOnce(id, fn, ...)` (first error: one log line, that call off for the session).
- All timers read `HN.now()` (game-time ms). Needs use the world clock instead (`getGameTime():getWorldAgeHours()`, in whole minutes), because they follow the day length.
- Start-up order is in `onGameStart` in `HN_Runtime.lua`. Reading the game's lists goes there, after `HN.readSettings()`.
- New bodies are set up in `RT.buildBodyTimed` (where `Sense.reset`, `Flee.reset`, `Sound.reset` are called). New survivors are made in `RT.spawnNear`.
- Debug commands hang off the `HumanNature` table at the bottom of `HN_Runtime.lua`, and the test window lists buttons that call them.

**New files this plan expects:** `HN_Skills.lua` (stage 1), `HN_Traits.lua` (stage 2), `HN_Needs.lua` and `HN_Moods.lua` (stages 6 to 8). Each starts with a header comment that states its call rates and the game facts it leans on, like the existing files.

**Stage 1, concretely:**

1. `Skills.readList()` at game start: walk `PerkFactory.PerkList` (`:size()`, `:get(i)`), keep entries whose `getParent() ~= Perks.None`; per skill keep `getId()`, `getName()`, the parent's id, `isPassiv()`, and the perk object. Log the count. The game's own loop to mirror is in `media/lua/client/XpSystem/ISUI/ISCharacterInfo.lua`, `loadPerk`.
2. Level costs: on first use of a skill, read `perk:getTotalXpForLevel(n)` for n = 1 to 10 into a Lua table. Check in game what `n` means (the first level's total, or level 0) before trusting it: print the ten values for Carpentry and compare with the player's skills window.
3. `rec.sk[id]` holds XP. `Skills.level(rec, id)` reads a session cache (`levels[rec.id][id]`), filled on first ask and on every gain. `Skills.add(rec, id, xp, why)` adds (no scaling yet in stage 1: scaling comes with stage 2's knacks), caps at the level 10 total, compares with the next level, logs `<name> is now <skill name> <level>`.
4. Debug: `HumanNature.skills()` lists the nearest survivor's skills; `HumanNature.skillUp(id)` adds exactly one level. Test window: a "Skills" list and "+1 level" for the picked skill.
5. Harness tests: a new section 25 in `tests/test_bootstrap1.lua`, with a fake `PerkFactory`, `Perks` and perk objects (the harness's `H.java`). Cover: group headings skipped; a perk added "by a mod" shows up; XP to level at each boundary; cap at 10; a skill id in the record that is no longer in the list is kept and ignored; save and reload keep XP. A new test must fail against the old code first (see `KAHLUA-LUA51.md`, section 10).
6. Then: bump `HN.VERSION` in `HN_Core.lua` (read it again right before: other sessions edit this folder), `luac5.1 -p` every Lua file, both test files green, a lesson in `LESSONS.md`, one local commit written like a patch note. No push without Joe's OK.

**Game facts in this plan and how sure they are:**

- Read from the 42.23 jar or the game's Lua, and safe to build on: every method name in "What we learned first"; the level tables; the XP rules; the moodle lines; the trait point sum.
- Not yet tried in the running game: everything under "Not yet proven". Each stage reads or tests its own before building on it.
- Never guess a method. Check it in the jar: `javap -cp "C:\Steam\steamapps\common\ProjectZomboid\projectzomboid.jar" -p -c <class>`. A field is not callable from Lua; a static field of an exposed class is (the game's own Lua uses `PerkFactory.PerkList`).
- One trap already met: searching unpacked class files that had only partly unpacked. Search the jar itself and count what you searched.

## Not yet proven (to be tried in game, in the stage named)

- Stage 1: that a skill added by a mod shows in the list at `OnGameStart` with its id and name.
- Stage 1: the name the world's XP setting is read by.
- Stage 2: the trait draw on a world with many trait mods: that every drawn set is one the game's own creation screen would allow. (v0.1.72: the who-they-are self-test in "Run all checks" draws 100 people from the game's own lists, mods included, and checks exactly this.)
- Stage 2: reading a profession's boosts from Lua. The list and `getXpBoosts()` exist; the answer is a Java map, and how to walk it from Lua has to be tried.
- Stage 2 or later: copying a survivor's levels onto their body when it is built (`setPerkLevelDebug` exists on every character), so the game's own code and other mods that ask a character for a skill get the right answer. Not needed by us; worth it only if it is cheap and safe.
- Stage 4: that scaling a zombie's sight range is a fair stand-in for the game's chance roll.
- Stage 5 and 7: the exact figures the game uses for each hearing, sight and fear trait. The places are found; the numbers are read in that stage.
- Stage 7: the game's own sum for panic rising and falling. (Read in v0.1.69; see stage 7.)
- Stage 8: the game's exact rates for hunger, thirst and tiredness, and the figure for each eating and sleeping trait. (Read in v0.1.68; see stage 8.)
- Stage 8: how often the game's once-a-minute event fires while the player sleeps.
- Stage 9: showing the game's own words for a moodle level ("Very Hungry") from Lua.
- Stage 6 (v0.1.70 uses the pace instead): that a body's speed can be changed. `setSpeedMod` exists, but a zombie body moves by its animation. If it can't, Sprinting sets how long a sprint can be held instead.

## Joe's calls, decided 2026-12-18 (stage 2)

1. **A profession for everyone, from the game's list**, with a table of how common each is (`Traits.COMMON`; unemployed most, smith least; a mod's profession gets a middle value). It sets the trait points, as it does for a player.
2. **As random as possible** (Joe, after the first game test, v0.1.59; it replaces "mostly ordinary people, big traits rarer"). Every trait is as likely as any other (`Traits.weight` is 1, kept as a hook). A good trait is drawn from all of them; one the points don't cover is a miss, and three misses in a row end the buying. In v0.1.58 only affordable traits were drawn, so the last point always went on the one 1-point trait: Speed Demon was on 4 people in 5. With the game's real costs (3000 simulated people, 15 free points) the most common trait is now on about 8 in 100; an unemployed survivor with no free points has about 2 traits, more with more free points.
   - **A soft lean to the job** (Joe, v0.1.60: "traits should follow a soft pattern on the profession"). A trait that boosts a skill the job boosts is 3 times as likely (`Traits.LEAN`); one that lowers such a skill a third as likely. Read from the game's boost lists, so mod jobs and traits lean too. A short hand list (`Traits.JOB_LEAN`) covers traits with no skill to read: Brave more and Cowardly less for police, fire, security, veterans and rangers; Hemophobic rare for doctors and nurses; Inconspicuous for burglars. Nothing is ruled out. With the game's data and 15 free points: police Brave 5 to 11 in 100, carpenters Handy 4 to 9, fitness instructors Fit 4 to 8.
   - **When they stop buying** (Joe, v0.1.61: "randomized but slightly weighted to at least half"). Before each good trait there is a chance they stop: 2 in 100 until half the points they have to spend are spent, 10 in 100 after. With the game's data and 15 free points, 95 in 100 spend at least half (was 78) and 4 in 100 leave 10 or more unspent (was 17).
6. **Traits from mods** can be drawn, cost their points and give their skill boosts. What else they do stays off unless an add-on tells us.
7. **Personality** (new, Joe: "even if 2 people have the same trait list, they should still have different personalities"). Six hidden numbers, 0 to 100, rolled at birth so most people sit near 50, and saved: nerve, caution, kindness, trust, temper, ambition. A few traits lean them (`Traits.NUDGE`: Brave +20 nerve, Cowardly -20, Pacifist calmer and kinder, Brawler hotter). Nothing reads them yet: panic (nerve, caution), fighting (temper), talk and trading (kindness, trust) and groups (ambition) will, through `Traits.personality(rec, what)`. Shown in the test window.

## Joe's calls (open)

Each pick follows the rule above: what a player gets.
3. **How fast they learn.** My pick: exactly a player's rate, following the world's XP setting.
4. **A sprint limit now.** Decided 2026-12-19: yes, like a player, Fitness decides how long (built in v0.1.70).
5. **Zombies spotting sneakers.** A player is spotted by a chance roll. Ours is yes-or-no by range today, and you set the roll aside until skills existed. My pick: bring the game's roll in at stage 4.
