# People who matter to each other

2026-12-25, branch `night/people`, cut from `night/hub` (v0.3.40). Joe said "All eight" to the list of what to bring from his older mod; three of them are here. His aim: The Walking Dead. **All three are built (2026-12-25), desk-checked, and still to be tried in the game: MORNING-people.md says what and how.**

| | Piece | What you notice |
|---|---|---|
| 1 | **Missed** (`HN_Missed`) | Somebody who does not come home is asked about, waited for, looked for, and mourned when it is sure. A friend's body is known when it is seen |
| 2 | **Bitten and turned** (`HN_Bitten`, `HN_Turned`) | A bite is hidden or told, by who they are and whom they trust. The others are not of one mind. A friend who gets up again is known by face, and who puts them down matters |
| 3 | **Real news** (`HN_Heard`) | "Heard any news?" gets a true answer: what that person saw or was told. It can be old, or wrong |

## Rules that hold for all three

- They know only what they saw, heard or were told. No list of the truth is ever read to decide what somebody says.
- No numbers shown, no box that stops the game, no timer the player sees. **Nobody decides for the player**, and nothing is asked of you twice in a day.
- Weighed by nature, with `HN_Grey`. No choice hangs on one fixed number.
- New files that hook in from outside, as `HN_Air` does with `Folk.died`. Not touched: `HN_Bury`, `HN_Cull`, `HN_Pyre` (another chat), groups near you, trade values, driving.
- Words in `writing/people.txt`, new thoughts in three voices, at most 75 letters. Then `lua5.1 tools/talk.lua`. Slots, facts and effects must be `Thread.slots["x"] = ` lines in a file listed in `T.ENGINE`.
- Plain data only in the save, every list with an end.

## Seen by the player, or not done

A rule for every chat (passed on by the coordinating chat, 2026-12-25): a feature is done only when a player can see it working: people say it, the world shows it, or the screen shows it. Each report says how. The UI chat builds the shared screens and a proof page; no screen of our own here.

| Piece | People say it | The world shows it |
|---|---|---|
| Missed | "Has anybody seen Jorge?", at home and to you | Somebody sets out to look; somebody stops at a friend's body |
| Bitten and turned | They tell you, or lie; the others talk about it | They keep apart, nurse, or leave; they hold back before a face they know |
| Real news | The answer itself | A mark on your map |

## 1. Missed

**Who misses whom.** Those they live or travel with (`Party.kin`), and close friends (as in `Folk.died`).

**What they keep:** `rec.with[id] = { n = name, f = first name, at, x, y, tx, ty, why }`: when and where they last had each other near, and where that one said they were going (a trip of `HN_Travel`: `rec.tv`, or a house: `rec.pp`). Written once a game hour while together. The name is copied: the dead are no longer on the list of people. At most 12.

**Overdue.** Late is not a number of hours but how worried: hours since, less what the trip would take, more for the close, the cautious, a night gone by, bad news of that way. Somebody who often goes off is worried about less.

| Step | What happens |
|---|---|
| Worried | It comes up at home ("Has anybody seen Jorge?"), and to you if you live or travel with them, or they trust you (`WalkUp` by a thread with `raise`) |
| Asking | They ask whoever they meet (`Chat.topics`), and on the radio (`Air` has its own way for those with a set: `rec.missing`. One of the two at a time, never both). Somebody who saw them, or has the news, says so (`News.hear`) |
| Looking | Those who care most go and look, along the way that one took: `Travel.reasonHook`, why "look". They come back with what they found, or with nothing |
| Sure | They see the body, are told by somebody they believe, or the one comes home. Or it has been so long that they stop waiting, each in their own time; then it is mourned as a loss without a grave |

**You** can say: I'll keep my eyes open (no promise of `Word`: nothing is held against you), I saw them (where: only if you did), they are dead (true or not: `Word.caught` when that one walks in alive), I don't know.

**Known by face.** `Store.houses("fallen")`: `{ id, n, x, y, z, at }` for everybody of ours who dies with a body or whose `HN_Trace` body is made real; at most 60, gone after 20 days or when buried. A survivor who comes within 7 tiles on the same floor with a clear line, and knew them: stops, says a word, knows from then on (`Folk.learns`, with "saw it" off), their waiting ends. You: the name shows if you knew it, as `HN_NameTag` does for the living. Then it is `HN_Bury`'s: it asks who knows of the death.

**Comes home after all:** gladness, a word, a little closer to each other; news of a death that was wrong is dropped (`News.alive`).

Rate: once a game hour for each survivor who has somebody (a compare or two for each of those). A look for known bodies: every 3 s, one compare while nobody lies near.

## 2. Bitten and turned

**What is there:** the bite, the infection and its time (`rec.inf`), the sickness, dying and getting up (`RT.onCorpse`), a talk about it (`feelings.bite`), hands-off medical care.

**The bitten one knows** a bite; a scratch or cut leaves them unsure until they are sick. Told, or hidden: honesty, trust in that person, fear of being sent away, who else is there to protect. First the closest one, alone. Kept: `rec.bite = { at, sure, told = { [id or your key] = game minute } }`.

**How others find out:** told; seeing to the wound; seeing it happen; the sickness when it shows (they suspect, and may ask). Being lied to about it weighs, for some more than the bite.

**The others are not of one mind.** Each has a view: stay by them, keep them apart, want them gone, want it over before they turn. From closeness, kindness, caution, nerve, what they have lost already. They tell each other (`Chat.topics`) and you, and hold it for or against each other. What follows is small and real: somebody nurses them, somebody sleeps elsewhere, somebody will not travel with them. No vote, no order.

**The bitten one** may say goodbye to the closest, give away what they carry, go off by themselves at night so that nobody has to do it, or ask you to make sure they do not get up. That is asked in words, once, and any answer is accepted. Nobody hurts themselves.

**Turned.** `Store.houses("turned")`: `{ id, n, o = outfit number, at, by = who was close }`, written when the corpse is set to rise (`RT.risen`) and when `HN_Trace` makes a walker. The zombie is known by its outfit number (as `HN_Left` does it: check `getPersistentOutfitID` in the jar, and that it is the same after rising).
- Seen by somebody who knew them: a shock, a word, the name; the close ones hold back and will not strike first; the hard ones do it so that others need not.
- Put down (`OnZombieDead`, `getAttackedBy`): whoever did it, you too. Those who loved them thank or cannot look at you, by nature, by whether it was asked for, and by whether they saw it. The waiting ends.
- You: whose face it is, if you knew the name.

Rate: on a bite, then once a game hour for those who know. The turned: every 2 s one compare while there is none; else one table read for each zombie near somebody (the shared list of `Flee.zombies`).

## 3. Real news

`asking.news` ("Heard any news?") always says no today. Then: the pieces of `HN_News` that person has, best first (`News.top`), told by how far they trust you; what is private (who is hurt, who lives where) only to friends. Told in the words the radio uses (`Air.NEWS`), with how they know it: seen, told by somebody, heard on the air, and how old. Bent a little by the teller, as always (`News.bend` on a copy). On your map as they gave it. Asked again: the next piece, then "that's all I know", once a day. Nothing known: they say so, as now.
- You can tell what you know back: the dead, water, food (there already), and that somebody is dead or alive, if you saw it.
- Afterwards it may turn out wrong: what you say when you come back is kept (`News.wrong`).

Rate: on a click.

## Order of work

1. This plan. 2. Missed. 3. Bitten and turned. 4. Real news. After each: checks in `tests/test_people.lua` (its own file; it takes the made-up world of `tests/test_bootstrap1.lua` up to "1. Load and spawn", as `tests/test_radio.lua` does), each broken on purpose with `tools/mutate.sh`, a lesson in `LESSONS-people.md`, a local commit, a short report. Two readers who did not write it, at the end. Game tests only when the game is free and Joe is not playing: a page "People who matter" added from outside, as `HN_RadioTest.lua` does.

## Read before starting

`HN_Air.lua` from "The dead man's walkie" on (`Air.wonders`, `Air.miss`, `Air.found`), `HN_World.lua` (`World.died`, `Folk.hears`), `HN_News.lua` (its head), `HN_Trace.lua` (`makeBody`), `HN_Travel.lua` (`reasons`, `start`, `there`), `HN_Runtime.lua` 690 to 800, `HN_Folk.lua`, `HN_WalkUp.lua`, `HN_Chat.lua` (topics), `writing/round3/feelings.txt` thread bite, `writing/round1/asking.txt` thread news, and on `night/land-and-graves` the head of `HN_Bury.lua`.

Learned the hard way: `Sense.onSee` keeps its own copy of `Meet.seesYou`; `tests/test_bootstrap1.lua` has a list of modules to load afresh, add new ones there; job and hour-queue counts in it change with every new job; make the pretend game as rude as the real one.
