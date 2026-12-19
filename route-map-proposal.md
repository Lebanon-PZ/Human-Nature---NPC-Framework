# Proposal: a room-and-door map (route map and route cache)

Dec 17, 2026. For Joe to approve before any code is written. Builds on pathfinding-plan.md (stages 2 and 3) and answers the route cache request.

## The problem in one line

The game plans whole routes, but on a zombie's map where doors, windows and barricades are all open road. Our code only steps in after a survivor gets stuck, so long walks wander.

## The idea

Plan like GPS: on a map of rooms and the doors between them, not on every floor square.

- **Places:** each room of a building, plus "outside" around it.
- **Links:** each door or window between two places, with a cost from the plan: open door 0, closed door 2, open window 6, window with glass in it 12, closed window 8, smash 30 plus 3 per zombie nearby. Barricaded and locked outside doors are left out. The walking distance between two links in the same place is a straight line.
- **Planning:** pick the cheapest chain of links from where the survivor is to the goal. A building has tens of links, not thousands of squares, so this takes well under a millisecond.
- **Walking:** the game still does the walking, one short leg at a time: to the near side of the next door, open it (or smash, last resort), step through, on to the next door. Each leg stays inside one room or one stretch of outside, so the game has no barricade to cut through.

## The route cache Joe asked for, as part of this

- **Shared segments, no duplicates:** the map itself is the cache. Each door link is stored once, and a route is just a short list of link numbers, so routes that share doors share the same entries.
- **Reuse:** a building's map is built the first time any survivor needs it, then every survivor uses it. Routes between two rooms are kept too (as link lists), so the second trip between the same stores costs only a check.
- **Checked before use:** at each stop, before going through, one look at that door or window (open, locked, barricaded, smashed). That's one lookup per stop, not per tick.
- **Repair:** if a door turns out locked or a window barricaded, that link is marked closed and the rest of the route is planned again from where the survivor stands. If a route that should work fails twice, the cached route is dropped. A link marked closed is looked at again after one game hour (the plan's crossing-cache time), in case someone opened it.

## How the map gets built (cheaply)

- The game already knows its buildings: each square has a room, each room has a list of rectangles (RoomDef getRects), each building has its rooms (BuildingDef getRooms). All of these are open to Lua (checked in the 42.23 code).
- We walk only the **edges** of each room's rectangles and look for a door or window on each edge square. A 6 by 6 room has 24 edge squares, not 36 inside squares.
- Built only when a survivor needs that building (Joe, Dec 17): never at load, never for every survivor or every walk order. A few rooms per update so a big building (a mall) never lands in one frame. Kept for the session.

## Call rates

| Work | When | Cost |
| --- | --- | --- |
| Build a building's map | First time a survivor needs it, a few rooms per update | Room edges only, once per session |
| Plan a route | On a walk order, or when a stop fails | Tens of links, under 1 ms |
| Check the next door | When the survivor reaches a stop | One lookup |
| Repair | Only when a check fails | One re-plan |
| Per tick | Nothing | Nothing |

## What stays as it is

- The game does all the actual walking, as the plan says.
- Today's look-around within 6 tiles stays as the fallback: open ground, places with no rooms (a fenced yard), or a map that isn't built yet.
- Doors, windows, the smash swing, climbing and fleeing stay the same; they just get called from the planned stops.

## Steps (each one tested in game, committed and with a lesson)

1. **Map only:** build the map for the building a survivor is in, and log it in debug ("store 2: 3 rooms, 5 doors, 9 windows"). No change to walking.
2. **Plan and walk:** "send here" uses the map: one log line with the planned chain of doors, then the stop-by-stop walk.
3. **Check and repair:** door checks at each stop, marking closed links, re-planning, the one-hour recheck.
4. **Route cache:** keep planned routes between rooms and reuse them; drop ones that keep failing.
   - **Built in v0.1.75, within a walk:** the planner already ran fast, but it was run again at every stop, and each run asks the game about every door and window in reach (a few calls each). Now the whole chain is kept for the walk (`st.route`). At each stop only the next door or window is checked, and the old plan is dropped for a fresh one when that link is shut, locked or marked bad, when the survivor isn't in the room the plan expects, or when the goal changed. A 3-stop walk through a store: one full plan, not three.
   - **A building that changes (v0.1.76, Joe's question: "will a survivor see a new route if the route changes ahead?").** In single player the game announces only removals (`OnObjectAboutToBeRemoved`, `OnTileRemoved`, `OnDestroyIsoThumpable`): building a wall or door, barricading and smashing a window fire no event. So: a removal in a building drops its map and plans on it start again; a map older than one game hour is built again when next needed (new walls and doors get in that way); at each stop every stop left on the plan is checked live, not only the next; an opening is checked for a wall put in since. A smashed window that opens a shorter way is still found only at the next full plan.
   - **Not built: reuse across walks** (the same two rooms another time). A plan depends on where in the room the survivor stands, so a kept plan could send them to the far door of a big room. Worth it only if the in-game numbers show planning is dear.
5. **Between buildings:** two buildings join through "outside" (store to store in a strip mall, house to house). Long trips across town stay with the plan's stage 2 waypoints.

## Open questions for Joe

1. **Is this allowed under the plan?** Joe, Dec 17: "do whatever you think is best". Going ahead: it searches tens of doors, not squares (well under 1 ms), and the game still walks the feet, so walks look natural.
2. **Keep the map in the save, or rebuild each session?** Joe, Dec 17: each survivor has their own memory of what they've seen. So: the room-and-door layout is read fresh from the game each session (free, nothing saved), and each survivor keeps their own memory in their save record ("that door was locked", "that window is boarded", with the game hour they saw it). Planning uses the layout plus that survivor's own memory, so two survivors can choose differently.
3. **How long a door marked locked or barricaded stays marked:** decided by Joe, Dec 17: one game hour, then it is checked again.

## Not yet known (checked in step 1)

- How doors in a room's corner and double doors show up on room edges.
- Whether rooms on upper floors join through stairs cleanly, or stairs need their own link (likely their own link, as Bootstrap 2's stairs code does).
- How big the biggest common buildings get (malls, schools), to size the "few rooms per update" number.
