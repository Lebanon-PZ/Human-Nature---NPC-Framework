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
