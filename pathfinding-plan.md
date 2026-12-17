# Human Nature: in-render pathfinding plan

Dec 17, 2026 · @Joe

Human Nature keeps the game’s own pathfinder and adds one small Lua movement service on top of it. Vanilla finds the route in Java on its own thread. Our layer decides where to go next, handles doors, windows, fences and getting unstuck, and only wakes up when something changes.

The plan has 8 stages. Stage 0 measures, stage 1 gives every NPC one way to move, and each later stage adds one skill. Every stage ends with an in-game test, its call rate and a short Lua lesson.

Scope: single player, NPCs inside the render bubble near you. Far NPCs use the separate travel model and are only noted here. API names marked **(unverified)** still need checking in the 42.23 jar before code is written.

## What vanilla already does well

The vanilla pathfinder is the expensive part, and it is already fast. We keep it for the actual route search.

| Job | Vanilla does it? | Why we keep it |
| --- | --- | --- |
| Route search across tiles, walls and furniture | Yes, in Java (PathFindBehavior2 + PolygonalMap2, unverified names for 42.23) | Runs off the main thread, so it doesn’t stall your frame |
| Stairs between floors | Yes, zombies already path up and down stairs | Nothing to add |
| Low fences and open windows | Yes for zombies, with zombie climb animations | We swap the animation (Bootstrap 2 did this) |
| Steering around other bodies | Yes, basic | Good enough near the player |
| Closed and locked doors | No, zombies thump doors instead of opening them | This is our job |
| Knowing why a walk failed | No clear signal to Lua (unverified) | This is our job |
| Long trips across town | Slow and fails more often (unverified) | Our waypoints split these up |

**Decision:** don’t write our own A* search in Lua. A Lua search would run on the main thread, and 10 NPCs searching at once would show up as stutter on a weak PC. That breaks your call-rate rule.

## What the Lua layer adds and why

The layer is one core service, HN.Move, that every program calls (flee, scavenge, follow, go home). Nobody else talks to the vanilla pathfinder. This matches the framework plan, where Bootstrap’s movement code becomes “a core movement service that any add-on can call”.

How one move works:

- A program asks: “take this NPC to this spot”.
- HN.Move picks the next waypoint and asks vanilla for a route to it.
- The NPC walks. Every half second, a shared checker looks at a slice of moving NPCs: arrived, still making progress, or stuck.
- Arrived at a waypoint: ask for the next leg. Arrived at the goal: tell the program.
- Stuck: an obstacle handler tries (open, smash, climb). Still stuck: reroute. Still stuck after 3 tries: tell the program it failed, so it can pick something else.

**What it adds, and why each one:**

- **Waypoints:** long trips become short legs. Short requests are cheaper and fail less, and the NPC can change its mind mid-trip.
- **Obstacle handlers:** doors, windows, fences and stairs each get a small handler in a registry. Add-ons can add their own, like a medieval gate.
- **Stuck check with reroute:** NPCs never stand frozen in view. They try something, then give up on purpose.
- **One answer to the program:** arrived or failed, with a reason. Programs never poll the pathfinder themselves.

**Tradeoff:** one central service is a little more code up front than letting each program walk NPCs its own way. In return, fixing door handling once fixes it for every program and every add-on.

## Stages

Smallest working slice first. Each stage is playable on its own and builds on Bootstraps 1 and 2 instead of replacing them.

| Stage | Adds | Call rate |
| --- | --- | --- |
| 0 | Movement log | Once a minute |
| 1 | HN.Move service + checker | Each moving NPC checked every 2 s |
| 2 | Waypoints for long trips | 1 route request per leg |
| 3 | Obstacle handlers | Only when stuck near an obstacle |
| 4 | Stuck check and reroute | Rides on the stage 1 check |
| 5 | Group moves and door queues | Leader requests, followers mostly don’t |
| 6 | Danger-aware routes | Only when a new threat shows up |
| 7 | Handoff to far travel | Once per NPC leaving or entering the bubble |

### Stage 0: measure first

- **Builds:** first, check the vanilla pathfinder names in the 42.23 jar (decided Dec 17). Then a movement log, like ProjectSurvivors’ load log. Once a minute it writes route requests made, average Lua time per check, slowest check, stuck count and give-ups.
- **Test:** walk 5 NPCs around a town block. The console shows one [HumanNature] move: line a minute with sane numbers.
- **Call rate:** one log line a minute. Counters are just numbers added to, so they cost almost nothing.
- **Lua lesson:** a table as a set of counters (stats.requests = stats.requests + 1), and why we reset the numbers instead of making a new table each minute.

### Stage 1: one way to move

- **Builds:** HN.Move.to(npc, x, y, z, onDone). Each NPC gets a small move record: goal, current waypoint, last position, tries, status. It wraps what Bootstrap 1 already does: the route request plus forcing the pathfinder state. One shared checker runs every half second and looks at a quarter of the moving NPCs each time.
- **Test:** order one NPC across a parking lot into an open building. The console shows arrived. Then order it somewhere it can’t reach and check it reports failed: no route instead of standing frozen.
- **Call rate:** each moving NPC is checked every 2 s. With 40 moving NPCs, the decided cap, that’s 20 cheap checks a second, or 10 per half-second run. Standing NPCs aren’t checked at all. A half-second timer is a little smoother than a game-minute timer (one game minute is about 2.5 real seconds on a 1-hour day), which is why I’d use a tick counter here.
- **Lua lesson:** a table used as an object, and a callback: onDone is a function stored in the record and called later when the move ends.

### Stage 2: waypoints for long trips

- **Builds:** any trip longer than about 30 tiles is split into legs. Waypoints are cheap points we already know: building doors, road tiles, the last spot the NPC saw. The next leg is requested when the NPC is about 3 tiles from the current waypoint, so it never pauses.
- **Test:** send an NPC from one end of Fallas Lake to the other. It walks smoothly, the log shows several requests (one per leg) and no failures.
- **Call rate:** one route request per leg, so roughly one every 20 to 30 tiles walked.
- **Lua lesson:** arrays and ipairs, and why we keep a “next waypoint” number instead of table.remove on the front of the list (removing from the front shifts every item).

### Stage 3: obstacle handlers

- **Builds:** Bootstrap’s door, window, fence and stair code moves into a handler registry. When the checker sees an NPC stuck next to an obstacle, it asks the handlers in order: open the door, unlock it if the NPC has the key, smash or climb the window, climb a low or tall fence. Which one gets picked comes from the route costs section. Locked forever windows stay skipped, as Bootstrap 2 already does.
- **Test:** a locked house, a low fence line, a tall fence and a second floor. The NPC gets in each time, using player animations.
- **Call rate:** handlers run only on a stuck event, never on a timer. The search for a nearby door is capped at 6 tiles (the Bootstrap number) and cached for that NPC until it moves on.
- **Lua lesson:** a registry is a table of functions keyed by name. Calling handlers[kind](npc, obj) is how add-ons plug in without touching core files.

### Stage 4: stuck check and reroute

- **Builds:** “stuck” means less than 1 tile of progress over 3 checks (about 6 s). The ladder is: obstacle handler, small sidestep, reroute that avoids the blocked tile, then give up and report failed: stuck with the spot. Never teleport in view.
- **Test:** block a hallway with a fridge, then park a car across a gate. The NPC goes around or gives up within about 20 seconds. No NPC walks in place for minutes.
- **Call rate:** no new timer. It uses the stage 1 check. Rerouting costs one route request, and only a stuck NPC pays it.
- **Lua lesson:** a small state machine with string states (walking, stuck, rerouting, failed), and why we never build new tables inside the check.

### Stage 5: group moves and door queues

- **Builds:** only the leader asks for long routes. Followers walk to a spot near the leader and ask again only when the leader starts a new leg. At a door, one NPC opens it and the rest wait instead of all trying at once.
- **Test:** a group of 4 follows you through a house with two doors. No pile-up, no door opened and shut over and over.
- **Call rate:** one long request per group leg, plus one short follower request per leg change. A group of 4 costs about as much as 1.5 NPCs moving alone.
- **Lua lesson:** references. When two followers point at the same leader table, a change on the leader is seen by both.

### Stage 6: danger-aware routes

- **Builds:** when choosing between waypoints, prefer the one further from known zombie groups, using the one shared zombie list from the plan (from Week One). Flee uses the same service. Vanilla can’t weigh tiles by danger for us (unverified), so the choice is made between waypoints, not inside the route.
- **Test:** a horde on the main road. The NPC takes the back street to the same building.
- **Call rate:** only when a new threat is noticed or a leg is chosen. It reads the shared list and never scans the world itself.
- **Lua lesson:** table.sort with a compare function, and why we sort 5 candidate waypoints, not 500.

### Stage 7: handoff to far travel

- **Builds:** when an NPC leaves the render bubble mid-trip, its remaining legs become a travel timer and the body is removed. When you come near again, the body comes back at the spot along the route that matches the time passed. This follows the decided plan, including the 3 minute wait before an NPC can pop back in.
- **Test:** follow an NPC, drive away, come back. It’s further along the same route, not back at the start and not somewhere random.
- **Call rate:** one conversion when it leaves, one when it enters.
- **Lua lesson:** what can go in ModData (numbers, strings, plain tables) and what can’t (Java objects like squares or bodies). The save keeps the route as coordinates.

## Route costs

Joe's rule (Dec 17): shortest distance comes first, then doors before windows. Before hopping a fence, an NPC looks for a way around, and it looks further for a tall fence than a low one.

Every crossing gets a cost in tiles: how many extra tiles of walking it’s worth. Distance stays the main thing. Doors and windows use a fixed **allowance**. Fences use a **worth-it check**: “is this fence worth jumping over, or is it better to walk around?” All numbers are starting values to tune in game (decided Dec 17).

| Crossing (cheapest first) | Cost in extra tiles | Why |
| --- | --- | --- |
| Open ground, open door, stairs | 0 | Vanilla handles these |
| Closed door, unlocked | 2 | Opening takes about a second |
| Locked door, NPC has the key | 4 | Unlock, then open |
| Open window | 6 | Slower climb, so doors win when close |
| Smashed window, glass still in the frame | 12 | Joe, Dec 17: climbing through glass cuts. Removing the glass becomes an action later |
| Closed window | 8 | Open it, then climb |
| Low fence | Worth-it check: climbing costs about 4 tiles, plus extras | Quick hop |
| Tall fence | Worth-it check: climbing costs about 10 tiles, plus extras | Slow, tiring climb |
| Locked door or window, no key | 30 | Smashing is loud and draws zombies. At your base, hostile NPCs only |
| Zombies near a waypoint | Add 3 per zombie within 6 tiles | From stage 6, read from the shared zombie list |
| Barricaded door or window | Never, unless hostile and breaking in | Treated as a wall |
| Permanently locked window | 30, plus 3 per zombie within 6 tiles of it | Joe, Dec 17: smashing has a weight that grows with the zombies around. Later: is the loot behind it worth the zombies it brings? |
| Water | Never | Vanilla doesn't path through water |

### The fence worth-it check

The NPC compares two numbers and takes the cheaper one: the climb cost, and how many extra tiles the walk round adds. A tie goes to walking round, because it’s quieter.

| Extra on the climb | Low fence | Tall fence |
| --- | --- | --- |
| Base climb time | 4 | 10 |
| Carrying a heavy load (over half capacity) | +4 | +10 |
| Tired | +3 | +8 |
| Hurt leg | +6 | Won’t climb |
| Sneaking, or zombies near the fence (climbing is loud) | +2 | +4 |
| Each follower in the group waiting to climb | +1 | +2 |

**Danger and hurry flip it.** When an NPC is fleeing, being chased or on an urgent order, every extra tile of walking counts double. Zombies near the gap or gate add their danger cost to the walk round. So a scared NPC hops much more often, and a calm one walks round more.

**Examples**, with a gate that adds 10 tiles:

- **Low fence, calm:** climbing costs 4, walking round costs 10. It hops.
- **Tall fence, calm:** 10 against 10 is a tie. It walks round.
- **Tall fence, fleeing:** walking round now costs 20. It climbs.
- **Tall fence, heavy load:** climbing costs 20. It walks round.

The same rule picks doors over windows. Going into a building, it uses the door unless the door is more than 6 tiles further than the open window.

### How the check runs without per-tick cost

- **When it runs:** once per crossing, when a leg is planned (stage 2) or when the NPC reaches the crossing (stage 3's obstacle event). Never on a timer.
- **Finding a way round:** at a fence, Lua walks along the fence line in both directions looking for a gate or gap, no further than a search cap (8 tiles for a low fence, 20 for a tall one). The cap only limits the work. It doesn’t make the choice. That's a line of at most 20 tiles each way, about 40 squares, not an area search.
- **Choosing:** if the walk round through the gap costs less than the climb, the gap becomes the next waypoint and costs one route request. If not, the NPC crosses.
- **Sharing the answer:** the result goes in a shared crossing cache, keyed by the fence spot, for 1 game hour. The next NPC, or the rest of a group, reuses it with no search.

**Call rate:** worst case, all 40 moving NPCs reach new fences in the same 2 seconds. That's 40 searches of about 40 squares, so about 1,600 square reads, once. To keep that from landing in one frame, each half-second run makes at most 3 crossing decisions and the rest wait their turn. That's at most 6 a second.

### What vanilla can't do, and the tradeoff

- **No custom tile costs (unverified):** we most likely can't tell vanilla's own search to prefer doors over windows. So we steer it by choosing waypoints, not by changing its search.
- **Reading the planned route (unverified):** if Lua can read vanilla's route points, we catch a window or fence crossing at planning time and swap in the door or gate early. If it can't, we decide when the NPC reaches the crossing, which can mean a short walk back. This is one of the jar checks.
- **Tall fence climbing on a zombie body (unverified):** we need to confirm the body can climb tall fences with the player animation.
- **Tradeoff:** steering by waypoints sometimes gives a route a few tiles worse than a perfect search would. In return there's no Lua A* search on the main thread, so weak PCs stay smooth.

**Built in:** stages 2 and 3 (doors, windows, fences, cache), with the zombie cost added in stage 6.

**Lua lesson:** the worth-it check is one comparison, if climbCost < walkExtra then climb() else walkRound() end. The extras are just numbers added to climbCost first. For the cache key, a number like (z * 20000 + x) * 20000 + y beats a string like x .. "," .. y, because building a string makes new garbage every time and a number doesn't.

## Far NPCs (note only)

NPCs outside the render bubble don’t use any of this. They stay as records that move along a road graph in game time, as the main plan’s “two speeds” decision says. Stage 7 is the only link: it turns a route into a travel timer and back. The far travel model gets its own plan.

## Performance risks

| Risk | What it would look like | Guard in this plan |
| --- | --- | --- |
| Route request spam | Many NPCs asking again every check | Ask only per leg, on reroute, or when a group leader moves (stages 2, 4, 5) |
| Sharing the pathfinder with zombies | Real zombies react slower during big NPC moves (unverified) | Cap new requests per check, for example 3, and queue the rest |
| Per-tick work | Stutter that grows with NPC count | One half-second timer for all NPCs, sliced in 4. No per-NPC tick hooks |
| New tables inside the check | Garbage-collection hitches every few seconds | Reuse each NPC’s move record. No new tables, strings or closures in the check |
| Door and window searches | A spike when many NPCs get stuck at once | 6-tile cap, cached per NPC, run only on a stuck event |
| World scans for zombies | Load like Stay With Me’s 77 scans | Read the one shared zombie list only |
| Long single routes | Slow or failed requests across town | Waypoints keep legs around 30 tiles |
| Many NPCs stuck together | Reroute storm | Give-up after 3 tries, and stagger retries |

Stage 0’s log is how we prove each guard works, not guess. Any check slower than 15 ms gets logged by name, like ProjectSurvivors does.

## Decided and still open

Joe decided these on Dec 17:

- **Check speed:** every moving NPC is checked every 2 s.
- **Moving NPC cap in render:** 40 walking at once. New orders past that wait a moment.
- **When an NPC gives up:** it picks another goal. Never teleports in view.
- **Tall fences:** included now, not later. Needs a player tall-fence climb animation on the body (unverified).
- **Your base:** only hostile NPCs smash into it.
- **Before coding:** check the unverified pathfinder names in the 42.23 jar first.

Also decided Dec 17:

- **Route rule:** shortest distance first, then doors before windows.
- **Cost numbers:** starting values, tuned in game.
- **Fences:** a worth-it check, climb or walk round, whichever is cheaper. How far the NPC looks for a gap is only a limit on the work.
- **Windows locked for good:** smashed, but weighted: 30 plus 3 for each zombie within 6 tiles, so a quieter way wins when there is one. This grows into a loot-against-risk choice later.
