# Squads: the night of 2026-12-25

Branch `night/squads`, folder `C:\Users\josep\Zomboid\HumanNature-squads`. Local commits only, nothing pushed, version number not touched. **None of it has run in the game yet.** Everything below was tried on the desk only.

## Done
- **T6, fighting on the move.** They back off in turns instead of scattering; somebody on the ground is helped first and pulled up; a place to meet if you get split up; a brave and kind one may draw the zombies off.
- **T7, against people.** Cover, stepping out to shoot, keeping away from a bat with a gun, not running at a gun, two at a time with bats, going round the side, losing heart. Also when they fight you.
- **T8, reading the other side.** Six things: somebody going round, closing in, a rush, being pinned, shots from nowhere, an ambush.

On the desk, with and without: against 9 to 12 zombies a group ended up about 8 to 10 tiles from its middle instead of 20 to 30, with fewer wounds. In gunfights people were in a gun's sight 47 percent of the time instead of 80, and 53 shots hit instead of 74.

**Reviewed:** two pairs of fresh eyes who did not write it found eighteen faults a player would have met. All are mended, each with a check that catches it.

## Not done
- **T9, several squads:** not begun, on purpose. Eighteen faults in code that has not run in the game yet: that is not solid enough to build on. It comes after the game tests.
- T7: ambush, surround, a leader calling everybody off at once, bringing zombies down on people (that one is Joe's call).
- T8: being lured into a chase, night raids.
- When you are on the ground your friends come and fight for you, but they can't pull you up as they do each other. The first commit message sounds as if they could.
- Known and left: with you running far off, the one who draws zombies away may go out of the loaded ground, and then gets no thanks for it.

## Game tests wanted (Routes page), in this order
1. Hold test, Shape test, Feud test, Shoot-me test, Duel test: old ones, to see that nothing broke.
2. Back-off test. 3. Get-up test. 4. Meeting-place test. 5. Draw-off test (Invisible off for these).
6. Firefight test (in a town). 7. Gang-up test. 8. Going-round test (in a town).
9. The Stress test, for the cost.

If one stage fails it can be switched off by itself at the top of its file: `Back.ON`, `Rally.ON`, `Lure.ON`, `Skirmish.ON`, `Cover.ON`, `Read.ON`.

Least sure of in the game: zombies turning to the one who draws them off, the pull to somebody's feet, the last step to a spot behind a wall, and what the game says a parked car covers.

## For human eyes
- Does backing off look like people covering each other, or like a dance?
- Behind a wall: do they stand close enough to it, and does stepping out look right?
- Four with bats round one: do they look dangerous or silly?
- Is there too much shouting?

## Picks I made (easy to change, numbers at the top of each file)
- They back off from about as many zombies as they can stand; over two and a half times that, everybody runs.
- You stand and fight with a zombie on you, and together it can be done: they stay and help. Otherwise, when you stay behind, they wait about 14 tiles off and call you, for nine seconds.
- A place to meet: a new one every 45 tiles; they wait five hours there.
- Nobody can be told to draw zombies off: the wheel is full, and it is Joe's.
- A car stops half the shots; a window is no cover.

## For Merge and Test
- Shared files touched: HN_Ask, HN_Stand, HN_Walk, HN_Turns, HN_Order, HN_Chase, HN_Goals, HN_Sound, HN_Gun, HN_Feud, HN_Defend, HN_Runtime, HN_TestWindow, `tools/talk.lua` (one word), and the two older test files.
- HN_TalkData.lua and IG_UI.json are made by a tool. Don't merge them by hand: run `lua5.1 tools/talk.lua`.
- The button count in `tests/test_testwindow.lua` is 164 here.
- `python tools/make_upper_clips.py` once in a new folder, or one check fails (files that are not in git).
- The four new lessons have no numbers yet.
- Tests: `lua5.1 tests/test_squads.lua`, or with a section name.
