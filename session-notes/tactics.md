# Tactics: handover

**START HERE. State at v0.3.2, 2026-12-24: T1 (two together) is built. T2 (a squad moves: line, wedge, ring) is next.** The design is `tactics-plan.md`; its section 3 says what Interaction had already built and how that differs from the plan, section 11 has T1 as built.

- **Where things are:** `HN_Party` who goes with whom, the steps of whoever is followed, the goal "company"; `HN_Pace` how fast each goes, calling out, waiting, looking round; `HN_Turns` one at a time through a door, for everybody. A walk that has to stand still for a while goes through `Walk.holdHook` (nobody takes it for being stuck, and it goes on by itself). Never `Walk.halt` for that: it throws the goal away.
- **Tests in game:** "Walk-together test" (Routes page, near a building with a front door that is not locked; Invisible may be on). "Together test" (Company page) is the same with you in front. In a self-run: `hour:11 clear pair`.
- **The harness:** section 146.
- **For T2:** `Party.place` gives a spot so far back along the steps; a shape needs a spot beside the way they are heading. The test window's pages are full (14 tabs, the Company page at its longest): a page for groups means taking another one away.
- **Joe's calls** in section 12 of the plan are all still open. T1 needed none. T2 needs none either; T3 needs 6 and 7.
- **One pass is not enough:** run the Walk-together test three times in a row; the wait where both stood still came up in one run of five. The game in front of a self-run pauses when somebody touches it: if `console.txt` has not changed for a minute, that is why.
- **Scratch files:** a helper agent shares the scratch folder and may write over a script of the same name: give yours their own names, and look at what a run printed before believing it ran.
- **What went wrong and would again:** two right parts that had never met (a friend's shout was heard as a stranger's noise); a distance that forgot the third in the file has their place further back; parted friends with weapons are strangers to each other at once, and spoil a test by keeping clear.
