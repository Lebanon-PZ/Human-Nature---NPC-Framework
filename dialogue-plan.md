# Dialogue: talking to survivors

Written 2026-12-23 at Human Nature v0.2.104. Nothing here is built. It is a design: how talk works, how it is written, stages, tests, hooks for later, and Joe's choices. It plugs into `interaction-plan.md` (stage P4 is its door) and is built alongside it.

Joe, 2026-12-23:
- "i want a massive diaglogue tree actually, its a big selling point."
- "dialogue tree should feel organic and rarely repeated"
- "we cna also plan hooks for lateer stuff"
- And his standing rules: the game first, then real life; never a number on screen; this is a framework, modules can change it.

## 1. In very simple words

- You face a survivor and press the Talk key, or click the Talk button that shows on screen (no right-click menus: Joe, 2026-12-23). A small window in the game's own style shows what they say and a few things you can say back. It shows in the window while you talk, and over their head only when no window is open (Joe, 2026-12-23).
- **What you can talk about is never a fixed menu.** It is gathered at that moment from what is true: how hungry they are, what they are doing, what happened to them today, where you are, what you did to each other last week, what you promised, what you left unanswered last time.
- **What they say is theirs.** Each person has a way of talking that comes from who they are, and a mood that comes from their real state. The same thought comes out differently from a terse farmer and a nervous clerk.
- **They remember talking to you.** They do not tell you twice. They pick up where you left off. They bring up the promise you broke.
- **Talk does things.** A promise, a lie, a kind word, a threat, a deal, a warning about the house up the road: each goes into the same memory and the same rules the rest of the mod uses. Nothing is flavour only.
- **They talk to each other too,** for real: news and warnings pass between them in words you can overhear.
- It is big, and it is written in rounds. The engine is built once and checked hard; the writing then grows without touching it. Later modules (groups, politics, trade, romance, an AI) add their own topics through hooks.

## 2. Two rules this whole plan answers to

**Organic.** A line may only speak of what is really there. If they say they have not eaten in two days, their hunger says so. If they tell you about a house, it is a house they have stood in. Nobody has a script that the world does not back.

**Rarely repeated.** This gets a number and a test, because it is the easiest promise to break:
- **The measure:** talk to a dozen people every day for a game month. You should almost never read the same sentence twice (the target: under 1 line in 100). A finished copy is played for months, and repeats show up late (Joe's choice 16, settled).
- **The test:** a talk simulator in the test rig plays thousands of conversations with made-up people across a made-up month and counts repeats. Every round of writing must pass it before it ships. Section 6 says how the design gets there.

## 3. What the game gives us

Read from the game (42.23: its Lua and the jar) on 2026-12-23. Read, not run: D1 checks each in game before anything is built on it.

| Thing | The game's own | What we take |
| --- | --- | --- |
| **A window** | The game's panels, wrapped text and buttons, all sized from the player's font setting. Its small message boxes and its tutorial box are the nearest things to "a line, then a few buttons" | The talk window is made of the same parts, so it looks like the game and follows the player's font size. The game has no italics in wrapped text, so stage directions are grey, not slanted |
| **Controller and keys** | The game's windows take controller focus and show the button pictures; one of its windows takes the number keys | The same pattern: every pick has a number key and a controller button, and the window owns its keys while open |
| **Reaching someone** | The game adds "Trade" and "Medical check" to its right-click menu for a player, and only ever looks for players | Not used. Joe, 2026-12-23: no context menus; keys and on-screen buttons. Who you mean is the survivor you are facing (`ui-plan.md`) |
| **Speech over a head** | A bubble of one line, wrapped at 75 letters, that lasts a few seconds and is replaced by the next. Seen within 30 tiles; twice as far in the same room, half as far between indoors and outdoors; **scrambled to dots near the edge of earshot**. The game's "say" refuses a zombie body, but the call under it does not check | Their lines and yours show this way, by the game's own earshot rule, so overhearing works as the game means it to: close, you read it; far, you catch pieces. One line of 75 letters is the house style anyway. Needs one look in game on a survivor's body |
| **How long a line is given** | Radio and TV lines wait by their length: about a second for every ten letters, between a second and a half and five seconds | The same pacing between lines, so nobody talks over themselves |
| **Noise** | Ordinary talk makes no noise in the game today. The game does hold a figure for talk drawing zombies, 15 tiles, and nothing uses it. The shout (Q) makes noise: 30 tiles, 6 when sneaking. How far any noise reaches a zombie is multiplied by that zombie's hearing (the world's setting: sharp three times as far, poor less than half) | Joe's choice 17, settled: talk draws zombies too. Talk uses the game's own unused 15 tiles, a shout its 30, a whisper its 6, each through the game's own noise call, so a zombie's hearing scales it with nothing added |
| **Boredom** | Falls while a person is speaking; radio and TV lines carry small effects on mood, counted once per line per listener | Talk eases boredom by the game's own rule (Interaction P11) |
| **The radio's lines** | The game's only scripted speech: about 13,000 lines in one translation file of a megabyte, each with an id, a colour and effect codes | Proof the game carries that many lines with ease. Ours are kept the same way: each wording an entry in the game's translation file, found by id |
| **Translation** | One kind of file, fixed names, keys with fixed starts. Text can take real things in numbered places | Every wording is a translation entry from the first day, so another language is a second file and nothing else |
| **A face** | The game can draw a 3D portrait of a character in a window, and should accept a zombie body's looks | Possible. Joe's choice 10 |
| **Time** | No window pauses the game. The right-click menu does not open while paused | The world keeps running. Joe's choice 6 |
| **Radial wheel** | One shared wheel; a mod can add its own on its own key | Not used for talk. The emote wheel stays the game's |

Not in the game: any dialogue window, any conversation data but the radio's.

## 4. What was learned from others

### Joe's own earlier mod (A-Life NPC Overhaul)

Its talk was read on 2026-12-23. What it had, and what is taken:

| There | Here |
| --- | --- |
| 73 topic trees, each offered only when its facts were true. 15 themes: loss, goals, the base, life before, what is around, you, your deeds, groups, history, the day, feelings, ties, trade, what keeps them going, and light talk | The same themes are the starting list (section 7), and "offered only when true" is the first rule |
| **38 of the 73 could never show**, because the fact they needed was never set by anything | The checker (section 8) refuses a topic whose facts nothing sets. This fault is the reason the checker comes before the writing |
| One voice for everyone. The 4,556 personalities and 31 speech styles were instructions to the AI, not written lines | Voices are written (section 6) |
| Nearly every tree was one choice deep: a line, three picks, a reply, the end | Threads go deeper and hand over to each other (section 5) |
| Three picks, nearly always kind, curious, cold | Kept as the usual shape of a choice; Joe's choice 7 |
| The tone: short, dry, a little dark. "I keep going because it annoys the dead." "Felt rude, but yeah." Lines of about six words; "people out here talk short", fifteen at most | The house style (section 6). His tone rules carry over: never sexual violence, no shown torture or gore, no children, the person never knows it is a game. Joe's choice 4 |
| What a person remembers: up to 12 things you told them, promises with a day they fall due, one open request, the last talk and how it ended, a question you never answered | All of it (section 5), kept in the person's own record |
| They start a talk only with a real reason, and not often | The same (section 5) |
| Others standing near chime in | The same |
| A past in four parts: life before, who they lost, how they got through, a secret; told as they come to like you | The same, but made from their real record (section 7) |
| Tells when lying: "[Looks away]", "[Swallows]", "[Too quick]" | Kept: stage directions are how you read a person with no numbers (section 5) |
| Cues in words: "Wary of you. Hand near the knife." | Joe's choice 5 |
| What went wrong: a loose word match made "nice to meet you" move people in; about eight places to give an order; the same people on six pages | One window. Nothing happens on a matched word: every effect belongs to a line you chose |

### The other mods (read only, nothing copied; Stay With Me left unread)

- **A-Life** has by far the most: about a thousand trees with five thousand lines of theirs and thirty-six hundred of yours, checked for mistakes when loaded, and several older talk systems still running beside the new one. Worth learning: the checker at load; a hold that keeps the person standing with you and lets them go back to what they were doing; the window owning its keys. Their trouble, from their own fix notes: people walking off mid-talk, windows closing wrongly, repeats, lines naming things that were not there, three talk systems hiding each other's rows.
- **The rest** keep pools of lines by situation, picked at random, some with a "not the last few" rule. One never plays the last line of any pool; one has a question about water answered with lines about hunger; several have branches nothing reaches. All are mistakes a checker finds.
- **What none of them does:** people passing real knowledge to each other in talk; choices that depend on what the person has actually seen; a conversation remembered as more than a liking number. Those three are this plan.

## 5. How a conversation works

### Starting

- **You start it:** face a survivor and press the Talk key or its on-screen button. You must be close and they must see or hear you. Whether they will talk is their stance toward you (Interaction P2): someone who wants nothing to do with you says so and that is the talk.
- **They stop and face you**, and go back to what they were doing afterwards. A person fleeing, fighting, asleep or badly hurt does not stop.
- **They start it too**, but only with a real reason: they need something, they owe you an answer, they have a warning, they are grieving, they want you gone. They walk up, stop a step away, and say the first line. Not often.
- **The world does not stop.** A zombie close by, a shot, a blow: the talk breaks off there. It is remembered as broken off, and either of you can pick it up ("You were saying, before those things turned up").
- **Who hears.** By the game's own rule a spoken line is read within 30 tiles, further in one room, less through a wall, and in pieces at the edge. So others can listen in, and so can you.
- **Talk draws zombies (Joe, 2026-12-23: "talking and shouting should both draw zombies at different ranges depending on the zombies hearing").** A spoken line is noise: talk carries about 15 tiles, a whisper about 6, a shout 30, and how far that reaches any one zombie depends on its hearing. The same for survivors' lines, to you and to each other. So people keep their voices down when they know zombies are near, whisper, cut it short, or tell you "not here".

### What you can say: gathered, not listed

Each time the window opens, and after each line, the mod gathers what could be said now. A **thread** is one thing to talk about. Each thread says what must be true for it to come up, and how much it presses.

- **What must be true** are plain facts with names, each one answered by the real state of the world: `they.hungry`, `they.wounded`, `you.armed`, `they.home.known`, `promise.overdue`, `first.meeting`, `raining`, `they.lost.someone`, `they.know.water`.
- **How much it presses** puts the list in order. An overdue promise presses more than the weather. A fresh wound presses more than their old job.
- **You see the few that press most**, and a row for the rest by kind (ask, tell, offer, about them, about you). So the list is short, and different every time, because the world is.
- **A thread done is done.** Most can be had once per person, or not again for some days. Ask again and you get a short "I told you" in their own voice, not the same speech.

### A thread

A thread is a small tree, two to five steps deep:

- **Their line** (or yours first, if you opened it).
- **Your picks:** two to four. Often the same thing said three ways (kind, plain, hard), sometimes different things. Where a lie is possible, the lie is a pick, marked as one to you.
- **Their answer**, by who they are and what they think of you.
- **Where it goes next:** deeper, to an end, or over to another thread. They ask things back ("And you? What were you, before?"), and remember the answer.
- **Others near can come in:** a line marked for "someone with them" is said by that person if there is one, and skipped if not.

### What a talk can change

Only through the verbs the rest of the mod already has. A thread cannot reach into anyone's numbers; it can only do one of these, and each is logged once:

| Said | What it does |
| --- | --- |
| A kind word, a thank-you, an apology | A little for you in their memory, and only so much in a day |
| An insult, a threat, a demand | Held against you; feared; answered as a threat is today |
| A promise | Remembered with the day it falls due. Kept: for you. Broken: against you, and brought up |
| Something about yourself | Remembered (a short list per person). If it was a lie, it can be found out by what they later see |
| Asking for something | They weigh it (Interaction P5). A "no" says why |
| Offering: a gift, treatment, a trade | Opens that part of the Interaction module beside the talk |
| Asking them along, asking them in, asking to join | The weighing of Interaction P7 and P9: love, fear, need |
| Telling them where something is, or about danger | Goes into what they know, as hearsay: weaker than seeing |
| Telling them about a person | Goes into what they think of that person, as hearsay (Interaction P10). You can smear someone; it can come back on you |
| Asking where something is | They answer from what they really know, by trust: the truth, something vague, nothing, or a lie. What you learn is yours to act on |
| Asking their name | You know it from then on |
| Leaving well, leaving badly | How the talk ended is remembered for next time |

### Reading them without numbers

- **Stage directions.** A short line in grey above what they say, from their real state: "Keeps the bat between you." "Doesn't look up." "Swallows." "Hasn't stopped scanning the street." This is where their stance, mood, hunger and lying show.
- **Their body says it too** where the game has a move for it: a shrug, a step back, a hand up.
- **Nothing else.** No bar, no word like "Trust: high", no colour code.

### What they remember of talking to you

Kept in their own record, each list short and with a date:

- what they have told you, so they do not tell it again;
- what you told them about yourself, and whether it has since been caught out;
- promises both ways;
- what they asked of you and you of them, still open;
- the last talk: when, how it ended, and a question left hanging;
- how much patience they have left for you today. Pushing someone who has ended a talk costs you.

### An example

One thread, "how are you holding up", with a survivor who has really not eaten for two days and who is wary of you. The same thread, two people.

A terse person:

> *Doesn't take her eyes off your hands.*
> **Her:** Two days. Nothing.
> 1. I've got a tin. It's yours.
> 2. Where have you looked?
> 3. Not my problem.

A talkative, nervous one:

> *Keeps glancing at the door.*
> **Him:** Since Tuesday? I think Tuesday. I stopped counting.
> 1. I've got a tin. It's yours.
> 2. Where have you looked?
> 3. Not my problem.

Pick 1 opens a gift (Interaction P5), and what it is worth to them is their real hunger. Pick 2 leads to the houses they have really searched. Pick 3 is held against you, a little. Ask the first one again an hour later and she says "Told you. Two days." and nothing else. Ask her next week, fed, and this thread is not on the list at all.

## 6. How it stays organic and rarely repeated

Six things together. No single one is enough.

1. **Real things in every line.** Slots are filled from the world: a name, a place they know, the weapon in your hand, what they last ate, how many days. A line whose slot has nothing real to fill it is not said, and its thread is not offered.
2. **A thought is written many ways.** What is said ("I haven't eaten") is kept apart from how it is worded. Each thought has several wordings in each voice.
3. **Voices.** A handful of ways of talking (a start of eight: terse, warm, dry, nervous, blunt, careful, talkative, cold), picked for each person from their personality numbers and their past. On top, each person gets two or three small habits of their own at birth: a phrase they lean on, a thing they keep coming back to.
4. **Mood bends it.** The same person, calm, frightened, grieving or angry, reaches for different wordings and different stage directions. Mood is their real state, not a dice roll.
5. **Memory.** Each person remembers which lines they have said. And you have a memory too: a wording you heard from anyone lately is passed over, so two people do not hand you the same sentence in one afternoon.
6. **The world moves.** What presses changes with the hour, the weather, their needs and what happened, so the same person on two days starts from different places.

**Plain talk and character talk.** Not every line needs eight voices. Giving directions or naming a price is plain talk: a few wordings, with the person's habits wrapped round it. Talking about their dead, their fear, their old life, a joke: that is character talk, written voice by voice. This is what keeps the writing possible at size.

**The house style** (from Joe's own lines): short. Six words is normal, fifteen is long, and a line must fit the game's speech bubble (75 letters). Dry. A little dark. Nobody explains themselves. Nobody sounds like a quest giver.

## 7. What there is to talk about

The first list of thread families. Each is a file of threads; a round of writing fills some of them.

| Family | Threads like | Leans on |
| --- | --- | --- |
| **Meeting** | Hailing a stranger; who are you; are you alone; where are you headed; "put that away"; I mean no harm; keep walking; names | Interaction P2, P4 |
| **Right now** | How are you holding up (hunger, thirst, sleep, wounds, illness: real); what are you doing (their real goal); what happened (what they just lived through) | Living module; built |
| **Light** | Weather; what they miss; strange sights; a meal they remember; animals; songs; "after"; a joke | Nothing: can be written first |
| **Asking** | Water, food, a bed, an empty house, where the dead are thick; have you seen someone; what do you know about them; any news | What they know; Interaction P10 |
| **Telling** | Warning them; telling where things are; telling about a person; telling about yourself | The same |
| **Help** | Asking for food, water, a bandage, treatment; offering them; promising to bring something; what do you need | Interaction P3, P5 |
| **Deals** | Proposing a swap; haggling in words; a deal gone sour | Interaction P6 |
| **Hard talk** | A demand; a threat; a hold-up; backing down; an apology; facing someone over a theft; calling out a lie | Interaction P8 |
| **Together** | Come with me; can I come with you; wait here, stay close, keep watch (asked, not ordered); where next; this isn't working; goodbye | Interaction P7 |
| **Home** | Come and see my place; move in; conditions; who lives here; chores; I'm leaving, and why | Interaction P9 |
| **Before** | Their job (their real profession); where they are from; how they got through the first weeks; who they lost; a secret | Their record; section below |
| **Feelings** | What weighs on them; shaken after a fight; grief, fresh and old; fear; hope; what keeps them going | Interaction P11 |
| **You and them** | What do you think of me (in words, and they may lie); a deed brought up; a promise kept or broken; you've been away | Interaction P3 |
| **Other people** | A friend, a rival, family, someone they cannot stand | Interaction P3, ties |

**From outside (Joe, 2026-12-24; when spawning is built).** Somebody who arrives later from beyond the world's edge has a past outside Knox County: a home town that is not on the map, what they saw on the road in, why they came here. It should feel like people coming in.

**A past for everyone, made from what is real.** Made once, at birth, and saved, so it never changes: the job they really have, a home town from the real map, who they lost (the people they are really tied to, or people gone before you met), how they got through (from their real traits and skills: the hunter kept to the woods), and one thing they do not talk about. It comes out in pieces as they come to care for you; a dishonest person shades it.

## 8. How it is written, and kept right

**Threads are data, not code.** One file per family. A thread names its facts, its lines by thought, its picks, its effects and where it leads. Wordings sit beside it, by voice and mood. Adding a thread never touches the engine.

**How much (Joe, 2026-12-24: "I already promised 20k lines").** At least 20,000 lines of theirs in the eight voices at release, counted by the checker (`lua5.1 tools/talk.lua draft all`), not counting what you say yourself. All three rounds are drafted: 404 threads, 28,663 lines.

**Written in one place, built into two.** The writing is kept in plain files that are easy to read and edit. A small tool turns them into what the game wants: the wordings as entries in the game's own translation file, and a short index of which thought has how many wordings in which voice. The checker runs inside that tool, so a broken thread never reaches the game.

**The checker** runs with the test rig and again when the game loads the files. It refuses:
- a fact no code sets (the fault that hid half of Overhaul's trees);
- a slot nothing can fill;
- a step nothing leads to, or a step with no way out;
- a pick with no answer; an effect that is not one of the verbs;
- a thought with too few wordings for a voice that can reach it;
- a line over the length limit;
- two wordings that are the same (but "No." and other lines of a word or three may answer more than one thing).

**The talk simulator** (the "rarely repeated" test): makes a few dozen people, plays many thousands of talks across a made-up month, and reports the share of repeated lines, the threads never reached, and the longest run with nothing new to say.

**A reading page for Joe.** Before each round ships: a page of the round's threads as they would read in game, in each voice, to skim and mark. Writing is the one part of this mod that cannot be tested by a button.

**Round 1 is drafted (2026-12-24)** in `writing/round1`, 60 threads and about 3,500 lines in the eight voices, all passing the checker (`lua5.1 tools/talk.lua draft`). Nothing in the game reads that folder. Joe has the reading page (`tools/reading-page`, its lines from `lua5.1 tools/talk.lua page`) and marks what sounds wrong. Before it can go in: his marks, D3 (the eight voices), D4 (memory of talk, and the simulator, so repeats are not measured yet), and the facts and slots listed in `T.TO_MAKE` of `tools/talk.lua`.

**Round 3 is drafted (2026-12-24)** in `writing/round3`: 147 threads and about 9,700 lines in the eight voices, all sound (`lua5.1 tools/talk.lua draft round3`). `HOW.md` there is the brief: the tone, the voices, and what every fact and slot means. Nothing in the game reads the folder. Its reading page: `lua5.1 tools/talk.lua page round3` and `tools/reading-page/make3.py`. Before it can go in: Joe's marks, D3, D4, and the things it asks for (`T.ROUND3`): a past for everyone made at birth, the mood of P11, and facts about others nearby. Things the writers missed and D3 should add: that a secret was told, that you have met {friend}, that it was their house first. The talkative voice was calmed in both rounds: one "!" in a line at most.

**Round 2 is drafted (2026-12-24)** in `writing/round2`: 197 threads and about 15,500 lines (help, deals, hard talk, telling, you and them); `HOW.md` there lists its facts, slots and effects. `lua5.1 tools/talk.lua draft all` checks all three rounds against each other. Its page: `tools/reading-page/make2.py`. It leans on trade (P6), promises and lies (D6) and what they remember of you (D4). Facts its writers missed, for D4 and D6: whether you have company, what your news was about, which job you told them, what became of a gift, being cheated in a swap right now, that they once held you up, that you spared them.

**Rounds.** The engine first, with one family. Then writing in rounds, each a commit, each passing the checker and the simulator:

| Round | What | Roughly |
| --- | --- | --- |
| R1 | Meeting, Right now, Light, Asking | 60 threads, 3,000 lines |
| R2 | Help, Deals, Hard talk, Telling, You and them | 150 threads in all, 8,000 lines |
| R3 | Together, Home, Before, Feelings, Other people | 300 threads in all, 16,000 lines |
| Later | Whatever play shows is thin; and each later module's own | No end |

**All three rounds are written before release** (Joe's choice 2, settled): the last round is the talk with the people you travel and live with, and a finished copy cannot leave the people you know best with the least to say.

**Played before release** (choice 14, settled): after the reading page, a few real players talk to survivors and say what sounded wrong. His earlier mod's own notes say most of its talk was written and never played.

For scale: Overhaul had 73 threads and about 370 lines. The largest other mod has about a thousand trees.

## 9. The stages

One commit, one test button and one lesson each, as always. D stages lean on the Interaction stages named.

| # | Stage | You will see | One-press test | Leans on |
| --- | --- | --- | --- | --- |
| D1 | **The frame** | Face a survivor; press the Talk key or its on-screen button. They stop and face you. A window in the game's style with their face in it (the game's own portrait, if it works on a survivor's body; checked here); lines over both heads; it breaks off for danger; they go back to what they were doing | "Talk test" | P1, P2 |
| D2 (built, v0.2.110) | **The engine and the checker** | A handful of real threads, offered only when true, with picks, answers and endings. The checker refusing a broken thread | "Thread test"; checker in the test rig | D1 |
| D3 (built, v0.2.120) | **Voices and mood** | The same thread from three different people reads differently; a frightened person reads differently from a calm one; stage directions | "Voice test" | D2 |
| D4 (built, v0.2.120) | **Memory of talk** | They do not repeat themselves; a talk broken off is picked up; they remember what you told them. The simulator's first run | "Again test"; simulator | D3 |
| D5 (in the game, v0.2.120) | **Round 1 of writing** | Meeting, Right now, Light, Asking: enough to talk to any stranger | Reading page; simulator | D4, P3, P4 |
| D6 (the rules built, v0.2.118; the words come with the rounds) | **Talk that does things** | Promises kept and broken, lies told and caught, asking and offering, the reasons behind every no | "Promise test", "Lie test" | P3, P5, P6 |
| D7 (built, v0.2.119) | **They start it, and others join in** | A survivor walks up with something to say. Someone standing with them adds a line | "Walk-up test" | D6 |
| D8 (in the game, v0.2.120) | **Round 2 of writing** | Help, Deals, Hard talk, Telling, You and them | Reading page; simulator | D6, P5, P6, P8 |
| D9 (built, v0.2.116; three voices until D3) | **Survivors talk to each other** | Two survivors swap a few lines you can read as you pass, and the news in them really passes | "Overhear test" | P10 |
| D10 (in the game, v0.2.120) | **Round 3 of writing** | Together, Home, Before, Feelings, Other people | Reading page; simulator | P7, P9, P11 |
| D11 (built, v0.2.123 to 124; real players still to come) | **Self-test, a long run, fresh eyes and real players** | A "Dialogue self-test"; the simulator over a game month; two helpers who did not write it read for faults and for lines that sound wrong; then a few real players before release | "Dialogue self-test" | all |

**The windows have their own plan:** `ui-plan.md` (Joe, 2026-12-23: "its time to start building UI too"). Its first stage, U1, is this plan's D1, and is the first thing to build: it needs nothing from Interaction.

**The order with Interaction.** P1, P2, P3 first (seeing, sizing up, the memory). Then D1 to D4, the engine, which needs only those. From there the two plans go side by side: each Interaction stage is followed by the writing that speaks for it.

## 10. How often things run

| Thing | How often | Why |
| --- | --- | --- |
| Gathering what can be said | When the window opens, and after each line | Only then does it matter. Threads are indexed by their first fact, so most are never looked at |
| A fact | Asked when a thread needs it; each is a read of something already kept | No timer |
| Picking a wording | Once per line said | An event |
| A line's noise | Once per line said, and skipped when no zombie is within its reach | The rule footsteps already follow; people standing together share one noise |
| The hold that keeps them with you | Refreshed about once a second while the window is open | So that a closed or lost window lets them go by itself |
| A walk-up | Weighed with their other goals, on news only | It is a goal like any other |
| Survivors talking to each other | When two who would talk have been near each other a while; lines drawn only if a player is in earshot | The news passes whether or not anyone is there to read it |
| Loading the writing | The wordings load with the game's own translations, as its radio lines do. A family's threads are read the first time they are needed | The game already carries 13,000 radio lines this way |

Nothing here runs every frame. With no talk open, dialogue costs nothing.

## 11. Hooks for later

Joe: "we can also plan hooks for later stuff", and "this is a framework, modules can change it". Every part below is a named door. A later module of ours, or someone's add-on, adds through it and never edits the engine.

| Door | What goes through it |
| --- | --- |
| **A thread** | New things to talk about, in a new or an existing family |
| **A fact** | A new thing a thread can depend on (`group.at.war`, `caravan.due`, `married`) |
| **An effect** | A new thing a line can do (sign a treaty, hand over a prisoner, set a job) |
| **A slot** | A new real thing a line can name (a group's name, a price, a road) |
| **A voice, a habit** | New ways of talking; a whole pack of them |
| **A wording** | More ways to say what is already there; another language |
| **A reason to walk up** | New things worth coming to you about |
| **A stage direction** | New things that show on a person |
| **A side panel** | Something docked beside the talk window: the trade grid first, later a group's terms |
| **The reply itself** | A module may answer in place of the written line: this is where an AI would plug in, and where typed talk would |
| **A line being said** | Told with the line and the speaker: this is where recorded voices would plug in |
| **Talk at a distance** | The same engine with something other than "standing close" as its start: a radio, a walkie, a shout across a street |

**Kept free for what is coming** (families and facts named now so nothing has to be renamed later):

- **Groups:** who leads, who is in, what a household thinks of you, speaking for a group, being asked to speak to "the one in charge".
- **Politics and diplomacy:** demands, tribute, terms, a truce, a border, an ultimatum, carrying a message between two groups.
- **Trade between groups:** standing deals, prices, a caravan, an embargo.
- **Work at a base:** asking someone to take a job, a complaint about one, a report when it is done.
- **Romance** (slow, as in his earlier mod), **teaching a skill**, **captives and questioning**, **a group's rules and what happens to those who break them**, **burying the dead**.

## 12. Not in this plan

- **An AI that writes replies.** His earlier mod had one. Here the tree is the product; an AI is a possible add-on through the reply door. Joe's choice 1.
- **Typed talk.** The same door.
- **Recorded voices.**
- **Any number, bar or meter for what someone thinks of you.** Settled.
- **The content of groups, politics and trade between groups.** Their doors are in section 11; their threads come with their own plans.

## 13. Joe's choices

Joe, 2026-12-23, asked what would change "if i said i was building a version to release as a finished copy", and said yes to putting the answers in: choices 2, 10, 14 and 16 are settled that way, and 17 in his own words. The rest are open, each with a suggestion; they are his.

| # | The choice | The options | Suggestion, and why |
| --- | --- | --- | --- |
| 1 | An AI, as in Overhaul? | (a) Not in the core; an add-on could plug one in later. (b) Optional in the core | **Settled by Joe, 2026-12-24: (a), not in the core;** a door for an add-on |
| 2 | How big before release? | R1 alone (60 threads) / R1 and R2 (150) / all three (300) | **Settled by Joe, 2026-12-23, for a finished copy: all three, 300 threads.** The last round is the talk with the people you travel and live with |
| 3 | How many voices? | 4 / 8 / 12 | **Settled by Joe, 2026-12-24: 8** |
| 4 | Tone | Overhaul's: short, dry, a little dark, mild swearing, never sexual violence, no shown torture or gore, no children / harsher / cleaner | **Settled by Joe, 2026-12-23, another way:** "Whatever floats the NPC's boat. How they talk is a personality thing, not a mod design thing. You can get anyone from a rough talker to a sweet talker". So there is no one tone: it comes from who they are, and the voices (choice 3) must reach from rough to sweet |
| 5 | Cues in words, as in Overhaul ("Wary of you. Hand near the knife.") | (a) Only as stage directions inside a talk. (b) Also over their head when you look at them. (c) None | **Settled by Joe, 2026-12-23: (a).** And for speech: "Blurbs above their head should only pop up if you arent in a dialogue window with them" |
| 6 | Does the world keep running while you talk? | Yes / it slows / it stops | **Settled by Joe, 2026-12-23: "Player's choice".** It runs on by default; an option stops it while you talk, in single player |
| 7 | Your own lines | (a) Whole sentences, usually three ways (kind, plain, hard). (b) Short labels ("Ask about water") | **Settled by Joe, 2026-12-23: (a)**, whole sentences, as in the drawing |
| 8 | Do they come up and start talking to you? | Yes, with a reason, rarely / never | **Settled by Joe, 2026-12-24: yes, with a reason, rarely** |
| 9 | When they tell you where something is | (a) In words only ("the blue house past the church, north"). (b) Words, and a mark on your map if you carry one | **Settled by Joe, 2026-12-24: (b), words and a map mark**, if the game's map lets a mod add one (checked in D6) |
| 10 | A face in the window | The game's own 3D portrait of them / none | **Settled by Joe, 2026-12-23, for a finished copy: yes,** if the game's portrait works on a survivor's body (checked in D1). It tells you who is speaking when three people stand together |
| 11 | Survivors talking to each other | (a) Real: news passes, and you can overhear. (b) For show | **Settled by Joe, 2026-12-24: (a), real** |
| 12 | Their past | (a) Made from their real record at birth, saved, told in pieces. (b) Written characters | **Settled by Joe, 2026-12-24: (a), from their real record.** And his word the same day, for when spawning is dealt with: people who come in after the game has started, from beyond the edge of the world, get "histories for people outside of knox county. to give the feel of immigration". So where somebody is from can be a place off the map |
| 13 | Other languages | Built so the lines can be translated / English only | **Settled by Joe, 2026-12-24: built for it** |
| 14 | Who checks the writing | A reading page per round / shipped and judged in game / real players too | **Settled by Joe, 2026-12-23, for a finished copy: the reading page each round, and a few real players before release** |
| 15 | Can a lie be one of your picks? | Yes, marked as a lie to you / no | **Settled by Joe, 2026-12-24: yes, marked as a lie to you** |
| 16 | The repeat target | Over a week, 1 line in 50 / over a month, 1 in 100 | **Settled by Joe, 2026-12-23, for a finished copy: over a game month, under 1 line in 100.** If the simulator shows that eight voices cannot reach it, the answer is more wordings per thought before more voices |
| 17 | Does talking draw zombies? | No, only a shout / yes | **Settled by Joe, 2026-12-23:** "talking and shouting should both draw zombies at different ranges depending on the zombies hearing". Talk 15 tiles (the game's own unused figure), a whisper 6, a shout 30, each scaled by the zombie's hearing through the game's own noise call. The ranges are a start, his to change |

## 14. Handover: for whoever builds this

Read `CLAUDE.md`, `interaction-plan.md`, and `living-plan.md` section 6 first. Then:

- **Build the checker before the second thread.** Every dead branch in every mod that was read would have been caught by one.
- **One talk system.** Never a second beside it. Old talk code is removed, not kept "for now".
- **A thread may only use the verbs in section 5.** If a thread needs something new, it is a new effect with a name and a test, not a line of code in a data file.
- **Nothing happens on a matched word.** Every effect belongs to a line the player chose or the person said.
- **The hold comes first** (D1): they stay, they are released by themselves if the window is lost, they go back to what they were doing, and one rule says what breaks a talk.
- **Lines travel as an id and their real things**, never as finished text, so that another player's game can word them in its own language.
- **Joe's earlier mod** has his own lines and themes: `C:\Users\josep\Zomboid\Workshop\ALifeChatPlus`. His writing is the model for tone. Its code was written round another mod's people and does not carry over.
- **Other mods' lines are never copied**, in any form.

## Notes: Joe on how talking feels (2026-12-24)

His words: "Talking seems unnatural, meaning there's no continuation to the chat. Seems like you can talk to them about unlimited number of times."

What the build does (v0.2.124), counted:

- 354 of the 423 conversations are two of their lines deep, 13 are one, 56 are three or more. After that you are back at the list of topics, and the next topic has nothing to do with the last.
- They have had enough after about nine topics a day (`Manner.PATIENCE`, more for friends, fewer for loners), and that ends the talk. But you can open it again at once, and anything that presses hard is always heard.

What mends it, in this order. **Joe, the same day: "Do all three for the talking."** Built in v0.3.0 (`HN_Flow.lua`; how to write it: `writing/FLOW.md`):

1. **One thing leads to the next.** The topics offered after an answer are the ones that belong to it, and they ask you something back or carry on by themselves. Code only: a thread names what it leads to.
2. **A talk winds down.** After a few topics, by person and mood, they round it off with a reason of their own. After that small talk is done for some hours; what is urgent (a wound, a swap, a promise, danger) is still heard.
3. **Longer conversations.** The two-line ones that matter most (their past, the people they lost, feelings, home) go three to five deep, in eight voices.

### When they stay and when they go (Joe, 2026-12-24; built in v0.3.0)

His words: "I want NPCs to have natural autonomy over when conversations begin and end. They shouldn't feel obligated to stand around talking to the player indefinitely. If they have something more important to do, need to eat, are tired, have somewhere to be, or simply aren't interested in continuing, they should naturally find a way to end the conversation and return to their activities. Conversely, if they're enjoying the conversation or have something they want to discuss, they should be able to stick around longer. I want this to emerge from their needs, priorities, personality, current activities, and relationship with the player, not arbitrary conversation timers. Essentially, NPCs should behave like people who have their own lives, not NPCs waiting for the player to interact with them. They can also start conversations with you, and you can do the same with them."

So: no counter and no cooldown. Talking to you has a score on the scale of their goals (`HN_Flow.lua`, header), and `HN_WalkUp.lua` lost its "one person every four hours" for the same sum. Point 2 above ("a few topics, then some hours") is replaced by this.

## Survivors' own conversations develop by themselves (built, v0.3.1; Joe, 2026-12-24)

His words: "Imagine Human Nature NPCs: Two survivors start talking about food. One mentions they haven't eaten properly in days. The other remembers seeing someone hoarding canned goods. They start discussing who might have supplies. One gets uncomfortable because they're friends with that person. The conversation shifts into trust, loyalty, and group politics. Nobody needed to trigger a special scripted encounter. The conversation developed naturally."

Before (`HN_Chat.lua`): one thing said, one reply. What it took (`HN_Gab.lua`; not yet: you stepping into it with a word of your own, "a place that is not safe any more"):

1. **A conversation is a chain of beats, not a pair of lines.** Each beat is one thing one of them can say, with what must be true for it (of the speaker, of the other, of a third) and which beats it can lead to. After every line the other picks the beat that fits them best: who they are and what they know decides where it goes. No beat knows the whole conversation. It ends as a talk with you does: when they have run out, or somebody walks away from it.
2. **They must have seen it.** "Somebody hoarding canned goods" is only said by one who saw it: a new memory of what others were seen carrying, storing or eating (`Meet`, from sight only, wearing off with days).
3. **It touches the one they talk about.** Friend, kin, rival or stranger to each of the two: that is where it turns uncomfortable, and into loyalty.
4. **It leaves something behind.** The one who defended a friend is trusted less or more by the other; the friend may be warned; the hungry one goes and asks, or, by nature, takes. All through what is there already (bonds, tales, Give, Feud).
5. **Written in eight voices**, short, and readable over their heads as you stand near; you can step in (`chime`).

The first chains: food and who has it; somebody who can't be trusted; a place that is not safe any more; somebody who died; whether to stay together.
