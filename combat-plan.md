# Combat plan (0.2): survivors fight, and zombies hurt them

Written 2026-12-20 at v0.1.137, the last 0.1 build. Design only, nothing built. Joe: "Now begins 0.2 versioning. we are starting with combat. plan and design it ... the aim is still vanilla when possible or IRL logic".

The game's own rules and numbers are in `combat-facts.md` (read from the 42.23 jar). What the other NPC mods do is in `REFERENCE-NOTES.md`, "Fighting". This file is the design: what we build, in what order, and what is Joe's to decide.

## Where combat stands (v0.2.87, 2026-12-24)

The plan below is kept as it was written, with dated notes under each piece. This section is the short answer to "what is built".

| Stage | What | State |
| --- | --- | --- |
| 1 to 8 | Shove, stomp, pockets and bags, bites, infection and turning, bandaging, a weapon in hand, fight or run by pressure | Built. Each stage's test result is in its dated note |
| 8b | Runners, tough ones, other mods' zombies (piece 12) | Built |
| 9 | People against people, H1 to H8 | Built and passed in game by Joe (2026-12-23) |
| Gaps | Give and take in a fight, getting away with cover, witnesses, mending by a deed (piece 14, G1 to G4) | Built and passed in game by Joe |
| 10 | Guns: carry, shoot, reload, gun or quiet weapon or leave, shot at by a survivor (piece 15) | Built. All gun tests passed in game by self-run on v0.2.86 |
| 10+ | Reload shown step by step, weapon swap shown, gun held low, reacting to a weapon held on them, reload at a walk (v0.2.80 to v0.2.84) | Built. Tests passed in game by self-run. Nobody has yet looked at how they look |
| 11 | Hurt arms and legs, the Combat self-test, the gun's effect on their nerve (v0.2.87), these docs | Built. Self-test 12 of 12 in game |

**Combat's function is complete**, and the function and stress tests are done (v0.2.89). Everything not built is planned in piece 16, "What combat still owes": small fixes that wait for nothing, the looks round that waits for Joe, and the parts that wait for Interaction.

**Waiting for Joe's eyes** (the tests pass; only a person can judge these):
- How a reload, a weapon swap and the gun stances look.
- Whether the legs keep walking under a reload at a walk. If they freeze or slide: `Gun.WALK_RELOAD = false`.
- How guns sound.

**Asked for and not built** (all looks; they belong with the custom animations round):
- Walking, running and sprinting with a gun in hand (the game has the clips).
- The put-away weapon shown on the body.
- A survivor loading an empty gun before putting it away.
- The emote wheel: wave, back off, throat slit, surrender, for survivors and players (piece 15's planned note).
- Custom hit-reaction clips: one flinch per weapon today, none when hit on the ground (G5).

**Left out on purpose:**
- The noise of a hand-to-hand fight drawing more zombies as a weight on their nerve. Their own gunfire now counts (v0.2.87). Blows are quiet by comparison and the zombies that do come are counted when they are seen.
- More players (G6): with multiplayer.
- Blow timing at runners and breathing: shelved by Joe, code left in.

**Joe's open calls:**
- The gun-choice prices (noise, rounds, nerve) and the sizes of the gun's four happenings (v0.2.87).
- No grudge yet for having a weapon held on them.
- Witnesses helping; survivor against survivor; the reflex brain.
- Whether the generated upper-body clips go in the GitHub repo (kept out today).

**How to test:** `tools/autotest.sh` runs test buttons in the game with nobody at the keyboard (about 3 minutes a round). It refuses to run while a game is open. Steps `hour:12` and `place:4` make a scene the tests can rely on.

## In very simple words

- **A survivor's swing uses the game's own hit.** We tell the game "this person hit that zombie with this weapon, this hard". The game then does what it does for a player's hit: the stagger, the knock-down, the blood, the death and the corpse.
- **We work out the swing the way the game does for a player**: reach, how hard (weapon, skill, Strength, tiredness, breath, panic, pain), critical hits, what it costs in breath, wear on the weapon, and XP. The numbers come from the survivor's record, because that is where their skills live.
- **A zombie's bite is ours**, with the game's own odds. The game's bite code only works on a player and breaks on anything else (checked), so we play the bite on the zombie and roll what the game would roll: nothing, a scratch, a cut or a bite, on the part the game would pick, stopped by clothes as the game would.
- **Fight or run is a choice**, made from what they know: how many zombies, what is in their hands, how hurt, scared and out of breath they are. One ordinary careful person first; traits change it later.
- **Bare hands first** (shove, stomp), because that is what a player with empty hands has. Then pockets and bags, bites, bandaging, weapons they find, people against people, and guns last.
- Nothing new runs every frame, except one small read while a swing or a bite is actually in the air.

## Your calls so far that shape this (gathered from the notes)

| Call | When | Where it lands |
| --- | --- | --- |
| A zombie's hit does to a survivor what it does to a player. A bite always infects, a scratch by chance | Dec 18 | Stage 3 and 4 |
| An infected survivor who dies gets up as a zombie, by the world's own settings | Dec 18 | Stage 4 |
| Zombies go for players and survivors alike. Never pull a zombie off a player | Dec 18 | Already so; kept |
| Bites switch on only once survivors can fight back | Dec 18 | Shove and stomp are stage 1 and 2, bites stage 3 |
| Survivors are as like players as they can be: the game's rules and numbers | Dec 18 | Everything here |
| A baseline now, traits later: one small function per number a trait could change | Dec 18 | Every number below sits behind one |
| They only know what they could have seen or heard | Dec 19 | They fight the zombies they know of. One they never noticed bites them from behind, at the game's worse odds |
| Fighting is an option: when cornered, and before running when running costs more (one zombie, a weapon in hand, good health) | Dec 19 | Stage 6 |
| No "down and bleeding out": at no health they die, as a player does | Dec 21 | Kept |
| Your weapon hits wound them as one player's hit wounds another | Dec 21 | Built (v0.1.133). Stage 7 adds what they do about it |
| Stood on while down: a strength contest once fighting exists | Dec 20 | Stage 7 |
| Bodies stay solid | Dec 16 | Kept |
| Each new thing gets a one-press test | Dec 19 | A button per stage |
| Guns, ammo and reloading belong to Aftermath, not the core | Dec 16 | Changed on Dec 20: guns are in 0.2, as the last fighting stage (see "Joe's calls") |
| Group tactics (flanking, covering each other) come in the depth pass, after the core | Dec 18 | Not in this plan: one person fighting well comes first |

One correction to a number you remembered: a scratch infects **7 times in 100**, not 12. A cut (laceration) 25 in 100. A bite always. That is the game's code, so that is what survivors get.

## What the game gives us, and what it doesn't

Checked in the 42.23 jar (details and method names in `combat-facts.md`).

**It gives us:**

- The game's "hit this zombie" accepts any character as the one swinging, not only a player. Given a weapon, our body and a damage number it takes the health off, pushes the zombie back, plays the right reaction, knocks it down on a critical hit, kills it, leaves the corpse, and counts the kill.
- The reaction the zombie plays (head left, head top, uppercut, floor) is read from a variable on the one swinging, which the player's swing animations set. Our own animation rules can set the same variable, so the zombie reacts to the swing it was actually hit with.
- A weapon can be put in a zombie body's hand, and the game then sets the body's weapon kind (one-handed, two-handed, heavy, knife, spear) by itself.
- A melee swing never misses by chance. It is reach and angle only. So there is no hit roll to invent.

**It doesn't:**

- The game's bite on anything that is not a player throws errors (it asks the target for moodles and wounds a zombie body doesn't have). So the game's bite must never run against our bodies. One flag on our bodies, "zombies don't attack this one", stops it before it starts; the zombie can still come at them.
- The player's whole swing (picking who is hit, the damage sums, breath, weapon wear, XP) is closed to mods and assumes a player. We do those parts ourselves, from the same sums.
- A few bonuses in the hit are for players only (double push, half again from behind, five times on a floored zombie with a weapon), and the game reads skill and Strength off the body, where ours has none. We put those into the number we hand over, so the result matches a player's. The one-press test for stage 5 checks the health a zombie loses against the game's sum.
- A zombie we hit turns on our body as its own target. That is fine with the flag above, and it gives us the game's own chase for free, but our chase list must count "it is after one of ours" as ours, not as "after a player".

## What the other mods taught us (read only, nothing copied)

Full notes in `REFERENCE-NOTES.md`. The short of it:

- All of them play a swing as an animation of the player's on the zombie body, mark the moment of impact with an animation event, and the careful ones keep a clock as a fallback in case the event never comes. We already do this for smashing a window.
- The ones that use the game's own hit get stagger, knock-down and death for free. The one that skipped it had to rebuild all of that by hand, with retries for when a kill fails.
- All of them fake the zombie's bite in the same three steps: steer the real zombie, play a bite on it, roll at the moment of the bite. Two use the game's own wound odds. One has infection by the world's settings.
- **Traps they hit:** the engine takes the body back (stagger, fall, get-up, lunge), so never start or land a swing in those states. Timers counted in frames run fast on fast PCs, so count game time. A swing or bite that never starts or never ends needs a deadline. A zombie object gets reused for another zombie, so check it is still the same one before writing to it.
- **Where we differ on purpose:** their damage and health numbers are their own; ours are the game's. One makes fights easier or harder with a difficulty slider on hit chance; a player has none, so neither do survivors. One lets only three zombies bite at once; the game's own pile-on rule (dragged down by three) is what we use.

## The pieces

### 1. The swing engine (one for every kind of attack)

A shove, a stomp and a weapon swing are the same four steps:

1. **Start.** Only when the body is free: standing or walking, not staggering, falling, down, getting up or climbing. Face the target. Set the swing variable; our animation rule plays the player's own move for it.
2. **The moment of impact.** The animation sets a "hit now" variable at the point the player's does (a shove at 15% of the move, a swing at 25%, a stomp at 33%). A clock stands behind it: if the event hasn't come by then, the hit is resolved on the clock, and a swing that never ends is ended.
3. **Who is hit.** The game's test: within the weapon's reach, inside its angle, same floor, nothing in between. Up to the weapon's own count of targets, and only one when the world's "multi-hit" setting is off.
4. **The hit.** The damage number by the game's sum, then the game's own hit call. Then the costs: breath, weapon wear, XP, noise.

Rest between swings is the game's (a short wait set at the end of each move; longer for big weapons).

### 2. Bare hands: shove and stomp

- **Shove:** the game's bare-hands "weapon". Reach 1.1 tiles. No damage: a push back, and a knock-down by the game's odds (35 in 100, more with Strength, less when out of breath, loaded or panicked, a little more from behind). Up to 3 zombies at once with something in hand, 1 with empty hands, as for a player.
- **Stomp** (built in v0.2.17): on a zombie that is down, within reach. Damage by Strength and the shoes they are wearing (half barefoot), as the game sums it. One stomp in two lands on the head and counts three times: that is the game's own rule for a character that is not a player.
- A survivor stomps only when no standing zombie is close (2.5 tiles). A person doesn't look at their feet with another one coming.
- Whose zombie: one that is after them, or one they knocked down themselves. And only when the zombies on their feet that they know of within 8 tiles are no more than they would stand against (two armed, fewer when hurt, scared or winded, none with empty hands). So someone unarmed stamps only when it is the only one about.
- They walk up to it, stop, and stamp until it is dead or back on its feet. A flight that was under way is held back while they are at it; what they were doing is taken up again after.

### 3. Zombies hurt survivors

- **Reach:** a zombie that is after a survivor bites at 0.72 tiles (1.3 for a crawler), the game's distance, and the bite only lands if it is still within 1 tile with nothing between at the moment of the bite.
- **The bite itself** is the zombie's own animation, played on the real zombie by a rule of ours, with the moment of impact marked the same way as a swing.
- **Beating it off** (the game's "defended" bite): only from the front and with 3 or fewer on them. The chance comes from weapon skill, Fitness and Strength, less for each attacker and for being out of breath, tired or loaded. A win pushes the zombie back and nothing lands. A bite is also cancelled by a shove or a swing already on its way at that zombie, as in the game.
- **The roll** (the game's table): about 9 in 10 land on someone unarmed with one zombie in front. Of those roughly 6 in 10 are scratches, 3 cuts, 1 a bite. Each extra zombie, and being hit from the side or from behind (by the world's Rear Vulnerability setting), makes it worse. Thick Skinned and Thin Skinned count.
- **Where:** hands, arms, torso, head and neck by the game's odds; from behind the neck is likely; a crawler goes for the legs and misses half the time.
- **Clothes** on that part can stop it (the body's real clothes; the same check v0.1.133 uses).
- **What it does:** the wound goes on the record (the health module already has scratches, cuts and bites, bleeding, healing and dying). They flinch and cry out with the player's own pain voice.
- **Dragged down:** three zombies on them at once (two with strong zombies, six with weak, off if the world turns it off) and they are pulled down and killed, as a player is.
- The body itself stays unbreakable to the game, as now. The record takes the hurt, so nothing else can kill them by accident.

### 4. Infection and turning

- A bite always infects. A cut 25 in 100, a scratch 7 in 100. The world's Transmission setting can turn the last two off, or all of it.
- How long they have is the world's Mortality setting (instantly, up to one or two weeks; a few traits stretch or shorten it). Sickness caps their health lower and lower until it kills them. Worked out from time gone by, like the rest of health, so it is right far away and across saves.
- Dead of it, they fall as a player does, and get up as a zombie after the world's Reanimate time, in their own clothes. The person is gone from the save; a zombie is left.
- If the world has no infection, there is none.

### 5. A weapon in hand

- **Nobody starts armed** (Joe, Dec 20: "only what they find"). A survivor picks a weapon up when they see one, as they find food: by looking, in places they could have seen. So this stage comes after pockets and bags, and it brings the first small piece of scavenging: "that would make a weapon, take it".
- The weapon in hand is shown in the hand and saved on the record with its condition. Spares go in their pockets or bag.
- Swings use that weapon's own numbers: reach, damage, critical chance, speed, how many it can hit, how it wears.
- **How hard** (the game's sum): the weapon's damage, times skill with that kind of weapon, times Strength; less when underweight; much less when out of breath or tired (half, a fifth, a tenth); less when panicked or with hurt arms; three times on the head of a floored zombie; half again from behind.
- **Critical hits** by the game's chance (the weapon's own, plus skill, less for breath, load and panic), and a critical hit is what knocks a zombie down.
- **Costs:** breath for every swing and more for every hit, by weight and Fitness. The weapon can lose condition on each hit (Maintenance and skill slow it) and break; then it is bare hands. XP for the weapon's skill, Strength, Fitness and Maintenance, as a player earns it. A hit is noise, and zombies come to noise.
- Knife jaw-stabs and spear charges are special moves in the game. They come after the plain swing works.

### 6. Fight or run

Thinks only on news (a new zombie known, a hit taken, a kill, a level of panic or breath changing, cornered), plus the once-a-second look they already take while zombies are near. It is asked in the two places the flee code already keeps open for it: before running, and when cornered.

The baseline, one ordinary careful person. Every number is a function a trait can change later:

| Their state | They stand and fight when the zombies they know of within 8 tiles are at most |
| --- | --- |
| Empty hands | 0. They leave, as now. If one reaches them they shove it and go |
| A weapon in hand | 2 |
| Hurt (health under half), Frightened, or badly out of breath | one fewer |
| Terrified, or a fresh bite | 0 |
| Cornered, any state | They fight. There is nowhere to go |

In the fight:

- They wait for the zombie to come to them (saves breath, keeps their back clear), and swing when it is in reach.
- The target is the nearest one they know of; one already biting them comes first. They don't change target for a small difference.
- Two in reach at once: step back to face one at a time. Three: shove to make room, then leave.
- A floored zombie is finished only when no standing one is close.
- They stop and run when more arrive than the table allows, when they are hurt, when the weapon breaks, or when breath runs out.
- A zombie that hasn't noticed them is left alone. Avoiding still comes first; killing is for when avoiding costs more.

Loud noise and gunfire (brain review gap 7; Joe, Dec 20: build it with this stage): a fight makes noise, and "that will bring more" weighs on staying. An alarm or close gunfire makes them leave, not only turn to look.

### 7. People against people

Mostly self-defence. Robbery, grudges and groups at war belong to Interaction. One thing is in now (Joe, Dec 20: "some attack first"): a rare hostile nature.

- **Who attacks on sight:** it comes from the hidden personality numbers every survivor already has. A hot temper together with little kindness makes a hostile one, about 1 in 10, and only when they have a weapon. Everyone else leaves you be. One function decides it, so Interaction can take it over later with real reasons.
- A hostile one still weighs it up like anyone: they don't start on someone clearly stronger, and they break off when hurt.

- **You hit a survivor** (built: the wound). New: they choose. Fight back or run, by the same weighing plus their temper and nerve, and how the two of you compare (weapon, health). They remember who did it.
- **A survivor hits you:** the game's own hit on a player, so you get exactly what another player's weapon would give you: a random part, your clothes can stop it, a scratch, cut or deep wound by the weapon, and a knock-down on a critical hit.
- **A survivor hits a survivor:** the same wound rules on the record (already there for your hits).
- **A shove between people:** a stagger, and a knock-down by the game's shove odds for people (20 in 100, more with Strength).
- **Stood on while down** (your call): their Strength and health against yours. Strong and healthy, they throw you off and get up; weak or badly hurt, they stay pinned.
- A swing only hits who it was aimed at. No accidents with bystanders in the baseline. (Checked in the code, 2026-12-20: our blow is the game's hit called on the one target, after that target is checked again at the moment of impact. The game's own swing, which is what gathers several targets when the world's multi-hit setting is on, is never run for a body, so that setting cannot reach a bystander.)

**The plan for this stage (Dec 22, after the study; nothing built).** The game facts are in `combat-facts.md` section F, what the other mods do in `REFERENCE-NOTES.md` under "People against people".

**In very simple words.** Today you can wound a survivor, and that is all: they flinch, forget it, and can never touch you. After this stage they remember who hurt them, choose between fighting back and getting away, and their blows wound you by the same rules another player's weapon would. A rare few start it themselves.

**What the study settled.**
- A survivor's blow on you can be the game's own hit, called with the survivor's body as the one who swings: the game then rolls the wound exactly as for a player's weapon, makes you flinch, and knocks you down on a critical hit. No setting blocks it in single player. No other mod does it this way from a zombie body (two call only the wound roll), so it gets a proof button before anything is built on it.
- That flinch is harder on you than a player's would be: about a second and a half with no movement. To be seen in game before deciding whether it stays.
- Your hit on a survivor: the game's part of it can be stopped from inside the hit event. Worth doing, because today the game still rolls 1 in 30 for the body to become a crawler when you hit it.
- Survivors do not notice each other at all yet, only you. Survivor against survivor needs that first.
- Nobody else has anyone pinned on the ground: the strength contest is ours to invent.

| # | Stage | You will see | One-press test |
| --- | --- | --- | --- |
| H1 | **Proof: a survivor's blow lands on you** (built, v0.2.48) | Nothing in play. A button has the nearest survivor swing at you once | "Hit-me test": stand in front of one, Invisible off. PASS when the game wounded you (or your clothes stopped it) and you flinched; it names the part and the wound. Falls back to the wound roll alone if the full hit misbehaves, and says which it used |
| H2 | **Your hit, handled by us** (built, v0.2.51) | Hitting a survivor no longer lets the game play its zombie reaction on them: our flinch, stagger or fall, with a pause before they can be staggered again so nobody is stun-locked | "Struck test": the test strikes the nearest survivor as you would; PASS when they are wounded by the record, react once, and the body is neither a crawler nor after you as a zombie |
| H3 | **They remember** (built, v0.2.54) | "Show them" says who hurt them, how badly and how long ago. Others who saw it remember too. An accident is told from an attack | "Grudge test": PASS when the one struck, and one who watched, hold it against you, and one who could not see does not |
| H4 | **Get away, or fight back** (built, v0.2.59) | Struck, they weigh it: you against them (weapons, health), their temper and nerve. Some run from you and keep clear of you afterwards; some turn on you | "Self-defence test": PASS on the choice and its reason, both ways (the test makes them weak, then strong) |
| H5 | **Fighting a person** (built, v0.2.60) | One who chose to fight comes at you, swings when in reach, gives ground like against a zombie, and stops by the rule in your call 3 | "Duel test": PASS when they landed a blow on you and broke off as the rule says |
| H6 | **Shoves** (built: v0.2.61 your shove can floor them, v0.2.63 they shove you) | You shove one over by the game's odds for people; one right on top of you, or with empty hands, shoves you (a stagger, sometimes a fall, no wound) | "Shove-me test" |
| H7 | **Pinned** (built, v0.2.62) | Standing on someone who is down: their strength and health against yours | "Pinned test" |
| H8 | **A hostile nature** (built, v0.2.63) | A rare one (hot temper, little kindness, armed) starts it, after a warning, and not against someone clearly stronger | "Hostile test" |

Each stage touches the game, so each waits for the test of the one before. H1 comes first because everything after H4 rests on it.

**v0.2.51, Dec 22: H2, your hit handled by us** (`RT.onWeaponHit`, `RT.struckTest`). Inside the hit event, on every hit on one of our bodies, `target:setAvoidDamage(true)`: the game checks that flag right after the event, returns 0 and clears it, so its zombie reaction, stagger, knock-down, target change and crawler roll never run. Ours instead, by the rule for a player who is hit: a flinch (its own pause, 1.2 s, so a run of blows cannot lock them), and on your critical hit a knock-down (onto the back from the front, forward from behind). The wound rules are unchanged. The Struck test: one blow, 30 more that only ask for the stop (so the crawler roll would have had its chances), one critical blow; then it checks the wound, the flinch, the fall, and that the body is no crawler, not after you, and lost no health of its own. The test window has a new page, People, for this stage's tests (the Fighting page was full). Not yet: shoves knocking them over by the game's odds (H6); the hit sound and clothing holes the game still makes itself.

**Joe's Struck test at v0.2.51: PASS** (a bruise on the neck, flinched, knocked down, no crawler, not after him). Then, hitting one himself: "when they get hit, they dont use human animations, they use zombie ones". The test had not looked at that, and could not: it called the game's hit directly, and the zombie reaction comes from the player's swing code before the hit.

**v0.2.52: the zombie reaction is taken off.** While it sums the damage, the game's swing works out a zombie hit reaction ("HeadLeft", "Uppercut" and so on, or a stagger when it finds none) and puts it on the body, before the hit event. Stopping the hit left it there, and with the rest of the game's hit gone nothing replaced it. Now, inside the event, a weapon's blow has the reaction and the stagger cleared, and the console says what was taken off. A shove keeps the game's stagger (our human stagger rule plays in it) until H6. The Struck test now puts a zombie reaction on the body before each blow, as the real swing does, and FAILs if it is still there after. Not proven from here: that this was the animation he saw; his next few hits and the console line will say.

**Joe at v0.2.52: "animations just dont seem...., right".** The console showed v0.2.52 changed nothing for melee: the game only works out a zombie reaction for firearms (`processHit` is behind `isRanged`), so nothing was on the body to take off (the clearing stays, for guns). What plays on a melee hit is ours: the player's one flinch. Asked what looked wrong: "Same every time" and "Jerky or stiff". And: "maybe time for custom ones?"

**v0.2.53: what can be done with the game's own clips.** The flinch now goes with what they hold (the game's two-handed and heavy flinches, front and behind, standing and walking: eight new rules on `HNHold`, set in `Bump.flinch` from `Bump.holdHook`), and every flinch rule blends out over 0.2 s as the player's own does (ours had no blend out, so it snapped back). **What the game does not have:** a different flinch by where the blow lands (head, gut, arm, leg) or by how hard. It has one human flinch per held weapon and no more. That variety needs clips of our own. Open, Joe's call: custom hit-reaction clips.

**v0.2.54, Dec 22: H3, they remember** (`HN_Grudge.lua`, `RT.struckBy`, `RT.grudgeTest`).
- On the record, per person who harmed them: how strong, since when, how many times, done to them or seen, and the worst of it in words. Worked out when asked; nothing ticks.
- How much: the health the blow took off the part, plus 5 / 10 / 25 / 30 for a scratch / cut / deep wound / bullet (a bruise adds none), 3 when clothes stopped it, 5 more for a knock-down. One who saw it: half. Seeing you kill someone: 60.
- Who saw it: every survivor who sees you at that moment and is awake. Survivors do not notice each other yet, so "saw it" is "saw you do it". The one struck always knows it was you.
- Accident (his call 1): a zombie within 2 tiles of the one hit, on their floor. Let go, by the one hit and by watchers. The same again inside an hour is not believed.
- Fading (his call 2): a straight line over two weeks x (strength / 20), never less than three and a half days; half of whatever is above 40 never goes.
- Any trust in you (the test-only flag) is dropped. Nothing else acts on a grudge yet: that is H4.
- A push on someone standing is not held against you yet (H6). A stomp on someone down is.
- "Show them" lists it. The Grudge test strikes the nearest survivor twice with two stand-ins on paper looking on (one sees you, one does not), then puts back what they thought of you.
- Taken as the plan had them, his to change: the numbers above; that the one struck always knows who did it, even from behind.

**Two animation reports while H3 was being built (Dec 22), not yet solved.** "they dont take animation hits when on the ground": by design so far (no flinch while down), and the game has no human clip for being hit on the floor, so a real one needs a clip of our own. "when you push, they have zombie animations": not found by reading the game's code (the after-hit reaction routine is multiplayer-only; the swing code sets no reaction for a melee hit). So v0.2.54 adds a **hit trace**: for 2.5 s after a blow, push or stomp of yours lands on a survivor, the console gets a line each time the body's animation state, game state, hit reaction or flags change. His next push will name the state that plays the zombie move.

**Joe's Grudge test at v0.2.54: PASS** (struck 15 "somewhat", 5 a week on; the watcher 7; the blind one nothing; the second blow let go as an accident). H3 works in game. Then: "i hit and pushed the npc and neither seem right for animations".

**v0.2.55: the push and the heavy blow, from the hit trace.** The trace showed every push and blow as "idle / ZombieIdleState ... our flinch": no zombie state at all, only our flinch on the spot. The reason was found in `IsoZombie.hitConsequences`: that is where the game calls `processHit` for a melee hit (a zombie reaction, or a stagger when there is none). It is inside the part we stop since v0.2.51, so a push lost its stagger and a blow lost its knock-back. Now ours (`Bump.stagger`): the direction away from you, a force, the side it came from, and the game's stagger flag, so the body goes into the game's stagger state where our human stagger rules play. A push: force = your shoving strength (1 at most). A weapon blow: if the weapon knocks back at all, its push-back number is the chance and the force (knife 0.01, bat or hammer 0.5, sledgehammer 1); otherwise the flinch. Critical hit: the knock-down, as before. No second stagger while one plays. Still open: hit while on the ground (no human clip exists), and one flinch clip per held weapon.

**v0.2.56: a push by strength** (Joe: "pushing shouldnt always push them soo far back. shoould be a strength difference"). `Bump.pushForce`: 0.5 at even Strength, 0.1 for each level you have over them (or under), between 0.05 and 1. That one number is the chance they are sent back and how far, the same way a weapon's push-back is used; otherwise they stand their ground and flinch, and the console says which with the odds. The hook is where their state (hurt, tired, braced) and traits go later. Not checked in game yet: that the game's stagger really travels less at a lower force (the trace will show the state, not the distance).

**Joe at v0.2.56: "i pushed him,. barely moveed. hit him with a hammer, he flew back".** The log: both pushes rolled "stands their ground (50 in 100)" and flinched; both hammer blows staggered for about 2 s, the whole move. **v0.2.57:** the distance of a stagger is how long the game's stagger state lasts (it moves the body by the move's own steps; `StaggerBackState`, 30 units a second, the game's own 20 to 30). We had given every stagger the full 58 units, about three tiles. Now 10 + 30 x force units (`Bump.staggerUnits`): even strength or a bat 25, full force 40, and they have their feet again 0.3 s after. And a push always moves an equal or weaker one; only someone stronger than you can stand their ground (`Bump.pushChance` = force / 0.5 below even). Not confirmed in game: that the move's steps are even along its length (if the first part barely travels, the short ones will look like a rock on the spot).

**v0.2.58: Fitness in a push** (Joe: "fitness should be a modifer too"). `Bump.pushForce` adds 0.05 for each level of Fitness you have over them (or under), half what a level of Strength counts. The half is ours, his to change (`Bump.PUSH_FIT_STEP`).

**v0.2.59, Dec 22: H4, get away or fight back** (`HN_Defend.lua`, `RT.defendTest`). Joe on v0.2.58: "thats a logic thing so im not gonna test it. lets move onto the next thing for combat".
- **When:** each time a blow of yours is held against them (never for one let go as an accident).
- **The weighing** (`Defend.weigh`, positive = fight): temper and nerve 0.4 a point from 50; their weapon's top damage against yours x 15, 20 at most either way; empty hands -30; health against yours x 0.3; Strength plus half Fitness against yours x 3; anger 0.2 a point held, 15 at most; already frightened -15. Held against a line at 0 blurred by 10 either way (`HN_Grey`, "defend.fight"). The reason given is the two parts that weighed most their way; "a close call" inside the blur.
- **What they read off you:** your weapon in hand, your overall health, your Strength and Fitness. Taken as slight god's-eye: they have just been hit by you and are looking at you. His to change.
- **Getting away:** legs of 10 tiles straight away from you (to either side if blocked), at a run, until 14 tiles from where they last saw you or 15 s without seeing you. Running from zombies comes first. Then, while the grudge lasts, they keep 7 tiles clear when they see you nearer (a walk; a run if you are within 4).
- **Turning on you:** marked and facing you. Nothing more until H5.
- "Show them" says what they did and why. The Self-defence test strikes the nearest survivor once made weak and once made strong (the test supplies the numbers), and puts back what they thought of you. The Struck and Grudge tests now also put that back and stop them acting on the tests' blows.
- Not in yet: witnesses doing anything; other goals (hunger, sleep) can still pull at someone getting away between legs; unarmed fighting back (H6).

**Joe's Self-defence test at v0.2.59: PASS** on the second survivor (made weak: got away, 2.7 tiles to 11.5 in 4 s, "empty hands, hurt worse than you"; made strong: turned on him, "the better weapon, the stronger of you two"). The first one died of the test's second blow after about twenty hammer blows over the day's tests. H4 works in game. Joe: "yes, goijng to smoke. stack some things if possible".

**v0.2.60, Dec 22: H5, fighting a person** (`Defend.fight`, `RT.duelTest`). One look a second (the flee job), only for someone turned on you:
- Zombies, the floor and sleep come first.
- Stand down when: nothing is held against you any more; you are down (on the floor, knocked down, dead); or you have backed off, which is 6 tiles away or out of their sight for 3 s running (coming back in between starts the count over). His call 3.
- Out of their weapon's reach: they come to where they see you (a run from 4 tiles, else a walk), planned again when you have moved a tile.
- In reach: stop, face you, swing (`Fight.strike`, the blow proven in H1), resting between swings as after any swing.
- Nothing in hand any more: they weigh it again, and with empty hands that nearly always means getting away.
- Struck again mid-fight they weigh it again like anyone struck, so a fight can turn into flight.
- Not in: giving ground mid-fight as they do against a zombie; fists (H6); one look a second means up to a second before the first swing.
- The Duel test makes the nearest survivor (who must see you) strong, hands them a bat if needed, strikes them once, waits for a blow of theirs to land on you, then tells them you have backed off and waits for them to stand down.

**v0.2.61, Dec 22: H6, first half: your push can floor them** (`Bump.shoveDownChance`, `RT.shoveOverTest`). Stacked behind H5 while Joe was away; it does not lean on H5. The game's rule for a shove on a person: 20 in 100, + 2 a level of the pusher's Strength, - 5 a level of the pusher's Endurance moodle and of Heavy Load, - 1.3 a level of Panic, + 5 from behind. Ours differs in one thing, from his calls on pushes: the Strength is yours over theirs (2 a level) and Fitness the same at half (1 a level), so even build is the game's plain 20. Rolled before the push-back; not on someone still reacting to the last push. Onto the back from the front, forward from behind. Being shoved over is held against you (8) and they choose what to do about it; a push that only moves them is still not held. The Shove-over test fixes the odds at none, then certain. **Second half, not built (it leans on H5, untested):** a survivor shoving you (right on top of you, or with empty hands): a stagger, sometimes a fall, no wound.

**v0.2.62, Dec 22: H7, pinned** (`Bump.pinChance`, `Bump.stoodOn`, `Bump.throwOff`, `RT.pinTest`). Stacked while Joe was away; it does not lean on H5 or H6. While a player stands within 0.6 of a tile of a survivor who is lying on the ground (the check `HN_Block` already made twice a second), they try once every 2 s. Their build (Strength plus half Fitness) x their health share against yours x yours: 50 in 100 at even, 10 in 100 a point, nothing at 5 points under, certain at 5 over. It works: the game's own stagger starts on you (bump type "stagger", pushed back if they are in front of you, forward if behind; no fall, so none of the game's fall penalties) and their lying time is ended so they get up. It fails: the console says once that they are pinned, with the odds, or that they are too weak or too hurt. The Pinned test puts the nearest survivor on the ground, then acts as if you stood on them with the odds fixed at none and at certain. Not confirmed in game: that this stagger recipe plays on a player who is standing still (it is the game's own for a push, and close to the bump we already start on a player who runs into someone).

**Joe on v0.2.60 to 62, Dec 22: "flying colors".** The log agrees: Duel PASS (turned on him, first blow after 2.9 s, two more, stood down when he went down), Shove-over PASS (his real chance on her 18 in 100), Pinned PASS (her real chance 33 in 100 a try; the stagger started on him). H5, H6 first half and H7 work in game.

**v0.2.63, Dec 22: H6 second half and H8.**
- **They shove you** (`Fight.shoveAt`, `landShovePerson`, `Fight.shovePersonChance`). The shove move they use on zombies, aimed at a person, no wound. When it lands: a stagger (the game's stagger on a player, the recipe the Pinned test proved), or a knock-down (`setKnockedDown(true)`, from behind told to the game) by 20 in 100 + 2 a level of Strength they have over you + 1 a level of Fitness - 5 a level out of breath and of load - 1.3 a level of panic + 5 from behind. Nothing if you are already reeling. In the fight (`Defend.fight`): one who turned on you with empty hands shoves; an armed one shoves when you are within 0.7 of a tile; one who loses a weapon they had still thinks again.
- **A hostile nature** (`Defend.hostile`, `Defend.hostility`). His calls: about 1 in 10, by personality, armed only; a warning first; not against someone clearly stronger; may keep going. Who: a per-person roll fixed for life (`HN_Dice`) under 0.10 x (1 + (temper - kindness) / 50), between 0 and 3 times: none of the mild and kind, about a third of the hot and unkind. Start: armed, sees you within 7 tiles, no zombie within 8 of them, not walking somewhere, does not trust you, a game day since the last time, and the fighting-back weighing comes out for fighting (blurred, "defend.hostile"). Warning: they face you, "squares up to you. Back off." over your head, 5 s. Out of their sight or 7 tiles off in that time: let go. Else they come at you. A hostile fight ends when you are out of their sight for 15 s (backing off in sight does not end it), or when you are down unless their kindness is under 25, or when you are dead. "Show them" says who is hostile.
- Tests: Shove-me (odds fixed at none, then certain), Hostile (treated as hostile; weak: nothing; strong: warning, then they come; called off before a blow).
- Taken as ours, his to change: 7 tiles, 5 s, a day, kindness 25, the shape of the roll. Not in: a spoken warning (voices are few; that is Interaction), survivors hostile to each other (his call 4), a hostile one remembering you got away.

**Joe's tests at v0.2.63.** Hostile PASS (weak: left alone; strong: warned, came at him 5.9 s later, called off). Shove-me: the first shove worked in game ("shoves you back", from 0.9 tiles), then NOT RUN: the stagger had carried him out of reach and the second shove could not start. A fault in the test, not the shove. **v0.2.64:** for the second shove the survivor walks up to you first, and the test allows 25 s.

**Joe's Shove-me test at v0.2.64, Dec 23: PASS** (shoved back from 0.6 tiles; she stepped up; shoved over; no wound either time). With that, every step H1 to H8 has passed its test in game.

**Stage 9 (people against people) is built end to end, H1 to H8, and tested in game.** Left in the combat plan: stage 10 guns, stage 11 the wrap-up. Open from this stage, his call: custom clips (one flinch per held weapon, nothing when hit on the ground), giving ground mid-fight, witnesses acting on what they saw.

**Joe's calls for this stage (settled Dec 22).** Already his from Dec 20: some attack first, by personality, about 1 in 10, armed only; guns come after this.

1. **One hit:** accidents are forgiven. If a zombie was right there when you swung, they let it go; otherwise one hit is an attack.
2. **Grudges fade with time:** over about two weeks of game time, slower the worse the wound; a really bad one never fully goes.
3. **Someone only defending themselves stops when you back off or go down.** They defend, they do not finish you. A hostile one is different and may keep going.
4. **Survivor against survivor is later, with Interaction.** This stage is you and them (others who saw it still remember, H3).

Taken as the plan had them, unless he says otherwise: they can kill you, by the game's own wound rules, with no mercy rule; a hostile one gives a warning first.

**v0.2.48, Dec 22: H1, the proof** (`Fight.strike`, `landPerson`, `RT.hitMeTest`). A weapon swing aimed at a person runs on the same swing engine as any other; at the moment of the blow, after reach is checked again, it calls `player:Hit(weapon, body, damage, false, 1)`. Kept to, from the jar: never "ignore damage" (that branch throws for a body); the body's reaction name cleared if it is "Bite"; "from behind" told to the game by us (it does not work it out on this path); the critical flag set for the call and taken off after. If the call throws: the wound roll alone and a flinch set by hand, and the console says so. The test reads all 17 of the player's parts before and after and names what changed. Nothing in play calls it. What the test will tell us: whether the full hit works from a body at all, how the long flinch feels (about a second and a half with no movement, harder than player against player), and whether a blunt weapon cuts.

**Dec 22, Joe's Hit-me test at v0.2.48: PASS twice.** The game's own hit works from a survivor's body: a scratch on the neck and a flinch, then a critical hit, a laceration on the upper torso and a knock-down. H1 is proven. Two things felt wrong to him: "sounds dont line up with what they are hitting me with, and i took a laceration from a baseball bat".

**v0.2.49, Dec 22: blunt weapons and skin; a weapon's own sounds.**
- The cut was the game's own rule (every blunt weapon: a cut 1 in 4, else a scratch). Joe: "a regular baseball bat shouldnt cut you. but a spiked one, or a crowbar, etc can because of how it can hit you. look at the different items and assign a rule for each". All 190 blunt weapons were looked at and sorted (`Health.bluntKind`): smooth 0, slight 0.2 (claw hammer, pipe wrench), edged 0.35, spiked 0.8: the chance the skin breaks (`Health.skinChance`, the one hook). The numbers follow his notes ("don't make it binary": bat 0, pipe wrench 0.2, crowbar 0.35, nailed bat 0.8). When the skin breaks, the game's roll stands.
- At you: the game's hit still runs (hurt part, pain, flinch, clothes); when the skin should hold, the cut or scratch it left is taken off again and bleeding put back as it was (`skinRead`, `skinMend`). At a survivor (your weapon): the wound kind "bruise", damage and no wound.
- Sounds: nothing was played at all. The game makes a weapon's swing and hit sounds on the attacker's side, and a body is never the game's attacker. Now the weapon's swing sound as a swing starts and its hit sound as it lands, at zombies and at people (`Fight.swingSound`, `Fight.hitSound`).
- **Joe's test at v0.2.49: the bruise works** ("hurt on the right thigh", "so the skin held"), then: "works, but i dont take flinches animations".
- **v0.2.50: the flinch.** The game was setting the flinch and the test believed it, but nothing played. A standing player goes into the flinch only when the switch `hitpvp` is false, and an unset switch fails that check (it is neither). The game sets it false on a zombie's attack and true on a player's; on a weapon hit from anything else it sets nothing. We set it false before the blow. The Hit-me test now looks a quarter second after the blow at what the player is actually doing, and FAILs if it is not a flinch or a fall.
- **Joe's test at v0.2.50: "succcess".** The flinch plays. H1 is done.
- From his notes, not built, for later: a hard blunt blow breaking a bone or stunning; the swing's force and the part hit scaling the chance; a stomp (a boot) still uses the game's blunt rule.

### 8. What fighting does to them

- Hurt arms hit softer and slower (the game's pain rule). This is the "worse aim from arm wounds" the health plan left for fighting.
- Being bitten or hit is a fright (panic, by the game's figure where it has one).
- A fight is remembered as a dangerous place, like any spot they fled from.

### 9. Pockets and bags, bandaging, guns (added by Joe's calls, Dec 20)

Three stages joined this plan when Joe went over the calls. Each gets its own read of the game's rules before it is built, and its own short design section here at that time. What is settled now:

- **Pockets and bags** (the carrying half of the health plan's gear stage). What a survivor carries is real items, saved with them, with the game's own weight limit and bag sizes. They pick things up that they have seen. It comes before bites, so bandages are already in their pockets when treatment is built.
- **Bandaging** (the health plan's stage 5), straight after bites and turning: they bandage, disinfect and stitch themselves with what they carry, as a player does, and look for what they lack.
- **Guns**, last. A change to the Dec 16 call that left them to Aftermath. The game does roll hit or miss for a shot (aim, distance, movement, light), which melee doesn't, so guns need their own facts read: aiming, the hit roll, ammo and reloading, jams, and how far a shot is heard. Guns are found, like any weapon.

### 10. Pockets and bags: the design (stage 3, built in v0.2.4)

Read from the 42.23 jar before building; method names are in the header of `HN_Carry.lua`.

- **Where it lives:** on the survivor's saved record, like health. Each thing they carry is one small entry: what it is, its weight, how worn it is, uses left, and for food its age and how much is left. The real item is made again from the entry only when the game needs one: on the floor, on their corpse, later in their hand. The body is thrown away when you leave, so nothing can be kept in it.
- **Not kept:** what is in a bottle, and anything another mod wrote on an item. Those come back as new.
- **How much they can carry** is the game's sum for a player: 8 times a share by Strength (12 at Strength 5, 6 at 0, 20 at 10), less 1 or 2 when hungry or thirsty, then half again for Strong, a quarter more for Stout, less for Feeble and Weak.
- **A bag on the back** counts as the game counts it: 0.3 of the bag itself, and what is in it less the bag's weight reduction. It holds its capacity (more for Organized, less for Disorganized). The first wearable bag they pick up goes on their back; after that, things go in the bag if they fit, else in their pockets.
- **Heavy Load** is the game's moodle: over 1, 1.25, 1.5 and 1.75 times what they can carry. It makes running cost 1.5, 1.9, 2.3 and 2.8 times the breath.
- **Baseline:** a careful person takes nothing that would put them over what they can carry.
- **Picking up:** walk to the thing, stand by it a second, and it leaves the floor the way the game's own pick-up takes it. A fright drops the errand.
- **Dying:** everything they carry is handed to the body, so the corpse has exactly that.
- **Not yet:** choosing what to pick up (one hook, used first by bandaging and weapons), taking from cupboards, the bag showing on their back, dropping and giving things, what is in bottles.
- **What A-Life does** (read 2026-12-20, Joe: "a-life does this pretty well"; notes in `REFERENCE-NOTES.md`): the other way round. Real items in the body while it is loaded, and a small saved list when it unloads (only weapons and things marked as scavenged; no food age, no bag contents). Taken from it: wipe the body's death list before handing over, because the game reuses zombie objects. To take when their stage comes: its way of choosing what to loot (a score per kind, more for what they want right now, one thing per trip, a claim on the target so two don't go for one thing), searching a cupboard with a pose for a few seconds, showing a bag by adding it to the body's clothes, and ammo as a number that becomes real rounds only on the corpse.

### 11. Pressure, and the fighting walk (Joe's idea, Dec 20; the number built in v0.2.14, the fighting walk in v0.2.20, pressure making the choice in v0.2.26)

Joe: "i want npc's to have a sort of pressure system when fighting. as they are fighting, pressure rises depending on the situation. more zombies after them, more pressure. they kill zombies, relieves some pressure. negative moodles adds pressure. being in a group slows pressure. they also backpedal as players do when fighting, real players typically walk backwards while in the aiming stance, swing, and keep walking back. only turning to get full walk speed when they are recouping stamina, or creating distance."

**In very simple words.** Every survivor in a fight has one number, 0 to 100: how badly this fight is going for them right now. Low, they hold and fight, walking backwards with the weapon up, hitting what comes into reach. Higher, they turn round, open a gap at full walking speed, then turn and face them again. Too high, they give the fight up and leave by the ordinary rules. It takes over from the fixed "armed: at most 2 zombies" table of piece 6, with its starting numbers set so an ordinary armed person still comes out about there.

**Pressure is not panic.** Panic is the game's own moodle (how frightened they are, built in v0.1.69, the game's numbers). Pressure is ours: a player has no such number, they decide for themselves. Panic feeds it, harder than anything else that speeds it up: the more frightened they are, the faster pressure builds, so a panicked person reaches "leave" quickly while a calm one in the same fight holds. That takes the place of the old fixed rules ("Frightened: one fewer", "Terrified: none"); nothing says "a terrified person never fights", the speed does it. Brave, Cowardly and nerve already work through panic, so they count here without rules of their own. It lives only while there is a fight, falls away in seconds after, and is not saved.

#### How it moves

Once a second, for a survivor with a zombie after them:

- **The weight on them:** each zombie they know of that is after them counts 1 within 3 tiles, a half out to 8 tiles. A zombie they know of nearby that has not noticed them counts a quarter. (Since v0.2.36 each also counts times what they make of it, piece 12.) A sprinter counts half as much again; a crawler half.
- **What they can carry:** bare hands half a zombie; a weapon in hand one and a half; a little more with skill in that weapon and with a long weapon (a spear keeps them further off).
- **More weight than they can carry:** pressure rises, 6 a second for each zombie over. **Less:** it falls, 4 a second. So one zombie against an armed person eases off; two close builds slowly (the first line in about 13 seconds, unless one dies: a kill takes 15 off); five close breaks them in about 3 seconds.
- **Things that happen** move it in one go (the table below): a kill takes 15 off, a bite puts 30 on.
- **How fast it builds** is then made quicker by bad moodles and slower by company, nerve and experience (the table below). Only the building is changed, never the falling.
- **A thing that happens lands at once**, not at the next second: the number is changed, kept between 0 and 100, and the band looked at there and then, so a bite can break them in the same moment. Each thing is added in one place in the code, where it happens, so nothing is counted twice. Two bad things in one moment (bitten and dragged down) both count: that is the worst moment there is.

Every number here is a starting guess and sits in one function a trait can change later.

#### Their own make-up (Joe, Dec 21: "NPCs should have unique pressure signatures. Either having more or less, and/or losing or gaining at different rates")

Built in v0.2.14. Every person has three hidden numbers of their own, rolled once when first needed and saved with them, most people near the middle:

| | What it changes | From | To |
| --- | --- | --- | --- |
| **Takes** | Where their lines sit: how much pressure they can hold before they act on it | x0.7 (making distance at 28, broken at 49) | x1.3 (52 and 91) |
| **Builds** | How fast it goes up for them: every second, and every thing that happens (a bite is 30 for most, 15 to 45 across people) | x0.5 | x1.5 |
| **Sheds** | How fast it comes off them: every second, and every relief (a kill is 15 for most, 7 to 22) | x0.5 | x1.5 |

So in the same fight, with the same traits and the same weapon, one person gives up in a few seconds and another stays four or five times as long. The three are apart from each other: someone can take a lot but shed slowly (holds long, then stays rattled), or build fast and shed fast (jumpy, but back at once). They are plain rolls for now, each the mean of two dice so the ends are rare; traits and personality do not lean them yet (nerve already counts, through panic). "Show them" and the Pressure test print a person's three numbers and their lines.

#### What moves it (Joe: "extrapolate other situations")

"Now" = can be built on what is in the mod today. The rest is a hook left open for the stage named.

| | What | When |
| --- | --- | --- |
| **Rises while it lasts** | Zombies after them, by how near (above) | Now |
| | Zombies on two sides of them; more on three (the sides count the flee rules already keep) | Now |
| | A zombie they know of behind them | Now |
| | Nowhere to step back to: a wall, a corner, a fence at their back | Now |
| | Bleeding; health under half; a fresh bite | Now |
| | Bare hands | Now |
| | An alarm or gunfire sounding close ("that will bring more") | Now |
| | Dark: night with no light, where they see little | Now |
| | Lying on the floor with a zombie on them | Now |
| | The noise of their own fight drawing more | Their own gunfire: built v0.2.87 (weighs as a loud noise, once). Blows: left out, see "Where combat stands" |
| | A person fighting them counts more than a zombie; a gun pointed at them, far more | Stages 9 and 10 |
| | Fire close by | When fire is built |
| **Goes up in one go** | Bitten 30, cut 20, scratched 12; a bite beaten off 5 | Now |
| | Hit from behind, or a zombie turns up within 3 tiles that they had not seen: 10 | Now |
| | The weapon breaks: 20 | Now |
| | Knocked or dragged down: 40 | Now |
| | A gunshot close by: 10 | Now |
| | Someone they trust goes down in sight: 25; someone turns in front of them | Groups |
| | The gun runs dry 8; a jam 10; nothing left to load 15 | Built v0.2.87 |
| **Falls** | Less on them than they can carry: 4 a second | Now |
| | A kill: 15 off. A zombie put on the floor: 6 off | Now |
| | A gap opened (the nearest is 6 tiles off or more): falls twice as fast | Now |
| | The last one they know of dead, or a door shut between them: falls 10 a second | Now |
| | A wound bandaged: 5 off | Now |
| | A friend arriving: 10 off | Groups |
| | Reloaded: 8 off | Built v0.2.87 |
| **Builds slower** | Someone they trust in sight within 10 tiles: a quarter slower each, to half at most. Today nobody trusts anybody except through the Ally test; groups plug in here | Hook now, real with groups |
| | Brave, high nerve, Desensitized: through panic only (they panic less or not at all, so they get less or none of panic's speed-up). No rule of their own, or they would count twice | Now |
| | Months survived, as panic calms faster with them | Now |
| | Skill with the weapon in hand | Now |
| | Zombies killed in their life (a count we would start keeping) | Now, small |
| | A doorway, fence or window between them and the zombies, so only one comes at a time | Later (needs a read of the ground) |
| | A gun in hand with rounds in it; thick clothes or armour | Stage 10; later |
| **Builds faster** | **Panic, the strongest of these** (Joe, Dec 20: "a panicked person gets pressure fast which makes them want to leave the fight"): Nervous a quarter faster, Alarmed half as fast again, Frightened twice as fast, Terrified three times | Now |
| | Each level of another bad moodle, a tenth faster: out of breath, Pain, Tired, Heavy Load, Sick; Hungry and Thirsty count half | Now |
| | Cowardly, low nerve: through panic only, as above | Now |
| | Hurt arms (the swing is weaker) | Stage 11 |
| | Afraid of blood, while bleeding or bloodied | When that trait is built |
| | Alone at night | Now |

#### The brainstorm (Joe, Dec 21: "brainstorm all the ways pressure can be affected. it can be any combination of things")

How they combine: everything that is **around them** is added up on one side of a scale, everything they can **carry** is on the other. The difference sets which way pressure moves; **how fast** is multiplied by their state; **shocks and reliefs** land on top at once. So nothing needs a rule of its own for "both at once": one zombie eases off, the same one in the dark with a wall at their back builds. Sizes are in zombies (weight), times (speed) or points (at once). All are starting guesses.

| | What | How much | State |
| --- | --- | --- | --- |
| **The zombies** | After them within 3 tiles / out to 6.5 / out to 8 / not noticed them | 1 / 0.5 / 0.25 / 0.25 | In |
| | Sprinter / crawler / lying on the floor | x1.5 / x0.5 / 0.25 | In (the floor: v0.2.26) |
| | From two sides / three or more | 0.5 / 1 | In, v0.2.26 |
| | Each one after the first within arm's reach | 0.5 | In, v0.2.26 |
| | One of them behind them while others are in front | 0.25 | In, v0.2.26 |
| | Several heard and not seen / many | 0.25 / 0.5 | In, v0.2.26 |
| | One that does not go down after many blows; one much bigger or stranger; a fast one seen moving | up to 2 | Piece 12 |
| | One they knew when it was alive; a child; one wearing a friend's clothes | a shock, 15 to 30 | Idea |
| | One on fire coming at them | 1 | When fire is built |
| **The place** | Back to the wall / on the ground | 0.5 / 1 | In, v0.2.26 |
| | Too dark to see well | 0.25 | In, v0.2.26 |
| | An alarm or gunfire in the last 10 s | 0.5 | In, v0.2.26 |
| | A doorway, window or fence between: one at a time | half the weight | Idea, wants a read of the ground |
| | A way out they know of right behind them; a car with the key in it | 0.25 less | Idea |
| | Indoors in a small room; thick trees; fog; heavy rain | 0.25 | Idea |
| | High ground, stairs, a roof only reached by a rope | 0.5 less | Idea |
| | Their own home behind them; a place they know well | they hold longer: lines x1.1 | When homes are built |
| | A place where somebody died in front of them | 0.25 | Idea |
| **Their body** | Health under half / bleeding / a fresh bite | 0.5 / 0.25 / 1 | In |
| | Hurt arms, hurt legs | a tenth faster each | In, v0.2.26 |
| | Out of breath, tired, heavy load; hungry and thirsty half | a tenth faster a level | In |
| | Pain, sick, drunk (drunk: slower to build, and it should be), wet and cold, painkillers | a tenth a level either way | When those moodles are built |
| | Knows they are infected: nothing left to lose, or falling apart | by nerve | Idea, a good one for personality |
| **Their gear** | Weapon in hand / bare hands / long / skill with it | 1.5 / 0.5 / +0.25 / +0.05 a level | In |
| | A weapon about to break | 0.25 less | In, v0.2.26 |
| | A spare weapon on their belt; thick clothes or a helmet | +0.1 to +0.25 | Idea |
| | A gun with rounds / the last magazine / a jam | +1 / a shock 10 / 20 | Stage 10 |
| | A light in hand in the dark | takes the dark away | Idea |
| **Their head** | Panic: Nervous to Terrified | x1.25 to x3 | In |
| | Their own make-up: takes, builds, sheds | x0.5 to x1.5 | In |
| | Zombies killed in their life | up to +0.25 | In, v0.2.26 |
| | Months survived | up to a quarter slower | In, v0.2.26 |
| | Alone in the dark | a tenth faster | In, v0.2.26 |
| | Shaken from the last bad fight | pressure starts at, and stays over, up to 25; takes on up to two fewer | In, v0.2.27 |
| | A run of wins today | lines x1.1 | Idea |
| | Depressed, bored, stressed for days; no sleep; a smoker with none | a tenth faster | When mood is built |
| | Temper, caution, kindness (stays for someone), ambition | leans the make-up | Joe's call 6 |
| **People** | Someone they trust within 10 tiles | a quarter slower each, half at most | In, v0.2.26 (only the Ally test makes trust today) |
| | A friend bitten, down, turned, or running away and leaving them | a shock, 15 to 30 | Groups |
| | A friend's kill; a friend coming to help | 5 to 10 off | Groups |
| | Someone weaker to protect: a child, a hurt friend behind them | does not break, but builds faster | Groups, a good one for kindness |
| | A leader calling "hold" or "run" | moves their lines for a moment | Groups |
| | A stranger watching; an enemy near; a gun pointed at them | 0.5; 1; 3 | Stages 9 and 10 |
| **Shocks** | Bitten / cut / scratched / a bite beaten off | 30 / 20 / 12 / 5 | In |
| | Knocked down / the weapon breaks | 40 / 20 | In |
| | Hurt from behind / one right beside them, unseen / back suddenly to the wall / a gunshot | 10 each | In, v0.2.26 |
| | A swing that misses three times running; a zombie that gets back up | 5 | Idea |
| **Reliefs** | A kill / one put on the floor / a wound bandaged | 15 / 6 / 5 off | In |
| | A gap of 6 tiles / nothing left that they know of | twice as fast / 10 a second | In |
| | The last of a crowd down; a door shut between them; the sun coming up; reloaded | 10 to 20 off | Idea |

#### What people fight for (Joe, Dec 21: "eventually it's going to be other things. like pressure from other npcs, or needing shelter, or trying to keep their base clear of zombies, you know shit people do irl")

All of these go on the same scale as thirst and the ways out (`Pressure.more`: each system adds its own when it is built, for or against). Sizes are guesses, in zombies.

| | What | For or against | Comes with |
| --- | --- | --- | --- |
| **Home** | Zombies at their own base; more the more is stored there, and if someone is asleep inside | +3 to +8 | Homes and storage |
| | Keeping the ground round it clear before there is a crowd: going out to it on purpose, a few at a time, by day, rested and armed. This one is a **goal**, not only a reason: today they only ever fight what is already after them | a goal of its own | Homes; needs a "go and clear" goal |
| | Leading them away from home instead of fighting at the door | a third choice beside holding and leaving | Homes |
| | A place that is not worth it any more: too many, too often. They give it up and move | -; ends in moving out | Homes |
| **Shelter** | Night coming, rain, cold, or hurt and in need of rest, with the only shelter they know behind the zombies | +2 to +5 | Partly now (they know buildings); fully with weather and warmth |
| **Other people: pushed into it** | Others are fighting and watching: nobody wants to be the one who ran | +1 each, by ambition and temper | Groups |
| | A leader says hold, or go; how much depends on trust in them | +/- 3 | Groups |
| | It is their turn: guard duty, a job they agreed to | +2 | Groups |
| | Their name: they ran last time and people said so; or they are known as the one who doesn't | +/- 1 | Groups, memory of events |
| | Showing off to someone they like | +1 | Relationships |
| **Other people: for their sake** | A child, or someone hurt, behind them | +5 and more, by kindness | Groups |
| | Someone they love, or a friend, is down or cut off | +3 to +8, by trust | Groups |
| | Buying time for others to get out | +4, and they choose when to go | Groups |
| | Everyone else has left: why am I still here | -3 | Groups |
| **Things** | Food for a hungry group, medicine for someone sick, a car, a gun they can see | +1 to +5, by how badly it is wanted | Trading, groups, sickness |
| | Their own bag, dropped or on the body of a friend | +2 | Memory of things |
| **Feelings** | It was somebody they knew: they can't, or they feel they have to | +/- 3 | Memory of people |
| | Payback after losing someone; nothing left to live for | +3; takes the cost off the scale | Grief |
| | Just not today: worn out, down, had enough | -2 | Mood |
| **Sense** | Noise now brings more later; the weapon is their last; nobody to bandage them | -1 each | Partly now |
| | They will only get more if it is left | +1 | Homes |

What has to stay true whatever is added: a reason only counts if they could know it, it is one entry in one place, and pressure can still break anyone.

#### What pressure makes them do

Three bands. The line going up is higher than the line coming back down, so nobody flickers between two of them (Joe's ask).

| Band | Goes up at | Comes back down at | What they do |
| --- | --- | --- | --- |
| **Holding** | | | The fighting walk: weapon up, facing the nearest one, stepping backwards to keep it at the end of the weapon's reach, hitting it when it is in reach, and walking back again |
| **Making distance** | 40 | 30 | Turn round, walk (run if they are close on the heels) until the nearest is 6 tiles off, turn and face them again. Then holding, if pressure has come down |
| **Broken** | 70 | 50, and nothing after them | The fight is over for them: they leave by the ordinary flee rules, the place is remembered as dangerous, and they do not turn back to fight |

Also, so the moves stay clean:

- Coming down, a band is kept for at least 1.5 seconds. Going up is never held back.
- **After breaking, they do not stand again** until pressure is under 30 and the flee rules call them calm (nothing known within 10 tiles for 10 seconds, as today). So someone who got out at 49 does not walk back into a fight two seconds later.
- **How fast it falls once clear:** 4 a second with nothing on them, twice that with a gap of 6 tiles, 10 a second only when every zombie they knew of is dead or a door is shut between. A shambler they merely hear is not "after them": it puts nothing on, and it is avoided by the ordinary rules.
- A move in the air is finished first: a swing lands, a step back reaches its spot, a turn-and-walk reaches its gap. The choice is looked at again only then.
- **Out of breath** (the game's second level, where a player's blows are down to a fifth) sends them to make distance whatever the pressure, as Joe describes: turn, open a wider gap (10 tiles), turn back and stand still. By the game's rule breath comes back only standing at that level; walking still costs a little. The rest ends when breath is back above the first line, not sooner. A zombie within 3 tiles before that: one more gap. Each gap that did not get their breath back puts 15 on pressure, and (v0.2.34: weighed, see the dated note; first written as "after two") if it was not worth the trouble they stop trying: they fight on winded or, more likely by then, break and leave. So there is no turn, three steps, one swing, winded again.
- Bare hands: the number still runs, but they still shove and leave as now (nothing kills with empty hands until the stomp is built).

#### Walking backwards

**The game already knows how** (read from the 42.23 jar; details in `combat-facts.md`, section E). A character has a "walking backwards" flag. An animation rule switches it on for as long as that rule plays (the player's own drag-a-body-backwards walk does exactly this), and the game's path walker then turns the body to face away from its next step instead of toward it. The player's backwards aiming walks are there to use, one for each kind of weapon.

So a step back is an ordinary walk order to a spot behind them, with a new walk rule on our tag that plays the backwards aiming walk and sets that flag. The game does the moving and the facing. No Lua runs per frame for it.

Standing in a fight, they hold the player's aiming stance for their weapon (an idle rule on our tag). A swing plays over the backwards walk as it already plays over the forward one.

Pace: a player aiming walks about a tenth slower than normal, and the backwards clips are slower than the forward walk. Whether that outpaces a shambler in Joe's game is what the first test measures.

**What the proof found (Joe's Backstep test, 2026-12-21, v0.2.15), and the change in v0.2.16.** The flag does come on for a zombie body, the clip plays, and a body covers the ground at about 1.2 tiles a second. But two walks in three they turned: once right round, once side-on. Read again in the jar, the most likely cause is the first instant of a walk: the flag comes on only once the backwards rule has started playing, and until then the path walker turns the body to face its step. So the facing is no longer left to the flag. While they walk backwards the body is also set "aiming" (the game's own switch, what a player backing up with a weapon is doing), and the path walker does not turn an aiming character at all. That also suits the fighting walk better: they face what our code points them at (the zombie), whichever way they step. One thing to keep in mind for P2: while a new route is being worked out mid-walk, a different part of the path walker turns the body toward its old step for a few frames, aiming or not. A plain walk asks for one route, so the test does not meet it; the fighting walk must face them again after each new walk order.

**Not proven on a zombie body**, so the first build is a proof and nothing else, as the Hit test was: that the flag holds while a body walks a path (a second place in the path walker turns a body toward its step, and one condition there was not read), and how fast the clips carry a body. If it fails: turn the body from Lua each frame for that survivor only while they back up (the one per-frame cost, a second or two at a time; the test counts those calls and fails if any run while they are not backing up), or drop to short hops back. Joe picks then.

#### Looking behind (Joe: "make sure the backpedal checks behind the survivor")

Before every step back, the two squares behind them are checked:

- Can it be walked: floor there, no wall, shut door, window, fence, furniture, tree, car or water in the way, no drop.
- Is anyone in it: a zombie they know of, another survivor, a player.
- Is it a dead end: at least two ways on from the spot they would end on. They do not back into a corner.

Straight back is tried first, then back-left and back-right. All three shut: that is "back to the wall". Pressure goes up 10, they stop stepping back, and the next choice is made at once: make distance sideways (the flee code picks the spot, as it already weighs ways out), or fight where they stand if that too is shut.

What they know, by the sight rule: a wall or a table two steps behind is known (a person feels for it and glances back). A zombie behind them counts only if they know of it. One they have not seen is a real danger, as it is for a player. While backing up they take the all-round look every 3 seconds instead of every 6.

#### Stages for this piece

| # | Stage | You will see | One-press test | Can it be built before the Stand and Crowd tests? |
| --- | --- | --- | --- | --- |
| P0 | **Proof: a body walks backwards** (the alone half built, v0.2.15; it turned two walks in three in game; v0.2.16 holds their facing, and that passed in game on 2026-12-21: three walks, never turned) | A survivor walks 3 tiles backwards, facing the way they came; and stands in the aiming stance with a weapon | "Backstep test", reported in two lines. Walk: PASS when they covered the ground and never turned round; it prints tiles a second, how often their facing was held and the game's own walking-backwards flag was on, and whether the move played; a third line lists every look. Stance: PASS when the weapon-up stance played (it did, three times in three, in Joe's v0.2.15 test). **Still to build, after the Stand test:** the chased half, a zombie set after them first, so its lunge and our own chase and bump code are running; PASS when they still never turned round and it did not catch them | The alone half yes: it rests only on walking and animation rules. The chased half uses the zombie-seating the Stand test proves, so it is built after that test |
| P1 | **The number** (built, v0.2.14) | Nothing in play. "Show them" and the console show pressure and why it moved | "Pressure test": ten plain sums on made-up numbers (like the panic self-test), then the nearest survivor's own make-up and what 1, 3 and 5 zombies close would do to them. It makes no zombies | Yes: plain sums, changes nothing they do |
| P2 | **The fighting walk** (built, v0.2.20) | An armed survivor backs away from a zombie with the weapon up and hits it as it comes; stops short of a wall | Both need Invisible on, and the test zombie is given extra health so it outlasts the first blows. "Kite test": one zombie, PASS when a blow landed, she stepped back from it facing it at least once, and it never wounded her. "Wall test": stand her with her back a step or two from a wall or fence (it says NOT RUN if the ground straight behind is open); PASS when a blow landed and she either stepped back to one side or stood with her back to the wall; FAIL on a step straight back | No: needs P0 and standing their ground (v0.2.12) passed |
| P3 | **Pressure makes the choice** (built, v0.2.26) | The three bands instead of the count table: she holds one, makes distance from three and comes back, gives up against five | Stand and Crowd tests, re-pointed at pressure; "Gap test": three zombies, PASS when she turns, opens 5 tiles and faces them again | No: needs P2 |
| P4 | **Getting breath back** (built, v0.2.32) | Winded, she opens a gap and stands to rest, then fights on | "Winded test": one zombie 5 tiles in front, set after them, and their breath set to 40 (High Exertion). PASS when they back off, stop with it 8 tiles off or more and stand facing it; the answer says how they went, their breath and how many rests were cut short. It does not wait for the rest to end (minutes); their breath is put back | No: needs P3 |
| P5 | **Company, and the smaller things** (built: company v0.2.26, the test and the shut door v0.2.33) | Pressure builds slower beside someone she trusts; the rest of the "Now" rows not yet in | "Company test": the nearest survivor must see you within 10 tiles (Invisible off). Their own speed of building is worked out alone and trusting you, and each turned into seconds to their first line with three zombies close. PASS when you count as company and it is slower beside you. No zombies are made | No: needs P3 |

This piece takes the place of two things left over from stage 8: "stepping back to face one at a time" and "shove to make room, then leave". The stomp, the dangerous place and the cornered rule stay as they were.

**v0.2.31, Dec 21 (Joe's Gap tests at v0.2.30: three PASS, one FAIL; "npc sneaks away, which is slow. sometimes he sprints. walking should be the default but it should vary depending on the situation. npcs also turn slowly"; and "if you see anything that needs fixed or logic fixed, do it").** What the log showed, and what changed:

| What happened | Why | Now |
| --- | --- | --- |
| He crept away from three zombies walking at him | leaving at a walk was always a creep, whoever was coming | a creep is for not being noticed. Once they know one is coming they walk upright |
| Ten seconds of creeping and no "they are following" | the watch for that started again each time another of the three became the nearest | the fight is asked which zombies are after them; it knows at once |
| Then a sprint | scared, a sprint started 4 tiles off (3 when calm) and was held to 6.5 | a sprint only inside 2 tiles (2.7 scared) or with zombies on three sides, held to 4 |
| "Followed" meant a run straight away | the old answer to being caught up with at every stop | they walk; every 3 s they ask if the nearest has dropped back 0.75 tiles; if not, one pace faster, kept until they are 9 tiles clear. A shambler is walked away from, a quick one run from, a runner sprinted from, with no rule about kinds of zombie (piece 12 can still add what they learn about a kind) |
| The FAIL: he turned round 5.7 tiles off | on the way his pressure eased under his line, and "eased off" ended the making of room | once they have set off to make room they finish making it (8 tiles), unless nothing is after them any more |
| Slow to turn | a body turned at the game's rate for a walking character, 1 | 2, the game's own rate for a player walked along a route at a run: an about-turn in about half a second. `Body.turnRate` is the hook for traits |

The Gap test now says how they went ("walked in 9 looks, ran in 6, sprinted in 0") and a creep on the way is a FAIL. **In game, Dec 21 (Joe: "passed. lets move on"):** GAP TEST PASS at v0.2.31, walked in 6 looks, ran in 0, sprinted in 0, turned to face them 7.3 tiles off after 6 s. Stage P3 is tested; P4 is next. Not looked at: how they should deal with runners beyond "the run is not working, sprint" (piece 12, Joe's calls there).

**v0.2.32, Dec 21: stage P4, getting their breath back** (`Pressure.rest`, asked first inside `Pressure.judge`). Built as written above under "Out of breath", after Joe's "passed. lets move on" on P3. Armed, with a zombie after them, and at the game's second breath level or worse: they make room (10 tiles from the nearest one after them, live distance, the same leaving as making distance), turn, stand with the weapon up and rest. It ends when the moodle is gone. One after them within 3 tiles before that (4.5 if they are also making distance) ends that rest: 15 on their pressure ("no time to get their breath back") and they make room again; after two (`Pressure.restTries`, the hook) they stop trying until their breath is back, and the ordinary choice is theirs: fight on winded, or break. If the 15 breaks them, they leave. While resting they look out to 20 tiles, as when holding a gap, so the zombie they are resting from does not stop being "one they know of" at 8. Three hooks for traits: how winded before they stop (`Pressure.winded`), what counts as rested (`Pressure.rested`), how often they try. Honest limit, by the game's own numbers: from half breath to no moodle is over two minutes of standing at Fitness 5, and a shambler covers 10 tiles in about eight seconds. So a rest only works when the zombies are dead, lost, or shut out; with one still walking at them it is two short stops and then the fight goes on. (Joe, the same day: "Weigh it". See v0.2.34 below.)

**v0.2.33, Dec 21: stage P5, the rest of it.** Company itself has been in since v0.2.26 (a quarter slower for each person they trust within 10 tiles, to half at most; only the Ally test makes trust today, groups plug into the same place). New: the Company test (above), and the last "Now" row of the table, **a door shut between them**: behind a door they ran in by and shut, or indoors with every outside door near them shut (what the hiding rules already keep), nothing weighs on them and pressure comes off at 10 a second, as when no zombie is left. Not with one known within 3 tiles: that one is in with them or at a window. They stay "broken" while zombies are still after them, as before: a shut door calms them, it does not send them back out. `Pressure.shut` is the hook. Every row of the brainstorm that says "Now" is in; what is left there waits for groups, homes, guns, moods or piece 12.

**In game, Dec 21 at v0.2.33 (Joe: "tests pass"):** WINDED TEST PASS (backed off 9.8 tiles in 5 s at a run, stood facing it 8.6 tiles off) and COMPANY TEST PASS (three zombies close: 4.7 s to their first line alone, 6.3 s beside him; x1 against x0.75). Stages P4 and P5 are tested, apart from the weighing below.

**v0.2.34, Dec 21: a rest is weighed, not counted (Joe: "Weigh it").** v0.2.32 stopped after two rests cut short, a fixed number. Now, when one after them is back within 3 tiles before their breath is back, they ask what that rest was worth: the breath gained since they set off to make room (the walk there costs some) against what the same seconds standing in peace would have given them, by their own recovery (Fitness, build, tiredness). Half or more (`Pressure.REST_WORTH`; `Pressure.restWorth` is the hook): it is working, and they make room again, as often as it goes on working. Less: they stop trying until their breath is back, and the ordinary choice is theirs, fight on winded if they need this fight, or leave and rest where nothing follows. Each rest cut short still puts 15 on their pressure. By the game's numbers: a shambler back on them eight seconds after a seven-second walk leaves a rest worth about four tenths, so against one they try once; against a crawler or with a long way between, the rest is worth more and they keep at it. The console says what each rest was worth.

#### Joe's calls for this piece (not settled)

1. **Does pressure take over the "at most 2" table**, or sit beside it? Planned: take over, tuned to match it for an ordinary person.
2. **Is it hidden?** Planned: only in the console and "Show them", like nerve. No moodle.
3. **After the fight:** gone in seconds, or does a bad fight leave them shaken for a while? Planned: gone; a hook left for "shaken" later. **Settled, Dec 21: "Yes, shaken" (built v0.2.27).**
4. **Backing up blind:** may they know a wall behind them without having looked? Planned: yes for walls and furniture two steps back, no for zombies they have not seen.
5. **The numbers** (lines at 40 and 70, a kill worth 15, a bite 30): fine as a start?
6. **The make-up** (added Dec 21, built as planned here): plain rolls, with the ends rare and a spread of x0.5 to x1.5 for speed and x0.7 to x1.3 for the lines. Wide enough? And should traits or personality lean it (a hot temper holding longer, a careful person building faster), or stay plain rolls?

The number was built (v0.2.14) on the "planned" answers to 2 and 5, since nothing a survivor does reads it yet; all six stay yours to change, and changing any is a number or a line, not a rebuild.

### 12. Stronger zombies: runners, tough ones, other mods' zombies (Joe, Dec 21; calls settled Dec 22; Z1 built v0.2.35)

Joe: "somewhere in the combat phase, we need to add something to have the npc's better handle stronger zombies, either sprinters, tough sprinters, or modded zombies".

**In very simple words.** Today every zombie is the same to a survivor, except that a runner weighs half as much again in pressure. The plan: a survivor sizes up each zombie from what they can see and what the fight teaches them, and deals with it differently. Nobody is told anything by the world's settings or by another mod's code. They watch, they get hurt, they remember. That is also what makes it work with a zombie mod we have never heard of.

**Sizing one up.** Each zombie a survivor knows of gets a threat number of that survivor's own; 1 is an ordinary shambler.

| What | How they come to know it |
| --- | --- |
| **Fast** | Its real pace, measured from where it was and where it is while it is after someone (the chase list already holds both). It does not matter what made it fast |
| **Tough** | Learned in the fight: every blow of theirs it took and stayed up. It cannot be seen by looking |
| **Strong** | Learned the hard way: a hit that cuts deep or puts them on the floor, a shove that does not move it |
| **A crawler** | Seen. Counts less, as now |
| **"That kind"** | What it looks like (how it is dressed). One that proved fast, tough or strong is remembered by its look, so the next one dressed the same starts with that weight. This is what catches a mod's special zombies |

**What they do about it.**

- **A fast one:** they do not turn their back and walk off in the open, because it catches them. They put something between (a door shut behind them, a fence, a window: the flee code already weighs ways out and shuts doors), or stand with their back covered and fight it. A shove comes first, to put it on the floor, and it is hit or stamped on there. Once they know runners are about they keep a wider berth and go quieter.
- **A tough one:** knock it down first and hit it on the floor. Blows are counted: so many with no kill, and they stop spending breath on it and leave. They do not pick that fight if it can be walked round.
- **A strong one:** a shut door holds for less, so they do not hole up behind one; they keep going. A long weapon is worth more against it.
- **A mixed crowd:** the fast one is dealt with first, it arrives first.
- **Pressure:** a zombie's weight is times its threat. That takes the place of today's fixed "a sprinter counts half as much again".

**What they know of the world** is each person's own. The first runner they see teaches them that some of them run, and they are careful from then on. Telling each other belongs to Interaction, later.

**Read in the game, Dec 22** (`combat-facts.md` A5): how the Speed and Toughness settings land on one zombie, and how to make one a runner or a shambler for a test. **Still not read:** a runner's real pace in tiles a second (the game moves a zombie by its animation, so no number is in the code: the Size-up test prints it), how strength changes doors, windows and fences, and what any zombie mod changes (Joe: the game's own settings first).

**Stages for this piece.** It leans on the stomp (stage 2, built in v0.2.17) and on pressure making the choice (P3), so it comes after both.

| # | Stage | You will see | One-press test |
| --- | --- | --- | --- |
| Z1 | **Sizing them up** (built, v0.2.35) | Nothing in play. "Show them" and the console say what a survivor makes of each zombie near them, and why | "Size-up test": a shambler, a runner and a tough one are made in front of a survivor and each takes a blow; PASS when the three come out different, and for the right reasons |
| Z2 | **It counts in pressure** (built, v0.2.36) | The same crowd breaks them sooner when runners are in it | The Pressure test's sums, with a runner and a tough one added |
| Z3 | **A fast one** (built, v0.2.38; the wider berth is not) | They do not walk away from a runner in the open: a door, a fence, or their back to a wall and a shove first | "Runner test": one runner; PASS when it never bit them from behind |
| Z4 | **A tough one** (built, v0.2.42) | They floor it and hit it there; they give it up after so many blows | "Tough test": one zombie with several times the health; PASS when they left it and were not bitten, or killed it on the floor |
| Z5 | **Remembered by its look** (the remembering built v0.2.35; the test v0.2.46) | The second one dressed like the first is treated as dangerous at once | "Kind test": two zombies in the same odd clothes, one after the other |

**Joe's calls for this piece (settled Dec 22, all as planned).**

1. **Only what they have seen**, with pace measured. Nothing is read off the game about a single zombie.
2. **People who have lived for months know this world's zombies:** yes. A survivor made with months behind them starts out knowing what is common here; a new one learns.
3. **A kind is remembered by how it is dressed:** yes.
4. **Where it goes:** now, before people against people (Joe: "Stronger zombies").
5. **Tried against the game's own settings first** (sprinters, tough ones); zombie mods after that works.

**v0.2.35, Dec 22: stage Z1, sizing them up** (`HN_SizeUp.lua`; hooks in `HN_Chase`, `HN_Flee`, `HN_Fight`). Nothing in play reads the number yet.

| What | How it is built |
| --- | --- |
| Pace, seen | The chase list keeps the best pace seen of each chasing zombie: the ground between two pointings 1 to 5 s apart while it was walking at both, in tiles a second (`Chase.pace`). Standing still is not a pace. Anyone looking at it sees that |
| Pace, felt | Leaving and followed, the gap did not open in 3 s though they covered 2 tiles or more: the nearest one is at least as fast as the pace they were going (walk 1, run 2, sprint 3) |
| The level | `SizeUp.fastOf`: 0 at 0.5 tiles a second (a shamble), 1 at 1.1 (a person's walk, measured), 2 at 2.2 (run) and 3 at 3.3 (sprint), both first numbers; a straight line between and on past the top |
| Tough | The health their own blows took off it, over 1.95 (what the game's Normal zombie has). Counted once it has taken more than that and is still up, and when it dies |
| The number | (1 + 0.25 x level) x (1 + 0.5 x (takes - 1)): a runner 1.5, one that takes twice the killing 1.5, both 2.25, a frail one less than 1 |
| A kind | The outfit's name. Per person: for each kind and for zombies in general, how many were met and the sum of what they showed (four numbers each). One never met before starts from its kind's average, leaning on the general one as if that were one more meeting |
| Old hands | Made when the world was a month old or more (or "months since the apocalypse" set): their general picture starts from the world's Speed, Sprinter share and Toughness, as from 10 meetings. New people: slow and ordinary, as from 3 |
| Strong | Not built: in the game's own fights strength only moves the odds of beating a bite off and the drag-down count. It comes with doors |

"Size-up test" (Fighting page): a shambler, a runner and one with three times the health are made 12 tiles off and set after the nearest survivor, who for the test knows nothing of zombies. It watches until both paces are measured, then hits the shambler and the tough one with the game's own hit, a blow a second, telling the survivor as the fight would. PASS when the runner is held half a level or more faster, the shambler went down like an ordinary one and the tough one counts for more. The answer prints every pace: **those numbers set the walk, run and sprint lines above.** Test zombies are taken away before they reach anyone, and what was learned from them is taken back. "Show them" lists what a survivor makes of zombies and the kinds they would know again.

Not in this build: the number counting in pressure (Z2, next), and anything they do differently (Z3 to Z5, each after Joe's test of the one before; Z3 needs the paces the Size-up test prints).

**v0.2.36, Dec 22: stage Z2, it counts in pressure** (`Pressure.kind`, inside `Pressure.weigh`). A zombie on its feet counts its place (1, a half, a quarter) times what this survivor makes of it (`SizeUp.of`). Crawlers and floored ones count as before. The game's own "sprinter" label is no longer read: one counts as any other until its pace has been seen or felt. "They are faster" (a reason to fight, since running is no use) now means one after them at level 2 or more. The Pressure test has a twelfth sum: three ordinary ones bring an armed person to their first line in 4.4 s, the same three with a runner and a tough one among them in 2.7 s.

Found on the way: the Kite, Wall, Gap and Winded tests give their zombies three times the health, and a survivor who hit one learned that zombies are tough, which then weighed on every later test and on play. Those tests, and the Size-up test, now let the survivor learn on a copy and put the real thing back.

**In game, Dec 22 at v0.2.36 (Joe: "test done"):** SIZE-UP TEST PASS. Seen moving: the shambler 0.38, the tough one 0.41 and the runner 3.44 tiles a second (fast levels 0, 0, 3.12). The shambler took 1.0 of an ordinary one in two blows and died; the tough one 1.56 in three and was still up. Counted 1, 1.78 and 1.28. PRESSURE TEST 12 of 12. So the shamble line (0.5) holds, and a made runner is faster than the 3.3 guessed for a person's sprint. Z1 and Z2 are tested. One wording slip seen and fixed in v0.2.37: "has given one of them 1 times what puts most down" (now said from 1.25 times up).

**v0.2.37, Dec 22: the Pace test** (`RT.paceTest`, Fighting page). The run and sprint lines were guesses, and a survivor's own pace is in the animation, not in any number we hold. The nearest survivor walks 14 tiles, runs back and sprints out again; each stretch is timed from 2 tiles in to 2 tiles before its end, by the ground covered toward the end. PASS when walk < run < sprint. **Its three numbers go into `SizeUp.PACES`, and Z3 is built on them:** if a survivor's sprint is under 3.44, a runner cannot be outrun at all.

**In game, Dec 22 at v0.2.37 (Joe: "test ran"):** PACE TEST PASS: walks at 2.24, runs at 4.9, sprints at 6.78 tiles a second (timed over 9.86, 9.53 and 9.88 tiles).

**v0.2.38, Dec 22: the measured lines, and stage Z3, a fast one.**

| What | How it is built |
| --- | --- |
| The lines | `SizeUp.PACES` = 0.5, 2.25, 4.9, 6.8 (shamble, a person's walk, run, sprint). The game's sprinter at 3.44 is level 1.45, counts 1.36, and an old hand in a sprinter world expects that |
| The pace that gets away | `SizeUp.paceFor(level)`: a walk under level 0.75, a run under 1.75, a sprint under 2.75, nothing above (a pace must be a quarter of a level faster to open a gap) |
| Leaving | Pressure's once-a-second weighing keeps the fast level of the fastest one after them (`st.zFast`). Leaving and followed, the flight asks `Flee.fastHook` and sets off at that pace at once ("knows one of them is fast, and runs from the start"). It holds while that one is after them, even past the 9 tiles that used to count as clear |
| They are faster | `Pressure.seen.fast`: the pace needed is more than they can keep up: a sprint for anyone, a run for someone at the game's third breath level. It was "one of them is at level 2" |
| Fighting | `Fight.shoveFirst`: armed, the nearest one within a shove's reach and known fast (it would take a run or more to leave): a shove, not a swing, when the shove's chance to floor it beats the weapon's chance of a knock-down. For a bat that is 35 + 2 x Strength against 40: someone of Strength 3 or more shoves first |
| Not built | A wider berth and going quieter once they know runners are about; putting a door, fence or window between (the flight already weighs ways out and shuts doors; nothing new was added for runners) |

"Runner test" (Fighting page): one runner made 20 tiles down a straight row of open ground and set after the nearest survivor, who is taken as they are (armed or not) and learns on a copy. PASS after 30 s, or once it is dead, if it never wounded them from behind; the answer says what they did and how fast they held it to be. The Size-up test now starts its runner 24 tiles off when that ground is free: at 12 it was taken away after one look, still getting up to speed, so 3.44 is "at least".

To watch for in Joe's tests: the Size-up test's new runner pace (if it is well over 3.44, `SizeUp.SPRINTER_PACE` goes up; over 4.2 it becomes "sprint from it"); whether an unarmed survivor really opens a gap on the runner at a run.

**v0.2.42, Dec 22: stage Z4, a tough one.**

| What | How it is built |
| --- | --- |
| The cost of one that will not go down | `Pressure.futile`: `Pressure.FUTILE` 2 for each ordinary one's worth the toughest one on its feet after them takes beyond the first, as they hold it (their own blows, or its kind). Added to the cost side of "is this fight worth it". On the floor it costs nothing |
| Looking again | `st.prAgain`, set by `SizeUp.blow` after every blow that leaves a zombie up at 1.25 times what puts most down or more. `Pressure.judge` then weighs need against cost once more though they are standing, and clears it. This is the first thing that makes a standing survivor weigh the fight again (item 6 of the pressure list in piece 13) |
| When they give up | No count of blows. Armed with a bat, nothing else at stake: cost passes need at about 3.2 times for an ordinary nerve (need 5), 2.6 for the least and 3.8 for the most; reasons to fight (no way out, hunger, a friend close) add to need as ever, and their own line for "worth it" is blurred like any other |
| On the floor first | `Fight.shoveFirst` also says yes for one they hold at 1.5 times or more (`SizeUp.FLOOR_TOUGH`); the shove is still weighed against the weapon's own chance of a knock-down |
| Not built | Walking round a kind known to be tough before any fight (the cost is counted from what they expect of its kind, so they may decline the fight, but nothing plans a way round) |

"Tough test" (Fighting page): one shambler with six times an ordinary one's health, 5 tiles in front, set after the nearest survivor (handed a bat if unarmed), learning on a copy. PASS when they gave it up (no longer standing, 4 tiles or more from it, after landing a blow) unhurt, or killed it; FAIL when it wounded them or they were still at it after 150 s. The answer has the swings, shoves, stomps, falls and what it had taken.

**In game, Dec 22 at v0.2.42 (Joe: "tests ran"):** TOUGH TEST PASS twice, both times killed: one bat blow knocked it down and she stamped on it 4 to 6 times (a floored one costs nothing, and a stomp on the head does three times the damage, so six times the health went in about 20 s). So "giving it up" was never reached in the test: it will show against one she cannot floor. RUNNER TEST PASS (2 shoves, floored, 2 stomps), with the fault below. "Their lines right now": 9 and 10 of 10 lines off their number. At v0.2.41: STAND TEST PASS; PACE TEST FAIL once (the walk went round by a door; the row finder now checks for walls between squares); KITE TEST FAIL once ("ran instead of holding": three steps back, the last one stuck beside a building, more than 3 tiles from where she started). The Kite failure is not understood yet: look at whether three steps back in open ground should ever count as running.

**v0.2.43, Dec 22: timing the blow** (Joe, on the Runner test: "the zombie collided with the npc before either attack, giving the look of a bug or glitch"). The console showed the shove starting on the same frame the runner began its bite, half a tile off. A blow started only with the zombie inside reach; a shove lands 0.6 s later and a swing 0.7 s, in which a runner at 3.6 tiles a second covers 2.2 to 2.5 tiles. Now, standing their ground, `Fight.react` keeps the nearest one's distance from look to look (a quarter second apart), and if it closes at 1 to 8 tiles a second and will be within reach when a blow started now lands, the blow starts now (`led`: `Fight.swing` and `Fight.shove` let it be that much out of reach at the start; at the blow reach is unchanged, so one that stops short is missed). The fight look reaches `Fight.LEAD_R` 4.5 tiles for someone standing (2.5 otherwise). Under 1 tile a second nothing changes.

**In game, Dec 22 at v0.2.43 (Joe: "doesnt really work that well"):** RUNNER TEST FAIL. The shove left with the runner still far off and met nothing 19 frames later; a step back; two more shoves that pushed it back; then it bit her on the upper torso from behind. Two faults in v0.2.43. (1) It led by `HIT_MS` 600 and `SWING_HIT_MS` 700, which are only the fallbacks for an animation that never reports its hit. The console's frame numbers give the real times: a shove lands 19 to 20 frames after it starts (about 0.32 s), a swing 8 to 9 frames (about 0.14 s). (2) A blow could only start at a fight look, four a second: a runner moves 0.9 tiles between two of them.

**v0.2.44, Dec 22: timing the blow, by the real clock and to the frame.** `Fight.leadMs` = { shove 320, swing 140 }, moved three tenths of the way toward every blow that lands by its animation (`leadLearn`). In `Fight.react`, standing, with the nearest one closing at 1 to 8 tiles a second and none in reach: start distance = reach + closing x time to land. Already inside it: the blow starts now. Inside it within `Fight.LEAD_ARM_MS` 300: they are set (`Fight.arms`), and `Fight.onTick` reads that zombie's distance every frame and starts the blow the frame it crosses the start distance; set for at most 600 ms, and not once they stop standing, are down, or are swinging. Joe, while this was being built: "its because your assuming a certian speed, shouldnt". So nothing about the zombie's pace is assumed: it comes from two real positions a look apart, and once they are set it is measured again from the frames (after 80 ms), so the start distance follows what the zombie actually does. The time a blow takes is the learned one. Which blow: a shove with empty hands or for one to be floored first (`shoveIt`), else the weapon. Still open from that test: why the bite came "from behind" while she was stepping back facing it (the runner may have got round her after the miss; see whether it happens again now that the first blow lands).

**v0.2.45, Dec 22: timing the blow is SHELVED** (Joe: "shelve it for now lets move on"). `Fight.LEAD_ON = false`: nothing of it runs, and a blow starts with the zombie in reach as up to v0.2.42. v0.2.44 was never tried in game. Not to be switched on or worked on again unless he asks. What stays true and unsolved: a runner reaches a standing survivor before their blow lands.

**v0.2.47, Dec 22: the Kite test failure of v0.2.41 was the test's.** The console of that run: four blows landed, three steps back, facing it 100 of 100, and then "ran instead of holding". Its own tally said the zombie covered 4.7 tiles in 7 looks and "was on them after 15 s": 7 looks in 15 game seconds, where it should look 4 times a second. `RT.after` ran on real time (`getTimestampMs`) and the rest of the mod on the game's clock (`HN.now`), which runs faster on fast-forward; so the test's looks were seconds of game time apart. PASS needed a look to fall while she stood between two steps (`st.backing == nil`); none did. After the third step she was more than 3 tiles from the start, which the test called "ran". Fixed: `RT.after` and its runner use `HN.now` (all one-press tests; a pause now holds them too); a first step has ended once it is over or a second has begun; for the Kite and Wall tests only `st.fleeing` is "ran". To keep in mind for every test result: a test run on fast-forward is a different test. This also throws doubt on the times read off the console's frame numbers in v0.2.44's notes (a shove "0.32 s", a swing "0.14 s"): the frame rate and the game speed of those runs are not known, so those are frames, not seconds. That work is shelved, and its code learns the real time by itself.

**v0.2.46, Dec 22: stage Z5, the Kind test** (`RT.kindTest`, Fighting page). The survivor knows nothing of zombies for the test. A runner dressed as `HazardSuit` (the game's own `dressInNamedOutfit`, which may dress it a moment later: the test waits up to 3 s and is NOT RUN if the outfit never reads back) comes from 16 tiles and is taken away once its pace has been seen. Two shamblers are then stood 8 tiles off, neither after them: one dressed the same, one as the game dresses it. PASS when, before either has moved, the one dressed the same counts for more (expected about 1.23 against 1.09). Piece 12 is now built end to end: Z1, Z2, Z3 passed in game; Z4 passed twice by a kill, the giving-up not yet seen; Z5 untried. Left out of it by choice or by Joe's call: the wider berth once runners are known, walking round a kind known to be tough, strength (waits for doors), and timing the blow at a runner (shelved).

**What Joe's Size-up test settles.** The paces it prints for the shambler and the runner set the four lines (0.5, 1.1, 2.2, 3.3 tiles a second). If an ordinary shambler measures well over 0.5, every zombie counts for a little too much until the first line is raised. Z3 (a fast one) waits for that test.

### 13. Grey: no choice on a fixed number (Joe, Dec 22; first part built v0.2.39)

Joe: "i'm seeing a lot of black and white, and no grey, when it comes to checks. correct me if im wrong ... a situation should never be clear cut".

**He is right.** Three helpers read every line of the fight, pressure, sizing-up and flight code on Dec 22. There is not one dice roll in a survivor's choice anywhere: every roll is the game's own (does the blow knock it down, where does the bite land). What softness there was: each person's three pressure rolls (where their lines sit, how fast it builds and sheds), gaps between "start" and "stop" numbers, and hold times. Everything else was "is this number past that number", the same for everyone, every time.

**The fix: blur the line, not the answer** (`HN_Grey.lua`). Each person has a line of their own for each kind of choice, within a named width either side of the number in the code. Half of its place is the person (from their id: the same every time, the same after a reload), half is the moment (a new place about every 40 s of game time, staggered per person). A coin thrown every second would make someone at the edge leave, stay, leave, stay; and a "no" that is asked again every second would always end in "yes". A line that sits still is crossed once. `Grey.line`, `Grey.over`, `Grey.under`, `Grey.close`; `Grey.width` is the hook for traits (steady people: narrower). One-press tests hold every line on its number while they run (`Grey.testHook`); the harness does the same for the sections written before this.

**Blurred in v0.2.39**

| Choice | Number | Grey | Key |
| --- | --- | --- | --- |
| How near a zombie comes before they leave | 5 walking, 7 standing, 15 in their room | a fifth either way | `flee.leave` |
| Run, and sprint, by distance | 4.5 and 2 tiles | a quarter either way | `flee.pace` |
| Will this pace get me away (flight, "they are faster", shove first) | a quarter of a level | a fifth of a level | `flee.fast` |
| Is this fight worth it | need against cost | 0.75 zombies | `fight.stand` |
| Where their two lines sit | 40 and 70 x their own | a tenth | `fight.lines` |
| Making distance: far enough to turn | 8 tiles | 1 tile | `fight.gap` |
| Out of breath: far enough to stop | 10 tiles | 1.5 tiles | `fight.restTo` |
| Was that rest worth going back for | half a quiet one | 0.15 | `fight.rest` |
| Shove it down first or use the weapon | the two chances equal | 8 in 100 | `fight.floor` |

**v0.2.40, Dec 22: grey in the fighting itself** (Joe: "do the first 2 then we go to 3").

| Choice | Before | Now |
| --- | --- | --- |
| A step back after a blow (`Fight.backOff`, `Fight.roomWanted`) | always, 2.5 tiles | the room they want (0.5 for one zombie; +0.5 for a second one after them; +0.25 a breath level; + pressure / 40) against a line of their own, 0.75 either way, a new moment each blow (`Grey.once`). At or under the line: they hold their feet. Over it by less than 0.25: a short step, 1.5 tiles. Else the full step |
| Which side when straight back is shut | left, then right | the person's habit (`Grey.own`, "fight.backSide") |
| Which of two in reach (`Fight.pick`) | the nearer, by however little | the one they hit last counts 0.25 tiles nearer; within their line of each other (0.35 tiles either way, per blow) the other may be taken |
| The pause between blows (`Fight.rest`) | 350, 525 or 220 ms for everyone | x (1 + 0.15 a breath level). Nothing else: Joe's call, Dec 22, "no dont vary the blows only when exhausted shiould iy slow down". So no line of their own for it and no tiredness term |

`Grey.once(rec, st, key, width, n)` is for a choice made once and acted on at once: the moment is the n-th such choice, not the time. `Grey.own` is the person's half alone. With every line on its number the old behaviour comes out exactly (the older test sections and the one-press tests rely on that), with one exception: a last-hit zombie up to a quarter of a tile further off is now preferred.

**Still black and white (the helpers' lists, most visible first). Each is its own small build.**

Fighting (`HN_Fight`):
1. (done, v0.2.40) A step back after every single blow.
2. (settled, v0.2.40) The pause between blows: the same for everyone by Joe's call; it only grows with being out of breath.
3. (partly done, v0.2.40) Always the nearest zombie: the one just hit now counts; nothing yet for one behind them or a known runner.
4. A swing starts at exactly the weapon's reach.
5. Stomping only with nothing standing within exactly 2.5 tiles; their own floored one is forgotten at exactly 8 s.
6. The stand-count ladder (health under 50, panic 3 or 4, breath 3, a bite under 60 minutes): each worth exactly one zombie, never adding up.
7. A zombie that has not noticed them is never touched, even with its back turned in reach.
8. Empty hands never stand, though pressure has a weight for bare hands.
9. Picking weapons up: worth 0.6, keep 2 (a cap: "weigh, don't cap" applies), better by 1.25; the one in hand is always the top-damage one.

Pressure (`HN_Pressure`): the weights that jump in steps and could be slopes at no extra cost (plain math on values already read):
1. Distance of one after them: 1 within 3 tiles, a half to 6.5, a quarter to 8.
2. Ways out: 8, 4, 2, 0 (the largest step in the file).
3. Sides (hard quarters), "within reach" at 1.5, one behind, dark at light 0.25, health under 50, a bite under 60 minutes, hurt limbs under 60, a worn weapon at 20 in 100, a long weapon at reach 1.3, a friend within 10 tiles, a loud noise for exactly 10 s.
4. Winded at exactly breath level 2; a rest broken at exactly 3 tiles; "broken" held while any one zombie at all is after them.
5. Panic and need steps by moodle level (a slope needs the raw numbers from the panic and needs code).
6. (partly done, v0.2.42) Once standing they never weighed the fight again until pressure reached their line: now a blow that a zombie should not have survived makes them. Still nothing for twice the zombies arriving or a way out closing.

Leaving (`HN_Flee`):
1. Feels safe after exactly 10 s with none within 10 tiles (30 s hiding).
2. The gap watch: every 3.0 s, 0.75 tiles; the faster pace let go at exactly 9 tiles (the helper found a run, walk, run cycle there).
3. Staying indoors is all or nothing; bolting from hiding at exactly 4 tiles.
4. Panic is used as on/off at "Alarmed" (leave x1.5, pace x4/3, calm x2) though the panic number is smooth.
5. Lost them: 3 s unseen and 6 tiles, then an instant creep.
6. Hemmed in: 2 sides run, 3 sides sprint, within exactly 6 tiles.
7. Creep or walk: everyone unnoticed creeps, everyone followed walks.
8. Which way: the strictly best of 16 spots, so two side by side pick the same one.
9. Coming out of hiding: 30 s, 4 s at the window, back in at 10 tiles.
10. Going back to what they were doing: 8 tiles, 2 tries, 10 or 60 minutes at 5 zombies.

**Found on the way, settled in v0.2.41:** in the flight code one name had two meanings (how recently a zombie was checked, written as 2 s, and how fresh the shared scan must be, half a second) and the second overwrote the first. Looked at as a possible saving and it is not one: the half second is what every flight rule since was built and tested on. "In sight" is seen within 1.5 s (the followed watch) and "lost them" is unseen for 3 s; at 2 s a zombie in plain view would count as out of sight two looks in three. So each meaning got its own name (`Flee.FRESH_MS`, `Flee.SCAN_FRESH_MS`), both at 500, and nothing changes in play. The cost was already capped at 4 line checks a look per survivor and 40 a pass.

### 14. Filling the gaps after people against people (Joe, Dec 23: "Fill gaps first", "plan whatever isnnt planned")

Stage 9 works and is tested, but it is the plain version of each thing. This piece plans what was left out, so nothing is waiting without a plan. Nothing here is built. Each stage gets its own one-press test, and each waits for the test of anything it leans on.

**In very simple words.** Today: you hit someone, they and anyone watching remember; the one you hit runs in a straight line or comes at you and swings. After this piece: people watching do something about it, someone getting away uses doors and corners like they do from zombies, a fight has some give and take, a grudge can be mended by what you do, and a hit looks different depending on where it lands.

| # | Stage | You will see | One-press test | Leans on |
| --- | --- | --- | --- | --- |
| G1 | **The fight has give and take** (built, v0.2.65) | One who turned on you looks four times a second instead of once (only while turned on you), steps back when you crowd them or after a blow, as they do against a zombie, and breaks off on their own when badly hurt or bleeding, without having to be hit again | "Duel test", longer: PASS when they landed a blow, gave ground at least once, and broke off when the test makes them badly hurt | H5 (tested) |
| G2 | **Getting away properly** (built, v0.2.66) | One getting away from you heads for a corner or a door and shuts it behind them, as they do from zombies, instead of a straight line; hunger, thirst and sleep wait until they are clear | "Get-away test": PASS when they end out of your sight or behind a shut door, not merely 14 tiles off | H4 (tested) |
| G3 | **Witnesses do something** (built, v0.2.67) | Someone who sees you strike a person acts on it, by their nature and by how bad it was (your call 1 below) | "Witness test": two stand-in natures beside the nearest survivor; PASS when each does what their nature says | H3, H4, H8 (tested) |
| G4 | **A grudge can be mended** (built, v0.2.68: one deed) | What you do for someone takes some of it off: killing a zombie that is after them, treating their wound (your call 2) | "Amends test": PASS when the grudge is lower after the deed, and not below nothing | H3 (tested) |
| G5 | **Hits look like what they were** | A different flinch for head, body, arm and leg; a reaction when hit on the ground; needs clips of our own (your call 3) | "Flinch test": each clip in turn on the nearest survivor; you judge by eye, the test only says which played | The clips existing |
| G6 | **More than one player** | Getting away, fighting, keeping clear and the hostile start all pick the right player, not always the first | Harness only (it cannot be pressed alone in single player); tried for real when multiplayer is | H4 to H8 (tested) |
| G7 | **Two checks of the game** | Nothing new in play. (a) A survivor's blow kills you. (b) Zombies drag you down while a survivor stands beside you | Done by hand in a throwaway save; the console says what the game did | none |

**How each would be built (the plan, not a promise of the details).**
- **G1.** The fight's look moves from the once-a-second flee job to a job of its own that runs only while someone is turned on a player (four times a second, the rate their zombie fight already uses), so a quiet world pays nothing. Giving ground reuses the fighting walk (`Fight.roomWanted`, `Fight.backOff`) with the player in the zombie's place. Breaking off: the weighing is asked again whenever their health or bleeding crosses a blurred line, not only when struck.
- **G2.** The zombie flight already scores ways out, doors and shelter (`HN_Flee`). The same scoring is asked with "where the player is" as the thing to get away from. While `st.away` is set, the goal picker holds everything but danger from zombies.
- **G3.** Each witness runs the same weighing the one struck runs, with two changes: it is not them who was hurt (less anger, by the witness share), and kindness counts. Three outcomes, weighed, not fixed: keep clear of you from now on (the usual one), get away now (timid, or it was a killing), or step in: face you, the same warning the hostile one gives, and fight if you strike again. Stepping in needs a weapon and comes out only for the steady and kind.
- **G4.** A deed is worth a fixed amount of harm taken off (`Grudge.mend`), never below nothing and never touching the part that "never goes". Deeds they could see only (knowledge from sight).
- **G5.** Clips wanted: flinch to the head, to the body, to an arm, to a leg (each front and behind if time allows), and two for the ground (lying on the back, lying on the front). Rules like the ones from v0.2.53, on one more variable (`HNHitPart`). The part is already known at the moment of the blow. Made in Blender (the pz3D skill; Blender is connected here).
- **G6.** One helper, "which player is this about", used everywhere `HN_Defend` now takes the first player: the one named in the grudge if they are in sight, else the nearest one seen.
- **G7 (a).** Read from the game (Dec 23): a player killed by wounds dies the game's ordinary death; the attacker is only used for a multiplayer kill log when it is a player. Nothing special is expected. **(b).** Read from the game: when zombies drag a player down, the game picks any standing zombie on the squares around as "the one eating" and plays the death on it. A survivor's body beside you could be picked. It would be a wrong picture, not a crash, as far as the code shows. Both are "read, not seen".

**Survivor against survivor (your call 4, Dec 22: later, with Interaction). Outline only, so it is not unplanned.**
- S1: they notice each other (today they only notice players and zombies). The cost matters most here: sight between every pair grows with the square of the number, so it rides on the zombie scan's budget and only looks at people within a few tiles.
- S2: grudges between them. The memory already takes any name, so a survivor's id works as the "who".
- S3: the weighing and the fight take a person who is a body: the blow becomes our own wound rules on their record (the rules your hit on them already uses) and our own reactions.
- S4: sides. Who helps whom needs groups, which is Interaction.

**Already planned elsewhere, listed so nothing is missed.** Guns: stage 10. About twenty fixed cut-offs still to blur: piece 13. Timing a blow at a runner, and breathing: shelved, yours to reopen. A faster "reflex" brain on screen: discussed Dec 22, your call, no plan until you ask.

**Built but never run in game (no build needed, a list for your next session).** "Kind test" (v0.2.46, Fighting page): knowing a dangerous kind of zombie by its clothes. "Kite test" (fixed v0.2.47): it failed once through the test's own clock. A tough zombie being given up on (v0.2.42): the Tough test passed twice by killing it, the giving-up side has not been seen.

**Suggested order.** G1, G2, G3, then G7 by hand whenever you like, G4, G5 when the clips exist, G6 with multiplayer. Then stage 10, guns.

**Joe's calls for this piece (settled Dec 23).**
1. **Witnesses act by their nature:** most keep clear of you, the timid leave at once, a steady kind armed one steps in with a warning and fights if you strike again.
2. **A grudge can be mended by deeds, for now:** killing a zombie that is after them, treating their wound; only deeds they could see. Talking and gifts come with Interaction.
3. **Custom clips after guns.** G5 waits until then.
4. **The plan's order:** G1 the fight, G2 getting away, G3 witnesses.

**v0.2.65, Dec 23: G1, the fight has give and take** (`Defend.fightStep`, `Defend.fight`, `RT.duelTest`).
- **Faster.** The fight's look moved from the once-a-second flee job to the fight job: four times a second, and one nil check for anyone not turned on a player. `Defend.update` no longer runs the fight.
- **Giving ground.** Once per blow of theirs (keyed on the rest that follows it): the room wanted is `Fight.roomWanted` (0.5, more out of breath or under pressure) plus 0.1 for each 10 points of health they are down, held against a line of their own for that blow (`Grey.once`, "defend.back", 0.75 either way). Over it: a step back of 2.5 tiles straight away from you (1.5 when it was close), to a free square that really is further from you, with the backwards walk and the weapon up; faced at you until they arrive or 3 s pass. Armed only. Nothing else is done while the step is under way.
- **Breaking off.** Each look their health is compared with what it was when they last weighed it. Ten points down: the same weighing as when struck; if it now says go, they break off and get away, as when their weapon is lost. Bleeding does this by itself.
- The Duel test now waits for a blow, then a step back (8 s), then makes them badly hurt and waits for them to break off (3 s).
- Not checked in game: how the step back looks against a person (it is the move they use against zombies, which Joe has seen), and whether four looks a second feels right or twitchy.

**v0.2.66, Dec 23: G2, getting away properly** (`Defend.startAway`, `Defend.update`, `RT.getAwayTest`).
- **Where to.** Each leg weighs five ways (straight away, 40 and 80 degrees either side) at 10 tiles: the cosine of the turn, + 0.8 when the game's line check says a wall stands between you and that spot, - 0.5 when the straight way there from where they stand is walled off. Ten line checks a leg at most; a leg every few seconds, only for someone getting away from a player. If a line check fails it counts as open.
- **Far enough.** Out of your sight for 4 s and at least 6 tiles from where they last saw you: they stop ("out of your sight", or "behind a shut door" when they shut one on the way). In the open it is still 14 tiles, or 15 s unseen.
- **Doors.** The walk already shuts a door behind someone fleeing zombies; the same now for someone getting away from a person (`HN_Walk`'s door watch reads `st.away`).
- **Other needs wait.** `Goals.busy` is true while getting away from, fighting or warning a person; picking things up and bandaging stop for it too.
- **Not done, and said plainly:** the plan said this would reuse the zombie flight's scoring. It does not. That code is written round the shared zombie scan and could not take "a player" as the threat without being taken apart, and it is the most tested part of the mod. So this is a smaller weighing of its own, by the same idea. What is missing against the zombie flight: running to a known outside door and hiding in the furthest room, locking it, and peeking out before coming back. Those wait until the flight is given a threat list of people, which survivor against survivor needs anyway.
- The Get-away test: made weak and struck; PASS when it ends out of your sight or behind a shut door with other needs held; NOT PROVEN when it ends by distance alone (open ground).

**v0.2.67, Dec 23: G3, witnesses do something** (`Defend.witness`, `RT.witnessTest`). His call 1.
- **When:** once per blow of yours, for each survivor who sees you at that moment and holds a share of it (not for one who let it go as an accident; not while they are getting away, fighting, fleeing zombies, down or asleep).
- **Step in** (asked first): armed, and the fighting-back sum plus 0.4 a point of kindness over 50, less 15 because it is not their fight, is over their line (blurred 10, "defend.stepIn"). They face you, "steps in. Leave them alone." shows over your head, and they stand guard. Strike anyone again while they see you: they come at you, a defender's fight (it ends when you back off or go down). Ten seconds with no new blow, or you 7 tiles off or out of sight: they stand easy and keep clear.
- **Leave at once:** 0.4 a point of nerve under 50, plus half of what they hold for it (15 at most), plus 20 for a killing, plus 15 if already frightened, has to beat 10 (blurred 10, "defend.leave"). So the timid leave for a blow, and nearly everyone unarmed leaves for a killing. They get away as one struck does (G2's weighing of ways).
- **Keep clear:** everyone else. Marked to keep 7 tiles from you when they see you nearer, for as long as they hold it (the rule one who got away already had).
- "Show them" says which. The Witness test treats the nearest survivor as the witness three times with the nature fixed, then "you strike again"; nobody is hurt.
- Taken as ours, his to change: 15 for "not their fight", ten seconds of guard, the leave bar of 10. Not in: witnesses helping the one struck (treating them, standing over them), warning others, one who stepped in remembering you backed down.

**v0.2.68, Dec 23: G4, a grudge can be mended** (`Grudge.mend`, `RT.onZombieDead`, `RT.deedSaved`, `RT.amendsTest`). His call 2.
- **The sum.** What deeds have taken off is kept apart from the fading (`g.m`): what is held now is the faded amount less the mending, never under nothing and never under the share of a really bad one that never goes. A new harm starts from what is left and the mending is folded in.
- **The deed.** The game says when a zombie dies and who struck it last. If that was a player, the zombie was after a survivor (the question the fight already asks), and that survivor sees the player and holds something against them: 10 comes off. One pass over the bodies out per zombie death. A survivor's own body dying is not a zombie killed for anyone.
- **Only one deed so far.** His call named two; treating their wound cannot be done yet, because you cannot tend a survivor until Interaction. It goes in through the same `Grudge.mend` then.
- "Show them" says how many deeds have mended it. The Amends test sets a grudge and counts the deed by hand: 20 goes to 10, then nothing, never less; 80 cannot go under 20; unseen is not counted.
- Taken as ours, his to change: 10 a deed. Not in: a deed mending what a witness holds (it does, the same way, when the zombie was after that witness); saving them from a person.
- **A note on the checks.** While this was built one older check (a walk stuck on the way to the stairs) failed once and passed on every rerun, and the total number of checks run moved by one between runs. Something in the test rig is not the same every time. Not chased down yet.

**Joe's tests at v0.2.68, Dec 23: all four pass in game.** Duel PASS (a blow after 2.2 s, gave ground, broke off when made badly hurt). Get-away: twice NOT PROVEN in the open (clear by distance, 15 tiles; one of them shut a door behind them on the way, "getting away from someone"), then PASS beside cover ("got out of your sight"). Witness PASS (left at once; kept clear; stepped in, then came at him). Amends PASS (20 to 10 to nothing; 80 not below 20; unseen not counted). G1 to G4 work in game. The one error in that log is another mod's at game start, not ours.

### 15. Guns: the design for stage 10 (Dec 23; Joe: "Go ahead and build as much as you can with guns ... I'm going to bed. I want to test a shit ton of stuff")

The game facts are in `combat-facts.md` section G, what other mods do in `REFERENCE-NOTES.md` under "Guns".

**In very simple words.** Today survivors ignore guns. After this stage they pick up a gun and the right ammunition, carry real rounds and magazines, and shoot by the same sum the game uses for your own shot: the gun's hit chance, their Aiming skill, how long they have aimed, distance, moving, the dark, panic. They reload and rack with the game's timings, guns jam and wear as yours do, the shot is heard as far as yours is, and one who has turned on you can shoot you.

**The one thing everything rests on.** The game's shooting code cannot be called from Lua at all. So the shot is ours: our roll by the game's formula, then the game's own hit on the target, which H1 and stage 1 already proved from a body.

| # | Stage | You will see | One-press test | Leans on |
| --- | --- | --- | --- | --- |
| U1 | **A gun in their pockets** (built, v0.2.70) | Survivors want a gun and the ammunition that fits a gun they have; the gun keeps its rounds, chambered round, jam and magazine through a save | "Gun test": handed a loaded pistol and spare rounds; PASS when all of it is still right after the body is rebuilt | Pockets (tested) |
| U2 | **The shot** (built, v0.2.70) | A survivor aims and fires: hit or miss by the game's sum, the zombie hurt by the game's hit, the gun's own bang, a flash of light, zombies hearing it, one round less | "Shot test": a zombie 6 tiles off; PASS when a shot hit and its health fell, the rounds went down, and the noise was made; it prints the chance | U1 |
| U3 | **Reloading, racking, jams, wear** (built, v0.2.70) | They reload from their pockets with the game's timings, rack pump and bolt guns after each shot, clear jams by racking, and the gun wears | "Reload test": an empty gun and rounds; PASS when it is loaded again in about the game's time and the rounds left the pocket | U2 |
| U4 | **When to use it** (built, v0.2.71) | Against zombies the gun is weighed against the weapon in the other hand: the noise it makes, the rounds left, the chance to hit, how pressed they are | "Gunfight test": PASS on the choice and its reason, both ways | U2, U3 |
| U5 | **Shot at by a survivor** (built, v0.2.72) | One who turned on you and has a loaded gun shoots from where they stand instead of walking up to you; friends in the line stop the shot | "Shoot-me test" (you get shot): PASS when a round hit you through the game's own hit and the wound is named | U2, H5 (tested) |

**Taken as the answers until Joe says otherwise (his calls; he was asleep when this was built, and said to go ahead).**
1. The hit roll is the game's own, on the survivor's numbers (NPCs like players). Not a simpler curve of our own.
2. Ammunition is real: rounds and magazines in their pockets, used up. Nothing is free.
3. Guns jam and wear by the game's rules.
4. A shot is heard by zombies exactly as far as yours is, and survivors know it: they keep to the quiet weapon unless pressed.
5. A survivor's bullet wounds you by the game's own rules, and can kill.
6. A friend in the line of fire: they hold fire.
7. A closed window on the line is broken by the shot, as the game does.

**Not in this stage:** tracers and the gun's own flash picture (the game does not let Lua reach them; a flash of light is made instead), shotgun pellets as separate rolls (one roll, the game's shotgun hit chance), bullets going through one target into the next, shooting between floors, suppressors, aimed walking, bursts and full auto, survivors shooting each other.

**v0.2.70, Dec 23: guns U1 to U3** (`HN_Gun.lua`; `HN_Carry` read and make; `Fight.startMove`, `Fight.pickHook`, `Fight.onShot`; `Sound.shot`; eleven animation rules; tests `RT.gunTest`, `RT.shotTest`, `RT.reloadTest` on a new Guns page). Built in one night on Joe's word; none of it tried in game.
- **U1.** A gun's pocket entry carries: a gun (`g`), rounds in it (`am`), a round chambered (`ch`), jammed (`jm`), a magazine in it (`cl`), the round and the magazine it takes (`at`, `mt`). A magazine carries its rounds (`am`). Wanted from the floor: a gun when they carry none; rounds up to 60 and magazines up to 3 that fit a gun they carry. Which thing is in hand is still `Fight.arm`'s, asked first of `Fight.pickHook`: the gun only when `Gun.draw` has said so.
- **U2.** `Gun.chance` is the game's formula (facts G1) on the survivor's numbers, without the weather terms, stress, drink and headgear. Aiming time starts at the gun's own when the gun comes up and comes off about 37 a second (faster with Aiming); each shot puts a little back. The line is the game's line test; a friend within 0.75 of a tile of the line stops the shot; a closed window on the line is broken. The shot rides the swing engine: the firing move, then at 2 in 100 of the clip the gun's bang, a light (the game's own flash colour, radius 18), the world noise through `Sound.shot` (no source, marked as theirs), the roll, and on a hit the game's `Hit` with the damage put right for skill (the game takes x0.3 for a wielder with no levels).
- **U3.** Rounds and the chamber follow vanilla's own shot code; pump, bolt and lever guns set "needs racking". The jam and unjam chances are the game's sums written out (its own calls want a player). Wear: 1 in the gun's own number per shot. Reloading runs on the fight job with the game's stand-in times over the game's reload speed: eject 1.2 s, fill a magazine 0.5 s a round, insert 1.5 s, rack 1.2 s (0.6 a shotgun), loose rounds 0.59 to 2.5 s each by kind of gun.
- **What may bite in game, and what each test will show.** The firing and loading clips are the player's, on rules of ours in the standing state: seen only in game. `IsoLightSource.new` and the cell's lamp list from Lua: read, not run. The gun's own getters (`getAmmoType():getItemKey()`, `getMagazineType`, `getWeaponReloadType`) are read from the jar; the Gun test prints what each returned if it is not what a pistol should say. Whether zombies really come to `getWorldSoundManager():addSound(nil, ...)`: the Shot test only checks the call was made; watch whether they turn.
- Not built yet: U4 (when to use it) and U5 (shot at by a survivor). So nothing in play draws a gun: a survivor who picks one up carries it.

**v0.2.71, Dec 23: guns U4, when to use it** (`Gun.weigh`, `Gun.think`, `Gun.target`, `Gun.worthOf`, `Gun.past`, `Gun.nerve`; `Pressure.carryHook`; test `RT.gunfightTest`). Not tried in game. It leans on U2 and U3, which are not tried either: test those first.
- **The choice**, in HN_Pressure's own unit (zombies). `short` = what is on them (those after them within 8 tiles, being hurt, hemmed in, the dark) less what the weapon in the other hand carries (a fifth of it when out of breath) less 0.4 of their own nerve. `gain` = what the gun carries (rounds ready, pocket rounds at half, x the chance to hit at that distance / 2 hits a zombie) less its noise (1.5 zombies per 100 tiles heard; half when it is already loud) less what the other weapon carries. They draw when the lesser of the two is over 0, by their own line (0.75 either side). Once up it stays up until the other weapon would do by 1.
- **Numbers that are Joe's to change**: `Gun.NERVE` 0.4, `Gun.NOISE` 1.5, `Gun.HITS_EACH` 2, `Gun.SPARE` 0.5, `Gun.LOUD` 0.5, `Gun.WINDED` 0.2, `Gun.EASE` 1, `Gun.CALM_MS` 6 s, `Gun.PATIENCE` 0.8, `Gun.HURRY_R` 3 tiles. With these an ordinary person with a bat draws at four zombies.
- **With the gun up.** "Is this fight worth it" counts what the gun carries, noise and all, so someone who would have left may stand. Being winded is no reason to back off. They shoot standing still only, the nearest one after them that they know of, in range and in sight; they wait for their aim while the chance is under 0.8 of what it will be, unless it is within 3 tiles. One in arm's reach is shoved. Empty: reload; nothing to load: put away. Nothing after them for 6 s: put away.
- **Left out, said plainly**: no shooting on the move, no choosing a far target over a near one, no saving the last rounds, no telling others before firing. A survivor with empty hands and a gun still runs from one or two zombies as before (the gun is thought of at about three).

**v0.2.72, Dec 23: guns U5, shot at by a survivor** (`Gun.atPerson`, `Gun.partsRead`, `Gun.partsNew`; `Defend.gunHook`, `Defend.gunArms`, `Defend.gunEnd`, `Defend.GUN_WD`; test `RT.shootMeTest`). Not tried in game. It leans on U2 (the shot) and on H5 (the fight with you, tested). All five gun steps are now built; none is tried in game.
- **In the fight.** HN_Defend's look of the fight asks the gun first. With a gun and rounds for it: draw; then reload or rack if it wants it; then, when they see you, you are in range and the line is clear, stop, face you, wait for the aim unless you are within 3 tiles, and fire. No line (a wall, a shut door, a friend within 0.75 of a tile of it), out of range or out of sight: the fight's own walk takes them nearer. You within 0.7 of a tile: a shove. Gun up and no shot at arm's length: a shove too. Out of rounds, nothing to load: put away for the rest of that fight. The fight over (they stand down, or break off): put away.
- **Your wound** is the game's own (`player:Hit` with the gun, the bullet branch of the wound roll, facts D and G8): we read your 17 parts before and after and name what is new. A critical hit knocks you down, as with any weapon from a body. If the game's hit throws with a gun, the wound roll alone is used and the Shoot-me test says FAIL with the game's words.
- **Fight or get away.** `Defend.GUN_WD` 3: a gun with rounds counts as a weapon of that top damage (a bat is 1.1), in their pocket or in your hand. So an armed-with-a-gun survivor is surer of themselves, and one facing your loaded gun with a bat is less so.
- **Left out, said plainly**: no warning shot, no threat with the gun up before firing (a hostile one's warning is still words), no taking cover, no shooting at a player on another floor, survivors still never shoot each other.
- **Test order for the five gun tests**: Gun, Shot, Reload first (they stand alone); then Gunfight (leans on Shot and Reload); then Shoot-me (leans on Shot and on the Duel test's start).

**v0.2.73, Dec 23: stage 11, what fighting does to them** (`Health.partPain`, `armPain`, `legPain`, `painFactor`, `partSlow`, `armSpeed`; `Gun.selfTest`; test `RT.combatTest`, also in "Run all checks"). Pure sums: nothing new to watch in play, so it does not lean on any untested step.
- **Pain** is the game's own per part (`BodyPart.getPain`): 1.7, 2.5 and 3.7 a unit of scratch, cut and deep-wound time left; a bite 50 (30 bandaged); a bullet 50; glass 10; burn and fracture time; all over 1.5 under a bandage. Stitches and wound infection add to it in the game and are not built.
- **A blow** (`CombatManager.getDamage`): arm pain (both hands, forearms, upper arms) over 10 divides the damage by a tenth of it, by 30 at most. Applied to a weapon blow and a shove. A stomp uses leg pain (thighs to feet). A shot loses a tenth of the arm pain from its chance.
- **Swing speed** (`getArmsInjurySpeedModifier`): the right arm's wounds over the part's own numbers, plus a tenth of a part's pain over 20. The game folds this into its swing speed and keeps that at 0.8 or more; our swing moves play at a fixed speed, so here it lengthens the pause between blows instead, by a quarter at most (`Health.ARM_FLOOR`). Said plainly: that is our stand-in, not the game's exact effect.
- **Combat self-test**: 12 checks. Eleven are sums. The twelfth-but-one asks the game for all 45 calls the gun code makes on a gun, on a scratch pistol, and names any the game does not have. Press it first: it is the quickest way to know the gun steps can work at all.
- Stage 11's last part, bringing the docs up to date, was done at v0.2.87 ("Where combat stands" at the top, and `session-notes/combat.md`).

**v0.2.74, Dec 23: two small things found on the way.** Reading the game's injury-speed rule for the arms showed the limp (v0.1.132) had left out one line of it: under a bandage a part slows them half as much (a bandaged foot counts 0.7 first). Now in `Health.partLimp`. And `Carry.list` (the "what they carry" button) says what a gun and a magazine hold. Pure sums and text.

**v0.2.75, Dec 23: hand them a gun** (`RT.giveGun`, three buttons on the Guns page). A test tool. The gun is full and chambered; the rounds and the magazine are whatever the gun itself says it takes, so nothing but the gun's name is ours. Why: no one-press test shows the rifle stance, a pump worked after each shot, or loading round by round; with a shotgun in a survivor's pockets and a few zombies made by hand, they can be watched. Found while writing it, from the game's own files: the revolver takes .357 in this version, a gun's reload type comes back as an object whose text is "handgun", "shotgun", "revolver" (the game's own Lua turns it to text the same way we do), and a round's item name comes back as plain text.

**Joe's test, Dec 24 (v0.2.75 in game).** Combat self-test 12 of 12. Gun test PASS. Shoot-me PASS (shot 2 hit, a bullet lodged in the neck, he was knocked down). Gunfight PASS by its own tally (bat for one, gun for five, fired), but the console showed an error on both shots at a zombie. Reload test FAIL ("holds 11 rounds where 6 went in"). Shot test not run (Invisible was off, not pressed again). Hand-a-gun buttons not pressed.

**v0.2.76, Dec 24: the two faults from that test.**
- *Every shot at a zombie threw.* The firing clip sets `ZombieHitReaction` to "Shot" on the one who fires, as the player's clip does. `CombatManager.processHit` then picks the real reaction, and to do so casts the wielder to a player: a body is not one. Our earlier reading ("no unguarded player cast on the firearm path") missed it because the cast sits behind that one variable. Fix: `Gun.reaction` picks the finished reaction itself by the game's rule (head on a critical hit, belly from front or behind, chest, shoulder or leg from a side) and the game is handed that; it plays it down the same path as a bat's "HeadLeft". The left and right of a side shot is our best reading. The harness zombie now throws on a bare "Shot" as the game does. Call rate: once per shot that hits a zombie.
- *Reload test on someone already armed.* Their own gun went back in their pockets once the test's was drawn; part way through the hand was picked again and the fuller gun came up. Now any gun, and any magazine or loose round of the test's kind, waits outside their pockets until the answer.
- Still to test: Shot (Invisible on), Reload again, Gunfight again (read the console for errors), the three hand-a-gun buttons.

**v0.2.77, Dec 24: tests that run themselves** (`HN_Auto.lua`, `HN_AutoOrder.lua`, `tools/autotest.sh`, `tools/click-game.ps1`). First run from outside, on v0.2.77 in a copy of the test save (`Saves/Sandbox/HN_AutoTest`): Combat self-test 12 of 12, Gun PASS, Reload PASS (the v0.2.76 fix), Shot PASS (first time run; no error on the shot at a zombie, the other v0.2.76 fix), Gunfight PASS with no errors. Shoot-me NOT RUN: the survivor had not yet seen the player a moment after Invisible went off; the order needs a `wait:` there. Open: whether the boot gets past the debugger's break on error with nobody there. The switch now goes off as our first shared file loads, but errors thrown by loose files in the game's own folder come before any mod; if those still stop it, it is Joe's call what to do about those files.

**v0.2.78, Dec 24: the self-run gets through with no hands.** Joe had to untick "Break On Error" and press Resume on the first runs; his screenshot showed the debugger standing on an error drawn on the main menu's first frame. Cause, read from the game: the switch starts off, and the game itself turns it on at the end of its start-up, right after its boot event, which undid ours. It now goes off as the main menu opens, which is the first moment after that and before the first frame. Result: launch to tests in about a minute, a whole round in about three (the eight-minute waits before were the debugger). Second hands-off round: Combat 12 of 12, Shot PASS, a shotgun handed over, game closed, no errors. New step `face` turns the nearest survivor to the player, for the tests that want to be seen first. Third hands-off round, with `face` then `wait:4`: Shoot-me PASS (shot from 6.2 tiles with the shotgun handed over the round before, a bullet lodged in the right forearm). So every gun test has now passed in game: Combat self-test, Gun, Reload, Shot, Gunfight, Shoot-me. The test save is not put back between rounds: survivors and what they carry build up in it.

**v0.2.79, Dec 24: gun, quiet weapon, or leave** (Joe: "How are NPCs deciding when to use guns now? Is there a more better way?" then "build it"). The old rule drew the gun when the quiet weapon fell short and the gun added something, with a flat price for the noise, and looked no further than 8 tiles. The new one prices three things in zombies and takes the cheapest, by the person's own line:
- *Quiet weapon*: what is on them less what it carries; nothing when it will do. A bolder person shrugs off a little more by hand (`Gun.NERVE` 0.4 of how far their nerve is from an ordinary person's).
- *Gun*: what it cannot carry, plus noise, plus rounds. Noise: `Gun.NOISE` 1.5 for each 100 tiles it is heard (what they cannot know; half indoors), plus `Gun.HEARD` 0.5 for each zombie they know of that is not after them yet and for each of a crowd they can hear; half when already loud. Rounds: `Gun.ROUND` 1 x ln((stock + 1) / (stock left + 1)): a dozen of sixty costs 0.2, the last three 1.4.
- *Leaving*: what they need the fight for (HN_Pressure's need).
- Those after them are counted as far as the gun reaches, `Gun.LOOK_R` 20 tiles at most, and the odds are reckoned at the nearest one's distance: a good shot starts early, a poor one waits.
- Someone walking somewhere stops to shoot; someone getting away does not.
All of these numbers are Joe's to change. What it comes to for an ordinary person with a bat and a full pistol in the open: bat for up to three, gun from four; with six more known nearby that are not after them, no gun at any number (they keep quiet or leave); on their last three rounds, no gun.
Tests: Gunfight test now sizes its crowd by the person's own numbers and says from how far the first shot went; new Coming test (the same from 14 tiles); Combat self-test step 6 checks the three-way choice. In game by self-run, v0.2.79: Combat 12 of 12, Gunfight PASS (gun for 5: bat 3.2 short, gun costs 2.3), Shot, Gun, Reload, Shoot-me PASS, no errors.
Coming test in game, twice, on a survivor with little Aiming: (1) five from 14 tiles: gun up with the nearest 6.3 tiles off (41 in 100 there), first shot from 5 tiles; (2) four from 14 tiles, a shot already fired a moment before so the noise was half price: gun up at 8.6 tiles, first shot from 7.4, a hit. So a poor shot waits for them to come nearer, as meant, and "already loud" brings the gun out sooner. As first built the Coming test made one zombie, then the rest: the one walked up meanwhile and the "PASS" was a shot from half a tile; it now makes the whole lot at once and fails on a first shot from 3 tiles or less.
Not judged yet (Joe's eyes): how it looks when they stop walking to shoot; whether four is the right number for an ordinary person; whether 0.5 for each known zombie in earshot is dear enough.

**v0.2.80, Dec 24: a reload that looks like one** (Joe: "reload animation is weird. its like he has to reach into his pockeet for every shell, like a shotgun. try some custom animations for this"; then "keep into coinsideration modded guns too, like brita, guns of marz"; then "we are going to have to have animations for when an npc is reloading a magazine, reloading a gun with a magazine, and putting bullets or shells directly into the gun depending on the gun").
- *Cause.* Every step of a magazine reload (magazine out, each round pressed in, magazine in) showed the one "magazine in" clip on a loop, so the hand went to the pocket over and over.
- *Fix.* One rule file a step, each with the clip the game plays for a player at that step (read from the game's `AnimSets/player/actions`): magazine out = the "magazine in" clip backwards, once; rounds into a magazine = `Bob_IdleLoadMagazine`, the magazine held in the hands, one loop a round; magazine in = once, forwards; shells or rounds straight into the gun = the gun's own load clip, one loop each; rack = once. Fifteen rule files, `HN_HumanGun*.xml`.
- *Fitting clip to step.* The game ties a player's reload to the clip; ours runs on the mod's clock. So each clip is played at its length over the step's time (`HNGunSpeed`), lengths in `Gun.CLIP_S`, measured from the game's clip files.
- *Judgement call, Joe's to overrule:* he asked for custom animations. The game already has a clip for each of the three things he listed, made for exactly this, so these are our own rules over the game's clips, not hand-made clips. If one still looks wrong to him, a hand-made clip for that one step is the next thing; the game's clips are plain text files, so it can be done, but it is a much bigger job and the result would be built from the game's own animation data.
- *Modded guns.* Nothing names a gun. The steps come from the gun itself (magazine or not, one action loads it full). The moves come from its reload type: all eight the game has are placed (Guns of Marz uses only those). A gun with a reload type of its own (some gun frameworks let mods add them) is placed by what it is: held like a handgun it reloads like one, like a revolver if it takes no magazine; anything else like a rifle.

**v0.2.81, Dec 24: changing weapons is shown** (Joe: "and weapon swap animations too if arent already done"). Until now the bat and the gun changed places between two frames.
- What they hold is still settled at once (every rule goes by that). What is *shown* follows over two half-second moves on the swing engine: the old weapon goes where it is carried, then the new one comes out; the weapon in the hand changes half way through each, as the game does for a player. They cannot swing or shoot meanwhile; the aiming time starts when the gun is out.
- The moves are the game's own for a player (`AttachItem_*` / `DetachItem_*`): back, holster right or left, belt left or right. Ten rule files, `HN_HumanSwap*.xml`.
- Where a weapon is carried is asked of the game: the weapon's attachment type looked up in the game's own table of carrying places (`ISHotbarAttachDefinition`), so modded weapons go where their makers said. Fallback: a handgun to the holster, a long gun or anything two-handed to the back, the rest to the belt.
- Only for someone standing still. Walking or getting away: at once, as before. A walk order half way through drops the rest at once.
- Used where a survivor chooses the gun or puts it away, and when one who has turned on you draws while standing.
- Not built: the put-away weapon is not shown on the body (no bat on the back). The game can show attached weapons on a body; that is a build of its own.
- New one-press Swap test (Guns page). Harness only so far: the game was in Joe's hands when this was built.
- For Joe's eyes: whether a second with no blow is too long when a zombie is close; whether the clips look right on a body.

**v0.2.82, Dec 24: a gun is pointed only when it means something** (Joe: "and stance animations for guns"; "players should only see an npc aim when they are about to use or threatening to use the weapon").
- Until now a gun that was out was always pointed. Now: out and nobody to aim at, held low (`HNHold`, the game's own low stance for a handgun and for a long gun, two rule files); someone to aim at, up (`HNAim`, as before); a shot brings it up; loading, low. HN_Fight leaves a gun's stance to HN_Gun.
- The threat: one who warns you off (hostile by nature, or stepping in for someone you struck) and carries a gun with rounds draws it and points it at you while the warning stands (`Defend.gunThreat`). Leave: lowered and put away. Stay: the fight finds it in their hand.
- Not built: walking, running and sprinting with a gun still use the ordinary walk. The game has clips for each (and limping ones for a long gun); they sit in blended rule files, which need the game to check, so that is the next build once the game is free.
- Harness only so far (the game was in Joe's hands).

**v0.2.83, Dec 24: a survivor reads a weapon pointed at them** (Joe: "an npc should also see a weapon being pointed at them as a threat or warning. a melee when close enough"). The mirror of v0.2.82.
- *When it counts:* they can see you (knowledge from sight); you are in the fighting stance with a weapon in hand; they stand inside where you point (`Defend.AIM_COS` 0.94, about 20 degrees); and inside its reach: a gun's own range, or `Defend.MELEE_R` 2.5 tiles for anything else. It must stay on them `Defend.THREAT_MS` 1 s; a sweep past is nothing. Any gun counts as loaded: they cannot know.
- *What they do,* weighed as a blow is (temper, nerve, the weapons, health, build, any grudge), but milder, since nobody is hurt: they would get away, so they back away from you, using cover; or they would fight, so they warn you to lower it, their own gun up if they carry one. Lower it, or leave their sight, and they stand easy after a second. Keep it on them `Defend.WARN_MS` 5 s and they come at you.
- Joe's calls, left as they are until he says: no grudge is added for being threatened; the numbers above; whether raised fists should count (they do not).
- New one-press Threat test (People page). It stands in for your aim, since a button cannot hold your mouse; to try the real thing, hold your aim on someone and read the console.
- Harness only so far (the game was in Joe's hands).

**v0.2.84, Dec 24: loading at a walk** (Joe: "do the upper body trick so they can reload while walking").
- *Rule, as a player:* the game's reload actions go on at a walk and stop at a run. A survivor walking somewhere, or getting away at a walk, now loads as they go (before: no reload was started on the move, and getting away dropped one). At a run it is dropped and started again when they slow. `Gun.WALK_RELOAD` off gives the old behaviour.
- *Why not the game's own way.* For a player the game layers a reload over the walk with a rule that names the bones it drives. Read from the jar: those bone weights are applied only in a sub-layer; sub-layers come from the game's state files; and those are read from the game's own folder only, so a mod cannot add one for a zombie body.
- *What we do instead:* a clip with no movement in it for the legs. `tools/make_upper_clips.py` copies each of the game's 13 reload clips keeping only the upper spine and what hangs from it, plus the two weapon bones (24 bones kept, 21 left out). In the walking state two rules tie for first place and both play: the legs' (our walk rule word for word) and the hands' (the upper clip, on top).
- *Not proven:* nothing but the game can say whether a bone the top clip has no movement for is left to the walk underneath. Another mod ships clips of this shape, which is the reason to think so. If the legs freeze or slide in game, that is the answer, and the switch goes off.
- *Joe's call:* the upper clips are made from the game's animation files. They sit in the mod folder (the game needs them, and the Workshop upload would carry them), but they are kept out of the GitHub repository by `.gitignore`: only the tool that makes them is in it. Say if you want them in.
- Harness only so far (the game was in Joe's hands).

**Planned, not built: saying things without words** (Joe, 2026-12-24: "i do plan to have custom npc animations for them to communicate without words. like a wave, a back off, a throat slit, a surrender, etc. like an emote wheel. player will have them too"). Belongs with Interaction. What it needs, when its turn comes: the list of signs and what each means to someone who sees it (by nature and by what they know of the signer); a way for the player to pick one (a wheel); survivors choosing to sign instead of acting (the hostile warning of stage 9 is the first user: "back off" before coming at you); and the clips. The game has a set of emote clips for players (its own emote wheel) to look at first, as with the reload.

**v0.2.85, Dec 24: the first self-run of v0.2.80 to v0.2.84, and two test fixes.** In game, hands off, no errors: Combat self-test 12 of 12, Gun (held low), Reload (10.7 s against the game's 8.6), Shot, Swap (1 s out, 1.2 s away), Gunfight, Threat (backed away) and Coming (gun up at 6.9 tiles, first shot from 6.1) all PASS.
- The Coming test failed once: the save has runners and one of its four was on the survivor before the gun was out (she shoved it down and shot it). The test's zombies are now made shamblers (`doShambler`).
- New self-run step `hour:<n>` (`GameTime.setTimeOfDay`): at night the survivor did not see the player and two tests would not start.
- Shoot-me would not start five times: the nearest survivor could not see the player or stood beside them (the test save keeps everyone from earlier runs). **v0.2.86**: self-run step `place:<tiles>` (`RT.spawnInSight`: a new survivor down a straight open row, facing the player) and `RT.testPick`, which `RT.nearestRecordWithBody` returns while that body stands; cleared when the run ends. With it Shoot-me PASS in game on v0.2.86: drew, shot from 7.5 tiles, a bullet in the left upper arm, no errors. All nine gun and combat tests have now passed in game on the v0.2.80 to v0.2.84 work.
- Not seen by anyone yet: how any of it looks, and whether the legs keep walking under a reload.

**v0.2.87, Dec 24: the gun and their nerve, and the wrap-up** (Joe: "go"). The three rows of the pressure table that waited for guns.
- Four happenings through `HN.news`, sizes in `Pressure.EVENTS` (starting guesses, his to change): `dry` 8 (the shot that empties the gun), `jammed` 10 (told instead of dry, never both), `noRounds` 15 (empty with nothing on them to load, as the gun is put away), `reloaded` -8.
- `reloaded` is told once, when a run of steps that put rounds in ends and the gun can fire (`st.gunLoaded`). The last step is often the rack, so it hangs on the run, not on the step. A rack alone (a pump after a shot, a jam cleared) tells nothing.
- Their own gunfire: `Pressure.around` counts `st.shotAt` within `Pressure.LOUD_MS` as `Pressure.LOUD`, "their own gunfire", and not on top of another loud noise. A survivor does not "hear" their own shot (HN_Sound), so until now only other people's gunfire weighed on them.
- Call rate: the happenings land on the event (a shot, a reload's end, a gun put away). The gunfire weight is one compare in a sum that already ran.
- Harness section 110. Pure sums on top of gun steps already passed in game, so nothing new to watch in play.

### 16. What combat still owes: the plan for the parked work (2026-12-24; Joe: "plan what isnt built so we ccan start moving on with other modules")

Nothing here is built. It is written down so combat can be left and picked up again without anything being lost. Each part says what it is, how it would be built, what it waits for, how it is tested and how big it is. Sizes: small is one build, medium two or three, large a stage of its own.

**In short: three rounds, each waiting for something else.**

| Round | What | Waits for |
| --- | --- | --- |
| A. Small fixes | One behaviour gap and one grudge | Nothing. Can be done any day |
| B. The looks round | Everything about how fighting looks | Joe's word that it is time for custom animations ("once more of the mod is built") |
| C. Other people | Survivor against survivor, witnesses helping, signs | The Interaction module: survivors noticing each other, and groups |

#### Round A: small fixes (no waiting)

| # | What | How | Test | Size |
| --- | --- | --- | --- | --- |
| A1 | **An empty gun is loaded before it is put away** | Today a survivor whose fight ends with an empty gun holsters it empty, and loads it at the start of the next fight. When nothing is after them and they carry rounds for it, the reload runs first and the gun goes away after. One check where the gun is put away for "nothing is after them any more" | Reload test, extended: ends calm with the gun loaded and put away | Small |
| A2 | **A weapon held on them is remembered** | Today a survivor you point a gun at backs off or warns you, and forgets it. A grudge like the one for a blow, smaller, through the grudge memory that already exists. Mended by a deed like any other | Threat test, extended: afterwards the Grudge list names you | Small. **Joe's call first**: is a threat worth a grudge at all, and how big next to a blow |
| A3 | **The numbers** | The gun-choice prices (noise 1.5, a round's worth, nerve 0.4) and the gun's four happenings (dry 8, jam 10, no rounds 15, reloaded -8) are starting guesses | Coming and Gunfight tests print the sums; change a number and press again | Joe's, whenever he has watched enough fights to have an opinion |

#### Round B: the looks round (waits for Joe)

The order is by how much each shows in ordinary play.

| # | What | How | Test | Size |
| --- | --- | --- | --- | --- |
| B1 | **Moving with a gun out** | The game has clips for standing, walking, running and sprinting with a handgun and with a rifle, and limping walks for a rifle. Our walk rules pick a clip by pace and limp; a gun in hand adds one more choice (the variable the stances already use). The game's own rules for these are blended (several clips mixed by speed), so each is checked in game before the next is written | "Carry walk test": a survivor handed each kind of gun walks, runs and sprints a set path; judged by eye, the test says which rule played | Medium |
| B2 | **The put-away weapon shown on the body** | Every character in the game has a list of attached items (a bat on the back, a pistol in a holster), and zombies use it already. Where a weapon goes is known (the swap shown in v0.2.81 asks the game's own table). So: attach on put-away, detach on draw, at the moment the swap move reaches the body | Swap test, extended: the game is asked what is attached before and after | Small to medium. One unknown to settle first in game: whether an item attached to a zombie body draws in the right place |
| B3 | **Hits look like what they were** (G5 of piece 14) | A different reaction for head, body, arm and leg, and two for the ground. The part hit is already known at the blow. Needs clips of our own | "Flinch test": each clip in turn, judged by eye | Medium, plus the clips |
| B4 | **Reloads, swaps and stances made by hand** | Today these are the game's own clips, and for reload at a walk a cut-down copy of them. Clips of our own would let a reload differ by mood (calm, hurried, panicked) and by cover, and would end the copy of the game's files | Reload and Swap tests still pass; judged by eye | Large. The clip work is the size, not the code |
| B5 | **Upper-body copies kept or replaced** | If B4 is done, the generated copies go. If not, Joe's open call stands: whether they belong in the GitHub repo | none | His call |

How clips would be made (for B3 and B4): in Blender on the game's skeleton, exported as the game's text clip format, one rule file each. The tool that cuts a clip down to chosen bones already exists and proves the format can be written.

#### Round C: other people (waits for Interaction)

| # | What | How | Waits for | Size |
| --- | --- | --- | --- | --- |
| C1 | **Signs without words: the emote wheel** | The game has player emotes already (wave goodbye, come here, follow me, freeze, cease fire, insult, shrug, shout), each with one-handed, two-handed and rifle versions. Three parts: (a) a survivor plays one, with our rule files on those clips; (b) a survivor reads one, yours or another survivor's, if they saw it, and weighs it by their nature and what they know of the signer; (c) a wheel for the player. The first user is already built: the hostile warning ("back off") before they come at you, and the gun held on you. Joe's own list adds throat slit and surrender, which the game lacks: clips of our own | (b) needs survivors to notice each other for survivor-to-survivor signs. Player-to-survivor signs need nothing new | Large. (a) and (c) are small; (b) is the real work |
| C2 | **Survivor against survivor** | Outlined in piece 14 as S1 to S4: they notice each other (cost first: it rides the zombie scan and looks only a few tiles), grudges between them (the memory already takes any name), the fight on a body (our wound rules, which your hits on them already use), and sides | Interaction: noticing, then groups | Large |
| C3 | **Witnesses do more than keep clear** | Treating the one struck, standing over them, warning others, remembering that you backed down. Each is one more choice in the witness weighing that exists | C2's first step (they must see each other) | Medium |
| C4 | **Moving as a group** | Found by the Stress test: a crowd keeps its direction and runs with the people in sight (v0.2.89), but nobody waits for anyone or follows anyone | Groups and trust | With groups |
| C5 | **More than one player** (G6) | One helper, "which player is this about", wherever the first player is taken today | Multiplayer work | Small, harness only until then |

#### Not planned, on purpose

- **A faster "reflex" brain** (discussed Dec 22): his call, no plan until he asks.
- **Blow timing at runners, and breathing**: shelved by him, code left in.
- **The noise of blows drawing zombies, as a weight on their nerve**: left out (see "Where combat stands").
- **Steering round moving people**: the game's pathfinder ignores them. The slowing rule of v0.2.89 covers most of it. Reopen only if a later Stress test says so.
- **The launch that froze once** (2026-12-24, before the world loaded; its log was overwritten): not seen again in the launches since. If it returns, the test script now keeps the first log.

#### Joe's calls, gathered

| Call | My suggestion, his to change |
| --- | --- |
| Is a threat worth a grudge (A2)? | Yes, about half a blow's |
| The gun and nerve numbers (A3) | Leave them until he has watched fights |
| When the looks round starts (B) | After the next module, as he said |
| The upper-body copies in GitHub (B5) | Keep them out |
| Which signs, and what each means to whom (C1) | Start from the game's eight, add his four |
| The reflex brain | No plan until asked |

**Suggested order from here.** Leave combat. A1 can ride along with any day's work. The next module is his to name; the standing plans are `needs-progression-plan.md`, `survival-plan.md` and `health-plan.md`.

## Stages

One commit each, one test button each. Every stage touches the game (animations, hits, items), so none stacks on an untested one: each waits for your test. The order is Joe's (Dec 20).

| # | Stage | You will see | One-press test |
| --- | --- | --- | --- |
| 1 | **The swing engine, and the shove** | A cornered survivor shoves the zombie back, sometimes onto the floor. Zombies still can't hurt them | "Shove test": a zombie is put on a survivor; PASS when it staggers or falls |
| 2 | **Stomp** (built v0.2.17, after stage 8's standing rule as planned) | A survivor stamps on a floored zombie until it is dead, if no other is near. The first kills with empty hands | "Stomp test": a floored zombie; PASS when it dies and its health fell by the game's sum after every stomp |
| 3 | **Pockets and bags** | Survivors carry real things, pick up what they have seen, and still have them after a reload | "Carry test": an item is put where they can see it; PASS when it is on them, and again after the body is rebuilt |
| 4 | **Zombies hurt survivors** | Bites, scratches and cuts with the game's odds; clothes stop some; they flinch, cry out, bleed; three at once drag them down | "Bite test": a zombie bites until a wound lands; PASS with the part and wound named, then the survivor is healed |
| 5 | **Infection and turning** | The bitten sicken and die on the world's clock, fall dead, and get up as zombies | "Turn test": an infected survivor with the clock run forward; PASS when a zombie stands in their clothes and the person is gone from the list |
| 6 | **Bandaging** | A wounded survivor bandages the wound with what they carry | "Bandage test": a wound and a bandage; PASS when the wound is bandaged and the bandage is used up |
| 7 | **A weapon in hand** | Survivors pick up a bat, an axe or a pan they have seen, and swing it with the weapon's own reach, damage and wear | "Weapon test": a weapon in sight and one zombie; PASS when they take it, and the health lost matches the game's sum |
| 8 | **Fight or run, and loud noise** | They stand against one or two when armed, back off from more, shove and leave with empty hands; they get away from alarms and close gunfire | "Stand test" (1 zombie: fights), "Crowd test" (5: leaves), "Alarm test" |
| 8b | **Stronger zombies** (piece 12, Joe's ask of Dec 21; where it sits is his call) | They size up runners, tough ones and other mods' zombies from what they see and what the fight teaches them, and deal with each differently | The five tests in piece 12 |
| 9 | **People against people** | Hit one and they fight back or run; their hits wound you as a player's would; the pinned contest; a rare hostile one attacks first | "Self-defence test" and "Hostile test": PASS on the choice and its reason |
| 10 | **Guns** | Survivors who find a gun and ammo aim, shoot and reload by the game's rules | "Shot test" |
| 11 | **What fighting does to them, and wrap-up** (hurt arms and the self-test built, v0.2.73; the gun's effect on nerve and the docs, v0.2.87) | Hurt arms weaken swings; the module's self-test in "Run all checks"; the docs brought up to date | "Combat self-test" |

Stage 1 opens with the one fact everything rests on, as the chase plan did: a tiny build whose only job is a button that has a survivor's body hit a zombie through the game's hit, and reports what the game did (health, stagger, what the zombie does next). If that fails in your game, the plan changes before anything is built on it.

Versions: stage 1 is v0.2.0.

**Built so far.** v0.2.0 (2026-12-20): the first half of stage 1, the proof. `HN_Fight.lua` holds the swing engine and the shove (the game's own hit, the knock-down roll, breath, Strength XP); every body is flagged so the game's own bite never starts on it; the test window has "Hit test" (a shove, then a plain blow, then what the zombie does next, all in one console line). Joe's Hit test passed in game (the shove landed on the move's own hit event at 126 ms, the zombie staggered, then stood at the survivor in its lunge state without biting: the "don't attack" flag holds).

v0.2.1 (2026-12-20): the second half of stage 1. Survivors shove by themselves (`Fight.react`, 4 times a second per survivor): a zombie they know of, that is after them, standing, within arm's reach and with nothing between is shoved off, then a short rest. A zombie that hasn't noticed them is left alone. They still leave as before; the shove is how they break away, and it covers cornered. A zombie the game itself has set on a survivor keeps its place in the chase list. Test window: "Shove test". v0.2.2 and v0.2.3 (after Joe's two runs): the test zombie starts within arm's reach; the shove check runs before the look that orders a flight, and a walk order given mid-shove waits for the shove to end (in his run she was told to sprint in the same frame she felt the zombie, and was gone before the shove check came round). **Shelved by Joe, 2026-12-20** ("lets circle back to it when we have group fighting actually"): the Shove test still failed in his v0.2.3 run. The shove itself works in game (Hit test). The likely cause of the last fail, read from his console and not yet proven: the test only sets the zombie's own target on the survivor, and the game drops a target it has not just sensed, so by the time she felt it the zombie was "after" nobody and the rule rightly left it alone; our own chase list noticed her only later, 7 tiles off. When this is picked up again: have the test seat the zombie in the chase list (or hit it first), and add a console line saying which check turned a shove down. The code is left in.

v0.2.4 (2026-12-20): stage 3, pockets and bags (`HN_Carry.lua`; the design is piece 10 above). Test window, Carrying page: "Carry test" and "What they carry". Joe's Carry test passed at v0.2.5 (the test's own floor check was wrong at v0.2.4).

v0.2.6 (2026-12-20): stage 4, zombies hurt survivors (the second half of `HN_Fight.lua`, as piece 3 describes): reach, beating it off, the game's three lines, where it lands, clothes, the wound and the part's health, drag-down by the world's settings. A bite wound now has the game's healing time and bleeds. The zombie's bite move is `bumped/HN_ZombieBite.xml`, started with the game's bump; whether that plays in game is what the Bite test reports ("on the bite move's own moment" or "on the clock"). Not in it: infection (stage 5), a covered mouth, helmets, holes in clothes, panic from a bite, a sprinter slowing them. Test window, Fighting page: "Bite test". Joe's first run (v0.2.6): the Bite test failed (a lone zombie stood about 0.7 tiles off and never came within 0.72), but in ordinary play the same build worked: the survivor shoved zombies off by herself several times (so the self-shove shelved at stage 1 does work in real play: Joe, "push works, confirmed"), zombies went to bite her, and three of them dragged her down. v0.2.7 adds a little to the biting reach for the body's own width (0.80). Waiting on Joe's in-game Bite test.

v0.2.8 (2026-12-20): stage 5, infection and turning (in `HN_Health.lua` and `HN_Runtime.lua`, as piece 4 describes). A zombie's bite always infects, its cut 25 in 100, its scratch 7 in 100, by the world's Transmission. The time they have is picked once from the world's Mortality (Resilient and Prone to Illness count), health is capped by the game's sum, and at the end they die of it. Who gets up is the game's rule: the infected, or everybody with "everyone is infected". The rise itself is the game's own: the corpse the game makes where they fell (found by place, time and their skin) is told to rise after the world's Reanimate time. Test window, Fighting page: "Turn test" (makes a new survivor for it). Not in it: feeling sick, knowing they are infected and acting on it, a zombie left behind for someone who dies far away (there is no corpse there), multiplayer servers (the game does not announce corpses there). Looked over again 2026-12-20 for saves and unloading: the person's record is removed in the same step as the death, so a person can never be both on the list and a zombie; the corpse and its timer are the game's and are saved by the game. Two small gaps were found, neither a double: the note "watch for this corpse" lives only in the session for a minute, so quitting or leaving the area in the second or two between the fall and the corpse means that corpse never gets up (still so); and the corpse was matched by place, time and skin, so if a second survivor with the same skin died uninfected within 3 tiles in that minute, the wrong one of the two could rise (closed in v0.2.13, below).

v0.2.9 (2026-12-20): stage 6, bandaging (`HN_Treat.lua`, and the bandage rules in `HN_Health.lua`). Read from the game first (`BodyPart.DamageUpdate`, `ISApplyBandage.lua`); the numbers are in the two file headers. A wounded survivor standing free, with no zombie they know of close, bandages the worst wound first with the best thing they carry (a dirty one only on a wound that bleeds, when there is nothing better), in the game's time, with the player's move for that part (seven rules, `idle/HN_HumanBandage*.xml`). Under a bandage a wound takes no health (a deep wound half), does not bleed and heals faster; the bandage wears and goes dirty; a dirty one is changed when they carry a clean one; a healed wound's clean bandage goes back in their pockets. An unbandaged deep wound never closes, as in the game. Bandages are written down with their power when picked up. Test window, Fighting page: "Bandage test". **Not in it, and Joe's to call** (the plan left "which treatments they know" open): disinfecting, stitching, splints, taking out a bullet or glass, wounds going bad under a dirty bandage. Also not in it: bandaging someone else, bandaging far away on paper, stopping a walk to bandage (they bandage when they next stand still), and looking for a bandage they lack (built with stage 7's looking for weapons).

v0.2.10 (2026-12-20): stage 7, a weapon in hand (the "A weapon in hand" part of `HN_Fight.lua`; looking for things in `HN_Carry.lua`). With nothing else to do, a survivor looks over the floor within 6 tiles for things they want and can see (the game's line check), a few squares a look, and goes to pick one up: a melee weapon when they have none or a clearly better one (two at most; forks and pens are left), and a clean bandage until they carry two. The best weapon they carry is in their hand (the game's own hand item, both hands for a two-handed one). A zombie that is after them and inside the weapon's reach is hit with it instead of shoved; nearer than the weapon's shortest reach it is shoved, as for a player. The blow is the game's own hit with the damage by the game's sums (piece 5), a critical hit knocks the zombie down, and it costs breath, wears the weapon (which can break) and earns XP. Ten swing rules, `HN_HumanSwing*.xml` (one-handed, two-handed, heavy, knife, spear; standing and walking). The game's fishing listener is wrapped so a survivor taking a weapon in hand does not make it log an error. They still leave after the blow: standing to fight is stage 8. Test window, Fighting page: "Weapon test". Not in it: hitting a zombie on the floor, more than one zombie a swing, the jaw stab and spear charge, swing speed by skill, hurt arms, zombie clothing as armour, the extra noise of a hit, things in cupboards, dropping a worse weapon, and a weapon's condition showing on the corpse beyond what is written down. Not proven until Joe's Weapon test: that the weapon shows in a zombie body's hand, and that the five swing moves play.

v0.2.11 (2026-12-20): the loud-noise half of stage 8 (brain-review gap 7), built ahead of the rest because it rests only on hearing and walking, which Joe has tested (`Sound.loud` and the loud branch of `Sound.react` in `HN_Sound.lua`). A thing's noise that carries 40 tiles or more is an alarm; a person's noise that carries 40 or more is gunfire (a shout carries 30). Heard within 25 tiles as it feels, they walk about 15 tiles the other way, again each 4 s while it keeps sounding close, and what they were doing is given up. Not while already running from zombies they can see. Test window, Sound page: "Alarm test". Not in it: getting down for gunfire, running instead of walking, a fight's own noise weighing on staying.

**Joe's batch test, 2026-12-20, at v0.2.11: all four passed in game, no errors from the mod.** Turn test: the corpse was matched 2 s after the death (so a zombie body's corpse does keep the human skin name) and a zombie in their clothes stood up. Bandage test: 2.5 s, the bandage's life 4.6, and the bandaging move played (so a text animation variable with a STRING condition works on a body). Weapon test: she saw the bat by herself, fetched it, had it in hand 5 s later (the game reports the hand item; the two-handed swing was picked), the blow landed on the swing's own moment at 326 ms, a critical hit, and the zombie lost 0.421 against the game's sum of 0.421: our damage sums match the game's exactly. The fishing-listener guard ran and no equip error was logged. Alarm test: she heard it at 6 tiles and was 12 tiles off 4 s later. Not yet said by Joe: whether the bat can be seen in her hands.

v0.2.12 (2026-12-20): stage 8, first part: standing their ground (the "Stand or run" part of `HN_Fight.lua`). Written the night before and parked until Joe's Weapon test had passed, since it leans on the weapon swing. With a weapon in hand they stand when the zombies they know of within 8 tiles are at most 2 and at least one is after them; one fewer when hurt (health under half), Frightened or badly out of breath; none when Terrified, freshly bitten (within a game hour) or empty-handed. A zombie that has not noticed them is still backed away from. Standing is `Flee.leaveHook` answering "nearly touching" for the distance at which they leave; nothing inside `HN_Flee.lua` changed, and a broken hook switches itself off and leaves fleeing as it was. They turn to the nearest one each look and hit it when it comes within reach (stage 7's rule). The console says when they stand and why they give ground. `Chase.seat` lets a test put a zombie after a survivor. Test window, Fighting page: "Stand test" (1 zombie) and "Crowd test" (5). **Still to build of stage 8:** stamping on a floored zombie (stage 2, needs this standing rule), stepping back to face one at a time, shoving to make room before leaving, a fight remembered as a dangerous place, the cornered case as its own rule (today a cornered survivor tries another way, and hits or shoves what reaches them).

v0.2.13 (2026-12-20): the right corpse gets up (Joe: "Fix it"). Everyone of ours who dies with a body is now remembered for a minute, not only the infected, and a new corpse goes to the death it fits best: the same floor, within 3 tiles, the same skin, then the right hair before the wrong hair, then the nearest spot. A corpse that is an uninfected one's uses up their entry and stays down. Two infected dying side by side each get their own corpse (before, the later death took the first corpse; both rose, so nobody saw it). Hair only tips the choice: a lone death with other hair on the corpse still matches, as in Joe's Turn test. No note is written on the body (the mod's rule: bodies carry no saved notes; the game does copy them to the corpse, and that would be the exact way if the rule is ever dropped). Test: the Turn test again; it should pass as before. Not proven in game: that the corpse's look still names their hair (if it does not, that one read switches itself off and the match is by place and skin as before).

v0.2.14 (2026-12-21): piece 11, stage P1: the pressure number, and each person's own make-up (`HN_Pressure.lua`). Nothing a survivor does reads it yet; standing or running is still v0.2.12's count. Once a second, for a survivor who has seen a zombie in the last 20 s: the weight on them (zombies they know of within 8 tiles by how near and whether they are after them; sprinters and crawlers; their own health, bleeding, a fresh bite) against what they can carry (bare hands, a weapon, skill, a long weapon); over, it rises 6 a second for each zombie over, made faster by panic (x1.25 to x3) and by out of breath, Tired, Heavy Load, Hungry and Thirsty; else it falls 4 a second, 8 with a gap, 10 when they know of no live zombie. Things that happen are told once from where they happen and land at once: bitten 30, cut 20, scratched 12, a bite beaten off 5, the weapon breaking 20, knocked down 40 (only with zombies about); a kill 15 off, one put on the floor 6 off, a wound bandaged 5 off. The three bands are worked out with the gap between up and down, the 1.5 s hold on the way down, and "one who broke holds again only once calm". Each person's three numbers (takes, builds, sheds) are rolled once and saved. Test window, Fighting page: "Pressure test"; "Show them" has a line for it; it is in "Run all checks". **Not in it** (stage P5): zombies on two or three sides or behind, alarms and gunfire, the dark, lying on the floor, company, months survived, zombies killed in their life; Pain and Sick moodles are not built. Until P3 hands the choice over, an armed survivor with zombies within 8 tiles pays for both the old count and the new weighing each second.

v0.2.15 (2026-12-21): piece 11, stage P0, the alone half: the walk-backwards proof. Four rules on our tag: two backwards walks (`pathfind/HN_HumanBack1H.xml` and `...2H.xml`, the player's backwards aiming walks, each switching the game's own walking-backwards flag on while it plays) and two weapon-up stances (`idle/HN_HumanAim1H.xml` and `...2H.xml`). Two switches on a body (`Body.setBack`, `Body.setAim`) and which goes with which weapon (`Fight.stance`: two-handed, heavy and spear use the bat clips for now; spear and heavy clips of their own come with P2). Nothing uses them in play: only the test does. Test window, Fighting page: "Backstep test" (stand a survivor with their back to three free tiles). What it settles in the game: whether that flag comes on for a zombie body, whether the body then keeps facing away from its step all the way along a path (the second turn in the path walker), how fast the clips carry a body, and whether the stance plays. If the walk fails, its line says which part let go: the flag never on means the rule did not play or the flag is not for zombie bodies; the flag on but turned round means the path walker's second turn wins, and the fallback is turning the body from Lua while they back up (Joe picks then).

**Joe's tests, 2026-12-21, at v0.2.15; no errors from the mod.** Stand test: PASS (she stood, never moved, and hit the zombie with the bat after 10 s). Crowd test: PASS (she gave ground to 5 at once; "will face 2"). Pressure test: 10 of 10 on two survivors, and their make-up differed (takes x1.08, builds x1.27, sheds x1.15 against x1.11, x1.01, x1.3). Backstep test, three walks by the same survivor: the stance PASSED all three; the walk PASSED once (2.8 tiles at 1.17 tiles a second, the flag on in 5 of 5 looks) and FAILED twice ("turned round", flag on in 4 of 5 looks; "turned side-on", flag on in 5 of 5). So the flag and the clips work on a zombie body, and the flag alone does not hold their facing. The Turn test (v0.2.13) was not in that session's console.

v0.2.16 (2026-12-21): the backwards walk holds their facing. While `Body.setBack` is on, the body is also set aiming (`setIsAiming`), which the game's path walker never turns (read in `PathFindBehavior2.update`; for a zombie body nothing else that reads it applies: `combat-facts.md`, section E). The Backstep test now stops the game's own walk on arriving before it switches the backwards walk off (our walk calls it arrived a little short, and the last step would have been walked forwards), says at which look they turned and in how many looks their facing was held, and prints one more line listing every look. Nothing in play uses any of it yet. **To test:** the Backstep test, three or four walks; every one should pass. If one fails, the list of looks says when in the walk it happened.

v0.2.17 (2026-12-21): stage 2, the stomp ("The stomp" part of `HN_Fight.lua`). Built now because the Stand test had passed, which it leans on. Read from the game first (`CombatManager.getHitDamage` and `calculateHitData`, `IsoGameCharacter.Hit`; the numbers are in the file header and in `combat-facts.md` B5). A zombie on the floor that is after them, or that their own shove or critical hit knocked down, is walked up to and stamped on when no zombie on its feet is within 2.5 tiles and those they know of within 8 tiles are no more than they would stand against. The stomp is the game's own hit with bare hands and the game's sum: a roll of 0.7 to 1.0 plus 0.2 a level of Strength, times the shoes' stomp power (half barefoot), less when winded or tired, three times on the head (1 stomp in 2, the game's own rule for a character that is not a player). The game itself makes every hit after a zombie's third count more (x 3, x 4.5, x 6 ...), so a floored one goes in a handful of stomps. Eight rules, `HN_HumanStomp*.xml`: the player's stomp, and its variants with a two-handed weapon, a heavy one or a spear in hand. While they are at it no flight starts and their goals wait; a walk they were on is taken up again after. The shoes are read off the body's looks once per body (a zombie body has no worn things the game can be asked for). The weapon swing's own sum now counts the game's hit count too. Test window, Fighting page: "Stomp test" (be invisible; it makes one zombie and knocks it down with the game's own call). **Not in it:** hitting a floored zombie with the weapon (the game's floor swings: stronger than a stomp, and it would wear the weapon), the extra noise of a stomp, shoes wearing, a hurt foot, hurt legs weakening it, the zombie's clothes. **Not proven until Joe's Stomp test:** that the game's hit works on a floored zombie from a body, that the stomp move plays and its moment comes, that a zombie's place is near enough to the middle of where it lies for "within a tile" to look right, and that the test's knock-down call puts a fresh zombie on the floor.

**Joe's tests, 2026-12-21, at v0.2.17; no errors from the mod.** Backstep test, three walks: their facing was held in every look of all three, each look reading 100 (exactly as at the start), at 1.13 tiles a second; the stance played three times. So the v0.2.16 change works: **a zombie body set aiming keeps its facing along a path**, and nothing in the game switches it back off. The third walk was printed as a FAIL, wrongly: she covered 1.9 tiles and the test wanted 2 (our walk calls it arrived within a tile of the goal, and since v0.2.16 the test stops her there). Stomp test, two runs. The second PASSED: 3 stomps, 2 on the head, dead in 5 s, the first took 0.867 against the game's sum of 0.867, landed on the move's own moment at 326 ms, shoes read as Sneakers, stomp power 1.8. So the game's hit works on a floored zombie from a body, the stomp move plays, the game's knock-down call floors a fresh zombie, and the shoes can be read. The first FAILED: she set off to finish it, then heard it groan two tiles away and the hearing rule walked her off; it got up.

v0.2.18 (2026-12-21): two fixes from those tests. Someone at a zombie on the floor no longer steps away from, stops for or turns to a zombie they hear (`Sound.react`: the fight owns them, as sight owns one who is running; an alarm or gunfire still gets them out). Someone standing their ground no longer walks off from the sound of what they are facing; they still turn to it and note where it was. And the Backstep test's ruler: a walk that ended by arriving and covered 1.2 tiles or more counts; time running out is a FAIL however far they got. **To test:** the Stomp test, three or four times, with the zombie groaning or not.

**Joe's tests, 2026-12-21, at v0.2.18** ("mostly works. kinda buggy, the last test failed because of a pathfinding error"). Stomp test, five runs: three PASSED (4, 5 and 2 stomps; every sum matched; she kept on through the zombie's noise, so the v0.2.18 hearing fix holds). Two FAILED. In the last one the test had put the zombie beyond a low fence: she set off, walked round, climbed the fence, and it was up before she got there. In the other she never went: the zombie was reported 3 tiles off when it was made, further than the 2.5 tiles a floored zombie was looked for in.

v0.2.19 (2026-12-21): two fixes from those runs. A floored zombie with a wall, fence, shut door or window on any edge between them and it is not gone to (`Fight.wayClear`: the game's own test between neighbouring squares, at most 5 squares, asked once a second at most while one of theirs is on the floor). And the one they knocked down themselves is gone to from up to 4 tiles, since a shove sends a zombie 2 to 3 tiles back; any other still only from within 2.5. The Stomp test now refuses to run with a fence or wall between the survivor and the spot, and its FAIL lines say whether the way was open and how far off the zombie lay. **To test:** the Stomp test a few more times; and in ordinary play, a survivor who shoves a zombie down should follow up.

v0.2.20 (2026-12-21): piece 11, stage P2, the fighting walk ("The fighting walk" part of `HN_Fight.lua`). Someone standing their ground with a weapon now does it as a player does. Waiting for the zombie they hold the weapon up (the aiming stance, `Body.setAim`). They hit it when it comes within the weapon's reach, as before. Between blows, in the rest after a swing, if it is still on its feet and within the weapon's reach plus 0.8 tiles, they step back from it facing it (`Fight.backOff`), with the backwards walk proven in v0.2.16 (`Body.setBack`); the walk order is to a spot 2.5 tiles behind. Before each step the ground behind is looked at (`Fight.backSpot`): straight back first, then back and to one side, then the other. A way is open when its two squares are there and free, no wall, fence, shut door or window is on the edges crossed, no zombie they know of is within a tile of either, and the square they would end on has at least 4 ways on from it of the 8 (not a corner or a dead end). What is behind them they know without turning (open call 4, the planned answer: walls and furniture yes, zombies only those they know of). No way open: "has their back to the wall" goes in the console once, and they fight where they stand. A blow can land in the middle of a step, and the step goes on after. The stance is kept as one word per survivor (`Fight.pose`), and the game is only told when the word changes. When they give ground (too many zombies) the weapon comes down and the backwards walk is switched off in that same look (`Flee.leaveHook`), so the flight is not walked backwards. Their goals wait while they stand their ground. Test window, Fighting page: "Kite test" and "Wall test" (both need Invisible on; the Wall test needs the survivor's back a step or two from a wall or fence, facing open ground; the test zombie is given extra health so it outlasts the first blows). **Not in it** (stage P3): pressure choosing between holding, making distance and giving up; facing one of several; a sideways escape when their back is to the wall. **Not proven until Joe's Kite and Wall tests:** that the weapon-up stance and the backwards walk look right in a real fight, that a blow landing in the middle of a step plays, that the step is long enough to keep a shambler off, and that their facing holds when a new walk order is given while they are already walking (the game turns a walking body toward its old next step for a few frames while it works out a new route, so they are faced at the zombie again on every pass). **To test:** Invisible on, a survivor standing with nothing to do and facing open ground, "Kite test" three or four times; then stand one with their back a step or two from a wall or fence and press "Wall test". Every answer ends with the numbers: blows landed, steps back, how well they faced it, how near it came.

v0.2.21 (2026-12-21): Joe: "zombies are walking, stopping, walking, stopping, when chasing npc" (seen with the Wall test at v0.2.20). The mod's own pointing stopped them every other time; how and why is in `pathfinding-sight.md` 5.5. **To test:** any of Stand, Kite or Wall test, and watch the zombie come. The console line "on its way over the zombie was standing still in N of M looks" should be 0 or close to it after it sets off.

**Joe, 2026-12-21, at v0.2.21:** "call it good" (the zombies come on steadily). And: "if a zombie stands on top of the npc, they stand up and then trip. and a zombie cant attack them while on the ground". His console had four falls in a row, each in the same frame as getting up. The first of them came from the fighting walk: she had run, stopped and stood her ground, but was still counted as fleeing at a sprint, so her step back was a sprint into the zombie.

v0.2.22 (2026-12-21): three fixes. Just up from a fall they run into nobody for a second (`Bump.UP_MS`). Someone down can be bitten, as a tripped player can (`Fight.bitten`, `biteLand`). Someone who has run and then stands their ground is no longer in flight (`Flee.standDown`): walking pace, weapon up, and what they were doing before is kept to go back to after the fight. No new timers: a compare or two inside checks that ran already. **To test:** Invisible on, a survivor standing in the open, "Down test"; then the Kite and Wall tests, which this changes.

**Joe, 2026-12-21, at v0.2.22:** "the wall test is too sensitive to which way they are facing, zombies stopped attacking and vice versa, and we also need to remove the whole turn to noise / turn to what they see thing as that was more of a debug thing. If we should keep it, keep it". His Kite test ran 45 s with the zombie 0.6 tiles away, no bite and no blow, and the survivor "knows of 0 zombies": the zombie object had been a survivor's body before (three were taken by the game when he teleported) and was still marked useless.

v0.2.23 (2026-12-21): `Body.release` takes our switches back; the Stand, Crowd, Kite and Wall tests choose the direction (`standWay`); turning is kept only for what is near or is a zombie (`Sound.turnTo`, `Sense.TURN_R`). **To test:** Kite test, Wall test beside any wall or fence, Down test. Try one of them after teleporting away and back.

**Joe's tests, 2026-12-21, at v0.2.23** ("2 test passed, but the kite test isn't passing because we made everything else so good"). Wall test PASSED twice (first: 1 blow, a step back and to the left, facing it 98 of 100). Zombies bite and are fought again. Kite test NOT RUN: the zombie was knocked down by the second blow and stamped dead. The second Wall pass faced it only 42 of 100: the step back was sent to a spot inside a house and became a walk to a window. Down test FAILED: no bite. They fall about 0.9 tiles away from the zombie and it was never sent that last bit.

v0.2.24 (2026-12-21): in the Kite and Wall tests the zombie is not knocked down (`Fight.noKnock`) and is kept in good health; a step back never aims past a wall behind the second square (`Fight.backSpot`); a chasing zombie almost in reach is walked right up to them (`Chase.close`), in the Down test too (`Chase.steerId`). **To test:** Kite test in the open, Down test, Wall test beside a house wall.

**Joe's tests, 2026-12-21, at v0.2.24:** Kite PASS (1 blow, 1 step straight back), Down PASS (four bites tried on the ground, up and away without tripping), Wall PASS. "zombies play the wrong animation when attacking an npc on the ground", and "a zombie did a weird pathfinding loop during one of the tests": the Kite test's zombie was within 2 tiles after about 7 s and took about 7 s more to reach him.

v0.2.25 (2026-12-21): the bite at someone lying down is the zombie's own drop to its knees (`HN_ZombieBiteLow.xml`, `Fight.biteMove`). The tests no longer force the zombie's target (see `combat-facts.md` A4); they use the chase list, as in play. The Stand, Crowd, Kite and Wall tests also say how far the zombie walked for the distance there was, how long it took and what it was doing. **To test:** Down test (watch the bite), Kite test in the open two or three times (watch the walk; the console line "it walked N tiles to cover 5" should be near 5). If a zombie still loops with these, it is not the test, and that line will show it. **P3 (pressure makes the choice) is unblocked.**

v0.2.26 (2026-12-21): piece 11, stage P3: pressure makes the choice (`Pressure.judge`, asked by `Fight.stands`). Joe: "yes" to building it, which settles his call 1 (it takes over the "at most 2" table); the other calls stay open, on their planned answers. Before a fight they size it up: what is after them within 8 tiles against what they can carry plus 2.5 (x their "takes"): most armed people try up to four, nobody five. Once in it only pressure counts. Holding: as before. Past the first line: weapon down, off by the ordinary way out until the nearest one after them is 6 tiles off, then stop, turn, weapon up; the gap is held until one is within 4.5. Past the second: they leave and do not turn back until calm. The old count rule stays as the fallback. The v0.2.26 rows of the brainstorm above are in, all of them parts of the once-a-second sum that already ran. Not in: getting their breath back (P4). **To test:** "Gap test" in the open, "Crowd test", then stand near a survivor with a weapon and let two or three zombies come by themselves; the console says "pressure is N, past their line of M ... ; from 2 sides, in the dark" and so on.

v0.2.27 (2026-12-21): **shaken** (Joe: "Yes, shaken"). When a fight is over, 0.35 for each point it went past their first line, and 6 more if it broke them, times how fast it builds on them, up to 25, is written on the person and saved. It fades 2 a game hour (times how fast it comes off them), so the worst fight is gone in about half a day. Meanwhile pressure in a fight never sits under it (kept 2 under the line back to holding, so they can still settle), and they take on up to two zombies fewer. Under 3 is nothing; Desensitized people never are. **And bolder** (Joe on the four zombies of v0.2.26: "4 seems low tbh"): sizing a fight up they take on what they can carry plus 5 (x their "takes"): six for most, five to eight or so across people. Pressure itself is unchanged, so six coming on together make them back off within seconds; if that looks timid in game, what a weapon lets them carry (1.5) is the number to raise. The Crowd test is ten zombies now, in two rows. **To test:** Pressure test, Gap test, Crowd test; after a fight that broke someone, "Show them".

**Joe's tests, 2026-12-21, at v0.2.27:** Gap test PASSED twice (3.4 tiles in 3 s; 8.2 tiles in 9 s) and FAILED once: he ran from 5 tiles to 11 between two looks, nobody was "within 8 tiles" any more, and the gap was forgotten (the game also seems to have been paused for part of that test, which used up its time). Crowd test PASSED once; once NOT RUN, no room for ten. Joe: "with the pressure system, there shouldn't be a max limit. it should be a balance of 'how much do i need to fight them to be safe and get my needs met'".

v0.2.28 (2026-12-21): **need against cost** instead of a number (`Pressure.need`, `Pressure.cost`), both in zombies.

| What it could cost | What they need from it |
| --- | --- |
| Every zombie after them within 8 tiles, as if close already | Their own nerve: 5 x their "takes" (a zombie that follows you is only gone when it is dead), up to 2 less when shaken |
| What is around them and how hurt they are (the brainstorm's "place" and "body" rows) | Two ways out 2, one 4, none 8 (of 8 directions: five open squares, a fence they can climb counts, a zombie that way shuts it; indoors at least one) |
| Less what they can carry | No outrunning them: 2 each for hurt legs, out of breath, a runner among them |
| | Thirst, hunger, tiredness: 1, 2, 5, 10 by level when the zombies stand between them and it; half when it lies the other way; a quarter when they are not after it yet |
| | Something they were going to pick up 1; each person they trust close by 1.5 |

More need than cost: they stand. Each point of need beyond nerve also moves their lines up 4 in 100, so they hold on longer for what they need. Later, when they are built: see "What people fight for" below. Also: making distance looks 20 tiles around, so running fast does not lose the fight; the Stand, Crowd, Kite, Wall and Gap tests run on the mod's clock (a pause does not count), find room for all their zombies, and are seen at once. **To test:** Gap test two or three times, Crowd test in open ground; then a thirsty survivor ("needUp") with a few zombies near the sink. The console says "stands their ground ... needs it 15 (water beyond them) against a cost of 10.5".

**Joe's tests, 2026-12-21, at v0.2.29:** "Reload the world" worked. Crowd test PASSED (ten coming, Terrified, broken within a second). Gap test PASSED once (6.7 tiles, 4 s) and FAILED once: he stopped at "6 tiles" by a zombie list up to a second old, and by the time he had turned the nearest was 5 off; and pressure went up, not down, because three zombies at a half each were already all he could carry and one counted as "behind him" while he was turning.

v0.2.30 (2026-12-21): a gap is 8 tiles now (`Pressure.GAP_TO`; held until one is within 4.5, as before), measured from the zombies themselves; past 6.5 tiles one that is after them counts a quarter, not a half, so a gap is a relief however many are coming; and "one behind them" only counts when others are in front. **To test:** Gap test two or three times.

## How often things run

| What | How often | Why that rate |
| --- | --- | --- |
| Fight or run | on news only; otherwise it rides the look for zombies survivors already take (1 s with a zombie near) | a choice, not a motion |
| A survivor in a fight (a target within 3 tiles) | each brain pass, about 4 a second, for that survivor only: 2 position reads, some math | a zombie covers its reach in under half a second; once a second would swing at where it was |
| A swing in the air | 1 variable read a frame for that survivor, for the second or less it lasts | the moment of impact is one frame; the window smash already works this way |
| A bite in the air | the same, for that zombie | the same |
| Is a chasing zombie in biting reach | 4 a second, only for zombies already within 1.5 tiles of their survivor (from the chase list, at most 40) | a bite starts the moment it is in reach, as in the game |
| The hit itself | once per hit: one game call and about 20 lines of math | |
| Infection | never on a timer; worked out when health is asked | like the rest of health |
| Bandaging | 4 a second per survivor: one or two compares for anyone unhurt or with nothing to bandage with; a look over their parts and pockets at most every 2 s for the hurt | the bandaging takes 1.7 to 2.5 s; a look once a second would end it up to a second late |
| Looking for things on the floor | at most every 2 s, only for a survivor with nothing else to do: 30 squares a look, 2 game calls a square | a thing lying about does not go anywhere; a full look round takes four looks |
| What is in their hand | once a second per survivor: two compares unless what they carry changed | a weapon picked up should be in the hand within a second |
| An alarm or gunfire | nothing of its own: one more compare inside the hearing they already do, when a noise is news | it is decided at the moment they hear it |
| Stand or run | once a second per survivor, inside the look for zombies they already take: one table read when empty-handed or no zombies about; else plain math over the zombie list and one or two game calls for each within 8 tiles | a choice, not a motion; it rides the look they already take |
| A new corpse: is it one of ours? | once per corpse the game makes: two compares unless one of ours died with a body in the last minute; then 5 reads of the corpse and a pass over those few deaths | the game tells us; nothing is searched |
| Finishing a floored zombie (built v0.2.17) | nothing of its own: inside the 4-a-second fight pass, and only past its first compare (zombies about). One more game call for each zombie within 2.5 tiles (is it on the floor). With one of theirs on the floor: the "may I" count at most once a second (plain math over the shared zombie list, a memory check for each within 8 tiles), and at most one walk order a second; is anything between them (v0.2.19): up to 5 square reads, once a second. The shoes: read once per body | the pass they already have is fast enough; a floored zombie is up again in a few seconds, so a second's wait would lose it |
| Pressure (piece 11, built v0.2.14) | once a second per survivor, straight after the look for zombies they already take. No pressure and no zombie seen in the last 20 s: six compares, no game calls. Else plain sums over the shared zombie list: 2 game calls for each zombie they know of within 20 tiles, 3 or 4 more for each within 8. Things that happen (a kill, a bite) add to it at that moment: a few compares each | it is a mood, not a motion; a second is fast enough for a number that takes seconds to cross a line |
| Pressure making the choice (built v0.2.26) | nothing of its own: inside the look they already take once a second, only when armed with a zombie after them within 8 tiles | a few compares; the zombies weighed once more only in the seconds before they first stand; in the sum itself up to 5 more game calls (which way they face, the light, the weapon's wear) and one a zombie (is it on the floor) |
| How much they need a fight (built v0.2.28) | at most every 2 s, only armed with a zombie after them within 8 tiles | up to 40 squares read for the ways out, the rest plain math; a way out does not come and go faster than that |
| Which band they are in (built v0.2.14; nothing acts on it yet) | looked at when pressure is worked out (once a second), and at the moment a thing happens | lines with a gap between up and down, and a band is kept at least 1.5 s |
| A step back (built v0.2.20) | nothing of its own: decided inside the 4-a-second fight pass. Two compares for anyone not standing their ground. Standing: 2 or 3 variable calls only when the stance changes. At most one look behind per blow (the rest after a swing is about half a second): up to 3 ways x 2 squares, a few game calls a square, plus 8 square reads for the dead-end check on the way that is taken. While backing up, one call each pass to face the zombie | a zombie covers its reach in under half a second; and the game turns a walking body for a few frames when it is given a new route, so they are faced at it again each pass |
| Walking backwards itself (built v0.2.20; the switches built v0.2.15 and v0.2.16) | no Lua while they walk: the game's path walker, one animation rule, and two engine calls when it is switched on or off | |
| Sizing up a zombie (piece 12, Z1 built v0.2.35) | pace: one square root per chasing zombie at each pointing (every 2 s). What the fight teaches: at the moment a blow of theirs lands. What leaving teaches: at most every 3 s while followed. Its look: one game call (a field read) when a zombie is first sized up, and per unknown zombie for someone who has met a kind worth remembering. Forgetting: one compare a second, a sweep every 10 s | nothing new on a timer; nobody asks for the number in play until Z2 |
| Getting away at the right pace (built v0.2.31) | nothing of its own: inside the look for zombies they already take once a second, only while leaving. One table read per zombie they know of (one game call for those not chasing anyone), until one is after them; one square root; every 3 s one compare on whether the gap opened | a choice, not a motion; a pace kept for seconds does not need asking more often |
| A door shut between (built v0.2.33) | two table reads inside the pressure sum, once a second, only for someone with pressure or a zombie seen in the last 20 s | |
| Getting their breath back (built v0.2.32) | nothing of its own: a few compares inside the choice they already make once a second, only armed with a zombie after them | a rest lasts seconds to minutes |
| How fast they turn (built v0.2.31) | set once per body; one game read a pass to see it is still set | the game does the turning |
| With no zombie within reach of any survivor | nothing new at all | |

Timers are game time (the mod's clock), never counted frames.

## Not in this plan

- **Group tactics:** flanking, covering, formations (the depth pass).
- **Enemies for a reason:** robbers, grudges turning into attacks, raids (Interaction and groups). Only the rare hostile nature is in this plan.
- **Helping** you or another survivor against a zombie: a hook is left; whether they do depends on how they feel about you (Interaction).
- **Fights far away:** survivors with no body don't fight and can't be bitten, as today. Sickness and wounds do carry on far away, because they are worked out from time.
- **Sneak attacks, jaw-stabs, spear charges, thrown things:** after the plain swing.
- **Zombies eating a dead survivor**, helmets knocked off, clothes torn by bites: small, later.

## Joe's calls (decided 2026-12-20)

| # | Call | Joe's answer |
| --- | --- | --- |
| 1 | Guns: wait for Aftermath, or in 0.2? | **In 0.2 too**, after melee (stage 10). This changes the Dec 16 call |
| 2 | Where first weapons come from | **Only what they find.** Nobody starts armed |
| 3 | Carrying: hands only for now? | **No: build pockets and bags first** (stage 3) |
| 4 | Bandaging | **Right after bites** (stage 6) |
| 5 | Do they ever attack you first? | **Some do**, by their personality: hot temper and little kindness, about 1 in 10, armed only |
| 6 | Helping you or others against a zombie | A hook now, the behaviour with Interaction |
| 7 | Turning | **Die, then rise** after the world's Reanimate time, as a player |
| 8 | Fight-or-run numbers (armed: up to 2 within 8 tiles; empty hands: shove and leave; cornered: fight) | Fine as a start |
| 9 | Loud noise (brain review gap 7) | Built with fight-or-run (stage 8) |
| 10 | The order of stages | Shove, stomp, pockets and bags, bites, turning, bandaging, melee weapons, fight-or-run, people, guns |

Still to settle when their stage comes, not before: how much a survivor can carry and what they bother to pick up (stage 3); which treatments they know (stage 6); how rare "1 in 10" really comes out from the personality numbers, and whether the world gets a setting for it (stage 9); everything about guns (stage 10); the six calls at the end of piece 11 (pressure and the fighting walk); the five at the end of piece 12 (stronger zombies).

## Handover: for whoever builds this

- Read first: `CLAUDE.md`, `KAHLUA-LUA51.md`, this file, `combat-facts.md`, `health-plan.md`, `pathfinding-sight.md` (the chase list and the flee hooks), then the headers of `HN_Health.lua`, `HN_Bump.lua`, `HN_Flee.lua`, `HN_Chase.lua`.
- New file: `HN_Fight.lua` (the swing engine, the bite, fight or run). Wounds stay in `HN_Health.lua`; breath costs go in `HN_Breath.lua` and panic in `HN_Panic.lua`, as the systems guide in `needs-progression-plan.md` says.
- Where it plugs in: `Flee.standHook` (cornered), `Flee.leaveHook` (before running), `Goals.add` (a fight is a goal that outranks needs), `RT.onWeaponHit` (hit by someone), `Chase` (a zombie whose target is one of our bodies is ours; reach check for bites), `Bump.hit` and `Bump.fall` (flinch, knock-down), `Voice` (pain and effort clips), `Sound` (hit noise), `Skills.gain` (XP).
- Animation rules go beside the others in `AnimSets/zombie`, on our tag, above walking (priority 30 or more), using the player's own clips; clip and event names are in `combat-facts.md`.
- Before the first commit of each stage: `javap` every new game call (`combat-facts.md` lists what was checked and what was not), and keep the harness fakes to methods the real classes have.
- Things the facts file marks as not yet proven in game, to settle in stage 1's first build: that a held weapon shows on a zombie body; what a zombie does once its target is one of our bodies with "don't attack" set; clip lengths in seconds; that the body's stats and traits objects can be fed the record's numbers.
- Never: the game's hit on a player with "push only" set and a zombie body swinging (it throws; shoving a player goes through the bump code we already have). Never let the game's own bite run against a body.
