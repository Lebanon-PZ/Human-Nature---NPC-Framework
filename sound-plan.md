# Sound plan: noise, hearing and what the player hears

Written 2026-12-18 for Human Nature v0.1.37. Design only, nothing built. Sight is done (`pathfinding-sight.md`). This is the next system, and it goes both ways: survivors hear, zombies hear survivors, and the player hears survivors.

## In very simple words

There are two different things people call "sound". We keep them apart.

- **Noise** is information: "something loud happened here, and it carries this far". Nobody hears it through the speakers. Zombies and survivors use it to decide where to look.
- **Sound effects** are what comes out of the speakers: footsteps, a grunt, a shout.

Most things make both: a running survivor plays footsteps (effect) and can be heard by a zombie (noise).

The plan in five lines:

1. Survivors get footsteps and a human voice the player can hear.
2. When a survivor is loud, we tell the game "noise here". The game's own zombies then walk to it by themselves, exactly as they do for a player's noise.
3. The game already tells mods about every noise it makes (shots, shouts, a player's footsteps, zombies banging on a door). We write the newest few down in one short shared list.
4. Each survivor reads that list on the turn they already get once a second. No noise, no work.
5. Zombies groaning and shuffling is not noise to the game, so survivors "hear" nearby zombies from the zombie list we already build, with plain math. This covers other floors and walls, which sight can't.

## What we learned first

### From the game code (42.23 jar, read with `javap`)

Making noise:

- `addSound(source, x, y, z, radius, volume)` is the game's own "noise here" call, open to mods, and used all over the game's own Lua. Radius is how many tiles it carries. Volume is how much it matters against other noises.
- A noise lasts a fraction of a second. Zombies in reach at that moment pick it up.
- **Zombies ignore any noise whose source is a zombie.** A survivor's body is a zombie body. So we must never pass the body as the source: we pass none. Otherwise no zombie would ever hear a survivor.
- The noise is also handed to the zombies that are not loaded yet (the ones off-screen). A big noise can pull a crowd in from far away, same as for a player.

How a real zombie hears (the game does all of this for us):

- It only listens when it has had no target for a while.
- Reach = the noise's radius times the zombie's hearing: Pinpoint x 3, Normal x 1, Poor x 0.45 (the world's Hearing setting), less with a hat over the ears or in bad weather.
- Walls muffle: a noise in another room counts as further away (x 1.2), and inside-to-outside further still (x 1.4). Each floor up or down counts as 3 tiles.
- It walks to where the noise was, with a miss that grows with distance. A new noise must be about twice as strong to pull it off the one it is walking to.
- Our own bodies never do this: a "useless" zombie's hearing is switched off by the game. So survivor hearing has to be ours.

Hearing about noise:

- Every noise the game makes fires the event `OnWorldSound(x, y, z, radius, volume, source)` at that moment. This is now checked in 42.23 (it was the open item in the perception plan).
- It fires for everything: a player's footsteps, shots, shouts, hits, building, alarms, engines, zombies banging on doors (source = the zombie), and the noises we make ourselves.
- So it can fire several times a second. Whatever we hang on it must be tiny.

How loud a player is, for scale:

| What the player does | Carries |
| --- | --- |
| Sneaking | 1 to 3 tiles |
| Walking | about 7 tiles (half indoors), sent on every other step |
| Running | about 11 |
| Sprinting | about 14 |
| Hitting something | 5 |
| Whisper / shout / megaphone | 6 / 30 / 90 |
| Coughing | 35 |
| A gun | the gun's own number, from tens of tiles to well over a hundred |

Sound effects:

- A body can play any game sound from where it stands. We already do this for doors.
- The game ships a full human voice set for men and women: shout "hey", whisper, pain (bite, scratch, hit, fall), death, effort (attack, shove, climbing a window, jumping), cough, sneeze, sigh. No spoken words.
- The game has a human footstep sound and a zombie footstep sound.
- An animation can carry timed events. One event type plays a named sound from the body at an exact frame. Another is the footstep event, which on a zombie body plays the zombie footstep sound, only with a player within 15 tiles.
- Our walk, run and sprint rule files carry no events today. That is the whole reason survivors are silent.

### From other NPC mods (read only, nothing copied)

- A-Life makes its noise with the same game call and no source. So "no source" is proven in play.
- A-Life hears through the same noise event and keeps only the newest note. Lesson: hearing is nearly free if a noise is written down once and shared.
- A-Life plays human footsteps itself: it measures how far each body moved, on every tick, plays the human step, and cuts the zombie step. Most of that file is guards and probes added case by case. Lesson: get the step timing from the animation if we can, and keep per-tick work out of it.
- ProjectSurvivors and A-Life cut the zombie groan after it starts. We already stop it before it starts.

## Who makes how much noise

One function makes all survivor noise: `Sound.make(rec, body, kind)`. One table says how far each kind carries. Survivors follow the player's numbers, so a zombie treats both the same.

| What a survivor does | Carries | When it is sent | Built in |
| --- | --- | --- | --- |
| Stand still | nothing | never | |
| Walk | 7 tiles (3 indoors) | at most once per 2 s while walking | stage 2 |
| Run | 11 (5 indoors) | at most once per 2 s while running | stage 2 |
| Sprint | 14 (7 indoors) | at most once per 2 s while sprinting | stage 2 |
| Smash a window | the game already makes this noise | when it happens | done |
| Climb a window or fence | 5 | when it happens | stage 6 |
| Talk | 6 | when they speak | stage 6 (the hook) |
| Shout, scream | 30 | when it happens | stage 6 |
| Cough, sneeze | 10 to 35 (your call below) | when it happens | stage 6 |
| Hit, get hit | 5 | when it happens | with fighting |
| Shoot | the gun's own number | per shot | with fighting |

Rules that keep it cheap:

- Noise is sent when something happens, never per step and never per frame.
- Footstep noise is skipped when no zombie is within its reach (how far it carries, times 3 in a world where zombies may have Pinpoint hearing). Plain math on the zombie list we already have.
- Survivors with no body (far away, on paper) make no noise.
- **A group shares its noise** (see below).

### A group sounds like one loud spot

Sight lets at most 40 zombies follow survivors. Noise has no such cap: every zombie in reach starts walking and finding a route. With hundreds of zombies round a group, eight survivors each sending their own noise would make the game re-route the crowd eight times over.

So before a survivor sends noise, they check the short list of noises survivors sent in the last 2 s:

- If one of them, made by someone else, was within 5 tiles and carried at least as far, they send nothing. Someone already made that noise.
- If theirs carries further (they sprint while the others walk), they send it, and it becomes the group's noise.
- Otherwise they send theirs and write it in the list.

The list has 8 reused slots, so the check is at most 8 compares, plain math, no game calls. Nobody works out who is in which group: standing close is enough. A group of eight walking together costs one noise call per 2 s, not eight, and the zombies get one spot to walk to.

One-off noises (a shout, a shot, a scream) are always sent. They are rare, and each one matters.

The stand-in from the sight module ("a running survivor is heard at 15 tiles", `Chase.LOUD`) is removed in stage 2. Real noise replaces it, and it then follows the world's Hearing setting, walls and floors without any code of ours.

## How zombies are drawn to survivor noise

- We call the game's noise call. That is all. The game's zombies walk to it by themselves, thump the door in the way, climb the fence.
- A zombie that hears a survivor walks to where the noise was. When it gets a clear look, the sight module takes over and it follows (the chase list we already have).
- A zombie that is after a player is not touched: the game doesn't let it listen while it has a target.
- Nothing is written on any zombie and we keep no list for this.

## How survivors hear

### Game noise (shots, shouts, the player, zombies banging)

1. **One listener** on the game's noise event. It does a few number compares and writes the noise into a short shared list of 8 slots that are reused: place, how far it carries, how loud, when, and who made it (a player, a zombie, a survivor, or a thing). It returns at once when no survivor has a body.
2. A noise of the same kind, from the same spot, within a second, refreshes its slot instead of taking a new one. So a running player or an engine is one note, not twenty.
3. **Each survivor, on the turn they already have once a second,** asks one question: is there a note newer than the last one I read? If not, that is the whole cost.
4. For a new note, plain math first: am I inside how far it carries for a person (1.5 times as far as for a Normal zombie; a floor counts as 3 tiles)? Then, only if yes, the wall rule like the game's (two room lookups).
5. Heard: they know roughly where it was. The further away, the bigger the miss, like a zombie's.

A survivor never hears their own noise, and the listener knows which noises are ours because we mark the moment we make them. A window they smash themselves is skipped by a simpler rule: a thing's noise within 2 tiles is their own doing.

### Zombies nearby, and what a sound tells them (Joe's calls, 2026-12-18)

This is the baseline: an ordinary, careful person. A survivor's traits will change the numbers later, through two small functions (`Sound.nerve`: how close before they move; `Sound.dull`: how well they hear) and nowhere else.

**What a sound tells them.**

| What they hear | What it tells them | Baseline reaction |
| --- | --- | --- |
| Footsteps | someone is there, a person or a zombie | stop, turn and look |
| A growl, or banging on a door | a zombie, for sure | turn and look; if it feels within 4 tiles and they still can't see it, walk about 5 tiles away |
| A voice, a shout, a shot | a person, for sure | turn and look (friend or foe comes with the brain) |
| Glass, an alarm, an engine | something happened | turn and look |

- A zombie's growl is heard within 8 tiles (v0.1.47; it was 4, and a zombie growling idle behind a wall went unheard). A moving zombie's footsteps within 6, and within 4 its shuffle alone tells them it is a zombie. Your own footsteps are also only footsteps: a survivor doesn't know you are a person until they look, or you shout or shoot.
- Zombies make no game noise unless they bang on something, so their footsteps and growls come from the zombie list we already build, with plain math first.

**When they walk away from a zombie they hear but can't see** (v0.1.50, Joe's call: more logic behind it). Three questions on top of "how close does it feel":

| Question | If yes |
| --- | --- |
| Does it know I'm here? (banging within 10 tiles while they are indoors: it is on their building) | go, wall or not |
| Is something solid between us? (a wall, or another floor) | turn and keep still, however close: walking makes noise, and it can't come through |
| Is it getting closer? (it now feels 1.5 tiles nearer than the furthest it sounded in the last few seconds) | go already at 8 tiles, not 4 |

Otherwise: go when it feels within 4 tiles with nothing between; a sound that stays put is watched. Still to come, when the systems exist: where to go (an exit, not a dead end), fighting it, being with a group, traits.

One-click check: test window, "Hearing self-test" (or `HumanNature.hearTest()`). It runs each of these rules on the nearest survivor with made-up sounds and says what they decided, without moving them. Run in game on 2026-12-18 at v0.1.50: 11 of 11 OK. Since v0.1.53 it has 16 steps (stopping when a known zombie is on their way, faint sounds, the creeping switch, a new order): `HEARING TEST: 16 of 16 OK`. Run in game on 2026-12-18 at v0.1.53: 16 of 16 OK. Not yet watched by eye: the creeping walk itself.

**Felt distance.** A wall makes a sound duller, so it seems further away and less urgent.

| What's between them | Felt distance |
| --- | --- |
| Nothing (same room, or both outdoors) | the real distance |
| One wall (next room, or indoors to outdoors) | 1.5 times |
| Two walls (different buildings) | 2 times |
| Each floor up or down | plus 3 tiles |

Every reaction uses the felt distance, and the spot is known less exactly the further it feels. Walls are read from the rooms and buildings both stand in (2 to 4 lookups), not counted on the line between them (a game call per tile, too heavy in a horde). So it tells none, one or two walls apart, not three from two.

**The gaps we closed.**

1. A crowd: 5 or more unseen zombies in earshot feel half as far, and are known for zombies.
2. Silent zombies: a moving zombie's footsteps are always heard; any zombie growls only now and then (35 looks in 100), so one standing still can go unnoticed for a few seconds.
3. Dull ears: rain and fog by the game's own sum for zombies, and half while they run.
4. Sound never beats sight: a survivor fleeing zombies they can see does nothing about sounds, and a zombie already known by sight is not listened for.
5. Other survivors' footsteps are ignored for now, until survivors can recognise each other. Shouts still count.
6. Another floor: they turn and stay put.

Also: they never go faster than a walk because of a sound (running is loud); walking away makes a little noise that may bring the zombie after them (accepted); a heard zombie's spot fades after 20 s; a survivor mid-swing at a window finishes the swing first; after 10 s of quiet they go back to what they were doing.

## Sound effects the player hears

| Effect | How | Cost |
| --- | --- | --- |
| Footsteps: walk, run, sprint | timed events added to our three animation rule files; the game plays the human step at the right frame | no Lua at all |
| Effort grunt climbing a window or fence | one voice clip when the climb starts | one call per climb |
| "Hey!" on first seeing a player; a scream when a zombie is on them | one voice clip, at most once per 20 s per survivor | one call |
| Cough, sneeze, sigh | rare, random, only with a player within 20 tiles | one roll per survivor per minute |
| Pain, death, hits, shots | hooks only; built with fighting | |
| Talking | no spoken words exist in the game. Words over the head plus a short voice sound. Only the pipe is built here; the lines come with dialogue | |

- Men and women use the game's male and female voice sets. Each survivor gets a slightly different pitch, saved with them, so a group doesn't sound like one person.
- Footsteps have a fallback. If the animation route sounds wrong or can't be heard, the second route is our own code playing the step on the walking pass that already runs 2 to 4 times a second, only for bodies within 15 tiles of a player.

## How often things run (call rates)

| What | How often | Why that rate |
| --- | --- | --- |
| Footstep sound effect | on the animation's own frames, by the game | no Lua; the game times it to the feet |
| Footstep noise for zombies | at most once per 2 s per moving survivor, and only with a zombie within its reach | zombies are checked every 2 s by the sight module; faster buys nothing |
| Group check before footstep noise | each time a survivor is about to send one: at most 8 compares | saves a game call and a crowd re-route; costs plain math |
| Other noise (shout, climb, shot) | only when it happens | events, not polling |
| The listener on game noise | whenever the game makes a noise, up to several a second | it can't be slower, so it is a few compares, no new tables, and at most one game call |
| Survivor reads the noise list | once a second, in the pass they already have: one compare when nothing is new | hearing a second late is fine; no new loop |
| Wall rule for a heard noise | only for a noise already inside its reach | two lookups, a handful of times a minute |
| Hearing nearby zombies | inside the zombie look each survivor already does (1 to 2 s) | plain math on numbers already read; no new pass |
| Voice clips | when they happen, capped per survivor | events |
| Random cough or sigh | one roll per survivor per minute | rare by design |

Nothing new runs every frame. With no noise and no zombies about, the whole module costs one compare per survivor per second.

## Stages

Each stage is small, has a test Joe can do in game, and its own harness tests first.

### Stage 1: footsteps you can hear

Built in v0.1.38 and heard in game on 2026-12-18: the steps sound right. The animation route works, so the fallback was not needed.

- Add the timed sound events to the walk, run and sprint rule files.
- One call per body, when it is built, gives it the step sound's ground, shoe and pace settings.
- Test: spawn a survivor and send them walking past you. You hear steps in time with the feet. Make a zombie near them so they run, then sprint: the steps speed up. Standing still: silence. Console: no new errors.
- If the steps are missing or sound wrong, switch to the fallback route and test again.

### Stage 2: zombies come to survivor noise

Built in v0.1.39 and seen in game on 2026-12-18: the noise test said 8 of 14 zombies came to a shout, the keenest 5.2 tiles nearer in 12 s. Once the test let the survivor go, five of those zombies noticed her by sight at 9 to 13 tiles, so the hand-over from hearing to sight works. She only reacted when one was close behind her; hearing zombies (stage 4) is what covers that. Not yet tried: the group test and the horde frame-rate test.

- `Sound.make`, the loudness table, footstep noise by pace, and the 15-tile stand-in removed.
- A test-window button, "Noise test: do zombies hear?". In a normal game you can't tell hearing from sight: the survivor sees the zombie and flees, and the zombie follows either way. So the test holds the nearest survivor still, lets no zombie notice them by sight, makes one shout at them (30 tiles), and after 12 s says how many zombies in reach walked toward it, for example `NOISE TEST OK: 5 of 7 zombies came to the noise`. A zombie that came can only have heard it.
- Test A (the main one): Invisible on. Put a few zombies 10 to 25 tiles from a survivor and press the noise test button. After 12 s: `NOISE TEST OK`.
- Test B: send a survivor walking with a zombie within 7 tiles. Console: `<name> makes noise (walk, 7 tiles)`, once, not every 2 s. Make them run from a zombie: `(run, 11 tiles)`.
- Test C: a survivor standing still makes no `makes noise` line. Neither does one walking with no zombie anywhere near.
- Test D (group): send four survivors walking side by side near a zombie. The `makes noise` line shows for one or two of them, not all four.
- Test E (horde): note the frame rate with a few hundred zombies near a group standing still. Send the group running and note it again. The drop should be no worse than when you run past the same horde yourself.

### Stage 3: survivors hear game noise

Built in v0.1.40; people's ears in v0.1.41 (Joe's call: the same rules as a zombie for sneaking and walking, but people hear better, so 1.5 times as far as a Normal zombie). Seen in game on 2026-12-18 at v0.1.41: a survivor heard a loud noise from the player at 19 tiles and turned toward it, with no errors. Joe: 1.5 feels right for now and may be balanced later. Not yet tried one by one: the 50-tile shout, walking up behind them, sneaking up.

- The listener, the shared list, and "turn toward it".
- Test A: fire a gun 15 tiles behind a standing survivor. They turn to you. Console: `<name> hears a loud noise from a player, 15 tiles away and turns toward it`.
- Test B: shout (Q) behind them from 40 tiles: they turn (a shout carries 30, and people hear 1.5 times as far: 45). From 50: nothing.
- Test C: walk up behind them outdoors: `hears a noise from a player` at about 10 tiles. Sneak up: heard only within a few tiles, and not every time, as with a zombie. (The console line for the same kind of maker shows at most once per 10 s.)

### Stage 4: survivors hear zombies, and what they do about it

Built in v0.1.42 (stages 4 and 5 of the first plan, in one). First seen in game on 2026-12-18: `hears footsteps, about 4 tiles away and turns toward it`, with no errors. Seen later that day: banging heard at 15 and 24 tiles, and at v0.1.47 a zombie growling idle behind a wall was heard. Not yet seen: another floor, a crowd, and `hears nothing more`. Joe, same day: when she decides to walk away from a sound needs more logic behind it; to be designed with him.

- Test A: a zombie walking 5 tiles behind a standing survivor, outdoors (Invisible on). Console: `<name> hears footsteps, about 5 tiles away and turns toward it`. They then see it and the sight rules take over.
- Test B: survivor in a room, a zombie walking on the other side of the wall, 3 tiles off. Console: `hears footsteps, about 5 tiles away through a wall`. They turn and stay.
- Test C: a zombie walking in the room above them: `hears a zombie, about 4 tiles away on another floor and turns toward it`. They stay put.
- Test D: zombies thumping a door of the house they are in: `hears banging, ...`. Close and unseen: `and walks away from it`.
- Test E: five or more zombies walking past behind a wall: `hears zombies (5), ...`.
- Test F: after they walked away and it has been quiet 10 s: `hears nothing more`.

### Stage 6: voices and little sounds

**Built in v0.1.74** (`HN_Voice.lua`, Joe's pick 2026-12-19), from the game's own player voice set (`media/scripts/generated/sounds/player/sounds_player_voice_*.txt`) and `IsoGameCharacter.Callout` in the 42.23 jar:
- A grunt when a climb starts: `VoiceMaleClimbWindow` / `VoiceFemaleClimbWindow` through a window, `...JumpLow` over a low fence. Voice only: a player's climb voice is an animation sound, not a noise zombies hear. Hook: `Walk.onClimb`.
- "Hey" when they notice you: the game's quiet callout, `...WhisperHey`, with a sneaking player's callout noise, 6 tiles. At most once in 20 s, never while fleeing. Hook: `Sense.onNotice`. A full shout ("ShoutHey", 30 tiles, what a standing player's callout makes) is Joe's call.
- Their own pitch, 0.92 to 1.08, saved as `rec.vp`.
- Not built: a scream when a zombie is on them. The player voice set has no scream short of pain and death clips; it waits for fighting, when survivors can be hurt.
- The talk pipe (words over the head) waits for dialogue.

- The voice pipe, pitch per survivor, grunt on climbing, "hey" on first seeing a player, scream when a zombie is on them, and the talk pipe (text over the head). Each with its noise from the table.
- Test: send a survivor through a window: a grunt. Walk into their view: "hey" once, not again for 20 s. A zombie 2 tiles from them: a scream, and other zombies within 30 tiles come.

### Later, with fighting

Shots, hits, pain and death go through the same `Sound.make` and the same voice pipe. No new design needed, only new rows in the table.

## Not yet proven (to be tried in game, in the stage named)

- That footsteps far from the player cost nothing to play. If the animation route plays them for every body in the loaded area, we switch to the fallback, which only plays within 15 tiles (stage 1).
- That words over the head work on a zombie body (stage 6).
- How far a zombie's banging on a door carries: read from the game code when building stage 4.

## Review, 2026-12-18 (v0.1.51)

Ten defects found by reading the whole module, each fixed with a test that failed before:

1. A survivor's own body bumping a door made the game's thump noise, which other survivors took for a zombie banging.
2. Banging inside another building counted as banging on theirs.
3. A zombie that growls now and then printed a console line for every growl.
4. Two zombies standing still at different distances could pass for one coming closer.
5. A walking survivor was said to "keep still" while they kept walking.
6. After turning toward a sound they waited a second or two before looking for zombies.
7. A noise test (or chase test) that broke left its survivor frozen for the session.
8. "Someone close already made this noise" and "nobody could hear it" were told apart nowhere.
9. A louder harmless noise (an engine, an alarm) drowned out banging heard at the same moment.
10. A zombie lying or sitting counted as walking; a zombie eating is now heard and known for a zombie.

Gaps the review left, and Joe's calls on them (2026-12-18). Built in v0.1.52 unless said:

| Gap | Joe's call | What was built |
| --- | --- | --- |
| No quiet walk | yes | Walking away from a sound, or going on past a known zombie, they creep: the player's sneak walk, no footstep sound, 2 tiles of noise (1 indoors) where a walk makes 7. Running ends it. |
| Walking toward the sound | only if they know a zombie is there; one that made no sound can still be walked into | A walking survivor who hears a sure zombie that feels within 8 tiles and lies on their way (within 60 degrees of the line to their goal) stops. Quiet for 10 s: they go on. It keeps on: after 30 s they creep on anyway, and aren't stopped again for a minute. |
| Gunfire | traits later; extrapolate for now | Baseline: standing, they turn, look and remember the spot. Walking toward a shout or shot within 20 felt tiles, they stop and wait as above, then go on. They never head toward it. `Sound.wary` is the hook. |
| Fast-forward | should be smooth; first "don't build it now", then built on Joe's go-ahead the same day | **Built in v0.1.55.** One game-time clock (`HN.now`) for every timer in the mod, and more passes a second at high speed, capped at 10. See `pathfinding-sight.md`, "Clocks". |
| Going back | (asked what it meant) | A new order now wipes the place they were going back to. Before, a survivor who stepped aside for a sound and was then sent somewhere new went back to the old place once it was quiet. |
| Outdoor walls and fences | muffle ever so slightly; depends on the fence | With no room wall between them, one line check asks if something solid is in the way. If so the sound feels 1.2 times as far and they keep still as behind any wall. A fence you can see through muffles nothing. |
| The crowd count | a rough idea, no exacts | "several zombies" (5 or more) and "many zombies" (10 or more). No number. Zombies behind walls are part of the impression. |
| Far-off footsteps | they barely hear them, but it should affect | Read as: past the clear hearing distance, up to 1.5 times as far, any sound is barely heard, half the time, as "something faint", and they turn toward it. It never makes them leave or stop. (The cost of the game playing step sound effects for far-off bodies is still to be measured; that is a check, not a call.) |

**Fast-forward, the plan for it** (built as planned in v0.1.55). Before it, every timer counted real seconds, so at 20 or 40 times speed a zombie covers many tiles between two checks. To be smooth: (1) one clock for the whole mod that runs at game speed and stops in a pause (zombie memory already has one); (2) at high speed the once-a-second pass runs more often, capped at about 10 a second, so each pass still covers a few game seconds at most; (3) the per-pass caps on line checks stay, so the cost per pass is the same and only the number of passes grows. It touches every module, so it is its own step with its own in-game test.

## Joe's calls

1. Settled 2026-12-18: **a zombie heard but not seen.** See "Zombies nearby, and what a sound tells them" above. It depends on what the sound tells them and how far it feels.
2. Settled the same day: **a loud noise far off** (a shot, an alarm): they turn and look, and remember the spot. Going to look, or keeping away, waits for the brain work.
3. Settled 2026-12-18: **coughs and sneezes** that zombies can hear: in, as loud as a player's (Joe). Built in v0.1.54: a cough 35 tiles, a sneeze 20, a muffled cough 20 while creeping; one roll a minute per survivor, 2 in 100 (about once in 50 minutes). `Sound.coughChance` is the hook for traits and sickness. Test window: "Nearest survivor coughs" and "... sneezes". Joe, the same day: the random roll is only a noise test for now. Later, as for a player, sneezing comes from a cold and coughing from smoking, built with sickness and traits.
