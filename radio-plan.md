# Radio

Written 2026-12-25 at Human Nature v0.3.9, on the branch night/radio. Joe: "I want to start incorporating my NPC overhaul features to the human nature like radio usage and other things". The ideas are from his A-Life NPC Overhaul (its radio plans of November 2026); the code is new. Single player.

**The rule of his that holds it all up:** no fake voices, no scripted callers, no spawned stashes. Every voice is a survivor who is alive, somewhere real, with a real set in their pocket, saying what they really know (or lying about it).

## What the game does (42.23, read from the jar and its scripts)

| | |
|---|---|
| Hearing | A set must be on, on the channel, with its volume up. A portable one has to be in your hand (or worn); one that stands in the room or a car just has to be near |
| Range | The sender's: walkies 750 / 2000 / 4000 / 8000 / 16000 tiles, homemade 1000, man-pack 20000, ham 7500 / 20000 / 6000. Garbled over 90 % of it, and by weather. Nearer than 3 tiles nothing: you hear the person |
| Channel | A walkie you find stands on any channel at all. Every one of them can be set to 88.0 |
| Battery | Lasts about 10 days switched on, a military one 5 |
| Zombies | A set that talks makes noise by itself. Nothing for us to do |
| Who has one | 3 in 10 of the game's dead police, firemen and ambulance crew wear one. Others lie in houses, shops, stations |

## Stages

| | Stage | What you notice | Runs |
|---|---|---|---|
| R1 | **Sets** `HN_Radio` | Survivors pick up walkies and batteries they come across, keep them on, change the battery, leave them on their corpse on the channel they used. A few who had one at work still do | Asked when needed; kept until what they carry changes |
| R2 | **The air** `HN_Air`, `HN_Come` | You talk; whoever has a set on that channel in range hears it. Some answer, some don't. You can ask who is there, how they are, where they are, call for help, call your people to you. They really walk | On what is said: one pass over everybody. Once a game hour per survivor: one compare without a set. Once a second for those on their way |
| R3 | **What they know** | The dead they ran into, water and food, who died, what they are short of. News you hear is as good as news told to your face; so is yours to them | On what is said |
| R4 | **Trust** | Some keep quiet and listen. Some say they have food and mean to rob you. Some give a wrong place. Say where you are, and the wrong one may come. You can lie as well, and be found out | On what is said |
| R5 | **The window** `HN_RadioUI` | One key. The dial, what was said, who is on, what you can say. No right-click | Drawn while open; twice a second while open |
| R6 | **The dead man's walkie**, trouble heard live | Take a walkie off a body: those who cared for them go on calling | Once a game hour for those who miss somebody |

## How it fits the rest

- **Living World** (being built in another chat) brings news: `Air.topics` takes more, one table each, as `Chat.topics` does. Travel: `Come.hook` hands a walk over to it.
- **Groups:** those who live or travel together share a channel of their own (`Radio.channelOf`). `Radio.groupHook` gives a group's.
- **Talking** stays the mod's own writing (`writing/radio.txt`). Lines by an AI are an add-on's: `Air.wordHook`.
- **Promises, lies, news** on the air use the same book as face to face (`HN_Word`).

## My picks (Joe's to change; numbers at the top of each file)

- Strangers are on 88.0, "the open channel": every walkie takes it, and it is always in your list. People who are together use one of their own, and tell you when they are with you.
- Both have to reach each other to talk: the weaker set counts. You may hear somebody who can't hear you.
- A set drains by the game's own rule, on for as long as they carry it (his Overhaul drained only during calls; the game's rule comes first since 2026-12-23).
- A stranger's voice has no name until they say it.
- Who comes when called comes on foot, in real time.
- Jobs that had a walkie: police, fire, park ranger, security: 3 in 10, the game's own share.

## Also from the Overhaul: what else is worth bringing, best first

By how much a player notices, for how much work and risk. Groups, squads, bases, travel, weather and food are other chats'.

| # | Feature | In play | State |
|---|---|---|---|
| 1 | **They have a name for you** (his "You make the news") | Do enough of one thing in sight of people, and a name goes ahead of you | **Built**, `HN_Fame` |
| 2 | **Calls for help, answered** (his "Distress") | Real trouble only, with a place, on the air | **Built**, in `HN_Air` |
| 3 | **The dead man's walkie** | They go on calling whoever you took it from | **Built**, in `HN_Air` |
| 4 | **Last words** (his LastWords, and "carry a message") | Somebody dying asks you to tell somebody | **Built**, `HN_LastWords` |
| 5 | **The notebook of channels** | Whose voices you heard where | **Built**, in the window |
| 6 | **The Voice**: one survivor's nightly show | Same hour, same channel; one night they don't come on | Needs a ham radio somewhere powered: waits for bases (a set that stands in a home) |
| 7 | **Groups on the dial, an ally asks for a ham radio** | A camp has a channel and a sound of its own | Hook is there (`Radio.groupHook`, `rec.grp`); waits for Groups and bases |
| 8 | **Questioning a prisoner** (his prisoner ideas) | What they know, in return for what | Needs surrender and prisoners first: his emote wheel plan in combat |
| 9 | **Heard news written on the map** | Rumours as pencil marks | Half there: what you are told on the air is marked. The rest with Living World |
| 10 | **Visitors who look round your base** | Friendly, or counting your guns | Waits for bases |
| 11 | **Camp evenings, jobs people like, breakdowns** (his RimWorld list) | A camp with moods | Waits for bases |
| 12 | **Talking computer-written lines, spoken voices** | | A separate add-on, not the mod. Hook: `Air.wordHook` |
