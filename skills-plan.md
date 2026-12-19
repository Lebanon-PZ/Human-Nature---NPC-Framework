# Skills plan: what survivors are good at, and how they get better

Written 2026-12-18 for Human Nature v0.1.55. Design only, nothing built.

Order of work (Joe, 2026-12-18): **skills, then survival** (`survival-plan.md`, written, on hold), **then base building, then fighting**.

Joe's calls this plan is built on (2026-12-18):

- Survivors have **every skill the player has**. If a mod adds a skill, survivors get it too.
- Skills that come from things survivors **already do** (sneaking, quiet feet, running) go up **now**, as they do them.
- Skills for crafting, building and the like go up later, from actually doing those things, when those systems exist. The way in is built now.
- **Survivors are to be as much like players as they can be.**

## The rule: same as a player

Wherever the game has a rule for a player, a survivor follows the same rule with the same numbers: the same skills, the same XP cost per level, the same things that give XP and at the same speed, the same effect per level, the same professions and traits behind them.

A survivor's body is a zombie body, and some things a player's body does it can't. Where that is so, this plan says so and names the nearest stand-in. Today there are four:

| A player | A survivor | Why |
| --- | --- | --- |
| XP by a dice roll each second | the average of those rolls, added every 2 s | same speed over time, nothing to roll, rides on a check that already runs |
| A zombie rolls a chance to spot them | see Joe's call 4: the same roll, or yes-or-no at a shorter range | our zombies decide by range and line today |
| The game's endurance stat | our own breath number, same idea, the game's rates | a zombie body's endurance is not run by the game |
| Run speed set by the game from Sprinting | set by us on the body, if it will take it | a zombie body moves by its animation |

## In very simple words

1. When a world starts we ask the game for its list of skills. We keep no list of our own. Carpentry, Aiming, a skill from some mod: all of them come in the same way.
2. A survivor's record holds **XP** for each skill they have any in. Nothing else. The level is worked out from the XP with the game's own "how much XP is level 3" numbers, so a survivor's Carpentry 3 is the same thing as yours.
3. There is one door for getting better: "this survivor did this, give them this much XP in that skill". Everything uses it: running today, hammering a plank later.
4. There is one door for using a skill: "what level is she in this?" It is a table read, so anything can ask as often as it likes.
5. What a level **does** is taken from the game's own numbers wherever a survivor does what a player does: level 5 quiet feet makes a survivor's footsteps carry 59% as far, exactly as for you.
6. Skills survivors can use today get their effect today: **Sneaking, Lightfooted, Sprinting, Fitness**. The others are stored, shown, and waiting for the system that needs them.
7. Nothing new runs on a timer. XP rides on checks that already run.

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

## What is saved

In the survivor's record:

| Field | Meaning |
| --- | --- |
| `rec.sk` | XP per skill, by the skill's id: `{ Sneak = 212.5, Woodwork = 40 }`. A skill with no XP has no entry |
| `rec.kn` | what they have a knack for, by id: 1, 2 or 3. Empty for most skills |

That is all. For most survivors: a handful of numbers.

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

Fitness also feeds survival later: it is the "sleepy" share on the tiredness rate in `survival-plan.md`.

Every other skill has no effect yet, and the plan says so openly. To avoid "Cooking 4 that means nothing", the test window marks each skill **in use** or **waiting**.

## Who they are when they appear (needs Joe's call)

A player picks a profession and traits, and those give starting levels and a faster rate in the same skills. My pick: a survivor gets the same.

- The game lists its professions (`CharacterProfessionDefinition.getProfessions()`), and each says what it boosts (`getXpBoosts()`): a carpenter is Carpentry +3. Traits are listed the same way (`CharacterTraitDefinition.getTraits()`). A profession or trait from a mod is in those lists too.
- When a survivor is made they get one profession, picked once. Its boosts become their starting levels and their knacks, exactly as for a player: +3 means level 3 to start and the fastest learning rate.
- Fitness and Strength start at 5, as a new player's do, before any trait moves them.
- Everything else is 0.
- Which professions are common is one table (`Skills.BACKGROUNDS`: most people are not veterans or surgeons). A mode like Aftermath can swap it for its own.
- Traits as a system (brave, nervous, smoker) are their own later step. This plan only takes the skill side of them.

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
| Saving | on change only | the record is the save | one number per skill they have XP in |

Nothing runs every frame. Nothing new loops over zombies, squares or items.

## Stages

Each is small, ends with something to see in game, and gets its own version, tests and lesson.

### Stage 1: every skill, in the record

The list read from the game, XP per skill in the record, levels from the game's own costs, the two doors (`Skills.level`, `Skills.add`), level-up lines. No gains and no effects yet.

**Test in game:** load a world. Console: `41 skills found`, and with a mod that adds a skill, one more, named. Open the test window (K): "Skills" lists every skill for the nearest survivor, in your game's language. Press "+1 level" on Carpentry: `<name> is now Carpentry 1`. Save, reload: still 1.

### Stage 2: who they are

A profession picked once at spawn, with the game's own starting levels and learning rates for it.

**Test in game:** spawn five survivors. The skills window shows five different people, each with a profession from the game's own list (`a carpenter: Carpentry 3`). Reload: the same five.

### Stage 3: getting better by doing

XP for Fitness, Sprinting, Sneaking and Lightfooted from running and creeping, by the game's own rules. A debug switch "XP x100" so a level can be seen in a minute.

**Test in game:** switch on "XP x100". Put a zombie near a survivor so they run: `<name> is now Sprinting 1`. Put one behind a wall so they creep away: Sneaking and Lightfooted go up. A one-click self-test covers the rules.

### Stage 4: quiet feet and sneaking matter

Lightfooted scales footstep noise. Sneaking scales how well zombies see a creeping survivor.

**Test in game:** set Lightfooted to 10. The console line reads `makes noise (walk, 1 tile)` where it read 7, and the noise test's zombies don't come. Set Sneaking to 10: a zombie that noticed a creeping survivor at 15 tiles now needs 6.

### Stage 5: breath, fitness and speed

Breath, the sprint and run limit, recovery. Run speed by Sprinting, if a body can be made to take it.

**Test in game:** Fitness 0: a fleeing survivor sprints a few seconds, drops to a run, then a walk: `<name> is out of breath`. Fitness 10: they keep going far longer. Stand still: breath comes back.

### Stage 6: self-test, review, and the guide for later systems

A one-click "Skills self-test", a read-through of the module as a stranger, and a short table in `pathfinding-sight.md`'s style: for survival, building and fighting, which skill to ask for and which game number to read.

### Later, with other systems

- XP from crafting, building, fighting, cooking, foraging: each as its system arrives.
- Books, and teaching between people.
- Fitness and Strength fading in the idle.
- Skills on paper for far survivors.
- Skills in talk and the journal ("she was a carpenter").
- Jobs and group roles that look at who is best at what.

## Not yet proven (to be tried in game, in the stage named)

- Stage 1: that a skill added by a mod shows in the list at `OnGameStart` with its id and name.
- Stage 1: the name the world's XP setting is read by.
- Stage 2: reading a profession's boosts from Lua. The list and `getXpBoosts()` exist; the answer is a Java map, and how to walk it from Lua has to be tried.
- Stage 2 or later: copying a survivor's levels onto their body when it is built (`setPerkLevelDebug` exists on every character), so the game's own code and other mods that ask a character for a skill get the right answer. Not needed by us; worth it only if it is cheap and safe.
- Stage 4: that scaling a zombie's sight range is a fair stand-in for the game's chance roll.
- Stage 5: that a body's speed can be changed. `setSpeedMod` exists, but a zombie body moves by its animation. If it can't, Sprinting sets how long a sprint can be held instead.

## Joe's calls (open)

Each pick follows the rule above: what a player gets.

1. **Starting skills.** My pick: one of the game's own professions per survivor, with its real boosts. The other ways: everyone blank, or our own short list of backgrounds.
2. **How fast they learn.** My pick: exactly a player's rate (a quarter speed with no profession behind the skill, faster with one), and following the world's XP setting.
3. **A sprint limit now.** You said earlier: no limit until survivors have stats like a player's. Fitness is that stat. My pick: yes, in stage 5.
4. **Zombies spotting sneakers.** A player is spotted by a chance roll that Sneaking cuts. Ours is yes-or-no by range today, and you set the chance roll aside until skills existed. My pick: bring the game's roll in at stage 4. The smaller way: keep yes-or-no and shorten the range for good sneakers.
5. **Fitness and Strength fading when idle.** A player's do. My pick: later, once survivors have enough to do that it isn't just a slow leak.
