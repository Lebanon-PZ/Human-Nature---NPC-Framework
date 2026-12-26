# Lessons from people who matter to each other (2026-12-25)

In a file of their own so the branches of the day do not clash. They belong at the end of LESSONS.md.

## People 1. Missing somebody, without looking it up

**What we built.** Somebody who lives or travels with others and does not come home is missed. The others worry, ask about them, go and look, find them, or stop waiting. A friend's body is known when they come upon it.

**The computer knows. They don't.** Our list of people has everybody who is alive, so "is Ben dead?" is one line of code. That line would ruin it. Ann may only work with what she had: when she last saw him, and where he said he was going. So that is what each person keeps, once an hour while they are together:

```lua
w.n, w.f, w.at, w.x, w.y = name(o), tostring(o.first), now, rec.x, rec.y
```

The name is copied on purpose. The dead are taken off the list, and a name you can only look up is a name you lose when you need it.

**A check for cheating.** Two women wait for two men. One man is dead, the other is only away. The check asks that both women are worried by exactly the same amount, down to a thousandth. If anybody ever makes the worry peek at the truth, that check fails.

**Worry is a sum, not a clock.** Hours late, times who she is, plus a night gone by, less for somebody who is always off somewhere. Nothing says "after 12 hours". That is why a careful person worries at nine hours and an easy-going one at eleven.

**What went wrong.**
- In the checks the world was so young that "a hundred hours ago" came out below zero, and `math.max(w.back or 0, w.at)` took the 0. In the game the clock never goes below zero, but a wrong check is as bad as no check: the mistake we planted there was not noticed until the clock was put right.
- The test page wrote into a table that was not there yet. `r.pe = r.pe or {}` is the cure: make the drawer before you put something in it.

**Try it.** In `HN_Missed.lua` set `Missed.GRACE = 0`, and everybody starts to fret the minute somebody is late.

## People 2. A bite, and four opinions

**What we built.** Somebody who is bitten tells the others, or hides it. Those who know do not agree: one sits with them, one keeps away, one wants them out, one gets ready. Later the bitten one may say goodbye, ask you for a promise, or slip off in the night and leave a note. And a friend who gets up again is known by face.

**An opinion is the biggest of four numbers.** Everybody gets a score for each way of seeing it, made from who they are and what the two have been through. The highest wins:

```lua
stay = 6 + love * 0.9 + (pe(o, "kindness") - 50) * 0.35 + (pe(o, "loyalty") - 50) * 0.35,
```

Nobody wrote "Ann is the kind one". Give somebody the same past and the same nature, and they will think the same. We also keep how far ahead the winner was. A person who only just wants somebody gone grumbles. One who is sure of it packs a bag.

**Is that really him?** The game makes a new zombie out of the corpse. We looked into the game's own code and found that it copies a corpse's notes onto the zombie, and saves them with it. So we pin a note to the body: `corpse:getModData().HNTurned = id`. Whoever carries the note is Ben.

**What went wrong.**
- We did not trust the note at first. The game uses old zombies again, and it looked as if it left the notes on, so the clothes had to match as well. That was wrong twice. We had read only the first half of a long list: further down, the game does wipe the note. And the number of the clothes is not saved at all. After a save and a load every turned friend would have been a stranger. A second pair of eyes found it. Read to the end before you say "never".
- We first made a friend who could not strike "not know" that the zombie was after them. Two old checks failed at once, and they were right: the same answer also tells people when to run. She would have stood still and been eaten. Now she knows, she backs off, she can push him away. She just cannot swing.
- One check failed because she had moved out before he could leave in the night. Nothing was broken. The people had done something sensible that we had not thought of, and the check was wrong.

**Try it.** In `HN_Bitten.lua` set `Bitten.TELL = 40`. Now nobody admits to a bite, and you find out when it shows.

## People 3. A true answer to "Heard any news?"

**What we built.** Ask somebody for the news and they tell you what they really know, one thing at a time. Ask how they know, and they say whether they saw it, who told them, or that it was on the radio. It goes on your map. Go there, come back, and tell them if it was so.

**It was nearly there already.** Everybody carries a short list of what they saw and heard (`rec.news`), and the radio had fifty lines for saying it. The question just always got the answer "none". So we wrote no new news. We joined two things that had never met.

**Copy before you change.** News grows as people pass it on. "Some of the dead" becomes "many". That change belongs to what is *said*, not to what the teller *knows*. In Lua a table is not a thing you hold, it is the way to a thing. Write `p = top[i]` and change `p`, and you have changed their memory. So:

```lua
local p = {}
for k, v in pairs(top[i]) do p[k] = v end
News.bend(p, rec)
```

Now `p` is a paper copy, and we can scribble on it.

**What went wrong.** "I saw it myself. yesterday." A word that comes out of a list has a small first letter, so it can't start a sentence. We moved it: "I saw it myself, yesterday."

**Try it.** In `HN_Heard.lua` make `Heard.PRIVATE = {}`. Now strangers tell you where everybody lives.

## People 4. Two readers, twenty-four faults

**What we did.** Every check was green. Then two helpers who had not written a line of it read the code and looked only for what a player would trip over. They found twenty-four things. All of them were real.

**The worst was the most ordinary.** Take Beth along for a week, and Ann at home mourns her. Beth, walking next to you, frets about Ann. Our checks had a man who went for food and did not come back. None had somebody who simply went with you.

**Which of the two went away?** To the sums, being apart looks the same from both ends. The cure is one more thing to remember: where *I* was when we last had each other.

```lua
if HN.dist2(rec.x, rec.y, w.hx, w.hy) > Missed.NEAR * Missed.NEAR then w.mine, w.v = true, 0 return end
```

If I am somewhere else, I am the one who left, and I have no right to be worried yet.

**What we take from it.** Check the plain days first: a trip together, a night's sleep, a save and a load. The dramatic things we remember by ourselves.

**Try it.** Think of one ordinary thing you do in every game, and ask what each part of the mod makes of it.

## People 5. A slow scan, a street name, and your own bite

**What we built.** The radio's scan now takes nearly three minutes for the whole dial. Places have proper names. And when a zombie bites *you*, your people have something to say about it.

**Slow is easy. No way round it is the work.** The old scan heard a voice on any channel, wherever the needle was. Making the needle slower would have changed nothing. Now the set really sits on the channel the needle shows, and the first step waits like all the others:

```lua
RU.needle, RU.scanAt = s.d:getChannel(), HN.now() + RU.SCAN_MS
```

Without that, pressing Stop and Scan over and over would have been a fast scan. We tested by trying to cheat: press it four times, spin the wheel, pause the game.

**The game had the street names all along.** The obvious way, reading the map's file, only works in debug mode, so it would have worked for us and for no player. But the game's own street editor can be used from Lua, and it hands out every name and every point. Always ask: does this work for somebody who is not a developer?

**Which street are you on?** For every piece of street, find the nearest point on that piece. Slide along from one end to the other and stop where you are closest:

```lua
t = math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / len))
```

`t` is how far along: 0 is one end, 1 the other. The `min` and `max` keep it from running off the end.

**One question, asked of two kinds of people.** We already had "what does Ann make of Ben's bite?". For your bite we took the sum out of that function and gave it a number instead of a person. The same sum now answers for both, so the two can never drift apart.

**What went wrong.** The one-press test had the careful friend start 2.83 tiles away, and people step back when nearer than 2.8. He stood there, quite rightly, and the test said FAIL. Diagonal steps are longer than straight ones.

**Twelve more, from a reader who had not written it.** The best ones were about talk that was already there. Survivors had long been asking "Is that a bite?", and the answers knew nothing of the new feature, so lying was free. When you add something new, look for the old things that touch the same matter. Another: the scan now really moves your set, and your friends beside you follow your set, so they would have ended up on some odd channel. A change that is right by itself can still pull on a string you forgot was tied to it.

**The first run in the game said FAIL twice, and nothing was broken.** The run had made us invisible, and nobody walks up to somebody they can't see. Now those tests say "turn Invisible off first" instead of blaming the feature.

**Try it.** In `HN_RadioUI.lua` set `RU.SCAN_MS = 1000`, and see if a scan feels too long.
