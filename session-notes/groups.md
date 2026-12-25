# Groups: handover (night of 2026-12-25)

**START HERE.** Branch `night/groups`, a worktree at `C:\Users\josep\Zomboid\hn-night\groups`, cut from v0.3.9 (`59de03b`). Nothing here was run in the game. The plan is `groups-plan.md`; what Joe should look at is `MORNING-groups.md`; the lessons are `LESSONS-groups.md` (to be joined onto `LESSONS.md`). No version bump: Merge and Test does that.

| Stage | File | What it does |
| --- | --- | --- |
| G1, G3 | `HN_Group.lua` | Who is a group (read off households and parties once a game hour), what a group remembers of other sides and why, the say, the standing in words |
| G2 | `HN_Commons.lua` | The stores: one list a group; put by and taken out far away; real things in the cupboard near you; the shopping list; how short a group is |
| G4 | `HN_Envoy.lua` | Errands as real trips; asking, paying, gifts, warnings, truces; debts and promises; what a group does once a day |
| G5 | `HN_Barter.lua` | Trade trips; worth by need; the swap; shut out; regulars |
| G6 | `HN_War.lua` | Motive, demand, raid; the fight far away; truce, leaving, friends; what a quarrel has cost |
| G7 | `HN_GroupCheck.lua` | The Groups self-test for the game: `HumanNature.groupsTest()` |

- **No shared file was changed.** Everything hooks in from its own side by wrapping a function on another module's table and calling the old one first: `Grudge.add/deed/scare`, `Bond.more`, `Paper.onHour`, `Store.remove`, `Larder.stored/count`, `Give.SHORT`, `Give.worthHook`, `Carry.wantHooks`, `Far.well`. In the game the files load by themselves (they are in `shared/`); each `require`s what it needs.
- **Tests:** `lua5.1 tests/test_groups.lua` (with `PZ_SKILL` set as for the others). It borrows the made-up world from the top of `tests/test_bootstrap1.lua` and runs `tests/groups/checks.lua` as the rest of that chunk, so the checks run against the mod's real files. A line number in an error is counted from the top of that joined chunk. Break-it checks: `bash tools/mutate.sh NAME shared/HumanNature/HN_War.lua 'old' 'new' tests/test_groups.lua`.
- **The made-up month** (last check in the file): six households and four loners, 30 game days, everything on. With `DBG=1` it prints what happened. It is where two faults showed that no single check found.
- **For other work to call:** `Group.of`, `Group.members`, `Group.voice`, `Group.standing(gid, side).word`; `Commons.count / use / put / ask` (the builder's four); `Envoy.intents(key)` (what groups have in mind for you: needs words and a window); `Envoy.inPerson` (an errand arrives on loaded ground: return true to take it over); `War.onRaid` (they would come at you: for Squads); `Envoy.send`, `Barter.send`, `War.send` (you send your own people).
- **Not built, on purpose:** anything walked, said or fought where you can see it; words for envoys; the radio; names on the map; friends of a robbed group cooling too; treaties with terms.

## What went wrong and would again

- **A cap that drops the wrong thing.** A group keeps sixteen reasons a side. Frights were reasons of their own and pushed out the deeds they belonged to. Found only because a break-it check stayed green. A fright is kept with its deed now.
- **Sums that grow with the head count.** What a group "heard" adds up over every member's reasons. For deeds that is right (three robberies are three robberies). For fear, and for everyday pleasantries, it is not: fear takes the worst and a quarter of the rest; "good company" and kind words stay each person's own (`Group.SMALL`).
- **The same table in two places in the save.** An errand kept a list of what it carried, and the same things were in the carriers' packs. Saved and loaded, those are two different tables, and nothing would ever have been delivered. Cargo is a mark on the thing itself now (`e.cg`).
- **Test people have nothing.** No water, no weapons: so they want those first, whatever the check is about. Say what a check is not about and switch it off.
- **A house full of food still sells a bandage,** only dearer. A check that expected "no" was wrong. Expect slopes, not walls.

- **Two readers found eighteen faults in code with 300 green checks.** The kinds: a rule from the plan that the code did not follow in the case I had not tried (the house keeps the stores); one question asked two ways ("do we have it" against "can we carry it"); a step taken in a group's head that should only count once it is said to the player's face; a remembered cupboard not tied to a place. Each has a check in `groupsReview`. Ask readers for proof: situation, line, what the player ends up with.
- **`rec.pp` is shared ground.** HN_Paper owns it. An errand sets `{ til, trip }`; Paper frees it at `til` by itself (3 days), so nobody can be stuck for ever, and a body being built clears it.
- **The house is the anchor.** `g.hh` is the household, `g.b` the building (kept because the household's record may be gone when it is needed). What a group knows of its real cupboard (`g.real`, `g.owe`) is dropped when either changes.

## Joe's rules that shaped it

All organic, no kingdoms, no ranks handed out (the say); knowledge from sight (a reason is only the group's once the one who saw it is back); weigh, don't cap; grey, not black and white (the standing's lines are blurred per group and per week); never a number on screen; your camp is one more group, and nothing is decided for you; nothing from nowhere (a thing leaves one place and is in another).
