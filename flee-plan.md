# Flee plan: running somewhere, not just away

Written 2026-12-19 for Human Nature v0.1.87. Joe's call, the same day: when a survivor flees, they should **lose the zombies**, **get behind a door**, **avoid other zombies** (and dead ends), and **run to people**. All four.

## In very simple words

Today a scared survivor runs about 12 tiles straight away from the zombies near them, turns aside only when something blocks them, waits 10 seconds once nothing is near, and goes back to what they were doing. They pay no attention to zombies further off, so they can run into a second group. And they never try to get out of sight, so a zombie that saw them keeps following.

After this plan, a survivor running away picks the way out, and somewhere to run to:
1. **A safer way out.** They weigh every zombie they know about, not only the nearest few. They choose a direction whose path and end point stay clear of all of them, and they avoid running into walls and fenced corners.
2. **Lose them.** While zombies are chasing, they prefer places the chasers can't see: round a house corner, behind a fence or a hedge. Once no chaser can see them, they slow to a quiet walk so the zombies can't hear them, and keep going a little further. Zombies already head for the last place they saw a survivor and forget them after a while (HN_Chase), so this is how a real person shakes them off.
3. **Behind a door.** If they know a building nearby with a door they have seen, and the way to it is clear, they run in. They shut the door behind them and move to a room away from it. Zombies that saw them go in will bang on the door. That's real, and it's why they move away from it.
4. **To people.** The way to run to someone they trust. Nobody trusts anybody yet (groups come later), so for now this is one hook that returns nobody. Groups will fill it in.

## What we learned first

### From our own code (v0.1.87)
- `HN_Flee.lua`, `fleeSpot`: one direction, the average of "away from" each zombie within 5 to 7 tiles (10.5 when scared). Zombies further off, even ones they know, don't count. Cornered: turn left, turn right, then go back past them.
- Known zombies are remembered as up to 6 spots for 20 s, plus anything within 4 tiles of a spot (`Flee.knows`). That is the "what they know" for this plan: no god's-eye (Joe's call, knowledge from sight).
- `HN_Chase.lua`: a chasing zombie is pointed every 2 s at where it last sensed its survivor. Once it can't sense them, it goes to that last spot and waits, and drops them when its memory runs out (about 17 s with the Normal setting). Running and sprinting make noise (HN_Sound) that zombies walk to.
- `HN_Outside.lua`: `Outside.line` says whether a straight walk is open (0), has something small in it (1), or is blocked by a wall, room or shut door (2). `Walk.go` already plans round houses when both ends are outside.
- `HN_Know.lua`: the outside doors and windows a survivor has seen or used (`rec.ways`). This is what "a building they know" means in stage 3.

### From other NPC mods (read only, nothing copied)
(see the research notes at the end)

## Stages

Each stage is small, ends with something to see in game, and gets its own version, tests and lesson.

### Stage 1: a safer way out (avoid other zombies and dead ends)
Instead of one direction, they weigh 16 spots: 8 directions, at 12 tiles and at 7. Each spot gets a score, all plain math on what they already know:
- **Clear end:** how far the spot is from the nearest known zombie (counted up to 12 tiles).
- **Clear path:** how close any known zombie comes to the straight line there, counted up to 6 tiles and weighted 1.5. A group to the side of the path costs.
- **Away from the chasers:** a small bonus for pointing away from the zombies close by, so they don't zigzag.
- **Not where they got stuck:** a direction they were cornered in during the last 8 s is left out. That replaces today's left, right, back turns, and it works for any number of tries.

Then, best first, the game is asked: is there a free square there, and is the straight way open (`Outside.line`)? A blocked way costs 6, so a spot behind a house loses to an open one unless nothing else is clear. One line check per direction also answers for that direction's other spot, and there are at most 4 line checks per pick.

**Built in v0.1.88.** It also leaves room for fighting: `Flee.standHook`, asked when a survivor is cornered, is where "stand and fight" will plug in once combat exists (Joe, 2026-12-19: "eventually fighting is an option, but combat isn't built yet").

**Test in game:** 3 zombies to the west of a survivor and 3 more 10 tiles to the south. They run north or north-east, not south-east. Debug lines name the spot and its score.

**Call rate:** a flee spot is picked as often as today (at most once every 4 s per fleeing survivor, or once a second when they start to sprint). Per pick: 16 spots times the zombies they know (usually under 20), plain math, then a few free-square lookups (usually one) and at most 4 line checks (a few game calls per square on the line).

### Stage 2: lose them
- A chaser is a zombie following this survivor (`HN_Chase`). Spots that the nearest chaser can't see get a bonus (one line check each, for the best 3 spots only).
- Once no chaser has sensed them for 2 s (HN_Chase already keeps that time), they drop to a walk, then creep (`Body.setQuiet`), and go on to the spot. The noise of running is what brings zombies back.
- "Feels safe" comes sooner when every chaser has let them go.

**Test in game:** a zombie chasing a survivor in a street with houses. The survivor turns a corner, slows to a walk, and the console says `a zombie loses <name>` while the zombie stands at the corner.

**Built in v0.1.89**, with three changes from the plan above, all because a survivor only knows what they've seen:
- "Lost them" is judged on the survivor's side: they've neither seen nor felt any zombie for 3 s, and the nearest place they last saw one is at least 6 tiles away. A zombie last seen right behind them may be just round the corner, so they keep running then.
- They drop to a walk and creep straight away; there's no separate walk step first.
- "Feels safe sooner" isn't built. Calm still needs 10 s with nothing known within 10 tiles.
- One hiding check per direction, at most 2 per pick, from the nearest zombie they know of.
- **Being followed (v0.1.90, Joe's first escape test: "just walking away").** The zombies were 6 tiles off, so she walked, not ran. They followed her, and she walked off again from each spot, never getting out of sight. Now, while fleeing, the survivor watches the nearest zombie they can see. If it keeps coming their way (half a tile or more over a second), they run until they lose it.
- **What the escape test calls a pass (v0.1.92).** On Joe's second run all three zombies gave up on her, yet the test said FAIL, because she could still see them far off and so never went quiet. A PASS now means every zombie that came after her has given up and she has stopped fleeing. Whether she went quiet is reported either way. If the zombies never came after her at all, it says NOT RUN.
- An in-game one-press test: "Escape test: do they lose the zombies?" (test window). It makes 3 zombies on the side away from the nearest house and watches for up to 45 s, then says PASS or FAIL.

### Stage 3: behind a door
- When they start to flee, they look at the outside doors they know (`HN_Know`) within 15 tiles. A door counts only if the way there doesn't pass near a known zombie, and the door isn't remembered as locked.
- If one wins against the best open-ground spot, they run in, shut the door behind them (a new game call: closing a door from a zombie body; it uses the same parts as opening), and go to the room furthest from that door.
- They feel safe inside sooner (a shut door between them and the zombies), and look out again before leaving.

**Test in game:** a survivor next to a house whose front door they have used. Make zombies on the street. They go in, the door shuts, and they stand in a back room. A zombie that saw them bangs on the door.

**Built in v0.1.93.** Joe's calls: "shut it. lock it from inside without a key (that's vanilla right?)". Yes: the game's own lock action lets a player with no key lock a door from a square that isn't outdoors. And: "locking the door only matters really when the zombie cognitive setting is set for it, or other NPCs are chasing them". So they lock only when the Zombie Lore Cognition setting lets zombies use doors (or is Random), or when people are after them. They hide until calm, the usual rule; banging close by keeps them in. A zombie banging outside the door doesn't count as finding them, only one that's actually inside. "We are also building this for NPC v. NPC fleeing": the door scoring takes the threat list, and `st.peopleAfter` is where hostile survivors will switch the lock on. One-press test: "Hide test: do they hide behind a door?" shows the survivor the nearest house's doors and makes the zombies on the far side.

### Stage 4: to people (a hook)
`Flee.allies(rec)` returns the people this survivor would run to. Empty until groups exist. When it returns someone, a spot near them scores like a door does.

### Doors behind them, every day (v0.1.98)
Joe, after the hide test: "we need to add logic on when NPCs close doors when not being chased, and if we can't make the door shut faster, logic on when they close the door". Shutting is now part of walking: checked about 4 times a second, the moment they step through, not once a second after they're well inside. His four picks: leave as found (a door they opened is shut again; one found open stays open); going into a building, always shut the outside door; fleeing, shut every door; never in someone's face.

### Later, with combat
Fighting is an option once combat exists (Joe's call). Two places: cornered (`Flee.standHook`), and a choice made before running at all, when running would cost more than standing their ground (one zombie, a weapon in hand, good health). Neither is built.

**Coming out (v0.1.103, `brain-review.md` gap 4).** The plan's "look out again before leaving" is built: they hide 30 s past the last sign of a zombie, listen while they hide, then look out of a window they know of for 4 s before they come out. A zombie seen or heard from the window sends them back into hiding.

**Stage 4 built in v0.1.95.** More than a hook: someone they trust is weighed like a door (clear-end and clear-path score, plus 10 since v0.1.97: in Joe's test a hidden spot of open ground past him beat running to him, so now a trusted person comes first, then a door, then open ground; the way kept 2 tiles from every threat), at the spot they last saw them, never where that person really is (knowledge from sight). Nobody is trusted yet. Groups will fill `Flee.alliesHook`. For testing, the "Ally test" button makes the nearest survivor trust you for the test only, makes zombies on their far side from you, and checks they run to you.

## Joe's calls (open)
1. ~~Shut the door every time?~~ Decided (Joe, Dec 19): shut it; lock it from inside without a key, but only when zombies can use doors or people are after them.
2. **Hide, or keep going?** Once they've lost the zombies, do they stop and hide (crouch, stay still) or keep walking away? My pick: keep walking to the spot quietly, then stand and watch, as now.

## Research notes (other NPC mods, read only, nothing copied)
- **One A-Life version** weighs 8 compass directions. It walks each ray outward until it meets a square it can't stand on, so dead ends lose, and it ranks the directions by how many zombies lie ahead of each, weighted by closeness. A squad shares one direction for 10 s. During its "first days" panic it picks a shelter building that isn't toward the threat, steps one tile past the doorway, shuts the door, and hides for a minute or so facing the threat. Flight lasts 30 s to 2 minutes and ends once no chaser has been seen for 5 s. Two stalls in a row while a zombie is within 4 tiles means "cornered", and they fight.
- **ProjectSurvivors** fans out 7 angles from "away". A spot must be free ground with no threat near its end or its midpoint. It bends "away" toward the player it follows. It closes doors behind itself when it travels between buildings.
- **Superb Survivors** steps 7 tiles away on each axis plus a random 5, with no check that the spot can be reached, and picks a new random spot every update (the path jitters). It closes every door it walks through, every tick.
- **The other A-Life build (Jimmy)** looks for a reachable spot: if the far point can't be reached, it floods the walkable area and takes the reachable square furthest from the threat.
- **Bridge** makes short bursts away from the crowd and runs to the player when the player is on the safe side.
- **Week One** runs to a far random point with no threat check.
- Closing a door from a zombie body: the mods that do it flip it silently and play the door's "Close" sound themselves, as we do for opening (stage 3 can use the same parts).
- What we took (as ideas, our own code): check the whole path, not just the end; directions instead of one vector; "cornered" as the hook for fighting. Rays stopping at blocked squares are close to our line check. Midpoint clearance is covered by the path score. A squad direction waits for groups.
