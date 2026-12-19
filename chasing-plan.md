# Chasing plan: zombies notice, follow and attack survivors

Written for Human Nature v0.1.28. Design only, nothing built. Survivors can already see zombies and get away from them (perception-plan.md, stage 3a). This is the other half: zombies that come after them.

## In very simple words

- Today a zombie walks straight past a survivor. The game only lets zombies hunt players.
- So we do the hunting for the zombie: we decide it has noticed a survivor, and we keep pointing it at them, using the same push the game gives a zombie that hears a noise.
- The zombie still walks, lurches, thumps doors and climbs windows by itself. We only tell it where to go.
- When it reaches the survivor, we play the hit and work out the damage ourselves.
- A zombie that is already after a player is left alone: the game is running that chase. Otherwise players and survivors are targeted the same.

## What we learned first (read only, nothing copied)

- The main plan already said it: "Vanilla zombies ignore other zombie bodies... you need a bite system of your own." This confirms how.
- A-Life does exactly that, in one very large file: it points zombies at its NPCs with the game's "go to this noise" call, and runs its own bite with its own animation and damage. Lesson: steering is cheap and the game does the walking; the bite is where the work is. Its file is over 6,000 lines because it grew case by case. We should build it in small tested steps instead.
- A-Life keeps a capped list of which zombies are chasing. Lesson: never let a per-zombie list grow without limit, and drop a zombie from it the moment it dies or leaves.
- ProjectSurvivors skips the whole problem: its bodies can't be bitten or hurt. That is where Human Nature is today.
- Checked in the 42.23 game code:
  - A zombie has a "go to this noise" call and a "set target" call, and both are open to mods.
  - The game's own attack, when it lands, reads player-style wounds from its target. A survivor's body is a zombie body, which may not have those. So we can't lean on the game's attack for survivors. Our own hit is the safe way.
  - A zombie's speed type and its current target can both be read.
- Not yet checked, must be tried in game before building on it: how long a zombie keeps walking to a noise before it forgets, whether renewing the noise every second or two looks smooth, and how to start the zombie's attack animation from the mod.

## The three steps

### Step 1: zombies notice and follow (no damage yet)

A zombie notices a survivor when all of these are true, checked cheapest first:

| Check | Number | Cost |
| --- | --- | --- |
| It isn't already chasing a player | | 1 game call, only for zombies already near a survivor |
| Close enough | 10 tiles by day, 6 at night (zombies see poorly; they mostly hear) | plain math, on the shared zombie list |
| The survivor is in front of it, or within 3 tiles on any side | | 2 game calls per zombie, only when the first two passed |
| Nothing in the way | the game's line check | 1 game call (the dear one), capped |

Then it follows:

- Every 2 s, each chasing zombie is pointed at where its survivor is now.
- It loses interest after 10 s without a clear line, or once the survivor is 20 tiles off. We just stop pointing it; the game takes it back.
- A running or sprinting survivor is noticed from further (feet are loud): 15 tiles, no facing needed. This is a stand-in until hearing (perception stage 4) is built.
- At most 8 zombies chase one survivor, and 40 chase in total. More zombies than that just stay as they are. This is the performance cap.

What this step makes possible on the survivor's side (the parts of stage 3 that were waiting):

- **How fast is it closing?** Now a real number, so pace can come from "seconds until it reaches me", not only distance.
- **Sprinters.** Read the speed type of a chasing zombie; stretch the distances about three times; head for a door, fence or window instead of trying to outrun it.

### Step 2: the hit

- A chasing zombie within about 1 tile of its survivor for a moment makes an attack: animation, sound, and a roll.
- The damage lands on the survivor's saved record, not on the body. The body stays unbreakable to the game, as now, so nothing else can kill it by accident.
- What a hit does, and what death looks like, are your calls (below).

### Step 3: tidy the edges

- A survivor being grabbed breaks away with the sprint that already exists.
- A zombie eating, on the ground, or mid-climb is left alone.
- A survivor behind a shut door: the zombie thumps it, as the game already does when it walks to a noise.
- Body removed (out of range, save): everything chasing it is let go at once.

## How often things run (call rates)

Everything rides on the watchdog's one pass a second and the one shared zombie list. No new loop, nothing per frame.

| Check | How often | Why that rate |
| --- | --- | --- |
| Which zombies are near a survivor | plain math in the pass each survivor already makes over the zombie list | no new pass |
| Notice checks (target, facing, line) | at most 20 line checks a pass for all zombies together; a zombie that failed is not asked again for 3 s | zombies are slow to notice; the dear call is capped |
| Pointing a chasing zombie at its survivor | every 2 s per chasing zombie, at most 40 chasing: about 20 game calls a second in the worst case | a survivor moves 2 to 12 tiles in 2 s; the zombie corrects as it goes |
| Dropping a chase | checked when that zombie is next pointed | no extra pass |
| The chase list | a fixed 40 slots, reused; no table made per zombie, nothing written on the zombie | the A-Life lesson |
| Hit roll | only for a chasing zombie within 1 tile, at most once per 2 s per zombie | an attack takes about that long |

With no zombie near any survivor: nothing but the math that already runs.

## Quick tests for one person

- Step 1: test window, "Make zombies on tiles", one zombie 8 tiles in front of a standing survivor but behind them. The zombie should turn and walk after them; the survivor should feel it at 3 tiles and sprint. A debug line each: `a zombie notices <name>`, `a zombie loses <name>`.
- Step 1 self-test button: makes a zombie, points it at the survivor, and checks after 3 s that it moved closer. That is the one fact the whole design rests on.
- Step 2: a debug line per hit, and the survivor's health shown in the survivor list.

## Your calls

Settled (Joe):

- **What a hit does: the same as the game does to a player.** A bite always infects. A scratch or a laceration infects by chance. Joe remembers the scratch chance as about 12%; the exact chances will be read from the game's own code when this is built, so survivors and players get the same odds.
- **Death: they turn.** An infected survivor who dies gets back up as a zombie, following the same sandbox settings that decide it for the player: how the infection spreads (Transmission), how long it takes to kill (Mortality) and how long until they rise (Reanimate). If the world is set to "no infection", survivors don't get infected either.
- **Players and survivors are targeted equally.** No preference. A zombie goes for whichever it notices. One rule stays, for safety: we never pull a zombie off a player it is already chasing, because the game itself is running that chase.
- **Bites switch on only once survivors can fight back.** Until then zombies notice and follow survivors but never hurt them. So step 2 (the hit) waits for the fighting stage; step 1 and the survivor-side rules go ahead.
- **Sprinters come after chasing** (see perception-plan.md).

Still open:

- **The numbers:** 8 per survivor, 40 in all.

Settled later (Joe, 2026-12-18, built in v0.1.33):

- **How far a zombie notices: its own sight, by the world's Sight setting**, not our 10 by day and 6 at night. The game's sums: 20 tiles, less the larger of darkness x 5 and rain x 2.5 + fog x 7; Eagle x 1.75, Poor x 0.35; kept between 10 and 20. With a random Sight setting the game's roll per zombie can't be read outside debug mode, so each zombie gets a steady sight of our own from its id number.
- **Not built yet:** a survivor's skills will change how far they are seen, and so will crouching behind something low. One hook is ready for both.
- **Giving up is memory, not distance** (Joe, 2026-12-18, built in v0.1.34): the game has no distance rule. A zombie counts the time since it last sensed its target and lets go when that passes its memory, by the world's Memory setting: Long about 26 s, Normal 17 s, Short 10 s, None half a second. Out of its senses it heads for the last spot it sensed them and waits. The 20-tile and 10 s numbers are gone.
- **A hard stop at 80 tiles in a straight line** (Joe, 2026-12-18, built in v0.1.35), on top of memory: a safety net so a zombie can never stay locked on a survivor for good.
- **Joe's calls after the review (2026-12-18, built in v0.1.37 where it says so):**
  - Chance per look (the game rolls; ours is yes or no): wait until skills and the other systems it depends on are built.
  - Other floors: sight stays same-floor only. The sound module will cover other floors.
  - Fast-forward: memory follows game time. Built.
  - Eating zombies and the world's inactivity setting cut zombie sight as in the game. Built: eating halves sight; an inactive zombie's look works one time in four.
  - A long pause must not wipe memory. Built for zombies (v0.1.36) and for survivors (v0.1.37).
- Still to come from the same idea: hearing (perception stage 4), which will let a noise start or renew a chase the way sight does now.

## Order I'd build in

1. The step 1 self-test alone (make a zombie, point it, see if it comes). One small build, and it tells us if the plan holds. (Built in v0.1.29 as the "Chase test" button. Joe's first run, v0.1.29: the zombie set off toward the survivor both times, over a fence the first time, so pointing looks sound; the test itself judged badly and was fixed in v0.1.30. Joe's second run, v0.1.30: OK with a wall in the way (the zombie walked 2.4 tiles and thumped a door), FAIL twice on open ground, where the zombie never left its idle state. v0.1.31 adds a push into the game's route finder, the same cure our own bodies needed, and the test now says which way worked. Step 1 will use whichever the next run shows is needed; if the push is needed on open ground, every pointing gets it. Third run, v0.1.31: OK twice on open ground, 4.5 and 5.1 tiles in 12 s, plain pointing was enough both times. So pointing works; the earlier idle zombie was about that one spot, not open ground in general. Step 1 will point plainly and keep the push for a zombie that hasn't moved after a few seconds.)
2. Step 1 in full. (Built in v0.1.32, then changed to the game's own sight and memory in v0.1.33 to v0.1.35. Seen working in game at v0.1.35: zombies noticed a survivor, followed her, went to where she was last seen, and forgot her. One thing left out on purpose: "a zombie that failed is not asked again for 3 s" would need a note per zombie, so instead each survivor is checked every 2 s and only its nearest 3 zombies are tried.)
3. Time-to-reach pace and sprinter rules on the survivor's side.
4. Step 2 (the hit, infection and turning), after survivors can fight back.
