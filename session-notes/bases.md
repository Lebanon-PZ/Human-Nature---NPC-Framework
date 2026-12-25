# Bases and building (v0.3.10 on), night of 24 to 25 December 2026

## START HERE

- 2026-12-25, by day (Joe: "I want it more like jeems, but don't remove features. Needs to be pretty and sleek", then "keep making it a little more like Jeems, needs more functionality. This ui is the hub of your entire base, trading, etc"): v0.3.31 the new look, floor plan (`HN_BasePlan`), main area and yard, resizing; v0.3.32 stores by kind, drop box, beds, sick bay, only-yours rooms, patrols, names, body dump, woodlot, alarm, work for people (`HN_Zone`), overview and hours (`HN_BaseHome`). Both passed in the game (Base test, Zones test).
- Trading with groups needs the groups work of the night. It is built on the branch `night/hub` (worktree `Zomboid/hn-night/hub`, v0.3.40 = `night/all` + main + `HN_Deal`, `HN_BaseTrade`, Trade test). Not in main until Joe says so. Clashes when joining: the version (three places), one line of jobs in `HN_Runtime`, the counts in two tests, LESSONS and README. All settled in that branch.
- Words on the screen: `writing/ui.txt`, then `lua5.1 tools/talk.lua`. Never the game's JSON.
- Built: your base and the base mode, building by ghosts and whole pieces (v0.3.10), other people's homes (v0.3.11), letting each other by (v0.3.12, `HN_Pass`). Plan and choices: `bases-plan.md`. What Joe should look at: `MORNING.md`.
- Files: `HN_Base` (land, parts), `HN_Watch` (guards), `HN_Build` (the game's list, putting things up, boards), `HN_Ghost` (plans), `HN_Work` (somebody building), `HN_Module` + `HN_Pieces` (made by `tools/make_pieces.lua`) (whole pieces), `HN_Settle` (other people's homes); client: `HN_BaseMode` (the mode, its tabs). Tests: Base, Build, Homes test, on the Routes page.
- Groups, radio, the living world, squads, weather and food were built the same night by other chats on `night/` branches. `Settle.store` is the hook for shared stores (count, use, ask: the calls of the groups chat's `HN_Commons`).
- `draft/errands` is a branch with my own version of groups (errands in person, people at your door, a tab Others). It passed its own game test. The groups chat made another one with the same file names, so only one of the two can go in; the errands in person and the tab may be worth taking over.

## What we learned

- Joe on the first base window: "That UI is awful, look at jeems extension with its nice tabs. Look at rimworld with its nice ui. Look at fallout 4 with its mechanics." A window full of text is for talking. For building: the world is the screen, the tools lie round its edge, pictures first.
- A key that opens something has to be asked on letting go (`OnKeyPressed`). Asked at the press, the letting go closes it again.
- A click for the ground: `Events.OnMouseDown` (no window took it). And while something is in your hand, the game's own click on doors has to be held off (`ISObjectClickHandler`).
- `Goals.go` says true and orders no walk when they are already beside the spot. Code with its own idea of "near" then waits for ever.
- What breaks a goal off (a talk, a fright) leaves the goal's table as it was. Everything half done has to be set back in `ownStop`.
- `item 4 [Base.BlowTorch]` in a recipe means four uses, not four torches.
- The game loads about 50 tiles round you, and all of a house has to be loaded before anything about it can be read: a rule with a distance in it has to be tried in the game.
- Before adding a name to a shared table (`Thread.facts`, test window keys), look whether it is taken.

- `Store.houseCount` remembers its answer. Whoever writes into such a table by hand has to call `Store.recount` (HN_Base does).
- What somebody carries for the base is `rec.haul`, not `rec.inv`: it is no weapon in their hand. The thing itself is kept in `Zone.real` for the session, so a scope or a name is not lost.
- Two tables with the same numbers are not the same table: a spot found anew each second has to be compared by its numbers.

## Not done

- A fence round a home of others. The survivors' own route planning does not know gates outside of houses, so a ring could lock them in. That first, then the workshop's planner (`HN_Grow.lua` in its hand-off) for homes of five and more.
- Taking things apart for parts (Fallout). The game's own way needs a player.
- Taking pieces turned over the 60 tile limit, upper floors.
- The "Walk-together test" counts it as a failure when all three get through the door at once and then walk off together again.
