# Health and body parts: plan

Joe's call (2026-12-21): "lets do health, and body parts now". Before combat, survivors get the player's health and the player's body parts, so that later they can be hurt part by part, treated, and wear clothes, carry tools and backpacks, and hold weapons. Gear itself comes later; it sits on top of this.

## What the game gives us (read from the 42.23 jar)

- **A player** has a `BodyDamage` object with 17 `BodyPart`s. The game makes it in the character's constructor only for `IsoPlayer`s (and animals).
- **A zombie body** (which is what our survivors are) gets **no** `BodyDamage`: only the single health number every character has. So the player's part system is not there for us to borrow. We keep our own copy, with the player's rules.
- **The 17 parts**, in the game's order, with the weights the game gives each (pain, damage, bleeding):

| # | Part | Pain | Damage | Bleeding |
|---|------|------|--------|----------|
| 1, 2 | Left and right hand | 0.5 | 0.1 | 0.2 |
| 3, 4 | Left and right forearm | 0.6 | 0.2 | 0.3 |
| 5, 6 | Left and right upper arm | 0.6 | 0.3 | 0.4 |
| 7 | Upper torso | 0.7 | 0.35 | 0.5 |
| 8 | Lower torso | 0.78 | 0.4 | 0.9 |
| 9 | Head | 0.8 | 0.6 | 1.0 |
| 10 | Neck | 0.8 | 0.7 | 1.5 |
| 11 | Groin | 0.7 | 0.4 | 0.5 |
| 12, 13 | Left and right thigh | 0.7 | 0.3 | 0.4 |
| 14, 15 | Left and right shin | 0.6 | 0.2 | 0.3 |
| 16, 17 | Left and right foot | 0.5 | 0.2 | 0.2 |

- **Overall health** (`BodyDamage.calculateOverallHealth`): each part has its own health, 0 to 100. Overall = 100 minus the sum over parts of (100 - part health) x that part's damage weight, never below 0. So a hurt neck costs seven times what a hurt hand does.
- **Wounds a part can have**: scratch, cut (laceration), deep wound, bite, burn, fracture, glass or a bullet stuck in it, and bleeding. Each is a time: how long it takes to heal. Bandages, stitches and splints change how fast. There is also pain, infection, and the zombie virus.
- **How wounds hurt** (`BodyPart.DamageUpdate`): a wound doesn't take health at once. While it is open it takes a little part health every moment: scratch 0.94, cut 1.88, deep wound 3.13, bite 2.19, scaled by game speed. A bandage slows it down. Bleeding also takes overall health directly.
- **Falls** (`fallenOnKnees`, after a running trip): a 1 in (4 + Nimble) chance of an injury, on a random arm part, or half the time a random leg part. If that part is already scratched, it becomes a deep wound; otherwise it gets a scratch. Clothing on that part can stop it. A scratch heals in 7 to 15 game hours (4 to 10 for Fast Healer, 15 to 25 for Slow Healer); a deep wound in 15 to 20 (11 to 15, 20 to 32). Both are multiplied by the world's Injury Severity setting (low x0.5, high x1.5).
- **Sprinting into a wall** hurts nothing in vanilla: you only fall and get up.
- **A sprinting player running into a zombie** only staggers the zombie; it is never knocked down. So the game has no odds for knocking down the one who is hit. For survivors (Joe, v0.1.129: "they cant fall if i sprint into them") we use the game's own trip odds on the one hit: 1 in n, from their own Fitness, Strength and traits. Falling hurts them the same way a trip does. Joe's call (2026-12-21): "Keep their own odds".

## What A-Life does (read only, Joe's call 2026-12-21: "this is a good time to check a-life")

Read from the A-Life source in the reference folder (its health, wounds and injury files), and from how Joe's own add-on uses it. Nothing copied.

- **Where health lives:** on the zombie body's own single health number, scaled by sandbox settings (how much health NPCs have, how much damage they take, how fast they heal back) and by the kind of person (a civilian has less than a soldier).
- **Body parts:** not the game's 17. Six rough zones: head, torso, each arm, each leg. Up to 8 wounds are kept in a list, each with a zone, a kind, a severity from 0 to 100, and the hour it happened. Past 8, the mildest is forgotten.
- **Wound kinds and times:** its own, not the player's. A scratch heals in 48 hours, a fracture in 960, and there is a "bruise" the game doesn't have. Wounds can make them limp (leg), aim worse (arm), and bleed. Bleeding drains the single health number, checked about once a second per hurt NPC.
- **Taking damage:** the game's own hit on the body is caught. A zone is rolled (a zombie hits arms and torso most), the wound is sorted by what did it (gun, blade, blunt, zombie, fall, fire), then added to the list. Low health means "down" and bleeding out, not dead at once; others can rescue them.
- **Where it's kept:** on the body's ModData while in play, copied into the NPC's saved record so it survives.
- **Joe's add-on** reads those wound lists and flags so NPCs can talk about their exact wounds, say last words when down, and remember who hurt them.

**What works well, and we keep the idea:** wounds change behaviour (a limp, worse aim). Being down and bleeding out before dying gives room for rescue and drama. A record of what caused each wound lets people talk about it and remember who did it.

**What to avoid, and why we differ:**
- **Made-up numbers.** Joe's rule is that survivors follow a player's rules. A-Life's times and kinds are its own, so a survivor and a player heal on different clocks. We use the game's numbers.
- **Six zones instead of 17 parts.** Clothes protect part by part in the game, so gear won't line up with six zones. We keep all 17.
- **Health on the body.** Our rule is no ModData on bodies, and our bodies are thrown away when you leave. We keep health on the saved record, so nothing has to be copied back and forth.
- **A per-second check per hurt NPC.** We work it out from time gone by, only when asked, so ten hurt people cost the same as none.
- **Forgetting wounds past 8.** We store only hurt parts, so there's no need for a cap.

**Folded in now (v0.1.128):** each wound also keeps what caused it (today: "fall"), so later stages and talk can say how they got hurt.

## The main design choice: where the health lives

**On the survivor's saved record, not on the body.** Each survivor already has a saved record (name, skills, needs, traits). Health goes there as well.

- **Why not on the body:** the body is a zombie that is built when you come near and thrown away when you leave. Anything kept on it is lost. And far away, "on paper", there is no body at all.
- **The tradeoff:** we can't use the game's own health screen or its own wound code. We copy the rules ourselves, so every rule we want has to be read from the game and written again. In return the health survives saves, distance, and the body being rebuilt, and costs nothing while nothing happens.

**Only hurt parts are written down.** A part with nothing wrong is not stored. A healthy survivor's record carries no health data at all, and a scratched one carries one small entry. All 17 parts are always there to ask about.

**Worked out from time, never ticked.** As with hunger and thirst: a wound keeps "this happened at game minute M, heals in H hours". What it has done by now is worked out from the time gone by, only when something asks: the debug window, a fight, a check. So it is right far away, across saves, and at any game speed, and nothing runs every frame.

## Stages

1. **Parts and overall health (built in v0.1.127).** All 17 parts with the game's weights; per part its health and its wounds; overall health from the game's sum; saved with the survivor. Shown in the test window and the console. Trips hurt as a player's do (scratch, or a deep wound on a scratched part). Call rate: only when someone is hurt or something asks; nothing on a timer.
2. **Wounds over time (built in v0.1.131).** Open wounds take part health while open (the game's amounts), heal when their time runs out, and deep wounds bleed. Parts heal back slower when hungry or thirsty, faster asleep. Worked out from time gone by, as above. Pain from wounds (the part's pain weight) is left for later.
   - **A correction to stage 1:** the game's wound "times" are not game hours. They count down on the game's own speed clock: about 48 a real second at normal speed, whatever the day length. In game time that is 2 x (real minutes per game day) per game minute: 120 with 1-hour days. So an untreated scratch takes days of game time to heal, and an untreated deep wound bleeds a survivor nearly to death within a game day.
3. **Attacks.** Your weapon hits are built (v0.1.133, Joe: "cuts, lacerations, etc, just like vanilla"): the game's rules for one player hitting another. That means a random part, the clothes on it can stop the hit, blades give a deep wound 1 in 6, else a cut 1 in 3, else a scratch, blunt weapons a cut 1 in 4, else a scratch, firearms a bullet, and the weapon's damage x 15 off the part at once (x4 head and neck, x2 upper torso). Still to come: a zombie's hit lands on a part (the game's chances by part) and becomes a scratch, a cut or a bite, with infection by the zombie virus and dying of it; bare-hand punches; survivors hitting each other.
4. **Dying of wounds, and moving hurt (built in v0.1.132).** Joe's call (2026-12-21): "just like vanilla. and depending on the injury, it affects movement" ... "with animations!". No "down" state: at 0 overall health they die, as a player does, with the player's own death fall and a death cry, and the body stays as a corpse. Leg, groin and foot wounds give the game's limp (its light and heavy limp walks and runs, by the player's "WalkInjury" sum), and torso, head and neck wounds slow the walk, as for a player. Worse aim from arm wounds waits for fighting.
5. **Treatment.** Survivors bandage, disinfect and stitch themselves and each other, as players do, with what they carry.
6. **Gear.** Clothes on each part, giving the game's protection (this is the hook stage 1 leaves for falls); then weapons, tools and bags. Gear sits on the parts, so the parts come first.

**Order (Joe, 2026-12-20):** the rest of stage 3 (zombie hits, infection), stage 5 (treatment) and the carrying half of stage 6 (pockets and bags) are now built as stages of `combat-plan.md`, in the order given there.

## Call rates

- Stage 1: on a hurt (a fall), a few table writes. Asking for overall health: 17 multiplications. Nothing per frame, nothing per minute.
- Later stages keep this: the math runs when someone asks, never on a timer.
