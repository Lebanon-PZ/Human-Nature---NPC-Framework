# Brain review: common-sense gaps before 0.2

Written 2026-12-19 for Human Nature v0.1.99, before fighting and scavenging start. A read of every plan, note and brain file, asking one thing: **where would a real person do something different?**

How sure: every gap below was read from the code. None was watched in game for this review. Both test files are green (1627 and 129 checks).

## In very simple words

The senses are good. Survivors see, hear, remember doors, panic, tire, run, hide and shut doors much as a person would. What is thin is **judgement**: what they do with what they know. They forget danger in 20 seconds, they treat a house like open ground, and they never decide anything for themselves.

## A. Worth fixing before 0.2

Ranked by how wrong it will look once survivors have real things to do.

| # | A real person | Ours today | Size |
| --- | --- | --- | --- |
| 1 (a hook for now: `Flee.safeHook`, v0.1.102) | Does things for a reason, and weighs them: eat, hide, fight, carry on | Nothing decides. They stand where they are until a debug order. Fleeing, hearing, hiding and window-smashing take turns through loose flags. Fighting ("fight or run?") and scavenging ("what now?") both need one picker | Big. Already designed: the goal picker in `survival-plan.md` |
| 2 (done, v0.1.102) | Remembers "zombies were on that street" for a long while, and goes round, waits or gives up | Forgets a zombie 20 s after last seeing it. 10 s of calm later they walk straight back to the old goal, through the spot they ran from. Then run again. A loop | Medium |
| 3 (done, v0.1.101) | Indoors with a zombie outside the window: stays in, keeps quiet, steps back from the glass | Treats it like open ground: a zombie seen within 7 tiles makes them pick a spot 12 tiles off and walk out of the house. Only someone who ran in to hide stays put | Small |
| 4 (done, v0.1.103) | Hides until sure, then looks out of a window before opening the door | Comes out about 30 s after they last saw a zombie (banging keeps them in; a zombie standing silent at the door doesn't) and walks back out by that door | Small |
| 5 (a hook for now: `Flee.leaveHook`, v0.1.104) | Sees zombies ahead and gives them a wide berth early. Turns back from a crowd at first sight | Keeps walking at them until 5 tiles, whether it is 1 zombie or 30, standing or coming at them. (For a zombie they only hear, "is it coming closer?" is already judged. For one they see, it isn't) | Medium |
| 6 (done, v0.1.100) | Backs away from a zombie that hasn't noticed them quietly | Leaves at an ordinary walk. Walking carries 7 tiles and they leave at 7, so the leaving is what calls it over. Creeping only starts after they have "lost" it | Small |
| 7 | Loud noise means zombies are coming: gets away from an alarm, gets down or away from close gunfire | Turns to look. That is all, also for the house alarm set off by the window they just smashed. A shot only stops them if they were walking toward it | Small to medium. **Built in v0.2.11**: they get away from an alarm or close gunfire (at a walk; getting down is not built) |
| 8 | Notices other people. Someone sprinting past in terror means "look where they came from" | Other survivors don't exist to them, except to hold a door and to hear a cough. No warning, no shared scare | Medium |
| 9 | Looks down the stairs. Runs downstairs and out | Zombies are only seen on their own floor, and a flee spot is always on their own floor. Upstairs they can't see what is coming up and never leave by the stairs | Medium |
| 10 | Never opens a door with a zombie growling behind it | Stops, waits up to 30 s, then goes on by the same door | Small, falls out of 2 |

## B. Not gaps: they arrive with fighting and scavenging

Listed so nothing is forgotten when those are built.

- **Nothing can hurt them and they hurt nothing.** Zombies follow but never bite. Your own hits do nothing and get no reaction. Cornered, they keep trying ways out for ever. No scream. One zombie and thirty are both "run". The hooks are there (stand and fight when cornered, people as threats, lock the door against people).
- **Needs do nothing.** Hunger, thirst and tiredness rise and are read by nobody (tiredness slows getting their breath back, nothing else). They never eat, drink or sleep. Night, rain and cold change nothing.
- **Strangers.** You can walk right up to them. They say "hey", and say it again every time they lose and find you (about every 25 s if you weave in and out of view).
- **Far away they are frozen.** No body, no life, only the needs counting up.
- **Sprinter zombies** are treated like any other.
- **Personality.** Six hidden numbers, one used (nerve). Caution should feed 3 to 7 above.

## C. Small things

- Choosing whether to smash a window counts every zombie near it, seen or not. That breaks "they only know what they could have seen".
- Fire and cars: no reaction to either.
- They climb in by a window and leave it open behind them (doors they shut).
- `README.md` still describes v0.1.87 and some long-gone numbers. Worth a refresh at 0.2.

## Where each one lives (for whoever builds it)

- 2, 3, 4, 5, 6: `HN_Flee.lua`. `Flee.MEMORY_MS` (20 s), `Flee.CALM_MS`, the "goes back to" walk at the end of `Flee.update`; `threats()` has no indoors rule; `shelterStep` stage "hide" ends on calm alone; `Flee.RADIUS` 5 and `Flee.IDLE_RADIUS` 7 ignore count and approach; leaving never sets the quiet walk.
- 7, 10: `HN_Sound.lua`, `Sound.react` (a thing's noise only turns them; `Sound.PATIENCE_MS`).
- 8: nothing exists. `HN_Sense.lua` looks only at players; `HN_Sound.lua` leaves other survivors' footsteps out on purpose.
- 9: the `zz[i] == z` tests in `HN_Flee.lua`, and `fleeSpot` asking for a free square on the same floor.
- C: `Walk.smashCost` reads `Flee.countNear` (the whole scan).

## Joe's calls

Decided, 2026-12-19: "1 and 5 are hooks for now. the functionality is unbuilt. fix the four". Done in v0.1.100 to v0.1.104: gap 6 (v0.1.100), gap 3 (v0.1.101), gap 2 (v0.1.102), gap 4 (v0.1.103), and the hooks for 1 and 5 (`Flee.safeHook`, `Flee.leaveHook`). Each fix has a one-press test in the test window: Creep test, Indoors test, Way-back test, Come-out test.

Numbers picked without a call, to tune in play: a place stays dangerous 10 game minutes for a few zombies and 60 for a crowd of 5 or more; they give a goal up after being scared off twice on the way back; hiding needs 30 s of quiet, then 4 s at a window.

Still open:

1. Gaps 7 (loud noise and gunfire) and 10 (a door with a zombie heard behind it): before 0.2, or with fighting?
2. Gaps 8 (other survivors) and 9 (stairs and other floors): before 0.2, or with groups and with the stairs work?
3. The numbers above: fine as a start, or different?
