# Groups near you, stage 1: where it stands

Branch `night/groups-near`, folder `C:\Users\josep\Zomboid\hn-night\groups-near`, cut from the joined build (v0.3.30). Local commits only. The plan is `groups-near-plan.md`.

## What a player now sees

- People from a group you have had to do with walk up your road, stop before your house and call. The one who speaks comes to you: "Got a minute?" Press Talk.
- They ask for food, water or bandages; bring things to trade; bring a gift; pay back a debt; warn you; make a demand (two or three, armed); or offer peace. You answer, and it is remembered.
- A demand you refuse can turn into a fight there and then, or they come back another day.
- A raid comes on foot. They gather, go for whoever of the house is nearest, you too. One in three of them out of it: they run. Nobody of the house left standing: they go to your food store and carry off what they can.
- If you were out: one of yours tells you who came, or there is a note at the door, or food is missing from the store.
- Talk to anybody of another group: "I want a word with your people". Ask for help, warn them, offer peace. Giving them things pays off what you owe.
- The period key opens "People you know".

## Checked

- Desk: 521 checks, all green; every other desk suite green.
- Broken on purpose 36 ways: 35 noticed, 1 changes nothing a player could see.
- Two readers who did not write it: 22 faults, all mended, each with a check.
- In the game (self-run, 2026-12-25, no errors from the mod):
  - **Caller test: pass.** One came up to you in 20 s and asked for food; two with a demand in 42 s, and paying settled it; with you out, a note was left at the door and found.
  - **Raid test: pass, twice.** Three with bats came at you 16 to 18 s after setting out, knocked you over within 2 s, let you lie, and had the house.
  - **Their-door test: pass.** You asked friends for food and got 2 things.
  - The first run found two faults the desk could not: callers never set out (their errand had the same name as something else they do), and raiders let you lie and came at you again by turns. Both fixed, each with a check.
- Not tried in the game: taking from your food store; one of yours telling you who came; raiders while you are far away.

## Needs your eyes

1. Callers walking up and stopping before the house: natural, or do they bunch up or stand in the wrong place?
2. The talk at the door: do the lines fit what happens? `writing/groups.txt`.
3. A raid: frightening, or silly? In the test they knocked you over within two seconds, and that was the end of it. Too quick?
4. The window (period key): readable? Is the wording right?
5. The note at the door: do you notice it?

## Choices only you can make

1. **Raids while you are out.** Now: yes, food goes missing. Too harsh?
2. **Callers wake you** when you sleep. Keep?
3. **Can a raid kill you?** Now: no, they stop when you are on the ground. Stage 3 is where that would change.
4. **How often they come.** Now at most every two days for each group.
5. **The key** for the window: period. Another?
6. **Sending your own people** to another group is not in stage 1 (it is planned with recruiting). Wanted sooner?

## Not done

- Sending your own people from the window.
- Taking from your food store in person is built, but only tried on the desk.
- Other survivors do not come to each other's doors in person near you: only to yours.
- A controller has no button for the window yet.
- For whoever joins this: when the game starts, the log shows about ten lines "talk: groups...: nothing says whether ..." and then reads the talk again, which mends it. Two `require` lines in `HN_Runtime.lua` before `Thread.load()` (HN_Visit, HN_Parley) would stop the noise; they are left out because they change which files the older desk checks load.
