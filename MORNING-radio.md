# Radio: the night of 2026-12-25

Branch `night/radio`, eight commits, nothing pushed. **Never started in the game:** everything below is proven at the desk only (180 radio checks, and all 6,792 and 655 older ones).

## What you have

1. **Survivors carry real walkies.** They pick them up, change the battery, and leave them on their corpse.
2. **You can talk on the radio** (comma key). Ask who is there, how they are, where they are, what they have heard. Call for help, or call your people to you. They walk the whole way. Nobody has to answer.
3. **They talk without you:** checking in, lonely calls at night, calls for help, offers of food. They answer each other and go to each other.
4. **Trust:** some listen and say nothing, then come for you. Some offer food and mean to rob you. Some name a wrong place. You can lie too, and be found out.
5. **The dead man's walkie:** take it off a body and hear them call for him. Tell the truth, or pose as him.
6. **They have a name for you:** the Butcher of Rosewood, the Angel of Muldraugh. It gets there before you do.
7. **Last words:** somebody dying asks you to tell somebody.

A picture of the window, drawn at the desk: `mockups/radio-window.png`. The ranked list of what else to bring over is at the end of `radio-plan.md`.

## What needs your eyes (looks and feel)

1. The radio window: nice to use, or too much text? Is the right-hand side the place for it?
2. How often people talk on 88.0. At the desk: about 1 to 2 lines a game hour with 20 walkies about.
3. Is a rescue or a robbery after a call exciting, or does it take too long to arrive?
4. The lines themselves: `writing/radio.txt`, `fame.txt`, `last.txt` (about 440 new lines).
5. Being called "the Butcher of ..." to your face: good, or silly?
6. Last words over somebody's head as they go: seen in time?

## Your calls (I picked, easy to change)

| Pick | Where |
|---|---|
| Comma opens the window | options page |
| 88.0 is the open channel; people who are together use one of their own | `Radio.OPEN` |
| Batteries drain by the game's rule, not only during calls as in your Overhaul | `Radio.DRAIN` |
| 3 in 10 police, firemen, rangers and guards still have a walkie, the game's own share for its dead police | `Radio.JOBS` |
| Whoever means harm sounds like anybody else. Nothing warns you | `Air.harms` |
| Names: 2 killings, 3 lives saved, 3 lies, 4 thefts, 5 gifts or beatings | `Fame.NEED` |

## Not done, and why

- **The Voice** (a nightly show) and **groups on the dial**: they need a powered ham radio in a base. Hooks are ready.
- **Car radios:** an ordinary one can only listen, that is the game's rule. A ham radio in a vehicle talks.
- **Controller:** the window opens beside the game's own radio options. Never tried with a real one.
- They walk in a straight line far away. Living World's roads can take over through `Come.hook`.

## Game tests wanted (for Merge and Test)

Test window, page "Radio", or a self-run:

1. `radioSelf`: asks the game for every radio call. **First.**
2. `radio`: you call somebody 260 tiles off, they answer through your set, and come.
3. `radioMiss`: somebody goes on calling the dead.
4. `do:radioShow shot:radio`: a picture of the window, in Sleek, Vanilla and CleanUI.
5. In rain or a storm, `radio` again: the words are garbled, and still in the window.
6. By hand: the walkie in your bag, on your belt, switched off; a ham radio in a room.
7. The Day and Stress tests: nobody stuck on their way ("sets out" in console.txt without "has come" or "gives it up").

## For joining the branches

- `HN_TalkData.lua` and `IG_UI.json` are built files. Don't merge them by hand: join the lists `T.FILES` and `T.ENGINE` in `tools/talk.lua`, then run `lua5.1 tools/talk.lua`.
- `tests/test_bootstrap1.lua`: my part is the reload list ("Radio", "Come", "Air", "Fame", "LastWords"), 32 background jobs (was 30) and 13 in the hour queue (was 9). Add everybody's together.
- `HN_Runtime.lua`: five `require` lines before HN_Social. Living World's and Groups' files should load before them.
- My lessons are in `LESSONS-radio.md`, to go at the end of LESSONS.md.
- `HN_Folk.lua` is untouched: the radio wraps `Folk.died` from outside, so Living World's version goes in as it is. News on the air was tried once with their real `HN_News`: it works.
- Groups: people with the same `rec.grp` share a channel by themselves.
- Somebody called over the radio far away has `rec.come`, and `rec.pp.k = "come"`. Living World's travellers should leave those alone, and the other way round.
- The upper-body clips are not in git: `python tools/make_upper_clips.py`, or one older check fails.

## How often it runs

Something said: one quick pass over everybody. Once a game second: one compare while nobody waits. Every 5 seconds: a look at the few people near you. Once a game hour each: one read without a walkie. The window: nothing while shut. At the desk, 40 walkies: a call for help 1.3 ms, the hourly pass 0.5 ms in all.
