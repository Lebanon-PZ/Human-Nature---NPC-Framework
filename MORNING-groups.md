# Morning list: Groups (night of 2026-12-25)

Branch `night/groups`, in its own folder: `C:\Users\josep\Zomboid\hn-night\groups`. Nothing pushed. Nothing was run in the game: desk checks only, as ordered. The orders came through the coordinating chat.

## What is done

| | What | Where |
| --- | --- | --- |
| Plan | What a group is, what it owns, how groups come to like, fear or hate each other, the stages | `groups-plan.md` |
| G1 | Survivors who live or travel together are a group. Nobody is put in one. Whoever the others trust or fear most speaks for them. You and yours are one more group | `HN_Group.lua` |
| G2 | **Stores.** One list a group, of real things. Far away they put by and take out. Near you it is real things in their cupboard. A shopping list for the builder | `HN_Commons.lua` |
| G3 | A group remembers what was done to its people, and why, once the one it happened to is back among them. "You are one of them" | `HN_Group.lua` |
| G4 | Diplomacy as real trips: asking, debts, gifts, warnings, promises, truces | `HN_Envoy.lua` |
| G5 | Trade: carriers with real goods, a price that comes out of what each side needs, regulars, shutting out | `HN_Barter.lua` |
| G6 | Quarrels: warning, demand, raid, in that order. Each member decides whether to go. The fight far away, real wounds. Truce, leaving, friends. People get tired of it | `HN_War.lua` |
| G7 | A Groups self-test for the game | `HN_GroupCheck.lua` |

Checks: `tests/test_groups.lua`, all green. Each rule was also broken on purpose once to see the check catch it (about 90 of those). A made-up month of six households ran clean: nothing failed, nothing was ever in two places, the save holds plain data only.

**For the base builder** (the reason stores came first): `Commons.count(gid, types)`, `Commons.use(gid, types, n)`, `Commons.put(gid, entry)`, `Commons.ask(gid, key, types, n, why)`. Ask for six planks and the group's people bring planks home from the houses they go through.

## What is not done, or did not work

- **Nothing you can see yet.** All of it happens far away, or in what people think of each other. No envoy walks up to you, no raid is played out, no words are said. Those need the writing, a window and the Squads work, and a game test each.
- **Near you, only two things change:** a survivor who belongs to a group thinks of you by what their group remembers of you and yours, and values things in a swap by what their group is short of or has asked for.
- **In person, nobody puts weapons, bandages or planks in the cupboard, or fetches them out.** Far away they do. In person only food works, as before. That is a new walking job and needs the game.
- **One old check fails in this folder:** the upper-body clips are not kept in git, so a fresh copy has none (`python tools/make_upper_clips.py` makes them). Not mine, and it passes in the main folder.
- Friends of a robbed group do not cool towards the robbers yet. Truces have no terms. No radio. No names on the map.

## Picks I made (yours to change)

Each is one number or one switch at the top of its file.

1. **A group is two or more.** Your earlier mod assumed three to eight.
2. **No kinds of group** (no traders, raiders, faithful). What a group does comes only from who is in it and what happened to it.
3. **No leader by rank.** A "say" for each member instead: trust, fear, and how much they push. Somebody everybody fears decides nearly alone.
4. **Raids: four at most, never more than half the group, a side breaks at a third down.** Your numbers from the earlier mod.
5. **Nobody dies of a raid outright.** Real wounds, which can kill later.
6. **Shut out for three weeks** unless made good, and **three good swaps make regulars.** Your numbers.
7. **Kind people never rob out of hunger.** Only groups whose voice is both unkind and dishonest do. Grudges can make anybody come.
8. **Being told "we have none to spare" is not held against anybody.** Being turned away by people with plenty is.
9. **A fright is remembered with what caused it,** and fear does not add up: the worst one counts whole, the rest a quarter.
10. **Everyday good company stays personal.** A group only remembers things that happened: a blow, a theft, a gift, a swap, a life saved.
11. **Your household's people use your shared cupboard while you are away:** food as before, and now a bandage if one of them is wounded. Weapons and tools in a real cupboard are never touched on paper.
12. **Nothing is ever decided for you.** A group that means to ask, warn or make demands of you keeps it in mind until one of them sees you. Your own people start nothing unless you send them.

## For Merge and Test

- **New files only**, none shared: `HN_Group`, `HN_Commons`, `HN_Envoy`, `HN_Barter`, `HN_War`, `HN_GroupCheck` (all in `shared/HumanNature/`), `tests/test_groups.lua`, `tests/groups/checks.lua`, `groups-plan.md`, `LESSONS-groups.md`, `session-notes/groups.md`, this file. They should merge without a conflict.
- They hook in by wrapping: `Grudge.add/deed/scare`, `Bond.more`, `Paper.onHour`, `Store.remove`, `Larder.stored/count`, `Give.SHORT`, `Give.worthHook`, `Carry.wantHooks`, `Far.well`. **If another chat changed one of those, look at both.**
- `tests/test_groups.lua` reads the top of `tests/test_bootstrap1.lua` (up to "1. Load and spawn"). If that part changed, run it again.
- **Version:** not bumped. **Lessons:** `LESSONS-groups.md` goes on the end of `LESSONS.md`.
- **The self-test button** (two lines in `HN_TestWindow.lua`, next to the Interaction self-test): a row `{ "Groups self-test", "groups", sp = true }` and an action `groups = function(win, p) local l = HN.GroupCheck.selfTest() return l[#l] end`. Or from the console: `HumanNature.groupsTest()`.
- **Base builder:** `HN_Work` (in the main folder, not committed when I branched) could call `Commons.ask` for what a plan lacks and `Commons.use` on paper. I did not touch it.

## Game tests wanted (in this order)

1. **Does it load?** Start a world, look in `console.txt` for an error naming `HN_Group`, `HN_Commons`, `HN_Envoy`, `HN_Barter`, `HN_War`. Each file runs on the game's own Lua for the first time.
2. **Groups self-test:** `HumanNature.groupsTest()`. Wanted: `GROUPS SELF-TEST: 13 of 13 OK`. Step 4, 5 and 10 ask the game for real (an item made and read, its type, loaded ground, walking time).
3. **Household test, Trade test, Neighbors test, Far test, Day test** (the old ones): they must pass as before. My hooks sit under all of them.
4. **A group forms:** Household test, wait one game hour, then "Show them" on one of the two. (No line is shown yet: `Group.describe`, `Commons.describe`, `Envoy.describe`, `Barter.describe`, `War.describe` are there for the Show panel.) In the console: `stand together now`.
5. **Stores settle:** live with somebody, leave them at home with spare food on them, go 100 tiles away for a game day, come back. Wanted in the console: `puts by ... for` while you are away, then `thing(s) they put by while you were away` when you are back, and the things in their larder cupboard.
6. **A long run:** the Stress or Day test with people about. Afterwards search `console.txt` for `failed, disabled for this session` with `group`, `commons`, `envoy`, `barter` or `war` in it. One such line means that part switched itself off.
7. **Speed:** the Stress test before and after the merge. My hot paths are three table reads on every reading of trust, and one small sum a game minute per group when something is valued.

## What needs your eyes (looks and feel)

Nothing of mine can be looked at yet: it has no window and no words. What needs your judgement is how it should feel once it has:

1. **How often should groups bother each other?** In the made-up month six households made about 35 errands: 22 trade trips, 7 asks, 4 warnings, 2 demands. Too busy, too quiet?
2. **How should a group's errand reach you?** One of them walks up and says it (my pick, and it needs lines from you). Or a note. Or the radio.
3. **Should your people ever act for the group without asking?** Today never. Your earlier mod had a dial: Off, Advisor, Run it.
4. **Should a raid far away be able to kill?** Today it wounds.
5. **Is "the say" right, or do you want named leaders after all?**
6. **Names.** A group is called "Mara Quinn's people" after whoever speaks for it, or "Ann Lee and Bo Park" for two. Good enough, or by place ("the people at the fire station")?
