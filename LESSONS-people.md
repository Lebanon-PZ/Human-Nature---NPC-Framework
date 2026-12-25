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

**Is that really him?** The game makes a new zombie out of the corpse. We looked into the game's own code and found that it copies a corpse's notes onto the zombie. So we pin a note to the body: `corpse:getModData().HNTurned = id`. But the game also uses old zombies again without taking the notes off. A stranger could walk about with Ben's note on. So the clothes have to match, too. One clue can be wrong. Two rarely are.

**What went wrong.**
- We first made a friend who could not strike "not know" that the zombie was after them. Two old checks failed at once, and they were right: the same answer also tells people when to run. She would have stood still and been eaten. Now she knows, she backs off, she can push him away. She just cannot swing.
- One check failed because she had moved out before he could leave in the night. Nothing was broken. The people had done something sensible that we had not thought of, and the check was wrong.

**Try it.** In `HN_Bitten.lua` set `Bitten.TELL = 40`. Now nobody admits to a bite, and you find out when it shows.
