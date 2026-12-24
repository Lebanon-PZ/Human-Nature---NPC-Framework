# Living: needs, health and survival as one module

Written 2026-12-24 at Human Nature v0.2.89, after combat was wrapped. Section 4 says which stages are built (L1, v0.2.90; L2, v0.2.91; L3, v0.2.92; L4, v0.2.97; L5, v0.2.99 and v0.2.100; L6, v0.2.101).

Joe, 2026-12-24, on the three standing plans: "those feel connected". They are one thing seen from three sides:

- **Needs and progression** is the state a survivor is in: hungry, tired, scared, how good they are at things.
- **Health** is what is wrong with their body: wounds, pain, infection.
- **Survival** is what they do about both: find food, water, a bed and a home, treat a wound.

The first two are gauges. Survival is the part that acts on them. This file merges what is left of all three into one list and one order. The old plans stay as they are, as the record of what was built and why: `needs-progression-plan.md`, `health-plan.md`, `survival-plan.md`.

This file is also a **handover**: Joe asked for it to be written so another session can pick it up cold. Section 6 is for whoever that is.

## 1. In very simple words

- Survivors already get hungry, thirsty and tired, and already drink from taps, eat from cupboards and sleep in beds. They already get hurt part by part, bleed, limp, bandage themselves, turn if bitten, and die.
- What they do not do is **look after themselves ahead of time**. They carry no food or water. They have no home. With no need pressing, they stand still. Nothing bad happens to someone who never eats. A wound gets a bandage and nothing more.
- So the module left to build is: **the extremes** (what hunger and thirst do to a body), **a pack** (food and water carried), **stocking up** (something to do when nothing presses), **a home**, **proper treatment**, and **being ill**. Then life far away, on paper, catches up with all of it.

## 2. Stock-take: what is built (read from the code, 2026-12-24)

| Area | Built | Where |
| --- | --- | --- |
| Skills | Every skill the game has, mod skills too; XP by a player's rules; levels saved | `HN_Skills.lua` |
| Who they are | Profession, traits bought with points, six personality numbers | `HN_Traits.lua` |
| Learning by doing | Fitness and Sprinting from running; Sneaking and Lightfooted from creeping; weapon skill, Strength, Fitness and Maintenance from fighting; Strength from shoving; First Aid from bandaging | `HN_Learn.lua`, `HN_Fight.lua`, `HN_Treat.lua` |
| The slow needs | Hunger, thirst, tiredness at a player's rates, worked out from time gone by, with or without a body | `HN_Needs.lua` |
| The fast needs | Breath (sprint limit by Fitness), panic | `HN_Breath.lua`, `HN_Panic.lua` |
| Moodles | Hungry, Thirsty, Tired, Endurance, Panic, Heavy Load; news when a level changes | `HN_Moods.lua`, `HN_Carry.lua` |
| The goal picker | Scores each thing they could do, thinks only on news | `HN_Goals.lua` |
| Drinking | From a tap or sink, by searching rooms they know or can see, then the nearest buildings | `HN_Goals.lua`, `HN_Places.lua` |
| Eating | From cupboards and fridges, real items taken out for good, every room searched | same |
| Sleeping | A real bed (a chair as a fallback), the room made safe first, woken by noise or danger | same |
| Knowing places | Rooms they have stood in or seen; known water, food and beds; buildings found empty | `HN_Places.lua`, `HN_Know.lua` |
| Far away, on paper | Once a game hour: look for water or food by dice, sleep | `HN_Paper.lua` |
| Body | 17 parts with the game's weights; wounds over time; bleeding; pain by part; limp and slow walk; death at no health | `HN_Health.lua` |
| Zombie infection | Bite, cut, scratch by the world's settings; sickening; death; getting up as a zombie | `HN_Health.lua`, `HN_Fight.lua` |
| Clothes | The body's own clothes stop bites and blows by the game's sum | `HN_Health.lua` |
| Treatment | Bandaging their own wounds with what they carry; picking up a clean bandage they see | `HN_Treat.lua` |
| Pockets and bags | Real items, weight, a bag's room, kept across reloads; a corpse has what they carried | `HN_Carry.lua` |
| Picking things up | Only what something asks for: a weapon, a gun and its rounds, a bandage | `Carry.wantHooks` |

In game: drink, eat and sleep each passed with Joe at the keyboard (2026-12-20). The needs, panic, breath, goals and health self-tests all passed by self-run on v0.2.87.

## 3. Stock-take: what is not built

Gathered from the three plans' "later" lists, the notes in the code headers, and `brain-review.md`.

| # | Gap | From | Lands in stage |
| --- | --- | --- | --- |
| 1 | Shooting and reloading teach nothing (no Aiming or Reloading XP) | needs plan, "later through the same door"; found by reading `HN_Gun.lua` | L1 |
| 2 | Many traits are held but change nothing. About 30 are read by code today; the game has far more | needs plan, "a trait gets its effect when its system exists" | L1 |
| 3 | Four of six personality numbers are read by nothing (caution, trust, temper, ambition) | needs plan guide | L1 notes them; used where each stage weighs something |
| 4 | Nothing bad happens at the extremes. Starving and parched people sprint as well as anyone. Nobody weakens or dies of hunger or thirst | survival stage 9; Joe's call 2 ("not yet": health did not exist then) | L2 |
| 5 | They carry no food and no water. Each meal is a fresh search | survival stage 5 | L3 |
| 6 | With no need pressing they stand where they are | brain review gap 1; `Goals.CARRY_ON` | L4 |
| 7 | No home. Each night is a new bed | survival stage 7 | L5 |
| 8 | A wound gets a bandage and nothing else: no disinfecting, stitching, splints, taking a bullet or glass out; a dirty bandage does no harm | health stage 5; `HN_Treat.lua` "Not yet" | L6 |
| 9 | Nobody gets ill: not from bad food, bad water, a wound going bad, or a cold | needs plan moodle table; survival "later" | L7 |
| 10 | On paper they have no pack, no home, no wounds healing or being treated, and the dice never get harder | `HN_Paper.lua` "Not built" | L8 |
| 11 | Weather does nothing: wet, cold, heat, wanting shelter from rain | needs and survival "later" | Later (section 5) |
| 12 | Cans and openers, cooking, foraging, fishing, trapping, farming, rivers and rain barrels | survival "later" | Later |
| 13 | Books, being taught, Fitness and Strength fading | needs "later" | Later |
| 14 | Wearing clothes and armour they find | health stage 6 | Later, with gear |
| 15 | Bandaging someone else; sharing places and food; mood (stress, bored, unhappy) | several | Interaction and groups |
| 16 | An info window for the player (their traits and moodles) | needs "later" | Later |
| 17 | Zombies on other floors are not seen, and a flee spot is always on their own floor | brain review gap 9 | Later, with stairs work |
| 18 | Small: window-smash choice counts unseen zombies; no reaction to fire or cars; a window climbed through is left open | brain review C | Any day |

## 4. The stages

One commit each, one test button each, a lesson each, as always. Sizes: small is one build, medium two or three, large a stage of its own. **Each stage starts by reading the game's own rule from the jar** and writing what was found into this file under the stage, as the older plans did.

The order puts the cheap, pure-logic stages first, then the ones that give survivors something to do, then the ones that need the most watching.

| # | Stage | You will see | One-press test | Size |
| --- | --- | --- | --- | --- |
| L1 | **Catching up who they are** | A survivor who shoots and reloads gets better at it. Traits whose system now exists start to count | "Learn test", extended | Small |
| L2 | **The extremes** | A starving or parched survivor cannot sprint, weakens, and (Joe's call) can die of it, with warning. Someone dead tired sleeps where they are | "Starve test" | Small to medium |
| L3 | **A pack** | After a meal they take food along. They fill a bottle at a tap. Hungry in a field, they eat from their pocket | "Pack test" | Medium |
| L4 | **Stocking up** | With nothing pressing, a survivor goes looking for what they are short of: food, water, a bandage, a weapon. They stop when they have enough for now | "Stock test" | Medium |
| L5 | **A home** | They pick a house, come back to it at dusk, shut it up, sleep there, keep spare things there, and leave it if it goes bad | "Home test" | Large |
| L6 | **Proper treatment** | Deep wounds stitched, wounds cleaned, a bullet or glass taken out, a break splinted. A dirty bandage left on is a risk | "Treat test" | Medium |
| L7 | **Being ill** | Bad food and bad water make them sick. A wound can go bad. They rest when ill | "Ill test" | Medium |
| L8 | **Paper life catches up** | People far away carry a pack, go home, heal and treat wounds, and find less as the world empties | "Paper test", extended | Medium |
| L9 | **Self-test, stress run and review** | Nothing new. A "Living self-test" in Run all checks; the Stress test run over a game day; the docs brought up to date | "Living self-test" | Small |

### L1. Catching up who they are

- **Shooting and loading teach.** Read from the jar what a player earns: Aiming XP for a shot that hits (and whether a miss earns any), Reloading XP for a loaded round or magazine. Hand it in through `Skills.gain` at the moment the shot lands and the reload ends. Both moments already exist as code paths (`Gun.onShot`, the end of a reload run).
- **The trait audit.** List every trait the game's own list holds (as `HN_Traits.lua` reads it) against the ones code asks about with `Traits.has`. For each unread trait, one of three: wire it now (its system exists: one line in that system's hook, with the game's own figure read from the jar), mark it for a named later stage, or mark it "needs a system we do not have". Write the table into this file. Do not invent effects: a trait does what the game makes it do for a player.
- **Personality.** No new behaviour in this stage. Note in the table which later stage each unread number belongs to (caution: stocking up and leaving a home; trust and kindness: Interaction; temper: already in people against people through nature; ambition: groups).
- Call rate: on the event only (a shot, a reload). Nothing on a timer.
- Pure logic on steps already passed in game: it can stack.

**Built, v0.2.90.** What was read from the game (42.23), and the trait table.

- **Shooting** (`XpUpdate.onWeaponHitXp`, told by `CombatManager` for a target that was not missed): 1 Aiming XP a hit, x2.7 below Aiming 5. A miss earns nothing. A gun gives no Strength or Fitness.
- **Loading** (`ISInsertMagazine`, `ISReloadWeaponAction`, `ISLoadBulletsInMagazine`): a magazine in, or a round into the gun, 4 Reloading XP; from Reloading 5 on, 1 XP one time in 3. A round into a magazine: 4 XP one time in 2; from 5 on, 1 XP one time in 5. Racking and ejecting: nothing. We add the average, as for running.
- Where: `Learn.shot` and `Learn.load` in `HN_Learn.lua`, told by `HN_Gun.lua` as each happens. On the event only.
- **Found on the way**: "Very Underweight" was misspelt in two places (`HN_Bump`, `HN_Fight`), so it would never have counted. Nobody can have it yet, so nobody was affected. A check now compares every trait name the code asks for with the game's list.

**Traits, all 97 of the game's.** "Counts" means it does for a survivor what it does for a player.

| Traits | State |
| --- | --- |
| Dextrous, All Thumbs | **Wired in L1**: a gun settles on a target in x0.8 or x1.2 of the time; clearing a jam 2 in 100 more or less likely. Taking things from a container x0.5 or x2 (`ISInventoryTransferAction`): wired in L3 |
| Eagle Eyed | **Wired in L1**: x1.2 as far over a gun's sights. The wider view cone counted already |
| Axeman (lumberjacks) | **Wired in L1**: a quarter faster with an axe. Felling trees: later, with making things |
| Hemophobic | **Wired in L1**: binding a bleeding part adds 50 panic. Stitching and taking out glass or a bullet: L6. Bleeding itself frightens every player (and them twice as much): not built for anyone, L6 |
| Marksman | **Wired in L1**: +20 to hit, +10 critical, settles a tenth faster. No job in the game gives it today; a mod's might |
| Athletic, Asthmatic, Brave, Cowardly, Desensitized, Agoraphobic, Claustrophobic, Conspicuous, Inconspicuous, Deaf, Hard of Hearing, Keen Hearing, Graceful, Clumsy, Night Vision, Night Owl, Insomniac, Needs Less Sleep, Needs More Sleep, Hearty Appetite, Light Eater, High Thirst, Low Thirst, Thick Skinned, Thin Skinned, Fast Healer, Slow Healer, Resilient, Prone to Illness, Organized, Disorganized, Fast Learner, Slow Learner, Pacifist, Crafty | Counted already. Resilient and Prone to Illness also bear on colds: with the weather. Clumsy and Graceful also on falling after a fence: with other floors |
| Fit, Out of Shape, Unfit, Strong, Stout, Feeble, Weak | Count through the Fitness and Strength levels they follow. Strong and Weak also change how far a blow pushes (x1.4, x0.6): inside the game's own hit, not reachable for a body |
| Artisan, Baseball Player, Blacksmith, Brawler, Cook, First Aid, Fishing, Gardener, Gymnast, Handy, Herbalist, Hiker, Hunter, Jogger, Mason, Mechanics, Nutritionist, Tailor, Target Shooter, Tinkerer, Whittler, Former Scout, Wilderness Knowledge | Their skill boosts count from birth. What else they do (recipes, fires, climbing, building speed) waits for making things |
| Adrenaline Junkie | **Wired in L2**: badly frightened, a hurt walk is made up for, to a full walk at most |
| Iron Gut, Weak Stomach | **Wired in L7**: food poisoning and bad water, and how soon they risk it |
| Smoker | The cough: once a day for a player, less than anyone coughs here already; the rest with mood |
| Short Sighted | With gear. A player who picks it starts with glasses on, which cancel it, so a survivor is taken to have theirs. It matters once glasses can be lost |
| Outdoorsman | With weather (and scratches from bushes) |
| Burglar | With breaking into places (forcing doors and windows) |
| Obese, Overweight, Underweight, Very Underweight, Emaciated, Weight Gain, Weight Loss | Need a system we do not have: body weight. Written where they matter, but nobody can be drawn with the first five |
| Fast Reader, Slow Reader, Illiterate, Inventive | Need books |
| Speed Demon, Sunday Driver | Need driving |

**Personality numbers not read yet**: caution: stocking up (L4) and leaving a home (L5). Trust: Interaction. Ambition: groups. Temper, kindness and nerve are read already (people against people, panic, guns).

### L2. The extremes

**Built, v0.2.91.** What was read from the game (42.23), and what we do with it.

- **Health** (`BodyDamage.Update`, `ReduceGeneralHealth`): only the last level of each takes any. Dying of Thirst 0.0165 / 10 a unit, Starving 0.0165 / 50, off overall health, spread over the 17 parts, and nothing heals meanwhile. With one-hour days: 8.4 game hours from full health to none for thirst, 42.1 for hunger, counted from when the last level starts. Units follow the day length (`Health.units`), so longer days kill in fewer game hours, as they do for a player. In `HN_Health.lua`, worked out from time gone by (`Needs.over`), near or far.
- **Dying of it**: yes, by that rule. This is the suggested answer to Joe's call 1, built when he said to go ahead with this stage. His to change: `Health.PARCH` and `Health.STARVE` set to 0 turn it off. The console says so as health goes under 75, 50 and 25.
- **Running**: the plan guessed that a starving person cannot sprint. The game has no such rule (`IsoGameCharacter.canSprint` asks only breath and what is in the hands), so a survivor has none either. What hunger and thirst do take before the last level is carrying and healing, and both were built already.
- **Tiredness**: it narrows the view (72 degrees of it at the most tired, 36 more right at the top; `LightingJNI.calculateVisionCone`) and brings in what is felt close by, by up to a tile (`getDetectionRange`). Both now count for survivors, all day long, a little at a time. Weaker blows, worse aim and slower breath were built already.
- **Dead tired** (Ridiculously Tired): a bed they know comes first, then the building they are in; failing both they lie down where they stand, once it is calm, at the game's pace for a floor. They get up once they are under the Drowsy line, and look for a bed from there. Ours, not the game's: a player chooses for themselves.
- **Adrenaline Junkie**: a fright makes up for hurts that slow the walk, up to a full walk. An unhurt survivor already walks at the top of what our walk can show, so there is nothing to add for them.
- Tests: "Starve test" and "Dead tired test" on the Needs page.

- Read from the jar what hunger and thirst do to a player at each moodle level: the limits on running and sprinting, carrying, healing, and the health lost when Starving or Dying of Thirst (and how fast). Tiredness too: what Ridiculously Tired does.
- **Sprinting and running**: `Flee.maxPace` is the one hook (today it asks only their breath). Add the game's limits there.
- **Health**: starving and dying of thirst take health by the game's rule, worked out from time gone by like every other wound cost. `HN_Health.lua` already slows healing when hungry or thirsty.
- **Dead tired**: they sleep where they stand if it is calm (the survival plan's rule).
- **Joe's call, before building**: can a survivor now die of hunger or thirst? The old answer was "not yet, death comes with health and wounds". Health and wounds exist now. See section 7.
- Test: the nearest survivor's hunger is set to the top and the clock run forward; PASS when the pace limit, the health lost and (if he says yes) the death match the game's sums.

### L3. A pack

- **Food**: after eating, and when passing food they know of, they take some along. How much is weighed, never capped: what the next day or two will need against what it weighs (`Carry.fits`, Heavy Load) and how soon it goes off. A new want hook in `Carry.wantHooks`, and taking from a container at the cupboard they are already standing at.
- **Eating from the pack first**: the eat goal looks in their pockets before it searches a room. A carried item already keeps its age and what it fills (`HN_Carry.lua`).
- **Water**: read the game's fluid container rules from the jar (filling a bottle at a tap, drinking from it, how much it holds). They pick up an empty bottle they see, fill it when they drink at a tap, and drink from it when thirsty away from one.
- **Cans**: a can needs an opener for a player. Read the game's rule; a survivor follows it (and so wants an opener).
- Test: fed at a cupboard with more food in it, then walked to a field and made hungry; PASS when they ate from their pockets, and the pack is the same after the body is rebuilt.

**Built, v0.2.92** (`HN_Pack.lua`). What was read from the game (42.23), and what we do with it.

- **Their pockets first.** Hungry or thirsty, they eat or drink what is on them where they stand, for as long as it takes a player, and go looking only when there is nothing. A tap they know within 12 tiles saves the bottle, unless they are Parched.
- **How much** is weighed, as the suggested answer to Joe's call 3 says; no number is written anywhere. Worth falls with each day's food or water they carry already; cost rises with their load; a cautious person finds it all worth more. For an ordinary person that comes out at about eight apples, or two bottles. His to change: `Pack.FOOD`, `Pack.WATER`, `Pack.LOADED`, `Pack.CARE`.
- **When they take it**: after a meal, from the cupboard they are standing at; and anything seen lying about. Never in a house a player built. Going out for it when nothing presses is L4.
- **What is against a food** counts too: the thirst it leaves and the game's unhappiness for it (`Places.bad`). The first run in the game had someone pack a jar of coffee, which fills 30 and leaves you 60 thirstier. Nobody packs that, dry pasta or a dead rat now, and they are picked last at a cupboard; someone with nothing else still eats them, and gets thirsty from it as a player does.
- **Food ages** in the pocket by the world's spoilage setting (`Food.updateAge`); past its best it fills 1 / 1.3, and rotten it is thrown away.
- **Water**: 0.5 of thirst and a kilo a litre. Bottles, canteens and flasks are kept and filled at the tap after a drink. Cartons and pop cans are drunk and thrown away. No alcohol, nothing tainted.
- **Cans** (`recipes_cannedFood.txt`): a can opener, or a sharp knife; corned beef and sardines open by themselves. A closed can in a cupboard counts as food to someone who can open it, and the first opener they come across is taken along.
- Not done: Dextrous and All Thumbs are in the taking time, which is so short a survivor's once-a-second look mostly hides it.
- Test: "Pack test" on the Carrying page.
- **Shown, v0.2.94** (`HN_Meal.lua`; Joe's test 2026-12-23: "no animation"). The player's own moves, picked by the food's `EatType` as `ISEatFoodAction` does; a tap is cupped hands, a bottle is held under it, a can is opened first with the opener or the knife. The thing is in the left hand (a pot in the right); it is a stand-in, so nothing is lost or doubled if they are cut short. Rules `idle/HN_HumanMeal*.xml`, priority 28. One eating loop is now the game's 232 ticks (4.8 s; it was 4). Not done: a fork or spoon, sitting down to eat, a move for taking things out of a cupboard.
- **At the sink, v0.2.95** (Joe, same day: "he turned to look at me", "they dont get close enough"). They walk up to 0.78 of a tile from the middle of the sink or cupboard (`Goals.REACH`; a walk counts as over up to a tile short), and at a tap they face it to the end (`Goals.fixed`, asked by `HN_Sense` and `HN_Sound` before a turn). A zombie seen or heard makes them stop and look once for 3 s; one that comes near still ends it. A chair is a chair by its name too, not only by its BedType.
- **Asleep on the ground, v0.2.94** (L2, same test: "they are floating"). `Bob_Asleep` lies 0.41 up, the height of a mattress. The game has three clips for the ground: sitting down, lying over, asleep (`Bob_SitGround_In`, `_IdleToSleep`, `_SleepIdle`, 0.10 up). Used on bare ground and on beds that lie on it (`Places.lowBed`: sleeping bags, tents, mats, a bare mattress).

### L4. Stocking up

This is the answer to "what does a survivor do all day". It is the first goal that looks ahead.

- A goal in the picker, scoring low (above doing nothing, below every pressing need): **what am I short of?** Food and water for the days ahead, something to bind a wound, a weapon, rounds for a gun they carry.
- **Weigh, do not cap**: each thing's want falls as they hold more of it, and is set against what going for it costs: how far, how heavy they already are, how dangerous the way is by what they know (`Flee.dangerOn`), the hour of the day. No "carry 3 days of food" rule.
- The search is the one that exists (rooms they know, then the nearest buildings not found empty), asked for a different kind of thing. `HN_Places.lua` remembers what they saw on the way: food left in a cupboard is already a known place.
- **Caution** (the personality number) plugs in here: a cautious person stocks more and goes less far for it.
- Other people's things: food in a player's own building is left alone today. That rule stays (Joe's call 4 in the survival plan).
- Test: a fed, rested survivor with empty pockets near houses; PASS when they set off unasked, come back carrying food and water, and then stop looking.
- Watch the Stress test after this stage: twenty people all stocking up in the same street is exactly the kind of thing it was built to show.

**Built, v0.2.97** (`HN_Stock.lua`).

- **What am I short of?** Food, water, a weapon, clean bandages, rounds for a gun they carry. Each has a pull that fades with what they have (`Stock.PULL`, `Stock.ENOUGH`), put together as 1 - (1 - a)(1 - b)... No fixed amounts.
- **Is it worth it?** The pull x how much room is left in what they can carry x how careful they are, less the dark, tiredness, wounds, and zombies seen within 25 tiles not long ago. At most 26 (29 while at it), so Peckish (30) and everything above it comes first. The line to set out is blurred.
- **Going**: the search there was, for a new kind of thing ("supplies"). At a cupboard they take what they want and go on through the house. They stop when the score falls under `Stock.STOP`, or when the next house is further than it is worth (`Stock.reach`); then three game hours' rest.
- **What they take** is what the other modules already want of a thing lying about (`Carry.wants`), within what they can carry. Food left behind and a tap they pass are remembered.
- **Tests**: whoever a button picks leaves off and stands by for three minutes (`RT.standBy`), or every test would find them out.
- **Bags, v0.2.98** (`HN_Bag.lua`; Joe: "Yes, add backpacks", "there should be a bag heirarchy"). Worth = capacity x weight reduction - its worn weight, by the game's numbers. A bag is one of the things to be short of, is taken first out of a cupboard, and gives way only to one worth 2 more. Seen on the body (the item's own looks). An outfit's bag is theirs for real, empty: his to change, since nobody else starts with anything. One bag at a time, though the game lets a player wear a satchel with a pack.
- Not done: corpses and cars; sharing a street; far away on paper (L8); where to keep it all (L5).
- In game (self-runs, 2026-12-23): one survivor came back from three houses with a can opener, a bottle filled at a tap, a chisel, a pork chop, peanut butter and a granola bar; another found a poor street and gave up. The first run also packed a full mug: open vessels are no longer packed. Stress test with stocking up on: 237 to 239 frames a second, 48 ms of the mod's work a second, as without it; tripping over people no higher than in a run with it off.
- His to change: all the numbers at the top of `HN_Stock.lua`. Call 3's other half (how much they keep) is built to the plan's suggestion.

### L5. A home

The survival plan's stage 7, unchanged in idea: `rec.home` is a building and a spot in it, one at a time.

- **Picking one**: after a night somewhere that went well, or when stocking up finds a good place. Scored from what they know: doors that shut, few ways in, a bed, water, how many zombies they have seen near it.
- **Coming back**: wanting shelter grows with the hour (nothing at noon, a pull at dusk, strong at night). A goal in the picker.
- **Shutting it up**: the room-safe chores that sleeping already does, widened to the house (`Goals.chores`, and its header says where the house-wide part was left).
- **Feeling safe** is worked out, not stored: inside home, no zombie known or heard for a while, the door they came in by shut. `Flee.safeHook` is the hook.
- **Spare things kept there**: what they carry beyond what they want on them is put down at home, in a container. That gives stocking up somewhere to bring things back to.
- **Leaving it**: zombies inside, or the danger memory of the place staying high, and they find another.
- Test: a survivor near houses for a game day; PASS when they go in at dusk, shut the door, sleep, and come back to the same house the next evening; zombies put in it, they pick another.
- This is the largest stage. It can be cut in two: home and coming back first, the stash second.

**Built, first half, v0.2.99** (`HN_Home.lua`): the home and coming back to it.

- **Choosing** (`Home.rate`): what they saw there. For: a bed 20 (couch 10, chair 3), water 12, food 6. Against: each door out over two, windows, gaps with no door, more than ten rooms, zombies seen within 25 tiles, somebody else living there. Asked after each house they go through and when they wake up rested. Good enough at 18 by day, 8 at night. They move only for 12 more.
- **Coming back** (`Home.pull`): nothing by day, 40 at nine, 50 through the night; wounds add, distance takes off. Under Drowsy at night (55), so sleep still wins; over Peckish.
- **Shutting up**: outside doors, windows and curtains of the floor, once an evening.
- **Safe**: inside, shut, no zombie within 8 tiles. It lets them sleep with one further off (was 20).
- **Gone bad**: the danger memory. While it lasts they look for another, and the first good one replaces it.
- Call 5 built to its suggestion, his to change: not a player-built house; shut, not locked. A map house a player lives in cannot be told from any other.
- In game (self-run): one survivor chose a house, shut two doors and three windows, drew three curtains, was sent out and came back.
- Not done: sitting down of an evening; far away on paper (L8).

**Built, second half, v0.2.100** (`HN_Larder.lua`): food kept at home.

- **The larder**: one container at home, the kitchen's before others, then the one with most room; no stoves, bins or washing machines.
- **To spare**: food past about a day's worth (a cautious person keeps more on them). What goes off first stays on them.
- **Hauling**: with a home, stocking up weighs food as if three days' worth were one, so they carry more of it back; an empty larder is one of the things to be short of.
- They go by what they last saw in it. Anyone can take from it. Their own is not raided for supplies.
- In game (self-runs): five of nine apples put in the kitchen counter, four kept, and back to it when hungry. Stress test at dusk with home, larder and stocking up on: 235 frames a second, 53 ms of the mod's work a second (48 before; two harness runs were going at the same time).
- Not done: bringing home anything but food (a second weapon, medicine).

### L6. Proper treatment

- Read `ISHealthPanel` and the game's first-aid actions for each: disinfect, stitch, remove a bullet, remove glass, splint, clean a burn. For each: what it needs, how long it takes, what it does to the wound, the First Aid XP, the pain.
- **Wounds going bad**: read the game's rule for a wound's own infection (not the zombie one): the chance, what a dirty bandage does, what disinfecting does. Worked out from time gone by.
- `HN_Treat.lua` already picks the worst wound and the best bandage. Each new treatment is one more thing it can choose, when they carry what it needs. The want hook grows to match (a needle and thread, disinfectant, tweezers).
- Bandaging someone else waits for survivors noticing each other (Interaction).
- Test: a survivor given a deep wound and a needle and thread; PASS when it is stitched and bandaged in the game's order and time.

**Built, v0.2.101** (`HN_Treat.lua`, `HN_Health.lua`; the game's rules are in their headers).

- **Treatments**: bullet out, glass out, splint, disinfect, stitch, stitches out, bandage on and off. What each needs, its time, pain, First Aid XP and sound are the game's.
- **Order** on one wound: bullet or glass, splint, disinfect, stitch, bandage. Under 40 health and bleeding, the bandage first. The worst wound first; bare ones before bound ones. A clean scratch is not worth the disinfectant.
- **Going bad**: the game rolls once a frame; here it is the same odds for normal speed, by the game minute. It adds pain. That it makes a player ill waits for L7.
- **Wanted**: one thing to stitch with, one to disinfect with (not whiskey, though it is used if they have it), tweezers.
- In game (self-runs): Treatment test passed, all four steps in 14.6 s; Bandage test passed.
- Not done: burns (nothing burns survivors yet; glass and fractures cannot happen to them yet either, the treatment is ready for when they do), poultices, treating someone else.
- **Left over from L5, checked now**: a dead survivor has one bag with their things in it (the game adds a pen or a book of its own); the Stock test passes for someone with a home; three people let loose in one street all went through the same houses one after another.

### L7. Being ill

- Read the game's rules for: food poisoning (rotten and raw food, the Sick moodle's levels and what they do), tainted water, a cold (the coughs and sneezes are already built, with nothing driving them), and a fever from a wound gone bad.
- Sickness as a need like the others: a number worked out from time gone by, a moodle read off it, news to the goal picker. Resting when ill is a goal.
- Food going off in the pack: carried food already has an age.
- **Joe's call**: bad water (a river, a rain barrel). The survival plan's pick was "only when badly thirsty, and no illness until health exists".
- Test: a survivor fed something rotten; PASS when the Sick moodle rises by the game's sum, they rest, and it passes.

**Built, v0.2.102** (`HN_Ill.lua`, the "rest" goal in `HN_Goals.lua`; the game's rules are in the header of `HN_Ill.lua`).

- **Two numbers, as in the game**: poison (what is in them) and sickness (what it has done), worked out from time gone by. The Sick moodle (Queasy, Nauseous, Sick, Fever) is read off the sickness, or off the zombie infection when that is worse: somebody bitten feels it from a quarter of the way on.
- **What makes them ill**: bad water (10.5 of poison a litre), raw meat (15), rotten food (up to 50 x what it fills). Iron Gut and Weak Stomach count.
- **What it does**: takes health while there is a lot of poison, and with a Fever; slows healing; takes 1 to 3 kilos off what they can carry; keeps them from stocking up.
- **Who takes the risk** (call 6, built to its suggestion when Joe said "build stage 7"; his to change, `Ill.LINE`): only the Parched and the starving, and only when a search has found nothing better. Dying of Thirst they take what is there. They note a rain barrel, a river, a puddle, raw or rotten food on the way and come back to it. The careful hold out longer.
- **Ill**: they throw up when it turns bad (ours: the game has the move and a voice and never uses them), hold their stomach or cough now and then, and lie down: a bed they know, else one nearby, else, from Sick on, the floor. Awake until they are tired. Very Hungry or Parched gets them up.
- **Bad wounds make nobody ill**, though the plan and Joe were told they would: the game has no such rule. An infected wound only hurts; a world setting (0 unless changed) makes a Fever they already have worse. **Settled by Joe, 2026-12-23: "We stay true to vanilla and when we can't, we use real world logic. Not getting sick from infections stays."**
- In game (self-runs): Ill test passed three times (rotten ham: 30 of poison, Sick, threw up, in bed, up again); drinking from a pond passed (18.9 of poison; the game's sum is 18.9), as a self-run step only, `river`, with no button; Treatment, Eat and Drink still pass. Pictures show them bent over and with a hand to their mouth.
- Not done: colds (they come from being wet and cold: with the weather), sickness from many corpses (the game does not let a mod read its count), lemon grass, ginger and antibiotics, boiling water. Bottles are never filled with bad water, and bad water already in a bottle is not drunk. Smokers: the cough a player smoker has is once a day; survivors cough more than that already, so nothing was added.

### L8. Paper life catches up

`HN_Paper.lua` gives each far survivor one look a game hour. It should use what the stages above built, at the same cost:

- A pack: eaten from first, filled when a search finds something.
- A home: gone back to at night, with its stash.
- Wounds: healing by time already works anywhere (health is worked out from time gone by). Treatment on paper: if they carry what it needs, it is done.
- The dice: the chance a search finds something falls as the world empties. A starting rule is needed (by days since the start); it is Joe's to set.
- Test: three survivors left for two game days; PASS when each one's record shows what they ate, where they slept and what they carry, and none is at the top of a need.

**Built, v0.2.103** (`HN_Paper.lua`, `Larder.settle` in `HN_Larder.lua`). Joe's rule for it: vanilla first, real-world logic where vanilla has nothing.

- **Pockets first, then home, then out.** The same weighing, food ages, tins and openers, bottles and scores as near you.
- **Real houses.** The game knows every building of the map without loading it. They go to the nearest one with the rooms they need, are there while they are out, and take as long as the walk and a look round would.
- **Real loot.** Rolled by the game's own loot dice in made-up cupboards: its lists (mods' too), its loot settings, its "already looted" chance and what goes with it (four things in five).
- **How the world empties (call 7) is the game's own answer**, not a number of ours: less loot as the days go by, more houses looted before, and each house gone through once, by one of them. They go further as the near ones run out. No setting to pick.
- **You see it.** Cupboards the game fills for you in a house one of them went through have four things in five gone. They keep out of houses you have been in, built or have loaded.
- **Water**: a house nobody has been through has some in its pipes, as in the game. At home the tap works until the day the water goes off.
- **A home** off the map (a bedroom, a bathroom, a kitchen, not too big), one each. Food they can spare is put away there; go there and it is in a real cupboard, less what they ate.
- **Wounds and illness** as near you: treated with what they carry; ill, they stay in.
- **Out in the wild**, no house within 240 tiles: the old roll (7 in 10).
- In game (self-runs): Far test passed (three people, two days, 17 to 21 houses; all ate, drank and slept). Two real people left far away for some hours, then visited (a self-run step, `visit`, no button): there in person, and the tins they had put by were in a real cupboard. Home and Larder tests still pass. Two cupboards take 4 ms at most (a whole house at once took 17).
- Not done: zombies and dangers on paper (nobody is attacked while far away), foraging as a skill, meeting each other, bad water on paper, sharing a house.

### L9. Self-test, stress run and review

- A "Living self-test" added to `Checks.STAGES`, covering each stage's sums.
- The Stress test run over a longer stretch (a game day on fast forward) to see twenty people eat, stock up, go home and sleep at once. Count what the log says, as in `pathfinding-sight.md` section 14.
- A read-through of the whole module as a stranger. `session-notes/living.md` written, in the shape of `session-notes/combat.md`.

**Built, v0.2.104.** Living is complete.

- **Living self-test** (`HN_Living.lua`, Needs page, and in "Run all checks"): 17 steps over every stage, on the game's real items, its loot and its map. The first thing to press after a game update. "Run all checks" also lists the pressure, combat and health self-tests now: the first two ran and were never shown.
- **Day test** (`RT.dayTest`, Tools page): 12 survivors live 25 hours on fast forward, near you and far from you as they roam. Counts meals, drinks, homes, sleep, stuck walks, deaths; measures the mod's work. About 6 minutes.
- **The review** (two readers who had not written it) found 22 faults, 21 of them put right here; what each was is in the comments marked v0.2.104. The worst: a badly hurt survivor taking their bandage off and on for ever; sleepers "asleep" on their feet after a save; a Fever that kept them from eating; one sink they can't reach holding them for good; a dead survivor's things taken out of their pockets by the rule that empties houses; food put by at home lost when half the house was loaded.
- **The first day** found one more: a survivor led back onto the same dresser for ever.
- Left as it is, on purpose: somebody who dies far away leaves nothing behind (nothing is loaded there, and the game keeps nothing where nothing is loaded).
- In game: "Run all checks" 18 of 20 passed, none failed (the other two need you standing in front of the survivor). Day test, last run, fresh world: 12 of 12 alive after 25 hours, 12 with a home, 10 slept in it, 23 meals, no errors, 36 ms of work a second. Stress test as before: 238 frames a second. The table is in `session-notes/living.md`.

## 5. Later, each with its own plan when its turn comes

- **Weather**: wet, cold and heat, clothes for warmth, shelter from rain. The game's body temperature code is written for a player and needs a careful read first. Best done with gear.
- **Making food**: cooking, foraging, fishing, trapping, farming. Each hands XP in through `Skills.gain`.
- **Gear**: wearing clothes and armour they find.
- **Books, teaching, and Fitness and Strength fading.**
- **The player's view**: an info window with the game's own trait and moodle icons.
- **With Interaction and groups**: treating someone else, sharing places and food, a group's stock, stealing, mood.
- **Other floors** (brain review gap 9), with the stairs work.

## 6. Handover: for whoever builds this

Read `CLAUDE.md` first; it is the law here and it is short. Then `KAHLUA-LUA51.md`. Then this file, and the header comment of any module before changing it: the headers are kept up to date and say what each module does, what it reads from the game, and how often it runs.

**How Joe works.** He is at his PC about two hours a day and is not a reader. No narration between steps. Report when done, stuck, or when he must decide: under about 100 plain words, no code names, what changed, what he tests, any question. He tests by eye in game; his words on what he saw are the real test. Do not settle his open calls yourself: build to the suggested answer only if he has said go, and say plainly that it is his to change.

**The rules that shape every build** (each is one of his calls):
- Survivors follow a player's rules and numbers wherever the game has them. Read the rule from the jar before writing ours.
- Baseline now, traits later: one small function per number a trait could change.
- Knowledge from sight: a survivor uses only what they could have seen or heard.
- Weigh, do not cap: every choice is a cost against a need, never a fixed maximum.
- Grey, not black and white: no choice on a hard line; use `HN_Grey.lua`.
- State how often every new thing runs and why. Nothing every frame unless it truly must.
- One test-window button per feature that sets up its own scene and prints PASS, FAIL or NOT RUN.

**How things are put together.**
- A survivor is a record in one saved table (`Store.records()`, `rec`). The body is a zombie that is removed and rebuilt often: nothing is ever stored on it. Session-only state is `st = RT.walkState(rec.id)`.
- Slow things are worked out from time gone by when asked, never counted up on a timer (needs, wounds).
- Modules talk through hooks and news: `Moods.listen`, `HN.news`, `Carry.wantHooks`, `Goals.add`, `Flee.safeHook`. Add to those; do not reach into another module.
- `HN_Runtime.lua` is at Lua's limit of 200 top-level locals. New helpers there go on `RT.`, never `local function`.
- Every new game call is checked in the jar first: `javap -cp C:\Steam\steamapps\common\ProjectZomboid\projectzomboid.jar -p <class>`. The harness fakes accept anything; the game does not. The game's own Lua is in its `media\lua` folder.

**Checking your work**, from the project folder, with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`:
- `C:\lua51\lua5.1 tests/test_bootstrap1.lua` (4565 pass at v0.2.89) and `tests/test_testwindow.lua` (374 pass). Both green before every commit, and `luac5.1 -p` clean on each changed file.
- New harness sections go at the end of `test_bootstrap1.lua` and are called last. The harness's random numbers are a counter, so a section added earlier changes the people every later section makes.
- Prove each new check catches a mistake: `tools/mutate.sh NAME FILE 'old' 'new' [test file]` makes one change in a throwaway copy and runs the harness against it. `tools/ed.py` is a small helper for exact, line-ending-safe edits.
- In game, without Joe: `bash tools/autotest.sh "<steps>" [seconds]`. It opens the game into a test copy of the save, presses the buttons, prints each verdict and closes the game. It refuses to run while a game is open, because that game may be his: never close a game you did not start. Useful steps: `hour:12`, `place:4` (a fresh survivor in front of the player, used by the tests that follow), `god:on`, `invisible:on`, `stress`. Details in `session-notes/combat.md`, section 5.
- Never edit animation rule files while his game is open: the game reloads them into his session at once.

**Git.** One local commit per finished step, staged by exact path. `CLAUDE.md` has edits that are not ours, and `art/` is not ours: never stage them. The first line of a commit is the version and what a player notices; the body is a few plain lines, like a patch note. No file names, function names, his name, or other mods. Bump the version in `HN_Core.lua` and `42/mod.info` together, and the README's title and "Loaded line". Add a lesson to `LESSONS.md` with each step. Push only when he says so.

**Where things stand.** Living is done (v0.2.104). v0.2.101 is pushed. What combat still owes is planned in `combat-plan.md`, piece 16, and waits. Fresh saves only. Start from `session-notes/living.md`.

## 7. Joe's calls, gathered

None of these is settled. Each has a suggestion; they are his.

| # | Call | Suggestion |
| --- | --- | --- |
| 1 | Can a survivor die of hunger or thirst now that health exists (L2)? | Yes, by the game's own rule and speed, with the console saying so well before. **Built this way in v0.2.91 when he said to go ahead with L2; still his to change** |
| 2 | The order of the stages | As listed: L1 and L2 first because they are small and need little watching |
| 3 | How much a survivor carries and keeps (L3, L4) | No number: weighed against weight, distance and danger; a cautious person keeps more. **Carrying built this way in v0.2.92 when he said to go ahead with L3; still his to change** |
| 4 | Will they take from your things? | Never from rooms a player built, as today, until groups exist |
| 5 | A home: can it be a house you live in? Do they lock doors? | Not a player's building. Shut, not locked, until keys and locks are looked at |
| 6 | Bad water and illness (L7) | Only when badly thirsty; it can make them ill once L7 is built. **Built this way in v0.2.102 when he said to build L7; still his to change** |
| 7 | How fast the world empties on paper (L8) | **Settled by his rule of 2026-12-23 (vanilla first): the game's own loot settings, looted-house chance, and each house gone through once (v0.2.103)** |
| 8 | Weather: after this module, or with gear? | With gear |
