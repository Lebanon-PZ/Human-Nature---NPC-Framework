# Human Nature: Lua lessons

One lesson per finished step, newest at the bottom. Each one says what we built, the Lua or Project Zomboid idea behind it, a real piece of Human Nature's code, why it works, what went wrong, and one small thing to try.

How to try things: start the game in debug mode, load a test world, and open the Lua console (the debug menu has a "Lua Console" button). Type a line and press Enter. Anything `print` writes shows in console.txt.

---

## 1. A zombie body as a survivor (Bootstrap 1)

**What we built.** The survivor you see is a zombie body with a human look. It can't hear, see, chase or bite.

**The idea: calling Java from Lua.** The game is written in Java. Lua gets Java objects (a zombie, a square, a door) and calls their methods with a colon: `body:setUseless(true)`. The colon passes the object itself along, so the method knows which zombie you mean.

```lua
function Body.quiet(body)
    HN.tryOnce("body.quiet", function()
        body:setDressInRandomOutfit(false)
        body:setUseless(true)
        body:setNoTeeth(true)
        body:setTarget(nil)
        body:setInvulnerable(true)
        body:setVariable(Body.TAG_VAR, true)
    end)
end
```

**Why it works.** Zombie bodies already walk, open paths, sync in multiplayer and cost little, so thousands can exist. "Useless" switches off the zombie brain (no hearing, no spotting, no wandering). "No teeth" means it can't bite even if something gives it a target. The last line is our name tag: an animation variable called `HumanNature`. Later steps use that tag to tell our bodies apart from plain zombies and from other NPC mods' bodies.

**What went wrong.** Nothing big here, but one rule came from it: in Kahlua you can't ask a Java object "do you have this method?". Calling one that doesn't exist throws an error into console.txt. So every method name was checked against the game's own code before use.

**Try it.** Stand near a zombie and type `print(getPlayer():getX(), getPlayer():getY())`. That's the same colon call, on you instead of a zombie.

---

## 2. The record is the person (Bootstrap 1)

**What we built.** Each survivor's name, look and position live in one save table. The body is only a costume: it's removed before every save and rebuilt after.

**The idea: tables, global ModData, and events.** A Lua table is a box of named values: `rec.first = "Allie"`. Global ModData is a table the game saves with the world. Events are moments the game announces ("the game is saving"), and a mod asks to be told with `Events.<Name>.Add(function)`.

```lua
Events.OnInitGlobalModData.Add(onInitGlobalModData)
Events.OnGameStart.Add(onGameStart)
Events.OnSave.Add(onSave)
Events.OnPostSave.Add(onPostSave)
```

**Why it works.** `OnSave` runs before the game writes the map, so `onSave` removes every body first. The save then holds only our records, never half a zombie. After the save, the 1-second check sees a person with no body and builds a new one with the same look. The table also carries a version number (`schema`). If a save comes from a newer Human Nature, the mod stays off instead of breaking it.

**What went wrong.** A crash before saving can leave a body behind as a plain zombie in that person's clothes. The fix is a sweep every 10 seconds that removes plain zombies wearing a person's clothes near that person.

**Try it.** Spawn a survivor from the debug menu, then type `HumanNature.list()` (or pick "List survivors (console)"). It prints the records to console.txt: names, outfits and tiles.

---

## 3. The fail-once guard (Bootstrap 1)

**What we built.** A small wrapper, `HN.tryOnce`, that every risky game call goes through.

**The idea: pcall.** `pcall(f)` runs `f` and catches an error instead of stopping your whole script. It returns `true` and the results, or `false` and the error.

```lua
function HN.tryOnce(id, fn, ...)
    if HN.disabled[id] then return nil end
    return tryFinish(id, pcall(fn, ...))
end
```

**Why it works.** If a call fails once, `tryFinish` logs one line and marks that id as off for the rest of the session. Without that, a call that fails every brain pass (4 times a second) would flood console.txt and slow the game.

**What went wrong.** We learned that `pcall` isn't a test of whether a method exists. Java still writes its full error report to the console even when pcall catches it. So the guard limits the damage, and checking method names in the game's code is still the real protection.

**Try it.** Type `print(pcall(function() return 1 + nil end))`. You'll see `false` and the error text, and the game keeps running.

---

## 4. Walking, and the idle trap (Bootstrap 1)

**What we built.** Survivors walk to a goal using the game's own pathfinder.

**The idea: animation variables steer the zombie's state.** A zombie is always in one state (idle, pathfind, climbing...). The game picks the state from variables like `bPathfind` and `bMoving`.

```lua
local function issuePath(body, rec)
    if rec.viaX ~= nil then
        body:pathToLocation(rec.viaX, rec.viaY, rec.viaZ or rec.goalZ)
    else
        body:pathToLocation(rec.goalX, rec.goalY, rec.goalZ)
    end
    body:setVariable("bPathfind", true)
    body:setMoving(false)
end
```

**Why it works.** `pathToLocation` alone picks a "walk straight there" state when the line looks clear, and that state sends a useless zombie straight back to idle. Setting `bPathfind` to true and `moving` to false forces the real pathfinder state, which has no such check.

**What went wrong.** In one test, survivors stood still 2 to 6 tiles from their goals. The log showed their state was idle. Reading the game's code for that state found the line that sends useless zombies to idle.

**Try it.** Right-click a spot a few tiles away, open "Human Nature (debug)" and pick "Send nearest survivor here". Then look in console.txt for the "arrived" line.

---

## 5. Doors (Bootstrap 1 and 2)

**What we built.** Survivors open doors that are in their way.

**The idea: reading a stack trace.** When Java throws an error, console.txt shows a list of calls, newest first. The top line names the exact game file and line that failed.

```lua
    if (door:isLocked() or door:isLockedByKey()) and not door:isHoppable() then return false, "locked" end
    door:ToggleDoorSilent()
    if not door:IsOpen() then return false, "stuck" end
    local sq = door:getSquare()
    sq:RecalcAllWithNeighbours(true)
    sq:setSquareChanged()
```

**Why it works.** We make the same checks the game makes for a non-player (a locked door stays shut), then flip the door quietly. After that we do the parts the quiet flip skips: tell the neighbors, tell the pathfinder the door is open, redraw it and play the sound.

**What went wrong.** The game's normal door call (`ToggleDoor`) opened the door, then crashed. Its last line asks the player "are you the local player?", and a zombie isn't a player, so there's no one to ask. Your console.txt showed `"player" is null at IsoDoor.ToggleDoorActual`. Reading that function in the game's code showed the door was already open by then, so only the ending was broken. Double doors and garage doors have several pieces, so survivors leave them shut for now.

**Try it.** Open console.txt after a test and search for `opened a door`. Then search for `NullPointerException`. In v0.1.1 and later there shouldn't be any from Human Nature.

---

## 6. The 45-second wait, and finding its real cause (Bootstrap 1 to v0.1.2)

**What we built.** At first, a 45-second wait after every load before any survivor appeared. Now there's no wait, except while the Spawn Selector mod is clearing zombies.

**The idea: a timer that "fixes" a bug is a warning sign.** The wait worked on your PC but nobody knew why, so it could fail on a slower one, and it delayed every load.

```lua
    if SpawnSelectorUI.instance ~= nil then
        g.wasOpen = true
        return grace + RT.GUARD_SLACK_MS
    end
```

**Why it works.** We now wait only for the actual cause: while Spawn Selector's map is open, and for its 15-second clearing time (plus 3 seconds) after you arrive.

**What went wrong, and how we found it.** Bodies built in the first half minute vanished within a fraction of a second. Searching the game's own code found nothing. The old logs held the clue: every loss happened in a new game, and a body built 1 second after loading a save stayed. Then we listed the mods in your test game and searched them for code that deletes zombies (`removeFromWorld`). Spawn Selector deletes every zombie near a new spawn every 15 ticks, and our survivors are zombies to it.

**Try it.** Open `C:\Users\josep\Zomboid\Logs` and pick an old DebugLog file. Every line starts with a time. That's how we matched "new game" to "body lost".

---

## 7. Climbing like a person (Bootstrap 2)

**What we built.** Survivors climb fences and windows with the player's own climb moves, not the zombie flop.

**The idea: animation rule files (XML).** For each state, the game reads small XML files that say "play this animation when these variables match". A higher `ConditionPriority` wins when more than one file matches. A mod can add its own files to the zombie's folders.

```xml
	<m_AnimName>Bob_VaultOver_Start</m_AnimName>
	<m_ConditionPriority>20</m_ConditionPriority>
	<m_Conditions>
		<m_Name>HumanNature</m_Name>
		<m_Type>BOOL</m_Type>
		<m_Value>true</m_Value>
	</m_Conditions>
```

**Why it works.** Only our bodies carry the `HumanNature` tag, so only they match, and priority 20 beats the zombie's version. Our files set the same "started" and "finished" flags the zombie files set, so the game's climbing code runs exactly as before. Ours just leave out the "fall on the floor" signals.

**What went wrong.** Climbs are slow and the body barely moves, so our "is it stuck?" check fired mid-climb and sent a new walk order into the climb. Now a climb never counts as stuck. Some windows wouldn't open at all: those are locked for good, which a player has to smash.

**Try it.** Find `HN_HumanClimbFenceStart.xml` in the mod and change `<m_SpeedScale>1.04</m_SpeedScale>` to `2.00`. Restart, run the fence test, and watch survivors hop twice as fast. Change it back after.

---

## 8. Smashing a window with a swing (v0.1.3)

**What we built.** A survivor stops at a window that's locked for good, faces it, swings, and the glass breaks when the swing lands.

**The idea: an animation talking back to Lua.** An animation file can set a variable at a set moment (`SetVariable` at 35% of the swing). Lua checks that variable 4 times a second and reacts.

```xml
	<m_Events>
		<m_EventName>SetVariable</m_EventName>
		<m_TimePc>0.35</m_TimePc>
		<m_ParameterValue>HNSmashHit=true</m_ParameterValue>
	</m_Events>
```

```lua
        local signal = body:getVariableBoolean("HNSmashHit")
        if not signal and now - sm.t < Walk.SMASH_HIT_TIMEOUT_MS then return end
        sm.hit = true
        sm.w:smashWindow()
        sm.w:addBrokenGlass(body)
```

**Why it works.** Lua turns on `HNSmash`, our rule file plays the player's smash swing while it's on, and the swing itself says when it hits. The window breaks at the right moment without Lua having to guess timings. If the swing never reports (say the file didn't load), the window breaks after 3 seconds anyway, and the log says the animation didn't play.

**What went wrong.** In the tests, a stray zombie nearby made the survivor run away mid-swing. That's correct behavior (running away cancels the smash), but it showed we had to cancel cleanly: any new walk order now switches the swing off.

**Try it.** In `HN_HumanSmashWindow.xml`, change `0.35` to `0.80`. The glass will break late, near the end of the swing. That's how much that one number controls. Change it back after.

---

## 9. Finding another way in (v0.1.4)

**What we built.** When you send a survivor somewhere, they first work out a way there on their floor. If the way needs a door or window opened (or smashed), they head to that one first. Barricaded windows, locked outside doors, walls and furniture are skipped. If the way they picked turns out to be unreachable, they drop it and plan again.

**The idea: a search over a grid, with costs.** Picture the floor as squares. Start at the survivor and spread outward one step at a time, writing down the cheapest cost to reach each square. Open floor costs 1. Going through a closed door or window costs 5, and smashing a window costs 8. Those extra costs make the survivor prefer an open way, then a door, and smash only as a last choice. When the spreading reaches the goal, walk back along the "came from" notes to find the first closed door or window on the way.

```lua
    local w = a:getWindowTo(b)
    if w ~= nil then
        if w:isBarricaded() then return nil end
        if w:IsOpen() or w:isDestroyed() then return Walk.COST_CROSS end -- climb through
        if st.bad ~= nil and st.bad[w] then return nil end
        if not routeWindow(w) then return nil end
        if w:isPermaLocked() then return Walk.COST_SMASH, w, "window" end
        return Walk.COST_CROSS, w, "window"
    end
```

**Why it works.** The game's own pathfinder is good at walking, but it treats every closed door and window as a wall. Our search only answers "which door or window do I need?". Then the game's pathfinder does the walking. Lua tables keep the notes: `dist[square]` is the cheapest cost so far, and `prev[square]` is where we came from. The search box is the survivor and the goal plus 8 tiles around, at most 48 by 48 squares. It runs only on a "send here" order, or when a walk is stuck (at most once every 3 seconds).

**What went wrong.** In your test the survivor kept heading for the same window it could never reach, retried 3 times, then gave up. The old code just picked the nearest closed window "toward" the goal, without checking whether there was really a way to it. The log also said the barricaded window was "locked for good", because the code checked locked before barricaded. Both are fixed.

**Try it.** Board up one window of a small house with a survivor inside. Right-click a spot outside, then pick "Send nearest survivor here". The console should say `heads for the window at x,y first` and name a different window or a door.

---

## 10. Why the planned way didn't work, and walking it in short hops (v0.1.5)

**What we built.** The survivor now walks our planned way stop by stop, instead of handing the whole trip to the game. There's a stop at every turn, at each door or window, and at least every 3 squares.

**The idea: test what you assume.** Lesson 9 assumed the game's pathfinder treats closed doors and windows as walls, so it would happily follow our choice of window. It doesn't, for zombies. In the game's code, a zombie's path request sets `canThump = true`, meaning "you may plan through anything you can bang on". Doors, windows and barricades all count. A real zombie would walk up and pound on the barricade. Ours is gentle by design, so it just stood there.

```lua
local function issuePath(body, rec, st)
    local r = st ~= nil and st.route or nil
    if r ~= nil and r.pts[r.k] ~= nil then
        local p = r.pts[r.k]
        body:pathToLocation(p.x, p.y, r.z)
```

**Why it works.** The game only ever gets a short hop: from one stop to the next, 3 squares at most, along our planned way. A hop that short has no room for a detour through a barricade. Our plan already skipped the barricade, so following it hop by hop keeps the survivor on the right side. At the stop just before a door or window, we open it (or smash it), then hand over the next hop. If a hop still can't be walked, we write down that exact step in `st.blocked` and plan again without it.

**What went wrong.** The log showed the survivor going straight to "stuck" with no plan line at all. That meant our plan said "the way is open, nothing to open". The planner was right that a way existed. The game just chose its own way, straight at the barricade. Reading the game's pathfinder code (`PathFindRequest`, `canThump`) explained it.

**Try it.** Send a survivor somewhere around a corner and read the plan line in console.txt: `plans a way to x,y: 12 steps, 5 stops`. Count the corners on the way and compare with the stops.

---

## 11. Watching before changing: the movement log (pathfinding Stage 0, v0.1.6)

**What we built.** A movement log. Every walk order gets a line saying who, where to and why ("send here", "flee", "spawn"). Then lines for what happened: the game found a route (and how long), the game found no route, the walk ended short, arrived, stuck, gave up. At the end comes a one-line summary with time, tiles walked, routes and failures. There's also a probe that prints what the pathfinder shows for every survivor right now.

**The idea: measure first.** Before reworking pathfinding, we want numbers to compare against. The log only watches; it never steers.

**Finding the real API in the game's code.** You said this was tried before and didn't work. The answer was in the game's own code (projectzomboid.jar, opened with a decompiler):

- `body:getPathFindBehavior2()` is open to Lua. It has `getTargetX()`, `getTargetY()`, `getPathLength()`, `hasStartedMoving()` and `getIsCancelled()`.
- When a route is found, the game moves the target to where the route really ends. So "target far from the goal" means the route stops short.
- When the walk ends, success and failure look the same from Lua (both go back to idle). The difference: on success the body stands at the target, on failure it's still far from it.
- The game's own "found / failed" flag is on a class Lua can't see, so we don't use it.

```lua
    if state == "ZombieIdleState" and m.phase ~= "idle" then
        m.phase = "idle"
        if HN.dist2(x, y, tx, ty) <= Move.NEAR * Move.NEAR then
            say(Store.fullName(rec) .. ": the game's walk ended at its target " .. math.floor(tx) .. "," .. math.floor(ty))
        else
            m.fails = m.fails + 1
```

**Why it works.** The check runs at most every 2 seconds per survivor with a goal. Survivors standing still cost nothing, and with the log off nothing runs at all. Each order's numbers live in the survivor's walk notes (`st.move`), a small table that's dropped when the walk ends.

**What went wrong.** In the first version of the tests, the test survivor never moved, so the stuck check fired first and the log lines were about a short hop instead of the whole trip. Real bodies move, so the test now moves the body half a tile a second, the way a real walk would.

**Try it.** In debug mode, right-click, open "Human Nature (debug)" and pick "Movement probe". Then send a survivor somewhere and pick it again. Compare "path length" and "state" before and during the walk.

---

## 12. Following the plan: costs instead of a search, and a smash with a price (v0.1.7)

**What we built.** The Lua route search from lessons 9 and 10 is gone; the game finds routes again, as the plan says. When a walk gets stuck (say, the game's route runs into a barricade), the survivor looks within 6 tiles for another door or window. It takes the one with the lowest total: walk to it, plus straight line from its far side to the goal, plus its **cost**. Costs come from the plan's table: a door 2 extra tiles, a window 8, and a window locked for good 30 plus 3 for every zombie within 6 tiles. The movement log now writes one line a minute with totals, as the plan asks.

**The idea: a cost is a number you add.** Instead of rules like "never smash" or "always use the door", each choice gets a price in tiles, and the cheapest wins. Want doors to win more often? Raise the window cost. Want survivors to be braver near zombies? Lower the per-zombie number. One comparison does it all.

```lua
function Walk.smashCost(x, y, z)
    local Flee = require "HumanNature/HN_Flee"
    local n = Flee.countNear(x + 0.5, y + 0.5, z, Walk.ZOMBIE_RADIUS)
    return Walk.COST_SMASH + Walk.COST_PER_ZOMBIE * n, n
end
```

**Why it works.** The zombie count comes from the shared zombie list the flee code already builds once a second, so pricing a window costs a few number comparisons, never a world scan. That's the plan's "read the one shared zombie list" rule. The same number is where your idea grows later: put the loot behind the window on the other side of the scale, and the survivor decides whether it's worth the noise.

**Two small Lua points.**
- `require` inside a function: `HN_Flee` already requires `HN_Walk` when the mod loads, so `HN_Walk` can't require `HN_Flee` at the top (each would wait for the other). Asking for it inside the function, when it's first used, is fine: by then both are loaded, and `require` just hands back the one already loaded.
- The minute counters live in one table that's reset in place (`s.requests = 0`, and so on) instead of making a new table each minute. A new table every minute would be garbage the game has to clean up.

**What went wrong.** In the tests, the zombie count always came out 0. The test harness reloads some files but not others, so the old way of finding the flee code (`HN.Flee`) pointed at nothing after a reload. In the game that wouldn't happen, but the `require` way is right in both places.

**Try it.** Find a window that won't open (locked for good), put a survivor on the other side, and use "send here". The console says `to smash it (weight 30, 0 zombies near)`. Lure two zombies near that window and try again: the weight goes up by 6, and if there's another way within 6 tiles, the survivor takes it.

---

## 13. Only looking for closed doors (v0.1.8)

**What we built.** When a survivor is stuck, open doors and smashed windows now count as ways through, not just closed ones. After going through, the survivor steps to the far side first, then heads for the goal.

**The idea: a filter that's too strict.** The search used `closedCrossing(a, b)`, a helper that only returns a door or window when it's *closed*. That made sense when the search meant "what do I need to open?". But the real question when stuck is "which way out is there?", and an open door is the best answer of all. Your screenshot showed it: an open door and a broken window a few tiles away, and the survivor trying to smash glass instead.

```lua
                    local obj, kind = asDoor(a:getDoorTo(b)), "door"
                    if obj == nil then obj, kind = a:getWindowTo(b), "window" end
                    ...
                        if kind == "door" and obj:IsOpen() then
                            ok, cost, open = true, Walk.COST_OPEN_DOOR, true
```

**Why it works.** Every door or window gets a cost: open door 0, closed door 2, open or broken window 6, closed window 8, smashing 30 plus zombies. The cheapest wins, so an open door nearby always beats smashing. Stepping to the far side first matters because of lesson 10: the game's zombie route will happily turn back toward a barricade if that looks shorter. Once the survivor is on the far side, it isn't shorter any more.

**What went wrong, and how we found it.** The log said `heads for the window ... to smash it` three times, then `can't reach`, but never mentioned the door. A missing line is a clue too: the door was never even a candidate. Now, in debug mode, the survivor lists everything it looked at and why each one was skipped. Next time a door is missed, the log will say why.

**Try it.** In debug mode, get a survivor stuck behind a barricade and look for the `looked within 6 tiles:` line in console.txt. Each door and window shows its score (lower wins) or the reason it was skipped.

---

## 14. One more number: glass in the frame (v0.1.9)

**What we built.** A smashed window that still has glass in its frame now costs 12 instead of 6, so a survivor picks a cleared window, an open window or a door when one is close. Your test showed v0.1.8 working: through the door, and through a window when the door was locked.

**The idea: a weight is just one more `+`.** Lesson 12 set up costs in tiles. Adding a new concern doesn't need a new rule, only a number added in the right place:

```lua
                        elseif obj:IsOpen() or obj:isDestroyed() then
                            ok, cost, open = true, Walk.COST_OPEN_WINDOW, true
                            if obj:isDestroyed() and not obj:isGlassRemoved() then cost = cost + Walk.COST_GLASS end
```

`isGlassRemoved()` is the game's own flag for a window whose broken glass was cleared out (players do this with "Remove broken glass"). When survivors learn that action later, the choice becomes "clear the glass (a few seconds), then climb at cost 6", and it will slot in next to this line.

**Why test with a longer way round.** The first version of the test put the clean window closer as well as glass-free, so it would have won even without the new line, which means the test proved nothing. The fixed test puts the clean window further away, so the only reason it wins is the glass weight. Running the test with the new line removed confirmed it fails, so it really checks the rule.

**Try it.** Find a smashed window with glass still in it and another one you've cleared ("Remove broken glass" on the window), both near a survivor who's stuck behind a barricade. In debug mode the `looked within 6 tiles:` line shows the two scores. The one with glass in it is 6 higher.

---

## 15. Loops and waiting: counters that never reset, and a sure sign (v0.1.10)

**What we built.** Long walks can't loop any more, and the survivor decides faster.

**The idea: a counter that resets too often can't stop a loop.** Each leg of a walk reset the retry counter (`resetProgress`), which is right for one leg. But the walk out a door, then back in, then out again was a chain of legs, each one fresh, so nothing ever added up to "give up". The fix is a second counter that belongs to the whole walk (`st.picks`, set to 0 only by a new walk order), plus a list of ways through already used (`st.used`), so the same door can't be picked twice.

```lua
    st.picks = (st.picks or 0) + 1
    if st.picks > Walk.MAX_PICKS then
        HN.log(Store.fullName(rec) .. " gave up walking to " .. rec.goalX .. "," .. rec.goalY ..
            " (tried " .. Walk.MAX_PICKS .. " ways through)")
```

**The idea: know a sure failure when you see one.** "Stuck" used to mean "hasn't moved for 3 seconds", because a slow walker might still be getting there. But a survivor standing idle (the game's walk state is over) and still more than 1.5 tiles short is a sure failure: the game gave up. That case now counts after 1 second, so each decision comes about 2 seconds sooner.

**What went wrong, and how we found it.** Your log showed the same two lines over and over: `heads for the open door at 10905,9822`, `reached the way through`, then `is stuck, retry 1`. It was always "retry 1", never 2. That's how we knew the retry count was being reset every time round.

**Try it.** Send a survivor somewhere they can't get to, such as a room behind a locked door. Within about 10 to 15 seconds the console should say `gave up walking to x,y`, instead of the survivor wandering in circles.

---

## 16. When a fix causes the next bug: bans versus costs (v0.1.11)

**What we built.** A door or window the survivor already used on this walk is no longer off limits. It just costs more: 8 extra for each earlier use, and 20 extra for the one just crossed. Smashing a window is kept apart and only chosen when there's no other way through at all.

**What went wrong.** In lesson 15 we stopped loops by banning any door or window already used on a walk. In your strip-mall test that ban shut the open door, so the only ways left were windows to smash, and the survivor smashed one with an open door 4 to 6 tiles away. The log showed it plainly: `door at 10909,9827 (used already on this walk)`, then `to smash it`. The ban also didn't stop the back-and-forth, because each time there was a different door or window to try.

**The idea: prefer costs to bans.** A ban says "never", which leaves the survivor with worse choices. A cost says "only if it's worth it", so it still works when the banned thing was the best way. Rules that really are absolute stay as rules: smashing is the last resort, so it's checked separately.

```lua
                            if zeds ~= nil then
                                if sbest == nil or score < sbest then
                                    sbest, s1, s2, s3, s4, s5, s6, s7, s8 = score, nx, ny, fx, fy, kind, obj, cost, zeds
                                end
                            elseif best == nil or score < best then
```

**A second bug found while testing.** When a walk gave up after 5 tries, the code still sent one more walk order, with no goal. That threw an error, and the fail-once guard (lesson 3) then switched walking off for the whole session. The guard did its job of stopping log spam, but it turned a small bug into "survivors stop walking". The fix checks for "no goal" before sending an order. The lesson: a guard that switches things off can hide how bad a bug is, so tests should look for the "failed, disabled" line too.

**Try it.** Repeat the store-to-store walk with debug on. In the `looked within 6 tiles:` line, a door used before now shows as `(score 21, used 1x)` instead of being skipped.

---

## 17. A map of rooms and doors (v0.1.12, route map step 1)

**What we built.** For each building a survivor walks in, a small map: its rooms, and every door and window that joins two rooms or a room and the outside. Nothing uses it yet. This step just builds it and shows it, so we can check it against the real building before any walking depends on it.

**The idea: plan on a small map, like GPS.** GPS plans on intersections, not on every metre of road. Our map is the same idea: a store with 3 rooms might have 8 doors and windows, so planning over it is tiny compared with thousands of floor squares. The game still walks the feet inside each room.

**Reading the game's own building data.** The game already knows its buildings. Each building has a list of rooms, and each room has rectangles:

```lua
    local rects = rd:getRects()
    for ri = 0, rects:size() - 1 do
        local r = rects:get(ri)
        local x0, y0, x1, y1 = r:getX(), r:getY(), r:getX() + r:getW() - 1, r:getY() + r:getH() - 1
```

Two Lua points here:
- Java lists (`ArrayList`) count from 0, Lua tables count from 1. So the loop goes `0` to `size() - 1` and uses `:get(ri)`.
- `getX2()` in the game is `x + w`, one past the last square. That's an easy off-by-one, so we compute the last square ourselves with `- 1`.

**Why it's cheap.** Doors and windows can only be on a room's edge, so only the edge squares are checked: a 6 by 6 room has 20 edge squares instead of 36. A building is built a few rooms per update, so even a mall never lands in one frame. Each link is stored once, under one key for both directions (`key()` always puts the smaller corner first), so the door between two stores isn't counted twice.

**What went wrong.** Nothing yet in game; this is the first step. In the tests, a version that didn't merge the two directions counted the shared door twice. That's exactly the "duplicate route storage" your route cache request warned about.

**Try it.** Stand inside a store in debug mode, right-click, open "Human Nature (debug)" and pick "Room-and-door map of the building I'm in". The console lists every door and window and the two places it joins. Walk around and see if any are missing or wrong.

---

## 18. Build it when it's needed, not just in case (v0.1.13)

**What changed.** In v0.1.12, every walk order asked for the map of the building the survivor stood in, just in case. That meant maps built for survivors who'd never use them: a flee, a spawn walk, a short stroll across one room. Now a building is mapped only when a survivor needs it. From step 2 on, that's the route planner when a walk has to get through a building. Until then, only the debug command builds one.

**The idea: lazy work.** "Lazy" sounds bad, but in game code it's good: don't do work until something needs the answer. Eager work feels free when you write it, because it's one line, but it's paid for every walk order, every survivor, every time. With 40 survivors walking about, "just in case" adds up. Lazy work is paid only by the survivor who needs it, and then the map is kept for everyone after.

**The test that guards it.** One test gives a plain walk order and rebuilds a body (as a load does), waits, and checks that no map was built and nothing is queued:

```lua
H.expect(RM.maps[77] == nil and not RM.busy(), "no map built for a plain walk order, a rebuilt body or a standing survivor")
```

If someone later adds "just in case" map building again, this test fails.

**Try it.** In debug mode, spawn a survivor and walk them around inside a store. The console shouldn't show any `[route map] building` line. Then use the debug menu's map command, and it appears.

---

## 19. Plan over rooms, not toward the goal (v0.1.14)

**What we built.** When a survivor gets stuck, they now plan a way over the room-and-door map from lesson 17: this room, where each of its doors and windows leads (outside counts as a place), and on until the goal's room. Then they walk it one stop at a time.

**What went wrong first.** In your test Mavis was shut in a bathroom: door locked, goal in the laundry next door. The only way was out the broken window she'd come in by, along the wall, and back in. The old look-around had this rule:

```lua
local helps = HN.dist2(fx, fy, gx, gy) < here
```

In words: "only count a door or window if its far side is closer to the goal than I am now". The broken window leads *away* from the goal first, so it was thrown out before it was even scored. That's why she never "saw outside". We found it in your console: the window she had just climbed through wasn't in her own "looked within 6 tiles" list.

**The idea: a graph search.** A graph is just places joined by links. Here the places are rooms and the links are doors and windows. The search keeps a list of "cheapest known cost to stand past this link", always takes the cheapest one not finished yet, and from there offers every other link of that room:

```lua
local nd = d + math.sqrt(HN.dist2(px, py, nx, ny)) + c + 1
if not nDone[k] and (nDist[k] == nil or nd < nDist[k]) then
    nDist[k] = nd
    nPrev[k] = from
end
```

`nd` is the cost so far, plus the walk to the next link, plus that link's own cost (door 2, window 8 and so on). `nPrev` remembers where we came from, so at the end we can walk backwards to find the first stop. This is Dijkstra's method, the same thing a GPS does. A step "away" is fine as long as the whole chain is the cheapest.

**Why it's cheap.** A store has tens of doors and windows, not thousands of squares. And it only runs when a walk is stuck or a survivor has just stepped through a stop. Nothing on a timer.

**A second bug hiding in the map.** The game's room ids are huge whole numbers, bigger than a Lua number can hold exactly (your log showed a building id as `1.0696229503631392E16`). Two rooms could round to the same number and be mixed up. The game also gives the id as text (`getIDString()`), which is exact, so the map uses that as its key now. Lesson: a Lua number is only exact up to about 9 million billion.

**Try it.** Send a survivor into a room, close them in, and send them to the next room. The console should say `plans a way with 2 stops: window ..., then window ...`. Change `Walk.COST_GLASS` from 6 to 0 in HN_Walk.lua and see if they pick a different window.

---

## 20. Cheap checks first, and only speak on a change (v0.1.15)

**What we built.** Eyes. A survivor now notices you and turns to look. It's stage 1 of `perception-plan.md`, in a new file, `HN_Sense.lua`.

**The idea: put the cheap questions first.** Asking the game "is there a wall between these two?" is the dear question: the game walks the line square by square. So we ask three cheap questions first, and stop at the first "no":

```lua
if (seenD2 == nil or d2 < seenD2)
        and (d2 <= near2 or body:getDotWithForwardDirection(P.x[i], P.y[i]) >= Sense.CONE_DOT)
        and not P.obj[i]:isInvisible()
        and body:CanSee(P.obj[i]) then
    seen, seenD2 = i, d2
end
```

Lua reads `and` left to right and stops as soon as one part is false. That's called short-circuit. So `body:CanSee(...)`, the dear one at the end, only runs when everything before it said yes: close enough, in front, not invisible. A player behind the survivor never costs a line check at all. The order of an `and` chain is a speed choice.

**"In front" is one number.** `getDotWithForwardDirection` gives 1 when you're dead ahead, 0 when you're exactly to the side, and -1 when you're right behind. "Front half" is just `>= 0`. Change `Sense.CONE_DOT` to 0.5 and the survivor only sees a narrower cone ahead.

**Each survivor keeps their own alarm clock.** The watchdog calls `Sense.update` about once a second for everyone, but the first thing it does is this:

```lua
elseif now < st.senseAt then
    return
end
```

`st.senseAt` is "don't look again before this time". After a look, the survivor sets it: 1 second if you're near and unseen, 2 seconds if you're far or already seen. So most calls are one number compare and nothing else. And half of new survivors start one pass late, so forty of them don't all look in the same pass.

**Only speak on a change.** `st.seesPlayer` remembers the last answer. A log line is written only when the answer flips: not seen to seen (`notices you`), or seen to not seen for 5 full seconds (`loses sight of you`). The 5 seconds stop the log flickering when you step behind a doorframe and out again.

**What went wrong.** Nothing broke this time, so I broke it on purpose, eight ways, on a scratch copy: let it see behind, see through floors, see an invisible player, forget at once, look every pass, turn while walking, skip taking turns, keep old memory on a new body. Each one made a test fail. A test that can't fail proves nothing. One of the eight didn't change the file at first (the file uses Windows line ends and my swap missed), and the tell was that the fail count didn't move. Always check the break landed.

**Not checked in game yet.** The tests fake the game. Whether the body turns smoothly, and whether 20 tiles feels right, only your game can say.

**Try it.** In `HN_Sense.lua`, change `Sense.NEAR = 3` to `Sense.NEAR = 0`. Now you can walk right up behind a survivor and they never notice. Put it back to 3 after.

---

## 21. A silent "no" is a bug too (v0.1.16)

**What happened.** You tested v0.1.15 and nothing happened. Your console showed the mod loaded, three survivors had bodies, one stood a few tiles from you for a minute, and there was no error. And no `notices you` line either. So the code ran and one of its checks kept saying "no". The log couldn't tell me which one.

**The idea: make every "no" able to explain itself.** The sight code is a chain of checks. In v0.1.15 a "no" just returned, quietly. That's fast, and right for code that runs every second, but it leaves you blind when something's off. So there's now a second function that runs only when you ask. It walks the same checks and writes each answer down:

```lua
local okC, clear = pcall(function() return body:CanSee(playerObj) end)
if not okC then out = out .. "; line call FAILED"
else out = out .. "; line clear " .. tostring(clear) end
```

`pcall` runs a function and catches an error instead of stopping. It hands back two things: `okC` (did it work?) and the answer. So one line of console tells us if the game call broke, said yes, or said no.

**Two functions, on purpose.** The fast one (`Sense.update`) stays quiet and cheap: it runs all the time. The slow, chatty one (`Sense.explain`) builds a long string, which is wasteful, so it runs only from the debug menu. Never put the chatty one on a timer.

**My best guess at the cause.** The Invisible debug cheat. The sight code skips a player who has it on, and it did so without a word. Now it says so once: `would notice you, but you are invisible`. It's a guess until your next log shows it.

**Try it.** Right-click, Human Nature (debug), "Sight check". Read the line. Then walk behind the survivor, more than 3 tiles away, and run it again: `you are behind`.

---

## 22. Two notes with the same name (v0.1.17)

**What we built.** Fair sight, stage 2 of the perception plan. Night, fog, rain and sneaking now shorten how far a survivor sees, and they remember the spot where they last saw you.

**The idea: multiply small factors.** Each thing that hurts sight is a number between 0 and 1, and we multiply them onto the 20 tiles:

```lua
local r, near = Sense.RANGE * Sense.light, Sense.NEAR
if playerObj:isOutside() then r = r * Sense.weather end
if unseen and playerObj:isSneaking() then
    r = r * Sense.SNEAK
    near = Sense.SNEAK_NEAR
end
if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
return r, near
```

Night is 0.4, so 20 becomes 8. Sneaking at night is 20 x 0.4 x 0.6, about 5. Adding a new rule later (smoke, a hood, bad eyes) is one more line. The last line is a floor: however bad it gets, 4 tiles is still seen. Note the function returns two answers at once, `r, near`. Lua can do that, and it costs nothing, where returning a table would make a new table on every look.

**Slow things get read slowly.** Daylight and weather change over game minutes. So they're read once every 10 seconds and kept in `Sense.light` and `Sense.weather` for everyone. Forty survivors share one reading.

**What went wrong.** I stored the last seen spot as `st.lastX` and `st.lastY`. Thirteen old tests failed at once, all about walking: stuck checks, windows, doors. Nothing to do with sight. No error anywhere. The cause: the walking code already kept `st.lastX` and `st.lastY` in the same table, for "where was I a second ago" (that's how it knows a survivor is stuck). My sight code wrote the player's position over it, so the stuck check went blind.

A Lua table is one shared notebook. Anyone can write under any name, and Lua won't warn you that the name is taken. Two bits of code using one name for two things is called a name clash. I renamed mine to `st.seenX` and `st.seenY`.

How we found it: the old tests. This is why they're kept and all run every time, even when "I only touched sight".

**Try it.** In `HN_Sense.lua` change `Sense.DARK_MIN = 0.4` to `0.1`. At night a survivor now only sees you from 4 tiles (20 x 0.1 is 2, and the floor lifts it to 4). Use the debug Sight check to read the limit.

---

## 23. A switch that skips the work (v0.1.18)

**What we built.** Your call: light shows you. At night, a flashlight that's on gives you away at the full 20 tiles. Standing by a lamp or a fire does too, by how bright it is.

**The idea: guard the dear part with a cheap test.** Finding the light on you takes up to four game calls. By day that's wasted, because the sun already lights you. So one plain number test stands in front of it:

```lua
local light, shown = Sense.light, false
if light < 0.95 then
    local l = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * Sense.lit(playerObj)
    if l > light + 0.01 then light, shown = l, true end
end
```

`Sense.light` is the sky's light, already read once per 10 seconds for everyone. If it's day (0.95 or more), the `if` is false and `Sense.lit` never runs. A test proves it: by day the light calls are counted, and the count must be zero.

**Light can only help the watcher.** The second `if` only takes the new number when it's brighter than the sky rule. A dark square at noon can't make you harder to see. That keeps the rule simple: one direction, no surprises.

**Borrow a number instead of guessing.** How bright is "bright enough to be seen"? The game's own code calls a square too dark to read under 0.43. So light under 0.4 shows nothing, and 0.8 or more is as good as day. In between it slides.

**What I don't know yet.** What a dark square reads at night in your game. If the game gives a dark square 0.5, everyone would count as "lit" and night would stop mattering. I couldn't find that in the code, so the Sight check now prints it: `your square reads N`. One look at your log settles it.

**Try it.** At night, stand 15 tiles in front of a survivor with the flashlight off. Nothing. Switch it on. `notices you ... (your light shows you)`.

---

## 24. Work it out once, share the answer (v0.1.19)

**What happened.** Your test: the flashlight showed you, but street lights and lit rooms didn't. I had asked the game one question, "how bright is this square?", and trusted the number. Under a street light that number came back too low to count. I still don't know the exact number, because the log didn't have a Sight check line in it.

**The fix: ask about the lamps themselves.** Instead of trusting one brightness number, the code now also asks plain yes/no questions. Is there a street light that's on, on your floor, with you inside its reach? Is the room's light switch on, and does the room have power? The brightest answer wins. The old brightness number stays in as one of the answers, for fires and car headlights.

**The idea: a cache.** How lit you are is a fact about *you*, not about who's looking. Forty survivors looking at you would all get the same answer. So it's worked out once, kept for 2 seconds, and handed to everyone who asks:

```lua
local k = playerObj:getPlayerNum() + 1
local now = getTimestampMs()
if litAt[k] ~= nil and now < litAt[k] then return litVal[k] end
```

`litVal[k]` is the kept answer and `litAt[k]` is when it goes stale. That's a cache: keep an answer, and a time after which you stop trusting it. A test asks 40 times in a row and checks the real work ran once.

**A cache inside a cache.** The game's list of light sources can be hundreds long. Walking it every 2 seconds is too much. So every 10 seconds the code walks the whole list and keeps just the lamps within 30 tiles of you, usually a handful. The 2-second check reads only the handful.

**Light doesn't go through walls.** A lamp's reach is a circle, and a circle doesn't know about walls. So the rule is simple: an outdoor lamp only lights someone who's outside, and an indoor lamp only lights its own room.

**What went wrong on the way.** I broke the code on purpose seven ways. Five were caught. One wasn't: removing the cache changed nothing in the tests, because my test had only one survivor looking. So the test wasn't testing the cache at all. I added the 40-lookers test, broke it again, and it failed. (The seventh break didn't change what the code does, so there was nothing to catch.)

**Try it.** At night, stand under a street light 15 tiles in front of a survivor. Then run the debug Sight check and read `light parts: ... lamps N`.

---

## 25. One more way to say yes (v0.1.20)

**What we built.** Your idea: shine a light on a survivor's back at night and they notice, and turn round.

**The idea: an "or" for the facing check.** Until now, "is the player in front of me?" was a hard gate. Behind meant no. Now there's a second way through that gate:

```lua
ok = d2 <= near * near or body:getDotWithForwardDirection(P.x[i], P.y[i]) >= Sense.CONE_DOT
if not ok and Sense.light < 0.95 and d2 <= beam2 then
    -- back turned, but is a light being shone on them?
    beam = Sense.inBeam(P.obj[i], bx, by, d2)
    ok = beam
end
```

The first line is the old rule. The `if` only runs when the old rule said no, it's dark, and you're close. So in the common cases (daytime, or you're in front) the new code costs nothing. Everything after the gate is unchanged: the wall check still runs, so a beam through a wall does nothing.

**The same number, turned around.** "Is the survivor inside my beam?" is the same question as "is the player in front of the survivor?", asked from your side. Same game call, on the player this time, compared with the flashlight's own beam width, which the game stores on the item. I read the item files: flashlights are 0.5 to 0.75, so a narrow beam really is narrower here too.

**Reuse a flag to change the words.** `beam` is remembered as `byBeam`, and the log line says `notices your light on them` instead of `notices you`. Cheap, and your log tells you which rule fired.

**Try it.** At night, get behind a survivor, 8 tiles back, flashlight on, and turn your character away from them. Nothing. Turn to face them. They notice.

---

## 26. Numbers live in one place (v0.1.21)

**What we built.** You said a tile is about a metre, so be realistic. The old numbers were a guess that felt "gamey": 20 tiles by day. A real person spots someone standing in the open far past 20 metres. Now it's 40 by day (that's as far as a survivor has a body at all), 10 on an unlit night, 16 in thick fog, 30 in heavy rain. All of them are in a table in `perception-plan.md`.

**The idea: named numbers at the top of the file.** Every one of these lives in one line at the top of `HN_Sense.lua`:

```lua
Sense.RANGE = 40          -- tiles a survivor can see on a clear day, looking that way
Sense.DARK_MIN = 0.25     -- sight at full night, as a share of daytime sight (10 tiles)
```

The code below never says `40` or `0.25`. It says `Sense.RANGE` and `Sense.DARK_MIN`. So this whole retune was a handful of one-line edits, and no logic changed. A bare number buried in the code is called a magic number: nobody knows what it means, and you have to hunt for every copy.

**The corner of the eye.** One new rule. Straight ahead you get the full range. Out to the side, past about 60 degrees, you get half:

```lua
ok = dot >= Sense.SIDE_DOT
    or (dot >= Sense.CONE_DOT and d2 <= r * r * Sense.SIDE * Sense.SIDE)
```

`dot` is that "how far in front" number from lesson 20: 1 dead ahead, 0 at the side. Above 0.5 is the middle of their view. Between 0 and 0.5 only counts if you're within half the range. (It's `r * r` because `d2` is distance squared: comparing squares skips a square root.)

**What went wrong.** Changing the numbers would have broken about fifty tests that said things like "25 tiles away is out of range". Those tests are about *rules* (behind means unseen, walls block, sneaking helps), not about 20 versus 40. So the rule tests now set their own fixed numbers first, and a separate small set checks the real shipped numbers against the plan's table. Next time a number changes, one test changes.

**Try it.** By day, stand 30 tiles straight in front of a survivor: noticed. Now stand 30 tiles away but well off to their side: nothing, until you're within 20.

---

## 27. Check what a number means before you use it (v0.1.22)

**What you asked.** Bodies within 150 tiles, the game's max render distance. Then look at the sight ranges again.

**What the game code says.** I read the bit of the game that decides how much world to keep loaded. It's a square of chunks around you, 8 tiles to a chunk, and at most 19 chunks wide on a big screen:

```
19 chunks x 8 tiles = 152 tiles across
```

So 150 is real, but it's the *width* of the square. You stand in the middle, so the world reaches about 76 tiles each way. 150 tiles away from you there's no ground loaded at all, and a body can't stand on nothing. On a small screen (1366x768) the square is only 104 across.

**So the rule became the edge, not a distance.** The mod already knew how far each body is from the edge of that square. Before, there were two limits: "within 30 or 40 tiles of the player" and "not near the edge". Now only the edge one matters:

```lua
if (d2 ~= nil and d2 > DESPAWN2) or RT.edgeDist(body:getX(), body:getY()) < RT.EDGE_PARK then
    parkBody(id, rec)
```

`DESPAWN2` is now 80 tiles squared, which is past the biggest square the game ever loads, so it never fires on its own. The right side does the work: within 10 tiles of the edge, the body is put away. That follows your screen size by itself. A bigger screen loads more world, so survivors reach further. No setting needed.

**Then the sight ranges.** Day sight went from 40 to 70, because 40 was only ever "as far as bodies go". But night stayed 10 and fog stayed about 17. Those were real distances already. Darkness doesn't get easier to see through because the map got bigger. The trap was that the code stores night as a *share* of day sight (0.25 of 40). Leave the share alone and night would have quietly become 17 tiles. So the share is now written as what it means:

```lua
Sense.DARK_MIN = 10 / 70  -- sight at full night, as a share of daytime sight (10 tiles)
```

**Paying for it.** More survivors in range means more wall checks. So far-off players are checked less often: past 40 tiles, once every 4 seconds. Someone 60 metres away isn't going to change much in 4 seconds.

**Not checked in game.** Whether the game leaves a far-off body alone. If it doesn't, your log will say `was taken by the game`, with how far from the edge it was.

**Try it.** Spawn a survivor, then walk 50 tiles away in a straight line and look back with the debug "List survivors": `body yes`. Before today it would have said `body no` at 40.

---

## 28. Events wake things up, and a test you can run alone (v0.1.23)

**What we built.** The rest of night sight: moonlight (the game does have a moon, and clouds), movement, noticing the light your flashlight throws, muzzle flash, lightning, a survivor's own eyes being used to the light, and your shape against a light behind you. Fires, car headlights and closed curtains turned out to be covered already. Plus a one-click self-test.

**The idea: an event instead of a timer.** A gunshot's flash lasts a moment. Checking "did anyone just shoot?" every second for every survivor would be waste. The game already tells mods when a shot happens, so we just listen:

```lua
Events.OnPlayerAttackFinished.Add(Sense.onAttack)
Events.OnThunderEvent.Add(Sense.onThunder)
```

Until a shot or a lightning strike, this costs nothing at all. When one happens, two numbers are written: "this player is lit until this time" and "everyone, wake up":

```lua
flashUntil[playerObj:getPlayerNum() + 1] = now + Sense.FLASH_MS
Sense.wakeAt = now
```

Each survivor's alarm clock from lesson 20 got one more test: if a flash happened since I last looked, look now, even if my timer isn't due.

**What went wrong: a tie.** That test was first written `lookedAt >= wakeAt` means "already looked, skip". But a survivor can look in the very same millisecond the lightning strikes. Then `lookedAt` equals `wakeAt`, the code said "already looked", and the flash was missed. The fix is one character: `>` instead of `>=`. Now a tie means "look again". How we found it: I broke the code on purpose so plain thunder would count as lightning, and the test still passed. A test that passes when the code is wrong is a signal to dig. Whenever you compare two times, ask what should happen when they're equal.

**Read first, then build.** Before writing anything for fires and headlights I looked at how the game does them. It puts their lights in the same list as street lights, the list we already walk. So that was zero new code. Same for curtains: the game's line check already looks at them. Two of the eight were finished before I started.

**The self-test.** You're one person and can't wait for a foggy full-moon night with a storm. So the test keeps you, the survivor and every real game call, but sets the sky itself for a moment:

```lua
local function sky(light, lightIn, moon, weather)
    Sense.light, Sense.lightIn, Sense.moon, Sense.weather = light, lightIn, moon, weather
```

It runs 14 steps, each inside `pcall`, so one broken game call shows as one `ERROR` line and the other 13 still run. Then it puts everything back. This only works because the numbers live in named places (lesson 26): the test can set "night" by writing one number.

**Try it.** Stand 8 to 15 tiles in front of a survivor and click "Sight self-test". Then turn your flashlight on and run it again: step 4 changes from `no light on you` to `light on you 100 of 100`.

---

## 29. Remembering a few spots instead of every zombie (v0.1.24)

**What we built.** Survivors now react only to zombies they know about. A zombie within 3 tiles is felt. Further off it has to be in front of them, near enough for the light, and with nothing in the way. A zombie behind a wall no longer sends anyone running. Standing about, they walk away early; they run only when one is close or zombies are on two sides.

**The idea: a small memory with a fixed number of slots.** A town can hold hundreds of zombies and the list changes every second, so a survivor can't keep "which zombies I've seen". The zombies have no name tag we can cheaply hold on to either. So each survivor remembers up to 6 *spots* instead: where, and when.

```lua
k = { x = {}, y = {}, t = {} }
st.zk = k
```

Three plain lists side by side: slot 2's place is `k.x[2], k.y[2]` and its time is `k.t[2]`. The table is made once per survivor and reused for good, so nothing is thrown away each second.

"Do I know about this zombie?" becomes: is it within 4 tiles of a spot I saw less than 10 seconds ago?

```lua
if t ~= nil and now - t <= within then
    local dx, dy = x - k.x[s], y - k.y[s]
    if dx * dx + dy * dy <= c2 then return true end
end
```

That one question gives three behaviours for free:
- **Clumps.** See one zombie in a group, and the rest standing by it are known too. One costly "is the line clear?" check instead of ten.
- **Memory.** Turn your back to leave, and the spot is still there for 10 seconds.
- **Forgetting.** Nothing has to be deleted. An old time simply stops passing the `<=` test, and the slot gets reused.

**Facing without asking the game 300 times.** We need "is this zombie in front of me?" for every zombie in range. Asking the game per zombie would be slow. Instead we ask twice, once for a point one tile east and once for one tile south, and that gives the two numbers of the direction they face. After that it's a multiply and an add per zombie, in plain Lua.

```lua
fx = body:getDotWithForwardDirection(x + 1, y)
fy = body:getDotWithForwardDirection(x, y + 1)
```

**What went wrong.** Two things, both in the tests, not the game.
- A count of "how often is the weather read" came out double. The test starts a fresh copy of the mod for each section, but the zombie file wasn't on its reload list, so an old copy was still alive with its own timer. Lesson: when one file starts using another, check that everything that reloads files knows about both.
- The first version picked the four nearest zombies and then checked the line to each, so three zombies standing together still cost three checks. The clump rule only helps if you ask "do I know this one now?" again just before each check. I found it by writing the test "three together = one check" before trusting the code.

**Proving the tests bite.** In a scratch copy I broke three rules on purpose: see behind you, skip the line check, never forget. Each time several tests went red. A test that stays green when the code is wrong isn't testing.

**Try it.** In `HN_Flee.lua`, change `Flee.CLUMP = 4` to `1` and run the tests. "Three zombies standing together: one line check" fails, because now each zombie is its own clump. Put it back to 4.

---

## 30. Handing a menu click the thing it was clicked on (v0.1.25)

**What we built.** "Make a zombie here" in the debug menu: right-click a tile, pick it, and one zombie appears on that tile. No more guessing where a test zombie will land.

**The idea: extra arguments ride along.** A menu option is a line of text plus a function to call later, when you click. The function needs to know *which tile*. The game's menu lets you pack extra values in when you add the option, and hands them back on the click:

```lua
sub:addOption("Make a zombie here", playerObj, onZombieHere, sq)

local function onZombieHere(playerObj, sq)
    HN.RT.zombieHere(sq:getX(), sq:getY(), sq:getZ(), playerObj)
end
```

`playerObj` and `sq` are stored with the option. Nothing runs until the click. This is the same trick as "Send nearest survivor here" one line above it, so the new option took two lines.

**Why the menu only passes it on.** The menu file does no work itself. It calls one command in the runtime file, and the console shortcut `HumanNature.zombieAt(x, y, z)` calls the very same one. One place to fix if it's ever wrong.

**Try it.** Right-click a tile 9 tiles in front of a standing survivor and make a zombie. Watch for `sees a zombie` and the walk away.

---

## 31. A window of your own, and a key the player can change (v0.1.26)

**What we built.** The test commands moved out of the right-click menu into a floating window. Press K to open or close it. The key can be changed in the game's Options, under Mods.

**The idea: borrow the game's window, describe your buttons as a list.** The game already has a draggable window with a title bar and a close button. We make our own kind of it in one line, and only add what's ours:

```lua
local Win = ISCollapsableWindow:derive("HNTestWindow")
```

`derive` means "a copy of that kind of thing, which I can add to". Anything we don't write ourselves (dragging, the title bar) still comes from the game.

The buttons are not written one by one. They are a list, and a loop builds them:

```lua
Win.ROWS = {
    { head = "Survivors" },
    { "Spawn a survivor near me", "spawn", sp = true },
    { "Remove all survivors", "removeAll", sp = true },
```

A second table says what each name does:

```lua
Win.ACTIONS = {
    spawn = function(win, p) HN.RT.spawnNear(p) end,
```

To add a button later you add one line to each table. No layout maths: the loop places them two to a row.

**The key.** The game keeps a list of keys that mods ask for, shows them in Options, and saves them. We ask for one and read it when a key is pressed:

```lua
keyOption = options:addKeyBind("testWindow", "Open or close the test window (debug tools)", Win.DEFAULT_KEY, ...)

function Win.onKeyPressed(key)
    if key ~= Win.key() then return end
```

That first line of `onKeyPressed` matters for speed: it runs on every key you press in the game, so it must do almost nothing unless it's our key.

**Picking a tile.** A window button can't know which tile you mean, because your mouse is on the button. So the button "arms" the game's own tile cursor (the same one the game's Horde Manager uses), and the next click on the ground comes back to us with the tile.

**What went wrong.** The test file hit a hard limit of Lua itself: one chunk of code can only have 200 named local things. The big test file is at that limit. So the window got its own small test file, which is tidier anyway. And a button that breaks used to still say "Last: (its name)" as if it had worked; now the status line says it failed.

**Try it.** In `HN_TestWindow.lua`, add `{ "Say hello", "hello" },` to `Win.ROWS` and `hello = function() return "Hello!" end,` to `Win.ACTIONS`. Reload, press K: a new button, and the status line says `Last: Hello!`.

---

## 32. Tuning by feel: change the number, not the code (v0.1.27)

**What we built.** After the first real test, survivors were too jumpy around zombies and seemed to forget one was near. Now they leave later, run later, remember longer, and turn to watch where the zombies were once they stop.

**The idea: every "how much" has a name at the top of the file.** Three of the four changes were one number each:

```lua
Flee.RADIUS = 5           -- walking somewhere: a known zombie this close makes them leave
Flee.IDLE_RADIUS = 7      -- standing about: they leave this early
Flee.RUN_DIST = 3         -- nearest known zombie within this: run
Flee.MEMORY_MS = 20000    -- a known spot lasts this long unseen
```

No rule was rewritten. This is why lesson 26 mattered: if `10` had been typed straight into the middle of the code in three places, "make them less jumpy" would have been a hunt.

**The one real fix: looking back.** "They forget a zombie is near" was not the memory running out. A survivor walked 12 tiles away and stopped *with their back to the zombie*. Eyes are on the front (lesson 20), so they truly couldn't see it any more. The fix is what a person does: stop, turn round, watch.

```lua
if rec.goalX == nil and not st.zFaced then lookBack(body, st, now, x, y) end
```

`rec.goalX == nil` means "not walking anywhere". `st.zFaced` is a little flag so they turn once per stop, not every second.

**What went wrong.** One test started failing after memory went from 10 s to 20 s. The test hadn't changed. An earlier part of it left a zombie in the survivor's memory, and with the longer memory it was still there when the next part began, so "sees a zombie" was never said a second time. Tests that share one survivor carry memories from one part to the next, just like the game. The fix was to give that part a fresh memory.

**Try it.** Set `Flee.IDLE_RADIUS = 20` and place a zombie 15 tiles in front of a standing survivor with the test window. They'll walk off at once. Put it back to 7.

---

## 33. Two doors instead of one: how to stop a switch from flickering (v0.1.28)

**What we built.** A third pace. Survivors walk, run or sprint. A zombie within 3 tiles means sprint. They keep sprinting until it is 6.5 tiles off, then ease to a run, and later to a walk. Plus the awkward cases: jumped from behind, cornered against a wall, zombies on several sides.

**The idea: the way in and the way out are different numbers.** Suppose the rule were "sprint under 3 tiles, stop over 3". A zombie hovering at 3 tiles would flip the survivor between sprint and run every second. So there are two numbers:

```lua
Flee.SPRINT_DIST = 3      -- nearest known zombie within this: sprint
Flee.SPRINT_OUT = 6.5     -- ... and keep sprinting until it is this far off
```

And the rule asks what they are doing *now* before deciding:

```lua
if cur >= 2 and want < 2 and best2 < Flee.SPRINT_OUT * Flee.SPRINT_OUT then want = 2 end
```

In words: "already sprinting, and the zombie isn't 6.5 tiles off yet? Keep sprinting." Between 3 and 6.5 tiles the answer depends on where you came from. A heating thermostat works the same way: on at 19 degrees, off at 21, so it doesn't click on and off at 20.

**One step at a time.** The pace is a number: 0 walk, 1 run, 2 sprint. Going down, the code only ever does `cur - 1`. So a sprint can't drop straight to a walk, with no special rule saying so.

**A door left for later.** You said tiredness waits until survivors have stats. So there is one tiny function that today always says yes:

```lua
function Flee.canSprint(body, rec, st)
    return true
end
```

Everything that wants to sprint asks it first. When stats arrive, only this function changes. A test already swaps it for "no" and checks they run instead, so the door is known to work before anything is behind it.

**What went wrong.** A crash on the first run: `attempt to compare number with nil`. A survivor who had only ever walked had no pace stored yet, and the code asked "is nil at least 2?". Lua won't compare nothing with a number. The fix is the `or 0` habit: `local p = st.fleePace or 0`. And one test expected "runs from 2 zombies" when the survivor honestly only knew of one: the other was behind them until they turned to leave. The test was wrong, not the game.

**Try it.** Set `Flee.SPRINT_OUT = 3` (same as the way in) and run the tests. "3.1 tiles: ... a sprint is held" fails. That failing test is the flicker.

---

## 34. A job that takes six seconds, done one second at a time (v0.1.29)

**What we built.** A "Chase test" button. It makes a zombie in front of a survivor, points it at them, waits six seconds, and tells you whether it came. The whole chasing design depends on that answer, so we ask the real game before building anything on it.

**The idea: you can't wait in the game.** In a normal program you might write "do this, wait 6 seconds, check". In the game there is no "wait": if our code stopped for 6 seconds, the game would freeze for 6 seconds. Code has to finish in a blink and come back later.

So the test writes itself a note and leaves:

```lua
Chase.test = { zombie = zombie, body = body, name = Store.fullName(rec), say = say,
               startAt = now, pointAt = now, startD = d, points = 0 }
```

The once-a-second watchdog (lesson 3) then looks for a note:

```lua
if Chase.test ~= nil then HN.tryOnce("chase.test", Chase.testStep, now) end
```

Each second, `testStep` reads the note, does one small thing (point the zombie again, or give the verdict), and leaves again. When the test ends, the note is thrown away: `Chase.test = nil`. With no note, that line costs one "is it nil?" check and nothing else. This note-and-come-back pattern is how nearly everything slow is done in a game. A survivor's walk works the same way.

**Guarding the awkward endings.** A test that lasts 6 seconds can be interrupted. The zombie can die. The survivor can leave. You can click the button twice. You can load another save. Each of those has its own line in the code and its own test, because a note left behind forever would block the button for good.

**What went wrong.** Two things, both about text, not logic.
- Lua read `end)()` on one line and `(function()` on the next as one long call and refused the file ("ambiguous syntax"). A semicolon after the first one fixes it. Lua almost never needs semicolons; this is the one place it does.
- Some of the mod's files use Windows line ends and some don't, so my first scripted edit to one file found nothing to change and stopped. Nothing was half-done, because the script checks every piece is there before it writes.

**Try it.** Turn the Invisible cheat on, spawn a survivor, open the test window (K) and click "Chase test: does a zombie come?". In six seconds you get OK or FAIL over your head. Either answer is useful.

---

## 35. When the test is wrong, not the game (v0.1.30)

**What we built.** Two fixes from reading your console after the first chase test. The test said FAIL twice, but the log showed the zombie *did* go for the survivor. And the same log showed a small old bug in walking.

**Reading a log line by line.** These three lines tell the whole story:

```
pointed the zombie at Mavis Sheridan, 8 tiles apart, zombie in ZombieIdleState
pointed the zombie at Mavis Sheridan, 7 tiles apart, zombie in ClimbOverFenceState
Mavis Sheridan walks away from 1 zombie(s) toward 10901,9819
```

Line 1: standing idle. Line 2: three seconds later it is climbing a fence to get to her. That is a yes. Line 3: Mavis saw it coming and left. The test then measured the gap between them, which had not shrunk, and said FAIL.

**The idea: measure one thing at a time.** The question was "does the zombie come?". The test measured "is the gap smaller?", which is a mix of two things: what the zombie did and what the survivor did. Good tests hold everything still except the thing being asked about. So now the survivor is held in place for the ten seconds, and the zombie's walk is measured to the spot where she stood:

```lua
local d = math.sqrt(HN.dist2(t.sx, t.sy, zombie:getX(), zombie:getY()))
```

`t.sx, t.sy` are written down once, at the start. They don't move even if she does.

**That is why the test printed what the zombie was doing.** A bare "FAIL" would have sent us hunting for a problem in the game. Because every line also said which state the zombie was in, one look showed the game was fine and the ruler was bent. When you build a check, make it say what it saw, not only its verdict.

**The second find: judged too soon.** Your log had `walks away from 1 zombie(s)` and `is stuck, retry 1` at the very same moment. The once-a-second pass gave the order to leave, and later in that same pass asked "has she got anywhere?". She hadn't taken a step yet, so the answer was "stuck", and she went looking for a door before even trying to walk. The fix is a tiny wait:

```lua
local gameGaveUp = st.still >= 1 and d > Walk.FAIL_D and now - (st.orderAt or 0) >= Walk.ORDER_GRACE_MS
```

"Don't ask if an order failed in the same breath that gave it."

**What went wrong on the way.** My first wait was 1.5 seconds. Seven older walking tests failed: they rely on a truly blocked survivor being noticed fast. So the wait became a tenth of a second, just enough to skip the pass that gave the order. The old tests told me the first number was too greedy. That is what they are for.

**Try it.** Run the chase test again with Invisible on. This time it holds the survivor still and takes ten seconds.

---

## 36. Same symptom as before? Try the same cure (v0.1.31)

**What we built.** The chase test now has a second way to get a zombie moving, and tells you which one worked.

**What your log said.** Three tests. One passed: there was a wall between them, the zombie found a route, walked 2.4 tiles and started thumping a door. Two failed: open ground, nothing in the way, and the zombie stood idle the whole ten seconds. You put it well: the idle state blocks it, and it shouldn't.

**The idea: we had met this before.** Back in v0.1.3 our own survivors sat idle a few tiles from an open goal. The game has two ways to walk: a *route finder* for when things are in the way, and a simple *straight-line walk* for when the path is clear. The straight-line one is where bodies got stuck in idle. The cure then was one push after every order:

```lua
zombie:setVariable("bPathfind", true)
zombie:setMoving(false)
```

In words: "use the route finder, even though the line is clear." A zombie on open ground failing while one behind a wall succeeds is the same pattern, so the same push is the first thing to try. Recognising an old problem in new clothes saves a lot of digging.

**Let the test answer the question.** I'm fairly sure, not certain. So the test doesn't just switch to the push. It tries the plain way for 4 seconds, and only if the zombie hasn't moved does it push, and the last line says which happened:

```
... plain pointing was enough)
... it needed the route-finder push)
```

One click now tells us which rule the real chasing code needs, on whatever ground you happen to be standing on.

**Try it.** Run the chase test twice: once with the survivor facing open ground, once facing a fence or wall. Compare the endings of the two verdict lines.

## 37. A list with a fixed number of seats (v0.1.32)

**What we built.** Zombies now notice survivors and walk after them. They don't bite yet. A zombie notices a survivor within 10 tiles by day (6 at night) if the survivor is in front of it with nothing in the way, or within 3 tiles from any side. Someone running is noticed from 15 tiles. The zombie gives up after 10 seconds without a clear line, or past 20 tiles.

**The idea: seats, not a growing list.** At most 40 zombies may chase at once. So the list has 40 numbered seats, made once and used again and again. A zombie takes the first empty seat; when it gives up, the seat is emptied:

```lua
for s = 1, Chase.MAX do
    if cZ[s] == nil then
        cZ[s], cId[s], cName[s] = zombie, rec.id, Store.fullName(rec)
        slotOf[zombie] = s
        total = total + 1
        return true
    end
end
return false
```

`cZ`, `cId` and `cName` are three plain tables that share seat numbers: seat 5's zombie, seat 5's survivor, seat 5's name. No new table is made per zombie, so the game never has to clean up after us, and the list can't grow without limit however many zombies are about.

**A second table for fast answers.** "Is this zombie already chasing?" would mean looking through all 40 seats. `slotOf[zombie]` answers in one step: a table can use the zombie itself as the key. The price is that both tables must always be changed together, so only two small functions (take a seat, leave a seat) ever touch them.

**Nothing is written on the zombie.** Everything we know about a chase lives in our own tables. When we stop pointing a zombie, the game simply has it back, with no leftovers.

**What went wrong.** All the new checks passed first time, which proves little. So I broke each rule on purpose, one at a time, and ran the checks again. Twenty-eight of thirty breaks were caught. One of the other two turned out to be a rule the code guards twice, so breaking one guard changed nothing. The last was a real hole: with "survivors take turns" removed, the check still passed, because the first survivor took the zombie and the second had nothing left to look at. A wall in that check fixed it. A check that can't fail isn't checking anything.

**Try it.** Open the test window, make a zombie about 8 tiles behind a standing survivor, facing them, and keep yourself out of its sight (Invisible on). Watch the console for `a zombie notices` and, once it is within 3 tiles, the survivor sprinting off.

## 38. When the game won't tell you, make a steady answer of your own (v0.1.33)

**What we built.** A zombie now notices a survivor as far as it would see you: by the world's Sight setting (Eagle, Normal, Poor, or random), with the game's own sums for dark, rain and fog. Eagle sees 20 tiles, Normal 20 by day and 15 at night, Poor 10.

**The snag.** With a random Sight setting, the game rolls a sight for every zombie and keeps it inside the zombie. A mod can only look at that number in debug mode. In a normal game, asking for it throws an error.

**The idea: a steady answer from something we can read.** Every zombie has an id number, and that we may read. The `%` sign gives the remainder after dividing:

```lua
if s == 4 then return zombie:getID() % 3 + 1 end
if s == 5 then return zombie:getID() % 2 + 2 end
```

`id % 3` is always 0, 1 or 2, so adding 1 gives 1, 2 or 3: Eagle, Normal or Poor, spread evenly, like the game's roll. And the same zombie always gives the same answer, so we never have to store anything for it. It isn't the game's own hidden roll for that zombie, but nobody can see that roll anyway.

**Ask only when it matters.** Reading the id is a call into the game, so it is skipped whenever the answer can't change anything: within 10 tiles every kind of zombie sees you, and with a fixed setting every zombie is the same kind.

**What went wrong.** One old check failed after the change: it counted how often a zombie's facing was read, and the zombie 14 tiles away, which used to be out of range, was now in range and got read once more. The count was right; the check's starting point was stale.

**Try it.** Start a world with Zombie Lore, Sight set to Poor, and another with Eagle. Stand a survivor 15 tiles in front of a zombie in each. Only the Eagle one should give `a zombie notices`.

## 39. Remember when, not how far (v0.1.34)

**What we built.** A chasing zombie no longer gives up at a set distance. Like the game's own zombies, it remembers. Each look (every 2 seconds) asks: can it sense its survivor right now? If yes, it notes the time and the spot. If no, it walks to the last spot it noted, and once too long has passed it forgets. "Too long" is the world's zombie Memory setting: about 26 seconds for Long, 17 for Normal, 10 for Short, half a second for None.

**The idea: store a time, compare later.** There is no countdown running anywhere. We only write down the moment it last sensed them:

```lua
if HN.dist2(zx, zy, bx, by) <= sense * sense and body:CanSee(zombie) == true then
    cSeen[s] = now
    cLX[s], cLY[s], cLZ[s] = bx, by, body:getZ()
end
if now - cSeen[s] >= cMem[s] then
    drop(s, "it forgot them")
```

`now - cSeen[s]` is "how long ago". A timer that ticks down would need work every moment; a saved time costs nothing until someone asks. Most timers in Human Nature are built this way.

**Two facts saved together.** The spot is saved in the same breath as the time, so the two always belong together: "at this moment, they were here." Once the zombie can't sense them, the spot stops moving, and that is where it goes. Hide round a corner and it comes to the corner, not to you.

**Cheap check first.** The distance sum is plain math; the line check asks the game and costs more. Because of how `and` works, the line check is not even run when the distance already says no.

**What went wrong.** Nothing broke this time, so I broke it myself: fourteen rules changed one at a time, and the checks caught every one.

**Try it.** Let a zombie notice a survivor, then send the survivor round a building. Count the seconds until `a zombie loses ... (it forgot them)`. Then try a world with Memory set to Long.

## 40. A safety net under the clever rule (v0.1.35)

**What we built.** One extra rule: a zombie more than 80 tiles from its survivor, in a straight line, is let go at once.

**The idea: a backstop.** Memory is the real rule, and it should always end a chase by itself. But "should always" is how bugs get in: one missed case and a zombie follows someone for ever. So under the clever rule sits a blunt one that needs nothing to go right:

```lua
if gap2 > Chase.LOSE_DIST * Chase.LOSE_DIST then
    drop(s, "too far") -- the safety net: never locked on for good
elseif now - cSeen[s] >= cMem[s] then
    drop(s, "it forgot them")
```

It is checked first, and it uses a number we had already worked out, so it costs nothing. If you ever see `(too far)` in the console, it tells us the memory rule let one slip, which is worth knowing.

**Why no square root.** `gap2` is the distance squared. Comparing it with 80 x 80 gives the same answer as comparing the distance with 80, without the slower square-root sum. You will see `dist2` all over the mod for this reason.

**Try it.** Open `HN_Chase.lua`, find `Chase.LOSE_DIST = 80`, and think about what 15 would do: zombies with Eagle sight would notice at 20 tiles and be dropped the same moment.

## 41. Reading your own code looking for trouble (v0.1.36)

**What we built.** Nothing new. You asked for a second look at the zombie sight rules, and it found four real problems. All four passed every check we had, because the checks only asked the questions I had thought of.

**1. The front of the queue never moved.** Each look tried the three nearest zombies. If those three could never notice (backs turned, behind a wall), they were tried again and again, and a fourth zombie in plain view behind them was never asked. Now every other look starts past the ones tried last time:

```lua
local sweep = st.cSweep == true
st.cSweep = not sweep
local floor2 = 0
if sweep and st.cFloor2 ~= nil then floor2 = st.cFloor2 end
```

`st.cSweep` flips between true and false on each look: one look for the nearest, one for the next ones out. Whenever you take "the first few" of a list, ask what happens to the rest.

**2. The clock kept running while the game was paused.** We count real seconds. Pause for a minute, and on return every zombie had "not seen her for a minute" and forgot at once. Now a long gap between passes is added back.

**3. Two rules for the same thing.** To notice a survivor, a zombie had to face them. To keep sensing them while following, it didn't. Same question, two answers. Now both use one rule.

**4. Old notes left lying about.** A zombie waiting at the last spot kept the note of where it stood at its last pointing. When it saw the survivor again, the mod read that stale note as "it hasn't moved" and gave it a push it didn't need. Now the note is wiped while it waits.

**The habit.** For each rule, ask: what if this runs for ever? What if time jumps? Is the same question answered somewhere else, differently? What does this value hold after a long wait? Those four questions found all four.

**Try it.** Pause the game for half a minute while a zombie is after a survivor who is out of its sight. On return the console should not say `it forgot them` straight away.

## 42. A clock of our own (v0.1.37)

**What we built.** Four things from your calls. A zombie eating a body sees half as far. While zombies are in their inactive time of day, a zombie's look only works one time in four. Zombie memory now runs faster when you fast-forward, like the game's. And a pause no longer wipes what a survivor knows about zombies.

**The idea: don't trust the wall clock.** Until now every timer asked the computer "what time is it?". That clock keeps running while the game is paused, and it doesn't speed up when the game does. So zombie memory now has its own clock, a plain number we add to ourselves:

```lua
if idle > 0 and idle <= Chase.PAUSE_MS then
    local speed = getGameTime():getTrueMultiplier()
    if speed < 1 then speed = 1 end
    clock = clock + idle * speed
end
```

`idle` is the real time since the last pass. Normally that's about a second, and we add it times the game speed (1, 5, 20 or 40). If it's more than 3 seconds, no pass ran: the game was paused, and we add nothing. One small sum fixes both problems.

**Rolling a die.** "One time in four" is one line:

```lua
return ZombRand(100) < Chase.INACTIVE_CHANCE
```

`ZombRand(100)` gives a whole number from 0 to 99. A quarter of those are under 25.

**Find the cheap source.** Whether a single zombie is inactive is hidden inside the zombie, like its sight. But reading the game's code showed every zombie gets the same answer from one place, the game clock, and that place a mod may ask. Before working round a locked door, check where the value comes from.

**What went wrong.** Nothing broke. Thirteen rules were broken on purpose, one at a time, and the checks caught all thirteen.

**Try it.** With a zombie after a survivor who is out of its sight, press fast-forward. `it forgot them` should come in a few seconds instead of seventeen.

## 43. The cheapest code is the code you don't write (v0.1.38)

**What we built.** Survivors have footsteps. Walk, run or sprint, you hear the game's own human step sound, in time with their feet.

**The idea: let the game do it.** The first thought is code: measure how far each survivor moved, work out when a foot lands, play a sound. That runs many times a second for every survivor. But the game already knows when a foot lands, because it is playing the animation. An animation rule file can carry timed events, and one kind of event plays a sound. So the footsteps are six small blocks of text in three files, and no Lua at all:

```xml
<m_Events x_name="...">
	<m_EventName>PlaySound</m_EventName>
	<m_TimePc>0.2</m_TimePc>
	<m_ParameterValue>HumanFootstepsCombined</m_ParameterValue>
</m_Events>
```

`m_TimePc` is how far through one stride the event fires: 0.2 is one fifth of the way, where the first foot lands. The second block says 0.65, the other foot. These are the same times the player's own walk uses.

**The one line of Lua.** The step sound changes with the ground, the shoes and the pace. A zombie only gets those three dials when it takes its first zombie footstep, and ours never take one. So each body gets them once, when it is built:

```lua
function Body.stepSound(body)
    HN.tryOnce("body.stepSound", function()
        body:addFootstepParametersIfNeeded()
    end)
end
```

It has its own guard. If that call ever breaks, bodies are still built and the only loss is a plainer step.

**Why it works.** Every character in the game, zombie bodies too, listens for the `PlaySound` event and plays the named sound from where it stands. We found that by reading the game's code before writing anything, which is how a day of code became a few lines of text.

**What went wrong.** A new test section would not load: `ambiguous syntax`. In Lua, a line that starts with `(` can be read as a call on the line before. The section above ended with `end)()` and needed a `;` after it. The old notes warned about this, and it still bit.

**Testing text files.** The tests now open the three rule files and count the step events, so nobody can delete one by accident. Breaking a file on purpose made the test fail, which is how we know it looks.

**Try it.** Open `HN_HumanWalk.xml` and change `0.65` to `0.3`. In game the walk will sound like a limp: two quick steps, then a gap. Change it back.

## 44. One door for everything, and a test that can't be fooled (v0.1.39)

**What we built.** Zombies hear survivors. A survivor who walks, runs or sprints makes real game noise, and the game's own zombies walk to it. A group standing close shares one noise. And there is a noise test button that proves zombies came because they heard.

**The idea: one door.** Every noise a survivor will ever make goes through one function, with one table saying how far each kind carries:

```lua
Sound.RADIUS = { walk = 7, run = 11, sprint = 14, shout = 30 }

function Sound.make(body, rec, st, kind, now, x, y, z, shared)
    local radius = Sound.RADIUS[kind]
    if radius == nil then return nil end
    ...
    addSound(nil, math.floor(x), math.floor(y), math.floor(z), radius, radius)
```

A table used like this is a lookup: `Sound.RADIUS["run"]` gives 11, and a kind that isn't in it gives `nil`, which we check for. When shots and screams come later they are one new row each, and the rules (no source, whole tiles, the console line) can't be forgotten, because there is only one place that makes noise.

**Why `nil` for the source.** The game marks a noise "made by a zombie" when its source is a zombie, and zombies ignore those. A survivor's body is a zombie underneath. Passing the body would have made every survivor silent, with no error anywhere. That came from reading the game's code first.

**A test that can't be fooled.** Your worry was right: in a normal game a survivor sees a zombie and flees, the zombie follows, and you can't tell if it heard or saw. So the test takes away everything except the one thing asked about. The survivor is held still, zombies are not allowed to notice them by sight, one shout is made, and each zombie's distance to the noise is written down before and after:

```lua
local closer = tD[i] - math.sqrt(HN.dist2(t.x, t.y, zombie:getX(), zombie:getY()))
if closer >= Sound.TEST_CAME then came = came + 1 end
```

A zombie that got a tile nearer can only have heard it.

**What went wrong.** The group rule was: "if someone within 5 tiles just made this noise, don't make it again". A lone walker was silent every other time. Why? Two seconds later, the noise "someone just made" was their own. The fix was to write down whose noise each one is, and skip your own:

```lua
if t ~= nil and gId[s] ~= id and now - t <= Sound.GROUP_MS ...
```

A test found it before the game did: "still walking: noise every 2 s". When you write a rule about "others", make sure "others" can't mean yourself.

**Try it.** In `HN_Sound.lua` change `shout = 30` to `shout = 5` and run the noise test with zombies 10 tiles off. It should say it was not run, because nobody is in reach. Change it back.

## 45. Being told, instead of asking (v0.1.40)

**What we built.** Survivors hear. A shot, a shout or your footsteps behind a standing survivor makes them turn toward it. They hear through walls and floors by the game's own rules.

**The idea: events.** So far almost everything asked questions on a timer: "any zombies near? where is the player?". Hearing can't work that way, because a noise is gone in a blink. Instead the game tells us. It has a list of moments mods can sign up for, called events, and one of them fires for every noise:

```lua
Sound.onWorldSound = function(x, y, z, radius, volume, source)
    HN.tryOnce("sound.listen", listen, x, y, z, radius, volume, source)
end
Events.OnWorldSound.Add(Sound.onWorldSound)
```

`Add` hands the game a function. From then on the game calls it, with the facts as arguments, every time something makes noise. We never ask.

**Keep the listener tiny.** The game can call it many times a second, so it only writes the noise in a short list of 8 reused slots and leaves. It does nothing for any survivor.

**A ticket number for "anything new?".** Each survivor still needs to find out, once a second, whether there is news. Looking through the list would be wasted work when nothing happened. So the list has a counter that goes up by one with every noise, and each survivor remembers the number they last saw:

```lua
local last = st.hSeq
if last == Sound.seq then return end
st.hSeq = Sound.seq
```

Same number, nothing new, done: one compare. It is the ticket machine at a deli counter. This trick works anywhere many readers share one list.

**Don't ask a question whose answer can't matter.** Walls muffle noise, and finding out which rooms the noise and the listener are in costs game calls. But the worst a wall can do is make a noise count as about two thirds further away. So if a noise is close enough to be heard even then, we skip the room lookup. Only a noise near the edge of its reach pays for it.

**What went wrong.** Nothing broke this time. Sixteen rules were broken on purpose, one at a time, and a check caught each one.

**Try it.** In `HN_Sound.lua` change `Sound.EARS = 1.5` to `3`, then walk up behind a survivor. Now they hear you from twice as far. Change it back.

## 46. A baseline with two knobs (v0.1.42)

**What we built.** Survivors hear zombies they can't see, and what they do depends on what the sound tells them. Footsteps could be anyone, so they turn and look. A growl is a zombie for sure, so if it feels close they walk away. A wall makes it feel further off.

**The idea: decide now where the future plugs in.** You said traits will change all this later, so today is only a baseline. The trap is to scatter "4 tiles" through the code and hunt for every copy later. Instead the two things a trait could change each live in one small function:

```lua
-- This survivor's nerve: how close a sure zombie must feel before they walk away.
function Sound.nerve(body, rec, st)
    return Sound.MOVE_AT
end
```

Today it returns the same number for everyone. A brave survivor will return 0 one day, a nervous one 8, and nothing else changes. `Sound.dull` is the other knob: how well they hear. A function that "just returns a number" looks pointless. It is a door left in the wall.

**The idea: turn a messy fact into one number.** Walls, floors, crowds: each changes how worried they should be. Rather than a rule for every mix, everything is folded into one number, the felt distance, and the reactions only look at that:

```lua
local felt = math.sqrt(hF[c]) * wall + math.abs(z - zz[i]) * Sound.FLOOR
```

Real distance, times 1.5 for a wall, plus 3 tiles a floor. A new kind of muffling later only has to change this one line.

**Cheap stand-ins.** Counting the real walls between two spots means asking the game about every tile on the line. Asking "which room is each in, and which building?" is two to four questions, and answers "none, one or two walls" well enough.

**What went wrong.** An old test broke: a survivor smashing a window dropped it and walked off, because a zombie growled nearby mid-swing. The test was right and the new rule was missing a case, so now they finish the swing first. Old tests are worth keeping for this: they catch what a new feature does to an old one.

**Try it.** In `HN_Sound.lua` make `Sound.nerve` return 0. Now nobody walks away from a growl; they only turn. That is your first "trait". Change it back.

## 47. A bug that was a number (v0.1.43)

**What happened.** You cleared all zombies with the debug tools and the survivors went too.

**Why.** A survivor's body is a zombie underneath, so "remove all zombies" removes it. The person was never lost: the mod keeps people in its own records, and the body is only a costume. The console showed the mod noticing and building a new body. But it waited 5 seconds first, and 10 the next time, so to you they had vanished.

**The fix is one number.** That wait was written long ago for a different problem (another mod deleting bodies every quarter second, where rebuilding at once made things worse). So the first loss now waits 1 second, and the longer waits only start if the new body is taken again straight away:

```lua
local wait = RT.backoff[id] or RT.REBUILD_QUICK
RT.retryAt[id] = now + wait * 1000
local nextWait = wait * 2
if RT.backoff[id] == nil then nextWait = RT.REBUILD_FIRST_WAIT end
```

`RT.backoff[id] or RT.REBUILD_QUICK` reads: "the wait we stored for this person, or, if there is none, the quick one". `or` gives the first thing that isn't nil. This pattern, waiting longer each time something keeps failing, is called backing off.

**The lesson.** An old safety rule can become today's bug. The rule was still right for the case it was made for, so we kept it and only changed when it starts.

**Try it.** Clear all zombies twice within a few seconds. The first time survivors are back in a second; the second time it takes five.

## 48. An old shortcut meets a new feature (v0.1.44)

**What happened.** A survivor inside a building sprinted away from a zombie that was outside the wall. You guessed they saw it through the wall. The console said otherwise: there was no `sees a zombie` line before `sprints from 1 zombie(s)`.

**Reading a log for what is missing.** Every way of knowing about a zombie prints its own line, except one. The oldest rule, "a zombie within 3 tiles is felt from any side", printed nothing and checked nothing:

```lua
if d2 <= Flee.FELT * Flee.FELT then return true end
```

That one line was written before survivors had ears, as a cheap stand-in for "you'd hear it right behind you". It never asked about walls. Once real hearing existed, with walls and all, the stand-in was simply wrong.

**The fix.** Feeling a zombie now asks the same question sight asks, "is there a clear line?", and prints a line of its own so the next log can't hide it:

```lua
clear = body:CanSee(zo[i]) == true
...
HN.log(Store.fullName(rec) .. " feels a zombie right beside them, " .. ...)
```

A zombie that close behind a wall is left to their ears, which already know about walls.

**The lesson.** When you add a real system, go back and look for the stand-ins it replaces. We removed one for zombies ("a runner is heard at 15 tiles") and missed this one for survivors. And give every rule a console line: a rule that acts silently is the hardest bug to find.

**Try it.** Stand a survivor against the inside of a wall and make a zombie just outside. Before: a sprint. Now: `hears ... through a wall`.

## 49. Think first, then walk (v0.1.45)

**What happened.** You sent a survivor into the next room. She walked at the wall nearest the goal, stood there, and only then went round by the open door.

**Why.** The mod already had a planner that knows rooms and doors. But it was only asked after a walk got stuck. Until then the game's own route was trusted, and for a zombie body that route goes through anything a zombie can bang on: a window, a shut door. So the "route" ended at a window.

**The fix is about when, not what.** The planner didn't change. The order did:

```lua
HN.tryOnce("walk.stairsVia", addStairsVia, body, rec)
if planFirst(body, rec, st, why ~= "flee") then return end
HN.tryOnce("walk.path", issuePath, body, rec, st)
```

Plan first; only then give the walk order. `planFirst` returns true when the building is still being worked out, and then we `return` early: no walk order yet. `why ~= "flee"` is a yes-or-no value made on the spot: everyone waits that half second except someone running from a zombie.

**The idea: an early return.** `if ... then return end` at the top of a job means "not yet, leave". It keeps the rest of the function simple, because below that line the thing you needed is always there.

**Cheapest question first.** Planning every walk would be wasteful, so the first question is nearly free: are the start and the goal in the same room? If yes, stop there. Most walks end at that line.

**What went wrong.** The planner only knew doors and windows. Once every walk was planned, two rooms joined by a doorway with no door looked unconnected, and the plan would have gone out the front door and in by a window. So openings with no door are now on the map too. A change in *when* something runs can show a hole that was always there.

**Try it.** In the console: `HumanNature.routeMap()` while standing in a house. It lists every door and window the survivors know about, and counts the openings.

## 50. Five minutes of nothing (v0.1.46)

**What happened.** A zombie and a survivor stood in the same laundry for over five minutes and neither noticed the other. Then the zombie turned, noticed her, shuffled over, and only when it was 6 tiles off did she hear it and leave.

**Why.** Every rule was doing its job. She sees what is in front of her, and she was facing the corner. She hears footsteps, and the zombie was standing still. The zombie sees what is in front of it, and it was facing away too. Nothing was broken. The picture was wrong: real people don't stare at a wall for five minutes.

**Reading time off a log.** The number before each console line is the frame, 60 a second. `19080 a zombie notices` minus `120 body built` is about 316 seconds of silence. `20280 hears footsteps` is 20 seconds after the zombie noticed. Subtracting two frame numbers is the quickest way to see where time went.

**The fix: a timer inside a timer.** Her look already runs once a second or two. One look in every 6 seconds now ignores which way she faces:

```lua
local round = false
if not back and rec.goalX == nil and now >= (st.zRoundAt or 0) then
    round = true
    st.zRoundAt = now + Flee.ROUND_MS - SLACK
end
```

`st.zRoundAt` is "the time of my next look round". Storing the next time, not the last time, makes the check one compare. `(st.zRoundAt or 0)` means a brand-new survivor looks round straight away.

**Second fix: where matters, not only how far.** She used to leave only when a zombie came within 7 tiles. A zombie in the same room has nothing between it and her, so now that counts sooner, within 15.

**Third fix: the slow zombie.** After noticing, an idle zombie often stood for 2 to 3 seconds before a backup rule got it moving. That backup now fires with its first order.

**The lesson.** When every rule is right and the result is still wrong, a rule is missing. Ask what a real person would have done in those five minutes.

**Try it.** In `HN_Flee.lua` change `Flee.ROUND_MS = 6000` to `60000` and stand a zombie behind a survivor. She won't notice for up to a minute. Change it back.

## 51. Two numbers multiplied behind your back (v0.1.47)

**What happened.** A zombie stood idle behind a wall, growling. You could hear it. The survivor next to the wall could not.

**Why.** Two rules that each looked fine. One: a growl is heard within 4 tiles. Two: a wall makes a sound feel 1.5 times as far. Put together, a growl through a wall was only heard within 4 / 1.5, about 2.7 tiles. Nobody chose 2.7. It fell out of two other numbers.

**The fix.** The growl now carries 8 tiles, so through a wall about 5:

```lua
Sound.GROWL_R = 8           -- a zombie's growl is heard this far (felt distance)
Sound.GROWL_CHANCE = 35     -- a zombie growls this often, in 100 looks
Sound.CLOSE_R = 4           -- a moving zombie this close is known for a zombie by its shuffle
```

The order they are tried in matters, so the code reads like the rule:

```lua
if felt <= growl and ZombRand(100) < Sound.GROWL_CHANCE then
    what = Sound.WHAT_ZOMBIE
elseif moving and felt <= close then
    what = Sound.WHAT_ZOMBIE
elseif moving and felt <= steps then
    what = Sound.WHAT_STEPS
end
```

`if ... elseif ... elseif` tries each line top to bottom and stops at the first that is true.

**Making chance testable.** A rule with a dice roll is hard to test: sometimes it passes, sometimes not. The tests swap the dice for a loaded one, a function that always says "growls" or always says "quiet", so each check gives the same answer every run.

**The lesson.** When numbers combine (a range times a wall factor times the weather), work out the worst mix by hand before trusting any one of them.

**Try it.** Work out how far a growl is heard through two walls in heavy rain: 8 tiles, divided by 2 for the walls, times 0.67 for the rain.

## 52. Is the fence worth it? (v0.1.48)

**What happened.** A survivor hopped a fence when walking round its end was 3 tiles further.

**Why.** Nobody was choosing. The game walks a zombie body over any low fence in its way, and there is no switch for that.

**What we built.** A tile or two before a fence, the survivor compares two numbers and takes the smaller:

```lua
local walk = extra
if st.fleeing then walk = extra * 2 end
if walk > Walk.COST_FENCE then
    -- climb: leave the walk alone
    return
end
st.detour = { ax = ax, ay = ay, bx = bx, by = by, z = z, n = 1 }
```

`extra` is how many tiles walking round adds. `Walk.COST_FENCE` is 4: a hop is "worth" 4 tiles of walking. Scared people count every extra tile twice, so they hop more.

**The idea: turn a choice into one comparison.** "Should I climb?" sounds like a hard question. Give each answer a price in the same unit (tiles) and it becomes `if a > b`. Every later reason to climb or not (tired, hurt leg, carrying a lot) is just a number added to one side.

**The idea: do nothing as an answer.** When the hop wins, the code changes nothing and returns. The game was already going to hop. Only the walk-round case does any work.

**Look cheap, think rarely.** Four times a second a walking survivor looks at up to 3 squares ahead: "is there a fence?" Only when the answer is yes does the bigger job run (walking along the fence looking for its end), and then not again for 3 seconds.

**What went wrong.** Nothing broke this time, but the first idea was to read the route the game had planned and look for fences on it. The game keeps that route private, so a mod can't read it. Looking at the ground just ahead was the way that was open.

**Try it.** In `HN_Walk.lua` set `Walk.COST_FENCE = 0`. Now nobody ever walks round. Set it to 20 and they walk a long way to avoid a hop. Put it back to 4.

## 53. Ask twice before you give up (v0.1.49)

**What happened.** On the way to a door a survivor hopped a fence, stood for a second, and then climbed in by a window instead. The door was fine.

**Why.** One rule did two jobs. "Standing still far from where you're going" meant both "the walk stalled" and "that door can't be reached". After a hop the game sometimes drops the walk, so she stalled, and the door got the blame and was struck off for the whole walk.

**The fix: remember what you already retried.**

```lua
if rec.viaX ~= nil and st.cross ~= nil and st.again ~= st.cross.obj then
    st.again = st.cross.obj
    -- repeat the walk order, change nothing else
    return
end
```

`st.again` holds the door we have already tried a second time. First stall: it isn't this door yet, so we write the door down and just repeat the order. Second stall: `st.again` is this door, the `if` is false, and the old "give up on it" code below runs.

**The idea: a one-slot memory.** No counter and no list. One field that holds "the last thing I retried" is enough to tell first time from second time, and it sorts itself out when the survivor moves on to another door, because the new door won't match.

**What went wrong.** Three old tests failed. They waited 4 seconds for "can't reach" and it now takes two stalls. The tests were right about the behaviour and only wrong about the time, so the waits were made longer and the checks left as they were.

**Try it.** With debug on, send a survivor into a house whose door you then stand in. The console shows `stalled ... trying once more`, and only after that `can't reach the door`.

## 54. A test you can click (v0.1.50)

**What we built.** Three more questions before a survivor walks away from a zombie she can hear but not see: does it know I'm here, is there a wall between us, is it getting closer. And a button that checks all of it in your game in one click.

**The idea: a decision as a short list of questions.** The order is the logic. The first question that says yes wins:

```lua
if knows then
    go, why = true, " (it knows they are there)"
elseif hz == z and (wall or 1) <= 1 then
    if felt <= nerve then
        go = true
    elseif closing and felt <= nerve * Sound.CLOSING_NERVE then
        go, why = true, " (it is coming closer)"
    end
elseif felt <= nerve then
    still = true -- close, but behind something: keep still
end
```

Read it top to bottom as you would say it: "If it knows I'm here, go. Otherwise, if nothing is between us, go when it's close, or sooner if it's coming. Otherwise, if it's close but behind something, keep still."

**Remembering to compare.** "Getting closer" needs a memory. We keep one number, the furthest it has sounded lately, and compare each new sound with it. Remembering the furthest, not the last, means small wobbles don't hide a steady approach.

**The idea: swap a part out to test the rest.** The self-test must run the real decision without the survivor walking anywhere. So the one line that gives the walk order became its own small function, and the test swaps it for a note-taker while it runs, then puts the real one back:

```lua
local realWalk, went = Sound.walkAway, false
Sound.walkAway = function() went = true end
...
Sound.walkAway = realWalk
```

In Lua a function is a value like any other, so you can store it in a variable, replace it and restore it. The harness tests have done this all along; now a test inside the game does too.

**What went wrong.** Two older checks passed by luck. The place a sound seems to come from is slightly random, and now and then it landed on the survivor's own tile, so she didn't turn and the wording changed. The checks now ask for what matters ("keeps still") and not the exact sentence.

**Try it.** Open the test window (K) next to a survivor and press "Hearing self-test". Then make `Sound.nerve` return 0 and press it again: some lines turn to FAIL. Change it back.

## 55. Reading your own module as a stranger (v0.1.51)

**What we did.** No new feature. You asked for a hunt for bugs and logic gaps in the sound code, so it was read top to bottom with one question at each line: "what else could reach this line that I didn't think of?" Ten defects came out, none of which crashes anything.

**The best one: "everything that is a zombie".** Survivors treat a noise made by a zombie as banging. But a survivor's body is a zombie to the game. If a body bumps a door, the game makes the same thump with that body as the maker, and every survivor nearby would have fled from a "zombie" that was their friend. The check `instanceof(source, "IsoZombie")` was true, just not what we meant. The fix asks one more question: is it one of ours?

```lua
for rid, b in pairs(Sound.bodies) do
    if b == source then
        who, id, what = Sound.SURVIVOR, rid, Sound.WHAT_THING
        break
    end
end
```

`pairs` walks every entry of a table. `==` on two game objects asks "is this the very same one?". `break` leaves the loop as soon as we know.

**"Not idle" is not "moving".** The code said a zombie was moving if it was not standing idle. But a zombie can also be lying on the ground or sitting. Listing what counts beats listing what doesn't:

```lua
local MOVING = { WalkTowardState = true, PathFindState = true, LungeState = true, ... }
local moving = state ~= nil and MOVING[state] == true
```

A table used as a set: the names are the keys, and `MOVING[state]` is true or nil. Anything new the game adds is "not moving" until we say otherwise, which is the safe way to be wrong.

**A test that passed for the wrong reason.** One new test was green before its fix. The test listened once a second, but after a silent listen the code waits two seconds, so half the listens never ran. A test has to fail on the old code first, or it proves nothing; that rule caught the test itself this time.

**Bugs and gaps are different lists.** A bug is the code not doing what we decided. A gap is something nobody has decided yet. The ten bugs were fixed. The eight gaps went into the plan for you to rule on, because guessing your answer would only hide the question.

**Try it.** Pick any 30 lines of `HN_Sound.lua` and ask of each `if`: "what is the weirdest thing that could make this true?"

## 56. A state that waits (v0.1.52)

**What we built.** Your calls on the gaps. Survivors creep when leaving a sound. A walking survivor stops if a zombie they know of is on their way, waits, and either goes on when it is quiet or creeps past after 30 seconds. Shouts and shots stop them the same way. Tall fences muffle a little. Crowds are "several" or "many". Sounds just out of range are "something faint".

**The idea: is it on my way?** No route is looked up. Two arrows are compared: from her to where she is going, and from her to the sound. If they point much the same way, it is on her way. The test for "much the same way" is one multiplication, called a dot product:

```lua
local dot = gx * tx + gy * ty
if dot <= 0 then return false end
if dot * dot < Sound.WAY_COS * Sound.WAY_COS * g2 * t2 then return false end
```

`dot` is positive when the arrows point the same way and negative when they point apart, so `dot <= 0` means "behind me". The second line asks "within 60 degrees?" without ever working out an angle, which would need slower maths. It is the same trick sight uses for "in front of me".

**The idea: waiting is three times, not a loop.** Nothing sits and counts. She has three notes: when she started waiting (`hWaitAt`), when the sound was last close (`hCloseAt`), and until when she can't be stopped again (`hPassUntil`). Every couple of seconds one check reads them:

```lua
if st.hAway and st.hWaitAt ~= nil and now - st.hWaitAt >= Sound.PATIENCE_MS
        and now - (st.hCloseAt or 0) < Sound.CALM_MS then
    -- waited long enough, and it is still there: go on anyway
```

"Waited 30 s" and "still not quiet" are two subtractions. A behaviour with stages (walking, waiting, creeping past) is called a state machine, and most of the mod's behaviours are one: a few stored times and flags, and one place that reads them.

**Dice you can load.** "Barely heard half the time" needs two dice rolls in one look (does it growl? is it heard?). The tests hand the code a list of rolls in order, `rolls({ 99, 10 })`, so "no growl, but faintly heard" can be tested exactly.

**What went wrong.** A script that changes the tests stopped halfway on a text it expected twice and found once, so the new tests were never written, and the run still said "all pass". Only the count gave it away: 872 before and 872 after. When you add tests, check the total went up.

**Try it.** In `HN_Sound.lua` change `Sound.PATIENCE_MS = 30000` to `5000`. A survivor stopped by a growling zombie on their way now creeps past after five seconds. Change it back.

## 57. Something that happens now and then (v0.1.54)

**What we built.** Survivors cough and sneeze now and then. A cough is as loud as yours (zombies 35 tiles away can come); a sneeze carries 20. While creeping they cough into their sleeve, 20 tiles. You hear a man's or a woman's voice, the game's own clips. Two test buttons make the nearest survivor cough or sneeze on the spot.

**The idea: a roll on a timer, not every second.** "Rare" could be a tiny chance checked every pass, but that is 60 dice a minute per survivor for nothing. Instead each survivor keeps one time, `st.cAt`, and the pass only compares the clock with it. Once a minute it rolls once:

```lua
if now < st.cAt then return end
st.cAt = now + Sound.COUGH_MS - SLACK
if ZombRand(100) >= Sound.coughChance(body, rec, st) then return end
```

2 in 100 a minute works out at about one cough in 50 minutes. The first wait is one to two minutes, picked at random, so a group built at the same moment doesn't roll at the same moment and cough in chorus.

**The idea: a hook for later.** `Sound.coughChance` only returns 2 today. It is a function, not a number, so a smoker or someone with a cold can later return 10 without anything else changing. Same pattern as `Sound.nerve` and `Sound.dull`.

**Where the numbers came from.** Not guessed: the game's own code for a player cough (`triggerCough` and the cold code in the jar) calls the noise with 35 tiles and loudness 40, a sneeze 20 and 25, a muffled one 20 and 20. Our noise call had always used the same number for both, so it gained a small table of loudness for the few noises where they differ.

**What went wrong.** The first test made a cough by loading the dice with `rolls({ 0 })`. It got a sneeze. The list repeats its last number, so the second roll ("is it a sneeze?") also came up 0, which means yes. Loaded dice must list every roll in order: `rolls({ 0, 99 })`.

**Try it.** In `HN_Sound.lua` set `Sound.COUGH_CHANCE = 50`. Stand near a survivor for a few minutes: they cough a lot, and zombies drift in. Set it back to 2.

## 58. One clock for everything (v0.1.55)

**What we built.** Fast-forward. Before, every timer in the mod counted real seconds. On x20, a zombie walked 20 seconds' worth between two checks, a survivor's memory of a zombie lasted 400 game seconds, and "look round every 6 s" meant every 2 game minutes. Now the whole mod runs on game time: faster when you fast-forward, frozen when you pause. And at high speed the survivors think more often, up to 10 times a second, so each check still covers only a few game seconds.

**The idea: a clock that is real time plus a correction.** We don't count game time from scratch. We take the real clock and keep one number beside it, the offset:

```lua
function HN.now()
    return getTimestampMs() + HN.offset
end
```

Each brain pass looks at how much real time went by since the last one. On x5, game time went 5 times that, so the offset grows by the other 4. In a pause, game time didn't move at all, so the whole gap is taken off. At normal speed the offset stays 0, and the mod behaves exactly as it did before. That last part mattered: 950 old tests kept passing without being touched, because at x1 nothing changed.

**The idea: one place.** Five files read the clock in 25 places. Each was swapped for `HN.now()`. Now the rule is simple: anything a survivor or zombie remembers uses `HN.now()`. Only things that measure our own cost (how long a pass took) still use the real clock, because a slow pass is slow in real time.

**What it removed.** The old pause trick was to move every stored time forward by the length of the pause, one survivor at a time, in two functions that had to list every timer by hand. Forget one and that timer broke after a pause. With a clock that stops in a pause, both functions went, and so did that whole kind of bug.

**What went wrong.** A sneaky one, found by reading, not by a test. The list of recent noises throws out anything over 3 seconds old. On x40 a check covers 4 game seconds, so a shout just after one check was already "old" at the next and never heard. The window now stretches to cover the last gap between checks. Whenever a check runs less often (in game time), look for every "within the last N seconds" rule it reads.

**Try it.** With debug on, press fast-forward and watch the console: `game speed x20: a brain pass every 6 frames`. Then put a zombie near a survivor at x5 and see that they still see it and walk off.

---

## 59. Before we build: is the list really filled? (survival plan)

**What we did.** No code yet. We planned food, water, sleep and shelter (`survival-plan.md`) and checked every game call the plan leans on before writing a line.

**The idea: a method that exists is not a method that works.** The game's room object has `getContainer()`: "the list of containers in this room". Exactly what a hungry survivor needs. The method is real, it can be called, and it never fails. It also returns an empty list, because the one function that fills it is never run by anything in the game. We found that by asking the game's code one more question: not "does this exist?" but "who fills it, and who calls that?". Nobody does.

Compare a list the game does fill, which we already use:

```lua
local list = getCell():getZombieList()
for i = list:size() - 1, 0, -1 do
    local z = list:get(i)
```

Both look the same from Lua. Only reading the game's code tells them apart.

**What went wrong.** My first search for "who fills it" only looked through part of the game's files, because the unpacking had quietly stopped early. It said "nobody", which happened to be nearly right, but a second search over every file found the filler function the first one missed. Count what you searched before trusting "not found".

**Why it matters.** Had we built on the empty list, nothing would have crashed. Survivors would have searched every kitchen, found "nothing", and starved next to full cupboards. No error, no log line, just a mod that doesn't work. A silent empty answer is the hardest bug to see.

**What we do instead.** Look at the room's squares ourselves, a few per pass. And one good find on the way: the game fills every cupboard when its square loads, not when you open it, so food is already there for a survivor far from you.

**Try it.** Stand in a kitchen with debug on and type `print(getPlayer():getSquare():getRoom():getContainer():size())`. It prints 0, with cupboards all round you.

---

## 60. Before we build: ask for the list, don't write it (skills plan)

**What we did.** No code yet. We planned skills, traits and moodles (`needs-progression-plan.md`): survivors get every skill a player has, including ones other mods add.

**The idea: a list you read beats a list you write.** The easy way is to type the skills into our own table: `{ "Carpentry", "Aiming", "Cooking" }`. Every other NPC mod we read does that. It works until the game adds a skill, renames one, or a mod brings its own. Then the table is wrong and nobody notices.

The game already keeps the list, and its own skills window is built by walking it. This is the game's code, not ours yet, and ours will do the same walk:

```lua
for i = 0, PerkFactory.PerkList:size() - 1 do
    local perk = PerkFactory.PerkList:get(i)
    if perk:getParent() ~= Perks.None then
        -- a real skill, not a group heading
    end
end
```

**Why it works.** We store nothing about which skills exist. We store only what a survivor has: XP under the skill's name. A new skill shows up in the walk, and a survivor can have XP in it the same day. The same goes for what a level costs: we ask the skill (`getTotalXpForLevel`) and copy no numbers, so a survivor's level 3 is always the game's level 3.

**The rule it grew into.** Joe's call: survivors should be as much like players as they can be. So the plan takes the game's own rule wherever one exists (what gives XP, how fast, what a level does), and writes down the few places a zombie body can't follow it.

**What went wrong.** The first read of the game's "how much does level 5 help" tables stopped at level 8, because the tool cut long lines. The pattern looked complete. Print the last value, not just the first few.

**Try it.** In the Lua console: `print(PerkFactory.PerkList:size())`, then `print(PerkFactory.PerkList:get(5):getName())`. Add a mod with a new skill and the first number goes up.

---

## 61. Every skill, in the record (skills stage 1, v0.1.56)

**What we built.** Survivors now have every skill a player has, skills from other mods included. When a world starts we ask the game for its list (`41 skills found (0 from mods)` or similar in the console). Each survivor's record keeps only XP per skill. The level comes from that XP and the game's own costs, so a survivor's Carpentry 3 means the same as yours. The test window (K) lists the nearest survivor's skills, and "+1 level" gives them one level more.

**The idea: keep one number, work out the rest, and remember the answer.** We save XP, never the level. The level is worked out when someone first asks, then kept in a small table for the session. Asking again is a table read:

```lua
function Skills.level(rec, id)
    local lv = levels[rec.id]
    if lv == nil then
        lv = {}
        levels[rec.id] = lv
    end
    local v = lv[id]
    if v ~= nil then return v end
    ...work it out from rec.sk[id] and the game's costs...
    lv[id] = v
    return v
end
```

**Why it works.** XP is the only thing that changes, so it is the only thing saved. A kept answer can go stale only when XP changes, and XP changes in one place (`Skills.add`), which updates the kept answer at the same time. One door in, one door out: nothing else can get the two out of step.

**What went wrong.** My first `Skills.add` asked "what level were they before?" one line too late, after the new XP was already written. If nobody had asked about that survivor yet this session, the "before" answer was worked out from the new XP, matched the "after", and the level-up line never printed. The tests missed it at first, because every test survivor had already been asked about. Breaking the code on purpose showed the gap; a new test now starts with a survivor nobody has asked about. Lesson: a kept answer has to be read before the thing it is based on changes.

**Try it.** Stand near a survivor, press K, click Carpentry, press "+1 level" three times. Then save, quit, load: still Carpentry 3. In the Lua console, `HumanNature.skillUp("Carpentry")` does the same, and `HumanNature.skills()` prints the whole list.

---

## 62. One bad apple: reading other mods' data safely (skills review, v0.1.57)

**What we did.** Read the new skills code as a stranger, asking one question: with 300 mods loaded, what can one of them break? Five gaps, all the same kind: something from outside was trusted.

**The idea: a guard as wide as one thing, no wider.** The level costs of every skill were read behind one shared guard. Our guard switches a call off for the session after its first failure, which is right for *our* calls. But here the failure belongs to one skill. So the first mod skill with unreadable costs would have switched cost reading off for every skill used after it, the game's own included. Now each skill carries its own mark:

```lua
local ok, c = pcall(readCosts, e.perk)
if ok and costsMakeSense(c) then
    e.cost = c
else
    e.cost = false
    HN.log(e.name .. ": " .. why .. "; it stays at level 0 this session")
end
```

The same for the list itself: each entry is read on its own, so one that throws is left out and counted, and the other forty are still there.

**The idea: check what you are handed.** "Level = how many costs the XP has passed" is fine until a mod's skill costs 0 per level. Then 0 XP has passed all ten and everyone is level 10. `costsMakeSense` wants ten real numbers, each above 0 and above the last.

**The idea: not-a-number is contagious.** `0/0` in Lua is a number that is not equal to anything, itself included. It slips past `xp <= 0` (every compare with it is false), and once added to saved XP the total is not-a-number for good. One test catches both it and "endless": `v - v == 0` is false for each.

**What went wrong.** My own test expected the wrong top total for Axe, and the code was right. When a new test fails after the fix, check the test's sums before the code.

**Try it.** In the Lua console: `local n = 0/0; print(n == n, n <= 0, n > 0)`. Three times false.

---

## 63. Who they are: a profession, traits and a personality (stage 2, v0.1.58)

**What we built.** Every new survivor is now made the way you make a character. They get a job from the game's list, ordinary jobs more often. They get points from that job plus the world's free points, and they buy traits with them, small traits more often than big ones. Starting skills come from the job and the traits by the game's own rule. On top of that come six hidden personality numbers (nerve, caution, kindness, trust, temper, ambition), so two people with the same traits are still two different people.

**The idea: a weighted draw.** "Mostly ordinary" doesn't need a list of common traits. Each trait gets a weight from its cost: the bigger it is, the smaller the weight. Then one roll picks along the line of weights:

```lua
local function pick(items, weightFn)
    local total = 0
    for i = 1, #items do total = total + weightFn(items[i]) end
    if total <= 0 then return nil end
    local r = roll() * total
    for i = 1, #items do
        r = r - weightFn(items[i])
        if r < 0 then return items[i] end
    end
    return items[#items]
end
```

**Why it works.** Think of every trait as a stretch of road, as long as its weight, laid end to end. The roll is a spot on the road; whichever stretch it lands on is picked. A 2-point trait has a long stretch and a 12-point one a short stretch, so Smoker comes up often and Deaf seldom. A trait from another mod gets its stretch from its cost like any other, so nothing has to be written for it. The same `pick` chooses the profession, with weights from the "how common" table.

**What went wrong.** The test world's dice were a plain counter (1, 2, 3...). Fine for older tests, but here every "random" roll came out tiny, so `pick` always chose the first trait in the list and the "Deaf is rarer" check meant nothing. The test now swaps in a real random stream for this section only. Breaking the code on purpose found a second gap: no test trait brought another trait with it, so skipping that rule passed every test. One was added.

**Try it.** Press K near a survivor: the top of the list says their job, traits, the points sum and their personality. Spawn five and compare. Then in the Lua console: `print(HumanNature.Traits.personality(HumanNature.Store.get("n1"), "nerve"))`. Use the id from `HumanNature.list()`.

---

## 64. Why Speed Demon was on everybody (trait draw, v0.1.59)

**What we fixed.** In Joe's first test, 4 survivors in 5 had Speed Demon. Now every trait is as likely as any other, and no single trait turns up on most people.

**The idea: look at what a rule does a thousand times, not once.** Each draw looked fine alone. But survivors bought traits until their points ran out, and only traits they could still afford were in the hat. Near the end, with one point left, the only trait in the hat was the one that costs 1 point: Speed Demon. So nearly everyone with a point to spare ended up with it. Making it "rare" didn't help, because when it is the only one in the hat, a small chance is still a sure thing.

The fix draws from all good traits every time. One that costs too much is a miss, and three misses in a row means they are done buying:

```lua
if t.cost <= left(pk) then
    take(pk, t)
    misses = 0
else
    misses = misses + 1
    if misses >= Traits.MISSES then break end
end
```

**How we found it.** A small script made 3000 people with the game's real trait costs (read from the game's own trait file) and counted. Before: Speed Demon on 42 in 100. After: the most common trait on about 8 in 100. A new test checks that the 1-point trait is no more common than other small ones, and it fails on the old code.

**Try it.** Spawn ten survivors and press K by each. Count how often the same trait shows up.

---

## 65. A carpenter is more often Handy (trait lean, v0.1.60)

**What we built.** Traits now lean softly toward a survivor's job. A police officer is more often Brave, a carpenter more often Handy, a fitness instructor seldom Unfit. Any trait can still turn up with any job.

**The idea: let the data say what goes together.** We didn't write a list of "carpenter traits". The game already says which skills a job helps and which skills a trait helps. If they share one, the trait is three times as likely:

```lua
for skill, v in pairs(t.boosts) do
    local pv = prof.boosts[skill]
    if pv ~= nil and pv > 0 then
        if v > 0 then up = true elseif v < 0 then down = true end
    end
end
if up then w = w * Traits.LEAN end
if down then w = w / Traits.LEAN end
```

**Why it works.** The weight goes into the same weighted draw as before (lesson 63), so "three times as likely" just means a longer stretch of road for that trait. Because it reads the game's own lists, a job or trait from another mod leans the same way with nothing written for it. A short hand list covers the few traits with no skill to compare, like Brave.

**What went wrong.** Nothing broke, but the first simulation looked as if the lean did nothing: carpenters had Handy 9 times in 100, and so did unemployed people. The two were being compared unfairly. Unemployed people have more points, so they buy more traits of every kind. Comparing each job with and without the lean showed the real effect (Handy 4 to 9 in 100). The test now gives both the same points.

**Try it.** Spawn a few survivors, press K by each, and see whether the traits fit the job more often than not.

---

## 66. Usually at least half (when to stop buying, v0.1.61)

**What we changed.** Marcie in Joe's test bought one trait and kept 19 points. Survivors still stop buying at random, but now they nearly always spend at least half their points first.

**The idea: a chance that changes with the situation.** Before, every trait came with the same 1 in 10 chance to stop. Now the chance is small (2 in 100) until half the points are gone, then back to 1 in 10:

```lua
local stop = Traits.STOP_CHANCE
if left(pk) * 2 > budget then stop = Traits.STOP_CHANCE_EARLY end
if ZombRand(100) < stop then break end
```

`budget` is what they had to spend when buying started. `left(pk) * 2 > budget` reads "more than half is still left" without dividing.

**Why it works.** Small chances add up. With 1 in 10 per trait, the chance of stopping somewhere in the first four traits is about 1 in 3, which is why big leftovers were common. With 2 in 100 it is under 1 in 10.

**What went wrong.** A test that had passed for days broke: "a carpenter's Fitness knack is 3". The change used the dice one more time, so the test carpenter now drew Unfit, and Unfit lowers Fitness. The test was wrong, not the code: it assumed which traits the dice would give. It now works out the right answer from whatever was drawn. A test that depends on dice should check the rule, not one outcome.

**Try it.** Spawn a few survivors and read their points line in the console: `... = N left`. Most should be small now.

---

## 67. Getting better by doing (stage 3, v0.1.62)

**What we built.** Survivors now learn from what they do, at a player's exact rate. Running and sprinting raise Fitness and Sprinting. Creeping past zombies that haven't noticed them raises Sneaking and Lightfooted. Their job, Fast Learner, Slow Learner and the world's XP setting change how fast, the same as for you. When Fitness or Strength changes level, the game's traits follow (Fit, Athletic, Weak, Stout and so on). The test window has "XP x100" to see it in a minute, and a one-click learning self-test.

**The idea: an average instead of a dice roll.** The game rolls dice: once a second, a 1 in 20 chance of 1 XP. Over time that is 0.05 XP a second. We add the average each time we check, so it comes out the same over time, needs no roll, and works however often we check:

```lua
local xp = Learn.RUN_XP * rgap / 1000   -- 0.05 XP per real second
Skills.gain(rec, "Fitness", xp, kind)
```

**Which clock?** Reading the game's code turned up a surprise. Its running roll uses the REAL clock, so on fast-forward a player gets no extra running XP. Its sneaking roll uses GAME time, so sneaking XP does speed up. We copy both: `rgap` is real milliseconds since the last check, `ggap` game milliseconds. Each is capped at a few seconds, so a long pause can't turn into a pile of XP.

**What went wrong.** The new check rides on the footstep check, which makes the noise zombies hear. The first version called it directly. If the new code had ever broken, the footstep check's own error guard would have switched footstep noise off for the session, so a bug in learning would have made every survivor silent to zombies. Now the learning call has its own guard, and a test breaks it on purpose to prove footsteps carry on.

**Try it.** Press K, switch "XP x100" on, and get a zombie near a survivor so they run. Within a minute: `<name> is now Sprinting 1`. Then press "Learning self-test": `LEARN TEST: 6 of 6 OK`.

---

## 68. When nothing happens, make it say why (flee test report, v0.1.63)

**What we changed.** In Joe's test a survivor stood and stared at a zombie, and the console said nothing at all. No error, no "sees a zombie". The flee test ("Zombie by the nearest survivor") now answers 4 seconds later, in one line: whether the survivor knows of the zombie, how far it is, whether it is in front or behind, whether a wall is between them, how far they can see in this light, and the first rule that stopped them.

**The idea: silence is not information.** Each piece of the sight code is careful to say nothing unless something changes, so the console stays quiet in normal play. The downside: when the answer is "no", there is nothing to read. A test that only makes things happen can't tell "the code is broken" from "it's night and they can't see 4 tiles". So the test asks the same questions the sight code asks, in order, and prints the answers:

```lua
if floors ~= "same floor" then why = "it is on another floor"
elseif not clear then why = "something solid is between them"
elseif d > range then why = "too dark or thick weather to see it that far"
elseif side == 0 then why = "it is behind them (they look all round every 6 s)"
```

**What went wrong.** The harness couldn't make the in-game problem happen: in its daylight the survivor saw the zombie within one look-round. The likeliest cause in game is darkness, where survivors see an unlit zombie only a few tiles off, but that is a guess until the line says so. Rather than change the sight rules on a guess, we made the test report first.

**Try it.** Press K, "Zombie by the nearest survivor", wait 4 seconds and read the line over your head or in the console.

---

## 69. A chance per tick, rolled once every 2 seconds (stage 4, v0.1.64)

**What we built.** Zombies now spot survivors the way they spot you: with a chance, not a yes or no. Facing them, in daylight, it is a sure thing. With its back turned, never. In the dark, side-on, or when the survivor creeps with a good Sneaking level, it may take a while or not happen at all. Survivors' footsteps also got quieter with Quiet Feet (Lightfooted) and Graceful, and louder with Clumsy.

**The idea: turning "per tick" into "per look".** The game asks its question every tick, 48 times a game second. We ask every 2 seconds. Rolling the game's per-tick chance once every 2 seconds would make survivors 96 times harder to spot. The fix is a little probability: the chance that none of 96 ticks spots them is (1 - p) multiplied by itself 96 times, so the chance that at least one does is

```lua
local P = 1 - (1 - p) ^ (Chase.TICKS_PER_S * seconds)
return ZombRand(10000) < P * 10000
```

One roll, the same odds over time as the game's 96, and no more work than before.

**What went wrong.** The new rule removed an old one of ours: "within 3 tiles, noticed from any side". The game has no such rule; a zombie with its back turned never spots you by sight, however close. Six old tests were built on our rule and failed. That was right: they now check the game's rule instead. One test then failed for a different reason. A test zombie "arrived" next to its survivor but still faced the way it was made, with its back to them. In the game a zombie faces the way it walks. The test now turns it, which is what the game does.

A second slip: one new test expected "right beside it" to be a sure thing. The sum says 240 of 400 per tick, so 60 in 100 for a single tick, which over 2 seconds is a sure thing. Testing the per-tick number and the 2-second roll separately kept that straight.

**Try it.** At dusk, put a zombie side-on to a creeping survivor. With Sneaking 0 it will usually notice them; give them Sneaking 10 with "+1 level" and it will often not.

---

## 70. Ears and eyes (stage 5, v0.1.65)

**What we built.** Hearing and sight traits now do for survivors what they do for you. Deaf survivors hear nothing. Hard of Hearing ones hear sounds only from a quarter as far. Keen Hearing ones sense a zombie close by from further (6.5 tiles instead of 3.5). Eagle Eyed ones see a little further round to the sides by day, Night Vision ones at night, and Night Vision also lets them see in the dark much better.

**The idea: one setting per survivor, read by many checks.** Sight is checked in several places: seeing zombies, seeing players, the flee test. Instead of passing the survivor's traits through every one of them, each survivor's turn starts by setting "whose eyes are these":

```lua
function Flee.update(body, rec, st, now)
    Sense.setEyes(rec) -- (v0.1.65: Eagle Eyed, Night Vision)
```

Every sight check after it reads `Sense.eyeNV` and `Sense.eyeExtra`. It works because survivors take turns: nothing else runs between one survivor's checks.

**What went wrong.** Breaking the code on purpose showed a test that passed for the wrong reason. The Eagle Eyed test still passed with the Eagle Eyed code removed. A trace showed why: the test before it had put a zombie behind the survivor, the survivor had fled, and the next test found them still "fleeing". A fleeing survivor glances all round, so they saw the side zombie anyway. The fix was one line in the test: start each case calm. When a test passes with the feature removed, it's testing something else.

**Try it.** Give a survivor Night Vision on a dark night (the self-test or a fresh spawn may have it). Use the flee test: its line says how far they can see an unlit zombie in that light.

---

## 71. A one-click test that uses the real world (ears and eyes self-test, v0.1.66)

**What we built.** Test window, "Ears and eyes self-test" (or `HumanNature.senseTest()` in the console). It checks the stage 5 rules in about a second and says `SENSES TEST: 5 of 5 OK`. Then one line tells you what the nearest survivor's own ears and eyes do right now, for example "senses close zombies at 6.5 tiles; sees an unlit zombie at 14 tiles here now".

**The idea: test on copies, in the real light.** The test never changes the survivor. It makes small scratch copies, one per trait, and asks the same functions the survivors use:

```lua
local function copy(trait) return { id = "senseTest", tr = { trait } } end
local d = Sound.ears(copy("base:deaf"))   -- must be 0
```

The light, the weather and the time of day are the game's, right now. So the Night Vision check runs at whatever darkness your game has when you click, which a harness can't promise.

**What went wrong.** The first version said Night Vision must see at least 14 tiles. That is true in clear weather, but rain and fog cut everyone's sight, Night Vision too, so a rainy night would have shown a false FAIL. The check now allows for the weather, the same way the sight code does.

**Try it.** Click it once by day and once at night, and compare the last line.

---

## 72. One button, many tests, one list (Run all checks, v0.1.67)

**What we built.** Test window, top button "Run all checks" (or `HumanNature.checkAll()` in the console). One press runs every self-test we have on one survivor: sight, zombies, hearing, learning, ears and eyes, then the 12-second chase and noise tests, then a walk through the nearest door. About a minute later the console gets one list: `PASS`, `FAIL` or `NOT RUN` per check, and a total over your head. If no survivor stands 8 to 15 tiles away, it makes one where you can see them. The noise test gets two zombies made behind the survivor, and they are removed when it ends.

**The idea: a chain of timers, each step tried by itself.** Some tests answer at once, some take 12 seconds. Nothing in Lua can "wait 12 seconds" without freezing the game, so each step ends by booking the next one on a timer. The booking goes through one small function that also guards the step:

```lua
local function later(r, secs, fn)
    RT.after(secs, function()
        if Checks.run ~= r then return end
        if not alive(r) then finish(r, "the survivor's body went away") return end
        local ok, err = pcall(fn, r)
        if not ok then add(r, "ERROR", r.stage, tostring(err)); finish(r, "an earlier check broke") end
    end)
end
```

`pcall` runs a function and catches its error instead of letting it stop everything. The table `r` carries the run along: who is being tested, the results so far, the zombies it made. Each step writes its result into `r` and books the next step. The last one prints the list.

**What went wrong.** Two things. First, the chase test puts its zombie 8 tiles in front of the survivor. With you standing 10 tiles in front of them, that zombie would start right next to you and come for you, not them. So the run turns the survivor away from you first. Second, while testing it on the PC, a debug loop printed every console line it found. But printing adds a console line, so the loop never reached the end and Lua ran out of memory. Reading a list while adding to it is a classic trap.

**Try it.** Press K, then "Run all checks", stand still, and after about a minute open console.txt and look for `RUN ALL CHECKS`.

---

## 73. A number you never count (hunger, thirst and tiredness, v0.1.68)

**What we built.** Every survivor now gets hungry, thirsty and tired at exactly a player's speed. The console says when they cross a line, in the game's own words: `Mara Hale is Peckish`, then `is Hungry`. Peckish comes after about 4.7 game hours, Slightly Thirsty after 4.2, Drowsy after 16 hours awake. Hearty Appetite, Light Eater, High and Low Thirst, and Needs Less or More Sleep change the speed the way they do for you. Nothing eats or sleeps yet: that comes with survival.

**The idea: write down a time, not a running total.** Counting hunger up every second for every survivor would cost something every second, forever. Instead the record keeps one note, "at game minute 6000 hunger was 0", and works out the number now only when someone asks:

```lua
local dt = now - nd.at
if kind == "hunger" then return 1 - (1 - v0) * math.exp(-r * dt) end
return v0 + r * dt
```

Thirst and tiredness grow in a straight line, so it's start plus rate times time. Hunger is different: in the game, the hungrier you are the slower it grows. That kind of growth always ends up as `e` to a power, and Lua has `math.exp` for it. The test checks that 600 one-minute steps land on the same number as the one-go sum.

The same trick tells us when the next moodle comes: turn the sum around, and you get "Peckish at minute 6282". Then once a game minute each survivor costs one compare: "is it minute 6282 yet?"

**What went wrong.** Two of the new tests passed when I broke the code on purpose. Running the minute check every second instead of once a minute still passed, because nothing was due. And at load, "Mara is Hungry" lines that should stay quiet still passed, because the test never checked a reload. I added a count of how often the survivor list is walked, and a reload test. Both then caught their breaks.

**Try it.** Press K next to a survivor, press "Hungrier" twice, and watch the line at the top of the list change to "Hunger 26 (Hungry)".

---

## 74. A trait that changes a number, not a rule (panic, v0.1.69)

**What we built.** Survivors now panic the way you do. Each zombie they newly spot adds 7 to their panic, twice that for Cowardly people and less than a third for Brave ones. Desensitized people never panic. It drains away at 1.8 a second, faster the longer they have survived. From Alarmed up (30), a scared survivor leaves sooner, runs sooner and takes longer to feel safe. The test window has a "Frighten" button and a panic self-test, and "Run all checks" includes it.

**The idea: traits move one number, the number moves behaviour.** We could have written "if Cowardly then flee at 10 tiles". That's a rule per trait, and every new trait would need its own. Instead, the trait only changes how fast panic rises:

```lua
function Panic.mult(rec)
    local m = 1
    if Traits.has(rec, "base:cowardly") then m = m * 2 end
    if Traits.has(rec, "base:brave") then m = m * 0.3 end
    return m
end
```

The flee code never asks about traits. It asks one question, "are they scared?", and stretches its distances when they are:

```lua
local scared = Panic.scared(st)
if scared then radius = radius * Flee.PANIC_LEAVE end
```

So a coward meeting three zombies and a brave person meeting fifteen act the same way, because both are Alarmed. Fear traits from mods can plug into the same spot.

**What went wrong.** The self-test's "it falls 1.8 a second" step waited 10 seconds and expected 18 less, but got 9 less. The code counts at most 5 seconds between two looks, so a pause or a new body can't wipe all panic away at once. The code was right and the test was wrong: it now waits 5 seconds. A second break showed a check that passed when it shouldn't. A survivor with no fear trait still asked the game where they stood, and the test didn't count that call. The test now hands in a body that counts its calls.

**Try it.** Spawn a survivor, press K, then "Frighten". Make a zombie about 9 tiles from them. A calm survivor would wait until it came within 7 tiles; a frightened one leaves now.

---

## 75. Borrowing a check that already runs (breath, v0.1.70)

**What we built.** Survivors now run out of breath the way you do. Sprinting uses it up fast, running slowly, and standing still brings it back. Fitness decides how long they last: about 23 seconds of sprinting at Fitness 0, 34 at Fitness 5 and 47 at Fitness 10. Athletic, Overweight, Asthmatic and Obese change it as they do for you. When a fleeing survivor reaches High Exertion they drop to a run, and at Excessive Exertion to a walk. The console says so. The test window has "Wind them" and a breath self-test.

**The idea: a hook.** Something already looked at every survivor every 2 seconds to see how fast they were moving: the footstep noise check. It knows "sprint", "run", "walk" or standing still. So breath doesn't need its own timer. It listens to that check:

```lua
local learnHook = Sound.stepHook
Sound.stepHook = function(body, rec, st, kind, now, x, y, z)
    if learnHook ~= nil then learnHook(body, rec, st, kind, now, x, y, z) end
    HN.tryOnce("breath.steps", Breath.steps, body, rec, st, kind, now)
end
```

A hook is a function stored in a table field, which another file calls at the right moment. Learning was already plugged in there. We keep the old function in `learnHook` and build a new one that calls both. So two systems share one check, and the cost is two sums every 2 seconds.

**What went wrong.** An old test still checked the earlier rule, "may this survivor sprint? always yes". It failed as soon as breath said no. That was right, so it now tests the new rule. Breaking the code on purpose also showed one gap: removing "a rebuilt body starts fresh" broke no test. A new test now builds the body again and checks the breath.

**Try it.** Spawn a survivor, press "Wind them", and watch the list line: breath 20, Excessive Exertion. Leave them standing and press "Show them" now and then: it climbs back at about 1 point every 5 seconds.

---

## 76. A second reader (review fixes, v0.1.71)

**What we did.** After building needs, panic and breath, a fresh reader who hadn't written the code read it all, checked the game's own code where it mattered, and listed what could go wrong. It found six real problems. All six are fixed, each with a test that fails when the fix is taken out.

**The idea: the writer can't see their own blind spots.** All the tests passed, but tests only check what their writer thought of. The best find shows why. The game takes a tiny bit of breath every frame from a winded player who is walking, and unlike its other sums it doesn't scale that by game speed. I had turned "per frame" into "per second" by multiplying by 60 frames. But at fast-forward x5 a game second goes by in a fifth of the frames, so survivors lost breath 5 times too fast, and 40 times at x40:

```lua
return -Breath.RUN / 7 * Breath.FRAMES / (HN.speed or 1)
```

The harness always runs at normal speed, so no test could have caught it.

**What went wrong.** One fix broke a test for a good reason. The "at most 4 seconds between checks" cap became 15. On a slow PC at x40, one check really does cover 12 game seconds, and the old cap silently threw away two thirds of the time. The test was changed to the new number, with the reason written next to it.

**Try it.** Next time a survivor is winded, try x5 speed. Breath should fall at the same game-time rate as at x1, not faster.

---

## 77. Testing with the player's own data (who-they-are self-test, v0.1.72)

**What we built.** A self-test for who survivors are, in the test window and in "Run all checks". In about a second it makes 100 pretend people from your game's own lists of jobs and traits, including any that mods add, going through every job in turn. Then it checks each one the way character creation would: nobody spends more points than they have, no trait appears twice, no two traits that rule each other out appear together, a job's own traits are always there, and free traits only come from something that brings them. It also checks that people come out different.

**The idea: the harness can't know your mods.** Our test world on the PC has 13 made-up traits. Your game has about 100, plus whatever your mods add, and a mod can do odd things: a trait that excludes another only on one side, a job that costs more points than any set of flaws can pay back. Only a test that runs inside your game sees your real lists. So the self-test uses the real draw on the real data, and just checks the results:

```lua
local left = pk.start - pk.spent - Traits.penalty(pk.bad)
if left < 0 then return pk.prof.name .. ": " .. left .. " points left with " .. table.concat(pk.ids, ", ") end
```

When something fails, the line names the job and the traits, so the cause can be found from console.txt alone.

**What went wrong.** Breaking the checks on purpose showed three of them passing for the wrong reason. In my bad test case, Brave and Cowardly together, Brave was sometimes already drawn, so the "twice" check caught it before the "rule each other out" check ever ran. The other two broken checks had no bad case at all. Each now has its own case that only that check can catch.

**Try it.** Press K, then "Who they are self-test". The first line says how many traits and jobs your game has, and how many came from mods.

---

## 78. Making a hidden number count (nerve in panic, v0.1.73)

**What we built.** Each survivor's hidden nerve, rolled at birth (most people near 50), now changes how fast they panic. Nerve 50 panics exactly as the game's sum says. Nerve 0 panics half as much again, and nerve 100 half as much. So two survivors with the same traits, facing the same four zombies, can react differently: one stays put and the other is Alarmed and leaves.

**The idea: centre the new number on the old rule.** We didn't want to change the game's numbers for an average person, so the multiplier is built to equal 1 at the middle:

```lua
function Panic.nerveMult(rec)
    return 1.5 - Traits.personality(rec, "nerve") / 100
end
```

At 50 that's 1.5 - 0.5 = 1, so nothing changes. The further from 50, the bigger the change, in a straight line. A survivor from before personality existed reads as 50 (`Traits.personality` returns 50 when there's no number), so they behave as before.

**What went wrong.** Nothing broke. Two deliberate breaks were tried: ignoring nerve, and halving its effect. Each failed the new test that compares a steady survivor with a jumpy one.

**Try it.** Spawn a few survivors and run "Panic self-test" by each. The last line shows their own "x1.2 per zombie (nerve 30)" figure.

---

## 79. Listening for a moment that already happens (voices, v0.1.74)

**What we built.** Survivors now have voices from the game's own player voice clips, the men's or the women's set. They grunt when they start climbing through a window or over a fence. When they notice you, they say a quiet "hey", the same callout a sneaking player makes, and zombies within 6 tiles hear it. Each survivor speaks at their own pitch, kept in their save, so a group doesn't sound like one person.

**The idea: hooks at the moments that matter.** The sight code already has the exact moment a survivor notices you: it writes "notices you" to the console. The walk code already knows when a climb starts. So instead of new checks, each gets one line that calls a hook if something has set it:

```lua
if Sense.onNotice ~= nil then HN.tryOnce("sense.onNotice", Sense.onNotice, body, rec, st, P.obj[seen], now) end
```

The voice file sets `Sense.onNotice` and `Walk.onClimb`. Sight and walking don't need to know voices exist. The cost is nothing until the moment happens, and then two game calls.

**What went wrong.** At first every voice test failed in the test harness, though the code was right. The harness loads a fresh copy of the walk and sight files for each test section. The voice file was kept from an earlier section, so it had set its hooks on the old copies. One line telling the harness to reload the voice file too fixed it. In the game every file loads once, so this was only a harness problem, but it's a good reminder that a hook is attached to one particular table.

A second slip: a test that waited for a survivor to lose sight of you and notice you again passed for the wrong reason, because they never lost sight. The 20-second wait is now tested by calling the greeting directly at 0, 19.999 and 20 seconds.

**Try it.** Spawn a survivor facing away, then walk round into their view: a quiet "hey". Send them through a window (test window, "Through the nearest window") and listen for the grunt.

---

## 80. Keep the plan, check the next step (route reuse, v0.1.75)

**What we built.** When a survivor walks through a building, they plan the whole chain of doors and windows once, when the walk starts. Before, they worked it out again at every door, and each time the planner asked the game about every door and window in the building. Now at each stop they only check the next door on their plan. If it is still usable, they carry on. If it has been locked or blocked, or they're not where the plan expects, they plan again.

**The idea: save the result, then check it cheaply.** The planner already returned the whole chain. We had been keeping only its first step. Now the rest goes into the survivor's session memory with a counter:

```lua
st.route = { steps = steps, i = 2, gx = rec.goalX, gy = rec.goalY, z = z, smash = smash }
```

At the next stop, `steps[i]` is the door to use. One cost check on that door (a few game calls) replaces a check on every link in the building. Keeping a result and re-checking only the part that can go stale is the core idea behind every cache.

**What went wrong.** You picked "remember routes between rooms, so the second walk starts faster". Reading the code first showed a problem with reusing a plan on a later walk. A plan depends on where in the room you stand: a big store with doors at both ends needs a different first door depending on which end you're at. So I built the safe half, reuse within one walk, which is where most of the repeated work was. Reuse across walks waits until a test in game shows planning costs enough to be worth the risk.

One test also gave a false alarm: it marked a window as bad using the wrong object, the test's own state table instead of the game object. The code was fine.

**Try it.** Turn on the movement log, send a survivor across a house with "Send nearest survivor to a tile", and look for one "plans a way" line, then "keeps to the plan" lines.

---

## 81. When the game won't tell you, look and expire (a building that changes, v0.1.76)

**What we built.** Survivors now notice when the way through a building has changed. At each door they check every door and window still ahead on their route, not just the next one, so a barricade three rooms on is spotted at the first door after it appears. If something in a building is taken away or broken, its map is redrawn and anyone walking through it plans again. Maps also go stale after a game hour, so walls and doors you build get noticed. Archways are checked for a new wall.

**The idea: events where they exist, a time limit where they don't.** The plan was to listen to the game's events for "something was built here". Reading the jar showed that in single player the game only announces removals. Building a wall, barricading and smashing a window fire no event at all. So the fix has three parts:

```lua
for _, ev in ipairs({ "OnObjectAboutToBeRemoved", "OnTileRemoved", "OnDestroyIsoThumpable" }) do
    if Events ~= nil and Events[ev] ~= nil then Events[ev].Add(onRemoved) end
end
```

Removals use the events. Additions use an expiry date: each map remembers the game minute it was built, and after 60 minutes it is rebuilt when next needed. Things on the route itself (barricades, locks, walls in archways) are read live from the game whenever a route is checked. Because it's live, no event is needed for those.

**What went wrong.** Three things. Kahlua has no `next()`, which I had used to ask "is the map list empty?". KAHLUA-LUA51.md lists it, and a loop that stops at the first entry replaced it. The new tests found the test building's doors gone, because a later test section had cleared them, so the section adds its own. And one check stayed silent when broken: a rebuilt map mid-walk. The test now calls the planner directly after the rebuild.

**Try it.** Send a survivor through a house, and while they walk, barricade a window or lock a door further along their route. The console says they "can't be used now, and plans again" at their next door.


## 82. Do what the game does for a player, minus the one line that breaks (double doors and locked doors, v0.1.77)

**What we built.** Survivors now open double doors and most gates. At a locked door they rattle it, with the game's own "locked" sound and the door's little shake, the same as when you try one. If they're indoors, they unlock it from the inside, as a player can. A door the map marks as never openable stays shut.

**The idea: copy the game's steps, not its function.** The game's own door function (`ToggleDoor`) crashes for a zombie body: its last line asks "is this the local player?" and the body isn't a player. So we read that function in the jar and did its steps ourselves. For double doors, the function hands off to another one that takes no character at all, so it's safe to call straight away:

```lua
if IsoDoor.getDoubleDoorIndex(door) ~= -1 then
    if IsoDoor.isDoubleDoorObstructed(door) then return false, "something is in the way of the double door" end
    IsoDoor.toggleDoubleDoor(door, true)
```

The "unlock from inside" rule is a private function in the game, so Lua can't call it. It's only four checks, though: are you indoors, are you in the room on one side of the door, and is the door not marked `forceLocked`. We wrote those four checks in Lua (`fromInside`).

**What went wrong.** The route planner already counted a locked door between two rooms as usable, but the door opener refused every locked door. So a survivor planned a route through a locked inside door, got there, couldn't open it, and gave up. Your console showed it. Now the planner and the opener follow the same rule. Garage doors still stay shut: the game's "is a car in the way?" check is private, and guessing could put a door through a car.

**Try it.** In the debug menu, lock an inside door of a house. Send a survivor from one room to the other through it. They should open it without a rattle. Then send one from outside to a locked front door: you'll hear the rattle once, then they look for another way.

## 83. Round the house, not through it (v0.1.78)

**What happened.** You sent a survivor to a spot outside, on the far side of the house she was in. She left by the west door, walked back in, stood at a locked door facing the goal, planned her way out by the west door again, and did that over and over.

**Why.** Two helpers each did their own part right. The room-and-door plan got her outside. Once outside, the game's own route took over, and for a zombie body that route runs through any door a zombie could bang on. So it led back through the house to the locked door. Then the plan got her out again. Neither one was wrong alone; together they made a circle.

**The fix.** When she and the goal are both outside and a building is on the straight line between them, she walks by the building's corners:

```lua
for c = 1, 4 do
    if rOk[c] and rG[c] < RBIG and not (rX[c] == sqx and rY[c] == sqy)
            and not hitsBox(bx, by, rX[c] + 0.5, rY[c] + 0.5, hx0, hy0, hx2, hy2) then
        local v = math.sqrt(HN.dist2(bx, by, rX[c] + 0.5, rY[c] + 0.5)) + rG[c]
        if v < best then best, bc = v, c end
    end
end
```

Four corners. For each: can I walk to it without crossing the house (`hitsBox`), and how far is it from there to the goal (`rG[c]`)? Keep the smallest total.

**The idea: best of a few.** `best` starts huge, and each candidate that beats it takes its place. With 4 candidates you don't need anything cleverer.

**The idea: ask again instead of remembering.** Only the first corner is set as the next stop. On reaching it the same question is asked from there. No list of corners is kept, so there is nothing to go stale.

**What went wrong.** Standing on a corner, "this corner" and "the next corner" came out as exactly the same distance, the first one found won, and she stopped. A tie in a "best of" loop goes to whoever comes first, so the one you are standing on has to be ruled out by hand.

**Try it.** Send a survivor from one side of a house to the other, both spots outside. The console shows `goes round the building by ...` once or twice, then `arrived`.

## 84. Don't let them know what they can't see (v0.1.79)

**Your question.** "Why did she plan the west way when she didn't know the door was locked yet?"

**The answer.** The plan was cheating. For every door it asked the game "are you locked?" and struck the locked ones off before she had taken a step. Handy for us, but no person can see a lock from across a room.

**What we built.** Planning now only uses what eyes can tell: boards, something in the way, a broken door. Whether a door opens is found out by trying it. If it doesn't, she remembers:

```lua
function Walk.remember(rec, ax, ay, bx, by, z, forGood)
    local now = getGameTime():getWorldAgeHours()
    local m = rec.shut
    if m == nil then
        m = {}
        rec.shut = m
    end
    ...
    m[k] = now
end
```

`rec` is that one survivor's save record, so the memory is hers alone and is saved with her. What is stored is tiny: a number that names the door, and the game hour she tried it.

**The idea: store when, not whether.** We don't store "locked = true" and then need something to switch it off later. We store the hour. Reading it is `now - t < 1`: under an hour old, she still believes it; older, it no longer counts. Nothing has to run to make her forget.

**The idea: a number as a name.** A door is named by one number built from its place (`x`, `y`, floor, which edge). Building a text name like `"900,901"` makes a new string every time; a number costs nothing, and the plan asks about every shut door.

**Two kinds of "didn't open".** A locked front door tried from the street only tells her "not from out here": from inside she can unlock it, as you can. A door that won't open even from inside is remembered as "not at all".

**What went wrong.** An unrelated check far down the test file failed. The tests' fake dice are one counter for the whole file, the new code rolled them a different number of times, and a survivor in a later test was made in a different spot. That section now starts its dice from a fixed number. Shared hidden state makes far-apart things break each other.

**Try it.** Lock a house's front door, stand a survivor outside and send them in. They walk to the door, rattle it, and go for another door or a window. Send them again: this time they skip the front door.

## 85. The same rule, a second time (v0.1.80)

**What we built.** Windows now follow the door rule from lesson 84. A window that is locked for good looks like any other window, so a survivor plans to climb through it, tries it at the sill, finds it won't open, remembers that for a game hour, and looks for another way. Smashing is only chosen for a window they have already tried.

**The change is one line in the plan:**

```lua
elseif Walk.knownShut(st.rec, l.ax, l.ay, l.bx, l.by, l.z) == 0 or routeWindow(obj) then
    cost = Walk.COST_WINDOW
elseif smashable(obj) then
    if not allowSmash then return nil end
```

Read it top to bottom: "if she remembers nothing about this window, or it really does open: it's an ordinary window. Otherwise, if it can be smashed: it's a smash." The order of an `if / elseif` chain is the rule. The first line that is true wins, so "she doesn't know yet" has to come before "it's locked".

**The idea: reuse, don't rebuild.** The memory from lesson 84 (`Walk.remember`, `Walk.knownShut`) didn't change at all. It was written about "a thing between two squares that didn't open", not about doors, so a window fits it as it is. When a helper is named for the general thing, the second use is nearly free.

**What went wrong.** A test I wrote expected: try the south window, then smash it. The code did something else: it went to try the west window first. The code was right and my test was wrong, because nobody smashes glass while there is still a window they haven't tried. A failing test sometimes tells you your own idea of the rule was sloppy.

**Try it.** Send a survivor into a shop whose windows don't open and whose door is locked. The console shows `tries the window ...: it won't open` at each one before any `to smash it`.

## 86. How long would a person remember? (v0.1.81)

**Your call.** The locked-door memory "should be whatever is most realistic in real life".

**What changed.** Two things a real person does:

- They don't forget a locked door in an hour. It's a game day now.
- Seeing beats remembering. If the door they remember as locked is standing open, or they open it themselves, the memory is dropped on the spot:

```lua
function Walk.forget(rec, ax, ay, bx, by, z)
    local m = rec ~= nil and rec.shut or nil
    if m == nil then return end
    local k = edgeKey(ax, ay, bx, by, z)
    m[k], m[k + 1] = nil, nil
end
```

Setting a table entry to `nil` removes it. `m[k], m[k + 1] = nil, nil` clears both kinds of memory for that door in one line.

**The idea: a number with a name.** The hour became a day by changing one line, `Walk.SHUT_HOURS = 24`, because the number was never written into the rules themselves. Every rule says `Walk.SHUT_HOURS`. When you want to tune how forgetful they are, that is the only place to look.

**What went wrong.** Writing the new tests showed an old mistake. A door that stays locked even from inside the room was being filed as "locked from outside only", so a survivor would have walked up and tried it from inside on every trip. The check that decided this asked "can it be unlocked from here?", and for that kind of door the answer is always no, which made it look like she was standing outside. It now asks the plain question: "is she standing in the room?"

**Also.** "Show them" in the test window now lists each survivor's nerve, like `nerve 30 (panics x1.2)`, so you can see that people differ without staging zombies.

**Try it.** Set `Walk.SHUT_HOURS = 0.1` and they will try a locked door again after six game minutes. Put it back to 24.

## 87. One loop, four causes (v0.1.82)

**What happened.** Faye was inside a shop with a goal on the forecourt out front. She tried the front door (locked), tried every shop window (none open), stood half a minute at a window with a box in front of it, left by the back door, walked back in, and went round again.

**Why.** Your console showed four separate things, each small:

1. **The front door should have opened.** From inside, a survivor unlocks a door as a player does. Our check asked the door for "the square on the other side from her", which is the street. A front door also *stands* on the street square. So both squares we looked at were outside, and the door stayed locked. The game's own rule looks at the door's square and the square across its edge. Now we do too:

```lua
local ox, oy = sq:getX(), sq:getY()
if door:isNorth() then oy = oy - 1 else ox = ox - 1 end
local other = getCell():getGridSquare(ox, oy, sq:getZ())
return other ~= nil and other:getRoom() == room
```

A door sits on the north or west edge of its square, so the square across it is one step north or one step west.

2. **Going round the building never started.** It used the game's outline box for the building, and that box includes outdoor areas like a forecourt. Her goal read as "inside the building". Now the box is measured round the rooms.

3. **Nothing stopped the loop.** She now remembers, for one walk, which place she left by which door. Leaving the same place by the same door twice means it led back, so it is struck off and something else is planned.

4. **The box.** A crate in front of a window can be seen. Such a window is no longer planned at all.

**The idea: check your stand-ins.** Three of the four were a stand-in that was nearly right: "the far side from her" for "the square across the edge", "the building's box" for "the rooms' box", "what the plan says" for "where she actually went". Each worked in the first house we tried. When something only fails in some buildings, look at what the code *assumes* is the same thing.

**What went wrong on the way.** The first loop check counted a door as used when it was *planned*. A window she had tried, found shut and then chose to smash was "planned twice" and got struck off. It now counts only once she has stepped through.

**Try it.** Send a survivor from inside a locked shop to the pavement out front. She should unlock the front door and walk out.

## 88. Use the tool you already have (v0.1.83)

**What happened.** Sent back into the shop, Faye found the front door locked and planned for the back door. Then she stood still, wrote the back door off, and broke a window. The game's route to the back door ran straight through the locked front door.

**Why.** "Walk round the building" (lesson 83) only ran when the *goal* was outside. A door on the far side of the building is the same problem, but the code never asked.

**The fix reuses two things we already had:**

- the corner finder from lesson 83, now a helper that takes any spot to head for, not only the goal;
- the *detour* from the fence lesson (52): a stop on the way that leaves the plan alone.

```lua
st.detour = { ax = cx, ay = cy, bx = cx, by = cy, z = z, n = 2, round = true }
```

That one line says "first go to this corner". The plan still says "back door". When she reaches the corner the same question is asked again from there.

**The idea: a helper that takes its target as an argument.** The old function read the goal itself (`rec.goalX`). Pulling that out so the caller passes the spot in made it usable for a second job with no copy of the code.

**What went wrong.** The first run did nothing at all. The helper was written further down the file than the code that calls it, and in Lua a `local function` doesn't exist above the line where it is written, so the call found nothing. The fix is to announce the name early and fill it in later:

```lua
local roundVia -- defined with the round-a-building code
...
function roundVia(body, rec, st) ... end
```

Our safety net (`HN.tryOnce`) caught the error, logged one line and switched that piece off instead of breaking the walk. The test noticed because she never went round.

**Try it.** Lock a house's front door, stand a survivor in front of it and send them inside. They rattle the door, then walk round the outside to the back door.

## 89. What she knows is a list she built herself (v0.1.84)

**Your point.** "Technically she might not know there's a back door."

**What was wrong.** The plan used the building's map, and the map holds every door and window. So she "knew" the back door of a shop she had only seen from the front.

**What we built.** Each survivor has her own list of ways in and out that she knows. A plan may only use an outside door or window that is on her list:

```lua
if (l.a == "out" or l.b == "out") and st.rec ~= nil and not st.anyWay
        and not Walk.knowsWay(st.rec, l) then
    return nil
end
```

`return nil` here means "for her, this door isn't there". The map is still the same for everyone. Only the question "may I use it?" is now asked per person.

She adds to the list by standing in a room (its doors), by trying or using a door, and by seeing one from outside with a clear line to it.

**The idea: one shared truth, many private views.** The map is the world: one copy, read once. Each survivor's list is just door numbers, a few dozen at most. That is far cheaper than giving everyone their own map, and it is what lets two survivors disagree about the same building.

**When she knows no way in.** She walks round the building corner by corner and looks from each. The first corner is the nearest. After that she picks the corner furthest from where she started, so she keeps going round the back instead of turning back past the front.

**Look round, or break in?** Two prices again, like the fence (lesson 52). Walking round costs about half the way round the building. Breaking a window she knows won't open costs 30. While she is being chased the walk counts three times, so a chased survivor breaks in where a calm one goes looking.

**Two kinds of looking.** When she stops to plan she turns and looks at the whole building. While she walks she only notices what is in front of her, the same view cone used for spotting zombies and you.

**What went wrong.** Twice a new helper was called from higher up the file than where it was written, which in Lua means it doesn't exist yet. Both times the safety net switched that piece off and a test showed she "did nothing". The file is long enough now that this keeps happening, which is the reason to split it.

**Try it.** Lock a shop's front door, stand a survivor out front facing it, and send her in. She tries the door, walks round the building, and goes in at the back. Send her again from the front: she goes straight round.

## 90. When a file gets too long, give part of it a name (v0.1.85)

**What we did.** Nothing a player can see. The code for "what does this survivor know about that door?" moved out of the walking file into its own file, `HN_Know.lua`. Your idea: "if there is a module you are missing that can help you, write it."

**Why it helps.** In Lua a `local function` only exists below the line where it is written. In a 2,100-line file that bit us three times in two days: code near the top called a helper written near the bottom and found nothing. A module doesn't have that problem, because it is reached through a table that is filled in before anyone calls it:

```lua
local Know = require "HumanNature/HN_Know"
...
if Know.knowsWay(st.rec, l) then
```

`require` runs the other file once and hands back the table it returns. `Know.knowsWay` is looked up at the moment of the call, so the order of the code no longer matters.

**The idea: a module is a table of functions with one job.** `HN_Know.lua` ends with `return Know`. Everything it offers hangs on that table. The walking file asks it questions and it moves nobody. When survivors later break down doors, or remember where food was, that knowledge has a home that isn't the walking code.

**How we knew nothing broke.** A move like this should change no behaviour at all, so the proof is that every one of the 1,436 checks gives the same answer before and after. That is what a big pile of tests buys you: the freedom to tidy.

**Try it.** Open `HN_Know.lua` and read only the first 20 lines. They say what the file is for and how often it runs. Every file in the mod starts that way.

## 91. Finding a way round, one square at a time (v0.1.86)

**What we built.** Your log showed Brandon standing in the nook of an odd-shaped house at a locked door, then setting off for doors inside the house he couldn't get to. The "walk round the building" from lesson 83 only knew the four corners of a box drawn round the house. Stand inside that box (a nook, a porch, the inside of an L) and it gave up. Now the mod works out a real walking route over open ground, for any shape.

**The idea: a search that spreads out like water.** Start on the survivor's square. Look at the 8 squares around it. Each one you can walk onto gets a note: "I got here in this many steps, from that square." Then do the same from the most promising noted square, and again, until you stand on the goal. Read the notes backward and you have the route. "Most promising" is the trick: steps so far, plus a straight-line guess of the steps still to go. That keeps the search heading for the goal instead of flooding the whole yard. It has a name, A* ("A star").

```lua
local ng = gHere + step                     -- steps to get to the next square this way
if not done[j] and (g[j] == nil or ng < g[j]) then
    g[j] = ng                               -- best way found to square j so far
    par[j] = i                              -- "I came from square i"
    push(j, ng + far + (SQRT2 - 1) * near)  -- steps so far + a guess at the rest
end
```

`g`, `par` and `done` are plain tables with a square's number as the key. `push` puts the square in a heap: a list kept in such an order that the smallest number is always first, so "most promising" is one cheap pop.

**What counts as walkable.** Loaded, not in a room, nothing solid on it, and no wall or shut door on the edge you cross. A low fence can be crossed for 4 extra steps, the same price as in lesson 52, so the search itself decides "hop it or walk round its end". A step corner to corner is only allowed when both squares beside it are open, or the route would clip the corner of a wall.

**Only the corners are kept.** The search gives a chain of maybe 30 squares. A walker needs only the turning points. So from each stop we keep going along the chain while the next square can still be reached in a straight open line, and keep the last one that can. A trip round a house comes out as two or three stops. The game's own route finder walks each straight piece; it is good at open ground, it is only doors it gets wrong.

**Why not make the game do it.** I read the game's code for a switch first. A zombie's route is always asked for with "can bang on doors" on, hard-wired. There is a per-character list of "doors I know are blocked" that mods can write, but the route finder the game runs by default never reads it. So no switch.

**Keeping it cheap.** Nothing runs on a timer. A walk with both ends outside does one check along the straight line. Only if that line meets a wall does a search run, once, inside a box round the building plus 3 tiles, and it gives up after 3,000 squares. The stops are kept for the walk, so reaching a corner costs nothing. With debug on, the console says what each search cost: `works out the way round to x,y: 2 corner(s), 180 squares looked at, 4 ms`.

**Three smaller fixes from the same log.**
- Choosing between two doors, the walk outside was measured as the crow flies, straight through the house. A door on the far side looked "as near" as one along his own wall. Now the guess goes round the house.
- A stuck survivor looking around for another way took any door within 6 tiles, also one between two rooms he wasn't in. Now only a way that starts where he stands.
- The Spawn button handed the survivor a first stop itself, and picked a spot inside the house. Now it only names the goal and the survivor plans the way.

**What went wrong.** My first version called a shut door in open ground a wall, so a survivor would have walked round a garden gate, or hopped the fence beside it. An old check (a lone door in a field) caught it. A gate is now "something small": the game walks up to it and the survivor opens it. And one unrelated check counted every sneeze since the tests began; a test survivor sneezing by chance in my new section broke it. It now counts from its own start.

**Try it.** Turn Debug tools on. Find an L-shaped house, stand a survivor in the inside corner, and send them to the far side. Watch the console for `works out the way round` and read the squares and the milliseconds. Then try a bigger building and see how the numbers grow.

## 92. One number in two places (v0.1.87)

**What your log showed.** The route finder from lesson 91 worked in the game: `works out the way round ... 203 squares looked at, 6 ms`. But Leila walked round the store at night, passed 14 tiles from an open door, never saw it, went off through a gate, and turned back the other way.

**The cause: two different sums for "how far can she see".** Seeing a zombie used one sum: 70 tiles by day, scaled down by the light. Seeing a door used another I wrote in lesson 89: 20 tiles times the light. By day both feel fine. At night the first gives 24 tiles and the second gives 7. So she could spot a zombie across the street but not a doorway a few steps past her nose.

```lua
local range = Sense.RANGE * (Sense.light or 1) * (Sense.weather or 1)
if range > Know.SEE_WAY then range = Know.SEE_WAY end
if range < Know.SEE_MIN then range = Know.SEE_MIN end
```

`Sense.RANGE`, `Sense.light` and `Sense.weather` are the same three numbers her eyes already use for zombies. Now doors use them too, with a cap of 30 tiles.

**The idea: don't write the same rule twice.** When two pieces of code answer the same question ("how far can she see?"), they should read the same numbers. If each has its own copy, they drift apart, and it only shows in a case you didn't try, like night.

**The rest of that walk, fixed too.**
- *She changed her mind near the corner.* Each time she saw something new she picked a corner afresh, and the rule "furthest from where I started" then named the corner at the other end. Now the corner she is heading for is kept until she stands on it.
- *She set off for a corner she couldn't get to.* The search said "walled in" (a fenced yard), and she went anyway by whatever way the game found. Now that corner is crossed off and the next one is taken.
- *"Walled in" was said too soon.* The search only looked 3 tiles beyond the house. Now a failed search is tried once more, 10 tiles out.
- *Gates.* A shut garden gate now counts as a door to open on the way, and she opens it when she gets there.
- *An open door seen too late.* On her way to break a window, a newly seen door changed nothing. Now it makes a new plan.

**What went wrong while fixing.** One function returns three values (x, y, floor) and I read the third as "no way found". The floor is 0, and in Lua **0 counts as true** (only `nil` and `false` are false). So every corner on the ground floor read as "no way". The checks caught it at once. The "no way" flag is now a fourth value of its own.

```lua
local wx, wy, _, noWay = roundCorner(body, rec, st, cx, cy)
```

**How fast is the search, really?** Your log gave real numbers: about 30 squares per millisecond (203 squares in 6 ms). So the limit came down from 3,000 squares to 1,500: at most about 50 ms for a search, and only on a walk that can't be solved.

**Try it.** Same store, at night. Lock the front, leave a side door open, and send someone in from the far side. She should walk round, see the open door from well back, and go in by it. Then do it on a night with no moon and see how much closer she has to get.

## 93. Weigh the choices instead of computing one answer (fleeing somewhere safer, v0.1.88)

**What we built.** A survivor running from zombies used to run straight away from the ones close by. Any group further off was ignored, so they could run right into it. Now they look at 16 spots (8 directions, near and far) and give each one a score: how far it is from every zombie they know about, how close any of those zombies comes to the path there, and a little for pointing away. They take the best spot that has free ground and a clear straight way. A way they got stuck in is crossed off for 8 seconds.

**The idea: score a short list.** One formula ("the average of away from each zombie") gives one answer, and when that answer is bad there's nothing to fall back on. A short list of choices, each with a score, lets you add new reasons later without rewriting the picker: each reason is one more term in the sum.

```lua
cs[m] = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + align
```

`e2` is the squared distance from the spot to the nearest known zombie, `p2` is how close one comes to the path, and `align` is the small bonus for heading away. The cheap math runs on all 16 spots. The costly game questions ("is there a wall in the way?") are asked only of the best few, best first, and the search stops as soon as nothing left can beat the pick.

**What went wrong.** The first version stopped after 3 wall checks. When the 3 best spots were all in the same blocked direction, it never looked north, and picked a spot behind a wall. Now one wall check per direction counts for both spots in that direction. Two mutation checks first passed when they shouldn't have, because no test needed the cap or the early stop. Two small tests fixed that: walls on every side, and open ground with a count of the lookups.

**Try it.** Turn on debug lines, put two zombies on one side of a survivor and three more a little way off on the other side. The console line "picks the way out toward x,y" shows them run off sideways, between the two groups.

## 94. Decide from what the character knows, not from what the game knows (losing the zombies, v0.1.89)

**What we built.** A fleeing survivor now prefers places the nearest zombie can't see, like round a house corner. Once they haven't seen any zombie for 3 seconds, and the last one they saw was at least 6 tiles off, they've "lost them": they slow to a walk and creep, so their footsteps don't bring the zombies back. If they see a zombie again, they speed up. There's also a new button, "Escape test", that sets the whole scene up and says PASS or FAIL.

**The idea: the survivor's own memory is the source.** The mod also tracks which zombies are chasing each survivor, so it could have asked "is anyone still chasing me?". A real person can't know that. So the rule uses only the survivor's memory of where they last saw zombies, and when:

```lua
if st.fleeing and now - lastSeen >= Flee.LOST_MS
        and (spot2 == nil or spot2 >= Flee.LOST_FAR * Flee.LOST_FAR) then
```

`lastSeen` is the newest time in their memory of zombie sightings. `spot2` is how far (squared) they are from the nearest place they remember one.

**What went wrong.** The first try called them "lost" as soon as nothing was in sight. An old test caught it: a zombie vanished 3 tiles away and the survivor slowed to a walk at once. A zombie 3 tiles back is probably just round the corner, so now the last sighting has to be at least 6 tiles off. Then the hiding check spent both of its tries on the same direction (near and far spot), and the search stopped before trying any other direction. Fix: one hiding check per direction, and keep looking while a bonus could still change the winner.

**Try it.** Spawn a survivor in a street with houses, stand back (or turn on Invisible), and press "Escape test" in the test window. In under a minute the console says PASS or FAIL, with how long it took them to get out of sight.

## 95. Watch the same thing twice to see where it's going (being followed, v0.1.90)

**What we built.** Your escape test showed a survivor walking away from 3 zombies and stopping. They followed, so she walked off again, and again, never out of their sight. Now she watches the nearest zombie she can see. If it keeps coming her way, she runs until she's out of its sight, then creeps.

**The idea: remember one thing, compare it next time.** One look at a zombie tells you where it is. Two looks at the same zombie a second apart tell you where it's going. We keep the zombie itself (`st.fzObj`) and where it stood, and a second later work out how far it moved toward her:

```lua
if len > 0.1 and ((fx0 - st.fzX) * tx + (fy0 - st.fzY) * ty) / len >= Flee.FOLLOW_STEP then
```

`(tx, ty)` points from the zombie to her. The sum is the "dot product": it measures how much of the zombie's step was in her direction. Toward her it's positive, away it's negative, and sideways it's near zero.

**What went wrong.** The first test said "slow but steady isn't following". The test was wrong, not the code: the first look only starts the watch, so it needed one more half-second step. Also, a mutation that let her "see" a zombie coming behind a wall wasn't caught until a test for that was added. She may only judge what she can actually see.

**Try it.** Press "Escape test" again and stand back. Now she should run once the zombies come after her, and creep once she's out of sight. Wait for the PASS or FAIL line (up to 45 seconds).

## 96. Sample everything near you, not a few lines (finding a house, v0.1.91)

**What we built.** The escape test said "no house within 15 tiles" in a street full of houses. It had only looked along 8 straight lines from the survivor (north, north-east, east and so on). A house sitting between two of those lines was invisible to it. Now it checks every square in rings round the survivor, nearest ring first, and stops at the first house.

**The idea: rings.** Ring 2 is the edge of a 5x5 box round the survivor, ring 3 the edge of a 7x7 box, and so on. A square is on the ring if it sits on the box's edge:

```lua
if hd == nil and (dx == -r or dx == r or dy == -r or dy == r) then
```

Going out ring by ring finds the nearest house first, and once one is found the search stops.

**What went wrong.** At 10 tiles out, two of the 8 lines are about 7 tiles apart, so a small house fits right between them. The harness test had put its house straight east, on one of the lines, so it passed. The new test puts the house 7 east and 3 north, between two lines, and the old code fails it.

**Try it.** Stand a survivor near any house, off at an angle, and press "Escape test". It should start instead of saying NOT RUN.

## 97. Test what you actually want, not a sign of it (the escape test's verdict, v0.1.92)

**What we built.** Your second escape test: the survivor ran, climbed a fence, all three zombies forgot her, and she felt safe. The test said FAIL anyway. It had been checking for one *sign* of escaping (she went quiet), not escaping itself. She never went quiet because she could still see the zombies far off, which was fine. Now PASS means: every zombie that followed her gave up, and she has stopped fleeing. Going quiet is reported as extra information.

**The idea: name the real goal, then measure that.** "Did they get away?" in code is "some zombies followed, none follows now, and the survivor is calm":

```lua
if e.chased and following == 0 and e.shookAt == nil then e.shookAt = t end
if following > 0 then e.shookAt = nil end
local away = e.shookAt ~= nil and not st.fleeing
```

The second line matters: if a zombie picks her trail up again, the escape doesn't count yet.

**What went wrong.** Besides the wrong goal, the test also stopped 9 seconds after she went quiet, while the zombies were still out searching. The harness showed it: at the end it still counted 3 zombies on her. Two of the new rules weren't covered at first (a follower coming back; ending while she still flees), so one more test scene was added to catch both.

**Try it.** Press "Escape test" again. It now finishes as soon as she is clear, often well before 45 seconds.

## 98. A small state machine: going, then hiding (behind a door, v0.1.93)

**What we built.** A fleeing survivor outdoors now weighs the house doors they know against open ground. If a door wins, they run in, shut it behind them, and go to the room furthest from it. They lock it, with no key, just as a player can from inside, but only when it matters: zombies in this world can open doors (your Cognition setting), or people are after them. Banging close by keeps them hiding. A zombie that actually gets inside sends them running again. New button: "Hide test".

**The idea: a tiny state machine.** Hiding happens in steps, and each step wants different behaviour. We keep one small table, `st.shelter`, with a `stage` field:

```lua
if sh.stage == "going" then
    -- indoors yet? then shut, lock if needed, head for the far room
    ...
    sh.stage, sh.at = "hide", now
```

"going": walk to the door, and give up if a zombie steps in the way or it takes 20 s. "hide": stay put, pick no new flee spots, and leave only once calm or found. Every pass asks just "what stage am I in?" and does that stage's small job. That's easier to follow than a pile of true/false flags.

**What went wrong.** All 28 new checks passed on the first run, which is suspicious, so mutation checks tried breaking the code on purpose. Two breaks went unnoticed. Writing a test for one of them found a real flaw: a zombie banging *outside* the door, 3 tiles away, counted as "found them", and the survivor would have run back out into it. Now only a zombie that's indoors counts.

**Try it.** Stand a survivor outside near a house, stand back, and press "Hide test". In under a minute: PASS, plus whether they locked the door.

## 99. Check the world, not your own note (the door left open, v0.1.94)

**What we built.** Your hide test: the survivor ran for a door that turned out to be locked, went in by the door beside it, and left that one open. The code had "shut" the planned door, which was already shut, and believed it. The test believed the survivor and said PASS. Now, once inside, the survivor shuts the open outside door nearest them, which is the one they really came in by. And the test looks for itself: any outside door still open next to them is a FAIL.

**The idea: verify against the world.** A note like "I shut the door" is only as good as whatever wrote it. The fix asks the game directly:

```lua
local shut = door ~= nil and HN.tryOnce("flee.shut", Walk.closeDoor, door, body) == true
    and not door:IsOpen()
```

`closeDoor` saying "done" isn't enough; the door must actually be shut now. The test does the same with `Walk.openDoorOut`: it looks around the doorway for an open outside door instead of reading the survivor's note.

**What went wrong.** Two things trusted each other: the survivor trusted its plan, and the test trusted the survivor. The new harness test fakes a door-closer that says "shut" but does nothing, and checks that both the survivor's line and the test's verdict see through it.

**Try it.** Run "Hide test" next to a house with a double door or two doors side by side. Whichever one they come in by should end up shut.

## 100. A hook: build the machine now, plug in the source later (running to people, v0.1.95)

**What we built.** A fleeing survivor can now run to someone they trust instead of into the open: to the place they last saw that person, never where the person actually is now. Nobody trusts anybody yet, because groups don't exist. So the "who do I trust" part is a hook, an empty slot that the groups code will fill. To test it today, the "Ally test" button makes the nearest survivor trust you for the length of the test.

**The idea: a hook is a function variable that starts as nil.**

```lua
Flee.alliesHook = nil     -- later (groups): fn(rec, st, now, add), add(x, y, z, name) per person
...
if Flee.alliesHook ~= nil then HN.tryOnce("flee.allies", Flee.alliesHook, rec, st, now, addAlly) end
```

Everything that *uses* allies (scoring, the clearance rule, the log line, the tests) is built and tested now. When groups exist, they set `Flee.alliesHook` to a function that calls `add(...)` for each friend, and running to friends just works. The harness already tests this with a fake friend called Pat.

**What went wrong.** The ally test's state variable was declared below the hide test that checks it. In Lua, a `local` only exists from its line downward, so the hide test was reading a global of the same name, which is always nil. Nothing crashed: it would just have let two tests run at once. Moving the declaration up fixed it. Lesson: declare shared locals above everything that uses them.

**Try it.** Stand 8 to 20 tiles from a survivor, in plain view (Invisible off), and press "Ally test". They should run to you.

## 101. The same sum, two answers: % in the game is not % in Lua (v0.1.96)

**What we built.** Your ally test crashed: "__mul not defined … in fleeSpot". After it the game switched fleeing off for the rest of the session, which is why Edith "never fled". The cause was one line choosing a direction out of 8:

```lua
local k = ((base - 1 + off) % 8) + 1      -- before
local k = HN.mod(base - 1 + off, 8) + 1   -- now
```

When the way out pointed due east (direction 1) and the code tried the next direction anticlockwise, the sum was `(-1) % 8`. Standard Lua 5.1, which my test harness runs, says 7. The game's own Lua (Kahlua) follows Java's rule and says −1. So in the game `k` came out as 0, `DIRX[0]` doesn't exist, and multiplying nothing threw the error. The escape and hide tests had happened never to point due east, so they never hit it.

**The idea: one helper for one meaning.** `HN.mod(a, b)` is `a - math.floor(a / b) * b`, which is Lua's rule, worked out by hand so it gives the same answer in both places. Every `%` in the mod now goes through it (21 places, most of them never negative, but now none can surprise us). A new harness check reads every mod file and fails if a bare `%` comes back. That matters because a bare `%` passes in the harness and breaks only in the game. The rule is in KAHLUA-LUA51.md too.

**What went wrong.** My harness runs plain Lua 5.1, so it couldn't see the difference. When the game and the test bench disagree about the language itself, only an in-game run shows it. Your one-press tests are what found it.

**Try it.** Press "Ally test" again. Whichever way the zombies come from, no crash.

## 102. Weights are opinions: write down the order you want (v0.1.97)

**What we built.** In your ally test Edith ran past you to an empty spot. Running to you scored 24.5. The spot scored 27.9, because it was hidden from the zombies (worth 5 more) and pointed straight away from them (3 more). Each piece of the scoring was sensible on its own, but together they put open ground above a trusted person. Now running to someone you trust is worth 10, not 5.

**The idea: decide the order first, then pick numbers that keep it.** The order we want is: a person they trust, then a door to hide behind, then open ground. The most open ground can add is 5 + 3 = 8, and a door adds 6. So the person's bonus has to beat both, and 10 does. The comment beside the number now gives that reason, so the next change doesn't quietly break the order:

```lua
-- A person they trust comes first, then a door, then open ground: 10,
-- against a door's 6 and the most a spot of ground can add (hiding 5 + heading away 3).
Flee.ALLY_BONUS = 10
```

**What went wrong.** The harness tests put you far off to one side, where your direction never matched "away", so a weak bonus still won. In game you stood right where she was running anyway. The new test copies your setup (you 6 tiles ahead, the zombies 6 behind, open ground hidden past you), and it fails with the old 5.

**Try it.** Press "Ally test" again, standing about 8 tiles from the survivor.

## 103. Notice a change by remembering the last thing you saw (doors behind them, v0.1.98)

**What we built.** Survivors now shut doors behind them by your four rules: leave a door as they found it; always shut an outside door going in; shut every door when fleeing; and never shut one in the face of someone right behind them. It also happens faster. The check runs in the walking step, about 4 times a second, so the door shuts the moment they're through. Before, it ran once a second, after they were already well inside.

**The idea: keep yesterday's answer and compare.** To know that someone *just* went through a door, you need where they were a moment ago. Each pass keeps the square they stand on, and only when it changes do we ask the game about doors:

```lua
local px, py, pz = st.dwX, st.dwY, st.dwZ
st.dwX, st.dwY, st.dwZ = x, y, z
if px == nil or pz ~= z or (px == x and py == y) then return end
```

Standing still costs nothing. Moving one square costs one or two door lookups. A sprint that skips a square in one pass is checked along both possible routes, so a door can't slip between them.

**What went wrong.** Three older tests expected a door to stay open after a survivor went in. Under your new "shut going inside" rule they were the ones out of date, so they were updated. One new check ("standing still asks nothing") couldn't fail, because the fake world wasn't counting door lookups. It counts them now.

**Try it.** With debug lines on, send a survivor through a shut door between two rooms: they open it, walk through and shut it. Stand right behind them when they go through and the door stays open for you.

## 104. Measure the thing you mean (the chase test's push, v0.1.99)

**What we built.** In your Run all checks, the chase test's zombie stood idle for all 12 seconds, and the test failed. The test has a backup: if the zombie hasn't moved after 4 seconds, it switches to a stronger "push" order. That backup never fired, because the zombie had shuffled half a tile *sideways*, and the test asked "has it moved from where it started?". Yes, it had, just not toward her. Now the test asks "has it got any nearer to her spot?":

```lua
if not t.push and now - t.startAt >= Chase.TEST_PUSH_MS and t.startD - d < Chase.TEST_PUSH_MOVE then
```

**The idea.** A number stands in for a question. "Distance from where it began" and "how much nearer it got" both measure moving, but only the second answers "is it coming?". If you pick the measure that matches the question, sideways shuffles, turns and stumbles can't fool it.

**What went wrong.** The harness only ever had test zombies stand perfectly still or walk straight at the survivor, so a sideways shuffle was never tried. The new case moves the zombie a tile sideways, and it fails on the old code.

**Try it.** Run all checks again. If the chase test's zombie dawdles, the console now shows "trying the route-finder push" after 4 seconds.

## 105. One rule, one place: work the answer out, don't set it everywhere (backing away quietly, v0.1.100)

**What we built.** A survivor who walks away from a zombie now creeps. Before, they left at an ordinary walk. A walk can be heard 7 tiles off, and they leave when a zombie is 7 tiles off, so the leaving itself called the zombie over. If the zombie does come for them they run, as before. On the way to a door or to someone they trust they still walk, because getting there matters more.

**The idea: a fact that follows from other facts should be worked out, not stored by hand.** "Are they creeping?" is not its own decision. It follows from three things already known: are they fleeing, what pace are they at, and where are they headed. So one small function works it out, and it is called right after the pace is set:

```lua
local function creep(body, st)
    local on = st.fleeing == true and (st.fleePace or 0) == 0 and st.fleeAlly == nil
        and not (st.shelter ~= nil and st.shelter.stage == "going")
    if on == (st.quiet == true) then return end
    if on then st.quiet = true else st.quiet = nil end
    st.quietUntil = nil
    HN.tryOnce("flee.quiet", Body.setQuiet, body, on)
end
```

The third line matters for speed: if the answer hasn't changed, nothing is sent to the game. The older code switched creeping on in one place and off in two others, and each new rule would have needed more of those. Now a new rule is one more `and` on the first line.

**What went wrong.** Nothing broke, but thinking it through found a trap. A creep is slow, and "cornered" meant "under 1 tile gained in 3 seconds". A creeping survivor might have been called cornered every few seconds and sent zigzagging. So a creeping survivor is now cornered only under 0.4 tiles in 3 seconds. One older test said "seen again: no longer quiet"; under the new rule that is only true when they run, so the test now checks both cases.

**Try it.** Stand a survivor outdoors with open ground in front of them and press "Creep test" in the test window (K). It makes one zombie 6 tiles in front of them and says PASS if they back away crouched. If it says NOT RUN because they ran, the zombie came for them at once: press again.

## 106. Before writing a new machine, look for one you already have (staying indoors, v0.1.101)

**What we built.** A survivor inside a house who sees a zombie outside no longer walks out of the house. If every zombie they know of nearby is outside their building, and no outside door near them stands open, they stay in. They creep a few tiles to a spot the zombie can't see, or keep still if there is none, and wait until it's calm. They never run in there. If a zombie is in the building with them, or the front door is open, they flee as before.

**The idea: the house is already a hiding place.** Hiding behind a door (lesson 98) was built as two stages: "going" to the door, then "hide" once inside. The hide stage already knew everything needed here: pick no new place to run to, stay until calm, let banging at the door keep you in, and run if a zombie gets in. A survivor who is indoors already has simply done the "going" part. So staying in is one line that drops them into the second stage:

```lua
st.shelter = { stage = "hide", at = now, inside = true }
```

Everything after that is the old, tested code. The only new parts are the question ("is everything I know of outside, and is the door shut?") and the step back out of sight.

**What went wrong.** Three things, all in the tests. I put the test zombie "at the window" on a square that was really inside the room, so the survivor rightly ran. One made-up survivor's sprint was left on the body they all share, so the next check read it. And one of my break-it checks passed when it should have failed: the rule I broke was never reached, because the "give up after 4 looks" limit stopped the search first. I moved the trap to the first square tried, and then it bit.

**Try it.** Send a survivor into a house, next to a window, shut the door, and press "Indoors test" in the test window (K). It makes a zombie on ground they can see through the window, and says PASS if they stay in.

## 107. Two kinds of memory: what I see now, and where it was (dangerous places, v0.1.102)

**What we built.** A survivor used to forget a zombie 20 seconds after last seeing it, then walk straight back to what they were doing, through the spot they had just run from. Then run again. Now, when they feel safe, the places where they saw zombies are remembered as dangerous: 10 game minutes for a few zombies, an hour for a crowd. Going back is a choice with three answers. If the zombies were only on the way, they go round. If they were at the place they were heading for, they wait. If they get scared off twice more on the way back, they give that goal up.

**The idea: a fast memory and a slow one.** The 20-second memory is for fleeing: it follows zombies as they move, so it has to forget fast. The new one is for deciding: it holds a place, not a zombie, and it fades slowly. They are two small tables, and neither had to change to make room for the other. The slow one has 4 slots, and a new place takes a slot this way:

```lua
if t == nil or wnow - t >= Flee.dangerMinutes(rec, d.n[s]) then
    if free == nil then free = s end          -- empty or faded: can be used
else
    if d.z[s] == z and HN.dist2(x, y, d.x[s], d.y[s]) <= m2 then
        d.x[s], d.y[s], d.t[s] = x, y, wnow   -- the same place: just move it
        return s
    end
    if oldest == nil or t < d.t[oldest] then oldest = s end
end
```

A fixed number of slots means the table never grows, however long someone plays. "Same place" merges, "faded" frees, and if all four are in use the oldest goes.

**What went wrong.** Geometry caught me. After walking round a place at 10 tiles, the straight line on to the goal always passes a little closer than 10, so they went round again, and again. Now the first check asks for 8 tiles of room and the legs after it for 6, with 3 legs at most. A break-it check also found a line of code that did nothing (breaking it changed no result), so it was removed.

**Try it.** Stand a survivor outdoors facing 22 tiles of open ground and press "Way-back test" in the test window (K). It sends them ahead past two zombies, takes the zombies away once they flee, and says PASS if they then go round the spot or wait, and FAIL if they walk straight back through it. It takes up to 80 seconds.

## 108. A new stage that adds no new senses (looking out before coming out, v0.1.103)

**What we built.** A hiding survivor used to walk out about 30 seconds after they last saw a zombie, even with one standing silent at the door. Now they hide longer (30 seconds with no sign of a zombie, on top of the 20 it takes to forget one), they listen while they hide, and before they come out they creep to a window they know of and look out for 4 seconds. If they see a zombie from the window, or hear one, they go back into hiding and the wait starts again.

**The idea: put them in the right place and let the old code do the rest.** Hiding was two stages, "going" and "hide" (lesson 98). Looking out is a third, "peek". It has no seeing code of its own. A fleeing survivor already looks all round once a second, and that look already goes through windows. So the new stage only has to stand them at the window, start a clock, and listen for what the looks report:

```lua
if nearD2 ~= nil and nearD2 <= Flee.CALM_RADIUS * Flee.CALM_RADIUS then
    Flee.peekBack(body, rec, st, z, " sees zombies from the window and goes back into hiding")
elseif sh.peekAt == nil then
    if HN.dist2(x, y, sh.px + 0.5, sh.py + 0.5) <= 2.25 then
        sh.peekAt = now          -- at the window: the 4 seconds start
```

`nearD2` is the distance to the nearest zombie they know of, which the pass had already worked out. Hearing works the same way: the one change was to let the listening run for someone who is hiding.

**What went wrong.** The first version said "at the window" when they were within a tile of it *or their walk had stopped*. But a walk also stops when it gives up. Someone stuck across the room would have "looked out" from there and walked out. The harness caught it with the body 2 tiles short. Now only the distance to the window counts, and a walk that gave up comes out with "the window could not be reached", which the one-press test reports as a FAIL. A test of mine also assumed they only knew the bedroom window. They had walked in through the hall, so they knew its window too, and it is nearer the door. The code was right and the test was wrong.

**Try it.** Stand a survivor outdoors near a house with windows and press "Come-out test" in the test window (K). It runs the hide test first, then watches them. PASS means they looked out of a window before coming out. It takes up to 3 minutes.

## 109. A hook that can't hurt (the leave-distance hook, v0.1.104)

**What we built.** Nothing a player will see. Two things from the review are left as hooks, on your call: the goal picker ("what now?" when a survivor feels safe again) and leaving sooner from a crowd or from a zombie coming at them. Each now has one named place where it will plug in. `Flee.safeHook` came with lesson 107. This one is `Flee.leaveHook`: it is handed the distance at which they would leave, and may hand back a different one.

**The idea: an empty hook costs one compare, and a broken one switches itself off.**

```lua
if Flee.leaveHook ~= nil then
    radius = HN.tryOnce("flee.leave", Flee.leaveHook, body, rec, st, now, radius, rec.goalX == nil and not st.fleeing) or radius
end
```

Three small things make it safe. `~= nil` means that while nothing is plugged in, the cost is one compare a pass. `HN.tryOnce` means that if whatever gets plugged in throws an error, it is logged once and never called again this session, and fleeing itself carries on. And `or radius` means a hook that answers nothing changes nothing. So a later system, or someone else's add-on, can't break running away by getting this wrong.

**What went wrong.** Nothing here. The break-it checks confirmed each of the three: take away `or radius` and a hook that answers nothing crashes the sum; the test caught it.

**Try it.** Nothing to see in game. In the Lua console: `HumanNature.Flee.leaveHook = function(body, rec, st, now, radius) return 20 end`, then make a zombie 15 tiles from a standing survivor. They leave at once. Set it back with `HumanNature.Flee.leaveHook = nil`.

## 110. A time budget (the scheduler, v0.1.105)

**What we built.** One scheduler that owns all background work. Before, one OnTick hook counted frames, and every 15th frame did a "brain pass"; every 4th pass, every survivor did all their thinking in that one frame. With 40 survivors, that is 40 survivors' sight, hearing and fleeing in a single frame, once a second: a hitch. Now every piece of work is a named job with a declared rate ("sense.update: every 1 game s, per survivor, staggered"), survivors take turns across the second, and no frame spends more than 2 ms on our work unless one job alone takes longer.

**The idea: a time budget is a stopwatch you check between jobs.** You can't stop a job halfway, but you can decide not to start the next one. Each frame reads the clock at the start, runs a due job, reads the clock again, and stops when the difference reaches the budget. What didn't run is still due, so it runs next frame, and the next frame starts where this one stopped so the same jobs aren't always last in line.

```lua
t = self:call(u.job, t, game)            -- run one job; t = the clock after it
u.nextAt = clockOf(u, game, t) + u.every
if t - frameStart >= self.budgetMs then return t, true end  -- out of time: stop here
```

The same clock read does two jobs: it checks the budget and it times the job, so every job's average and worst ms come for free ("Show job timings" in the test window).

**Stagger** is the other half. A per-survivor job with a 1 s rate and 40 survivors moves on one survivor every 1000 / 40 = 25 ms. So the work is the same per second, but it is spread thin instead of piled up.

**Why it works.** Lua can't pause a function, but a frame is short (17 ms at 60 fps), and our jobs are small (most well under 1 ms). Small jobs plus a check between them give smooth frames without threads.

**What went wrong.** The tests reload the mod between sessions, and the new file wasn't in their reload list. The second session got the first session's scheduler, still tied to the first session's clock: no survivor thought at all ("0 in 4 s"). Adding the file to the reload list fixed it. Then the self-test caught two bugs of mine: the clock-event queue only joined the job list when a timed job was added (a scheduler with only hourly jobs never drained it), and a test counter that wasn't zeroed. The break-it checks confirmed each new test fails when its rule is removed: no budget stop, no stagger, never switching off, the hour queue running at once, a job with no rate let in, dice that repeat.

**Also new: seeded dice.** `HN.Dice.next01(rec, "what")` gives a roll from the survivor's id, what it is for, and a counter kept in their record. Same survivor, same counter: same roll, even after a reload.

**Try it.** Open the test window (K), press "Scheduler self-test" (9 of 9 OK), walk around a while, then "Show job timings": the list shows each job, how often it runs, and its average and worst ms. Press "Change the budget" to try 1 ms and watch the same list.

## 111. Deciding what to do (the goal picker and a drink of water, v0.1.106)

**What we built.** Until now nothing in a survivor decided anything for itself: they stood still until you sent them somewhere, and their hunger and thirst only went up. Now a thirsty survivor goes and finds water. If they are in a building, they go through its rooms (bathroom first, then kitchen), look at a few squares a second, find the sink, stand at it and drink. If they are outside, they head for the nearest building. They remember the sink, so next time they go straight to it.

**The idea: scores, and thinking only when something changes.** Each goal gives a number. "Carry on" is 10. Thirsty is 65. The biggest number wins. The goal already in hand gets 15 extra so they don't flip between two things. They only think when there is news (a moodle changes, a goal ends, they feel safe after a scare), plus once every 10 game minutes in case something was missed.

```lua
for i = 1, #Goals.list do
    local goal = Goals.list[i]
    local s = HN.tryOnce("goals.score." .. goal.name, goal.score, rec, st, nowMin, x, y) or 0
    if g ~= nil and g.name == goal.name then s = s + Goals.KEEP end
    if s > bestScore then best, bestScore = goal, s end
end
```

**Why it works.** A score is just a function that returns a number, so later a trait can change it ("Hearty Appetite scores Eat higher") without touching the picker. And because it only thinks on news, 100 survivors cost almost nothing when nothing is happening.

**Danger still comes first.** Running from a zombie isn't a goal, it's a reflex. While it runs, the goal is paused, not thrown away. When they feel safe, the goal picks up where it left off, unless the sink is where the zombie was: then they look somewhere else.

**What went wrong.** Three things, all found by the tests. The test harness didn't reload the two new files between sessions, so a later session used old copies (the same trap as lesson 110). An older needs test counted the words "is Slightly Thirsty" and my new line ("Tom is Slightly Thirsty: goes looking for water") made it two, so I reworded mine. And the break-it checks showed three tests that passed even with the rule removed (bathroom first, not standing on the far side of a wall, no dirty water); I made those tests sharper.

**Try it.** Spawn a survivor in a house before the water is shut off, open the test window (K) and press "Drink test". Watch them walk to the bathroom and stand at the sink. Then press it again: they go straight back to the same sink.

## 112. Life on paper (far survivors eat, drink and sleep, v0.1.107)

**What we built.** Survivors far from you have no body, so they can't walk to a sink. Until now their thirst just climbed until they were all Dying of Thirst. Now, once a game hour, each of them gets one quick look "on paper": the worst need wins, they go looking for 1 to 3 hours, and 7 times in 10 they find something. At night, when Drowsy, they sleep, at the same speeds a sleeping player has. When you come near and their body appears, they wake up.

**The idea: a number that changes direction.** Tiredness used to only go up. Asleep, it goes down, fast at first and slower near the bottom, as in the game. We still never count it up or down on a timer: we write down "it was 0.65 at 22:00, asleep in an ordinary bed" and work out any later moment with a little sum.

```lua
if v > knee then
    local hi = Needs.sleepRate(rec, "fatigue", false)
    local need = (v - knee) / hi
    if dt <= need then return v - hi * dt end
    dt = dt - need
    v = knee
end
v = v - Needs.sleepRate(rec, "fatigue", true) * dt
```

**Why it works.** Two straight lines, one after the other, are easy to work out for any time, so a survivor asleep for 10 game hours far away costs one small sum when someone asks, not 600 little steps.

**What went wrong.** My first rule was "thirst first, then hunger, then sleep". The self-test runs 20 pretend people for two game days, and with needs set 10% faster one person never slept and one got to Starving: they were always a bit thirsty, so they never got round to anything else. Scoring the needs like the goal picker does (the worst need wins, and Tired beats a little thirsty) fixed it. Also, the test file hit Lua 5.1's limit of 200 local names in one chunk; wrapping the new section in its own function fixed that.

**Try it.** Spawn a survivor, run far away (or teleport), and wait or fast-forward a few game hours. Come back and read the console: lines like "Mara Hale (far away) goes looking for water", "finds water and drinks", "goes to sleep". When you get near: "wakes up as you come near".

## 113. Pruning old tests (v0.1.108)

**What we did.** Before adding more tests, we took out two from the very first week. Test A asked "can we make a survivor body when Zombie Count is None?" It passed back in v0.1.1, and every spawn since has shown it again. Test C printed what the game's code says about multiplayer; that text now lives in REFERENCE-NOTES.md, and multiplayer will get a real test when survivors run there. Test B stays: whether our bodies take places from real zombies is still unanswered.

**The idea: a test earns its place.** A test is worth keeping if it can still catch a mistake or answer an open question. One that only repeats an answer we already have costs a button, a bit of loading, and time reading its output.

**What we kept, on purpose.** The checks that the old tests used, like "the body disappears and the mod notices", are still covered by other tests. When we cut the old Test A check out of the test file, we kept the 14 seconds it used to take, so every later test sees the same clock:

```lua
zombiesDisabled = true
seconds(14)
```

**Why it works.** Many later checks in that file wait for timers. Taking 14 seconds out of the middle would move every timer after it and could break tests that have nothing to do with Test A.

**What went wrong.** The multiplayer check in the window test said "only Test C can be clicked in multiplayer". With Test C gone, every button is single player, so the check now says every button is greyed out in multiplayer.

**Try it.** Open the test window (K). The "Old tests" heading has one button left, Test B.

## 114. A sound that doesn't stop by itself (v0.1.109)

**What went wrong.** Your drink test passed, but the drinking sound kept going after Edith had finished. The console was clean: no error, the drink was logged once. So it wasn't our code running twice. It was the sound itself.

**The idea: some game sounds loop.** The tap sound is made to play for as long as a player stands at the sink, however long that is. The game's own drinking action keeps the number `playSound` gives back and stops that sound when the drink ends. We played it and threw the number away, so nothing ever stopped it.

```lua
local id = HN.tryOnce("goals.sound", function() return body:getEmitter():playSound(g.goal.sound) end)
if id ~= nil then g.soundId, g.soundBody = id, body end
```

and one small function stops it, used on every way out of standing at the sink:

```lua
function Goals.stopUse(g)
    if g == nil then return end
    g.useAt = nil
    local id, body = g.soundId, g.soundBody
    g.soundId, g.soundBody = nil, nil
    if id ~= nil and body ~= nil then
        HN.tryOnce("goals.soundStop", function() body:getEmitter():stopOrTriggerSound(id) end)
    end
end
```

**Why it works.** There are six ways to leave the sink: done drinking, a zombie too near, the sink gone dry, a fright, your order, a better goal. If each of those had its own copy of the stop, the next new way out would forget it. With one function, every way out says `Goals.stopUse(g)` and that's that.

**How we found it.** The game's own drinking code (ISTakeWaterAction) has a `stopSound` step; ours didn't. The fake game in the test file now gives each sound a number and keeps it "playing" until it's stopped, so the tests can count what is still playing.

**Try it.** Run the drink test again. The sound should stop when "drinks at the sink" shows in the console. Then try it again and walk up to scare them mid-drink: the sound should stop at once.

## 115. Comparing like with like (break a window, or keep looking, v0.1.110)

**What you saw.** A survivor found the store's front door locked, tried the two windows beside it (they don't open), then walked three sides of the store looking for a door. He passed two more windows on the way and left them alone. With no zombies about, you'd expect him to just break a window.

**What the log and the map said.** Two different things were going on.

1. The two windows at the back were not ignored. One has a desk right behind it and the other a storage shelf. The game lets nobody climb in through a window like that, you included (you climb up and bounce back out). He saw that and kept walking. Nothing to fix there.
2. The long walk was a sum gone wrong. Before he sets off round a building he compares two numbers: "how much trouble is breaking in?" and "how much walking is looking for a door?".

**The idea: both sides of a comparison must count the same things.** The "breaking in" number was built from the whole plan: break the window, walk through the shop, open the office door, open the bathroom door. The "look for a door" number was only the walk round the outside. But any way in has those inside doors too. So breaking in looked about ten tiles worse than it is, and the walk won.

Now the breaking-in number is only what breaking in really adds, the walk to that window and the smash:

```lua
local function breakInCost(steps, sx, sy, m, rec)
    for i = 1, #steps do
        local l = steps[i].l
        if l.smash then
            local walk = 0
            if i == 1 then
                local nx, ny = l.ax, l.ay -- the square he stands on to break it
                if steps[i].side == 1 then nx, ny = l.bx, l.by end
                walk = RouteMap.roundBox(sx, sy, nx, ny, m.bx0, m.by0, m.bx2, m.by2)
            end
            return walk + Walk.smashCost(l.ax, l.ay, l.z, rec)
        end
    end
end
```

**Why it works.** At that store, half the way round is 35 tiles and a smash is 30, so he breaks the window he is standing at. At an ordinary house, half way round is about 20, so he still tries the back first. Zombies near the window add 3 each (noise brings them), and being chased makes walking count three times.

**One dial for later.** You said it depends on the person. All of that lives in one function, `Walk.smashCost`, which is now told whose trouble it is (`rec`). A bold person's trait can make it smaller, a careful person's bigger, without touching anything else.

**How we found it.** The log only said "walks round the building to look". To see the building itself, a small script read the game's own map file for that spot and listed what stands on each square: that showed the desk and the shelf behind the windows, and the set-back corner of the store.

**Try it.** In debug, send a survivor into that grocery store from out front again. He should try the door, try a window, and break it. The console says `doesn't walk round looking for a door (35 tiles of walking against 30 for breaking in)`. Then try a small locked house: he should walk round the back first.

## 115. Eating from cupboards (v0.1.110)

**What we built.** A hungry survivor now goes to the kitchen first, looks through the cupboards and the fridge, picks one thing to eat, stands there for as long as a player would take to eat it, with the eating sound, and the food is gone from the cupboard for good. Their hunger drops by exactly what that food fills for a player.

**The idea: reuse, don't copy.** Drinking already knew how to pick rooms, walk there, look through a room a few squares at a time, remember a place, wait out a zombie and give up after three houses. Eating is a new entry in the same list of goals, with four small answers of its own: which rooms first, what counts as "found", what to pick, and what eating does.

```lua
Goals.add({
    name = "eat", kind = "food", need = "hunger", word = "food", resound = true,
    found = function(word) return "food in the " .. word end,
    score = function(rec, st, nowMin, x, y) return Goals.needScore(Goals.byName.eat, rec, nowMin, x, y) end,
    prepare = Goals.pickFood,
    use = function(body, rec, st, g, obj, nowMin) return Goals.eatAt(body, rec, g, obj, Places.word(obj, "cupboard")) end,
})
```

**Why it works.** Everything that makes drinking safe (danger first, paused not dropped, your order wins, give up and rest) now covers eating too, without a single extra line for it. When sleep comes, it gets the same.

**A trap we checked first.** A cupboard that nobody has opened yet may still be empty in the game's eyes. The game fills it the moment a player opens it. Our survivors do the same. But if we filled one the game had already filled, we'd double the loot. So I read the game's own loading code: it only fills a container that isn't marked "filled" yet, then marks it. We copy that rule exactly, so nothing is ever filled twice.

**What went wrong.** The test said the survivor ate the Chips and then "did nothing" when I expected them to find the fridge. They had already done it: after the Chips they were still Peckish, so they carried on to the fridge by themselves. The code was right; my test's order was wrong. Also, one break-it check (living room before kitchen) wasn't caught at first: the survivor stood in the living room, glanced through it in under a second and went to the kitchen anyway. The test now also checks that the living room isn't looked through first.

**Try it.** Spawn a survivor in a house with food, open the test window (K) and press "Eat test". Watch the console for what they ate, then open that cupboard: the item is gone.

## 116. Knowing a room only after being in it (v0.1.111)

**What you spotted.** Your eat test passed, but Edith walked straight through two doors to the storage room as if she knew it was there. She did look through the shelves square by square before finding the noodles. But choosing *which room* to look in was a cheat: the game knows every room's name ("kitchen", "grocerystorage"), and the mod was reading those names for rooms she had never set foot in.

**The fix.** A survivor now remembers each room they stand in, in their own saved record. Only those rooms count as "known". In a house they don't know, they look through the room they're in, then the nearest room, then the next. Kitchen-first only applies to kitchens they have actually been in.

```lua
local known = Places.knowsRoom(rec, id)
local rank = roomRank(name, words)
local group = 2
if not known then group, rank = 1, 0 elseif rank < 1000 then group = 0 end
```

Three groups, sorted in order: 0 = rooms they've been in that suit the job (a kitchen, for food); 1 = rooms they haven't been in, nearest first; 2 = rooms they've been in that don't suit it (a bedroom, for food).

**The idea: a table as a memory.** `rec.rooms` is just a Lua table, room id to the game minute they were last there. Because it lives in the record, it is saved with them, so they still know the house after you load the game. It's capped at 60 rooms: when it gets too full, the oldest quarter is forgotten.

**Why it's cheap.** Every second, each survivor reads which room they're standing in. If it's the same room object as last time, that's it: one compare. Only a new room costs the two extra reads to learn its id.

**What we still allow.** They know *where* the rooms of a building are (like seeing doors and hallways), just not what they are. That's the small bit of god's-eye we agreed on for walking.

**What went wrong.** The test script's fake rooms had no room id, so the first run broke. And the fake bodies don't really walk, so the tests had to move them along their route stop by stop. Several old tests assumed "bathroom first" for someone standing in the kitchen; now they look through the kitchen they're in first, which is what a person would do.

**Try it.** Spawn a survivor in a house they've never walked through and press "Eat test". They should go through nearby rooms one by one. Press it again later: now they head for the kitchen they know.

## 117. Seeing a room counts (v0.1.112)

**What you spotted.** With v0.1.111 he had to find the kitchen, but he went through bedrooms first even though the kitchen was right in front of him through a doorway. A real person would see it and go there.

**The fix.** A room he can see now counts as known, just like a room he's been in. "Can see" uses the same eyes as everything else: it has to be in range for the light, inside his view cone, and with a clear line to it (open doorways let the eye through, walls and shut doors don't).
- When he starts looking, he looks round once (every side).
- While he searches, he glances ahead once a second (the view cone only).
- If a glance shows a room that suits better than the one he's in (a kitchen while checking a bedroom), he goes there instead: `sees a kitchen and goes there to look for food`.
- If he's already going through the kitchen, a living room coming into view doesn't pull him out.
- After each room, he picks the next one from where he's standing.

**The idea: test a few points, not every square.** Checking a sight line to every square of every room would be slow. For each room we try two squares per rectangle: the one nearest him and the middle one. A budget caps the line checks (16 at the start, 4 a second after), and `st.seeI` remembers where the last glance stopped, so the next one carries on from there:

```lua
if checks >= budget then
    st.seeI = i - 1 -- start here next time
    return seen
end
```

**Why it's cheap.** It only runs while someone is searching a building, and a room he already knows costs one table lookup.

**What went wrong.** A break-it check (letting him leave a good room for a worse one) passed at first. The test reset his remembered rooms but not his "room I'm standing in" marker, so he never re-learned the kitchen and the test measured something else. Resetting both fixed it. Same lesson as before: a test that passes with the rule removed isn't testing the rule.

**Try it.** Stand a survivor in a hallway with the kitchen door open in front of them and press "Eat test": straight to the kitchen. Close the door first: they search nearby rooms until they spot it or walk into it.

## 118. Glass doors (v0.1.113, a test, no change in play)

**Your question.** "Some doors allow sight through them." True, and it was already working. We just hadn't checked it.

**How the game decides.** We don't work out sight ourselves. We ask the game's own sight line (`LosUtil.lineClear`), and it asks every door and window on the way. Each one answers for itself. The answer comes back as one of five words: `Clear`, `ClearThroughOpenDoor`, `ClearThroughClosedDoor` (a shut glass door), `ClearThroughWindow`, or `Blocked`. Our code only treats `Blocked` as "can't see":

```lua
return tostring(LosUtil.lineClear(getCell(), ...)) ~= "Blocked"
```

**Why this is the right way round.** If we had written `== "Clear"`, glass doors, windows and open doorways would all count as walls. Checking for the one word that means "no" lets every kind of "yes" through, including any the game adds later.

**What we added.** A test that tries all five answers, and a break-it check: changing the line to `== "Clear"` makes the test fail.

**Try it.** In game, stand a survivor in front of a shut glass door with a kitchen behind it and press "Eat test". They should go for that kitchen.

## 119. Sleeping in beds (v0.1.114)

**What we built.** A tired survivor looks for a bed the way they look for food: rooms in view or rooms they know first, bedrooms before other rooms. At the bed they lie down on it in the player's own sleeping pose and rest at the speed a sleeping player rests in that kind of bed. While asleep their eyes are shut. A clear sound nearby wakes them, and so does any reason to walk. Rested, they get up.

**The idea: one "way out" for everything.** Drinking taught us there are many ways to stop using a thing: done, a zombie near, a fright, your order, a better goal. All of them already go through `Goals.stopUse`. So getting off the bed is one line there:

```lua
function Goals.stopUse(g)
    if g == nil then return end
    if g.lying ~= nil then Goals.getUp(g) end
    g.useAt = nil
```

That covers every way a sleeper can be interrupted, including ones added later.

**Hooks, not tangles.** The sound and walking code shouldn't need to know about beds. So they each get one empty slot (`Sound.wakeHook`, `Walk.wakeHook`), like `Flee.safeHook` before. The goals file fills them in. Hearing asks "does this wake them?" before reacting. Walking asks "are they lying down?" before taking a step. If nobody is asleep, each costs one compare.

**Eyes shut is a flag, too.** `st.asleep` makes zombie sight skip everything except a zombie felt right beside them, and makes player sight return straight away. Hearing keeps working, which is what wakes them.

**What went wrong.** A zombie's faint shuffle 8 tiles away woke a sleeper in the first test. A faint "something, somewhere" shouldn't wake anyone, so faint sounds never do now. Two break-it checks slipped through at first: the survivor had already "seen" you before falling asleep, so the test couldn't tell; and a direct walk order went another way that also woke them. Both tests were sharpened until removing the rule makes them fail.

**What we can't check here.** Whether `Bob_Asleep` looks right on a zombie body lying on a bed, and which way round they lie. That's your test. If it looks wrong, the spot or the direction is one line each in `Goals.lieDown`.

**Try it.** Spawn a survivor in a house with a bed, press "Sleep test". They should go to the bed and lie down. Fire a gun nearby: they wake up. Walk up and give them an order: they get up and go.

## 120. The fake said yes, the game said no (v0.1.115)

**What happened in your test.** The survivor found "a chair" and tried to lie down. The game threw an error: `setLx` doesn't exist on a body. After three errors in a row, our scheduler switched the whole goal system off for the session (that's its safety rule), so they never slept. The Sleep test still said PASS with no details, because I had marked them "lying down" before the move that crashed.

**Why the tests didn't catch it.** Our test file fakes the game. I added `setLx` to the fake body because I *thought* the game had it. The fake said yes, so every test passed. The real names, read from the game jar with `javap`, are `setLastX` and `setLastY`. The rule from now on: every new game call gets checked against the jar before I trust it. Doing that this time also caught a second one before you ever saw it: doors and windows have `isNorth()`, not `getNorth()`.

**Do the risky part first, then say it worked.**

```lua
local ok = HN.tryOnce("goals.lie", function()
    place(body, bx, by)
    body:faceLocationF(bx + ax, by + ay)
    body:setVariable(var, true)
    return true
end)
if ok ~= true then return nil end
g.lying = { ... }   -- only now
```

If the game refuses, nothing is marked, and the Sleep test can't pass on a half sleep.

**Chickens as people.** In Build 42 an animal is a kind of player to the game (`IsoAnimal extends IsoPlayer`). We asked "is the sound's source a player?" first, so a hen got the answer "yes, a person". Asking "is it an animal?" first fixes it. Order matters when one kind is a special case of another.

**What else is new.** Couches, chairs, tents and sleeping bags all carry the game's "bed" flag, each with its own quality. Chairs are a fallback: they note one and keep looking for a real bed, and sleep sitting if there's nothing better. Before sleeping they make the room safe: shut its doors and windows, draw the curtains, switch the lights off, and they won't settle with a zombie known within 20 tiles.

**Try it.** Press "Sleep test" at night in a house with the lights on. Watch them shut the bedroom door, draw the curtains, switch off the light, then lie down. Try a house with only a couch or an armchair.

## 121. Stuck on a chair (v0.1.116)

**What you saw.** In the sleep test the survivor stood still for good, and the console filled with "is stuck, retry", "heads for the open window", "gave up walking", round and round.

**What it really was.** Look at the first line: `body built at 10839,9801`. That's the chair from the test before. In v0.1.114, lying down crashed halfway: the body had already been moved onto the chair's square when the next command failed. The save kept that spot. Every load rebuilt the body on the chair's square. Furniture squares can't be stood on, so the game's route finder had nowhere to start from: every walk stalled at once, and our stuck-handling tried every door and window in turn, for ever.

**The fix, twice over.**
- A body is never built on a square nobody can stand on. If the saved spot is blocked, the body goes on the nearest free square, ring by ring, up to 4 tiles out.
- A survivor who is stuck and finds they're standing on a blocked square steps off onto the nearest free one, then tries the walk again.

```lua
function Body.isStandable(sq)
    return sq ~= nil and sq:isFree(false) and sq:TreatAsSolidFloor() and not sq:isWaterSquare()
end
```

**Why both.** The first fixes your save (and any body that was saved lying on a bed). The second catches anything else that ever pushes a body onto furniture.

**The lesson.** One crash can leave a mess that outlives the fix: the saved position. When a fix lands, ask what the bad build may have written into saves.

**Try it.** Load your save from the sleep test. The console should say `square 10839,9801 can't be stood on (furniture?): body built at ...`, and the survivor should walk normally.

## 122. Food anywhere in the house (v0.1.117)

**Your question.** "Do NPCs only check kitchens? It is possible to find food in other places." They already checked every room, kitchen-like ones first. But four limits meant real food could be missed:
1. Only the floor they were standing on. Upstairs and the basement were never searched.
2. At most 8 rooms per building. Big stores and flats were given up early.
3. Only the first 10 food items in a container. Good food further in was missed.
4. Food lying on the floor wasn't noticed at all.

**What changed.**
- Up to 30 rooms per building, across every floor. When a floor is done they go to the next one, nearest first, upstairs before the basement: `goes upstairs to look for food`.
- Up to 40 food items per container. While they look through a room, they stop at the first good item, because they only need to know "there's food here". When they stand at the cupboard, they look at all 40 to pick the best.
- Food on the floor counts, and it's picked up the same four steps the game uses when you pick something up.

**The idea: a table as a to-do list.**

```lua
local nz = table.remove(g.floors, 1)
```

`Places.floors` makes a list of the building's other floors, nearest first. Each time a floor is done, `table.remove(list, 1)` takes the next one off the front. When the list is empty, the building is done. Water and beds get this for free, because they use the same search.

**What went wrong.** The test file's fake squares didn't have the "items lying here" list that every real square has, so the first run switched the goal job off. Same lesson as 120: the fakes must have what the game has, no more and no less.

**Try it.** Put a can of beans on the floor upstairs in an empty house, make a survivor hungry downstairs ("Eat test"), and watch them go up for it.

## 123. Good enough beats perfect (v0.1.118)

**Your call.** "It doesn't have to shut every window and make sure things are always perfect. Lights matter more for the house, and windows for the rooms, but even then, traits and the actual situation later will dictate."

**What changed.**
- The room they sleep in: door, windows, curtains, its own light, as before.
- The rest of the house: only the lights, and only at night (a lit window shows from the street; by day it doesn't matter). The 4 nearest.
- At most 8 things in all, nearest first.
- A thing they can't get to is skipped, not fought over.
- After 90 game seconds they leave whatever is left and go to bed: `leaves the rest and goes to bed`.

**The idea: a time limit as a safety net.** Any list of jobs a survivor works through can get stuck on something we didn't foresee. One line stops that for good:

```lua
g.secureUntil = g.secureUntil or (now + Goals.SECURE_MS)
if c ~= nil and now >= g.secureUntil then
```

The `or` sets the deadline only the first time. Later passes keep the one already set.

**Room for traits.** `Goals.choreHook` is an empty slot, like `Flee.safeHook`. Later a careless trait can return `false` for curtains, and a paranoid one can add more. Today it costs one compare.

**Try it.** At night, press "Sleep test" in a house with lights on in several rooms. They should turn off the bedroom's things and the nearest few lights, then lie down. By day, only the bedroom.

## 124. Standing survivors block you (v0.1.119)

**Why you could walk through them.** From the game files: the game keeps characters apart by having each one step *itself* away from whoever is too close, and a player who is moving is never the one who steps. So when you walk into anyone, they give way. A zombie standing still gets pushed aside, and our survivors are zombie bodies. When they walk, their own movement holds them in place, which is why that felt solid.

**Your call.** "Both, depends on the NPC and how they feel about you. That's later. For now, just block like a wall."

**How it works.** A new small file, `HN_Block.lua`. Every frame it remembers where you were. If your next step takes you closer than 0.6 tiles to a standing survivor, it undoes that step on the axis that took you in, so you slide along them like along a wall. Stepping away is never stopped.

```lua
if HN.dist2(x, pv.y, bx, by) >= r2 then
    y = pv.y -- slide along x
elseif HN.dist2(pv.x, y, bx, by) >= r2 then
    x = pv.x -- slide along y
else
    x, y = pv.x, pv.y
end
```

**Why it never pushes you into a wall.** It only ever puts you back where you already were, or halfway there. That spot was fine a frame ago.

**Per frame, but cheap.** This one has to run every frame to feel solid; it's the first thing in the mod that does. To keep it tiny, every half second it notes which survivors are within 3 tiles of you. Each frame it only does a little math over that short list, which is usually empty.

**Room for later.** `Block.hook` is empty for now. Later, a survivor who likes you can answer "let them by", and one who doesn't can keep blocking.

**Try it.** Walk straight into a survivor who's standing still: you stop. Walk at them at an angle: you slide past. Give them an order and walk into them while they walk: the game's own pushing, as before.

## 125. Shoulder checks and trips (v0.1.120)

**Your rules.** Running into someone means a shoulder check with a chance to trip, more when sprinting, "just like vanilla". Survivors sprinting into things fall, "just like a player does".

**Reading the game's rule.** I read the bump code in the game jar, line by line. When a player runs into anyone:
- `n = 10 - 3 × (bumps in a row) + Fitness + Strength - 2 × drunk`
- Clumsy −5, Graceful +5, Very Underweight or Obese −8, Underweight or Overweight −4, and back pain lowers it
- `n` is kept between 1 and 80
- Sprinting: always a fall. Jogging: a fall when a roll of 0 to n−1 comes up 0.
- Otherwise a shoulder check, left or right.

A player sprinting head-on into a wall always falls ("Bob_SprintIntoWall"). Jogging into one only stops you.

```lua
function Bump.falls(rec, bumps, sprinting, roll)
    if sprinting then return true end
    local n = Bump.chanceN(rec, bumps)
    return (roll or ZombRand)(n) == 0
end
```

**The `roll` trick.** In the game, `roll` is left out and `ZombRand` does the rolling. In the tests we hand it a function that always returns 0, or always 3, so we can check both answers without luck. That's how you test something random.

**Where each part lives.**
- You running into a survivor: my wall from 124 now lets a running player get close enough to touch, so the game's own bump runs for you, rule for rule. The survivor you hit gets shouldered too.
- Survivor into survivor: the same sum, with the runner's own Fitness, Strength and traits.
- A fall has three steps: the fall, lying there, getting up, each with the player's own move. While down they can't walk: an order or a reason to flee is kept and carried out once they're up.

**One per-frame hook.** A test reminded me the mod has a rule: only one thing runs every frame (the scheduler). So the bump check rides on that same hook instead of adding its own. When nobody is running it costs next to nothing, because body paces are kept in a plain Lua table that we read without asking the game.

**Still open.** Your line "npcs dont collide with zombies": I've left survivors and zombies as they are until you say whether that's a rule or something you saw.

**Try it.** Sprint into a standing survivor: you go down, as with a zombie. Jog into one: usually a shoulder check. Spawn two survivors and make one flee through the other, and watch the console for "shoulders past" or "trips".

## 126. Zombies give way to survivors, as to a player (v0.1.121)

**Your rule.** "Rule, no collision ... in vanilla, players can't get body blocked by zombies, just grabbed or when sprinting, they collide."

**What vanilla really does** (from the game code). You remembered it right, with one detail:
- A player who is moving is never pushed. A zombie in the way moves *itself* aside, so you can't be body-blocked.
- A player standing still *can* be pushed by zombies.
- Jogging into a zombie is the shoulder check with a chance to trip (lesson 125). Sprinting into one always trips you.
- Grabs are part of a zombie's attack. Survivors don't fight yet.

**The problem.** Our survivors are zombie bodies, so the game has a survivor and a zombie push each other evenly, and a crowd can hold a survivor up. Lua can't change who the game pushes.

**The trick: do the zombie's part first.** Each frame, for a survivor who is walking, any zombie touching them is set just outside touching distance. When the game's own pushing runs a moment later, they aren't touching any more, so it has nothing to do, and the survivor isn't pushed. It's the same result the game gives a player.

```lua
local nx, ny = x + dx / d * Bump.ZR, y + dy / d * Bump.ZR
zb:setX(nx); zb:setY(ny)
```

**Cheap.** Which zombies are near is picked from the zombie scan the mod already does once a second, refreshed every 15 frames. Each frame it's only a couple of position reads for the few zombies within 3 tiles of a walking survivor.

**Try it.** Spawn zombies around a survivor and send them walking through the crowd: they should push through, not get stuck. Make them sprint through: expect a trip.

## 127. Thinking before sprinting past a zombie (v0.1.122)

**Your call.** "NPCs should be aware of this, and think before they sprint right past a zombie. Be smart about it."

**The sum they do.** From lesson 125: sprinting into a zombie is a sure fall, jogging into one only a chance, walking into one nothing (it steps aside). So while sprinting, once a second when the flee code picks their pace, a survivor looks at the zombies they *know* about (seen, heard or felt; nothing hidden):
- One close ahead on their way (within 4 tiles along it and 1.5 to the side): ease to a jog to get past it.
- If even a jog would likely trip them (clumsy, heavy, unfit: the game's n is 2 or less): a walk.
- One right behind them (within 2 tiles): sprint on anyway. Slowing down there is the worse risk.

**The idea: a cap, not a new pace.** The flee code already decides how fast to go. Rather than fight it, this gives it a ceiling for the moment:

```lua
careful = HN.tryOnce("flee.careful", Flee.carefulHook, body, rec, st, now)
if careful ~= nil and careful < max then max = careful else careful = nil end
```

It works exactly like being out of breath: a lower top speed, applied at once. When the zombie is behind them, the ceiling goes and they sprint again.

**Leaves room for later.** `Bump.carefulHook` is empty today. A reckless trait can keep sprinting, a careful one can ease off earlier.

**Try it.** Put a zombie on a survivor's escape path and another behind them, then scare them. Watch the console for "eases off to a run to get past a zombie".

## 128. Starting the game's own bump yourself (v0.1.123)

**What went wrong.** Your test: "nah i still just run into them and glitch a bit, not colliding or having animations". The console showed v0.1.121 loaded and no errors, so the code ran. It just never got the signal it was waiting for.

**Why.** v0.1.120 let you get close enough to touch a survivor and waited for the game to bump you, then shouldered the survivor too. I read the game's rule again, line by line: the game only starts a bump when you **sprint**. A jog never starts one; it only adds to a bump already going. In lesson 125 I had read that test the wrong way round. So jogging into a survivor gave nothing, and the "glitch" was the mod holding you back at arm's length while the game pushed them about.

**The fix: pull the game's own lever.** The game decides "this player is bumped" from one thing: a bump type, "left" or "right". Set it, and the player's own animation, sound, fall and getting up all follow, exactly as with a zombie:

```lua
p:setBumpedChr(body)
p:setLastBump(getTimestampMs())
if fall then
    p:setVariable("BumpDone", true)
    p:setBumpFall(true)
end
p:setBumpType(p:getBumpedType(body))
```

Your rule now: jogging into a survivor, standing or walking, is a shoulder check with a 1-in-n chance to trip; sprinting is a trip. n is the game's own sum, now with *your* Fitness, Strength, drink and traits. One bump per 1.5 seconds while jogging. If the game bumped you first (a sprint), it is left alone.

**The Lua idea: pcall for "might not be there".** Reading your traits needs game tables like `CharacterTrait.CLUMSY`. If one is ever missing, `pcall` catches it and the sum falls back to the plain 10 - 3 per bump, so a bump still happens.

**Try it.** Jog into a standing survivor a few times: you should shoulder past most times and sometimes trip. Then sprint into one: you go down and get up.

## 129. Slipping past instead of stopping (v0.1.124)

**What went wrong.** Your test of v0.1.123: "animation plays but hes still a wall. normally you still slip past and then fall, like a shoulder check".

**Why.** The wall code asked one question: "is the player running?" Running meant a small gap, walking meant the full wall. The moment the bump started, the game stopped calling you "running" (you are in the bump now, not jogging), so the full wall snapped back mid-stumble. In the game, a moving player is never pushed: whoever you run into moves themselves aside.

**The fix.** No wall at all while you run, or while a bump is playing out on you:

```lua
local pass = running or p:isBumped() == true
...
if not pass and d2 < r2 and ... then
```

You carry on through, the game moves the survivor aside, and the bump decides: a shoulder check or a fall. Walking into a standing survivor is still a wall.

**The Lua idea: one flag, many checks.** `pass` is worked out once per frame and read for every nearby survivor. A short name for "is the wall off right now?" keeps the rule readable and cheap.

**Try it.** Jog into a standing survivor: you should brush past with a shoulder check. Walk into one: you should stop, as at a wall.

## 130. Human moves in a zombie's state (v0.1.125)

**What went wrong.** Your test of v0.1.124: "works but they show zombie animations on collision".

**Why.** When you jog into anyone, the game bumps *both* of you: it gives you a bump, and it gives the one you hit a bump too (its "bump type", left or right). Our survivors are zombie bodies, so that sent them into the zombie's "bumped" state, which plays a zombie's stagger (shot in the shoulder). Our human moves lived only in the standing and walking folders, so they never got a say in that state.

**The fix: add our rule to that state's folder.** The game picks an animation for a state from the files in a folder of the same name. Adding a file to `AnimSets/zombie/bumped/` lets us join in:

```xml
<m_AnimName>Bob_Run_BumpL</m_AnimName>
<m_ConditionPriority>40</m_ConditionPriority>
... HumanNature = true, BumpType = left ...
<m_ParameterValue>BumpAnimFinished=true</m_ParameterValue>
```

Only bodies with the `HumanNature` flag match, so real zombies still stagger as before. The last line matters: the state waits for `BumpAnimFinished` before it lets go. Leave it out and the survivor would be stuck.

**One more thing.** The mod was also playing its own shoulder check on them. If both played, you'd see it twice, so ours now steps aside whenever the game's bump is already on them.

**Try it.** Jog into a standing survivor. They should twist with a person's shoulder check, not jerk like a shot zombie.

## 131. Picking the right clip (v0.1.126)

**What went wrong.** Your test of v0.1.125: "almost, they do a weird little half jog away".

**Why.** The survivor you ran into played `Bob_Run_BumpL`. That is the *runner's* bump: it is made from a jogging stride, so the legs jog even when the body stands still. It suits you, the one running. It doesn't suit the one standing there.

**The fix: a clip made for standing.** The game already has the move a player makes when hit while standing: `Bob_HitReact_01`, and `Bob_HitReactBehind_01` for a hit from behind. That reads as a person being shouldered: a flinch where they stand, then back to standing. So the one you hit now plays that, and the runner keeps the running bump. No new animation was needed.

**From the front or from behind.** For our own reaction, a little sum on which way they face:

```lua
return fx * (ox - x) + fy * (oy - y) < 0   -- below zero: you came from behind
```

For the game's own bump, the game already sets `FromBehind`. Our "behind" rule has priority 41, so it beats the front rule (40) only when that flag is on.

**Try it.** Jog into a survivor from the front, then from behind. You should see a flinch each time, a different one from behind, and no jogging legs.

## 132. Health and body parts, kept on the record (v0.1.127)

**What we built.** Every survivor now has the player's 17 body parts and the player's overall health. A running trip can hurt them the way it hurts you: most trips do nothing, sometimes an arm or leg gets a scratch, and a part that is already scratched gets a deep wound. The test window shows their health, a button lists all 17 parts in the console, another trips them, and a self-test checks the sums.

**What the game gives us.** Nothing, for our bodies. In the game's code, a character gets the full body-part system only if it is a player (or an animal). Our survivors are zombie bodies, so they get a single health number and no parts. So we keep our own copy, using the game's numbers: each part's weights, the sum for overall health, and the rules for trips and healing times.

**The Lua idea: a sparse table.** A table only holds what you put in it. So we write down only the parts that are hurt:

```lua
rec.hp = { [12] = { sc = { at = 600, t = 9.5 } } }   -- left thigh: a scratch
```

A survivor with nothing wrong has no `rec.hp` at all. When we ask about a part that isn't there, we hand back an empty table:

```lua
return hp ~= nil and hp[i] or EMPTY
```

All 17 parts can always be asked about, but a crowd of healthy people costs nothing to save.

**The game's sum.** Overall health = 100 minus, for each part, (100 - that part's health) x that part's weight. The neck weighs 0.7 and a hand 0.1, so a neck at half health costs 35 points and a hand at half health costs 5.

**What went wrong.** Two of my test numbers were wrong. I added the 17 weights in my head and got 5.1; the right total is 5.05. And with every dice roll at 0, I expected a trip to hurt a hand, but the game's own order rolls "legs instead?" with that same 0, so it was the left thigh. The tests caught both. The code was right; my expectations weren't.

**Try it.** In the test window, press "Trip them" a few times, then "Body parts (console)". About one trip in four leaves a scratch, and a second one on the same part turns it into a deep wound.

## 133. Learning from A-Life without copying it (v0.1.128)

**What we did.** You asked me to check how A-Life does health. I read its health and wound files (read only) and wrote what I found into health-plan.md: where it keeps health, how it hurts, what to keep, and what to avoid.

**What A-Life does, in short.** One health number on the body, and a list of up to 8 wounds on six rough zones (head, torso, arms, legs) with its own healing times. Bleeding is checked every second for each hurt NPC. Low health means "down", not dead, so someone can come to help. Your add-on reads those wounds so NPCs can talk about them.

**What we took: ideas, not code.** Three ideas: wounds should change behaviour (a limp, worse aim); "down" should come before dead; and each wound should remember what caused it. The last one was cheap, so it's in now. Each wound keeps a cause word:

```lua
p[kind] = { at = now, t = hours, c = cause }   -- c = "fall"
```

And it shows in words: "left thigh 100: scratch from a fall (heals in 9 h)". Later, when talk comes, a survivor can say how they got hurt.

**The Lua idea: adding a field is free.** Old saves have wounds without `c`. Reading `w.c` on them gives `nil`, and the text just leaves the cause out. No upgrade step is needed. Lua tables don't have a fixed shape, so a new field only needs code that copes with it missing.

**Why we didn't copy the rest.** A-Life's numbers are its own; yours must match a player's. Six zones won't line up with clothes, which protect part by part. And a check every second for each hurt person costs more than working it out only when asked.

**Try it.** Trip a survivor until one gets hurt, then press "Body parts (console)". The wound says "from a fall".

## 134. Knocked down when sprinted into (v0.1.129)

**Your rule:** "they cant fall if i sprint into them, which i forgot to add".

**What the game does.** I checked: when a sprinting player runs into a zombie, the zombie only staggers. It's never knocked down, so the game has no odds of its own for this. The closest rule it has is the trip odds a runner uses: 1 in n, where n comes from Fitness, Strength and traits. So the one you sprint into now rolls those odds on their *own* numbers. A fit, strong survivor rarely goes down; a clumsy, heavy one goes down more often.

**Which way they fall.** The player has two "pushed" falls: pushed from the front, you stumble back and land on your back; pushed from behind, you stumble forward onto your front. Survivors now use those two, then lie there and get up like after a trip. Jogging into them still only makes them flinch.

**The Lua idea: a lookup table instead of if-chains.** Each fall picks its move from a table:

```lua
local ANIM = { trip = "HNTrip", wall = "HNWall", knockback = "HNKnockBack", knockfront = "HNKnockFront" }
local ON_BACK = { wall = true, knockback = true }
```

Adding a new kind of fall is one entry, not another `elseif`. And `ON_BACK[d.how]` answers "do they land on their back?" for every kind at once.

**What went wrong.** Three paths lead to this rule: you sprint and the mod starts the bump, you sprint and the game starts it, and one survivor sprints into another. My first tests only covered calling the rule directly, so my break-it checks could remove any of the three paths without a test failing. I added a test for each path, and now all three are caught.

**Try it.** Sprint into a survivor several times. Usually they flinch; sometimes they go down backwards (or forwards, if you came from behind) and get up again. Then press "Body parts (console)": a wound says "from being knocked down by you".

## 135. Breathing aloud, and a function the game doesn't have (v0.1.130)

**Your test:** "i cant hear npc breath, and check console for other errors".

**Why there was no breathing.** In the game, a player's breathing isn't a separate sound. Each player plays one long voice sound ("VoiceMale" or "VoiceFemale") all the time, and the game feeds it the player's moodles: how out of breath, scared, tired, hungry, thirsty. The sound itself gets heavier as those rise. Our survivors never started that sound, so they were silent.

**The fix.** Each survivor within 20 tiles of you now plays the same voice sound, at their own pitch, and it's fed their own breath, panic, tiredness, hunger and thirst. That's each level divided by 4, as the game does for you. Farther than 20 tiles, it stops. When a body is put away, its sounds stop with it.

**Cost: only send what changed.** The check runs once a second per survivor, and it only tells the sound about a level that changed:

```lua
if v.last[name] ~= value then
    em:setParameterValueByName(v.id, "Moodle" .. name, value)
    v.last[name] = value
end
```

Most seconds, nothing has changed, so there are no sound calls at all, just one "still playing?" check.

**The console error: `next` doesn't exist in the game.** The health self-test showed 6 of 8, with "Object tried to call nil in tidy". My tidy-up step used `next(t)` to ask "is this table empty?". Real Lua has `next`; the game's Lua doesn't. Our test harness runs real Lua, so the tests passed and the game failed. The fix is a loop that stops at the first key:

```lua
for _ in pairs(t) do return false end
return true
```

And a new test now reads the mod's own files and fails if `next(` ever shows up again. The other errors in your console come from other mods (the optimiser and the mod profiler), not from Human Nature.

**Try it.** Stand next to a survivor and listen. Then press "Wind them" and "Frighten" in the test window: the breathing should get heavier.

## 136. Wounds over time, worked out from the clock (v0.1.131)

**What we built.** Health stage 2. Open wounds now hurt as time goes by, bleed, and heal, all by the game's own numbers. Parts heal back faster asleep and slower when hungry or thirsty. An untreated deep wound bleeds a survivor down hard within a game day, as it would you.

**A mistake I found and fixed.** In stage 1 I called the wound times "game hours". They aren't. In the game, each wound's number counts down by a small amount every frame, times the game's speed multiplier. That multiplier is about 48 per real second at normal speed, whatever the day length. Changed into game time, that's 2 x (real minutes per game day) per game minute: 120 with 1-hour days. So the text now says "heals in about 139 h" for a scratch, not "9 h".

**The Lua idea: stepping instead of ticking.** We don't run anything every frame. The record keeps "worked out up to minute M" (`rec.hpAt`). When asked, we take the minutes since then and walk through them in one-minute steps:

```lua
local steps = math.ceil(minutes / Health.STEP_MIN)
if steps > Health.MAX_STEPS then steps = Health.MAX_STEPS end
local u = minutes * Health.units() / steps
for _ = 1, steps do step(rec, u) end
```

Why steps and not one big sum? Because things change on the way: a scratch heals, bleeding stops, parts reach 100. Small steps catch those changes. After a long time away, the steps just get bigger, so ten days still cost at most 600 steps.

**Riding along.** Once a game minute, the hunger and thirst code already walks over every survivor. Health hooks onto that walk (`Needs.minuteHook`) instead of starting its own, so there's no extra clock reading and no extra loop. The tests that count clock reads caught my first try, which added a second loop.

**Try it.** Trip a survivor until one gets hurt, then press "Body parts (console)" every few game minutes: the part's health goes down, and the "heals in about" hours go down too.

## 137. Dying and limping, with the game's own animations (v0.1.132)

**Your calls:** "just like vanilla. and depending on the injury, it affects movement" and "with animations!".

**Dying.** At 0 overall health a survivor dies, as you would. No "down" state first. The body falls and stays as a corpse in their clothes, they give a player's death cry in their own voice, and their record is removed. Far away, with no body, only the record goes. The console says how: "dies of blood loss" or "dies of their wounds". I checked which animation the game plays when *you* die of wounds: the same falling clip a zombie uses. So survivors get exactly that, and a rule makes sure the zombie's "fell from behind" version never plays for them.

**Limping.** The game's walk animation for players isn't one clip. It's a 2D blend: two numbers pick a spot on a grid of clips.

- `WalkInjury` goes left or right: plain walk in the middle, light limp half-way out, heavy limp at the edge. The sign says which leg.
- `WalkSpeed` goes up and down: full walk at the top, slow walk at the bottom.

The game works out `WalkInjury` from the wounds on the groin, thighs, shins and feet. Each wound's time is divided by a weight for that kind of wound on that part. Survivors now get the same sum, and our walk and run rules use the game's own blend grids, so they limp with the player's limp moves. Torso, head and neck wounds slow the walk, as for you.

**The Lua idea: only tell the game when something changes.** Every second, the job works out the two numbers but only sends them to the body if they're different from last time:

```lua
if st.walkInjury ~= inj then
    body:setVariable("WalkInjury", inj)
    st.walkInjury = inj
end
```

Most seconds nothing changes, so there's no call to the game at all.

**Try it.** Trip a survivor until a leg or foot gets hurt, then send them walking: they should limp. Leave a deep wound untreated and they'll die within the game day.

## 138. Catching the game's hit event (v0.1.133)

**Your test:** "im bashing a npc with a hammer and they dont die or take damage". Then: "cuts, lacerations, etc, just like vanilla".

**Why nothing happened.** Survivors are zombie bodies set to take no damage, so the game's own damage to them goes nowhere. And nothing yet turned a hit into a wound on our records. It was simply never built.

**The fix: listen for the hit.** Every time any character is hit by a weapon, the game fires an event, `OnWeaponHitCharacter(wielder, target, weapon, damage)`. It fires before the game checks whether the target can take damage, so we hear about hits on our bodies too:

```lua
Events.OnWeaponHitCharacter.Add(function(wielder, target, weapon, damage)
    HN.tryOnce("rt.weaponHit", RT.onWeaponHit, wielder, target, weapon, damage)
end)
```

`RT.onWeaponHit` checks whether the target is one of our bodies, then applies the game's rules for a player hit by another player:

- A random part of the 17.
- The clothes the survivor is wearing on that part can stop it. We ask the body itself (`getBodyPartClothingDefense`), so their real outfit counts.
- Blades: a deep wound 1 in 6, else a laceration 1 in 3, else a scratch. Blunt weapons like your hammer: a laceration 1 in 4, else a scratch. Firearms: a bullet that stays in.
- The part also takes the weapon's damage at once, x15, and x4 on the head or neck.

Then everything built before takes over: the wound bleeds, they limp if it's a leg, and enough of it kills them. A shove only makes them flinch.

**What went wrong on the way.** My first test of the odds couldn't tell "1 in 3" from "1 in 4": the dice I fed in gave the same wound either way. The break-it check showed that, so the test now records which dice the code asks for and checks those.

**Try it.** Hit a survivor with your hammer a few times and check "Body parts (console)": scratches and lacerations on the parts you hit, each saying "from being hit by you with Hammer". Keep going and they die.

## 139. Stepping over someone on the floor (v0.1.134)

**Your call:** "when downed and laying down, an npc shouldnt have collision, but when they stand up they push you out of the way".

**How the game decides who bumps whom.** Each character moves itself away from anyone it overlaps (`separate()`), but only if the other one is *solid*. A player lying on the floor isn't solid, which is why you can walk over a fallen player. Our survivors lie down with an animation only, so the game still treated them as standing and solid.

**The fix: two switches, at the right moments.** When a survivor falls (a trip, a wall, a knockdown), their body is set not solid, and our own wall rule lets you through. When they start getting up, it's set solid again:

```lua
HN.tryOnce("bump.solid", function() body:setSolid(false) end)   -- going down
...
HN.tryOnce("bump.solid", function() body:setSolid(true) end)    -- getting up
```

Turning solid back on while you stand on them is what pushes you aside: the game moves a player standing still away from a solid body. A third switch, when they're fully up, makes sure no body is ever left not solid by mistake.

**A rule with one exception.** Since 2026-12-16 your rule has been "bodies stay solid". This is the one exception, and it's written in the code where the rule lives, so the next person reading it knows why.

**Try it.** Trip a survivor and walk over them while they lie there, then stand on them as they get up: you get pushed off.

## 140. Lying down for real, and a person's moves in the zombie's states (v0.1.135)

**Your test:** "collision still janky, and they use a little zombie animations still" (the janky part: while down and getting up), and "i cant stomp them while on the ground".

**Why.** Our survivors only *looked* like they were lying down: an animation played, but the game still thought they were standing. The game decides three things from one flag, "on the floor": whether you can walk over someone, whether your shove becomes a stomp, and when they get up. We never set it.

**The fix: use the game's own flag.** When the fall ends, the body is put on the floor for real:

```lua
body:setFallOnFront(front)
body:setReanimateTimer(Bump.HOLD_DOWN)  -- hold the body's own "get up" clock
body:setOnFloor(true)
```

Now you walk over them, and a shove at them is a stomp. When it's time, we let go of the get-up clock, and the game runs its own get-up, which takes them off the floor half-way through. That half-way point is what pushes you aside.

**Stomps** use the game's own stomp damage, which already counts your Strength and your shoes. It lands as a blunt blow on a random part, by the same rules as the hammer.

**The zombie animations.** A zombie body moves through more states than we had covered: hit, a moment after a hit, shoved, getting up. Each state picks its animation from a folder of rules. We added our own rule to each one, for our bodies only, with the player's move:

- hit: the player's flinch (and the flinch from behind);
- shoved: the player's stagger when pushed;
- getting up: the player's get-up from the back or the front.

Each rule also hands the state the same signals the zombie's own rule does (like "off the floor now"), so the state still finishes properly.

**Try it.** Trip a survivor, walk over them, stomp them, then stand on them as they get up. Hit one with the hammer and shove one: each move should look like a person.

## 141. Asking the game what it thinks (v0.1.136)

**Your test:** "i still cant walk on top of them when they are down". You get a jitter or bounce, and a knocked-down zombie lets you walk over it smoothly.

**What I found in the game's code.** Every frame, a zombie body sets itself back to solid. So the `setSolid(false)` from v0.1.134 never stayed off for more than a moment. And a zombie the game knocks down goes into the game's own "on the ground" behaviour, which our bodies may not be reaching: our body sits on the floor, but the game may still treat it as standing.

**One change:** our own wall now stays off until a survivor is fully up. While they get up, the game itself pushes you off them. Our wall pushing at the same moment could only make you bounce.

**And a check, so we stop guessing.** While you stand on a survivor who is down, the console now prints a line twice a second:

```
check: standing on Fallon McIntosh (down): on the floor true, state ZombieOnGroundState, solid true, they moved 0, you moved 0.04
```

It shows what the game says about them (on the floor? which state? solid?) and who is being pushed. One test with that line tells us exactly what's fighting you. It comes out once we know.

**What went wrong on the way.** My first try at the check line used `"%.2f"` to round numbers. The game's Lua can't do that, and a test caught it. A new test now searches the mod's files for `"%.2f"` the same way it searches for `next(`.

**Try it.** Trip a survivor, stand on them for a few seconds while they lie there and while they get up, then send me the console.

## 142. Let the game knock them down (v0.1.137)

**Your test:** "i still cant walk over them when downed. and when pushing them, they play the animation, then it glitches out and repeats again but only the last part of the animation".

**What the check line said.** Every line, the whole time they lay there:

```
check: standing on Fallon McIntosh (down): on the floor false, state ZombieIdleState, solid true
```

So the game never believed they were down. It thought they were standing still ("idle"), and a standing body is one it pushes you off.

**Why our "on the floor" never took.** I read the game's idle state. Every single frame, it does this to a zombie body:

```
if it crawls: on the floor = true
otherwise:    on the floor = false
```

We set "on the floor" once. One frame later the game had set it back. Our survivor was only *playing* a lying-down animation while the game held them to be standing.

**The idea: don't fake a thing the game already does.** The game has its own knock-down for zombies. It runs through three states: fall down, on the ground, get up. In all three it lets you walk over the body, and on the ground a shove is a stomp. That is the smooth walk-over you get with a knocked-down zombie. So now we only *ask* for it:

```lua
body:setFallOnFront(not ON_BACK[how])  -- which side they land on
body:setUsePhysicHitReaction(false)    -- no rag doll: we play a person's fall
body:setKnockedDown(true)              -- the game takes it from here
```

The game does the rest. Our part is small: pick which fall plays (a trip, a wall, knocked back, knocked forward: the player's own moves, now in the game's fall-down state), say how long they lie (the body's own get-up clock, 2 seconds), and look at the body's state a few times a second to know when they are up again:

```lua
local PHASE = { ZombieFallDownState = "fall", ZombieOnGroundState = "down", ZombieGetUpState = "up" }
```

That table is a lookup: the game's state name goes in, our word for it comes out. Anything else (nil) means "not down".

Sixteen old animation rule files are gone (the ones that played falling, lying and getting up while "standing"), and four new ones took their place.

**One rule comes with it.** The game won't let a body get up while someone stands on it. So if you stand on a survivor, they stay down until you step off. That is the game's rule for zombies; say if you'd rather they shove you off.

**The shove.** Two things were wrong. First, the game staggers a shoved body by itself, and we *also* started our own flinch; when the game's stagger ended, ours was still switched on and played: that was the "repeats again". Now ours is dropped the moment the game reacts. Second, the game's stagger lasts under a second, but the player's stagger move is two seconds long, so it was cut off half-way: the "glitches out". I measured the two moves in the game's animation files and set the game's stagger clock to their real length.

**A safety net.** If the game never takes them down (say they were half-way over a fence), after 3 seconds the survivor "keeps their feet" and carries on, instead of waiting forever for a fall that isn't coming.

**What went wrong on the way.** The test file hit a Lua limit I hadn't met before: one function can hold at most 200 `local` names. Two new helper functions tipped it over. The fix was to hang them on a table that already existed (`H.gameDown`) instead of making new locals.

**Try it.** Trip a survivor (test window) and walk back and forth over them. The console should say "is on the ground", then "gets up". Stomp them while they lie. Then shove a standing one: one clean stagger, no repeat.

## 143. The first shove: letting the game do the hitting (v0.2.0)

**What we built.** The first piece of fighting. A survivor can shove a zombie, and the push is the game's own. Nothing makes them shove by themselves yet. One button, "Hit test", makes it happen and tells us whether the game played along. The whole fighting plan rests on that answer, so it gets tested alone before anything is stacked on it.

**The idea: call the game's function, don't copy what it does.** When you hit a zombie, the game runs one function that does everything: the push back, the stagger, the knock-down, the blood, the death. Reading the game's code showed that this function doesn't care *who* is hitting. It only wants "a character". Our survivor's body is a character. So:

```lua
body:setCriticalHit(knock)   -- the game knocks a zombie down when this is set on whoever hit it
z:Hit(Fight.hands(), body, Fight.shoveDamage(rec), true, Fight.SHOVE_MOD)
body:setCriticalHit(false)   -- put it back
```

`z` is the zombie, `body` is our survivor. The `true` means "push only, no damage", which is what a shove is. That one line replaces what would have been hundreds of ours.

**A flag set, used, and put back.** Look at the first and third lines. The game decides "knock down or not" by looking at a flag on the attacker. We roll the game's own odds (35 in 100, more with Strength, less when out of breath or scared), set the flag, make the hit, and clear the flag straight after. Setting something only for the length of one call, then restoring it, is a pattern worth knowing: it keeps the flag from leaking into whatever happens next.

**Where the survivor's own numbers come in.** The game reads Strength off whoever hits. A zombie body has no skills, so the game sees Strength 0. The survivor's real Strength lives on their record. So we work out what a player with that Strength would get, and fold the difference into the number we hand over:

```lua
return base * s * 2 * (s / Fight.BODY_STRENGTH) / Fight.SHOVE_DIV
```

`s` is the survivor's Strength share. Dividing by `BODY_STRENGTH` cancels the "Strength 0" the game is about to apply.

**Timing: an event, with a clock behind it.** The push has to land at the right moment of the animation, as it does for you (15% of the way through the shove). The animation file sets a variable at that moment, and the code watches for it. But if the animation never plays, that variable never comes, and the shove would hang forever. So a clock stands behind it:

```lua
if body:getVariableBoolean(Fight.SHOVE_HIT_VAR) then
    land(id, s, false)          -- the animation said "now"
elseif now - s.t >= Fight.HIT_MS then
    land(id, s, true)           -- it never said so: land it anyway
end
```

The `true` or `false` is remembered, so the test can tell us which one happened.

**Doing nothing, cheaply.** This check runs every frame, because "the moment of impact" is one single frame. That sounds dear, but the first line of the function is `if Fight.count <= 0 then return end`. `Fight.count` is how many swings are in the air. With nobody swinging, which is nearly always, the whole thing is one number compared with zero.

**A protection that came with it.** The game's own zombie bite is written for players only. Pointed at one of our bodies it throws errors. And a zombie that gets hit turns on whoever hit it. So every body now carries the game's "zombies don't attack this one" flag. The zombie may come at them, but its bite never starts. Our own bite, with the game's odds, comes in a later step.

**What went wrong on the way.** Two of my new checks failed, and both times the code was right and the test was wrong. The test world only has three skills and Strength isn't one of them, so "did their Strength XP go up?" could never be true there. I changed the check to watch the call itself ("was 2 Strength XP asked for?"). And the test survivor was still running from an earlier test zombie, so the Hit test rightly said "busy". Worth remembering: when a test fails, read what it actually said before touching the code.

**Try it.** Turn Invisible on (debug menu), stand near a survivor who is standing still, open the test window (K) and press "Hit test: does a shove push a zombie?". Watch the survivor shove. After 8 seconds the answer shows over your head, and the console has one long line starting `HIT TEST:` with everything the game did.

---

## 144. A test window with pages, that measures the screen first (2026-12-20)

**What we built.** The test window had grown to 56 buttons in one long strip, taller than the screen. Now the buttons are sorted into ten pages. A column of tabs on the left picks the page, so you only ever see a handful. The list and the yellow status line stay in view on every page. Green buttons are tests that give their own answer; grey ones do or show something.

**Idea 1: build everything once, then only show and hide.** Clicking a tab doesn't build or delete anything. All the buttons are made when the window is first opened. A tab click just walks through them and says "you show, you hide":

```lua
for _, b in pairs(self.buttons) do b:setVisible(b.tab == i) end
```

`b.tab == i` is either `true` or `false`, and that's handed straight to `setVisible`. Each button was given its page number (`b.tab`) when it was made. This runs once per click and never while the window just sits there.

**Idea 2: do the sums in a function that knows nothing about the game.** Where does each thing go? That depends on the screen size and on how big the player's font is. All of that arithmetic lives in one function:

```lua
local L = Win.layout(screenWidth, screenHeight, fontH, titleH, sideW, colW, tabs, pageRows)
```

Numbers go in, a table of numbers comes out (`L.width`, `L.listX`, `L.listH` and so on). It never touches a window or a button. That's what makes it easy to check: the test file calls it with seven different screens and fonts, from 1024x768 up to 4K with a huge font, and checks the window always lands inside the screen. No game needed.

**What the sums decide.** On a wide screen the list sits beside the buttons. If there isn't room, it moves under them. If the screen is low, the list gets fewer rows. If the screen is very narrow, the buttons themselves get narrower. Button width isn't a fixed number any more: the window asks the game how wide the longest button title is in the current font, so text can't spill out of a button whatever font size you play with.

**One more event.** The window is measured for the screen it was built on. If you change resolution mid-game, the game fires `OnResolutionChange`. We use it to throw the old window away, so the next press of K builds one that fits. That event fires only when the resolution really changes.

**What went wrong on the way.** One of my new checks said "the window built for the big screen is wider than the one for the small screen". It passed, then failed after an unrelated button was taken out: with shorter titles both windows came out the same width. The check was testing an accident, not the rule. I changed it to test the rule itself: "the window sits in the middle of the screen it was built for".

**Try it.** In `HN_TestWindow.lua`, find `Win.ROWS` and add a page of your own at the end: `{ tab = "Mine", head = "My own buttons" },` followed by `{ "Say hello", "hello" },`, and add `hello = function() return "Hello!" end,` to `Win.ACTIONS`. Reload, press K: an eleventh tab appears, and the window made room for it by itself.

## 145. Shoving by themselves: a cheap question asked often (v0.2.1)

**What we built.** Last time a button made the survivor shove. Now they do it themselves. When a zombie that is after them gets within arm's reach, they shove it off, then carry on getting away.

**The idea: order your checks from cheap to dear, and leave early.** This question is asked four times a second for every survivor, because a zombie crosses its last tile in about half a second. Asked that often, it has to cost almost nothing most of the time. So the function is a ladder of `return false` lines, cheapest first:

```lua
function Fight.react(body, rec, st, now)
    if not st.zAware then return false end                                    -- 1. do they know of any zombie at all?
    if st.fightRestAt ~= nil and now < st.fightRestAt then return false end   -- 2. still resting from the last shove?
    if not Fight.free(body, st, rec.id) then return false end                 -- 3. is the body free to swing?
    ...
```

Line 1 is one look at a value we already have. For a survivor with no zombies about, which is nearly all of them nearly all the time, the function ends there. Only someone who knows of a zombie pays for the next step, and so on down. Each rung is dearer than the one above, and fewer survivors reach it.

**Old news first, fresh news only where it matters.** There is already one shared list of where every zombie is, made once a second. Reading it is plain math, no questions to the game. But it can be a second old, and a second is too stale to decide "is it in reach right now". So the old list is used to pick out the few zombies within 2.5 tiles, and only those few are asked where they stand *now*:

```lua
if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= look2 then   -- the old list: who is roughly near?
    local zom = zo[i]
    local d2 = HN.dist2(x, y, zom:getX(), zom:getY())            -- the game: where is this one right now?
```

A hundred zombies in town cost a hundred small sums. The three beside the survivor cost three real questions.

**The dearest check goes last.** "Is there a wall between us?" is the costliest thing here, so it is asked once, about one zombie, only after everything else says "shove".

**What counts as "after them".** A zombie they shove must be one that is coming for them: either the game itself has them as its target (this happens when they hit it), or it is on our own list of zombies following survivors. A zombie that hasn't noticed them is left alone even at arm's length. Shoving it would only wake it up.

**A small rest.** After a shove ends, a time is written down (`st.fightRestAt`), and rung 2 of the ladder refuses until the clock passes it. Writing down "not before this time" and comparing is the simplest timer there is: nothing counts down, nothing runs in between.

**What went wrong on the way.** Three older checks broke, and the cause was the new feature working. In those checks the test starts a shove by hand; the zombie that was hit turns on the survivor (as in the game), and now the survivor shoved it again by themselves while the check was still counting. The checks now call the zombie off first. A new rule can break old tests just by being right.

**Try it.** Turn Invisible on, stand near a survivor who is standing still, press K, open the Fighting tab and press "Shove test". A zombie appears in front of them and goes for them. They should shove it and move off. The line over your head says how many milliseconds passed between the zombie coming within reach and the shove landing.

## 146. A test has to corner the thing it tests (v0.2.2)

**What happened.** The first Shove test put a zombie 1.6 tiles in front of a survivor. She felt it, sprinted off, and it never reached her. The test said NOT RUN. Joe: "technically he fled first".

**The idea.** She did the right thing, and that was the problem. A test for "what do they do when a zombie is on them" must make sure a zombie really is on them. If the scene leaves a better choice open (run), a sensible survivor takes it and the rule under test never gets its turn.

**The fix is one number:**

```lua
RT.SHOVE_DIST = 0.9
```

The zombie now starts already inside arm's reach. The moment she notices it, the shove is the only thing that fits. After that she is free to run, as before.

**Why not hold her still instead?** Holding her would also switch off the part of her that notices zombies, and then the test would have to tell her "there is a zombie", which is the test doing the survivor's job. Moving the zombie keeps everything real.

**Try it.** Same as before: Invisible on, Fighting page, "Shove test". This time she should shove first and run second.

## 147. Two jobs racing: who goes first matters (v0.2.3)

**What happened.** The Shove test failed in game. The zombie stood right on the survivor, she knew of it, it was after her, and she never shoved. The console showed why, in one frame number:

```
f:3058  Lindsey Money feels a zombie right beside them, 1 tiles away
f:3058  Lindsey Money sprints from 1 zombie(s) toward 10831,9828
```

She noticed the zombie and was told to sprint in the *same frame*. The shove check runs on its own timer, a quarter second apart. By its next turn she was two tiles away.

**The idea.** Two pieces of code that each work can still fail together if the order they run in is left to chance. Here "should I shove?" and "should I run?" were two separate jobs. Whichever came up first won, and running always wins a race against something that needs the zombie to still be there.

**The fix has two halves.**

1. Say the order out loud. The shove check now also runs right before the look for zombies, in the same job:

```lua
HN.tryOnce("fight.first", Fight.react, body, rec, st, now)
Flee.update(body, rec, st, now)
```

Two lines, one after the other. No timers to line up: first shove, then decide about running.

2. Don't let the second one undo the first. If she is told to walk while her arms are mid-shove, the order is put aside and started when the shove is done:

```lua
Walk.swingHook = function(body, rec, st, x, y, z, viaX, viaY, why)
    local s = swings[rec.id]
    if s == nil then st.swinging = nil return false end
    s.order = { x, y, z, viaX, viaY, why }   -- remember it
    return true                               -- "I've taken care of it"
end
```

A table is used as a note to self: `{ x, y, z, ... }` holds the order until `finish` reads it back and calls `Walk.go` with the same values. The mod already does this for someone lying on the floor; this is the same trick for half a second of shoving.

**One more change.** The check used to start with "do they know of any zombie?". But that is only written down by the look for zombies, which is the very thing we now run *after*. A zombie within arm's reach with nothing in between is one a person feels, so that is now the rule itself.

**How we found it.** Not by guessing. The test's own FAIL line said "they knew of it; it was after them: true", which ruled out two causes at once, and the frame numbers in the console showed the order things happened in. Log lines that say *when* are worth as much as ones that say *what*.

**Try it.** Shove test again. She should shove first, and the sprint should start as the shove ends.

## 148. Pockets and bags: a list of small notes instead of real things (v0.2.4)

**What we built.** Survivors can carry things. They know how much they can carry (the game's own sum for a player), a bag on their back makes its load lighter, too much makes running cost more breath, they can walk to a thing on the floor and pick it up, and what they carried is on their body when they die. Nothing makes them pick things up by themselves yet; the Carry test does.

**The idea: write down what you need to rebuild a thing, not the thing itself.** A real item in the game is a big object that only exists while the game is running, and a survivor's body is thrown away whenever you walk off. So a survivor's hammer is kept as a tiny table on their saved record:

```lua
local e = { t = item:getFullType(), d = item:getDisplayName(), w = item:getActualWeight() }
local c, cmax = item:getCondition(), item:getConditionMax()
if cmax ~= nil and cmax > 0 and c < cmax then e.c = c end
```

`t` is which item ("Base.Hammer"), `d` its name, `w` its weight, `c` its condition, and `c` is only written if the hammer is worn. A brand-new hammer is three short fields. That table is plain numbers and words, so the game can save it.

When a real hammer is needed again (on the floor, on their corpse), it is made fresh and the notes are put back on it:

```lua
local item = instanceItem(e.t)
if e.c ~= nil then item:setCondition(e.c) end
```

**A function that calls itself.** A bag has things in it, and one of those could be another bag. `Carry.read` handles that by calling `Carry.read` again for each thing inside:

```lua
e.n[#e.n + 1] = Carry.read(list:get(i), depth + 1)
```

That is recursion. The `depth` number counts how deep we are, and stops at 3, so a strange item can never send it round for ever.

**Work it out once, keep the answer.** "How much are they carrying?" is asked often. Adding up every item each time is wasteful, so the answer is kept in a small table, and thrown away only when something they carry changes:

```lua
function Carry.touch(rec) loads[rec.id] = nil end
```

Every place that adds or removes a thing calls `Carry.touch`. Next time someone asks, the sum is done again and kept. This is called a cache, and the rule for one is always the same: know exactly what makes the kept answer wrong, and clear it there.

**Wrapping a function.** Running already costs breath. Heavy Load should make it cost more. The breath code was not edited. The carrying code takes the old function, keeps it, and puts a new one in its place that calls the old one and multiplies:

```lua
local plainDrain = Breath.drain
Breath.drain = function(rec, kind)
    return plainDrain(rec, kind) * (Carry.BREATH[Carry.level(rec)] or 1)
end
```

Everything that asked for the breath cost before still asks the same way, and now gets the loaded answer.

**What we learned from A-Life.** Joe said A-Life does carrying well, so I read how. It works the other way round: real items in the body while it is loaded, and a short saved list when it unloads. It has good ideas for later (how its people choose what to loot, ammo kept as a number). One we took now: the game reuses zombie objects, and a reused one can still be holding the list of things its last owner was going to drop. So that list is wiped before a dying survivor's things are handed over.

**What went wrong on the way.** Nothing broke this time, but one thing was nearly wrong. The obvious way to put things on a corpse is to put them in the body's inventory just before it dies. Reading the game's code showed it empties that inventory at death, before it puts the clothes in. The game has a separate list for "drop these when I die", and that is the one to use. Reading first saved a failed test.

**Try it.** Press K, open the Carrying page, press "Carry test". A hammer appears three tiles in front of the nearest survivor; they walk over, stand a second, and pick it up. Then press "What they carry" and look in the console.

## 149. Ask the right witness (v0.2.5)

**What happened.** The Carry test failed in game with "it is STILL on the floor", in the same breath as "they have 1 more hammer". The line just above it said she had picked it up. Both could not be true.

**The cause.** The test asked the hammer's floor object "which square are you on?" and took any answer to mean "still lying there". But in the game that object goes on naming the square it used to lie on after it has been picked up. It is like asking a letter for its address after it has been taken out of the letterbox: the address is still written on it.

**The fix: ask the square, not the thing.** The square keeps the real list of what lies on it:

```lua
function Carry.onFloor(wio)
    local sq = wio:getSquare()
    return sq ~= nil and sq:getWorldObjects():contains(wio) == true
end
```

**Why the harness missed it.** My pretend floor item was tidier than the real one: it answered "no square" once picked up. The real game doesn't, so 2404 checks passed on a wrong belief. The pretend item now behaves like the game's, and with that change the old code fails in the harness too. A fake is only worth as much as it copies the real thing's bad habits.

**Try it.** Carry test again. Also look at the floor yourself: the hammer should be gone from it.

## 150. Bites: copying the game's dice, and testing dice (v0.2.6)

**What we built.** Zombies can hurt survivors now. A zombie that is after a survivor and gets within biting reach plays its bite, and what happens is rolled the way the game rolls it for you: beaten off, no wound, stopped by clothes, a scratch, a cut or a bite, on the part the game would pick. Three on them at once drag them down. Infection is the next step, not this one.

**Why it can't be the game's own bite.** The game's bite code asks its target for a player's moodles and wounds. A survivor's body is a zombie body and has neither, so the game's code would throw errors. So we do the same sums ourselves, number for number.

**The idea: three lines on a 0-to-99 roll.** The game doesn't roll "scratch 57%". It sets three lines and rolls against each:

```lua
local t = 15 + (Fight.MELEE_SHARE[Fight.weaponLevel(rec)] or -5) - 10 * (n - 1)
local l, b = 65 - 15 * (n - 1), 85 - 30 * (n - 1)
```

`t` is the "no wound" line, `l` the cut line, `b` the bite line, and `n` is how many zombies are on them. Each extra zombie drags all three lines down, which makes everything worse at once. Then:

```lua
if not (r() > t) then return nil end   -- no wound
local kind = "sc"                       -- a scratch, unless...
if r() > l then kind = "cu" end         -- ...a cut
if r() > b then kind = "bi" end         -- ...a bite, which wins
```

`r()` is one roll from 0 to 99. Copying the structure, not just the end percentages, matters: when the lines move (two zombies, from behind, Thick Skinned) our odds move exactly as the game's do.

**Tables instead of a pile of ifs.** "From behind" and "from the side" change each line by an amount that depends on a world setting with three values. That could be eighteen `if` lines. It is three small tables:

```lua
Fight.REAR_T = { { 0, 0 }, { -8, -15 }, { -15, -30 } }
```

The outer position is the setting (Low, Medium, High); the inner one is behind or side. `Fight.REAR_T[rear][k]` reads the number straight out. When numbers come in a grid, put them in a grid.

**How do you test dice?** A test that rolls real dice passes one day and fails the next. So the roll is one function, `Fight.roll`, and the test swaps in its own that hands out numbers from a list:

```lua
F.roll = function() at = at + 1; return ((seq[at] or 0) + 0.5) / 100 end
dice({ 99, 50, 10, 10, 50, 25, 0, 50, 50 })
```

That list reads like a script: "not beaten off, a wound, not a cut, not a bite, this part, clothes don't stop it, this much damage". The test then says exactly what must come out: a scratch on the left forearm. Because every roll in the code goes through that one function, the test controls all of them.

**What went wrong on the way.** Seven new checks failed at first, and none of them was a fault in the bite. The survivor in the test kept shoving the zombie by themselves, using up the scripted dice. And a zombie that had been knocked down in one check was still "knocked down" in the next, so it refused to bite. Tests share one little world; each check has to tidy up what the last one left.

**Try it.** Invisible on, stand near a survivor standing still, K, Fighting page, "Bite test". The zombie stays on them until a wound lands or 25 seconds pass. Each bite is a console line. Their health is put back afterwards.

## 151. The game's number was for a different pair (v0.2.7)

**What happened.** The Bite test failed: in 25 seconds the zombie never tried a bite. Yet in ordinary play, same build, zombies did bite, and the survivor shoved several of them off by herself before three dragged her down. So the code worked. The test scene didn't.

**The cause, from the fail line.** It said the zombie stood "0.7 tiles from them". The bite needs 0.72. A lone zombie hovered just outside; a crowd, pushing from behind, got inside.

**Why 0.72 was the wrong number here.** It is the game's own, but it is the distance from a zombie to a *player*. A survivor's body is a zombie body, and the game keeps two of those slightly further apart. A number copied faithfully from the game can still be wrong if the two things it measures between are not the same two things.

```lua
Fight.BODY_GAP = 0.08
Fight.BITE_REACH = 0.72 + Fight.BODY_GAP
```

The game's number is kept and the extra is named beside it, so whoever reads this later sees which part is the game's and which part is ours to tune.

**A better fail line.** "0.7 tiles" was rounded to one place, which hid the whole story (0.69 would bite, 0.74 would not). The line now gives hundredths and the reach next to it. When a test compares against a limit, print both numbers, to the same fineness as the limit.

**Good news from the same log.** The survivor's own shove, set aside two steps ago because its test kept failing, worked five times in real play. The feature was fine; its test scene was the weak part. A test that fails is not always telling you about the thing under test.

**Try it.** Bite test again. The console now lists each bite and how it ended.

## 152. Infection: one start time, and the game's own switch for the dead (v0.2.8)

**What we built.** A zombie's wound can infect a survivor: a bite always, a cut 25 times in 100, a scratch 7. The infected sicken on the world's own clock (the Mortality setting), die of it, and their corpse gets up as a zombie after the world's Reanimate time. Turn test on the Fighting page.

**The idea: store when it started, not how far it has got.** The record keeps two numbers:

```lua
rec.inf = { at = math.floor(now), d = hours, c = cause }
```

`at` is the game minute they were infected, `d` is how many game hours they have. How sick they are right now is never stored. It is worked out when someone asks:

```lua
local p = ((now or Health.now()) - inf.at) / 60 / inf.d
```

Nothing has to tick. A survivor on the far side of the map, or one you come back to after a week, is exactly as sick as the clock says. This is the same trick hunger and wounds use.

**The game's rule for health.** With `p` running from 0 to 1, health can be no more than `(1 - p*p*p*p) * 100`. The fourth power keeps it near 100 for a long time and then drops fast: at half way it is still 93, at nine tenths 34. That is why the infected look fine for days and then go quickly.

**Getting up: we don't make the zombie, the game does.** The game already knows how to turn a corpse into a zombie in the same clothes: one call on the corpse, `reanimateLater()`. Our whole job is to find the right corpse. The game announces every new corpse with an event; we remember where one of ours just fell and what skin they had, and the corpse that turns up there with that skin is theirs:

```lua
elseif cz == e.z and HN.dist2(cx, cy, e.x, e.y) <= RT.RISE_R * RT.RISE_R then
    if skin == e.skin then
        ...
        corpse:reanimateLater()
```

The skin is the check that matters. A zombie killed next to them leaves a corpse in the same place at the same moment, but with a rotted zombie skin, never a living person's.

**What went wrong.** One new check expected "60 hours" and got 60.12: the scripted dice hand out the middle of each number, not the bottom. The code was right; the expected number was lazy.

**Try it.** Invisible on, K, Fighting page, "Turn test". A new survivor appears near you, falls dead of the infection, and a few seconds later stands up as a zombie in the same clothes. Nobody you already had is touched.

## 153. Bandaging: a thing that takes time, and a hook that points the other way (v0.2.9)

**What we built.** A wounded survivor with a bandage in their pockets stops and bandages the wound, with the player's own move for that part of the body. It takes the game's time (2.5 seconds, less with First Aid). Under the bandage the wound stops costing health, stops bleeding and heals much faster, and the bandage slowly gets dirty: all the game's numbers. Bandage test on the Fighting page.

**The idea: something that takes time is a small note with a start time.** Nothing "runs" for 2.5 seconds. Starting writes a note:

```lua
st.treat = { id = rec.id, i = i, e = e, at = now, ms = Treat.time(rec) }
```

Then a job that looks four times a second asks one question: has enough time passed?

```lua
if now - t.at >= t.ms then finish(body, rec, st, now) end
```

Before that question it asks whether anything has gone wrong (a fright, a blow, an order to walk). If so the note is thrown away and nothing was used up, because the bandage only leaves their pockets in `finish`. Doing the costly part last is what makes "interrupted" free.

**A hook that points the other way.** The health file knows when a wound has healed, so it knows when a bandage should come off. But a clean bandage should go back into their pockets, and pockets are another file that already depends on health. If health also depended on pockets, the two files would each need the other loaded first. So health just leaves an empty slot:

```lua
Health.onBandageOff = nil -- fn(rec, i, ba)
```

and the treatment file, which is loaded later and knows both, fills it in. The low-level file says "something happened"; the higher one decides what to do about it.

**One rule file per body part.** The player has seven bandaging moves (each arm, each leg, head, chest, belly). Our seven rule files are identical but for one word, so a few lines of script wrote them. A table maps each of the 17 parts to its move: `Treat.MOVE[10]` (the neck) is `"Head"`.

**What went wrong.** Two of my own mutation checks came back "not caught": I had broken the code on purpose and the tests still passed. One was a rule that a dirty bandage is not swapped for another dirty one. The test wound did not bleed, and a different rule already refuses dirty bandages on dry wounds, so the rule under test was never reached. Making the test wound bleed fixed the test. A rule hidden behind another rule needs a test that gets past the first one.

**Try it.** No zombies about, stand near a survivor standing still, K, Fighting page, "Bandage test". They get a scratch and a bandage and should bind their left forearm within a few seconds. The answer says whether the move played. Their health is put back afterwards.

## 154. A weapon in hand: one engine for two kinds of swing, and a name that was already taken (v0.2.10)

**What we built.** Survivors look over the floor round them when they have nothing else to do, and pick up a weapon (or a clean bandage) they can see. The best weapon they carry goes in their hand. A zombie that comes at them is hit with it, by the game's own sums for damage, critical hits, breath, wear and XP. Weapon test on the Fighting page.

**The idea: make the engine ask the swing, not know the swing.** The shove engine had the shove's own names written into it: "is `HNShoveHit` set yet?", "has 600 ms gone by?". A weapon swing needs the same two questions with different names and numbers. So each swing now carries its own:

```lua
swings[rec.id] = { ..., onVar = var, hitVar = Fight.SWING_HIT_VAR,
    hitMs = Fight.SWING_HIT_MS, endMs = Fight.SWING_END_MS }
```

and the every-frame code reads them off the swing:

```lua
if body:getVariableBoolean(s.hitVar) then land(id, s, false)
elseif now - s.t >= s.hitMs then land(id, s, true)
```

One loop now runs a shove, a bat, a knife or a spear. The next kind of attack is a new table, not a new loop.

**Checking our sums against the game.** We hand the game one damage number; the game multiplies it a few more times before taking health off the zombie. The test works out what the game *should* take (`last.expect`) and compares it with what it *did* take (`last.lost`). If the two differ in your game, the test fails and prints both, which tells us exactly which multiplier we have wrong. A test that can say "you are off by this much" is worth more than one that only says "wrong".

**What went wrong, 1: a name that was already taken.** The new "look for things" code kept its place in `st.lookX` and `st.lookY`. Eight old checks failed, in a part of the mod I had not touched: survivors turning to look at you. That code already used `st.lookX` and `st.lookY`, for where it last saw you. Two features were writing over each other's notes. They are `st.scanX` and `st.scanY` now. All of a survivor's short-term notes live in one table, so before adding a field, search the code for the name.

**What went wrong, 2: the game's own listener.** Putting a thing in a hand fires a game event, and the game's fishing code listens to it and asks "is this player local?". A survivor's body is not a player and has no answer, which would have put an error in your console every time a survivor took a weapon in hand. I found it by reading who listens to that event before using it. The fix wraps that one listener so it is only asked about players:

```lua
local wrapped = function(player, item)
    if player ~= nil and instanceof(player, "IsoPlayer") then return old(player, item) end
end
```

The old function is kept and still called. Wrapping is safer than replacing: if the game changes what it does inside, ours still passes players through to it.

**Try it.** Invisible on, no zombies about, stand near a survivor standing still, K, Fighting page, "Weapon test". A bat appears two tiles in front of them and nobody tells them. They should walk to it, take it in hand, and then hit the zombie that appears. The answer gives what the zombie lost and what the game's sum says it should lose.

## 155. Loud noise: one more piece of information down an existing pipe (v0.2.11)

**What we built.** A survivor who hears an alarm, or gunfire, close by now gets away from it, because zombies come to loud noise. Before, they only turned to look. Alarm test on the Sound page.

**The idea: the code that decides did not know how loud the noise was.** Hearing was already built in two halves. One half (`Sound.hear`) works out which noise they heard and how far away it feels. The other (`Sound.react`) decides what they do about it. The first half knew how far each noise carries. It just never told the second half. So the whole feature is one extra value handed along:

```lua
local how = Sound.react(body, rec, st, now, what, felt, hx, hy, nZ[best], x, y, z,
    who, wall, knows, nX[best], nY[best], nR[best])
```

`nR[best]` on the end is how far the noise carries. In Lua, a function called with fewer values than it has names simply gets `nil` for the rest, so the other place that calls `Sound.react` (listening for zombies) did not have to change at all.

**One small function decides what "loud" means.**

```lua
function Sound.loud(body, rec, st, what, who, r)
    if r == nil then return 0 end
    if what == Sound.WHAT_PERSON and r >= Sound.SHOT_R then return Sound.LOUD_NEAR, "gunfire" end
    if what == Sound.WHAT_THING and r >= Sound.ALARM_R then return Sound.LOUD_NEAR, "an alarm" end
    return 0
end
```

It gives back two things: how close the noise must feel before they leave, and the word for the console. A brave trait later only has to change this one function.

**Why they don't go back.** After a quieter scare, a survivor goes back to what they were doing. After an alarm they don't: what they were doing was next to the alarm. One line forgets the old errand. Without it they would walk away, wait, walk back into the noise, and walk away again.

**How the checks were proved.** All 21 new checks passed the first time, which proves nothing by itself: a check that can't fail also passes first time. So I broke the code nine ways on purpose (any noise counts as an alarm, a shout counts as gunfire, they walk toward it, and so on) and made sure every break turned at least one check red.

**Try it.** Stand near a survivor standing still, K, Sound page, "Alarm test". A loud noise sounds six tiles in front of them for five seconds and they should walk away from it. It is a real noise, so zombies nearby will come too.

## 156. Standing their ground: changing one number the old code already asked for (v0.2.12)

**What we built.** A survivor with a weapon in hand no longer runs from one or two zombies that are coming for them. They stay where they are, turn to the nearest, and hit it when it comes within reach. For more than two, or when hurt, frightened, winded or freshly bitten, they leave as before. Stand test and Crowd test on the Fighting page.

**The idea: a hook left open a long time ago.** The fleeing code is the biggest and most tested part of the mod, and the last thing to rewrite. Months of builds ago it was given one small opening: before each look, it asks "how far off must a zombie be for them to leave?" and lets something else answer.

```lua
radius = HN.tryOnce("flee.leave", Flee.leaveHook, body, rec, st, now, radius, ...) or radius
```

Standing your ground turns out to be just an answer to that question: "nearly touching".

```lua
if stand then
    ...
    return Fight.STAND_RADIUS   -- 0.01 of a tile
end
return nil                      -- no opinion: the ordinary rules
```

With that answer no zombie is ever "close enough to run from", so no flight starts. Nothing inside the fleeing code changed. And because the call goes through `HN.tryOnce`, if this new rule ever breaks, it is switched off with one console line and fleeing carries on exactly as it did before.

**Returning several things at once.** The function that decides also explains itself:

```lua
return false, known, limit, why or (known .. " are too many"), bx, by
```

Yes or no, how many zombies they know of, how many they will face, why, and where the nearest is. The hook uses the first; the console line uses the reason; the tests print all of it, so a failed test in your game says what the survivor knew and why they did what they did.

**Parking work.** This was first written the night before, when the weapon swing it leans on had not been tested in the game. Building on an untested layer means a failure could be in either layer, so it was put aside (a git "stash": changes saved outside the project's history) and only brought back once the Weapon test had passed. Bringing it back collided with the alarm work done in between; the fix was to take the newer files and re-apply the parked edits on top.

**What went wrong.** One mutation was not caught: "dead zombies still count". The list of zombies is refreshed once a second and already leaves dead ones out, so my test, which refreshed the list after killing one, never reached the line under test. The line matters for a zombie that dies in the second between refreshes; the test now kills it without refreshing.

**Try it.** Invisible on, stand near a survivor standing still, K, Fighting page. "Stand test": one zombie comes at them from five tiles; they should stay put and hit it. "Crowd test": five come; they should leave. If they have no weapon they are handed a bat.

## 157. The right corpse gets up: remember what you would otherwise have to guess (v0.2.13)

**What we built.** When an infected survivor dies, the game makes a corpse a second or two later and tells the mod "a corpse appeared". The mod then has to work out whose corpse it is, because the game does not say. Until now it remembered only the infected, so any corpse with the right skin near the spot was taken to be theirs. If a second survivor with the same skin died beside them without being infected, that one's corpse could be told to get up instead. Now every death with a body is remembered for a minute, and a corpse goes to the death it fits best.

**The idea: a list of candidates and a score.** Instead of "the first entry that passes the checks wins", each entry that passes gets a number, and the lowest number wins:

```lua
local sc = d2                                  -- how far the corpse is from where they died (squared)
if hair ~= nil and e.hair ~= nil and hair ~= e.hair then sc = sc + RT.RISE_HAIR end
if bestS == nil or sc < bestS then best, bestS = i, sc end
```

Wrong hair does not rule an entry out; it only makes it count as much further away. So with two candidates the one with the right hair wins, and with one candidate it still wins whatever the hair. That matters because the hair read is new and not proven in your game: if it turned out wrong, a hard rule would stop everyone rising, while a nudge leaves things as they were in your Turn test.

**Two lists, one function.** The infected go on `RT.rising`, the others on `RT.fell`. One small function scores a corpse against a list, and is called once for each. If the best fit is on the "stays down" list, that entry is used up and nothing else happens.

**Taking things out of a list while walking it.** Old entries are dropped during the same walk. The walk goes from the end to the start, and `table.remove` slides everything after the removed entry down by one. So if the best entry so far sits later in the list than the one just removed, its position has moved:

```lua
table.remove(list, i)
if best ~= nil then best = best - 1 end
```

Leave that line out and the mod would remove the wrong entry, or none.

**A rule that changed the fix.** The exact way would be to write the person's id on the body as it dies: the game copies a body's notes onto its corpse (read from the game's code). But this mod has a rule that bodies carry no saved notes, because the game reuses zombie objects and a note could follow one. So the fix stays inside what the mod already reads off a corpse. The exact way is written down in the plan in case the rule is ever dropped.

**What went wrong.** My first test for "nearest wins" passed even with that line broken. The list is walked from the end, and my test happened to send the corpse of the last one who died first, so "first found" and "nearest" gave the same answer. Sending the earlier death's corpse first made the broken version fail. That same test showed the old code had a second, invisible mix-up: two infected dying side by side swapped corpses. Both rose, so nobody could have seen it.

**Try it.** Press the Turn test again (K, Fighting page). It should pass exactly as before. With the debug setting on, the console says when a corpse was passed over because it was someone else's.

## 158. Pressure: a number that only listens, and three dice that make each person different (v0.2.14)

**What we built.** Every survivor now has a pressure number, 0 to 100: how badly the fight is going for them. Once a second the mod weighs what is on them (zombies after them, by how near; their wounds) against what they can carry (bare hands half a zombie, a weapon one and a half). Too much on them and it rises, faster the more frightened they are. Things that happen land at once: a bite puts 30 on, a kill takes 15 off. Nothing they do reads the number yet. This build only keeps score, so you can watch it before anything depends on it.

**Each person is different.** Your ask: unique pressure signatures. Each person gets three hidden numbers, rolled once and saved with them:

```lua
function Pressure.make(rec, r)
    local m = rec.pr
    if m ~= nil then return m end          -- rolled once, ever
    r = r or ZombRand
    m = { t = rollOne(r), b = rollOne(r), s = rollOne(r) }
    rec.pr = m                             -- on the record, so it is saved with them
    return m
end
```

`t` is how much they take (it moves their lines), `b` how fast it builds, `s` how fast it comes off. The `if m ~= nil then return m end` line is the whole of "once per person": the first thing that asks rolls it, everything after gets the same table. This is the same idea as the personality numbers, done lazily, so people who existed before this build get theirs the first time they are in a fight.

**Why the dice are passed in.** `r` is the dice. In the game it is `ZombRand`. In my checks I hand in a function that returns numbers from a list, so the test can say "these six rolls must give 20, 100 and 1" and be right every time. Any function that uses luck is easier to check if the luck comes in through the door.

**One noticeboard instead of wires everywhere.** A bite happens in the fight code, a fall in the bump code, a bandage in the treatment code. Pressure needs to hear about all three, but those files must not depend on the pressure file (it depends on them). So the core file got a tiny noticeboard:

```lua
HN.fightNews = nil -- fn(rec, st, what)
function HN.news(rec, st, what)
    if HN.fightNews ~= nil then HN.tryOnce("fight.news", HN.fightNews, rec, st, what) end
end
```

The fight code just says `HN.news(rec, st, "bitten")` at the one place a bite lands. Pressure puts its own function in `HN.fightNews`. Each thing is told from exactly one place, so nothing can be counted twice, and if the listener ever breaks it is switched off and the fight carries on.

**Two lines instead of one.** They start "making distance" at 40 but only go back to "holding" under 30. With one line at 40, someone hovering at 39 to 41 would flip every second. The gap between the two lines is what stops that. Coming down, a band is also kept at least a second and a half; going up is never held back, so a bite can break someone in the same moment.

**What went wrong.** Three things, all in my own checks. First, the new dice rolls shifted the test world's run of random numbers, and an old check that assumed "no hit has ever happened" started failing, because in an earlier scene a survivor now happened to shove a zombie. The check was fixed to count from where it starts. Second, the test file hit Lua's limit of 200 local names in one chunk when I added two more, so the new helper lives on a table instead. Third, I parked my changes for a moment with a git stash and it came back with Windows line endings on files that had not had them; I put them back as they were.

**Try it.** K, Fighting page, "Pressure test". The console prints ten sums, then the nearest survivor's own three numbers and what 1, 3 and 5 zombies close would do to them. Press it next to two different survivors and compare. "Show them" (Skills page) has a new last line with the same numbers.

## 159. A proof before a feature: walking backwards (v0.2.15)

**What we built.** Not a feature yet: a question put to the game. The fighting walk you asked for needs a survivor to walk backwards facing the zombie. The game has a switch for that, and the player's own "drag a body backwards" walk uses it. Nobody knows whether it works on a zombie body, which is what our survivors are. So this build adds four small animation rules and one button, "Backstep test", and nothing in play uses them.

**The idea: let an animation rule flip the game's own switch.** The rule file says, in effect, "while this clip plays, the character is walking backwards":

```xml
<m_Events x_name="FlagWhileAlive(isAnimatingBackwards)">
	<m_EventName>FlagWhileAlive</m_EventName>
	<m_Time>Start</m_Time>
	<m_ParameterValue>isAnimatingBackwards</m_ParameterValue>
</m_Events>
```

With that flag on, the game's own path walker turns the body to face away from its next step. So an ordinary "walk to that spot behind you" order becomes a backwards walk, and no Lua has to turn the body every frame. On the Lua side the whole thing is one variable on the body:

```lua
function Body.setBack(body, kind)
    body:setVariable(Body.BACK_VAR, kind or "")
end
```

`kind or ""` means "if nothing was given, use the empty word". The rules only match `"1h"` or `"2h"`, so the empty word switches both off.

**Why a proof first.** Reading the game's code showed the switch and the place that reads it, but also a second place that turns a body toward its step, behind a condition that could not be read. Code reading cannot settle it; only your game can. Building the whole fighting walk on top and then finding it turns people round would waste days. The Hit test at the start of 0.2 was the same move.

**A test that says which part broke.** The test looks four times a second while they walk and keeps three things: the worst their facing got, how many looks found the game's flag on, and whether the clip's own marker was set. So a FAIL reads like a diagnosis: "flag on in 0 of 12 looks" means the rule never took; "on in 12 of 12 but turned round" means the game's second turn won.

**What went wrong.** I named the new test's settings `RT.BACK_S` and `RT.BACK_DIST`, and an older test (the "come back" test) already had `RT.BACK_S = 80`. In Lua, setting a table field twice is not an error: the later line silently wins. The new test announced "the answer comes in under 82 s", which is how I saw it. The new ones are now `RT.BSTEP_...`. When adding a setting to a shared table, search for the name first.

**Try it.** K, Fighting page. Stand a survivor somewhere open with at least three free tiles behind them, press "Backstep test", and watch: do they walk backwards, and do they then stand with the bat up? Two lines come back, one for the walk and one for the stance.

## 160. "It works one time in three": a gap at the start (v0.2.16)

**What happened.** Your Backstep test passed once and failed twice with the same survivor on the same ground. A test that passes sometimes is the most useful kind of failure: the parts all work (the clip played, the game's flag came on, she covered the ground), so what is wrong is *when* something happens, not *whether*.

**The idea: who switches it on, and how late.** In v0.2.15 the animation rule switched the game's "walking backwards" flag on. But a rule can only do that once it has started playing, and it starts a moment after the walk does. In that moment the game's path walker asks "is she walking backwards?", hears "no", and turns her to face where she is going. Then the flag comes on and she has to turn all the way back. How far round she got by the time the test looked was luck.

The fix is to stop depending on that timing. The game has another switch, "aiming", and its path walker does not turn an aiming character at all. We set it ourselves, before the walk order is given:

```lua
function Body.setBack(body, kind)
    body:setVariable(Body.BACK_VAR, kind or "")
    HN.tryOnce("body.hold", Body.hold, body, kind ~= nil)
end
function Body.hold(body, on) body:setIsAiming(on) end
```

`kind ~= nil` is a small trick worth knowing: it is not an `if`, it is a value. It is `true` when a kind was given and `false` when it was not, so one line both switches the hold on and switches it off.

`HN.tryOnce` is the mod's safety net: it runs the function, and if the game ever throws an error there, it logs one line and never calls that one thing again this session. The backwards rule above it still runs.

**Why it should work.** Something we set ourselves, before the walk starts, has no gap. It is also what a player is doing when they back away with a weapon up, and it means our own code decides which way they face, which the fighting walk needs anyway (face the zombie, step any way).

**What went wrong on my side.** The v0.2.15 test kept only the *worst* facing it saw, so its line could say "turned round" but not *when*. I had to work the cause out from the game's code instead of reading it off your console, and I cannot be fully sure of it. The test now prints every look: `0.3 s: 100, 0.5 s: 100, 0.8 s: -100` (100 = still facing as at the start, -100 = right round). When you build a test, keep the trail, not only the verdict.

**Try it.** K, Fighting page, "Backstep test", three or four times in a row. Each should say PASS, with "their facing was held in N of N looks". The line under it lists the looks; they should all be near 100.

## 161. One engine, three attacks: the stomp (v0.2.17)

**What we built.** A survivor who has knocked a zombie down (or has one on the floor coming for them) walks up and stamps on it until it is dead. It is the first way they can kill with empty hands.

**The idea: write the engine once, give it different parts.** A shove, a weapon swing and a stomp all go the same way: start the move, wait for the moment of impact, land the hit, end. That loop was written once, for the shove, and it runs off a small table describing the swing:

```lua
swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false, stomp = true,
    onVar = Fight.STOMP_VAR, hitVar = Fight.STOMP_HIT_VAR, hitMs = Fight.STOMP_HIT_MS, endMs = Fight.STOMP_END_MS }
```

The loop never asks "is this a stomp?". It only reads `onVar`, `hitVar`, `hitMs` and `endMs` from whatever table it is given. So the stomp needed no new loop: one table with different names in it, and one new function for what happens at the hit. When you find yourself copying a loop to change two words in it, put the two words in a table instead.

**Read the game before guessing.** I expected to have to invent a rule for where a stomp lands. The game already had one, for characters that are not players: one in two on the head. I expected the shoes to be easy to ask for. They were not: a zombie body's clothes are only "looks" until it dies, so the game's own "what shoes are you wearing" answers nothing. And I found something nobody would guess: every hit a zombie takes after its third counts more (three times, then four and a half, then six). That is why a floored zombie dies in a handful of stomps and not twenty. All three came from reading the game's code first.

**Why they do not always do it.** "A person doesn't look at their feet with another one coming." So no stomp with a zombie on its feet within 2.5 tiles, and none if they know of more zombies about than they would stand against. For someone with empty hands that number is zero, so they stamp only when that zombie is the only one around.

**What went wrong.** My first test scenes kept failing for reasons that had nothing to do with the stomp. The pretend world in the tests is alive: while my scene "waited two seconds", the survivor's own flight code saw a zombie and ran, and a zombie lying on the floor was treated as a crawler and bit her. The older fight tests had already solved this: they switch the survivor's own reflexes off and call the one thing under test by hand. I had not copied that. Lesson: when a test waits, everything else in the world gets a turn too.

Checking my own tests also found three places where I could break the code and no test noticed. One was real: the rule "not with another one close" was only tested on an unarmed person, who refuses for a different reason anyway. Each got a test.

**Try it.** Turn Invisible on. K, Fighting page, "Stomp test", next to a survivor facing open ground. A zombie appears two tiles in front and falls over. Watch whether they walk to it and stamp, and read the line: how many stomps, how many on the head, and what shoes it found on them.

## 162. Two reflexes, one body (v0.2.18)

**What happened.** Your Stomp test passed once and failed once. The pass was clean: three stomps, two on the head, and the health lost matched the game's own sum to three decimals. In the fail she set off to finish the zombie, and then this came up in the console: "hears a zombie, about 2 tiles away and walks away from it". She walked off. The zombie got up.

**The idea: reflexes need a pecking order.** A survivor has several small rules that can each give a walk order: run from what you see, step away from what you hear, go and finish what is on the floor. Each is right on its own. The trouble comes when two fire in the same second, and the last one to speak wins. The hearing rule already knew to stay out of the way of one other rule:

```lua
if st.fleeing then return "" end -- running from zombies they can see: sight owns them
```

It now has the same line for the new one:

```lua
if st.finishing then return "" end
```

`st.finishing` is a flag the fight code sets while they are at a floored zombie. One compare, and the hearing rule steps aside. Whenever you add something that gives orders, ask what else gives orders and who should win.

**A wrong ruler.** The Backstep test called one perfect walk a FAIL: she covered 1.9 tiles and the test wanted 2. Nothing was wrong with her. Two builds ago I had changed the test to stop her on arriving, and "arrived" means within a tile of the spot, so a good walk can be as short as 1.3 tiles. I changed how far she walks and forgot the number that judges it. The test now asks the honest question: did the walk end by arriving, and did she cover real ground. When you change what something does, look for every number that was measured against the old behaviour.

**Try it.** Turn Invisible on, press "Stomp test" three or four times beside a survivor. If the zombie groans while she walks to it, she should keep going.

## 163. The test scene can be the bug (v0.2.19)

**What happened.** Five Stomp tests: three clean kills, two fails. Neither fail was the stomp itself.

In the last one, the console had this line in the middle: "walks round the fence". The test puts its zombie two tiles in front of the survivor, and it only checked that the spot was free ground. It never asked whether a fence stood between. She did the sensible thing, went round and climbed over, and the zombie was up by then.

In the other, the zombie was noted as "3 tiles away" when it was made. The code only looked for a floored zombie within 2.5 tiles. A real shove sends a zombie back two or three tiles, so the same miss would have happened in real play.

**The idea: walk the squares.** To ask "is anything between us" the code steps from her square to the zombie's, one square at a time, and asks the game about each edge it crosses:

```lua
for _ = 1, 5 do
    if x == tx and y == ty then return true end
    local nx, ny = x, y
    if tx > x then nx = x + 1 elseif tx < x then nx = x - 1 end
    if ty > y then ny = y + 1 elseif ty < y then ny = y - 1 end
    local n = cell:getGridSquare(nx, ny, zf)
    if n == nil or a:isBlockedTo(n) then return false end
    a, x, y = n, nx, ny
end
```

`for _ = 1, 5` is a loop with a hard stop: whatever happens, it gives up after five squares. A loop that walks toward a target should always have a limit like that, so a mistake can never make it run forever.

The same function now does two jobs: the survivor uses it to decide ("not mine to finish, there is a fence"), and the test uses it to refuse a bad scene ("NOT RUN: a fence stands between").

**Why it matters.** A test builds a little scene and then judges what happens in it. If the scene is wrong, the verdict is about the scene, not the feature. Each time a test fails, ask first: was the set-up fair?

**Try it.** Stand a survivor facing a low fence and press "Stomp test": it should say NOT RUN and tell you why. Then turn them to open ground and press it a few times.

## 164. One word for what they are doing: the fighting walk (v0.2.20)

**What we built.** A survivor who stands their ground with a weapon now fights the way a player does. They hold the weapon up while the zombie comes, hit it when it is in reach, and between blows step back from it, still facing it. Before each step they check the ground behind them: straight back, then back and to either side. If every way is shut they have their back to the wall and fight where they stand.

**The idea: keep one small word, and only talk to the game when it changes.** Each survivor has a little table of notes, `st`. One note is new: `st.pose`, a word for their stance right now. `"aim2h"` means weapon up, two hands. `"back2h"` means walking backwards, two hands. Nothing (`nil`) means neither. Four times a second the code works out which word they *should* have, and then does this:

```lua
local key = want and (want .. kind) or nil
if st.pose == key and st.poseBody == body then return end
```

`..` glues two pieces of text together, so `"aim" .. "2h"` is `"aim2h"`. The second line says: if the word I want is the word they already have, stop here. Only when the word is different does the code go on and tell the game to raise or lower the weapon, and then it writes the new word down.

**Why it works.** Telling the game something costs far more than comparing two words. A fight is looked at four times a second, but the stance changes maybe once every few seconds. So nearly every look ends at that `return`, having cost one compare. It also means there is one place that decides the stance. Nobody else raises or lowers the weapon, so two parts of the code can never disagree about it. (`st.poseBody` is there because a survivor's body can be taken away and built again. A new body has no stance, whatever the old note says, so the word only counts for the body it was set on.)

**Why the weapon must come down at once.** The backwards walk has a catch we found in v0.2.16: while it is on, the game never turns them. That is what keeps them facing the zombie. But if they decide to run and the switch is still on, they would run away backwards. The fight is looked at four times a second and the choice to run is made in a different look, once a second, so waiting for "the next fight look" would leave a gap. So the moment they give ground, the same code that decides it also puts the stance right:

```lua
if st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
```

When one switch changes how everything else behaves, turn it off in the same place and the same moment you stop needing it. Not "soon after".

**What went wrong.** This part is written before your test, so it only has what the pretend-world tests found; I will add to it after your Kite and Wall tests. What is not proven yet: that the stance and the backwards walk look right in a real fight, that a blow landing in the middle of a step plays, that the step is long enough to keep a shambler off, and that they keep facing the zombie when a new step is ordered while they are still walking.

**Try it.** Turn Invisible on. K, Fighting page, "Kite test", beside a survivor standing in the open. Watch for the weapon coming up, a blow, and a step back with their face still to the zombie. Then stand one with their back a step or two from a wall or fence and press "Wall test": they should never back into it. Each answer ends with the numbers: blows, steps back, how well they faced it, and how near it came.

## 165. Break it on purpose (more checks for v0.2.20)

**What we did.** The fighting walk passed all its checks. Then we broke the code on purpose, one small change at a time, and ran the checks after each break. Many of the breaks went unnoticed. So we wrote checks for those: the nearer of two zombies, a zombie beside only one of the two squares behind, a wall one step further back, a fall in the middle of a step. Nothing was wrong in the fighting walk itself, and nothing in the game changed.

**The idea: a check is only worth something if it can fail.** One of the old checks was hiding a break by itself. It switched the dead-end rule off, then put it back by typing the number again:

```lua
F.BACK_ROOM = 0
-- ... check something ...
F.BACK_ROOM = 4
```

So whatever number the mod really had, the checks after that line were always run with 4. The cure is to remember the real value and put that back:

```lua
local realRoom = F.BACK_ROOM
F.BACK_ROOM = 0
-- ... check something ...
F.BACK_ROOM = realRoom
```

**Why it works.** `local realRoom = F.BACK_ROOM` copies the number into a name of its own, so changing the setting later doesn't touch the copy.

**What went wrong.** A few of the new checks failed at first, and the mod was not at fault: they looked for the answer a moment before it was due.

**Try it.** Next time you change a number in a mod to test something, write down the old value first and restore from that, not from memory.

## 166. The helping hand that trips you (v0.2.21)

**What we fixed.** Zombies coming after a survivor walked, stopped, walked, stopped. The mod was doing it.

**The idea: know what else a call does.** A zombie doesn't go after survivors by itself, so every 2 seconds the mod tells it "walk there". The game has two ways to walk: straight ahead, or along a worked-out route. Our order picked the straight walk whenever the ground was open. But a zombie leaving the *route* walk has its "moving" switch turned off on the way out, so it stood still. Two seconds later the mod saw it hadn't moved, gave it a shove back into the route walk, and two seconds after that tripped it again.

The fix keeps a walking zombie in the walk it is already in:

```lua
zombie:pathToSound(math.floor(x), math.floor(y), math.floor(z))
if push == "keep" then
    zombie:setVariable("bPathfind", true)
    zombie:setMoving(true)
```

**Why it works.** The game only looks at those switches after our code is done. The order flips them, we flip them back in the same breath, and the game never sees the change. It just gets a new place to go.

**What went wrong.** Our pretend zombie only wrote down the order it was given. It never flipped the switches the way the real one does, so every check passed while the real one stumbled. Now it does, and one check plays a whole 30 second chase: with the old code the zombie stood still for 56 looks of 120, with the new code for none.

**Try it.** Run the "Stand test" and look in console.txt for "on its way over". It says how many times the zombie stopped.

## 167. A note left switched on (v0.2.22)

**What we fixed.** A survivor with a zombie standing over them got up and tripped again, four times in a row. Zombies also ignored anyone lying on the ground.

**The idea: old notes keep working after the moment has passed.** Each survivor carries a pace note: 0 walking, 1 running, 2 sprinting. Sprinting into a zombie is always a fall. She fell while sprinting, and the note still said 2 when she stood up. The zombie was touching her, so the rule said "ran into a zombie at a sprint" before she had moved a step.

The fix writes down when they got up, and asks how long ago that was:

```lua
function Bump.justUp(st, now) return st.upAt ~= nil and now - st.upAt < Bump.UP_MS end
```

**Why it works.** `st.upAt` is empty (`nil`) for someone who has never fallen, so the first half answers "no" and Lua skips the rest. That matters: taking `nil` away from a number is an error. For the others it is one subtraction. After a second the answer is "no" again by itself, with nothing to switch off.

**What went wrong.** The console showed a second old note behind the first fall. She had stopped to fight, but her "running away" note was still on, so her careful step back was done at a sprint. Standing to fight now ends the flight.

**Try it.** Press "Down test" beside a survivor in the open. Then open console.txt and count the lines between "gets up" and anything that says "trips".

## 168. Second-hand zombies (v0.2.23)

**What we fixed.** A zombie walked up to a survivor and just stood there. It never bit, and she never swung. Both ignored each other for 45 seconds.

**The idea: give things back the way you found them.** Making a new zombie is slow, so the game keeps old ones in a box and hands them out again. Our survivors are built on zombies, and when we make one we flip some switches: harmless, can't be attacked, and so on. When a survivor's body went away, it went back in the box. The game wipes most of an old zombie, but not those switches. Later it came out as a "new" zombie that was still harmless.

```lua
function Body.release(body)
    Body.paces[body] = nil
    HN.tryOnce("body.release", function()
        body:setUseless(false)
        body:setZombiesDontAttack(false)
        body:setIsAiming(false)
```

**Why it works.** There are only three ways to lose a body: we put it away, the person dies, or the game takes it. All three now go through this one function. One place to give things back is easier to get right than three.

**Why the survivor ignored it too.** Survivors share one list of zombies, and harmless ones are left out, so that survivors aren't afraid of each other. To her, that zombie was not there.

**What went wrong.** A comment in our own code said a recycled zombie is wiped clean. That was true for our name tag, and we took it to be true for everything. The numbers gave it away: the test said the zombie was 0.6 tiles off and that she knew of 0 zombies.

**Try it.** Teleport far away and back, then run the "Kite test". Before this fix, that was the way to get a dud.

## 169. A test that is too easy (v0.2.24)

**What we fixed.** The Kite test asks one question: do they step back from a zombie that is still on its feet? The survivor kept knocking the zombie down and stamping it dead first, so the question never came up.

**The idea: hold everything still except the thing you are asking about.** In that test, and only there, the zombie can't be knocked over:

```lua
local crit = Fight.roll() * 100 < Fight.critChance(rec, st, h, behind) and z ~= Fight.noKnock
```

**Why it works.** `Fight.noKnock` is normally empty (`nil`). No zombie is ever equal to nothing, so `z ~= Fight.noKnock` is always true and the line does what it always did. While the test runs it holds that one zombie, and only that one can't be floored. When the test ends it is emptied again.

**What else the log showed.** Two tests had something to say that wasn't in the answer line.
- One Wall test said PASS, but "facing it: 42 of 100" was low. Her step back was aimed at a spot inside a house, so she went for the window.
- The Down test said no bite was tried. She fell a little out of the zombie's reach, and we only ever told zombies which *tile* to go to. A tile is a metre wide, so it stood on the right one and was still too far off to bite.

**Try it.** After a test, read the numbers as well as the word PASS. A pass with one odd number is often the next bug.

## 170. Measure it, don't guess (v0.2.25)

**What we fixed.** Zombies bit the air above someone lying on the ground. And in one test a zombie wandered about close to the survivor before it got to him.

**The idea: let the numbers choose.** The game has dozens of zombie moves, and their names don't say how low they go. An animation file is a list of numbers: how each bone is turned at each moment. So we added those up and got the height of the head. Standing is 0.81. The normal bite stays at 0.82. A move called "BiteLow" sounded right, but it stops at 0.44, about chest height on a kneeling person. The one zombies use to get down to a body goes to 0.14, with its hands on the floor. That is the one.

Choosing between them in the mod is short:

```lua
function Fight.biteMove(st, crawler)
    local d = st.down
    if d ~= nil and d.phase ~= "fall" and not crawler then return Fight.BITE_LOW_VAR end
    return Fight.BITE_VAR
end
```

**Why it works.** `st.down` only exists while someone is down, and `phase` says which part: falling, lying, getting up. The first check, `d ~= nil`, has to come first. If `d` were empty, asking for `d.phase` would be an error, but Lua stops reading an `and` line at the first "no".

**What went wrong.** The wandering zombie was our test's doing. Four times a second it told the zombie "this is your target". The game didn't believe it, dropped the target, and each time the zombie broke off its walk. In normal play we never do that.

**Try it.** Run the Kite test and find "it walked" in console.txt. If it says 5 tiles to cover 5, it came straight.

## 171. One scale instead of a hundred rules (v0.2.26)

**What we built.** Pressure now decides whether an armed survivor holds, makes some distance, or leaves. And many more things feed it: zombies on two sides, the dark, a wall behind them, hurt arms, a weapon about to break.

**The idea: add things up, don't write a rule for each mix.** With ten things that can be true or not, there are 1024 mixes. Nobody can write 1024 rules. So each thing only knows how to put its own weight on the scale:

```lua
local function on(amount, word)
    w = w + amount
    why[#why + 1] = word
end
if st.walled then on(Pressure.WALLED, "back to the wall") end
if st.prDark then on(Pressure.DARK, "in the dark") end
```

**Why it works.** One zombie weighs 1 and a bat carries 1.5, so it eases off. The same zombie in the dark (0.25) with a wall behind (0.5) weighs 1.75, and now it builds. No line of code says "dark and wall together are bad". It comes out of the sum. And because each one also writes its name in a list, the console can tell you *why* someone broke.

`on` is a small function written inside another one. It can change `w` and `why` directly because it lives in the same place they do. In Lua that is called a closure.

**What went wrong.** Nothing yet, and that is a warning: it has only been in our pretend world. We broke the new code on purpose in 24 ways, and five got past the checks at first. Three were shocks (hurt from behind, cornered, surprised) that we had checked the size of, but not that anyone ever reports them.

**Try it.** In `HN_Pressure.lua` find `Pressure.DARE = 2.5`. That is how brave people are before a fight. At 0 they only take on what they can surely carry.

## 172. Let time do the work (v0.2.27)

**What we built.** A bad fight leaves a survivor shaken for some game hours. Next time they start out closer to backing off, and take on fewer zombies.

**The idea: write down when, not how much is left.** The obvious way is a timer that takes a little off every second, for everybody, forever. Instead we write two numbers once, when the fight ends: how shaken, and the time.

```lua
rec.shk = { v = 18.3, at = Flee.worldMinutes() }
```

When someone needs to know, we work out what is left:

```lua
local v = s.v - (Flee.worldMinutes() - s.at) / 60 * Pressure.SHAKE_FADE * Pressure.sheds(rec)
```

**Why it works.** Nothing runs in between. It fades while they sleep, while you are far away, and across a save, because the only thing that matters is what the clock says when we look. When it gets under 1 the note is thrown away, and `rec.shk` is `nil` again.

**What to watch for.** Pressure is not allowed to fall under how shaken they are. But to go back to holding, it has to fall under 30. If being shaken could reach 30, they would be stuck, backing away forever. So it is always kept a little under that line. When you add a "never less than", check what is waiting for it to get lower.

**Try it.** `Pressure.SHAKE_FADE = 2` is points per game hour. At 1 they stay shaken twice as long.

## 173. Don't set a limit, weigh it (v0.2.28)

**What we changed.** Survivors used to take on "about six" zombies. You said there should be no maximum, only a balance: how much do I need this fight, to be safe and get what I need? So the number is gone.

**The idea: compare two sums instead of checking against a number.**

```lua
local need, cost = Pressure.need(body, rec, st, now), Pressure.cost(body, rec, st, now)
if cost > need then return false, many, "not worth it: " .. Pressure.worthText(st) end
return true, many
```

**Why it works.** A limit is an answer someone wrote down in advance. Two sums give a different answer in every situation. Twelve zombies in an open field, nothing at stake: need 5, cost 10.5, they leave. The same twelve, dying of thirst, with the water behind them: need 15, cost 10.5, they fight. Nobody wrote a rule about twelve zombies and thirst.

It only works if both sums count the same thing. Here everything is measured "in zombies": a wall behind you is worth half a zombie, dying of thirst is worth ten.

**What went wrong.** Three things.
- One survivor ran so fast that between two looks he went from 5 tiles away to 11. The code only looked 8 tiles out, saw nobody, and forgot he was making distance.
- I replaced a block of text by looking for a word that also appears in the notes at the top of the file, and the file came out doubled. The syntax check caught it.
- One function used a `local` that is written further down in the file. Lua reads from top to bottom, so up there it did not exist yet.

**Try it.** Make a survivor very thirsty, put a few zombies by the sink, and read "needs it ... against a cost of ..." in console.txt.

## 174. A note to yourself (v0.2.29)

**What we built.** A "Reload the world" button. It saves, makes the game read every mod file again, and puts you back in the same save. No restart, no main menu.

**The idea: when everything you know is about to be wiped, leave a note outside.** To read new files the game throws away all its Lua: every variable, every function, ours too. Whatever we remember is gone. But a file on disk stays. So the button writes one word, and the main menu looks for it:

```lua
function Reload.take()
    local r = getFileReader(Reload.FILE, false)
    if r == nil then return nil end
    local word = r:readLine()
    r:close()
    if word == nil or word == "" then return nil end
    Reload.leave("")
    return string.match(word, "%a+")
end
```

**Why it works, and why it is safe.** Look at the order: read the word, wipe it, and only then give it back to be acted on. If we wiped it afterwards and something broke in between, the word would still be there at the next menu, and the game would load, break and load again, forever. Wipe first and it can go wrong once at most.

`"%a+"` means "letters only". `test-game.bat` writes the word too, and Windows adds an invisible line end to it. This leaves that behind.

**What helped.** The game already had everything: when you continue a save that uses other mods, it reads all the files again. It just doesn't do so when the list of mods is the same. We only press a button it already had.

**Try it.** Change `Pressure.DARE` in a file while the game is open, press "Reload the world", and look at the number in the Pressure test.

## 175. How old is what you know? (v0.2.30)

**What we fixed.** A survivor making distance stopped "6 tiles away" and turned round. The nearest zombie was 5 tiles away.

**The idea: a number you looked up a moment ago is a memory, not a fact.** Asking the game where every zombie is costs time, so all survivors share one list, made once a second. For most things that is fine. But a zombie and a survivor can close a whole tile in a second. So for this one question, and only while someone is making distance, we ask the zombie itself:

```lua
if st.gapping then d2 = HN.dist2(x, y, zom:getX(), zom:getY()) end
```

**Why it works.** The list still does the heavy part: it says which zombies are worth asking about. Then it is two extra calls for each of those few, for the second or two that it matters. Cheap when you don't care, exact when you do.

**What went wrong.** The same mistake twice, in different clothes. The shortcut left its note in a folder where mods used to keep files. In this version of the game every mod has its own folder, so nobody ever read it. The game had said so in console.txt, in a line that began with "use ... instead". When the game bothers to tell you something is old, look it up.

**Try it.** Run the Gap test and watch "nearest now". It should be over 6 when they turn.

## 176. The slowest thing that works (v0.2.31)

**What we built.** Survivors getting away from zombies used to creep, then sprint. Now they walk, and go faster only when walking is not getting them away. They also turn twice as fast.

**The idea: measure the result, don't guess the cause.** The old rule guessed: "a zombie is following, so run". To know what pace is needed you would have to know how fast every kind of zombie is, including ones other mods add. The new rule doesn't care what the zombie is. It writes down how far away the nearest one is, waits three seconds, and looks again:

```lua
if d - st.gainD < Flee.GAIN and cur < 2 and (st.paceMin or 0) <= cur then
    st.paceMin = cur + 1
end
st.gainAt, st.gainD = now, d
```

`d` is the distance now, `st.gainD` the distance three seconds ago. If the gap has not grown by `Flee.GAIN` (0.75 tiles), `st.paceMin` goes up one: walk to run, or run to sprint. Two numbers kept on the survivor, one subtraction.

**Why it works.** A slow zombie falls behind a walk, so the walk stays. A quick one keeps up, so they run. A runner keeps up with that too, so they sprint. Nobody wrote a rule for any of the three.

**What went wrong.** Three things in the log, none of them the pace numbers. They crept because leaving at a walk always meant creeping, even with zombies already coming. The "I'm being followed" check watched the nearest zombie and started over whenever a different one became nearest, so with three in a row it never finished. And one test failed because calming down half way made them stop making room. The turning was the simplest: every body turned at the game's setting for a walking character, and the game has a faster one for a player being walked along a route.

**What helped.** Changing a number broke two old tests for a reason that had nothing to do with the number: the test body can't move, so it looked "cornered" and another rule slowed it. When a test fails after a change, print what the rule saw before deciding the rule is wrong.

**Try it.** Run the Gap test and read the new part of the answer: "on the way they walked in N look(s), ran in N, sprinted in N".

## 177. A little machine with two states (v0.2.32)

**What we built.** A survivor who is badly out of breath stops fighting, backs off ten tiles, turns and stands until their breath is back.

**The idea: write down which step you are on.** "Back off, then rest" is two steps, and the code that decides is asked fresh every second with no memory of last time. So the survivor carries one word, `st.prRest`: `"go"` while making room, `"stand"` while resting, nothing when not resting at all.

```lua
if aft2 >= Pressure.REST_TO * Pressure.REST_TO then
    st.prRest = "stand"
    return true
end
return false, Pressure.REST_TO + 0.5
```

`aft2` is the distance to the nearest zombie after them, squared. Far enough: the word changes to `"stand"` and the answer is "stand your ground". Not yet: the answer is "no, and get 10.5 tiles away".

**Why squared?** Comparing `distance * distance` with `10 * 10` gives the same answer as comparing the distance with 10, without working out a square root. The mod does this everywhere.

**Why it works.** Each second the code reads the word, looks at one number, and either keeps the word or changes it. Nothing else has to remember anything. The rest of the mod already knew how to "make room" and how to "stand", so this piece only chooses between them.

**What went wrong.** The first test said the rest ended by itself. Standing ten tiles away, the survivor stopped counting the zombie at all, because the choice only looked eight tiles out. With no zombie to think about, a clean-up rule wiped the word. The fix was to look further while resting, the same as when holding a gap.

**Try it.** Fighting page, "Winded test". Then press "Show them" and watch the breath number climb while they stand.

## 178. Borrow, measure, give back (v0.2.33)

**What we built.** The Company test: it tells you how much slower a survivor's pressure builds with you beside them. And a survivor behind a shut door now calms down fast.

**The idea: a test that changes something must put it back, even if it breaks half way.** To measure "alone" and "beside you", the test has to switch their trust in you off, then on. If the sums crashed between the two, the survivor would be left trusting you for the rest of the session.

```lua
local had = Flee.trustPlayer[rec.id]
local ok, alone, with, friends = pcall(function()
    Flee.trustPlayer[rec.id] = nil
    local a = Pressure.speed(rec, st, body, now)
    Flee.trustPlayer[rec.id] = true
    local w = Pressure.speed(rec, st, body, now)
    ...
end)
Flee.trustPlayer[rec.id] = had -- whatever they thought of you before
```

`had` remembers the old value. `pcall` runs the risky part and catches a crash instead of letting it stop everything. The line after it runs either way.

**Why it works.** The put-back is outside the part that can fail. One of our checks breaks the sums on purpose and then looks: the trust is still what it was.

**The shut door** needed no new looking at the world. The hiding code already writes down "I ran in and shut the door". Pressure just reads that note. When one part of the mod already knows a fact, ask it; don't work it out twice.

**Try it.** Turn Invisible off, stand in front of a survivor, press "Company test" on the Fighting page. Then walk 12 tiles away and press it again.

## 179. Compare it with something real (v0.2.34)

**What we changed.** A winded survivor whose rest is cut short used to try twice and stop. Now they ask what the rest was worth.

**The idea: a ratio needs no made-up limit.** "Two tries" is a number somebody picked. Instead we divide what they got by what they could have got:

```lua
function Pressure.restShare(rec, st, now)
    local secs = (now - (st.prRestT or now)) / 1000
    local quiet = Breath.perSecond(rec, st, nil, now)
    if secs <= 0 or quiet <= 0 then return 0 end
    return ((st.breath or 1) - (st.prRestB or 1)) / (quiet * secs)
end
```

The top is the breath gained since they set off (`st.prRestB` is what they had then). The bottom is what the same seconds of standing in peace would have given this person. The answer is a share: 1 means as good as a quiet rest, 0.4 means four tenths of one.

**Why it works.** The number adjusts itself. A fit survivor recovers faster, so the bottom is bigger and the same gain counts for less. A crawling zombie gives them a long stand, so the share is high and they keep doing it. Nobody had to write a rule for crawlers.

**Mind the zero.** `if secs <= 0 or quiet <= 0 then return 0 end` is there because dividing by zero gives nonsense. Check the bottom of every division.

**What went wrong.** A test said "five rests in a row" and got four. Each rest cut short adds 15 pressure, and in the test nothing ever took it off again, so the fifth one broke them. In play, pressure falls while they stand ten tiles away. The test had to do the same.

**Try it.** Run the Winded test, let the zombie reach them, and read the console line "that rest was worth N in 100 of a quiet one".

## 180. A count and a sum instead of a list (v0.2.35)

**What we built.** Survivors now size zombies up. They see how fast one really moves, learn from their own blows how much it takes, and remember a kind by its clothes. Nothing uses the number yet.

**The idea: a running average.** To know "how fast are policemen, on average?" you could keep a list of every policeman they met. That list grows for ever and has to be saved. Instead keep two numbers: how many, and the total. The average is total divided by how many.

```lua
if old == nil then
    w[i] = w[i] + 1          -- one more meeting
    old = 0
end
w[i + 1] = w[i + 1] + v - old   -- the total: take the old value out, put the new one in
```

**Why `v - old`?** They may get a better look at the same zombie later (it speeds up, it takes another blow). That is not a new meeting. So we remember what we counted for it last time (`old`), take that out of the total and put the new value in. The count only goes up the first time.

**Starting numbers are fake meetings.** A new survivor starts with "3 meetings, all slow". An old hand starts with "10 meetings" filled in from the world's settings. That is all a belief is here: meetings they never really had. The more of them, the longer real experience takes to change their mind.

**What went wrong, twice.**
- With no starting numbers, someone whose first zombie was a runner believed every zombie was a runner. One out of one is 100 percent. The three fake slow ones fixed it: one out of four.
- A pace of 2.2 came out of the sums as 2.1999999999998. `math.floor` turned that into level 1, and the console said "as fast as a person walks". Numbers with decimals are almost never exact. We now add a hair (0.05) before rounding down.

**Try it.** Press "Size-up test" on the Fighting page with Invisible on, then "Show them" and read the survivor's line about zombies in the console.

## 181. What one test teaches, the next test inherits (v0.2.36)

**What we changed.** A zombie now weighs on a survivor by what they make of it: a runner half as much again, a tough one too.

**The idea: a function can hand back two answers.** Pressure needs to know how much a zombie counts and whether it is a runner. One function gives both:

```lua
function Pressure.kind(zom, rec, st, now)
    if zom:isCrawling() then return Pressure.CRAWLER, 0 end
    if zom:isOnFloor() then return Pressure.FLOORED, 0 end
    local w, f = SizeUp.of(rec, st, zom, now)
    return w, f
end

local kind, fast = Pressure.kind(zom, rec, st, now)
```

`return a, b` sends two values; `local x, y = ...` catches them. If you only write `local x = ...`, the second is dropped, which is why old code that wanted just the weight kept working.

**What went wrong.** Two Gap test checks failed that had nothing to do with this change. The cause was three tests earlier: those tests make zombies with three times the health so the fight lasts. The survivor hit one, and, now that they learn, concluded "zombies are tough". Every later crowd weighed more, and the Gap test broke them.

**The lesson.** Once something remembers, every test that touches it leaves a mark. The fix is the borrow-and-give-back from lesson 178, with a twist: we hand them a copy to learn on and keep the real one safe.

```lua
local keep = { zk = rec.zk, zw = rec.zw, hot = rec.zkHot }
rec.zw = { keep.zw[1], keep.zw[2], keep.zw[3], keep.zw[4] }   -- a copy to scribble on
-- ... the test runs ...
rec.zk, rec.zw, rec.zkHot = keep.zk, keep.zw, keep.hot          -- the real one back
```

**Why a copy?** `rec.zw = keep.zw` would not copy anything. Both names would point at the same table, and scribbling on one scribbles on the other.

**Try it.** Press "Pressure test" and read sum 11 in the console: three ordinary zombies against the same three with a runner and a tough one.

## 182. Measure it, don't guess it (v0.2.37)

**What we built.** A "Pace test": a survivor walks, runs and sprints a stretch, and the console says how many tiles a second each was.

**Why.** The mod had guessed that a person runs at 2.2 tiles a second and sprints at 3.3. Your Size-up test then showed a runner zombie doing 3.44. Whether a survivor can outrun that depends on a number nobody had ever measured. The speed is inside the game's animation, so no file holds it. The only way to know is to watch.

**The idea: speed is distance over time, between two looks.**

```lua
if c.t0 == nil and moved >= RT.PACE_SKIP then
    c.t0, c.m0 = now, moved                                  -- first look: where and when
elseif c.t0 ~= nil and moved >= total - RT.PACE_SKIP and now > c.t0 then
    c.v[c.leg] = (moved - c.m0) * 1000 / (now - c.t0)        -- tiles, over seconds
end
```

We skip the first 2 tiles and the last 2, because setting off and stopping are slower than the pace itself.

**Why it is exact even though we only look 4 times a second.** We do not count looks. We read where they really are and what time it really is at two moments, and divide. Looking more often would not make it more accurate.

**What went wrong.** The first version checked "has it taken too long?" only after they had set off. A survivor who never moved would have left the test running for ever, and every other test would have said "a test is already running". The check now runs whether or not they have moved. Always ask: what if the thing I am waiting for never starts?

**Try it.** Put a survivor on open ground, press "Pace test", and compare their sprint with the runner's 3.44.

## 183. A ladder of early returns (v0.2.38)

**What we built.** Survivors now act on a zombie's speed. Leaving, they pick the pace that actually gets them away. Fighting, they shove a fast one to the floor first.

**The idea: answer and leave.** "Which pace gets away from a zombie this fast?" has four answers. Written as a ladder, each rung answers and leaves:

```lua
function SizeUp.paceFor(level)
    local m = SizeUp.MARGIN
    if level < 1 - m then return 0 end   -- a walk will do
    if level < 2 - m then return 1 end   -- it takes a run
    if level < 3 - m then return 2 end   -- it takes a sprint
    return 3                             -- nothing gets away
end
```

**Why it works.** `return` stops the function on the spot. So by the time Lua reaches the second line, we already know the level is not under 0.75, and nobody has to write "and it is at least 0.75". The order of the rungs does that work.

**Real numbers beat guesses.** Your Pace test said a survivor walks at 2.24 tiles a second, runs at 4.9 and sprints at 6.78. My guesses were 1.1, 2.2 and 3.3. With the guesses, a sprinter at 3.44 looked faster than a person's sprint: "you cannot get away". With the real numbers it sits between a walk and a run: "run, and you are fine". Same code, opposite advice.

**What went wrong.** An old bite test failed that had nothing to do with runners. It checked "one pain sound has played". Because the speeds changed, a survivor in an earlier test now happened to get scratched too, and the count was two. The fix: note the count before, and check it went up by one.

```lua
local pain0 = count("sound:VoiceMalePainFromScratch") + count("sound:VoiceFemalePainFromScratch")
-- ... the bite ...
-- then: the count must be pain0 + 1
```

Count what your own step added, never the total.

**Try it.** Press "Runner test" with Invisible on, once with a survivor holding a weapon and once with empty hands, and read what each did.

## 184. Blur the line, not the answer (v0.2.39)

**What you spotted.** Every choice in the fighting code was "is this number past that number". Three helpers read all of it and agreed: not one roll in any choice. So every survivor left at exactly 7 tiles, every time.

**The obvious fix, and why it is wrong.** Throw a dice: "near the line, 50 in 100 they stay". But the check runs every second. A survivor at the edge would leave, stay, leave, stay. Worse, where "yes" sticks and "no" is asked again, they would always end up at "yes".

**The idea: move the line.** Each person gets a line of their own, a little either side of the number, and it sits still for a while.

```lua
local n = math.floor((now + e.off) / Grey.PERIOD_MS)
if n ~= e.n then
    e.n = n
    e.u = Grey.OWN * e.own + (1 - Grey.OWN) * (2 * Dice.for01(rec, key, n) - 1)
end
return e.u * Grey.width(rec, key, width)
```

- `n` is "which 40 seconds are we in". It only changes every 40 seconds, so the roll inside the `if` happens that rarely. The rest of the time this is two table reads.
- `e.own` is the person's own lean, worked out once from their id. It never changes: this one always leaves early.
- `Dice.for01(rec, key, n)` is the moment: the same answer for the same person, choice and 40 seconds, however often you ask.
- `2 * roll - 1` turns a roll from 0..1 into -1..1, so it can go either side.

**Using it is one line.** Where the code said `if cost > need`, it now asks whether `need - cost` is short of their line.

**Why remember instead of re-roll.** `e` is kept in a table (`st.grey`). Asking twice gives the same answer. That is what "making up their mind" looks like in code.

**Tests still need exact numbers.** A test that says "they leave at 7 tiles" cannot pass if the line wanders. So one switch (`Grey.exact`) puts every line back on its number for the old tests, and the in-game test buttons do the same while they run.

**Try it.** Press "Their lines right now" on the Fighting page for two different survivors and compare the two lists in the console. Wait a minute and press it again.

## 185. A new argument that old callers can leave out (v0.2.40)

**What we changed.** After a blow a survivor used to step back 2.5 tiles, every time. Now they weigh it: a full step, a short step, or they hold their feet and hit again.

**The idea: `x = x or default`.** The function that finds the spot to step to needed to know how long the step is. But other code already calls it without that. In Lua a missing argument is simply `nil`, and one line fills it in:

```lua
function Fight.backSpot(body, st, zx, zy, now, skip, step, rightFirst)
    step = step or Fight.BACK_STEP
```

Old callers send six things and get the usual 2.5. The new caller sends a seventh when it wants a short step. Nobody had to be rewritten.

**Three answers from one number.** We work out how much room they want (more with a second zombie, when winded, under pressure) and take away their own line for this blow:

```lua
local over = Fight.roomWanted(rec, st, others) - Grey.once(rec, st, "fight.back", Fight.BACK_GREY, st.backAsk)
if over <= 0 then return false end                                    -- holds their feet
if over < Fight.BACK_SHORT then step = Fight.BACK_SHORT_STEP end      -- a short step
```

One subtraction, then two checks. A lot over the line: the full step. A little over: a short one. Not over: they stay.

**Why `Grey.once` here and not `Grey.line`.** Last lesson's line sits still for 40 seconds so nobody dithers. A step back is different: it is decided once per blow and done. There is nothing to dither over, so each blow gets its own moment (`st.backAsk` counts them).

**A habit is half a line.** Which side they step to uses only the person's half, which never changes. Some people are left-steppers for life.

**How the helpers were used.** Two helpers each worked in their own copy of the project, on parts that do not touch mine, and I checked and brought in their changes. Work can only be split like that when the pieces do not overlap.

**Try it.** Press "Their lines right now" and read the line that starts "after a blow at one zombie".


## 186. One name, one meaning (v0.2.41)

**What we found.** In the flight code the same name was given a value twice:

```lua
Flee.FRESH_MS = 2000   -- a zombie known this recently is not checked again
-- ... 150 lines later ...
Flee.FRESH_MS = 500    -- how fresh the shared scan must be
```

Lua does not complain. The second line simply replaces the first, for the whole file. So the first meaning had been running on 500, not 2000, for a long time.

**The trap.** It looked like a bug worth fixing: "put 2000 back and save sight checks". But everything built since was tested with 500 in force. One rule says a zombie is "in sight" if it was seen in the last 1.5 seconds. With 2000, a zombie standing in plain view would only be checked every third look, and would count as out of sight most of the time. Putting the "right" number back would have broken things that work.

**What we did.** Gave each meaning its own name, both at 500, and wrote down why. Nothing changes in play.

**The lesson.** When code that works turns out to be doing something other than its comment says, the behaviour is the truth and the comment is the bug. Check what depends on it before "fixing" it.

**A test for an order.** The new check does not test a value so much as a relationship: this number must stay smaller than that one.

```lua
Fl.FRESH_MS < Fl.LOOK_NEAR_MS and Fl.LOOK_NEAR_MS + Fl.FRESH_MS <= Fl.SEEN_MS and Fl.SEEN_MS < Fl.LOST_MS
```

If someone later changes one of the four without the others, this fails and says why.

**Try it.** Open the flight file, search for `FRESH_MS`, and read the comment above the first one.

## 187. A flag: one part leaves a note, another reads it (v0.2.42)

**What we built.** Survivors now give up on a zombie that will not die. No count of blows: each blow it survives makes the fight cost more, and they weigh that against how much they need it.

**The problem.** The part that learns "that one is tough" (sizing up) and the part that decides "is this fight worth it" (pressure) are two files. Pressure already loads sizing-up. If sizing-up loaded pressure back, each would be waiting for the other: a circle. Lua does not sort that out for you.

**The idea: a flag.** Sizing-up does not call anyone. It leaves a note on the survivor:

```lua
if k >= 1 + SizeUp.NOTABLE then st.prAgain = true end
```

Pressure, on its next look, reads the note and tears it up:

```lua
if st.stand and not st.prAgain then return true, many end
st.prAgain = nil
```

- First line: standing and no note: carry on, nothing to think about.
- Second line: the note is cleared, so one blow means one second look, not one every second for ever.

**Why it works.** `st` is a table both files already hold. Neither needs to know the other exists; they only agree on one name. The cost is one compare.

**Mind who clears it.** A flag that is set but never cleared is "always on". A flag cleared by the wrong part is lost. Pick one reader and let only that reader clear it.

**The weighing, not a cap.** There is no "give up after 15 blows". The cost grows by 2 for each ordinary zombie's worth the thing has soaked up. A nervous person gives up at about two and a half times; a hard one at nearly four; someone cornered keeps swinging because they have no choice.

**Try it.** Press "Tough test" and read the answer: how many blows, and how many times what puts most down it had taken when they walked away.

## 188. Aim at where it will be (v0.2.43)

**What you saw.** In the Runner test the zombie ran straight into her before she did anything. It looked like a glitch.

**What the console said.** Her shove started on the very frame the runner began to bite, half a tile away. Nothing was broken. She was simply late, every time, by design: a blow only started once the zombie was already in reach.

**Why that is too late.** A shove takes 0.6 seconds to land. A runner does 3.6 tiles a second. In 0.6 seconds that is over two tiles. So the right moment to start is when it is still two tiles away.

**The idea: distance = speed x time.** She looks four times a second. Two looks give a speed:

```lua
local c = (st.clD - d) * 1000 / (now - st.clAt)   -- tiles closer, per second
```

`st.clD` is how far it was at the last look, `d` is now, and the bottom is the time between in milliseconds (the `* 1000` turns that into seconds). Then: where will it be when my blow lands?

```lua
local d = st.clD - closing * ms / 1000
if d * d <= reach2 then best, bestD, led = nearZ, d * d, st.clD - d end
```

If that spot is inside her reach, she swings now.

**Two guards.**
- Slower than 1 tile a second (any shambler): ignore it. The old timing was fine, and nothing changes for them.
- Faster than 8: that is no zombie, that is the list of positions catching up. Ignore that too.

**She can miss.** At the moment the blow lands, reach is measured for real. If the zombie stopped short, the blow meets nothing. A prediction is allowed to be wrong; a hit is not allowed to be faked.

**Try it.** Run the Runner test again and watch whether the shove now meets the runner as it arrives.

## 189. Measure the thing you are timing (v0.2.44)

**What went wrong.** Yesterday's fix started the blow early so it would land as a runner arrived. In your test it made things worse: the shove swung at air, and the runner bit her from behind.

**Why.** I used the number 0.6 seconds for "how long a shove takes to land". That number was in the code, but it is only a safety net: "if the animation never says it hit, count it as hit after 0.6 s". The real shove lands much sooner. Your console told me, in frame numbers:

```
f:6331  Brandi Kohl shoves a zombie
f:6350  Brandi Kohl's shove meets nothing
```

Nineteen frames. About a third of a second, not 0.6. So she was leading by twice as much as she should.

**The fix has two parts.**

1. Use the real time, and keep it real. Every blow that lands by its own animation nudges the number:

```lua
Fight.leadMs[kind] = Fight.leadMs[kind] * 0.7 + ms * 0.3
```

Seven tenths of what we believed, three tenths of what just happened. One odd blow cannot throw it off, and a change in the game's animations is picked up by itself.

2. Look often enough. She looks four times a second. A runner moves nearly a tile between two looks, so "start at the right look" could be most of a tile wrong. Now, when the right moment is less than a third of a second away, she is "set", and for that short time the distance is read every frame.

**When is every frame allowed?** The rule here is: nothing runs every frame unless it truly must. This must, and it is fenced in: one survivor, one zombie, a third of a second, then it stops by itself.

**The lesson.** A number already sitting in the code is not a measurement. Before timing something, find out how long it really takes. The console's frame numbers were enough.

**Try it.** Run the Runner test and compare the frame numbers of "shoves a zombie" and the line after it.

## 190. Waiting for the game to catch up (v0.2.46)

**What we built.** The Kind test: a survivor sees a runner in a hazard suit, and the test checks whether the next zombie in a hazard suit is treated as dangerous on sight.

**The catch.** We ask the game to dress a zombie: `z:dressInNamedOutfit("HazardSuit")`. Reading the game's own code showed that if that outfit's clothes are not loaded yet, the game makes a note and dresses the zombie a little later. So straight after the call, "what are you wearing?" may still answer "nothing".

**The idea: ask again, but not for ever.**

```lua
local dressed = z:getOutfitName()
if dressed ~= RT.KIND_OUTFIT then
    if t >= RT.KIND_DRESS_S then
        kindEnd(c, "KIND TEST NOT RUN: the game did not dress the runner as " .. RT.KIND_OUTFIT .. " ...")
        return
    end
    RT.after(0.25, kindStep)   -- look again in a quarter of a second
    return
end
```

Each look, the test asks. Not dressed yet and under 3 seconds: come back in a quarter of a second. Not dressed after 3 seconds: stop and say so plainly.

**Why "NOT RUN" and not "FAIL".** The survivor did nothing wrong; the test could not set its scene. A test has three honest answers: it worked, it did not work, or I could not tell. Mixing the last two sends you hunting for a bug that is not there.

**Why not just wait 3 seconds every time?** Because it is nearly always ready at once. Asking again costs nothing and the test goes on the moment the game is ready.

**Try it.** Press "Kind test" on open ground with Invisible on, and read the two "counts" numbers in the answer.

## 191. Two clocks (v0.2.47)

**What happened.** Your Kite test failed with "ran instead of holding". The console showed she had done everything right: four blows, three steps back, always facing the zombie.

**The clue.** The test prints its own tally: "it walked 5.8 tiles ... and was on them after 15 s", with 7 looks counted. The test is supposed to look 4 times a second. Seven looks in 15 seconds is one every two seconds.

**The cause: two clocks.** The mod keeps its own clock that follows the game: faster on fast-forward, stopped in a pause.

```lua
function HN.now()
    return getTimestampMs() + HN.offset
end
```

`getTimestampMs()` is the real clock on your wall. `HN.offset` is how far game time has run ahead of it. Everything a survivor does uses `HN.now()`. But the test's timer used the bare real clock:

```lua
timers[timerCount] = { at = getTimestampMs() + seconds * 1000, fn = fn }
```

At normal speed the two agree and nobody notices. On fast-forward the survivor lives several seconds for each quarter second of the test's clock. The test was looking through a keyhole once every two seconds and missed her standing still between steps, which was the one thing it needed to see.

**The fix** is one word in two places: `HN.now()` in place of `getTimestampMs()`.

**The lesson.** When two parts of a program each keep time, make sure it is the same time. And when a result looks wrong, read the numbers the test itself prints before blaming the thing under test.

**A second lesson, about me.** Two builds ago I read "19 frames" off your console and called it a third of a second. I do not know your frame rate or game speed in that run, so that was a guess dressed as a measurement. Frames are frames.

**Try it.** Run the Kite test at normal speed and again on fast-forward. Both should now give the same answer.

## 192. Try, and have a second way ready (v0.2.48)

**What we built.** The first step of people against people: a button that has a survivor swing at you, to find out whether the game will accept a survivor as the one who hit you.

**Why a proof first.** Everything later (fighting back, hostile ones) rests on one call to the game. Reading the game's code says it should work. No other mod does it this way. So before building anything on it, we ask the game.

**The idea: `pcall`.** Some game calls can blow up. `pcall` runs a function and, instead of crashing, tells you whether it worked:

```lua
local ok, err = pcall(function() p:Hit(item, body, dmg, false, 1) end)
if not ok then
    local ok2, err2 = pcall(function()
        p:getBodyDamage():DamageFromWeapon(item, -1)
        p:setHitReaction("HitReaction")
    end)
    ...
end
```

- `ok` is true if it ran, false if it threw. `err` is the game's complaint.
- If the full hit fails, we try the smaller thing two other mods use: just the wound roll, and a flinch set by hand.
- If that fails too, we keep both complaints and report them.

**Why keep the error text.** "It did not work" is useless tomorrow. The exact words of the error are what lets the next fix be made without another test.

**Before and after.** To say what the game did to you, the test writes down all 17 body parts before the blow and compares after. It does not trust what it meant to do; it looks at what happened.

**Three rules came from reading, not guessing.** The game's code showed three ways this call goes wrong with a survivor's body, and each became one line: never pass "ignore damage", never leave the body's reaction set to "Bite", and tell the game yourself when the blow came from behind.

**Try it.** God mode off, stand in front of a survivor, press "Hit-me test". Then heal yourself from the debug menu.

## 193. A rule per thing: an exceptions table, then words in the name (v0.2.49)

**What we built.** A baseball bat no longer cuts you. Each blunt weapon now has its own answer for "does this break the skin?", and survivors' weapons make their own swing and hit sounds.

**The problem.** The game has one rule for every blunt weapon: a cut 1 time in 4, otherwise a scratch. A bat, a crowbar and a bat full of nails all get the same roll. There are 190 blunt weapons, and other mods add more.

**The idea: look-up first, pattern second, a safe default last.**

```lua
Health.SKIN_CHANCE = { smooth = 0, slight = 0.2, edged = 0.35, spiked = 0.8 }

function Health.bluntKind(typeName)
    local k = Health.SKIN[typeName]          -- 1. named one by one
    if k ~= nil then return k end
    local low = string.lower(typeName)
    for i = 1, #Health.SKIN_WORDS do         -- 2. a word in the name
        local w = Health.SKIN_WORDS[i]
        if string.find(low, w[1], 1, true) ~= nil then return w[2] end
    end
    return "smooth"                          -- 3. unknown: a bruise
end
```

- Most weapons say what they are in their name: `BaseballBat_Nails`, `Broom_BarbedWire`, `Plank_Broken`. One word rule covers dozens of items, and a mod's `Something_Nails` too.
- A few names lie. `RailroadSpikePuller` has "spike" in it but is a claw. Those go in the exceptions table, which is checked first.
- The fourth argument `true` in `string.find` means "plain text": without it, characters like `_` and `.` could be read as pattern symbols.
- The list is ordered: "nails" is checked before "_broken", so a broken bat with nails counts as spiked.

**Not yes or no.** The answer is a chance, not a switch: a crowbar breaks the skin about 1 time in 3, nails 4 in 5. One number per kind, in one table, so it is easy to tune.

**Undoing instead of replacing.** We still let the game do its whole hit on you (the hurt, the pain, the flinch, your clothes). Then, if the skin should have held, we take off the cut it added. To know what it added, we write down every part before the blow and compare after, the same trick as lesson 192.

**What went wrong.** Clearing a cut also stops that part's bleeding, even bleeding from an older wound. A test with an old bleeding wound on the same arm caught it, so the old bleeding is put back.

**The sounds.** There were none: the game plays a weapon's sounds for "the attacker", and a survivor's body is never that to the game. Two lines fixed it, asking the weapon itself for its sound names, so every weapon sounds like itself with no list to keep.

**Try it.** In `HN_Health.lua`, find `Health.SKIN` and add `BaseballBat = "spiked",`. Run the Hit-me test a few times: the bat cuts again. Take the line out after.

## 194. "Not set" is not "false" (v0.2.50)

**What we built.** You now flinch when a survivor hits you. Before, the wound landed and your character stood there.

**The bug.** The game starts your flinch only if two things hold: "a flinch is waiting" and "the switch `hitpvp` is false". We never touched `hitpvp`. It had never been set at all, and to the game an unset switch is neither true nor false, so the check "is it false?" failed.

**The same trap in Lua.** A variable that was never set is `nil`, and `nil` is not `false`:

```lua
local t = {}
print(t.hitpvp == false)   -- false!  it is nil, not false
print(not t.hitpvp)        -- true    "not" treats nil and false alike
```

So `x == false` and `not x` are different questions. The game was asking the first kind.

**The fix is one line**, copied from what the game itself does when a zombie attacks you:

```lua
HN.tryOnce("fight.hitpvp", function() p:setVariable("hitpvp", false) end)
```

**Why the test missed it.** The test asked the game "is a flinch set?" and got yes. But set is not played. Now it waits a quarter of a second and asks a different question: "what is the player doing right now?" If the answer is not a flinch or a fall, it fails and prints what you were doing.

**The habit.** Test what the player would see, not what the code asked for. Lessons 192 and 193 did this for wounds (compare before and after); this one does it for animation.

**Try it.** In the Lua console in game: `print(getPlayer():getCurrentActionContextStateName())`. Stand still, walk, aim, and watch the name change.

## 195. Getting in before the game does (v0.2.51)

**What we built.** When you hit a survivor, the mod now handles all of it. Before, the game also did its own zombie things to the body underneath: a zombie stagger, making you its target, and 1 time in 30 turning it into a crawler.

**The idea: an event is a moment you are let in.** The game runs its hit like a list of steps. Part way down the list it calls out "a weapon just hit someone" and runs any Lua that asked to hear it. Then it carries on. Whatever we change during that call, the rest of the list sees.

```lua
Events.OnWeaponHitCharacter.Add(function(wielder, target, weapon, damage)
    HN.tryOnce("rt.weaponHit", RT.onWeaponHit, wielder, target, weapon, damage)
end)

-- inside RT.onWeaponHit, once we know the target is one of ours:
HN.tryOnce("rt.avoidHit", function() target:setAvoidDamage(true) end)
```

The very next thing the game does after the event is look at that flag. If it is set, the game stops its own hit there and clears the flag. We found that by reading the game's code, not by trying things.

**Order matters.** The flag is set before anything else we do, even before working out the wound. If something later in our code throws, the game's part is still stopped.

**Their reaction is now ours.** A flinch, with a pause of a little over a second before they can flinch again, so a fast run of hits cannot freeze them. Your critical hit knocks them down.

**Testing a 1 in 30.** A bug that shows once in thirty hits hides from a single test hit. So the test hits thirty extra times with a switch (`RT.struckDry`) that says "only stop the game, do not wound them". If the stop ever fails, the game's own marks show: the body is after you.

**What went wrong.** The first version of the test checked "is the body after you?" half a second later, and missed it, because our own upkeep had already cleared it. Now it asks straight after the blows as well.

**Try it.** Press "Struck test" on the People page with a survivor nearby. Then hit one yourself a few times and watch that they flinch but never lurch like a zombie.

## 196. A test can only catch what it copies (v0.2.52)

**What we built.** A survivor you hit with a weapon no longer plays a zombie's hit reaction.

**What happened.** The Struck test said PASS, and then you hit a survivor yourself and saw zombie animations. Both were true. The test called the game's hit directly. Your real swing does one more thing first: while it works out the damage, it decides how a zombie should react ("HeadLeft", "Uppercut") and puts that on the body. Our stop came after that, so the reaction stayed.

**The fix: clean up inside the same moment.**

```lua
HN.tryOnce("rt.clearHit", function()
    local r = target:getHitReaction()
    if r ~= nil and r ~= "" then took = tostring(r) elseif target:isStaggerBack() then took = "a stagger" end
    target:setHitReaction("")
    target:setStaggerBack(false)
end)
```

We read what was there before wiping it, and print it. That line in the console is evidence: it tells us the game really had put something on them, and what.

**Making the test honest.** The test now does what the real swing does before each blow (it puts "HeadLeft" and a stagger on the body), then checks they are gone after. A test is a copy of the real thing; when the real thing turns out to have a step the copy lacks, add the step.

**One exception, on purpose.** A shove keeps the game's stagger, because we already have a human stagger animation that plays there.

**Try it.** Hit a survivor a few times, then search console.txt for "zombie reaction was taken off". The word after the colon is what the game wanted them to do.

## 197. Read the log before trusting the fix (v0.2.53)

**What we built.** A survivor's flinch now matches what they are holding, and eases back to standing instead of snapping.

**First, the last fix was wrong.** v0.2.52 cleared a "zombie reaction" the game was supposed to be leaving on the body. That version also printed a line whenever it found one. After your hits there were no such lines. So the game was not leaving anything: it only does that for guns. The line we added to the console is what told us, within a minute, that the guess had missed.

**The habit.** When a fix is a guess, make it report whether the thing it fixes was really there. If it never reports, the cause is somewhere else.

**The real answer was plainer.** What you saw was our own flinch: one clip, always the same, played on someone holding a bat as if their hands were empty, with no easing at the end.

**An animation rule is a small list of conditions.**

```xml
<m_AnimName>Bob_HitReact2H_01</m_AnimName>
<m_BlendOutTime>0.20</m_BlendOutTime>
<m_ConditionPriority>42</m_ConditionPriority>
<m_Conditions> HumanNature = true </m_Conditions>
<m_Conditions> HNHit = true </m_Conditions>
<m_Conditions> HNHold = 2handed </m_Conditions>
```

The game plays the rule whose conditions all hold, and when several do, the one with the highest priority. Lua only sets the variables:

```lua
body:setVariable("HNHold", hold)
```

- `BlendOutTime` is the easing: 0.2 seconds to melt back into standing. Ours had none.
- Priority 42 beats the plain flinch at 40, so holding a bat picks the two-handed clip.

**The limit.** The game has one human flinch per kind of held weapon. It has nothing for "hit in the head" against "hit in the leg". No rule can pick a clip that does not exist.

**Try it.** In `HN_HumanHit.xml`, change `0.20` to `1.00` and hit a survivor: the return to standing becomes slow and floaty. Put it back after.

## 198. Remembering without a clock running (v0.2.54)

**What we built.** A survivor you hit now holds it against you. Anyone who saw you do it holds a share. With a zombie right there it is let go as an accident. It fades over about two weeks.

**The idea: store two numbers, work out the rest when asked.** It is tempting to make a grudge "tick down" every minute for every person. That is work all day for something nobody is looking at. Instead we store how strong it was and when:

```lua
rec.gr[who] = { h = strength, at = thatMoment, ... }

function Grudge.level(rec, who, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or (g.h or 0) <= 0 then return 0 end
    local keep = floorOf(g.h)
    local f = 1 - (now - g.at) / spanOf(g.h)
    if f < 0 then f = 0 end
    return keep + (g.h - keep) * f
end
```

- `f` goes from 1 (just happened) to 0 (time is up). That is the fading.
- `spanOf` makes a worse grudge last longer.
- `keep` is the part of a really bad one that never goes.
- Ask a year later and the answer is still right, and it cost nothing in between.

**A table inside a table.** `rec.gr` is a table whose keys are names (`rec.gr["Joe"]`), each holding its own small table. Because it sits on the record, it is saved with the person.

**Adding to an old grudge.** We first ask what is left of the old one, then add the new harm to that, and restart the clock. So two small hits a week apart are not the same as two in a row.

**Who saw it.** We already knew, for every survivor, whether they see you right now. So a witness is simply "anyone who sees you at the moment of the blow, and is awake". No new looking was needed.

**A trap we fell into.** A helper used a variable that is created further down the file. In Lua a `local` only exists below the line that makes it; above that line the name means a different, empty thing. The fix was to use a field on a table that already existed (`RT.noTrace`).

**Also new: asking the game what it is doing.** You reported zombie moves on a push, and reading the game's code did not find them. So for 2.5 seconds after your hit, the console now prints a line each time their body changes state. The next push will name the culprit.

**Try it.** Hit a survivor, press "Show them", and read the line that starts "Holds it against you". Then do it with a zombie next to them.

## 199. Let the log find it (v0.2.55)

**What we built.** A push sends a survivor back a step again, and a heavy weapon can rock them back.

**How it was found.** Two guesses in a row had been wrong. So last time we added a "hit trace": a few lines in the console saying what the body does after each hit. Your next push printed:

```
HIT TRACE Nellie Rosado: a push of yours. Before: idle / ZombieIdleState
HIT TRACE Nellie Rosado +191 ms: idle / ZombieIdleState; our flinch
```

No zombie state anywhere. She only flinched on the spot. That turned the question round: not "what wrong thing is playing?" but "what right thing is missing?". The answer: the stagger used to come from the game, from inside the very part of the hit we switched off two versions ago.

**The fix: do the game's steps ourselves.**

```lua
body:getHitDir():set(dx / d, dy / d)   -- which way: away from you
body:setHitForce(force)                -- how far
body:setPlayerAttackPosition(behind and "BEHIND" or "FRONT")
body:setStaggerBack(true)              -- go
```

`dx / d, dy / d` is a direction of length 1: the gap between you and them, divided by its own length. That is how you say "that way" without saying "how far".

**Using the game's own numbers.** Every weapon already has a push-back number. We use it twice: as the chance of rocking them back, and as how far. A knife (0.01) never does; a bat (0.5) half the time; a sledgehammer (1) always.

```lua
if back and push > 0 and ZombRand(100) < push * 100 then
```

`ZombRand(100)` gives 0 to 99. It is below 50 half the time: that is a 50 in 100 chance.

**The lesson.** When you take over something from the game, list everything it was doing for you, not only the parts you disliked.

**Try it.** Push a survivor, then search console.txt for "HIT TRACE". You should now see "staggerback" in the lines.

## 200. One number, two jobs (v0.2.56)

**What we built.** A push now depends on who is stronger. Against someone your own strength, half the time they give a half step and half the time they stand their ground. Against someone much weaker they go back every time, the whole way.

**The idea: turn a difference into a number between 0 and 1.**

```lua
function Bump.pushForce(rec, st, strength)
    local theirs = Skills.level(rec, "Strength") or 5
    local f = Bump.PUSH_EVEN + ((strength or 5) - theirs) * Bump.PUSH_STEP
    if f < Bump.PUSH_MIN then f = Bump.PUSH_MIN end
    if f > 1 then f = 1 end
    return f
end
```

- Start in the middle (0.5) when you are equal.
- Add 0.1 for each level you have over them; take 0.1 off for each they have over you.
- Keep it inside sensible ends. This is called clamping.

**Two jobs.** The same number is the chance and the distance:

```lua
if ZombRand(100) < force * 100 then   -- the chance
    Bump.stagger(..., force, ...)     -- how far
```

A weak push is both less likely to move them and moves them less. One number to tune, and the two can never disagree.

**`or 5`.** `strength or 5` means "use strength, but if it is missing use 5". It keeps the sum working when a value could not be read.

**Why a function of its own.** Later, being hurt, tired or braced should change this. All of that will go inside `Bump.pushForce`, and nothing that calls it has to change.

**Try it.** Push the same survivor ten times and read the console: each line says the odds, like "(50 in 100)". Raise your Strength in the debug menu and push again.

## 201. Find the knob the game really uses (v0.2.57)

**What we built.** A hammer tap no longer throws a survivor across the room, and a push between equals always moves them a step.

**What the log said.** Your two pushes both printed "stands their ground (50 in 100)": a coin toss, lost twice, so only a flinch. The hammer blows each staggered for two full seconds.

**The wrong knob.** We had been passing the game a "force" and expecting a harder push to go further. Reading the game's stagger code showed force is used for one thing only: how long the stagger lasts. The body moves by the animation's own steps for as long as that timer runs. And an older fix of ours was overwriting that timer with the full length of the clip, every time. So every stagger was the whole three tiles.

**The right knob: the timer.**

```lua
function Bump.staggerUnits(force)
    local f = force or 0.5
    if f < 0 then f = 0 end
    if f > 1 then f = 1 end
    return Bump.STEP_UNITS + Bump.FAR_UNITS * f   -- 10 to 40, of a 58-unit move
end
```

A straight line from "least" to "most": start at 10, add up to 30 more as the force goes from 0 to 1. This pattern (a base plus a share of a range) turns any 0-to-1 number into any other range.

**The second change.** A 50 in 100 chance sounded fair but felt wrong: pushing your equal and seeing nothing happen. Now the chance only matters when they are stronger than you.

**The lesson.** A number being passed to the game does not mean the game uses it the way its name suggests. Read what it does with it.

**Try it.** In `HN_Bump.lua` change `Bump.FAR_UNITS = 30` to `48` and push someone much weaker: they go the whole way again. Put it back after.

## 202. Adding a second thing to weigh (v0.2.58)

**What we built.** Fitness now counts in a push as well as Strength, at half the weight.

**Because the sum lives in one function, this was one line.**

```lua
local f = Bump.PUSH_EVEN
    + ((strength or 5) - theirs) * Bump.PUSH_STEP
    + ((fitness or 5) - theirFit) * Bump.PUSH_FIT_STEP
```

Each thing being weighed is one more `+ (yours - theirs) * weight`. The weight says how much that thing matters: Strength 0.1 a level, Fitness 0.05. Nothing that calls `Bump.pushForce` had to know.

**Weights as names, not bare numbers.** `Bump.PUSH_FIT_STEP = 0.05` sits at the top with a comment. To make Fitness count as much as Strength, change that one number.

**Try it.** Set `Bump.PUSH_FIT_STEP = 0.1` and push someone with the same Strength as you but less Fitness. The console line shows the new odds.

## 203. A choice as a sum with reasons (v0.2.59)

**What we built.** A survivor you strike now decides: get away from you, or turn on you. And they can say why.

**The idea: every reason is a number, and the numbers are added.** Things that push towards fighting are positive, things that push towards running are negative:

```lua
add((inp.temper - 50) * Defend.TEMPER, "a hot temper (...)", "a mild temper (...)")
add((inp.nerve - 50) * Defend.NERVE, "steady nerve (...)", "little nerve (...)")
...
local score = 0
for i = 1, #parts do score = score + parts[i].v end
```

Above the line they fight; below it they go. Nothing is a hard rule: a timid person with a far better weapon may still fight, and a hot-head who is badly hurt may still run.

**Keeping the words with the numbers.** Each part is stored with its value and two phrases, one for each direction. To explain the choice we pick the two parts that pulled hardest the way it went:

```lua
if a == nil or v > a.v then b = a; a = { v = v, w = words } ...
```

That is "keep the biggest two while walking a list once". It is why the console can say "gets away from you: empty hands, hurt worse than you" without a separate table of excuses.

**Reading everything in one place.** `Defend.read` gathers every input into one plain table. The test swaps a few of those numbers ("make them weak", "make them strong") and the real sum runs unchanged. A test that replaces the inputs tests the real thing; a test that replaces the sum tests nothing.

**The blurred line.** The line is not exactly 0 for everyone: each person's sits a little either side (lesson on HN_Grey). Two people in the same spot need not choose alike, and inside the blur the console adds "a close call".

**What went wrong.** In my test rig the "find a free spot" search never found one, because the rig's dice always rolled the highest number, which lands on a corner the search rejects. Real dice would be fine, but it showed there was no second try, so the search now widens once before giving up.

**Try it.** Press "Self-defence test" on the People page, then read the two reasons in the answer. Then hit a survivor yourself and press "Show them".

## 204. A fight as a short list of questions, asked again each second (v0.2.60)

**What we built.** A survivor who turned on you now comes at you, swings when in reach, and stops when you back off or go down.

**The idea: no plan is kept, only the next move.** Once a second the same questions are asked, in order, and the first "yes" decides what they do:

```lua
if g == nil or not Grudge.holds(rec, who) then standDown(...) return end   -- still angry?
if down then standDown(body, rec, st, "you are down") return end           -- are you down?
... have you backed off for 3 seconds? ...
if st.swinging then return end                                             -- mid-swing: wait
if d2 <= reach * reach then ... swing ... return end                       -- in reach?
... otherwise walk to where they see you ...
```

Because nothing is remembered from one look to the next except a couple of numbers, the fight cannot get stuck in a stale plan: if you move, the next look sees it.

**"For three seconds" without a timer running.** We store the moment you were first seen far off, and compare:

```lua
if far then
    if f.farAt == nil then f.farAt = now end
    if now - f.farAt >= Defend.BACK_MS then standDown(...) end
else
    f.farAt = nil      -- you came back: the count starts over
end
```

One number and a subtraction. This "remember when it started" pattern is how to say "for at least this long" anywhere.

**Comparing distances without a square root.** `d2 <= reach * reach` compares the squared distance with the squared reach. Same answer, and square roots are the slow part.

**Reusing what was proven.** The swing itself is the same call the Hit-me test proved days ago. This step only decides when to call it.

**A gap the checks found.** One of my deliberate breakages ("skip the rest between swings") was not caught by any test. The code was right, but nothing proved it, so a test was added that makes them rest and checks no swing happens.

**Try it.** Press "Duel test" on the People page and stand still. Then, in real play, hit an armed survivor and walk six tiles away: they should stop.

## 205. Borrow the game's rule, change one thing, say which (v0.2.61)

**What we built.** A push can now put a survivor on the floor.

**Start from the game's own numbers.** The game already has a rule for one person shoving another: 20 in 100, more if you are strong, less if you are out of breath, carrying too much or panicking, a little more from behind. We read it out of the game's code and wrote the same sum:

```lua
local c = Bump.SHOVE_DOWN
    + 2 * ((strength or 5) - (Skills.level(rec, "Strength") or 5))
    + 1 * ((fitness or 5) - (Skills.level(rec, "Fitness") or 5))
    - 5 * (moods.endurance or 0) - 5 * (moods.load or 0) - 1.3 * (moods.panic or 0)
if behind then c = c + 5 end
```

**The one change.** The game counts only the pusher's Strength. You asked for pushes to depend on the difference, and for Fitness to count, so here it is yours minus theirs. Between equals the answer is still the game's plain 20. The comment above the function says exactly what was changed and why, so nobody later mistakes it for the game's rule.

**Reading something that might not be there.** A moodle level can fail to read. Each read is wrapped on its own, so one failing does not lose the others:

```lua
pcall(function() m.endurance = p:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) end)
pcall(function() m.load = p:getMoodles():getMoodleLevel(MoodleType.HEAVY_LOAD) end)
```

**A test that fixes the dice.** A 20 in 100 event cannot be tested by trying once. The test replaces the chance with 0, then with 100, shoves each time, and puts the real function back. It also tells you your real odds on that person.

**Try it.** Press "Shove-over test" on the People page and read "Your real chance on them". Then get out of breath and press it again.

## 206. Hooking onto a check that already runs (v0.2.62)

**What we built.** A survivor lying under you can now throw you off, if they are strong and healthy enough. A weak or badly hurt one stays pinned.

**No new watching was needed.** The mod already noticed, about twice a second, when you stand on someone who is down (an old check left in from hunting a jitter). The new feature is one call added inside that check:

```lua
if dst ~= nil and dst.down ~= nil then
    ...
    local prec = Store.get(list.ids[i])
    if prec ~= nil and HN.Bump ~= nil then HN.tryOnce("block.pin", HN.Bump.stoodOn, p, body, prec, dst, HN.now()) end
end
```

Before adding something that runs often, look for something that already runs at that moment. It costs nothing extra.

**"Once every two seconds" inside something called twice a second.**

```lua
if d.pinAt ~= nil and now - d.pinAt < Bump.PIN_TRY_MS then return false end
d.pinAt = now
```

Remember when you last did it, and leave early if that was too recent. The caller can call as often as it likes.

**Multiplying by a share.** Their strength counts for less when they are hurt:

```lua
local theirs = (strength + fitness / 2) * Health.overall(rec) / 100
```

Health 100 keeps all of it, health 40 keeps 40 hundredths. Multiplying by a number between 0 and 1 is the simple way to say "this much of it".

**A roll that can be handed in.** `Bump.stoodOn(p, body, rec, st, now, roll)` uses the game's dice unless a `roll` function is given. Tests hand in `function() return 0 end` to make the outcome certain, with no global dice to put back afterwards.

**Try it.** Knock a survivor down, stand on them, and read the console: "is pinned under you, and struggles (N in 100 a try)". Lower your Strength in the debug menu and try again.

## 207. The same answer every time, without saving it (v0.2.63)

**What we built.** Survivors can shove you. And about 1 in 10 is hostile by nature: armed and seeing you near, they warn you off, then come at you.

**The problem.** "Is this person hostile?" must be random across people but never change for one person. Rolling the game's dice each time would give a different answer each time. Saving the answer works, but then it is frozen even if their temper changes later.

**The idea: dice made from their name.** `HN_Dice` turns a piece of text into a number between 0 and 1, always the same number for the same text:

```lua
function Defend.hostile(rec)
    local t, k = Traits.personality(rec, "temper"), Traits.personality(rec, "kindness")
    local share = Defend.HOSTILE * clamp(1 + (t - k) / 50, 0, 3)
    return Dice.for01(rec, "hostile", 0) < share
end
```

- `Dice.for01(rec, "hostile", 0)` is this person's own fixed roll for the question "hostile".
- `share` is the bar that roll has to get under: 0.10 for an average person, up to three times that for the hot and unkind, nothing for the mild and kind.
- The roll never changes; the bar moves with who they are. So nothing is saved, and it still follows their nature.

**Testing "about 1 in 10".** You cannot test a chance on one person. The test makes 2000 people on paper and counts: between 140 and 260 must be hostile, far more among the hot and unkind, none among the mild and kind.

**A warning is a small state of its own.** Not hostile, warning, coming at you: three stages, each with one way forward and one way out. The warning stores only when it began; "five seconds later" is a subtraction, as in lesson 204.

**Reuse.** The shove at you uses the stagger proven by the Pinned test and the knock-down proven by the Hit-me test. The hostile fight is the Duel fight with two rules changed. Almost nothing here was new machinery.

**Try it.** Press "Hostile test" on the People page and stand still. Then press "Show them" on a few survivors and look for "Hostile by nature".

## 208. A test has to live with what the thing it tests does (v0.2.64)

**What we fixed.** The Shove-me test gave up half way. The first shove worked: it staggered you back. That put you out of arm's reach, so the second shove had nobody to shove, and the test said NOT RUN.

**The mistake.** The test was written as if you would still be standing where you started. But the very thing it tests moves you. A test's later steps must start from where the earlier steps really leave things.

**The fix.** Before the second shove the survivor is told to walk up to you, once a second until in reach:

```lua
if d2 > Fight.REACH * Fight.REACH then
    if c.walkAt == nil or HN.now() - c.walkAt >= 1000 then
        c.walkAt = HN.now()
        Walk.go(body, rec, st, math.floor(p:getX()), math.floor(p:getY()), ...)
    end
else
    ... stop walking, then shove ...
end
```

**Not every "no" is a failure.** The shove can also be refused because they are not free yet (still finishing a move). That used to end the test. Now only a real reason ends it; "not free to" just means try again at the next look.

**In my own test rig** the fake player never moved, which is why this passed there. The rig now moves you out of reach after the first shove, so the same mistake cannot come back unnoticed.

**Try it.** Press "Shove-me test" again and watch them step towards you for the second shove.

## 209. Run the costly thing only for the few who need it (v0.2.65)

**What we built.** A survivor fighting you now reacts four times a second instead of once, may step back between blows, and breaks off by themselves when badly hurt.

**The worry.** Four looks a second for every survivor would be a lot of work for nothing: almost nobody is fighting you at any moment.

**The idea: one cheap question first.**

```lua
-- in the job that already runs four times a second per survivor:
if st.foe ~= nil then HN.tryOnce("defend.fightStep", Defend.fightStep, body, rec, st, now) end
```

`st.foe ~= nil` is a single look at one field. For everyone who has not turned on you, that is all that happens. The real work runs only for the one or two who have. This is how a mod stays light on a weak PC: not by doing things slowly, but by asking "does this even apply?" before doing anything.

**"Since they last weighed it."** To notice that someone has become badly hurt without checking a list of wounds, we keep one number, their health at the last weighing, and compare:

```lua
if f.hpAsk == nil then f.hpAsk = hp end
if f.hpAsk - hp >= Defend.HURT_ASK then
    f.hpAsk = hp
    ... weigh it again ...
end
```

Moving the mark each time means they are asked again only when it falls another ten points, not on every look.

**Once per blow.** A step back should be considered once after each blow, not four times a second. The time their rest ends is different for every blow, so it works as that blow's name:

```lua
if f.backTried ~= st.fightRestAt then
    f.backTried = st.fightRestAt
    ...
end
```

**What went wrong in my own checks.** I assumed "every body part at 95" meant "health 95". It does not: the total is worked out differently. The check now reads the real total and sets the mark from that, instead of guessing the sum.

**Try it.** Press "Duel test" on the People page and watch for the step back after their first blow.

## 210. Scoring a handful of choices (v0.2.66)

**What we built.** A survivor getting away from you now makes for a corner or a doorway instead of running in a straight line, shuts doors behind them, and stops once they are out of your sight.

**The idea: give every option a score, take the highest.**

```lua
local best, bestScore = nil, nil
for i = 1, #TURNS do
    ... find a free spot that way ...
    local score = c * Defend.AWAY_W                    -- how nearly "away from you"
    if seen == 2 then score = score + Defend.HID_W end -- a wall hides them from you there
    if way == 2 then score = score - Defend.SHUT_W end -- the straight way there is walled off
    if bestScore == nil or score > bestScore then best, bestScore = sq, score end
end
```

- `c` is the cosine of the turn: 1 for straight away, about 0.76 for 40 degrees off, 0.17 for 80. It is a ready-made number for "how much of this direction is the one I wanted".
- Each thing that matters adds or takes off a named amount. To make cover matter more, raise `Defend.HID_W`.
- The loop keeps the best so far in two variables. No list is built, nothing is sorted.

**Asking the game is the expensive part.** "Is there a wall between these two spots" is a real question to the game. Here it is asked at most ten times, once per leg of the escape, only for someone who is getting away from a player. The comment above the function says so, as every part of this mod must.

**When the question itself fails.** The line check is wrapped so a failure counts as "open":

```lua
local ok, seen = pcall(Outside.line, z, ...)
if ok and seen == 2 then ...
```

The escape still works without it; it just loses its eye for cover.

**An honest shortfall.** The plan said this would reuse the escape-from-zombies code. That code is built around the list of zombies and could not be given "a player" without taking apart the most tested piece of the mod. So this is a smaller version of the same idea, and the plan now says exactly what it lacks.

**A test that depended on luck without knowing.** An old check started failing though its code had not changed. The test rig's dice count up one each roll, and the new code rolled a few more times earlier on, so a later roll came out different. The old check now fixes its own dice. Any test that involves a roll should say what the roll is.

**Try it.** Beside a building, press "Get-away test" and watch which way they go.

## 211. One function, three outcomes, asked in order (v0.2.67)

**What we built.** Someone who sees you strike a person now does something: steps in, leaves at once, or keeps clear of you.

**The idea: ask the rarest thing first.**

```lua
if inp.armed and Grey.over(rec, st, "defend.stepIn", step, Defend.GREY, now) then
    ... steps in ...
    return "stepped in"
end
...
if Grey.over(rec, st, "defend.leave", leave, Defend.GREY, now) then
    ... leaves at once ...
    return "left"
end
... keeps clear ...
return "clear"
```

Each `return` ends the function, so the order is the rule: stepping in is tried first, leaving second, and "keep clear" is what is left when neither applies. No tangle of `if ... elseif ... else`: read it top to bottom and you have the rule.

**Building on a sum that already exists.** Stepping in reuses the "fight back or get away" sum from lesson 203 and changes it in two places:

```lua
local step = score + (inp.kindness - 50) * Defend.KIND - Defend.NOT_MINE
```

Kindness is added (a kind person is likelier to step in) and a fixed amount is taken off, because it is not their fight. One line, and both changes have names.

**Returning what happened.** The function hands back a word: "stepped in", "left", "clear". The test reads that word instead of poking around inside. A function that says what it did is easy to check.

**A test that hurts nobody.** The Witness test never swings at anyone. It calls this one function three times with the person's nature set by the test, and reads the three answers. Testing the decision and testing the blow are different jobs; the blow was already proven.

**Try it.** With two survivors near, hit one while the other watches, then press "Show them" beside the watcher.

## 212. Keep the new number apart from the old one (v0.2.68)

**What we built.** A good deed now takes some of a grudge off: kill a zombie that is after a survivor, where they can see you.

**The tempting way, and why not.** A grudge is "how strong, since when". To mend it we could just lower "how strong". But the fading is worked out from that same number: lower it, and the grudge also starts fading on a different schedule, and the part of a really bad one that "never goes" could quietly disappear.

**The idea: a second number beside it.**

```lua
local v = keep + (g.h - keep) * f - (g.m or 0)   -- faded amount, less what deeds mended
if v < keep then v = keep end                    -- never below what never goes
if v < Grudge.MIN then return 0 end
```

`g.h` and its clock are untouched. `g.m` is only "how much has been mended". Each rule stays simple because neither number is doing two jobs.

**Listening to the game.** The game announces when a zombie dies:

```lua
Events.OnZombieDead.Add(function(z) HN.tryOnce("rt.zombieDead", RT.onZombieDead, z) end)
```

and can say who struck it last (`z:getAttackedBy()`). We only have to ask two things of our own: was it after one of ours, and can they see you.

**Our own bodies are zombies to the game.** A survivor dying also fires that event. The first thing the handler does is check "is this one of ours?" and leave.

**Something I could not explain.** During this work an old check failed once and then passed every time, and the count of checks moved by one between runs. Nothing in the mod looked wrong, so it is written down in the plan as a loose end in the test rig rather than hidden.

**Try it.** Hit a survivor, then kill a zombie that is chasing them while they can see you, and press "Show them": the line now ends "Mended by 1 deed of yours".

## 213. One rule for every walk (the way to the stairs, v0.2.69)

**What you saw.** A survivor searching a motel for food finished the ground floor, was sent upstairs, and stood still in the office until she gave up. Then the same for the next room upstairs, and the next: nine times.

**What the log and the map said.** Each time the log said `heads for the stairs at 10910,9750 first`, then `is stuck` at the same square, 10913,9748. The game's map file shows that square is inside the office, right at its east window. The stairs are outside, along the south wall, round the corner from the office door.

**The idea: a special case that skipped the rule.** Every walk on one floor is planned first: which room am I in, which doors do I know, which one leads toward the goal. But a goal on another floor took a shortcut written long ago: "walk to the stairs". No plan. So the body was left to the game's own route, and for a zombie body that route goes through anything a zombie could bang on, here a shut window. She walked to the window and stood there.

The fix keeps the stairs as a note for the walk, and lets the ordinary plan aim at them:

```lua
local tx, ty = rec.goalX, rec.goalY
if rec.goalZ ~= z then
    local s = st.stairs
    if s == nil or s.z ~= z or s.done then return false end
    tx, ty = s.x, s.y
end
```

From there on the plan works with `tx, ty` and does not care whether that is the goal or the stairs.

**Why it works.** Nothing new had to be invented. Doors she knows, walking round a building, waiting for a building's rooms to be read, planning again when stuck: all of that already worked for a goal on the same floor. The stairs are now just one more place to get to. When no door is left between her and the stairs, they become the next stop, as before, and once she stands at them they are ticked off (`s.done`) so she is never sent back to the foot of them.

**A second small thing found on the way.** In the test scene she stepped out, shut the door behind her, and opened it again. The "open the door ahead of me" check was aiming at the spot under the upstairs goal, which lay back through that door. With the goal on another floor it now aims at her next stop.

**How we found it.** The stuck square and the stairs' squares were in the log; a small script that reads the game's map file showed what stands on each: the office walls, its one door on the east side, the window she stood at, and the stairs outside.

**Try it.** Take a survivor into that motel office (or any room with the stairs in another room) and send them to a spot upstairs. The console should say `heads for the stairs`, then `plans a way with 1 stop: door ...`, and they should leave by the door.

## 214. When the game will not let you call it, write its sum out (v0.2.70)

**What we built.** The first three steps of guns: a gun and its rounds in a survivor's pockets, a shot, and reloading.

**The wall we hit.** The game works out your own shot inside a part of itself that Lua is not allowed to call. Reading the game's code told us that early, before any building. It also told us exactly what the sum is.

**So the sum is written out, with the game's own numbers.**

```lua
function Gun.chance(inp)
    local bonus, pen = Gun.terms(inp)
    local c = math.min(inp.hit or 50, 95) + (inp.perkMod or 0) * (inp.aiming or 0) + bonus
    local d = inp.dist
    if d < Gun.PB then
        local f = d / Gun.PB
        ...
        pen = pen * f / 5
        c = c / (f * 1.1)
    end
    return clamp(math.floor(c - pen), 5, 100)
end
```

It takes a plain table of numbers and gives back a number. It touches nothing in the game. That makes it easy to check: the tests hand it a pistol's numbers and expect 50 in 100 at six tiles, 74 at Aiming 5, 15 at twelve tiles. Those answers were first worked out by hand, apart from the code, so the test is not just the code agreeing with itself.

**Two halves.** "What is true right now" is gathered in one function (`Gun.read`), "what follows from it" is worked out in another (`Gun.chance`). The first asks the game things; the second is arithmetic. Keeping them apart is what lets the arithmetic be tested without a game.

**Reusing what is proven.** A shot does not get its own timing code. It rides the same engine a bat swing uses, with one new kind of "landing":

```lua
if s.shot then
    s.hit = true
    if Fight.onShot ~= nil then HN.tryOnce("fight.onShot", Fight.onShot, id, s, byClock) end
    return
end
```

The gun file sets `Fight.onShot`. The fight file never needs to know about guns: it just calls whatever was plugged in. That is a hook.

**Saved state.** A gun in a pocket is a small table. Six short keys remember its rounds, its chambered round, a jam, its magazine and what it takes. When the gun is needed, a real one is made and those are put back on it.

**What went wrong.** The test rig already had a fake "pistol" further down a list, and a later entry with the same name silently replaces an earlier one. Half the new checks failed until the old one was found. In Lua, writing the same key twice in a table is not an error: the last one wins.

**Try it.** On the Guns page press "Gun test", then "Shot test" with Invisible on, then "Reload test". The Shot test prints the odds of every shot.

## 215. Two questions, and the smaller answer wins (v0.2.71)

**What we built.** Survivors now decide between the gun and the quiet weapon.

**The idea.** A choice like this is really two questions:

1. Is the quiet weapon not enough? (How short is it?)
2. Would the gun really be better, noise and all? (How much does it add?)

The gun should come out only when BOTH say yes. A neat way to write "both" with numbers is to take the smaller of the two:

```lua
function Gun.past(short, gain, up)
    local x = math.min(short, gain)
    if up then x = x + Gun.EASE end
    return x
end
```

If either number is under zero, the smaller one is under zero, and the answer is no. Only when both are over zero is the result over zero. And the result still says *how far* over, which is what the blurred line (HN_Grey) needs to make it a close call for some people and not for others.

**Why not `if short > 0 and gain > 0`?** That gives only yes or no. Joe's rule is "no black and white": the number tells us how sure they are.

**Staying put (`up`).** Once the gun is up, a little is added. Without that, a survivor right on the line would draw, holster, draw, holster. This is called hysteresis: the way in and the way out are not at the same place.

**Same unit as what was already there.** The fight code already counts everything in "zombies": a bat carries 1.5, bare hands 0.5, being hurt adds 0.5. The gun was fitted into that: 16 rounds at an even chance, two hits each, carries 4; a noise heard 100 tiles off costs 1.5. Because the unit is shared, one line was enough to make "is this fight worth it" understand guns:

```lua
Pressure.carryHook = function(rec, body, h) return Gun.net[rec.id] end
```

**What went wrong.** The first version let anyone with a bat draw at two zombies: it forgot their nerve. And the first sum made a cornered person slower to draw, which is backwards. Writing the examples out by hand (one zombie, three, five; bat, bare hands) showed both before any code ran.

Then the new "put the gun away when nothing is after them" rule broke yesterday's checks, which work the gun by hand. The fix was a small switch the tests can set (`Gun.holdHook`), not a change to the rule.

**Try it.** In the game, "Gunfight test" on the Guns page (Invisible on). It prints their reason for the bat, then their reason for the gun.

## 216. Look before, look after, and say what changed (v0.2.72)

**What we built.** A survivor who has turned on you now shoots you. The game decides the wound, and the console names it.

**The problem.** The game's own "you were hit" call does everything by itself: picks a body part, checks your clothes, lodges the bullet. It does not hand back what it did. We still want to print "a bullet lodged in the left forearm".

**The idea: a snapshot and a comparison.** Read every body part just before the call, read them again just after, and report what is new.

```lua
function Gun.partsRead(p)
    local parts = p:getBodyDamage():getBodyParts()
    local t = {}
    for i = 0, parts:size() - 1 do
        local q = parts:get(i)
        t[i + 1] = { bu = q:haveBullet() == true, de = q:isDeepWounded() == true, h = q:getHealth() }
    end
    return t
end
```

Two things to notice:

- The game's list counts from 0 and Lua tables count from 1, so the loop runs `0` to `size() - 1` and stores at `i + 1`. Mixing these up is the classic mistake.
- `== true` turns "whatever the game returned" into a plain Lua true or false, so the later comparison is always between the same kind of thing.

Afterwards `Gun.partsNew` walks the same list and says, for each part: a bullet that was not there before, or health lower than before. If nothing is new, your clothes stopped it, and it says that instead of pretending.

**Plugging one file into another.** The fight-with-you code lives in one file and guns in another. The fight file does not know guns exist. It only has three empty slots:

```lua
Defend.gunArms = nil
Defend.gunHook = nil
Defend.gunEnd = nil
```

The gun file fills them in. Take the gun file away and the fight works exactly as before, because every slot is checked for `nil` before it is used.

**What went wrong.** Three break-it checks slipped past the first set of tests: an empty gun being drawn, the gun not being put away at the end of a fight, and no shove when there is no shot at arm's length. In each case the code was right but nothing would have noticed if it stopped being right. Each got a check of its own.

Also: the first test run had every shot land as a critical hit, which knocks you down, which ends the fight. The test dice gave the same number for "did it hit" and "was it critical". Two different questions need two different dice.

**Try it.** "Shoot-me test" on the Guns page. God mode off, stand 3 to 8 tiles from a survivor who can see you. You really get shot: heal from the debug menu after.

## 217. Ask the game "do you have this?" before the fight does (v0.2.73)

**What we built.** Wounds now hurt: pain in the arms weakens a blow and slows the swing, by the game's own numbers. And a "Combat self-test" button.

**The rule, in one small function.**

```lua
function Health.painFactor(pain)
    if pain <= Health.PAIN_OVER then return 1 end
    local f = pain / 10
    if f > Health.PAIN_MOST then f = Health.PAIN_MOST end
    return 1 / f
end
```

Pain of 10 or less: nothing. Pain of 25: the blow is divided by 2.5. Never by more than 30. The function knows nothing about survivors, weapons or wounds. It takes a number and gives back a share. That makes it easy to check, and it can be used for arms (a blow) and legs (a stomp) alike.

**Scratch copies.** The self-test wants to ask "what would a cut on the right forearm do to this person?" without cutting them:

```lua
local function hurt(hp)
    local c = {}
    for k, v in pairs(rec) do c[k] = v end
    c.hp = hp
    return c
end
```

It makes a new table, copies every field across, then swaps in pretend wounds. The copy is "shallow": the fields point at the same skills and traits as the real person, which is fine because nothing writes to them. The real person's `hp` is never touched.

**The useful trick.** Our test rig is not the game. It has a pretend pistol that answers whatever we taught it to answer. So a call the real game does not have would pass every check here and then fail in a fight. The self-test's eleventh step closes that gap from inside the game:

```lua
local good, v = pcall(calls[i][2])
if good then got[calls[i][1]] = v else missing[#missing + 1] = calls[i][1] end
```

Each of the 45 things the gun code asks of a gun is asked once, wrapped in `pcall` so one failure does not stop the rest. Anything missing is listed by name. One press, before any zombie is involved.

**What went wrong.** A check expected a shot's chance to drop from 50 to exactly 47. It dropped to 48. The chance is rounded down at the very end, and the number before rounding was a little over 50. The check now accepts a drop of 2 or 3. When a result is rounded, test the size of the change, not one exact figure.

**Try it.** "Combat self-test" on the Fighting page. The line over your head should say 12 of 12. If it says 11, the console names what the game is missing.

## 218. Reading the source twice finds what the first reading missed (v0.2.74)

**What we built.** A bandaged leg now limps half as much. And the "what they carry" list shows the rounds in a gun and in a magazine.

**How it was found.** The limp was built weeks ago from the game's own rule. To build "hurt arms slow the swing" the same rule had to be read again, because the arms use it too. This time one more line stood out: under a bandage the slow-down is halved. The limp code had everything else and not that.

```lua
v = v + t(p.bi) / 20
if p.ba ~= nil then v = v / 2 end
```

One line. `p.ba` is the bandage on that body part; `nil` means there is none.

**The lesson is about method, not Lua.** When a rule is copied from somewhere, go back to the source whenever you touch it again, and compare line by line. The second reading is cheap, and you now know more than you did the first time, so you notice more.

**A small helper for text.**

```lua
local function rounds(e)
    if e.g then
        return " (" .. (e.am or 0) .. " round(s) in it" .. (e.ch and ", one chambered" or "") .. ...
    end
    if e.am ~= nil then return " (" .. e.am .. " round(s))" end
    return ""
end
```

It returns an empty string for anything that is not a gun or a magazine, so the caller can always glue its answer on with `..` and never has to ask "is this a gun?" first. `x and "a" or "b"` is Lua's short way to pick one of two strings.

**What went wrong.** The first check written for the list had a long chain of `and` and `or` that could never fail, whatever the list said. A check that cannot fail checks nothing. It was cut down to the two things that matter, and then the code was broken on purpose to see the check go red.

**Try it.** Press "Gun test", then "What they carry" on the Carrying page, and read the console.

## 219. Ask the thing itself, do not write its answer down (v0.2.75)

**What we built.** Three buttons that hand the nearest survivor a loaded pistol, shotgun or revolver.

**The tempting way.** Write a little table: pistol takes 9mm and a 9mm magazine, shotgun takes shells, revolver takes .38.

**Why that is wrong.** The game's own files say the revolver takes .357 in this version. A table written from memory would have handed over a revolver and a pocket full of rounds that do not fit it. Nothing would crash. It would just never reload, and it would look like the reload code was broken.

**The better way.** Ask the gun.

```lua
local max, at, mt = g:getMaxAmmo(), g:getAmmoType():getItemKey(), g:getMagazineType()
```

Three answers from the gun itself: how many it holds, what round it takes, what magazine it takes (or nothing). The code then makes those rounds and that magazine. It works for any gun in the game, and for a gun added by another mod, and it stays right when the game changes a number.

**Several values at once.** `local a, b, c = x(), y(), z()` sets three names in one line. Lua lets a line give several values to several names; it is only a shorter way of writing three lines.

**`pcall` around the lot.** Everything that touches the game sits inside one `pcall(function() ... end)`. If the game does not have a gun by that name, `error("...", 0)` stops it and the message is shown over your head as "NOT DONE", with the survivor's old gun still in their pocket because nothing had been taken yet.

**What went wrong.** Nothing broke this time, because the names were checked in the game's files before a line was written. That check is what turned up the .357.

**Try it.** Guns page: hand a survivor a shotgun, make four or five zombies near them, and watch: the gun should come up, fire, be pumped, and be loaded shell by shell when empty.

## 220. One variable can hide a whole road (v0.2.76)

**What we built.** A fix: a zombie shot by a survivor now staggers like a shot zombie. Before, every such shot put an error in the console.

**What went wrong.** The game's hit code has two roads. Which one it takes depends on one word stored on the shooter: if that word is "Shot", the game works out where the bullet landed, and that part of the code only works for a player. Our firing clip sets that word, just as the player's clip does. So the game went down the players-only road with a survivor, and fell over.

**Why the checks missed it.** Before building, the hit code was read for exactly this kind of trap, and none was seen, because the reading followed the road a bat takes. The test zombie in our own checks was too polite as well: it accepted "Shot" without complaint. Both are the same mistake: checking the road you expect, not the road the data picks.

**How we found it.** The game's console names the line: the error said which game function fell over and which of our lines called it. Reading that function showed the test on the one word.

**The fix.** We choose the finished word ourselves, by the same rule the game uses, and hand it over, so the players-only part is never asked:

```lua
last.reaction = Gun.reaction(body, target, crit)
body:setVariable(Fight.REACTION_VAR, last.reaction)
target:Hit(item, body, dmg, false, del)
```

`Gun.reaction` returns a name such as "ShotBelly" or "ShotHeadBwd". Front or behind comes from one number the game gives: how much the zombie is facing the shooter (1 is face on, -1 is back turned).

**And the test zombie learned manners.** The pretend zombie in our checks now throws the same error the game does when it is handed a bare "Shot". Run against the old code, five checks fail; with the fix, none. A fake that is kinder than the real thing hides bugs.

**A Lua limit met on the way.** A second fix added one more `local function` to a big file and Lua refused to load it: "main function has more than 200 local variables". One file may hold at most 200 locals at its top level. The cure is to hang the function on a table instead (`function RT.reloadAside(x)`), which costs no local at all.

**Try it.** Guns page, Invisible on: press "Shot test" and watch the zombie when the hit lands. Then open console.txt and search for "Exception": there should be none from Human Nature.

## 221. Let the game press its own buttons (v0.2.77)

**What we built.** A way to run the test window's buttons with nobody at the keyboard. A list of button names goes in a small file; the mod presses them one by one in the world and writes each answer to another file.

**The idea: a table of functions.** The test window never had the tests inside it. It has a table that maps a button's name to the function a click runs:

```lua
local fn = HN.TestWindow.ACTIONS[id]
local ok, said = pcall(fn, windowFor(player), player)
```

`ACTIONS.gunfight` is a function. A click calls it; so can anything else. The runner looks the name up and calls the very same function, so there is no second copy of any test to keep in step.

**How it knows a test is over.** Every test already ends on a line with PASS, FAIL or NOT RUN in it. So the runner does not need to know any test. It listens to the mod's own log lines while a step runs and keeps the ones with those words:

```lua
function HN.log(msg)
    print(HN.TAG .. " " .. msg)
    if HN.logHook ~= nil then HN.logHook(msg) end
end
```

`HN.logHook` is a slot that is normally empty (`nil`). While a run is on, the runner puts its listener there; when the run ends it empties the slot again. One "is it nil?" per log line is all it costs the rest of the time. This is called a hook: a place where other code may plug in.

**Remembering across a restart.** "Reload" throws away everything Lua has in memory. So the runner writes "run 31, next step 6" to a file after every step. When the world comes back it reads that file and carries on. Anything that must survive a restart has to live outside memory.

**What went wrong.**
- The game's loading screen ends on a real mouse click and nothing else. No Lua can press it. A tiny outside script clicks once in the game window, and only when the game is the window in front.
- In debug mode the game stops at every error until someone presses Resume. With nobody there, that is the end. The mod now switches that off while a list waits, as its very first file loads, and back on when the list is done.
- Lua refused a file with more than 200 `local` names at the top (lesson 220), so the new code went in files of its own.

**Try it.** Open a Git Bash window in the mod's folder and run `tools/autotest.sh "god:on invisible:on do:spawn wait:8 combat quit"`. The game opens, runs the Combat self-test on a fresh survivor, and closes. The answer is printed in the window.

## 222. Who set it last wins (v0.2.78)

**What we built.** The fix that lets the self-running tests start with nobody at the keyboard.

**What went wrong.** In debug mode the game stops at every error and waits for someone to press Resume. There is a switch for that (the "Break On Error" box). We turned it off as our files loaded. The game still stopped. You had to untick the box by hand.

**How we found it.** Three clues, in order:
1. Your screenshot named the exact error the debugger stood on: one drawn on the main menu's first frame.
2. A little timer that wrote down the log's length every five seconds showed the log growing for ten seconds and then standing still, right after that error. So it was the debugger, not slow loading.
3. A search of the game's code for everything that touches the switch found two places, not one: the box, and the game's own start-up, which turns the switch **on** just after its boot event.

So the order was: we turn it off, then the game turns it on. The last one to set a value wins.

**The fix.** Turn it off later than the game turns it on, at the first moment after: as the main menu opens.

```lua
HN.tryOnce("auto.quiet", Order.quiet)
Events.OnMainMenuEnter.Add(function() HN.tryOnce("auto.quiet", Order.quiet) end)
```

`Events.OnMainMenuEnter.Add(f)` hands the game a function to call every time the main menu opens. The first line still runs once as the file loads, which is what counts after a "reload" (the game's start-up does not run a second time).

**Why a shared file.** Several mods can listen to the same event; the game calls them in the order they signed up. Shared files load before the game's own client files, so signing up from a shared file puts us ahead of the code that throws the error.

**The general lesson.** When you set something and it does not stay set, look for who else sets it, and when. Search for every writer, not only the one you know.

**Try it.** Run `tools/autotest.sh "god:on do:spawn wait:8 combat quit"` and keep your hands off. The game should be in the world in about a minute and closed again in about two.

## 223. Price every choice in the same money (v0.2.79)

**What we built.** A new way for a survivor to decide between the gun, the quiet weapon, and leaving.

**The old way.** Two yes-or-no questions: "is the bat falling short?" and "does the gun add anything?" Both yes: draw. It worked, but the questions could not see some things. A shot cost the same in an empty field as in a town. The last three rounds were spent as freely as the first thirty. And leaving was decided somewhere else.

**The new way: one unit, three prices.** Everything is counted in the same unit, "zombies' worth of trouble". Then each thing they could do gets a price, and they do the cheapest.

```lua
q.cq = math.max(0, q.heavy - q.quiet - q.lean)
q.cg = math.max(0, q.heavy - carry) + q.noise + q.rounds
local past = math.min(q.cq - q.cg, q.need - q.cg)
```

- `q.cq` is the bat's price: whatever it cannot handle. `math.max(0, ...)` means "never less than nothing": a bat that is enough costs nothing, it does not earn a bonus.
- `q.cg` is the gun's price: what it cannot handle, plus the noise, plus the rounds.
- `past` is how much cheaper the gun is than the better of the other two. `math.min(a, b)` picks the smaller, so the gun has to beat both the bat and leaving.

**Why this is better than rules.** Nobody wrote "never shoot in a town". The noise simply costs more for every zombie they know of nearby, so in a town the gun loses by itself. Nobody wrote "save your last bullets". The rounds price climbs as the stock falls:

```lua
return Gun.ROUND * math.log((stock + 1) / (stock - use + 1))
```

`math.log` is the natural logarithm. All you need to know is its shape: it grows slowly at first and faster near the end. Twelve rounds out of sixty cost about 0.2. Three out of three cost about 1.4.

**A table as a bundle of numbers.** `q` is one table holding every number the choice needs. Passing one table is easier than passing twelve values, and the function can write its working back into it (`q.noise`, `q.rounds`) for the console to print.

**What went wrong.** A check failed because it ran after another check had taken the spare magazines away, so the gun really was the dearer choice there. The code was right; the check was in the wrong place. Order matters when checks share one survivor.

**Try it.** Guns page, Invisible on: "Gunfight test", then read the console line. It names the bat's shortfall, the gun's price, and how that price splits into noise and rounds.

## 224. Look up what the game does before making your own (v0.2.80)

**What we built.** A reload where each step has its own move, instead of one move on a loop.

**What was wrong.** One line said: for a handgun, show "loadhandgun" for every step that is not racking. That clip is "take a magazine from the pocket and put it in the gun". Looped through "magazine out, six rounds pressed in, magazine in", it reached for the pocket again and again.

**The tempting fix.** Make new animation clips by hand.

**What we did first.** We read how the game itself shows a player doing each thing. Its rule files are plain text you can open:

```
media/AnimSets/player/actions/InsertBullets.xml   ->  Bob_IdleLoadMagazine
media/AnimSets/player/actions/LoadHandgun.xml     ->  Bob_Reload_Handgun_Load, once
media/AnimSets/player/actions/UnloadHandgun.xml   ->  the same clip, played backwards
```

The game already had a clip for pressing rounds into a magazine held in the hands. And "magazine out" is not its own clip at all: it is "magazine in" run backwards. We would not have guessed either.

**A table instead of a chain of ifs.** The old code was `if handgun ... if revolver ... if shotgun`. The new one is a table of tables:

```lua
Gun.POSES = {
    handgun = { eject = "ejecthandgun", insert = "loadhandgun", round = "loadrevolver", rack = "rackhandgun" },
    rifle   = { eject = "ejectrifle",   insert = "loadrifle",   round = "loadshotgun",  rack = "rackrifle" },
    ...
}
local p = Gun.POSES[family] or Gun.POSES.rifle
return p[what] or p.insert
```

`Gun.POSES[family]` picks the row, `p[what]` picks the cell. `or Gun.POSES.rifle` is the fallback: if the row is missing (`nil`), use the rifle's. A new kind of gun is one new line, not a new branch.

**Asking the gun, not knowing the gun.** No gun is named anywhere. The code asks each gun two things: do you take a magazine, and what is your reload type? A gun from another mod answers the same questions, so it works without anyone adding it. If its reload type is a word we have never seen, we fall back on how it is held.

**Fitting a clip to a time.** The reload runs on our clock (so many milliseconds a step). A clip has its own length. `speed = clip length / step time` makes them match: a half-second clip in a quarter-second step plays at 2.

**What went wrong.** Nothing broke, but there was a choice to own up to: you asked for custom animations and got the game's own. That is in the plan as your call to overrule.

**Try it.** Guns page: "Reload test", and watch the hands. Magazine out, six small presses with the magazine held in front, magazine in, rack.

## 225. Two truths: what is so, and what is shown (v0.2.81)

**What we built.** When a survivor changes from the bat to the gun, you now see the bat go on their back and the gun come out of the holster.

**The trap.** The simple way is to make the change itself take a second: no weapon for half of it. But dozens of rules ask "what are they holding?" and expect an answer at once. Slowing the change would have meant touching all of them.

**What we did.** We kept two separate things:
- *What is so:* `Fight.held[id]` says what they hold. It changes at once, as before.
- *What is shown:* the body's hands. They follow over a second.

```lua
showHands(body, old)            -- the old one is in the hand while it is put away
...
onLand = function() showHands(body, nil) end   -- half way: the hands let go
```

Nothing that reasons about the fight had to change. Only the picture lags, and while it lags they are marked as mid-move, which every rule already respects.

**Functions that remember: closures.** `function() showHands(body, nil) end` is a small function made on the spot. It remembers `body` from where it was made, even though it runs a quarter of a second later, called by different code. That is a closure. It is how "do this when the move reaches half way" is handed to the engine that times moves.

**One engine, new use.** The timing engine was built for a swing: start a move, tell me at the moment of impact, tell me at the end. A shot reused it (lesson 214). A swap is two more moves on the same engine, chained: the end of "put away" starts "take out". The engine learned two small words (`onLand`, `onEnd`) and nothing else.

**Asking the game where things go.** Where does a bat go? The game already knows: each weapon names a kind ("BigWeapon", "Holster", "Knife"), and the game keeps a table saying which carrying place takes which kind. We read that table once. A weapon from another mod answers the same way.

**What went wrong.** The Swap test failed in our checks on the way back: it looked at the hands a tenth of a second after starting, and in the check world that tick came late, after the hands had already let go. The code was right; the test was looking too late. It now looks the instant the move starts.

**Try it.** Guns page: "Swap test". Watch the bat go to the back and the pistol come from the hip, then the other way round.

## 226. Two switches are better than one overloaded switch (v0.2.82)

**What we built.** A survivor with a gun out now holds it low, and only points it when there is someone to shoot at or to threaten.

**What was wrong.** There was one switch, `HNAim`. Drawing the gun turned it on. So "the gun is out" and "the gun is pointed" were the same thing, and a survivor with nobody near stood pointing at nothing.

**The fix: one switch for each fact.**

```lua
Body.setHold(body, h.kind)   -- a gun is out
Body.setAim(body, up and h.kind or nil)   -- and it is pointed, or not
```

Two animation rules listen. The "held low" rule plays whenever `HNHold` is set. The "aiming" rule plays when `HNAim` is set, and it has the higher priority, so it wins when both are true. Priority is how the game picks between rules that all match: the highest number plays.

**`up and h.kind or nil`.** Lua's short way to say "if up then h.kind else nil". It reads left to right: `up and h.kind` gives `h.kind` when `up` is true, and `false` otherwise; `or nil` then turns that `false` into `nil`.

**One owner for one thing.** Two parts of the mod were both setting the aim: the fight code (for bats and guns alike) and the gun code. Two writers of one switch fight each other. The fight code now steps aside when the weapon is a gun and says so in a comment. Lesson 222 was the same trap from the other side: there, the game was the second writer.

**A hook for the threat.** The warning code (who is hostile, when they warn you) knows nothing about guns, and should not. It only has an empty slot:

```lua
Defend.gunThreat = nil  -- fn(body, rec, st, on)
```

The gun code fills the slot. When a warning starts, the warning code calls whatever is in it. That keeps "should I warn?" and "what does a warning with a gun look like?" in separate files.

**Try it.** Hand a survivor a pistol, make zombies far enough off that none is after them, and watch: gun low. Bring one close: up it comes.

## 227. Reuse the judgement, change the consequence (v0.2.83)

**What we built.** A survivor who sees your weapon held on them now reacts: backs away, or tells you to lower it.

**The shortcut that was already there.** When you strike a survivor, the mod already works out "would this person fight me or get away?" from their temper, nerve, weapons and health. Being threatened asks the very same question. So no new judgement was written. The new code calls the old one and only changes what follows:

```lua
local did, why, score = Defend.choose(body, rec, st, player, now, inp)
if did == "fight" then
    st.warn = { who = who, at = now, threat = true }   -- not a fight: a warning
else
    st.away = { who = who, at = now, legAt = now }
end
```

A blow turns "fight" into a fight. A threat turns "fight" into a warning. One judgement, two consequences.

**An extra argument with a fallback.** `Defend.choose` used to read the numbers itself. Now it accepts them as an optional last argument:

```lua
function Defend.choose(body, rec, st, player, now, inp)
    local score, parts = Defend.weigh(inp or Defend.read(body, rec, st, player))
```

`inp or Defend.read(...)` means "use what I was given, or read them myself". Every old caller, which passes nothing, works exactly as before. That is how you add a feature to a function without breaking who already uses it.

**Why hand the numbers in at all?** Because of one honest detail. The reader counts your gun as dangerous only if it is loaded. But a survivor looking down your barrel cannot know that. So the threat code reads the numbers, raises "your weapon" to a loaded gun's worth, and hands that in.

**"It has to stay on them."** One look is not enough to call it a threat; your aim sweeps past people all the time. So the first look only writes down the time. A later look that finds it still on them, a second on, acts. Writing down "when did this start" and comparing later is the standard way to ask "has this lasted long enough?".

**What went wrong.** Adding these checks to the front of the test file made five older checks fail. Nothing was broken: the older checks build a random person, and running new code first shifted the dice, so they got a different person. The new checks now run last. A test that depends on the dice before it is fragile; that is worth fixing properly another day.

**Try it.** Stand in front of a survivor with a bat in hand, two tiles off, and hold the right mouse button on them. Read the console.

## 228. When the door is locked, read the lock (v0.2.84)

**What we built.** A survivor can now reload while walking: hands on the gun, legs still walking.

**The plan that did not work.** The game already does this for a player. A player's reload rule says "I only drive these bones" and the walk carries on underneath. The obvious plan was to write the same kind of rule for our survivors.

**Reading before building.** Instead of trying it and wondering why nothing happened, we read the game's code for where those "only these bones" lists are used. Three facts came out, each one closing a door:
1. The list is only obeyed inside a "sub-layer". Anywhere else the game throws it away.
2. A sub-layer only exists when one of the game's state files asks for it.
3. Those state files are read from the game's own folder, never from a mod.

So a mod cannot give a survivor's body a sub-layer, and the obvious plan could never have worked. An hour of reading saved a day of guessing.

**The way round.** If we cannot tell the game "ignore the legs", we can hand it a clip that has nothing in it for the legs. A clip is one block of movement per bone. Leave the leg blocks out and there is nothing to play for them:

```python
bone = re.search(r"\{\s*(\w+)\s*\}", blk).group(1)
if bone in keep:
    out.append(blk)
```

That is the heart of a small Python tool. It reads one of the game's clips, keeps the blocks for the upper spine and everything hanging from it, and writes a new clip.

**Two rules at once.** The game plays every rule that ties for first place. So in the walking state there are two rules with the same priority and the same number of conditions: one is our ordinary walk, the other is the hands' clip. Both play. A third number says which is on top where they overlap.

**Python next to Lua.** The mod is Lua, because that is what the game runs. The tool is Python, because it runs on your PC, not in the game. Use the language that fits where the code runs.

**What went wrong.** The first check of a whole reload stalled after one step. The survivor's own thinking had put the gun away, because in the check there were no zombies about. The check was fighting the very behaviour it sat on top of. It now tells that thinking to stand aside while it watches the reload.

**Still unknown.** Reading could not settle one thing: whether the game really leaves the legs to the walk when the top clip says nothing about them. Only your eyes in the game can.

**Try it.** Hand a survivor a pistol, let them empty it at zombies, and watch as they walk off: the magazine should come out and go in while their legs keep going.

## 229. A test must own its scene (v0.2.85)

**What happened.** The Coming test passed twice, then failed. Nothing in the gun code had changed its answer. The save had changed: it had runners in it, and one of the test's four zombies was a runner. It was on the survivor before the gun was out. She shoved it down and shot it on the floor, which is sensible, but the test called that a fail.

**The idea.** A test should set up everything its answer depends on. This one made its zombies but left their speed to the save's settings, so its answer hung on a dice roll. One line fixes it:

```lua
z:doShambler()
```

Now every zombie the test makes is the slow kind, whatever the save says.

**The same fault twice.** Two other tests would not start because it was night in the save and the survivor could not see the player. So the self-run got a new step, `hour:12`, that puts the clock to midday first.

**How we found it.** Not by reading the gun code. By reading the game's log from the failed run, line by line, in order. One line said the survivor "sees that one of them is as fast as a person walks". That was the whole answer.

**Try it.** Open console.txt after any test and search for the test's name. Read the lines between its start and its verdict: they tell the story in order.

## 230. "Nearest" is a guess; a handle is a fact (v0.2.86)

**What happened.** The Shoot-me test would not start, five times running. Each time it picked "the survivor nearest you", and each time that was the wrong one: one who could not see the player, then one standing right beside them. The test save keeps every survivor from every earlier run, so "nearest" was a lottery.

**The idea.** When code makes a thing, it should keep hold of it instead of looking for it again later. The self-run now makes its own survivor and remembers who:

```lua
local made = RT.spawnInSight(player, tonumber(arg) or 5)
RT.testPick = made ~= nil and made.id or nil
```

And the one function every test uses to find its survivor checks that first:

```lua
if RT.testPick ~= nil and RT.bodies[RT.testPick] ~= nil then return RT.testPick end
```

One line in one shared function, and over a hundred tests follow it. That is the pay-off for having had every test ask the same function in the first place.

**Cleaning up.** The handle is cleared when the run ends. A leftover handle would quietly change which survivor your own button presses use.

**Try it.** In console.txt, search for "Shoot-me". You will see the five NOT RUN lines, each with a different reason, and then the PASS.

## 231. Tell it when the job ends, not when a step ends (v0.2.87)

**What we built.** A survivor's nerve now moves with their gun: the last round gone, a jam, nothing left to load, and the relief of a finished reload.

**The idea: events.** Nothing checks "is the gun empty?" on a timer. The code that fires the shot already knows the moment it empties, so it says so, once:

```lua
if last.jammed then HN.news(rec, st, "jammed") elseif last.left == 0 then HN.news(rec, st, "dry") end
```

`HN.news` is a noticeboard. The gun code pins a word on it and knows nothing about pressure. The pressure code reads the word and looks up its size in a table. Either side can change without the other.

**What went wrong.** The first version told "reloaded" where the log line "has reloaded" was written. The check failed: nothing was told. A reload is a run of steps (magazine out, magazine in, rack), and that log line only covered the cases where putting rounds in was the last step. With a pistol the last step is the rack, so the news never went out.

**The fix.** Remember that rounds went in, and tell it when the whole run ends:

```lua
if what ~= "rack" then st.gunLoaded = true end
```

A rack on its own (pumping a shotgun after a shot) sets no flag, so it tells nothing. Without that, every pump would have calmed them.

**Why the check mattered.** In the game this would have looked like "reloading never calms them", which nobody would have spotted by eye.

**Try it.** In `HN_Pressure.lua` find `Pressure.EVENTS`. Change `reloaded = -8` to `-30` and watch a survivor in a gunfight: they should settle sharply after each reload.

## 232. Measure before and after, with the same test (v0.2.89)

**What we built.** A Stress test: 20 survivors and 40 zombies for a minute, with the cost reported. Then three changes to how people get away in a crowd.

**What the test found.** The cost was fine. The behaviour was not. Joe, watching: "the amount of tripping was crazy. They kept running straight into others", and "pathfinding while theres a lot going on isnt very cohesive". No one-person test could have shown that: it only appears with many people at once.

**The idea: let the log count for you.** Every survivor already writes a line when they trip, shoulder past someone or pick a new way out. So the same test, run before and after a change, gives numbers to compare:

| Over two runs | Before | After |
| --- | --- | --- |
| Tripped over a person | 18 | 10 |
| Changed their way out | 248 | 172 |
| Got stuck | 7 | 1 |

**The changes, each a weight and not a rule.** The pick of a way out is a sum, in tiles. Two terms were added:

```lua
if turn == 0 then s = s + Flee.KEEP_W elseif turn == 1 then s = s + Flee.KEEP_W * 0.5 end
cs[m] = s + (DIRX[k] * crx + DIRY[k] * cry) * Flee.CROWD_W
```

The first favours the way they are already going. The second favours the way the people they see are running. Both are worth 2 tiles. A zombie in the way is worth up to 12, so it still wins.

**What went wrong.** The first fix for tripping barely helped. The rule said "someone as fast as me is not in my way". True for someone ahead going the same way. False for a sprinter coming head-on. The log showed it: the trips were sprinter into sprinter. The rule now asks which way they are going as well as how fast.

**Why a first fix that fails is still useful.** It ruled a cause out, and the same test showed it at once.

**Try it.** Press the Stress test (Invisible and god mode on), then in `HN_Flee.lua` set `Flee.KEEP_W = 0` and press it again. Count "picks the way out" lines in console.txt for each.

## 233. A name that is nearly right (v0.2.90)

**What we built.** Survivors now learn from shooting and loading. And six traits that did nothing (Dextrous, All Thumbs, Eagle Eyed, the axe man, Hemophobic, Marksman) now do what they do for a player.

**The idea: a table with two prices.** The game teaches a beginner much more than an old hand, and changes over at level 5. So each lesson is a pair, and one small function picks:

```lua
Learn.LOAD_XP = { insert = { 4, 1 / 3 }, round = { 4, 1 / 3 }, fill = { 2, 1 / 5 } }

local function byLevel(rec, id, two)
    if (Skills.level(rec, id) or 0) < Learn.GOOD_AT then return two[1] end
    return two[2]
end
```

`two[1]` is the first thing in the pair, `two[2]` the second. Racking a gun is not in the table, so it teaches nothing, and no code has to say so.

**Dice or average?** The game rolls: a round into a magazine teaches 4, one time in two. We add 2 every time. Over a hundred rounds it is the same, and it needs no dice.

**What went wrong.** Going through every trait, we found this in two older files:

```lua
if Traits.has(rec, "base:veryunderweight") then d = d * 0.6
```

The game's name has a space in it: `base:very underweight`. Lua does not complain. It looks for a trait nobody has, finds nothing, and says "no", every time. A misspelt name in quotes is never an error. It is just a rule that never happens.

**How we stop it happening again.** A check now reads our own files, picks out every trait name we ask for, and looks each one up in the game's list of 97. Putting the old spelling back makes it fail.

**Try it.** Stand near a survivor with a gun and press "XP x100" in the test window, then let them shoot a few zombies. Watch console.txt for "is now Aiming 1".

## 234. How long has this been going on? (v0.2.91)

**What we built.** A survivor at the last stage of thirst or hunger loses health, and dies of it in the end. A dead tired one sleeps where they are.

**The idea: ask the past, don't count.** Nothing ticks a "minutes without water" counter. We already keep "thirst was this much at that minute", and thirst climbs in a straight line. So we can work out when it crossed the last line, and how long ago that was:

```lua
function Needs.over(rec, kind, now)
    local nd = rec.nd
    if nd == nil then return 0 end
    local line = Moods.line(Needs.MOODLE[kind], 4)
    if Needs.value(rec, kind, now) < line then return 0 end
    local since = nd.at or now
    local m = Needs.minutesTo(rec, kind, line, since)
    ...
```

`since` is when the number was written down. `m` is how long after that it reached the line. Everything after that counts. It gives the same answer whether the game asks every minute or once after ten hours.

**What went wrong, three times.**

1. *Smeared.* Asked once after 100 minutes, the first version spread the last 40 minutes of damage over all 100. In between, the body healed. The total came out a third too small. Now each step asks how much of itself lies past the line.
2. *The wrong clock.* The death said "of their wounds", not "of thirst". The code that names the cause read the clock again by itself, and got a different "now" from the code that did the sum. Now "now" is handed along:

```lua
Health.checkDeath(rec, now)
```

3. *The wrong race.* The test starved a copy to time it, and the copy died of thirst after 31 hours. Of course it did: nobody had given it water. The test holds its thirst at zero now.

**A guess the game corrected.** The plan said a starving person cannot sprint. We read the game's own rule for sprinting before writing ours: it asks about breath and what is in your hands, and nothing about food. So starving survivors can run, like you.

**Try it.** Stand by a survivor and press "Thirstier" until it says Dying of Thirst. Watch console.txt for "is dying of thirst: health 75 of 100". Then lead them to a tap.

## 235. "Enough" without a number (v0.2.92)

**What we built.** Survivors carry food and water, and use what is on them before they go looking.

**The idea: each one is worth a bit less than the last.** How many apples should a survivor take? A rule like "take 5" makes everybody the same. Instead every apple has a worth, and the worth shrinks with what they already have:

```lua
v = f * Pack.FOOD * math.exp(-food / Pack.FOOD_DAY)
```

`food` is what they carry already. `math.exp(-x)` is 1 when `x` is 0 and slides toward 0 as `x` grows, never quite getting there. So the first apple is worth a lot, the eighth hardly anything. On the other side is the cost, which goes the other way: every kilo is dearer when you are loaded:

```lua
return w * (1 + Pack.LOADED * r * r)
```

They take the apple while it is worth more than it costs. An ordinary person stops at about eight. Nobody wrote "eight". Make the food four times as heavy and they stop at two. Make them a careful person and they take more.

**Hooks again.** The carrying code knows nothing about food. It has an empty slot, and the new file puts a function in it:

```lua
Carry.readHook = function(item, e)
```

So the pack could be added without the old file learning what a bottle is.

**What went wrong.** The slot was first guarded the usual way: one error, and it is switched off for the session. But with 300 mods, one strange item would then have stopped every survivor from knowing what food is. Now a strange item is only itself a dead weight, said once by name, and all the others are still read.

**What only the game caught.** We asked a bottle for its "eating sound". In our checks every pretend item had that call, so all was well. In the game only food has it, and every bottle threw an error. The survivors still drank, and the test in the game still said PASS. Three things changed: we ask the bottle's own container for its drinking sound, the pretend bottle now throws just as the real one does, and the test in the game says FAIL if anything it handed out could not be read cleanly. A stand-in that is kinder than the real thing hides mistakes.

**What the tests missed.** While someone is taking things along they must not wander off for a smaller need. There is a line for that:

```lua
and not (g ~= nil and g.stage == "pack") then
```

To prove a check is worth having, we break the code on purpose and see if it notices. We took this line out, and every check still passed. None of them had a survivor who was also a little thirsty. We added one, broke the line again, and four checks failed. A line no check covers is a line somebody can delete without knowing.

**Try it.** In `HN_Pack.lua` change `Pack.FOOD = 9` to `30` and press the Pack test. The answer ends with how many apples they would take from an endless cupboard. Then try `3`.

## 236. A button for the scene you can't wait for (v0.2.93)

**What we built.** Two test buttons: one hands the nearest survivor an empty bottle, the other a can of beans and an opener.

**Why.** Joe asked how to force a survivor to pick up a bottle. You can't: picking up is their own choice, and they may be busy, far off, or have enough. Waiting for luck is a bad test. So the button skips the choosing and sets the scene.

**The idea: a table that holds the choices.** One function does both jobs. What differs is only a list:

```lua
RT.HAND = { bottle = { "Base.WaterBottle" }, can = { "Base.TinOpener", "Base.TinnedBeans" } }
```

A third button would be one more entry here and one line in the window, with no new code.

**Watch out for.** The game fills a new water bottle by itself. Handing over "a bottle" would have given a full one, and nothing to test. The button empties it first.

**Try it.** Add `snack = { "Base.Apple" }` to the table, then copy the `giveBottle` line in the window file as `giveSnack`.

## 237. PASS, and nothing to see (v0.2.94)

**What we built.** Survivors now make the player's moves when they eat, drink, fill a bottle and open a can. Someone asleep on the ground lies on the ground.

**What went wrong.** Joe's test: the Drink test said PASS, but he saw no animation. Both were true. The thirst went down, the bottle got filled, and the survivor stood there like a post. The test only asked about the numbers. The Dead tired test said PASS too, and the sleeper was floating.

**How we found the floating.** An animation clip is a text file with the place of every bone. We added the bones up and looked at how high the hips are. The bed pose: 0.41. The game's own pose for sleeping on the ground: 0.10. The bed pose has the height of the bed built in, so without a bed it hangs in the air. That meant a sleeping bag was wrong too, before anyone had seen it.

**The idea: let the animation tell the code it played.** Each rule file has an event a quarter of the way through:

```xml
<m_ParameterValue>HNMealPlayed=true</m_ParameterValue>
```

The code clears that before it starts and reads it at the end:

```lua
played = m.body:getVariableBoolean(Meal.PLAYED_VAR) == true
```

If the game never loaded the file, nothing sets it, and the test now says FAIL. The three moves of lying down work the same way: the end of each one names the next, so the code starts the first and the rest follow.

**A table instead of a pile of ifs.** The game gives each food a word for how it is eaten. We look the word up:

```lua
local move = Meal.EAT[t] or "eat"
```

The `or "eat"` matters with 300 mods: a word we have never heard of gives plain one-handed eating, not an error.

**Watch out for.** The thing in their hand is a copy made for show. The real one stays in the cupboard until it is eaten. If a zombie turns up half way, there is nothing to put back.

**Try it.** In `HN_Meal.lua` change `eatsmall = "small"` to `eatsmall = "pizza"`, reload the world, and watch someone eat berries like a slice of pizza.

## 238. Close enough for what? (v0.2.95)

**What we built.** Survivors step right up to the sink, and keep facing it while they drink.

**What went wrong.** Joe: "they dont get close enough" and "he turned to look at me and it threw off the immersion". Our walk says "arrived" up to a whole tile early. For "go to the kitchen" that is right: nobody needs an exact spot in a kitchen. For a sink it is a person drinking out of thin air.

**The idea: one number can't serve two jobs.** We left the walk's number alone and added a last step with its own:

```lua
return p.x + 0.5 + dx * Goals.REACH, p.y + 0.5 + dy * Goals.REACH
```

`p.x + 0.5` is the middle of the sink. `dx` and `dy` say which side they stand on (one is 0, the other 1 or -1). So the spot is always straight in front, 0.78 of a tile from the middle.

**Ask before you turn someone.** Two different files turn survivors: the one for eyes and the one for ears. Neither should know about sinks. Both now ask one question:

```lua
HN.Goals.fixed(st)
```

If something else ever needs a survivor to hold still, only that one answer changes.

**What we nearly got wrong.** At first every zombie groan broke off the drink, and the drink then started over. A zombie groaning down the road every few seconds would have kept them thirsty for good. Now they look up once per drink. When you let something interrupt a job, ask what happens if it interrupts forever.

**Pictures.** The game was full screen, and our screenshots from outside only showed the loading screen. The game can take its own: `getCore():TakeFullScreenshot("name.png")`. The self-running tests can now do that with `shot:name`.

**Try it.** In `HN_Goals.lua` change `Goals.REACH = 0.78` to `1.2`, reload the world, press the Drink test and watch the gap.

## 239. What the game allows is not what people do (v0.2.96)

**What went wrong.** Joe read "sits down in the toilet to sleep" and asked: "whyd she sleep on the toilet? there should be some logic to that". The game marks everything a player may sleep on with one flag: beds, but also toilets, bar stools, swings and tables. For a player that is fine, the player knows better. Our survivors took the flag at its word.

**The idea: a rank instead of a yes or no.** The old question was "is this a bed?". The new one is "how good a bed is this?":

```lua
if named(n, Places.NOT_TO_SLEEP) then return nil end
if named(n, Places.TO_LIE_ON) then return 2 end
```

3 is a bed, 2 a couch, 1 a chair, and `nil` means nobody would. While they go through a house they keep the best one so far in mind, and only a better rank replaces it.

**Two numbers in one.** A bed far away or a chair right here? A chair counts as 15 tiles further off for each rank it is short. So distance and comfort can be compared, and a bed at 30 tiles beats a chair at 10, but a bed at 45 does not.

**Watch out for.** Order matters in a list of ifs. A bar stool is called "Bar Stool", a waiting room chair "Chairs". We ask "never" first, then "couch", then "chair", so a thing with two matching words gets the answer we want.

**Try it.** Add `"bench"` to `Places.NOT_TO_SLEEP`, and see who still sleeps in the park.

## 240. What am I short of? (v0.2.97)

**What we built.** Survivors with nothing to do look ahead. They go through houses for food, water, a weapon, bandages and rounds, and stop when they have enough.

**The idea: adding up reasons without going over the top.** Being short of water is a reason to go out (0.9). So is being short of food (0.8). Add them and you get 1.7, more than "completely". So we multiply what is left over instead:

```lua
left = left * (1 - v)
```

Start with `left = 1`. Water leaves 0.1 of it, food then leaves 0.02. How much they want to go is `1 - left`: 0.98. Every reason counts, and it never passes 1.

**Reuse beats rewriting.** The new goal has hardly any code for walking, searching or choosing. The search through a house was there already, for food. We only told it to look for a new kind of thing, and gave that a test:

```lua
Places.TEST.supplies = function(obj, rec)
```

And what is worth taking? Each module already answers that for things lying on the floor. We ask the same question of things in a cupboard.

**What the check caught.** Stocking up must never come before hunger. The first line of hunger scores 30, and we capped stocking up at 29. But whoever is already at something gets 3 extra so they do not dither, and 29 + 3 is 32. A Peckish survivor kept on shopping. When you set a limit, look for everything added after it.

**Planted mistakes.** We broke the code in twelve places on purpose. Five of the breaks went unnoticed at first. One of them let survivors take things too heavy to carry. Each now has its own check.

**A tidy test save.** Joe: "brother why are so many npcs spawning". Every self-run left its people behind in the test copy, up to 38. A run now takes them out before it closes.

**Try it.** In `HN_Stock.lua` change `Stock.DARK = 12` to `0` and watch who goes out at night.

## 241. Letting the numbers make the list (v0.2.98)

**What we built.** Survivors look for a backpack, wear it where you can see it, and change it for a better one.

**The idea: don't write the hierarchy down, work it out.** Joe asked for a bag hierarchy. We could have typed a list: satchel, school bag, hiking bag. But there are about ninety bags in the game, and more in mods. The game already knows how good each one is: how much it holds, and how much weight it takes off.

```lua
return e.cap * (e.wr or 0) / 100 - (e.w or 0) * Carry.WORN
```

A school bag holds 15 and takes off 70 percent: 10.5 kilos off your back, less its own 0.3. A military pack comes to 23. Sort by that number and the list writes itself, with a mod's bags in the right place.

**Clearly better.** They only change over when the new one is worth 2 more. Without that, two bags that are almost the same would have them swapping back and forth.

**What you see is what they have.** Some of the game's outfits come with a bag drawn on, and until now that was only a picture. Now whoever is dressed with a bag has it. And a bag is taken off the picture when they lose it. The test in the game looks at the body itself, and says FAIL if the bag is worn but not shown.

**Watch out for.** When a survivor dies, the game turns everything they are dressed in into things on the corpse. The bag is also on our own list of what they carry. Without care there would be two bags. So the picture comes off first.

**What the planted mistakes found.** We took out the "2 more" rule and every check still passed: we had tried a much better bag and a worse one, but never one that was only a bit better. Test right next to the line, not only far on both sides of it.

**Try it.** In `HN_Bag.lua` change `Bag.BETTER = 2` to `0`, put two duffel bags on the floor and see how fussy they get.

## 242. A pull that changes with the clock (v0.2.99)

**What we built.** Survivors choose a home, go back to it at dusk, and shut it up for the night.

**The idea: a few points and a line between them.** How much do they want to be home? Nothing at noon, a lot at night, something in between at seven. "After 21:00: go home" would send everybody off in the same second. So we wrote down a few points and let the code draw the line:

```lua
Home.PULL = { { 0, 50 }, { 5, 50 }, { 7, 0 }, { 17, 0 }, { 21, 40 }, { 23, 50 }, { 24, 50 } }
```

For any hour in between it takes the right share of the way from one point to the next. At 19:00 that is 20. This trick fits anything that changes smoothly, and to tune it you only move the points.

**One scale for everything.** The pull is on the same scale as hunger, thirst and sleep. So nobody had to write "but not if they are hungry". Hungry is 60, the pull is 50 at most, and 60 wins.

**Looking while doing something else.** To judge a house they must know if it has a bed. But they had just been through every room looking for food! So the search now has an empty slot where another file can listen in on what is seen:

```lua
Places.noteHook = function(rec, o, sq)
```

No second walk through the house.

**What the check caught.** A tap at home should be preferred over one next door. We first asked "is it nearer than the best so far?" and only then took off the bonus for home. So the home tap was thrown out before its bonus counted. The order of two lines was the whole mistake.

**What only the game caught.** The test told one survivor it was ten at night, and she did everything right. Then she went shopping, because for the rest of the mod it was noon. When a test bends one thing, look for everybody else who reads it.

**Try it.** In `HN_Home.lua` change `{ 17, 0 }` to `{ 12, 0 }` and see who goes home after lunch.

## 243. What they think is in the cupboard (v0.2.100)

**What we built.** Survivors keep food at home. They put away what they can spare, go there when they are hungry, and go out again when it runs low.

**The idea: keep what they know apart from what is true.** The apples are real, in a real cupboard. Take them and they are gone. But the survivor who owns them is three streets away and cannot know that. So there are two numbers: what is really in there, and what they last saw:

```lua
rec.home.box.food, rec.home.box.at = v, Places.now()
```

It is only brought up to date while they stand at the cupboard. If you rob them, they come home hungry, open it, and find out then. That small gap is what makes them feel like people.

**Sorting by two things.** What stays in the pocket and what goes home? What goes off first stays. If two things keep as long, the one that is lighter for what it fills:

```lua
if a.d ~= b.d then return a.d < b.d end
return (a.e.w or 0) / a.f < (b.e.w or 0) / b.f
```

The first line decides whenever it can. Only a tie gets to the second.

**A loop we saw coming.** Out shopping, they carry extra food for the larder. Standing at their own larder after a meal, the same rule would have them take it all out again, carry it round, and bring it back. So the "carry extra" rule is switched on for one question only, and off again straight after.

**What the planted mistakes found.** We let survivors raid their own larder, and no check noticed: the pretend cupboard was empty at that moment, so there was nothing to raid. A check that cannot fail tells you nothing.

**Try it.** Press the Larder test and take the apples out of the cupboard yourself before they get hungry. See what they do.

## 244. The same luck at any speed (v0.2.101)

**What we built.** Survivors take out bullets, disinfect, stitch and splint their wounds. A wound that is neglected can go bad.

**The idea: turning a dice roll a frame into one a minute.** The game rolls for a wound going bad on every frame: 1 in 10000, say. We don't want to do anything every frame. But one roll a minute at the same odds would almost never hit. So we ask: what are the odds that at least one of all those rolls would have hit?

```lua
return Health.roll01() < 1 - math.exp(-Health.BAD_RATE / n * u)
```

`Health.BAD_RATE / n` is how likely it is in one tiny step, `u` is how many steps have gone by. `math.exp(-x)` is the chance that nothing happened in all that time. One minus that is the chance that something did. One roll, the same luck, whether a minute has gone by or a day.

**One list of what to do next.** Treating a wound takes several steps, but there is no script that says "first this, then that". Each time they are done with something, they look at the wound again and pick the first thing on the list that it needs and that they can do. A bullet out leaves a deep wound, so the next look says "disinfect", then "stitch", then "bandage". If they are chased off half way, nothing breaks: the next look starts from whatever the wound is like then.

**What we got wrong.** A dead survivor's bag had a blue pen in it that was never theirs. The first guess was that the game puts a pen in every new school bag. We "fixed" that, wrote a check for it, the check passed, and in the game the pen was still there. The guess was wrong: the game adds loot to bags on corpses. So we took the fix out again. A fix that changes nothing is not a fix, however good the story behind it.

**Try it.** In `HN_Treat.lua` change `Treat.FAINT = 40` to `100` and press the Treatment test. They will bind the wound before they do anything else.

## 245. Two numbers instead of one (v0.2.102)

**What we built.** Bad water, raw meat and rotten food make survivors ill. They only touch them when they are desperate. Ill, they throw up and lie down until it has passed.

**The idea: a cause and an effect are two numbers.** The game keeps `p`, the poison that is in them, and `f`, how sick they feel. While there is poison, it goes down and the sickness goes up. When the poison is gone, the sickness goes down too. That is why you feel fine after a bad meal, get worse for hours, and then get better:

```lua
f = math.min(100, f + Ill.GROWS * (2 + k) * d)
```

`k` is the poison divided by ten and rounded, so the more poison, the faster it gets worse. It changes in jumps: 3, then 2, then 1. The game adds it up on every frame. We don't: between two jumps the line is straight, so we go from jump to jump. Five or six sums cover a whole day.

**A loop that can't get stuck.** A loop that walks from jump to jump has to move every time. If the poison is exactly 25, "go down to 25" is no step at all, and the loop would never end. So right on a jump we take the next lower one:

```lua
if p <= edge then k = k - 1 end
```

We planted that mistake to see: the check hung for good. In the game that would be a frozen screen.

**What we got wrong.** We had said that a wound gone bad would make them ill. We read the game, and it has no such rule: a bad wound only hurts. We also wrote that sleep always beats the poison. A check that did the sum said no: it makes up for about half of it when there is a lot.

**Using what was there.** A survivor who wants a bed notes a chair on the way and settles for it if there is nothing better. Bad water is the same: note it, look on, settle for it. One rule, now used three times.

**Try it.** In `HN_Ill.lua` change `Ill.LINE` for thirst from `0.70` to `0.25` and make someone Thirsty with no tap about. They will drink from a puddle and be Queasy by evening.

## 246. The same life, written down (v0.2.103)

**What we built.** Survivors far away eat what they carry, go to real houses, find real loot, choose a home and put food by. None of it is walked or drawn. When you come near, they are there in person, with all they own.

**The idea: ask the rule, not the world.** Near you, "are they hungry, what do they eat, what is worth taking" are questions about a person. Only "where is the cupboard" is about the world. We had kept those apart, so far away we could call the very same functions:

```lua
local e = HN.Pack.food(rec, dares)
local text = e ~= nil and HN.Pack.eat(rec, e) or nil
```

This is the line that feeds someone 300 tiles away. It is also the one that feeds the person next to you. If we make eating better, both get it.

**A clock that can run ahead.** To test two days of life in one press, we don't wait two days. Every part of the mod asks one function what time it is, and that function adds a number:

```lua
function HN.worldMinutes() return getGameTime():getWorldAgeHours() * 60 + HN.shift end
```

The test turns `HN.shift` up an hour at a time, lets everyone live that hour, and sets it back to 0. The real clock never moves.

**What we got wrong.** The first run said PASS and then threw the game back to its menu. We let the game fill a made-up fridge. The food in it asked its fridge "are you plugged in?", on every frame, and there was no fridge. Our own code was long finished by then, so our safety net could not catch it. Now everything is taken out of the made-up cupboard at once, and off the game's list of things that change by themselves. Look at what happens after your test says PASS.

**Going through a house bit by bit.** Twelve cupboards at once took up to 14 thousandths of a second: one stutter, on a good PC. Now it is two cupboards at a time, four times a second. The same work, and nobody feels it.

**Try it.** Press the Far test on the Needs page and read the console. Then change `Paper.REACH = { 60, 120, 240 }` in `HN_Paper.lua` to `{ 30 }` and press it again. See who goes hungry first.

## 247. Watch a whole day (v0.2.104)

**What we built.** One button that checks every sum of needs, health and survival on the game's real things. Another that makes twelve survivors, puts the game on fast forward, and watches them for a whole day.

**Why, when every test already passed?** Each of our tests looks at one thing, for a minute. Faults that sit between two things don't show there. The first full day found a survivor climbing onto a dresser under a window that would not open, stepping off, and climbing on again, for as long as anyone looked. Each step off counted as a fresh walk, so "how often have I been stuck" started at 0 every time:

```lua
if rec.goalX ~= nil then st.bad, st.retries = st.bad or bad, retries end
```

Now the walk goes on as the same walk: what they learned on it, and how often it failed, is kept.

**Two rules that chase each other.** Someone very tired and very hungry, with no food anywhere, lay down, woke a minute later "too hungry to sleep", found that there was nothing to be done about it, and lay down again. All night. Both rules were right on their own. The trouble was that they asked different questions. Now both ask the same one:

```lua
if Goals.pressing(rec, st, nowMin, x, y) then return Goals.LIE end
```

*Is something pressing, and can something be done about it?* If you find two rules undoing each other, look for the one question both should be asking.

**Someone else's eyes.** We had the code read by two readers who had never seen it, and asked them only for faults a player would meet, with proof. They found twenty-two. One of them: the rule that empties houses would also have emptied the pockets of a dead survivor. We had written that rule the same day and were sure of it. Being sure is not the same as being right, and it is hardest to see in what you have just made.

**A test that was too strict.** The second day failed because one man "never slept". He was the kind who needs little sleep. Half the people going hungry is our fault; one who finds no food, or stays up, is just a person.

**Try it.** Stand near some houses, god mode and Invisible on, and press the Day test on the Tools page. Go and make a coffee. Then read the lines that start with DAY TEST.

## 248. A window that lets go (v0.2.105)

**What we built.** Face a survivor and three small buttons show above the hotbar. Press T: they stop, turn to you, and a window opens with their face, what they say, and what you can say back. Three looks, picked in the options.

**The idea: a promise that runs out.** While you talk, the survivor stands still. Who tells them to go on? The window, when it closes. But a window can vanish without closing: an error, another mod, a loading screen. Then they would stand there for good. So the window does not say "stay". It says "stay three more seconds", and says it again every second:

```lua
function Talk.renew(id)
    local st = HN.RT.walk[id]
    if st == nil or st.talk == nil then return false end
    st.talk.till = HN.now() + Talk.HOLD_MS
    return true
end
```

Nobody has to remember to let them go. If the window is lost, the promise runs out by itself. In the game that took 3.4 seconds.

**A look is a table.** The window holds no colours. It asks the look, and a look is a list of them:

```lua
rowHot = { 0.886, 0.439, 0.173, 1 }, textHot = { 0.110, 0.075, 0.035, 1 },
```

Red, green, blue, and how solid it is, each from 0 to 1. The same window draws itself from any of the three tables, so changing the look is changing which table it reads. A fourth look is a fourth table, and no new code.

**Who are you facing?** Not simply the nearest: someone at your elbow would win over the person you are looking at. So being off to the side adds tiles:

```lua
local score = d + Talk.SIDE * (1 - cos)
```

`cos` is 1 straight ahead and 0 side on. The lowest score wins. We first *multiplied* the distance. That looked just as good, and failed in the game: half a tile times anything is still very little, so the person at your elbow won after all.

**What went wrong.** The first run in the game said nothing useful: the survivor it made was one of the one in ten who are hostile, and she refused to talk. She was right, and the test was wrong. Dragging had a real fault: pulled off the edge of the screen, the window came back, but the spot it remembered was the one off the screen. Now it is put back first and remembered after.

**Try it.** In `HN_Style.lua`, in the "sleek" table, change `rowHot` to `{ 0.20, 0.60, 0.45, 1 }` and reload the world. Your pick is green. Change it back when you miss the orange.

## 249. Forty people looking at each other (v0.2.106)

**What we built.** Survivors see each other. They look round at someone close by, take fright when they see someone running for their life, pass over a house someone else is searching, and learn whose home is whose by seeing them in it.

**The trouble: pairs.** Ten people make 45 pairs. Forty make 780. If everyone looked at everyone every second, the wall checks alone would choke a weak PC. Four things keep it small:

```lua
if ab then sees(ia, ib, A, B, d2, now) end
if ba then sees(ib, ia, B, A, d2, now) end
```

First, **one look serves both**. If no wall stands between Ann and Bert, none stands between Bert and Ann. Second, far pairs are looked at less often. Third, sums come before questions: who is too far or facing away is worked out on paper, and the game is only asked about walls for the pairs that are left. Fourth, there is a number of questions a turn, and the rest wait:

```lua
if left <= 0 then
    Meet.count.waits = Meet.count.waits + 1
    return false, left
end
```

The pair that had to wait is the first one asked next time. That detail matters: start from the top each time, and the people at the end of the list would be blind for ever.

**Fear spreads, knowledge does not.** Seeing someone run frightens you, and you look where they came from. You don't get told what is there. You have to see it.

**What went wrong.** An old check failed, about two joggers bumping into each other. Nothing was wrong with the joggers. Both test people had been given the same name by chance, so "Tom Hale shoulders past Tom Hale" could not say who did it. The check now names them Ann and Bert. When a check looks for a name, make sure the names differ.

**Try it.** In `HN_Meet.lua` set `Meet.LINES = 1` and press the Stress test on the Tools page. Compare "meet.look" in the job timings with 3.

## 250. One number, many reasons (v0.2.107)

**What we built.** A stranger sizes you up. Walk over with empty hands and most let you come fairly close. Walk over with an axe held up and they tell you to put it away, or leave.

**The idea: add up reasons, then draw lines.** There is no list of cases ("if axe and night and hurt then ..."). That list would never end. Each thing that shows adds its own bit to one number:

```lua
if s.creep then v = v + add(Stance.CREEP, "creeping about") end
if d < 2 then v = v + add(Stance.TOP, "right on top of them") end
```

Then three lines turn the number into what they do: under 10 at ease, under 35 wary, under 60 they keep away, over that alarm. A new reason is one more line of code, and it works together with all the old ones by itself.

`add` also keeps the words. So the test window can say *why*: "a stranger, a gun in the hand, held up". A number that can't explain itself is very hard to put right.

**Nobody gets a label.** You asked for 5 open people in 30, 14 wary ones and so on. We don't roll "this one is open". People are born with trust, kindness, caution and so on, and we placed the lines so that the mix comes out as you chose. A check makes 6,000 people and counts them: 5.2, 13.9, 7, 3 and 1.

**What went wrong.** You put the axe away, they said "that's better", and in the same breath told you to stop there. Two rules, each right, one after the other. Now they give you half a minute after you do as they ask. People do that too.

**Try it.** In `HN_Stance.lua` change `Stance.RAISED` from 20 to 60 and reload. Point a weapon at the friendliest person you can find.

## 251. Who is the mouse on? (v0.2.108)

**What we built.** Point at a survivor near you: "Stranger". Ask them their name in the talk window, and from then on it is their name.

**The idea: turn it round.** The mouse is a spot on your screen. A survivor stands on a spot in the world. The game can turn a world spot into a screen spot, so we ask that, for each person near enough, and see whether the mouse is inside a box the size of a person there:

```lua
local sx, sy, size = Tag.onScreen(body)
local dx, up = math.abs(mx - sx), sy - my
if dx <= Tag.HALF * size and up >= -10 * size and up <= Tag.HIGH * size then
```

`up` is their feet minus the mouse, because on a screen y grows *downward*. `size` gets smaller as you zoom out, or the box would be bigger than the person.

**Who knows what, kept where?** That you know somebody's name is a fact about you. But it is kept with them: `rec.told[your name] = true`. They told you. When they die, the note goes with them and nothing is left lying about.

**The tag must not be in the way.** It is a small window of the game's, and windows catch clicks. One line tells it not to: `b:setWantMouseEvents(false)`. Without it you could not click on whatever is behind somebody's name.

**Try it.** In `HN_NameTag.lua` change `Tag.NEAR` from 5 to 30 and reload. Now everybody you point at is "Stranger". See whether you like the street better with the words or without.

## 252. Love, fear and need (v0.2.109)

**What we built.** Survivors remember the good as well as the bad. Kill a zombie that was after someone, where they can see it, and they think better of you. Do it a few times and they let you come close with an axe in your hand.

**The idea: write down what happened, work out what it means.** We don't store "trust: 42". We store the deed: how much, and when. Trust is worked out each time somebody asks:

```lua
local v = Bond.rest(rec) + Grudge.goodLevel(rec, who, now) - Grudge.level(rec, who, now)
```

Their own nature, plus the good, less the bad. Nothing has to tick down for a thousand people. `goodLevel` looks at the clock and says how much is left. And if we change our minds about what trust is, every old save is right at once, because the deeds are still there.

**Three reasons, not one.** Rick, Negan and Jesus all have people who stay. If we had one number, those three would look the same. So love, fear and need are three sums over the same memory. Knock the scary one down, and fear drops to less than half on the spot, while love would not have moved.

**Small things that add up.** Time spent together gives a tiny bit every few minutes. For grudges, anything under 1 counts as gone. With that rule here the tiny bits would vanish before they could pile up, and you could live beside someone for a year and stay a stranger. So good things have their own, much lower, line. When you add up small things, look at what you throw away.

**What went wrong.** Someone you had cut, and then made it up to, was scratched by you later. Asked why they were angry, they said "a cut". The memory kept the *worst* thing as the reason, even after that was mended. Now, once a grudge is over, the next one starts with a clean reason. A check that asks "and why?" found it.

**Who started it.** Somebody comes at you, you hit back, and a third person sees it. If they saw the start, they don't blame you. If they came round the corner a second later, they do. That is not a fault. They only know what they saw.

**Try it.** In `HN_Grudge.lua`, in `Grudge.DEEDS`, change the `v = 15` of `saved` to 60, reload, and save somebody once. Then point at them with a weapon out.

## 253. A conversation is data (v0.2.110)

**What we built.** The talk window now offers what is true. Someone hungry: "You holding up all right?" comes first, and they say they are starving. Rain: you can talk about the rain. Nothing in their hand: nobody asks about their axe.

**The idea: write talk in one place, run it in another.** Not one spoken word is in the code. The talk is in the `writing` folder, in files made to be read:

```
thread dead
  ask   Seen any of the dead round here?
  press 20 if dead.near
  step start
    they some if dead.near
    they quiet
```

The code only knows how to follow such a thing: is this fact true, what do they say, what can you answer. Ten threads or three hundred, the code stays the same size.

**Facts are questions with a name.** `dead.near` is one small function:

```lua
Thread.facts["dead.near"] = function(c) return Thread.dead(c) > 0 end
```

The table `Thread.facts` maps the name to the function. The writing says the name, the engine looks it up and calls it.

**A checker, before the second thread.** In your earlier mod, 38 of 73 talks could never show, because they waited for something nothing ever set. Nobody noticed, because a thing that never happens makes no noise. So a tool reads all the writing and refuses to build if anything is wrong: a fact that doesn't exist, a step nothing leads to, a question without an answer. On its very first run it found two lines I had written twice.

**What went wrong.** A comment in the middle of a line. In Lua, `--` turns everything after it into a comment, to the end of the line, code included. An `end` disappeared that way and the file no longer loaded. Comments go on their own line, or at the very end.

**Try it.** Open `writing/now.txt`, find `words hungry`, and change one line after `plain`. Run `lua5.1 tools/talk.lua`. Then write one that is far too long and run it again.

## 254. Listening in on the game (v0.2.111)

**What we built.** Hold Q and wave at a survivor: if they see it, they are a little easier with you and may wave back. Stop, come here, thanks, an insult, hands up: each means something to them now.

**The idea: wrap a function.** The wheel belongs to the game, and it never tells anybody which sign you picked. But in Lua a function is a value in a table, so you can put your own in its place and call the old one from inside it:

```lua
local own = ISEmoteRadialMenu.emote
function ISEmoteRadialMenu:emote(sign)
    own(self, sign)
    HN.tryOnce("signs.wheel", HN.Signs.fromPlayer, self.character, sign)
end
```

`own` remembers the game's function. Ours runs it first, so the wheel works as ever, and then passes the news on. Three habits keep this safe: call the old one always, call it first, and never let a fault in our part reach the game (that is what `HN.tryOnce` is for).

**Wrapped once.** If the file were loaded twice, `own` would be our own function, and every sign would be told twice. A small mark on the table (`hnWrapped = true`) says it is done already.

**Weighed, not obeyed.** A sign is only news. What comes of it depends on what they make of you: "come here" from a stranger gets a shrug, from somebody who saved their life it brings them over.

**What went wrong.** The test failed on "a friend comes over", and the mod was right. In tests I replace the dice so that they always fall the same way. Mine always fell on 0, and 0 stands for the corner square that the search for a free spot leaves out. So it tried the same bad square 24 times. When you fix the dice, pick a throw that can really happen.

**Try it.** In `HN_Signs.lua`, `Signs.TRUST = 12` is how much somebody must trust you to come when beckoned. Set it to 0 and beckon a stranger who is at ease with you.

## 255. One set of rules, any pair of hands (v0.2.112)

**What we built.** You can hand things to survivors, treat their wounds, and be treated. They do both for each other.

**The idea: ask through a small table of functions.** A survivor already knew how to treat their own wounds. The rules asked the survivor straight out: what do you carry, how good is your First Aid. For treating somebody else, the wounds belong to one person and the bandages to another, and one of the two can be you, with real items in place of our entries. Copying the rules three times would have been three places to fix every mistake. So the rules now ask "the hands":

```lua
return {
    doc = Skills.level(rec, Treat.SKILL) or 0,
    best = function(score) return Carry.best(rec, score) end,
    drop = function(e) return Carry.drop(rec, e) end,
}
```

Your hands are a table with the same names in it, but `drop` takes a real item out of your real bag. The rule that says "bandage it" calls `H.drop(t.e)` and never knows which it was talking to.

**Why it works.** In Lua a function is a value like a number. A table with functions in it is a small promise: "whoever I am, you can ask me these things". The functions remember `rec` from where they were made (that is a closure), so nobody has to pass it along.

**What went wrong.** Life far away (survivors with no body) called the old functions directly, in another file. The test for it broke at once, which is what it is for. And "no use to me" was the answer of somebody with six days of food to a loaf of bread. True to the number, not to people: a full larder now still wants it a little.

**Try it.** In `HN_Give.lua`, `Give.PROUD = 60` is the pride from which somebody starts to turn down what they hardly need. Make it 0 and reload the world: nearly everybody who is not in need says they get by on their own.

## 256. Following footsteps (v0.2.113)

**What we built.** Ask somebody along and they weigh it. If they come, they keep up with you, wait when asked, and leave when nothing holds them any more. Two survivors can do the same with each other.

**The idea: a trail in a table.** The easy way to follow is "walk to where the other is, every second". Then everybody heads for one square, cuts corners into walls, and piles up in doorways. Instead we keep the last steps of whoever is followed, one tile apart:

```lua
if d2 >= 1 or t.z[n] ~= z then
    n = n + 1
    t.last, t.x[n], t.y[n], t.z[n], t.movedAt = n, x, y, z, now
end
```

A follower's place is a few steps back along it. The next one's is a few steps further back. Doors, corners and queues sort themselves out, because the ground they walk is ground somebody just walked.

**Old steps are thrown away.** `t.first` and `t.last` are two numbers that only ever grow. When there are 90 steps, the oldest is set to nil and `t.first` goes up by one. Nothing in the table is moved, so it costs the same on step 10 as on step 10,000.

**One sum, three questions.** "Will you come?", "are you staying?" and "do you leave?" are the same sum with a different line to cross. Joining takes 16, leaving takes dropping under 4. The space between is what keeps somebody from joining and leaving in the same breath.

**What went wrong.** The numbers were all fine and the picture was not: they stopped behind you exactly as told, in the doorway, and you were shut in. Survivors are solid here. So a step at a door is no place to stand, and if you walk into somebody you are with, they step aside.

**Try it.** `Party.GAP = 2.6` in `HN_Party.lua` is how far behind you they walk. Try 1.2, and see why people keep a little room.

## 257. A gate before the first blow (v0.2.114)

**What we built.** Survivors fall out with each other: over an old grudge, out of hunger, over somebody in their home, or because it is their nature. There is always a warning first, the rare few apart. The other one stands up to it, gives in, or goes.

**The idea: a state is a small table with a mode.** Somebody in a quarrel has one table on them, `st.feud`, and its `mode` says which part of it they are in:

```lua
st.feud = { w = w, mode = "warn", kind = kind, at = now, why = why }
```

Four times a second one function looks at the mode and hands over to one of three others: warning, fighting, or going away. Each of those may change the mode, or end it by setting `st.feud = nil`. This is called a state machine. Its strength is that a survivor is always in exactly one of these, so nobody can be running away and swinging at the same time.

**The gate is one line.** Every road to a blow goes through the same place:

```lua
if now - f.at < Feud.WARN_MS then return end
```

Before that many milliseconds have gone by, nothing below it runs. One gate is easy to test, and a check that takes the line out proves the test notices.

**Reusing what was there.** The odds are weighed by the same sum as when you hit somebody (`Defend.weigh`), and the swings, wounds and guns are the ones they already had. The new file is mostly about why and when.

**What went wrong.** The first real fight in the game: one of them charged, ran straight into the other, tripped over them, and the fight was over. The tripping rule was right, and so was running to a fight. Nobody had told them to slow down for the last steps. And a friend stood by and watched until somebody was hit, because only a blow was "news". Now the start of it is, too.

**Try it.** `Feud.FISTS = 20` and `Feud.ARMS = 40` in `HN_Feud.lua` are how deep a grudge must be for shoves, and for weapons. Set ARMS to 200 and every quarrel stays a matter of fists.

## 258. A group is a word on each of its people (v0.2.115)

**What we built.** People share a home. A friend asks another in, everybody who lives there has a say, and from then on they come back to one house, eat from one larder, bind each other's wounds and stand by each other. You can ask somebody to live with you, and be asked.

**The idea: keep it on the members.** There is no big object called "the group" that owns people. Each person carries one word, the name of their household:

```lua
function House.share(a, b) return a.hh ~= nil and a.hh == b.hh end
```

Two people live together when that word is the same. Moving out is `rec.hh = nil`, and nothing else needs to know. The list of who lives there is worked out by going over everybody once, and thrown away when somebody moves (`House.touch`). A list made from the truth can't disagree with the truth. A list you keep up by hand sooner or later does.

**Asking everybody.** `House.welcome` goes over those who live there and stops at the first who is against it. That is all "the wariest one counts" means: one no is enough, so there is no need to add anything up.

**Building on what was there.** The rules for helping, sharing food, standing by somebody and telling news all asked one question already: are these two together? That question got one more way to be answered with yes, and four systems knew about households without being changed.

**What went wrong.** The sum said people would move in with a perfect stranger if the house was good and they had none. My own test for "a stranger says no" caught it. A good roof counts, but the line is higher now, so it takes knowing somebody as well.

**Try it.** `House.LET = 12` in `HN_House.lua` is what everybody there must think of a newcomer. At 0 the door is open to nearly anybody. At 40 nobody gets in but heroes.

## 259. Weigh first, act once (v0.2.116)

**What we built.** Survivors talk to each other. Two who stand close and are at ease swap a few lines you can read as you pass. What they say is true, and what is news to the other one, the other one knows from then on: where the dead are, where a tap still runs, what you did for them or to them.

**The idea: a list of things that can speak for themselves.** Each topic is a small table with a function that says how much it presses right now, or nothing at all:

```lua
for i = 1, #T do
    local v, it = HN.tryOnce("chat.find." .. T[i].name, T[i].find, p)
    if v ~= nil and (bestV == nil or v > bestV) then best, bestV, bestIt = T[i], v, it end
end
```

The loop knows nothing about water or grudges. It asks every topic, keeps the one that presses most, and only then does anything happen. A new topic is one more table in the list.

**Two values from one function.** `find` gives back a number and the thing it is about (the very tap, the very person). The words and the news are made from that same thing later, so what is said and what is learned cannot differ.

**Hearsay has a ceiling.** What you are told counts for a third of what the teller feels, by how far you trust them, and it stops at 8. Being told ten times that somebody is bad makes nobody hate them.

**What went wrong.** The one who looked round first always began, even with nothing to say, while the other was bursting with news. Now both are weighed, and the one with more to say begins. And in the game nobody talked about you: two people talking look at each other, so neither "saw" you that second. They now go by having seen you within the last minute, as a person would.

**Try it.** In `HN_Chat.lua`, `Chat.EVERY_MIN` is how many game minutes the same two leave between talks. Set it to 20 for a very chatty town.

## 260. Ten thousand lines need a checker, not a careful reader (writing round 3)

**What we built.** The third round of writing: 147 conversations with the people you travel and live with, about 9,700 lines in eight voices. The game does not read them yet. First they go on a reading page.

**The idea: let the computer hold the rules it can hold.** Nobody can read 9,700 lines and notice that two are the same, or that one is too long for the bubble. A small loop can:

```lua
if seen[id] ~= nil then no(nil, key .. " is the same line as " .. seen[id] .. ": " .. w) end
seen[id] = key
```

`seen` is a table with the line itself as the key. Has this line been here before? One look, however many lines there are. That is the most useful thing a table does: it answers "have I seen this?" at once.

**What it cannot hold.** Whether a line sounds like a person. While reading samples I noticed the talkative people shouted all the time. Counting settled it: in two parts nearly every line had an exclamation mark, often three. Now there is one at most, in every other line, and they sound tired and chatty instead of cheerful.

**What went wrong.** The reading page stopped when an answer led on into another conversation. Clicking through some hundred made-up talks by script found it in seconds; by hand it might have been you who found it.

**Try it.** Open `writing/round3/home.txt`, change one line to the same words as another, and run `lua5.1 tools/talk.lua draft round3`. It names both.

## 261. Work on a list, not on the book (the terse voice, rewritten)

**What happened.** You marked the terse voice "makes no sense", and it was so: of its 3,708 lines, three in four were three words or fewer, and "A cough." only makes sense to whoever wrote it. All of them are now short whole sentences.

**The idea: take out only what changes, with what is needed to judge it.** A line can't be judged alone. So a small script pulled out each terse line together with the question it answers and what the careful voice says there. The rewriting was done on those lists, and a second script put the lines back in their places, one row per thought:

```python
if cur in N and re.match(r'\s+terse\s', l):
    if cur not in put: out.append('  terse     ' + ' / '.join(N[cur])); put.add(cur)
```

Nothing else in 15 files could be touched by mistake, and at the end the script checks that every new line found its place.

**The rule we kept from it.** Whoever hears only the question and the line must understand it. It stands in `writing/round3/HOW.md` now, for anything written later.

**Try it.** Pick any line in `writing/round2/help.txt` and read it to somebody together with the question above it. If they ask "what?", it is a bad line.

## 262. A price made of two people (v0.2.117)

**What we built.** You can swap things with survivors. A panel opens beside the talk with your things on one side and theirs on the other. No money: what a thing is worth is how much each of you needs it.

**The idea: count as you go.** One bottle of water is worth a lot to somebody thirsty. The fifth is worth much less. So the sum can't look at each thing by itself; it keeps a running count:

```lua
v = Give.short(rec, kind, net[kind]) * share
net[kind] = net[kind] - n
```

`net` starts at zero. Each bottle you put in makes them a little less short of water, and the next one is weighed by somebody who already has the first. What they give away goes the other way, in the same table. So trading water for water comes out as nothing, without a rule for it.

**All or nothing.** Before anything moves, every one of their things is made as a real item. If one can't be made, the swap stops there and nobody has lost anything. Check everything first, then change everything.

**What went wrong.** In the game the first click on Trade did nothing: the panel asks "is the talk window open with them?", and the talk had not told anybody yet that it was. The harness could not see it, because there the parts were tested one by one. And the once-a-second refresh drew the trade panel with the older panel's code; that one the window test caught.

**Try it.** `Trade.EDGE = 0.25` in `HN_Trade.lua` is how much more than even a stranger wants. Set it to 1 and everybody becomes a hard bargainer.

## 263. A promise is a small table with a date on it (v0.2.118)

**What we built.** What you say to a survivor counts now. Promise food and they expect it by tomorrow. Say you are alone with somebody behind you and they find out. Tell them where water is, and what they find there decides whether they believe you next time. You can demand, threaten, back off and say sorry.

**The idea: write down when, and look later.** A promise does not run a timer. It is written down once:

```lua
w.p = { k = k, at = now, due = now + Word.DUE }
```

Once a game hour somebody looks at the date: `if w.p ~= nil and now > w.p.due + Word.GRACE then broke(...) end`. Nothing runs in between, it works for people on the other side of the map, and it is saved with them for free, because it is only a table in their record.

**One place each thing comes from.** "You gave them something" already happened in one function, for the giving panel. One line there now also asks: was that what you promised? The same line in the trade. Nothing had to be found in ten places.

**What went wrong.** People you had wronged only a little would not talk to you at all, so nobody could ever say sorry. They listen now unless they hold a good deal against you.

**Try it.** `Word.SORRY = 8` in `HN_Word.lua` is how much a first apology takes off. With 40 everybody forgives you anything.

## 264. They come to you (v0.2.119)

**What we built.** A survivor who has something to say walks over, stops beside you and asks for a minute. Press the Talk key and they begin with it. Don't, and after a while they let it go, and remember that you turned away. Somebody standing with them may put a word in.

**The idea: ask the rare question last.** Going through every conversation they could start costs work. So the cheap questions come first, and most of the time one of them ends it:

```lua
if not Up.ON or not st.seesPlayer or st.toYou ~= nil or (st.upAt ~= nil and now < st.upAt) then return end
```

Four quick looks, once a second. Only somebody who sees you, is free, is near, is at ease and has not come lately gets as far as the real question.

**What went wrong.** Forty older tests failed at once: in their little worlds, survivors walked up to the player in the middle of other things. They were right to. Those worlds now switch it off, as they do with greetings.

**Try it.** `Up.EACH = 240` in `HN_WalkUp.lua` is how many game minutes one person waits before coming again.

## 265. Thirty thousand lines go in (v0.2.120)

**What we built.** All three rounds of the writing are in the game: 423 conversations, 29,675 lines, in eight ways of talking. Everybody has a past, a voice for life, and people they know. They remember where a talk was broken off, and they have had enough after a while.

**The idea: a number line instead of a clock.** You should not hear the same sentence twice in a week. Each wording you hear gets the next number:

```lua
t["#n"] = (t["#n"] or 0) + 1
t[key] = t["#n"]
```

When somebody wants to say goodbye, the wording with no number wins, else the one with the smallest. No dates and no timers: the smallest number is the one you heard longest ago.

**Measure, then write.** A small program talked to forty made-up people for a month. 18 of 100 lines came round again within a week, and nearly all of those were goodbyes: three per voice, said twelve times a day. Nine more goodbyes for each voice, and leaving out some between people who live together, and it is 3 in 100. Without the count I would have written the wrong lines.

**What went wrong.** One conversation has a step called "end". Lua keeps that word for itself, so the whole file refused to load. The builder now puts such names in brackets.

**Try it.** `lua5.1 tools/talksim.lua 30 12 40` runs that month again. Try 60 days.

## 266. A feeling is a number that somebody forgot to look at (v0.2.121)

**What we built.** Survivors get bored, unhappy and stressed by the game's own rates for a player. On top of that come loneliness and grief. Somebody bored or alone too long goes and sees a friend. And what you say about people comes back to you.

**The idea: work it out when asked.** Nobody counts a survivor's boredom up every frame. It is a number and the time it was last worked out:

```lua
Mood.pass(rec, mins, { idle = idle, inside = not body:isOutside(), near = near, liked = liked, scared = ... })
```

Every fifteen seconds the minutes gone by are added in one go. Grief isn't even that: it is worked out from the day of the death each time somebody asks, with one formula that halves it every five days.

**What went wrong.** The test in the game failed: bored, a friend five tiles off, and nobody moved. It had become night, and nobody goes visiting at night. The rule was right and the test was wrong.

**Try it.** `Mood.HALF` in `HN_Mood.lua` is how fast grief fades. Make it a day, and see how quickly people get over things.

## 267. Life goes on where you are not (v0.2.122)

**What we built.** People you can't see meet, help, rob, move in with each other and fall out. Once a game hour, with dice, by the same natures and memories as near you.

**The idea: look at every pair once.** Eight people make 56 pairs if everybody looks at everybody. Half of those are the same pair seen from the other side. One small compare leaves them out:

```lua
if id > rec.id and free(o) and ... then
```

Only the one whose name comes first in the alphabet asks. The other never has to.

**What went wrong.** In the test one of the eight died of a scratch in the middle of the month and went on meeting people. Far away somebody sees to wounds every hour; the test had left that out. Now it checks that a person is still there before asking what they do next.

**Try it.** Press "Neighbors test" on the Company page a few times. It is another month each time.

## 268. From the couch, and one press for everything (v0.2.123 and 124)

**What we built.** Two self-tests that ask the game and every conversation whether all is well, and controller support for the talk, the swap, giving and wounds.

**The idea: stand behind the game, not in front of it.** The game has a function that decides what the A button does. We keep it, call it first, and only then look whether there is something for us to do:

```lua
local own = ISButtonPrompt.getBestInteractButtonAction
function ISButtonPrompt:getBestInteractButtonAction(dir)
    own(self, dir)
    HN.tryOnce("pad.prompt", Pad.prompt, self)
end
```

If the game changes that function tomorrow, ours still runs after it. If ours fails, the game's has already done its work.

**Try it.** If you have a controller: "Controller checklist" on the test window lists what to try. That is the one part I can't press myself.

## 269. Somebody who did not write it (v0.2.124)

**What we did.** Three helpers who had written none of it went looking for faults: one in the code, one in the words, one in the windows. The first found eight real ones, the second 144 lines and five holes in the rules.

**The one worth remembering.** While you were away, strangers could move into your house. The rule against it was there, and tested, for people near you. The new code for people far away asked its own questions and had forgotten that one:

```lua
if host.home ~= nil and guest.hh == nil and not (h ~= nil and h.you ~= nil) and ... then
```

The same thing done in two places is two chances to forget. When you copy a decision, copy its "no" as well.

**Another one.** "You said you'd bring me a bandage" was held against you though you had bandaged them yourself. A promise can be kept in more ways than the one you thought of when you wrote it.

**How the words were measured.** The talk program again: a month of talks, and 3 lines in 100 came round within a week, nearly all from forty thoughts. Four more ways of saying each, in each voice, and it is less than half a line in 100. The goal was 1.

**Try it.** Before you show anybody something you made, ask one person to break it. Don't tell them what to look for.

## 270. The crash only the long run found (v0.2.124)

**What happened.** Twelve people were left to live a day by themselves in the game. After 40 seconds the game dropped to the main menu. No line of ours was in the error: the game itself had asked a survivor how drunk they are, and a survivor has no answer to that.

**Why.** A zombie that is hit turns on whoever hit it. A zombie that climbs a fence with a target close by may leap at them. Where the leap lands, the game looks up how drunk, how tired and how heavily loaded you are, to see if you fall. Those things exist for a player only; our survivors are zombies underneath, and there the list is `nil`. In Lua we catch such things with `pcall`. This one happened in the game's own code, outside any Lua, so nothing could catch it. It could only be kept from happening.

**The fix.** The game calls out whenever somebody changes what they are doing. We listen for two of those, climbing a fence and climbing a window:

```lua
Events.OnAIStateChange.Add(function(who, state) HN.tryOnce("chase.state", Chase.onState, who, state) end)
```

If the zombie's target is one of ours, it lets go of it. It still comes after them, because our own list of who chases whom is kept apart from the game's.

**What went wrong on the way.** The first test I made of it passed with the fix turned off, so it proved nothing. In it the zombie was aimed at them before the climb, and the game had dropped that by itself. Always run a new test once with the fix off: it has to fail.

**Another of the same kind.** I "proved" ten checks by breaking the code and seeing each fail. Each did, and so did the code when nothing was broken: a file was missing from the copy. Run it once unbroken first.

**Try it.** Search the game's log for `NullPointerException`. The first line under "Stack trace" with a word you know in it is the place to start.

## 271. A talk that goes somewhere, and stops (v0.3.0)

**What we built.** Joe: "there's no continuation to the chat. Seems like you can talk to them about unlimited number of times." Both were true, and countable: 354 of 423 conversations were two lines deep, and closing the window filled their patience up again in all but name.

**One thing leads to the next.** Each conversation in the writing now names others it leads to, with the words you would use to get there from here. When one ends, those are offered, not the whole list:

```lua
for _, l in ipairs(at(cur, "leads") or {}) do
    if #out < Flow.LEADS and Thread.holds(c, l.cond) and Flow.may(c, l.to, said, "when") then
```

`cur` is a small table, `{ conversation, step }`: a bookmark. Everything new hangs on it. If you know where somebody is, you can say where they could go.

**When they have had enough.** My first go gave everybody a number that went down by one with each topic. Joe the same day: "I want this to emerge from their needs, priorities, personality, current activities, and relationship with the player, not arbitrary conversation timers." He was right, and the answer was lying there already. Everything a survivor could be doing has a score (water 65, supplies 20, sleep 90 ...) and the highest wins. So talking to you got a score as well, on the same scale:

```lua
local v, worst = Flow.will(body, rec, st, who)   -- trust, who they are, how they feel, how this talk goes
local o, what = Flow.other(body, rec, st)        -- the best other thing they could do now
return v - o, why
```

Above zero they stay, below it they go, and *what won is what they say*: "I need water. Excuse me." is not a line picked to end a talk with, it is where they walk next. When you want something to feel alive, look for a scale that is there before you make a new one.

**Things that wear off by themselves.** They can be talked out, and that goes away with the hours. Nothing counts it down in the background:

```lua
return w.n * math.pow(0.5, math.max(0, Places.now() - w.at) / half)
```

We keep how much there was and *when that was*. Asked later, we work out what must be left. Two numbers per person, no timer, and it is right after a week away.

**What went wrong.** Eleven parts of the test rig broke at once with "attempt to index field 'Flow' (a nil value)", though the file was there and loaded. The rig starts a new game many times over, and Lua's `require` runs a file only the first time; after that it hands back the old one. The new file had hung itself on the old game's table, and the new game had none. The rig keeps a list of files to forget between games, and mine was not on it. When something is `nil` that you know you made, ask *which* table you put it in.

**Try it.** In `HN_Flow.lua`, `Flow.BASE = 29` is what stopping for a person is worth. The least hunger scores 30. Make it 60 and hungry people will stand and chat; make it 5 and nobody has a minute for you.

## 272. A talk nobody wrote (v0.3.1)

**What we built.** Joe described two survivors who talk about food, come upon who has some, find out that one of them is that person's friend, and end up on trust and loyalty: "Nobody needed to trigger a special scripted encounter." So there is no scene in the code. There are 49 *beats*: one thing one person can say.

```lua
B.wouldTell = { next = { "trustYou", "takeBack" },
    may = function(m, _, g) return friend(m, g.third) and 22 + (pe(m, "loyalty") - 50) * 0.2 or nil end,
    does = function(m, you, g) m.rec.warn[g.third] = { by = you.id, at = Places.now() } further(m, you) end }
```

`may`: could I say this, and how much would I? `next`: what does it leave open for you? `does`: what does it change? After each line the other person weighs what is open, by who they are, and the likeliest is said. The first time it ran it went: hungry, I saw who has food, they wouldn't miss a little, that's stealing, whose rules, what's theirs is theirs, I don't see it that way, I told you because I trusted you. Nobody typed that order anywhere.

**The Lua in it.** A table of tables, with functions in them. Lua lets you put a function in a table like any other thing, so a beat carries its own rules. The part that runs a talk is twenty lines and knows nothing about food.

**Why it feels real.** Because what they say is so. "I saw them put cans away" is only open to one who was looking: `Gab.saw` goes through the people who had that person in sight just then. And it leaves marks: the friend is warned, the hungry one goes and asks, somebody is tempted, or talked out of it.

**What went wrong.** The words were looked up as `gab.hungry` and are kept as `gab_hungry`. Nothing broke: you would only have read "IGUI_HNT_gab.hungry_plain_1" over their heads. The test read what was really shown, and that is how it came out. Test what the player sees, not only what the code believes.

**Try it.** Add a beat of your own: a line in `Gab.beats`, its name in the `next` of another, and its words in `writing/gab.txt`.

## 273. One at a time through a door (v0.3.2)

**What we built.** People who walk together keep pace with each other, and people at a door take turns.

**Look before you fix.** The plan had a list of things to build. Before writing any of them I wrote the test, and ran it on the mod as it was. Walking in file, which I would have rebuilt, was fine. Two things nobody had reported were not. A friend with a hurt leg was left 13 tiles behind. And when one person came out of a door as two went in, all three jammed in it. The two then marked the door as one that can't be opened, and walked the whole way round the building.

**The Lua in it: a claim that runs out.** Whoever reaches a doorway first writes their name on it, with the time:

```lua
claims[d.key].id, claims[d.key].at = rec.id, now
```

Everybody else asks one thing: is there a name on it that is less than a second old?

```lua
if c.id == id and now - c.at <= Turns.CLAIM_MS then return id end
```

The one walking through writes it again four times a second. The moment they are through, or fall, or turn and run, they stop writing, and a second later the door is free. There is no code anywhere that gives a door back, so there is none that can forget to.

**What went wrong.**
- The one in front waited until everybody was within four tiles. The third in a file has their place *at* four tiles. So he stood and waited for somebody who was standing exactly where they should. Each one further back is now allowed a little more.
- The hurt friend called "Wait!", and the one in front heard a strange noise and walked off to get away from it. He had good ears and no idea whose voice it was. People now know the steps and voices of those they go with. No test on the desk would have found that: two parts, each right, that had never met.
- A hurt friend stopped five tiles short, because the one in front was standing still and five tiles is near enough to stand about. The one in front was standing still *because he was waiting for that friend*. They looked at each other for 45 seconds. It showed up in one run out of five, after four that passed. Run a thing more than once before you believe it.
- When the one in front turned back the way they came, the friend's next step on the trail could be the spot they already stood on. So they had "arrived", again and again, and never moved. They now pick up the trail at the *latest* place it passes them.
- Somebody coming out shut the door in the faces of two about to walk in. Nothing ever opened it again. That one was old, and no test had put three people at one door before.

**A second pair of eyes.** With every test green, somebody who had not written it read the code and found seven faults. The best one: walk three rings round a house and leave, and your companion ran the three rings again before coming after you, because the *oldest* step near them won. My test had missed it by standing them in the very middle of the ring. Each of the seven has its own check now, and each check was tried once with its fix taken out.

**Try it.** In `HN_Pace.lua`, set `Pace.CARES = 100`. Now nobody cares enough to wait. Press "Walk-together test" on the Routes page and see who gets left.

## 274. A shape is a few places, and walking is not a list of orders (v0.3.3)

**What we built.** People who go together walk in a shape, and each shape has one job: a line toward the dead ahead, a screen on the side they are on, a rear guard when they are behind, a box round somebody hurt. Eleven of them, and no code for any one of them walking. A shape is only a list of places: so far back, so far to one side.

```lua
elseif kind == "line" then out[i] = { back = 0.3, side = Form.SIDE * rank * sign * k }
```

**The trick that did the most.** A place lies beside *the ground that was walked*, not beside the one in front. So a wedge bends round a corner by itself. And each place ends at whatever stands in its way. At a door there is wall on both sides, so everybody's "to one side" shrinks to nothing, one after another, and the wedge has become a file. Nobody wrote a rule about doors.

**"It's a little clunky still."** Joe said that, and he was right. Before changing anything the test learned to count it: every person stalled 15 times a minute and changed between a walk and a jog 16 times. The cause was how we thought about it. Once a second we told them where to stand. Each order is a small stop, and each time they were a bit behind they ran a bit. Now one long walk leads well past their place, and they hold the place by the length of their stride:

```lua
k, ease = HN.Pace.stride(math.max(0.35, math.min(1, (f.speed or HN.Pace.WALK) / HN.Pace.WALK)) + lag * Party.STRIDE)
```

`f.speed` is how fast the one in front really goes, `lag` how far behind their place this one is. Behind: a longer stride. Ahead: a shorter one. That is all anybody does when they walk with a friend.

**What went wrong.**
- The first run was perfect, and in the second one the leader's feet were nailed to the floor. The game uses old zombie bodies again. The new stride number reads 1 on a body that never had it, and 0 on one that had it in an earlier life. We now set it on every body. If a thing has a good value "by itself", set it anyway.
- The one in front took their own rear guard for stragglers and stood waiting for them.
- Right after a turn, everybody set out for the wrong side of the one in front, then came back. Where the walked track folds back on itself, "to the right of the way" is on the left. For a second, right and left had changed places.
- A friend three steps behind saw the one in front go into a house, then "knew no way in" and walked round the building. Now a door you see used is a door you know.
- "Yo I'm getting body blocked." People had been told to step aside since the day they could travel with you, and the test said they were told. They never moved. One of our walks counts as arrived from one tile away, so a step of *one tile* was over before it began. The test looked at the order. It should have looked at the feet.
- Force-closing a test game left its people in the world as zombies, and Joe saw them. A survivor *is* a zombie underneath, and only a proper save takes the bodies out. So every body made now writes one line in a small file at once, and a proper save wipes it. Lines still there when a world loads are people left behind.

**Try it.** In `HN_Form.lua` set `Form.SIDE = 3` and press "Shape test" on the Routes page: the same shapes, wide enough to lose each other in.

## 275. An order is a letter, not a remote control (v0.3.4)

**What we built.** You can ask the people with you to hold, come on, go ahead, fall in behind and more. The easy way would be to write the order straight into them: `friend.order = "hold"`. Then everybody would obey at once, through walls, asleep or deaf. So an order here is a small letter, a table with who, what and *when it is understood*:

```lua
local m = { id = id, who = who, k = kind, way = way, at = now + Order.delay(rec, st, who), ... }
Order.pending[#Order.pending + 1] = m
```

Four times a second we look through the letters. When the time in one has come, that person opens it and decides. Everything else falls out of that. Not heard: no letter was written. You changed your mind: the old letter is torn up before the new one is written. Frightened: `at` is later.

**Deciding is one line of sums.** On one side what they make of you, on the other what it asks of them. "Hold here" costs less than nothing, so it is nearly always a yes. "You go first" costs 13, and more with a poor nerve or a bad wound. The biggest thing against it is also the reason they give, so the sentence is always the true one.

**What went wrong.**
- The first test in the game failed because one friend would not come however loud you shouted. She was deaf. The game had rolled that trait by chance, and the code was right. It showed what was missing: the friend beside her now passes it on.
- "Hold here" worked when you stood still. Said while walking, they answered "Got it", walked on with you for eight tiles, and then went back. Two parts were steering the same feet: the order, and the shape they walk in. When something new takes over, tell the old one to let go: `g.keep = nil`.
- The first way to give orders was a bar with twelve numbered things on it. It worked, every test was green, and Joe said "I don't like the bar". Nobody wants to learn a menu while something is chewing on them. Five drawings later it was a wheel: eight pictures, always in the same places, so your hand learns them.
- "Go ahead" said to somebody walking beside you did nothing: at a walk nobody can get past a person who is walking too. They jog now, as you would.
- A second reader found six of these with every test green. The tests had all been run standing still.
- Because `Fight.after` had learned to say yes to more, two others who ask it got a wrong answer: zombies that were after *you* could bite your helper, and killing them counted as saving your helper's life. When you widen an answer, look up everybody who asks the question. Those two now ask `Fight.onto`, the old narrow one.
- Sent to clear a house, two friends heard a zombie inside, and stopped outside to wait till it was quiet. That is what a careful person does on any other day. An order has to say which habits it puts aside.
- "All clear" was said about rooms nobody had been in, when the door was locked. Now they say what they really did.
- The first thing Joe did with the wheel was click "More", and it vanished. Rest the mouse there for a moment and the second wheel comes up by itself, with its empty middle right under the mouse; the click landed in the middle, and that closed it. Our check had "clicked" without ever moving the mouse there first. Let a test do what a hand does: move, wait, then click.

**"Useful commands too, not just RTS fluff."** That sentence found the best thing in this version. Before offering "Help me!" we looked at what a friend does when a zombie has hold of you. Nothing: they only ever fought what was after *them*. One function decides that, so one function had to change:

```lua
local after = Fight.after
Fight.after = function(z, body, id)
    if after(z, body, id) then return true end
    local o = Ask.on[id]
    return o ~= nil and theirs(o, z)
end
```

The old function is kept in a local and asked first. Only when it says no do we ask our own question: did somebody call for help, and is this zombie one of those? Everything that fights, shoots or weighs the odds already asks `Fight.after`, so all of it learned to help at once.

**Try it.** In `HN_Order.lua`, set the risk of `ahead` from 13 to 60 and tell a friend to go first. Then set it to -20.

## 276. One question, asked in one place (v0.3.5)

**What we built.** Friends no longer go through the cupboards of your own base when you ask them to look around.

**The easy way and the short way.** Friends search houses in several places in the code: a house they remember, the house they stand in, the next one down the street. We could have put a check in each. But all three already asked one question before going in: "is this somebody's home?" It is a *hook*, a function the search calls and somebody else fills in. So the whole change is one more line in the answer:

```lua
Goals.livedHook = function(rec, st, b)
    if st ~= nil and st.goal ~= nil and st.goal.name == "stock" and Feud.yourBase(rec, b) then return true end
    return not Feud.mayTake(rec, st, b)
end
```

`"stock"` is the goal of gathering supplies. Eating is another goal, so somebody who lives with you can still have dinner.

**How does the game know which house is yours?** It does not. So once every game hour we look where you are and count: `all[key][b] = (all[key][b] or 0) + 1`. Six hours in one house, and it is your base. That `or 0` is the usual Lua way to count something that is not there yet: `nil` counts as nought.

**What went wrong.** Nothing broke, but silence would have looked like a bug. Ask friends to look around in your own kitchen, and if they just stood there you would think the wheel had failed. So they say it: "This is your place. I'm not going through your things."

**Try it.** In `HN_Feud.lua`, set `Feud.BASE_OFF = false` and ask again at home.

## 277. Nobody is told what they are (v0.3.6)

**What we built.** People who travel together sort out who does what. The bold one walks in front, the steady one last, the nurse in the middle. One scouts, not everybody. The strong one takes what is too heavy for somebody else. And when the one who leads dies, somebody takes over.

**No list of jobs anywhere.** Nobody has `role = "medic"` written on them. Every ten seconds we ask of each person how well they *would* do each thing, as a number from 0 to 1, read from what is already there:

```lua
f.medic = Treat.pick(rec, false) ~= nil and 0.3 + 0.07 * aid or 0.05 * aid
```

Something to treat with is worth 0.3, each level of First Aid 0.07. Whoever has the most is the medic, for now. Take her bandages away, and in ten seconds she is not. If we had stored the job, we would need code for giving it out, taking it away, and somebody dying with it. A number that is worked out afresh needs none of that.

**Everything in tiles.** Who gets which place in the line? Being good at it and being near it both count, and they have to be measured in the same thing before you can add them. So a perfect fit is worth five tiles: `Role.PULL = 5`. The nurse ends up in the middle, but nobody runs round the whole group for it.

**What went wrong.**
- Every time you turned right round, two people swapped sides across your path. In a wedge we had called the right place "front" and the left one "middle", though they are the same row. Turn round, and right is left. Now two people in the same row never change places for that.
- The new leader could be somebody who was not there: lost, miles away. The list of who goes with whom also has the lost in it. A list is not always what its name says; look at what puts things into it.
- "They carry too much" happened mostly to people who were hungry or thirsty, because that is when you can carry less. And the first thing they gave away was their only bottle of water.
- The leader turns right round, and now the whole file stands the wrong way about. The bold one knew where he belonged, and walked straight into the nurse's back for four seconds. Nobody had ever taught them to overtake. Now they step half a pace to one side, pass, and step back in. The rule for it was easy. The bug was that the walk already under way was not given afresh, because half a pace to the side hardly changes the direction.
- One good run in the game proved nothing. The order in the file was right in one run, wrong in the next: it went by who happened to stand where when they set out. Four runs in a row, or it does not count.
- "Somebody will do it" is how nobody does it. The nurse is spared from clearing a house when others go. In one case nobody else had heard, and there was silence. A rule that lets somebody off must make sure somebody else is on.

**Try it.** In `HN_Role.lua`, set `Role.PULL = 0` and press "Role test" on the Routes page. Then try 20.

## 278. A claim that nobody has to give back (v0.3.7)

**What we built.** People fight side by side for each other now. Somebody with nothing on them takes a zombie that is on a friend, or on you. Each takes a different one. They hold a door together, change places when one is worn out, and step up beside somebody who is reloading.

**How do three people not run at the same zombie?** They claim. A claim is one line in a table: this zombie, this person, and *when*.

```lua
claims[best.z][p.id] = now
```

Twice a second everybody says it again. A claim nobody has repeated for a second and a half is thrown away. So when somebody falls, runs, dies or walks out of the world, there is nothing to tidy up. It just stops being said. The same trick keeps two people from jamming in a doorway (lesson 273).

**A friend's zombie counts as four tiles further off.** We do not forbid two on one. If there is only one zombie, or the second one is miles away, two on one is right. So a claimed zombie is just *less attractive*: `v = v + Stand.DOUBLE`. Nobody has to write down the exceptions, because a sum has none.

**What went wrong.** All of this was found by somebody else reading the code, with every test green.
- Run from zombies with a friend, and from then on no survivor in the world would ever stand and fight again. One number had not been filled in yet: `now > g.till` with `g.till` still `nil`. That is an error, and after an error our safety net switches the broken part off for the session. The net caught the crash and took the fighting with it. Before comparing, ask whether there is anything to compare.
- After holding a door, friends walked back to that same door every time you stopped. We had tested getting into the shape, and never the danger being over. Test the way out as well as the way in.
- They walked into fourteen zombies with bare hands, because each of them had counted only the one they had picked. "One zombie" is a different question from "how many are there".
- One friend covered another who was working a shotgun's pump, by stepping exactly into the line of fire.

**Then the game itself had something to say.** The checks at the desk were all green, and in the game:
- Friends ran for half a minute before they helped. Each one looked at the zombies alone, half a second before "together we can hold this" had been worked out. Now the group looks first, and then somebody may run.
- A new line used the name `g.stepAt`. The code for drinking at a sink had been using that name for months, for something else. Three errors later nobody made any decisions any more. Before you add a name to a table that others write in too, search for it.
- Joe saw zombies with bats in their hands. The game keeps old bodies and hands them out again, and it does not empty the hands. `Body.release` does now. Whoever borrows something has to give it back as it was, and the list of "as it was" is longer than you think.
- The test stood still in one place, and Joe said: "normally players move". He was right twice over: people take up a shape by your *steps*, so a test that beams you into a room sees no shape at all. A test has to do what a player does.

**Try it.** In `HN_Stand.lua`, set `Stand.DOUBLE = 0` and press "Hold test" on the Routes page: they all want the same one.

## 279. Somebody who is not there (v0.3.8)

**What we built.** "Scout ahead" is a real trip now. One of them walks 50 tiles out, looks, comes back and tells you what they saw. They are really there the whole time. Nothing is made up.

**How do we count zombies without counting one twice?** The zombie itself is the key of the table:

```lua
trip.seen[zo[i]] = { zx[i], zy[i] }
```

In Lua *anything* but nil can be a key, not only numbers and words. Seen ten times, it is still one entry, and the entry holds where it was last. At the end we count the entries. No list to search, no "have I had this one?".

**The report is built from the same table.** "Three zombies, east of here" is the number of entries, and the middle of all their places seen from where you stand *now*. So if you have walked on while they were gone, the direction is still right.

**What went wrong.**
- The first scout came back. The second walked up to three zombies with a bat and died. The code did what I had written: go there. I had not written what scouting *is*: look without being noticed. Now they stop at a distance, creep, and leave when something comes after them.
- One came back, stopped seven tiles off, and said nothing for two and a half minutes. Both halves were right by themselves: "within seven tiles counts as together" and "tell it within six". Between six and seven there was a hole, and she stood in it. When two rules hand over to each other, check that their edges meet.
- Somebody else read the code and found seven more. Five of them were the same mistake: the report hung on the order, and there are many ways for an order to end. A new order, the ground no longer loaded, a friend who told first. If something has to survive, ask "who can throw this away?" and go through all of them.

**Try it.** In `HN_Scout.lua`, set `Scout.SHY = 0` and press "Scout test" on the Routes page: they turn round at the first zombie they see.

## 280. Choosing a good spot is adding up points (v0.3.9)

**What we built.** Flanking used to be a place on a string: five tiles to your right, wherever that was. Now two of your friends pick real spots: across the road, at the corner of a house, inside at a window.

**How do you teach a program what a good spot is?** You do not. You give points:

```lua
local v = -math.abs(out - Flank.OUT) * Flank.OFF - math.abs(along - Flank.AHEAD) * Flank.OFF_ALONG
if roadAt ~= nil and out > roadAt then v, what = v + Flank.ROAD, "road" end
```

About a hundred squares are looked at. Each starts with minus points for being too near or too far. Across a road: plus six. A house corner with a clear view: plus four. The highest number wins. Nobody wrote "if there is a road and a house, then ...". The numbers find the mix, also in places I never thought of.

**What went wrong.** All of this passed the first game test, and somebody else reading the code found it:
- With a river on that side, both friends stopped at the water and stood there while you walked away. The function said "true, I am busy" in every case, also when it was not getting anywhere. If a part of a program takes over somebody's feet, it has to be able to say "I give up".
- They stood with their backs to you, lost sight of you after a while, came back, went out again, for ever. Now they glance over at you, as people do.
- You turned round, "right" became left, and all four ran across the street. Directions that belong to *you* turn with you. Directions that belong to the street do not. Know which one you mean.

**Try it.** In `HN_Flank.lua`, set `Flank.WINDOW = 20` and press "Flank test" in a town: they want to be inside every house.

## Weather and food 1. One body instead of seventeen parts

**What we built.** Rain soaks survivors, frost cools them, and wet and cold together give them a cold. They go indoors and wait it out.

**The idea: do the sum somewhere else first.** The game works out body heat for 17 parts, every frame. For 20 people that is far too much. Before writing the mod I copied the game's sum into a small Lua script outside the game, and ran it next to a version with ONE part: five sets of clothes, ten temperatures, wet, dry, standing, walking. The two agreed nearly everywhere, so one part is enough, once a game minute.

```lua
local mins = math.min(now - x.at, 24 * 60)
x.at = now
```

`x.at` is when we last looked. Whatever time has gone by since is worked through in one go, so somebody far away can be looked at once an hour and it still comes out right. A check in the test file does five hours both ways and compares.

**Average what matters.** A thick coat and bare legs are not "medium warm". Heat leaves where there is least on. So we do not average the thickness, we average how much gets out: `out = out + s / (1 + ins)`.

**What went wrong.** My first check for "frost kills" failed because the person was already dead: six hours was too long, and dying is only told once. The code was right and the test was wrong. When a check fails, ask both.

**Try it.** In `HN_Weather.lua` set `Weather.RAIN = 90` and make it rain: everybody runs indoors at the first drops.

## Weather and food 2. Wrapping a function you did not write

**What we built.** On cold days survivors look for jackets, jumpers, hats and gloves, and put them on where you can see it. Too warm, they come off again.

**The idea: keep the old one and call it.** `Look.dress` puts the first clothes on a new body. We want one more thing to happen after it, without touching that file:

```lua
local lookDress = Look.dress
Look.dress = function(body, rec, isNew)
    local ok = lookDress(body, rec, isNew)
    -- ours goes here
    return ok
end
```

The old function is kept in a local, the name now points at ours, and ours calls the old one and hands its answer on. Everybody who calls `Look.dress` gets both, and nobody had to be told.

**What went wrong.** The population test dresses a body that belongs to nobody, just to see it work. It has no `id`, and `shownOn[rec.id] = nil` with a nil id is an error. None of my own checks found it, the old ones did. When you wrap a function you take on ALL its callers, also those you do not know. Look for them first.

**Try it.** In `HN_Dress.lua` set `Dress.FINE = 30`: they dress for winter in July.

## Weather and food 3. Three things that light the same way

**What we built.** Cold survivors with a lighter and something to burn make a fire: in a fireplace, a wood stove or a barbecue, or a campfire when there is no house near.

**The idea: ask through one door.** The game has two kinds of fire. A fireplace is a game object: `obj:isLit()`. A campfire is a Lua table of the game's own: `c.isLit`. We do not want to think about that everywhere, so one small function hides it:

```lua
function Fire.lit(obj)
    local c = Fire.camp(obj)
    if c ~= nil then return c.isLit == true end
    return obj:isLit()
end
```

Everything else says `Fire.lit(obj)` and never needs to know which it is. If the game gets a third kind, one function changes.

**We make nobody warm.** The fire heats the air by the game's own sum, and our body heat sum asks the game how warm the air is. Two parts that know nothing of each other, and it works.

**Try it.** In `HN_Fire.lua` set `Fire.LOW = 200`: they burn everything they have at once.

## Weather and food 4. Who has the steak?

**What we built.** Survivors cook raw meat and eggs in a real oven or on a real fire, stay by it, and take it off before it burns.

**The idea: a thing is always in exactly one place.** The steak is on them, or in the oven, or eaten. The danger is in the moment between, when it is in both (two steaks) or in neither (gone). So the order matters:

```lua
if item ~= nil and c:isItemAllowed(item) and Carry.drop(rec, r.e) then
    c:AddItem(item)
```

Only when taking it off them has worked does it go in. If `drop` says no, nothing happens at all.

**What went wrong.** Dough does not become cooked dough, it disappears and bread lies there instead. Our list still said "dough". Now, when something of theirs is gone, they look for what is new and cooked. And whatever was in the oven before is written down first, so nobody walks off with somebody else's bread.

**When they are called away** the oven stays on, as with real people. They remember it and come back. If they never do, it goes off half an hour after the food was done. A house burning down because of a rule we forgot would not be a story, it would be a bug.

**Try it.** In `HN_Cook.lua` set `Cook.LOOK_MIN = 60`: they look once an hour, and burn dinner.

## Squads 1. Taking turns, and a yard to try it in (tactics stage T6)

(No number yet: several chats write lessons tonight. Whoever joins the work gives it one.)

**What we built.** A group that is losing no longer bursts apart. One half goes back a few tiles, the other half holds, then they change over.

**Who goes is one number that flips.** Everybody is in half 1 or half 2. The plan remembers whose turn it is to go, and changing over is this:

```lua
b.goes = 3 - b.goes
```

3 - 1 is 2, and 3 - 2 is 1. No "if" needed. Everybody then asks one question of the plan: is it my half that goes?

**The part belongs to the person, the plan to the group.** Each has `st.part = { k = "back", plan = b, ... }`, and `b` is the very same table for all of them. In Lua a table is not copied when you hand it on: five people hold the same plan. So when the plan is over, one line can ask "is this still the plan I belong to?" with `Back.plans[b.w] ~= b`, and an old plan can never move anybody by mistake.

**A yard to try it in.** Until now the desk tests set people down and looked at one answer. For this I needed to see a fight. `tests/squad_world.lua` moves every body a little each frame and lets the whole mod run. Forty seconds of fighting take half a second. It gave me something better than "it works": the same ten fights with the new part switched off, and on. 21 to 30 tiles apart without it, 8 to 10 with it.

**What went wrong.**
- The first version made small fights worse. They backed off from six zombies they used to beat. I only saw it because I also measured the case that was fine before. When you improve something, measure what already worked too.
- One friend ran off to draw the zombies away, and a second later joined the others in backing off. Two plans had both taken them. The question "are they free?" did not know about the new kind of being busy. Every time you add a way of being busy, look for everybody who asks "are you free?".
- They gave up their place in the group because their nerve said no, and then stood there alone, fighting. Asked by themselves they would have stayed. Now somebody who would stand anyway stays with the others.

**Try it.** In `HN_Back.lua`, set `Back.BOUND = 2` and press "Back-off test" on the Routes page: they shuffle back in tiny steps and get nowhere.

## Weather and food 5. Borrow the game's dice

**What we built.** With empty cupboards near, survivors look for food in the woods and fields, and fish if they have a rod and bait.

**The idea: ask the game what is there.** We did not write a list of berries. The game knows what grows in which month, in what weather, and how much is left:

```lua
local t, kind = forageSystem.pickRandomItemType(z.name)
```

What they take is taken off the same ground you forage on. And a mod that adds a wild plant adds it for them too.

**What went wrong before it could.** The game's own function for "which fish is it" also sets the speed of the game back to normal. For the player's own fishing that is right. For ours, your fast forward would have stopped every time somebody miles away got a bite. Always read what a function does BESIDES what its name says. We pick the fish ourselves and only borrow the function that makes it.

**What we left out.** Traps. The game lets a trap catch something only while you are 80 tiles away, and there our survivors have no body to set one.

**Try it.** In `HN_Forage.lua` set `Forage.ODDS = { 1, 0 }`: they find something at every spot.

## Weather and food 6. What next? Ask again

**What we built.** Survivors with a home and seeds dig a few beds, sow, water and harvest, with the game's own plants.

**The idea: no list of jobs.** We could have made a plan: dig five, sow five, water five. Then somebody tramples one, it rains, and the plan is wrong. Instead there is one question, asked again after every single thing they do:

```lua
local what, bed = Farm.job(rec)
```

Ripe? Harvest. Dry? Water. Empty? Sow. Seeds left? Dig. The answer always fits the garden as it is now, and it can go wrong in the middle without anything to tidy up.

**What went wrong.** My first version stopped after twelve things "to be safe" and left one bed dug and empty. A guard against running for ever is good. It must sit far above what really happens, or it becomes a rule nobody meant.

**Try it.** In `HN_Farm.lua` set `Farm.WORTH = 50`: they turn the whole street into a field.

## 281. A window is not a mode (v0.3.10)

**What we built.** A base of your own. First as a window. You looked at it and said: "That UI is awful." You were right, and the reason is worth a lesson of its own.

**Why was it awful?** I had taken the talk window and put a base in it: lines of text with numbers in front. That is a good shape for answering somebody. It is a bad shape for building, because building happens *in the world*, and the window stood in front of it. RimWorld and Fallout 4 do it the other way round: the world is the screen, and the tools lie round its edge.

**The Lua idea: tabs are only a table.** Each tab is a table with one function that says what is in it:

```lua
BM.tabs.zones = { fill = function(add)
    add({ key = "post", pic = "post", name = T("zone_post"), act = function() BM.setPart("post") end })
end }
```

The part that draws knows nothing about guard posts. It asks the open tab for its pictures, and draws pictures. So a new tab is ten lines, and a module of somebody else can add its own with `BM.addTab`.

**A tool in your hand is a table too.** `check` says why not, `done` does it. Guard posts, walls, land and "take away" are all the same machine with other functions in it.

**What went wrong.** The first person sent out to stand watch smashed a window of the house she lived in, because that was the shortest way. The route planner knew the price of a broken window. It did not know *whose* window. Now it asks.

**Try it.** In `HN_BaseMode.lua`, change `BM.order` so that `"people"` comes first.

## 282. Building by hand (v0.3.10)

**What we built.** You place things as ghosts, and your people build them, with real planks out of real cupboards.

**One goal, five stages.** Somebody who builds goes through `"pick"`, `"fetch"`, `"bring"`, `"go"` and `"work"`. Once a second we look at which one they are in and do the next small bit. Nothing waits, nothing blocks. If a zombie turns up in the middle, the goal is dropped, `free(g)` gives the plan back, and the planks stay in their pockets. A thing that takes minutes is written as many things that take no time at all.

**The game's list, not mine.** I did not type in what a wall costs. The game knows, and it can be asked while it runs:

```lua
local infos = SpriteConfigManager.GetObjectInfoList()
```

181 things. When another mod adds a wall, it is in our list as well, with its price.

**What went wrong.** In the first test nobody built anything: four planks and a hammer weigh more than one person can carry. A player goes twice. So do they now: too much for one go is laid down at the site, and what lies there counts.

**Try it.** In `HN_Work.lua`, set `Work.DAY = { 0, 24 }` and watch them build through the night. (And count who comes to the noise.)

## Weather and food 7. What the save does not know

**What we built.** Nothing new: we repaired what two readers found. All my checks were green, and they found fourteen faults.

**The worst one.** The list of what was in the oven lived in a Lua table. A table is gone when you quit. The oven is not: the game saves it, switched on. Load again, and it burns for ever with nobody who remembers. Now the thing itself carries the name of whose it is, and the game saves that with it:

```lua
item:getModData().HNCook = rec.id
```

Ask of everything you keep: is the world still the same when this is forgotten?

**The silliest one.** A coat was put on because it was cold, came off because it was too warm, and went on again, once a second. Each rule was right by itself. When one rule undoes what another does, the lines must lie apart, with room between them.

**The quietest one.** `HN_Farm` said "do not burn seeds" by replacing `Fire.spare`. But `HN_Fire` called its own local copy, so nobody ever asked. Only what is called through the table can be changed from outside.

**Try it.** In `HN_Dress.lua` set `Dress.COOL_MIN = 0` and let somebody run about in a coat.


## Squads 2. A function in front of a function (tactics stage T7)

**What we built.** People in a gunfight get behind a wall, step out, shoot, and step back. With bats, two go in and the others stand round.

**How does new behaviour get into an old fight without rewriting it?** In Lua a function is a value like a number. So a file that comes later can keep the old one and put its own in front:

```lua
local finish = Feud.finish
Feud.finish = function(body, rec, st, why)
    local f = st.feud
    loose(st)
    finish(body, rec, st, why)
    if Skirmish.ON and f ~= nil and f.mode == "fight" ... then Skirmish.next(...) end
end
```

`finish` still holds the old function. Everybody who calls `Feud.finish` gets the new one, which does its bit, calls the old one, and then asks "is there another of them?". Two things to watch. It only works for calls that go through the table (`Feud.finish(...)`), not for a `local function` inside the old file. And read what you need before you call the old one: after `finish`, `st.feud` is gone, so I keep it in `f` first.

**Cover is a question, not a list.** Nothing in the game says "this is cover". For each square near by with something solid on the enemy's side we ask the game's own line test: could you see me from there? No? Then: is there a square next to it from where I could shoot? That is the whole of it.

**What went wrong.**
- I called something `st.round`. The walking code had been using `st.round` for "going round a building" for months. The first try had three people "going round the enemy" who had never been told to. Lesson 278 says: search before you add a name. I had read it an hour before.
- Behind a wall you can't see the other one. The old rule said "they have not seen you for three seconds, so you backed off, so the fight is over". Two right rules, and together they made cover end every fight. When you add something that hides people, look for every rule that asks "can they see?".
- Friends of a man in a gunfight walked away, because "gunfire brings zombies". A sensible rule, for somebody whose friend is not in it.

**Try it.** In `HN_Skirmish.lua`, set `Skirmish.PER = 9` and press "Gang-up test" on the Routes page: all four pile in at once.

## Squads 3. A guess that grows (tactics stage T8)

**What we built.** People notice what the other side is doing, shout it, and their friends do something about it.

**How does somebody "realise" something?** Each sign has a number from 0 to 1. Every second they see it, it grows; when they don't, it shrinks. At 1 they are sure:

```lua
if seen[kind] > 0 then v = v + s * seen[kind] * Read.quick(rec, kind) * dt else v = math.max(0, v - Read.FADE * dt) end
```

One odd step to the side means nothing. Three seconds of it do. A careful person has a bigger `quick`, so they are sure sooner. No timers, no "if seen for 3 seconds".

**What went wrong.** "Pinned down" never came. They only counted it while they sat behind the wall, and each time they leaned out to shoot, the number shrank again, with bullets still flying. I first thought the test was wrong and changed the test. Printing the number every second showed the truth in one look. When a check fails twice, print what it is made of.

**Try it.** In `HN_Read.lua`, set `Read.SIGNS.round = 5`: they shout at the first step anybody takes to the side.

## 283. One number instead of a month (v0.3.11)

**What we built.** Other people make their homes better: boards, beds, a rain barrel. Even when you are nowhere near.

**The problem.** Fifty homes, each worked on for weeks, a thousand planks. Building all of that in places that are not even loaded is impossible: the squares do not exist while you are away.

**The idea: save the hours, not the planks.** Far away, an hour of somebody free adds one to a number:

```lua
base.h = math.min(Settle.MOST, (base.h or 0) + 1)
```

That is all that is stored for a month of somebody's life. When you come near, and the house is loaded but out of your sight, the number is spent: a plank costs four hours of looking, a wall so long to put up, one thing after the other, until the hours are gone. A house they have held for weeks looks like it. One they moved into yesterday does not.

**What went wrong.** I had said "more than 30 tiles from you" and it never happened. The game only loads about 50 tiles round you, and a house has to be loaded *all of it*, so by the time it was, you were nearer than 30. The test showed it: 150 hours on the clock, nothing built. Now each thing is asked by itself: far enough off, and can the player see this square? (`sq:isCanSee(0)`)

**Try it.** In `HN_Settle.lua`, set `Settle.HOURS["Base.Plank"]` to 1. Come back to a street after a week.

## Squads 4. Who tidies up when nobody is left? (the review)

**What happened.** Every test was green, and two people who had not written the code found eighteen faults in it. The best one: a survivor leads one friend, they back off in turns, the friend dies, and the leader stands there with the weapon up for the rest of the game.

**Why?** All the ways a plan could end, even the one-minute limit, were inside a look that only happens for a *group*. With the friend gone there was no group, so nobody looked, so nothing ended. A time limit is worth nothing when nobody reads the clock. Now the person asks as well:

```lua
local c = Back.seen[b.w]
if c ~= nil and now - c.at > math.max(Back.LOST_MS, ...) then return Back.over(b.w, "nobody looks after it any more", now) end
```

**Three more worth keeping.**
- "Sure enough" is not "still there". Two signs passed the mark in one look, one was called, and the other kept its number. Fourteen seconds later it was called too, about somebody who had long gone, and the error switched off all noticing for the session. Check that a thing is there at the moment you use it.
- Two parts of the program shared one drawer. You and your friend against one man: the fight with you and the fight with your friend both kept their wall in `st.cov`, and each threw out the other's. He stood in the open.
- My friends "helped" by leaving: eight zombies on you, and four of them went ten tiles off and called. The numbers I measured (how far apart are they, how many are hurt) were all better that way. Nobody had measured "do they help you?".

**Try it.** In `HN_Back.lua`, set `Back.STAND_R = 0` and stand still with zombies on you: they leave you to it.

## 284. Holding still is not giving up (v0.3.12)

**What we built.** Two survivors who walk into each other head-on now let each other by.

**The Lua idea: wrapping a hook.** The walking code already asks one question with every step: "should they hold still for a moment?" (`Walk.holdHook`). Doors use it. I needed a second reason to hold still, and did not touch the first:

```lua
local held = Walk.holdHook
Walk.holdHook = function(body, rec, st)
    if HN.tryOnce("pass.step", Pass.step, body, rec, st, HN.now()) == true then return true end
    if held ~= nil then return held(body, rec, st) end
    return false
end
```

`held` keeps the old answer. The new function asks its own question first and then the old one. A closure like this can be stacked as often as you like, and no file has to know about the others.

**Who steps aside?** Both of them run the same code at the same time, so both could step the same way, twice, like in the street. The rule has to give both the same answer: whoever has room; if both have, the one with the higher id. Dull, and it never fails.

**Also in this build.** A fresh pair of eyes read the code for other people's homes and found eight faults a player would have met. The worst: planks for the next wall were laid down *in front of you*, and a new heap every time you came back. The rule was in a variable that lives only as long as the visit. It is on the plan now (`q.p.laid`), and the plan is saved.

**What went wrong.** My first rule was: they face each other. It looked right and never fired in the game. Two people who push are shoved round a little by each bump, so after a second they face anywhere. The question that works is: is neither getting anywhere, with the other one more or less in front? Ask for what is wrong (nobody moves), not for what you think it looks like.

**Try it.** In `HN_Pass.lua`, set `Pass.ON = false`, and run the Pass test.

## Radio 1. A message nobody has to answer

**What we built.** Survivors carry real walkies. You can call, and whoever has a set on that channel, switched on and in reach, hears it. Some answer. Some come. Some listen and say nothing.

**Nobody sends a message "to" anybody.** That was the whole trick. A thing said on the air is one small table: where it was said, on which channel, how far it reaches.

```lua
if rd.ch ~= m.ch or HN.dist2(o.x, o.y, m.x, m.y) > m.r * m.r then return nil end
```

Every survivor is asked that one question. So overhearing, being too far off, and the wrong person listening are not features somebody had to write. They are what is left when you do not write "to".

**A battery with no timer.** Nothing counts the battery down. We keep how full it was and when we looked, and work out the rest when somebody asks: `rd.p - (now - rd.at) * Radio.DRAIN * rd.u`. A hundred walkies cost nothing while nobody talks.

**Wrapping.** Reading an item already had one owner, the code for food and bottles. We keep the old function in a local and call it for everything that is not a radio:

```lua
local read = Carry.readHook
Carry.readHook = function(item, e) if instanceof(item, "Radio") then ... return end if read ~= nil then return read(item, e) end end
```

**What went wrong.**
- Whoever misses somebody goes on calling on the channel the two shared. But they *listened* on 88.0, because the group was gone now that the other was dead. They called for days and could not hear you answer. When somebody asks a question, check that they are still there for the reply.
- The game remembers the id of every radio line you ever heard, in your save, for good. We nearly filled it with thousands. Our number now travels in another field, which the game reads and forgets.
- Told the truth about the dead, somebody who was angry with you did not answer at all. True to the sums, and wrong. What a person has been waiting to hear, they answer, whoever says it.

**Try it.** In `HN_Air.lua` set `Air.BASE = 40` and call out: now everybody answers strangers. Then try -20.

## Radio 2. A window that draws itself only when something is new

**What we built.** The radio window: a dial you can click and turn, the channels you know, what was said, and what you could say.

**Drawing happens sixty times a second, thinking does not.** Working out the text (which lines fit, how long each is) is slow. So everything the window shows is boiled down to one short text, and twice a second we ask whether that text is still the same:

```lua
if sum(s, ch) ~= self.sum then self:fill() end
```

`sum` is glued together from the number of lines heard, the channel, who you are talking to. One compare instead of a hundred, and nobody has to remember to say "please draw again" after every change.

**The scan is not a trick.** We could have made Scan jump to a survivor. It only sweeps, and when somebody somewhere really says something within reach, it stops there. It is the same function that carries every line to you, wrapped once more: `local toYou = Air.toYou`.

**A picture without the game.** The test catches every rectangle and every word the window draws, writes them to a file, and a small script paints them. That is how the doubled name ("Ann Hale: Ann: ...") was found, with every check green. Look at the thing, not only at the numbers.

**Try it.** In `HN_RadioUI.lua` set `RU.WIDE = 60` for a wide window, or `RU.SCAN_MS = 20` for a hurried needle.

## Radio 3. Listening at the one door everything goes through

**What we built.** Do enough of one thing where people can see it, and they give you a name: the Butcher of Rosewood, the Angel of Muldraugh. The name travels by mouth and by radio, and gets to places before you do.

**We did not go looking for the deeds.** A blow, a theft, a broken promise and a saved life happen in eight different files. But all of them end in one of two functions, because somebody holds it against you or for you. So there we stand and listen:

```lua
local add = Grudge.add
Grudge.add = function(rec, who, harm, now, how)
    local v = add(rec, who, harm, now, how)
    if isYou(who) and ... then Fame.deed(rec, Fame.bad(harm, how)) end
    return v
end
```

It also gives us the best rule for nothing: a deed nobody saw does not count, because then nobody holds it.

**One deed, five witnesses.** Five people see one killing, so the function runs five times. It counts once, because the five come within ten game minutes of each other: `if now - d.at > Fame.SAME then d.n = d.n + 1 end`.

**What went wrong.** We wrapped `Meet.seesYou`, and nothing happened. Another file had taken a copy of that function long before, and kept calling the copy: `Sense.onSee = Meet.seesYou`. Changing a name in a table does not change what others have in their pocket. Look for who calls it, and by which name.

**Try it.** In `HN_Fame.lua` set `Fame.NEED.angel = 1` and give somebody a can of beans.

## Radio 4. A promise you carry in your pocket

**What we built.** Somebody who is dying beside you, and knows it, says so. If there is somebody they love who is not there, they ask you to tell them. Then it is up to you.

**Where does an errand live?** Not in a quest list. It is one line kept with your character, under the id of the person it is *for*:

```lua
book()[whom] = { from = Store.fullName(rec), id = rec.id, at = Places.now() }
```

When you talk to anybody, one question is asked: is there a line under your id? So nothing has to follow you about, count down or remind you. The errand is simply there when you meet the right person, and never otherwise.

**The name has to be copied.** We keep `from` as text, not only the id. By the time you tell the story, the one who died is off the list of people, and an id would lead to nobody.

**What went wrong.** The first version asked "are they bleeding?" So somebody dying of a bite, with every wound bandaged, went without a word. Ask what you mean (are they dying), not the usual reason for it.

**Try it.** In `HN_LastWords.lua` set `Last.HP = 70` and stand by somebody with a bad cut.

## Radio 5. A pretend game that is too kind

**What happened.** The radio had 154 checks, all green. Then two readers who had not written it went through it, and found twenty-four faults a player would meet. In rain your radio window would have gone deaf. A walkie you find would have been on a channel where nobody is. Calling into the dark for a week made strangers fond of you.

**Why the checks did not see it.** They run against a pretend game, and we had written that too. Ours always handed our number back with the words. The real one throws it away when the weather is bad. So the pretend game does it now as well:

```lua
if BADWEATHER then codes, text = "", "h..lo <bzzt>" end
```

First make the pretend game as rude as the real one. Then fix the code.

**The way round it.** The game carries a line while the call that sends it is still running. So we remember what we are sending, and forget it right after:

```lua
Air.sending = m
HN.tryOnce("air.transmit", Air.transmit, m, text)
Air.sending = nil
```

Whatever comes out of your set in between is ours, with a number or without.

**Another one to remember.** "They heard your voice" had been written down as "they met you", because that function was at hand. Meeting makes friends, so shouting at strangers made friends. When you borrow a function, look at everything it does, not only at the part you want.

**Try it.** In `HN_Air.lua` set `Air.BESIDE = 0` and call your friends while they stand next to you.

## G1. A group nobody made (groups)

**What we built.** Survivors who live or travel together now count as a group, and the group remembers what other people did to its members, and why. Nobody is put in a group. Once a game hour the mod looks at who lives with whom and who walks with whom, and reads the groups off that.

**How do you find "everybody who is linked to everybody"?** Ann lives with Ben. Cara walks with Ben. So all three are one group, though Ann and Cara have nothing to do with each other. The trick is very old and very short: every person starts by pointing at themselves, and linking two people makes one point at the other.

```lua
local function find(x)
    if parent[x] == nil then parent[x] = x end
    while parent[x] ~= x do
        parent[x] = parent[parent[x]]
        x = parent[x]
    end
    return x
end
local function link(a, b)
    local ra, rb = find(a), find(b)
    if ra ~= rb then parent[ra] = rb end
end
```

`find` follows the pointing until it reaches somebody who points at themselves: that one stands for the whole group. Two people are in the same group when `find` gives the same answer for both. A house is put in the same table under a name of its own (`"H:" .. id`), so "lives in this house" is just one more link.

**Wrapping instead of changing.** The group has to hear about every blow, theft and gift. Those all end up in one place already, `Grudge.add`. So `HN_Group.lua` keeps the old function, puts its own in its place, and calls the old one first:

```lua
local add = Grudge.add
Grudge.add = function(rec, who, harm, now, how)
    local out = add(rec, who, harm, now, how)
    -- ... and now the group hears of it too
    return out
end
```

Not one line of `HN_Grudge.lua` changed. That matters when several people work on the same mod on the same night.

**What went wrong.**
- When a group broke up, what it had done was meant to be held against each of its people from then on. It was not. The code asked "is that group gone?" by looking in the list of groups, and the group was only taken off that list three lines later. A check found it. When you ask "is it gone?", make sure you ask after it has gone, or keep your own note of what is going.
- A gun and a sewing needle both had a field called `mt`: the gun's magazine, the needle's thread. So a pistol counted as something to treat wounds with. Short names are quick to type and easy to use twice.

**Try it.** In `HN_Group.lua`, set `Group.NEAR = 0` and run `lua5.1 tests/test_groups.lua`: nobody ever tells the others anything, and the check "back among them, it is told" fails.

## G2. One list for the house (groups)

**What we built.** A group has stores: one list of real things that its members put into and take out of. Hungry at home, somebody takes a meal out. Home with more than they need, they put the rest by. The base builder can ask the list "how many planks?" and say "we need six".

**The same thing in two places.** Far away the stores are a list in the save. When you walk up, the list becomes real things in a real cupboard. After that, what is true: the list or the cupboard? Both would be wrong sooner or later, because you can open that cupboard and take a plank. So the rule is: near you, the cupboard is the truth, and the group only knows **what one of them last saw in it**.

```lua
local count = Larder.count
Larder.count = function(rec, obj)
    count(rec, obj)
    -- one of them stands at the cupboard: they see the rest of it too
    if g ~= nil and Larder.mine(rec, obj) then Commons.look(g, obj) end
end
```

Take a plank out while nobody is looking, and they still think it is there. The next one who opens the cupboard knows better. That is not a bug to fix: it is how it is for people too.

**Never "enough".** How short is a group of food? Not "under three days: short". That would make every group do the same thing at the same number.

```lua
food = function(h) return math.exp(-(h.food / h.heads / Pack.FOOD_DAY) / Commons.DAYS) + ... end
```

`math.exp(-x)` is 1 at nothing and gets smaller and smaller without ever reaching 0. With no food the answer is 1. With three days a head it is about a third. With nine days, about a twentieth. More always helps a little less, and it never switches off.

**What went wrong.**
- A check passed that should not have. It took all but one thing out of the stores and then looked whether a hungry member got "one thing, because food is tight". With one thing there, they would have got one thing anyway. I only saw it because I broke the rule on purpose and the check stayed green. A check you have never seen fail has not told you anything yet.

**Try it.** In `HN_Commons.lua`, set `Commons.PRICE = 0` and run the checks: somebody from a starving house now sells you their bread as cheaply as somebody who lives alone.

## G4. An errand is a note in the save, not a walk (groups)

**What we built.** Groups deal with each other. A hungry household sends two people to ask friends for food. What they are given is a debt, due in a week. A group whose member was robbed sends somebody to say "stay away". Promises are kept or broken, and a truce can be made and broken. Every one of these is carried by real people who are away from home while it lasts.

**How does somebody walk for an hour when nobody is there to see it?** They do not. Far away nothing moves. An errand is one small table in the save:

```lua
local t = { id = nextId("t"), k = kind, from = gid, to = to, who = {}, at = now, arrive = now + walk, stage = "out", ... }
```

`arrive` is just a time: now, plus how long the walk would take. Once a game hour the mod looks at every errand and asks "is it that time yet?". If yes, the people are put at the other house, the talking happens in one go, and the errand is turned round: `stage = "back"`, with a new time. An hour or two later they are put back home. In between, each of them carries a mark (`rec.pp`) that tells the rest of the mod "this one is out, leave them alone".

So a walk of an hour costs one compare an hour. That is why a hundred people can be travelling on a weak PC.

**One list of rules, tried in order.** What does a group do today? Pay a debt, warn somebody, ask for food, bring a gift. They are tried in that order and the first one that fits is the day's one thing:

```lua
Envoy.thinkers = { Envoy.think }
for i = 1, #Envoy.thinkers do
    local did = Envoy.thinkers[i](gid, g, now)
    if did ~= nil then return end
end
```

A list of functions is a list like any other. Later files put their own function in it: war goes in front, trade at the back. Nobody has to edit this file to add a new kind of thing a group can do.

**What went wrong.**
- My first checks all failed at once: nobody ever arrived. The two test houses were 300 tiles apart, which is an hour and a half of walking, and the check looked after one hour. The code was right and the test was wrong. When everything fails together, suspect the set-up before the code.
- I wanted to change `40000, 40300` into `40000, 40100` in twenty places with one search pattern, and nothing changed. In the pattern, `\1300` did not mean "the first match, then 300": the tool read the digits together as something else. It said nothing; I only saw it because the same checks failed again. After a search-and-replace, look at what it did.
- Two checks could not fail. "Badly hurt people stay home" passed with that rule taken out, because another rule (hurt people are less willing) happened to keep the same two at home. I made them very brave, and then only the real rule could keep them in.

**Try it.** In `HN_Envoy.lua`, set `Envoy.DOUBLE = 1` and run `lua5.1 tests/test_groups.lua`: doing the same thing again after a warning is no worse than the first time, and the check for it fails.

## G5. A price nobody wrote down (groups)

**What we built.** Groups trade. A household with too many apples and no bandages sends two people, apples in their packs, to a house that has bandages. There is no money and no price list anywhere in the mod.

**So where does the price come from?** From one small function that answers: what is this thing worth to this group, right now?

```lua
v = Commons.amount(e, kind, now) * (Barter.UNIT[kind] or 0.1) * (Barter.LEAST + Commons.short(gid, kind, now))
```

How much of it there is, times how short they are of that kind. An apple is worth a lot to hungry people and next to nothing to people with a full cellar. Then the swap is a loop: the hosts put one thing after another on the table **as long as it is still worth it to them**, and then the callers look at the pile and say yes or no.

```lua
if (lossB + cost) * (1 + edgeB) <= gainB then ... get[#get + 1] = stock[i] end
```

In the checks, a hungry house gave six bandages for eight apples. A house full of food gave one bandage for three. Nobody typed "a bandage costs three apples": it came out of the two houses' needs. That is what Joe asked for on 2026-12-24: prices that follow what people need.

**Each one more counts for less.** The first bandage you get is worth more to you than the sixth. `Barter.NEXT ^ (i - 1)` does that: 1, then 0.85, then 0.72 ... The `^` is "to the power of". Without it, somebody would swap everything they own for one kind of thing.

**What went wrong.**
- The first check said a group with apples wanted "food" and looked for bandages. It wanted weapons, and water even more: my made-up people had neither. The code was right again. In a test, everything you did not set up is still there, being zero, and zero water is a very loud need.
- I had written a check "a full house will not swap bandages for apples". It failed, and it was the check that was wrong: of course they will, for more apples. I had expected a wall where there is a slope. The check now says "they want a good many more", which is the thing worth checking.

**Try it.** In `HN_Barter.lua`, set `Barter.NEXT = 1` and `Barter.DEAR = 1` and run `lua5.1 tests/test_groups.lua`: look at the line with "apples into their stores" to see how the swap changes when the sixth bandage is worth as much as the first.

## G6. A fight with nobody watching (groups)

**What we built.** Groups can come to blows. Always in the same order: a warning, a demand at the door, and only after a refusal a raid. Each member decides for themselves whether to go. Far away the fight is worked out, with real wounds, and afterwards the losers come back for more, ask for a truce, or pack up and leave. Every wound and every lost fight is added up, so in the end people are tired of it.

**How do you work out a fight nobody sees?** In rounds. Each round, add up each side's strength and give each side some luck:

```lua
local function power(s)
    local v = 0
    for i = 1, #s.all do if not s.all[i].out then v = v + Group.might(s.all[i].r) * s.all[i].f end end
    return v * (1 + (roll() * 2 - 1) * War.LUCK)
end
```

`roll()` is a number from 0 to 1. Times two, less one, it runs from -1 to 1. Times `War.LUCK` (0.4) it is "up to 40 in 100 more or less". Whoever has less that round has somebody wounded, by the same wound rules as a survivor standing next to you. Two wounds and you are out of it. A third of a side out: that side breaks.

In the checks, people with bare hands fought people with knives sixty times and won eighteen. That was Joe's rule in his earlier mod: real upsets for the smaller side, not "stronger wins".

**Nobody decides for the group.** `War.wouldGo` is asked of each person: their own anger, hunger, nerve and loyalty, against their fear and what the quarrel has cost. If nobody says yes, nobody goes, and that evening counts as one more thing the quarrel has cost. There is no line of code that says "the group attacks".

**What went wrong.** The best find of the night, and I did not go looking for it.
- A check about frightened people kept passing when I took the fear out of the code. So I printed one person's numbers: what they held against the others was about nothing, and their fear was 343. The cause was two rules I had written hours earlier. A group keeps at most sixteen reasons about a side and drops the lightest. And every fright was written down as a reason of its own. Eighteen frights at 36 each pushed out six beatings at 24 each. The group remembered being scared and forgot what for.
- Two fixes. A fright is now kept **with** the thing that caused it, not next to it. And fear does not add up like deeds do: the worst fright counts whole, the rest a quarter.
- The lesson is about the breaking-on-purpose check. It did not find a bug in the line I broke. It found one somewhere else, because a number that should have mattered did not.
- Three people with axes lost to three people with knives. I thought that was a bug too. It was the rule "those who fight for their own house count for more" doing its job. Before you fix a surprising result, work it out by hand once.

**Try it.** In `HN_War.lua`, set `War.HOME = 1` and run `lua5.1 tests/test_groups.lua`: the check "those who fight for their own house hold it" fails, because now nobody has a reason to stay behind their own door.

## G7. Somebody else reads it (groups)

**What we built.** A Groups self-test for the game, a made-up month of six households, and then two helpers who had not written any of it read the code and looked only for faults a player would meet. They found eighteen. Every one is fixed and has a check of its own now.

**Why did 300 green checks miss eighteen faults?** Because I wrote the checks, and I only checked what I had thought of. Three of theirs show the kinds:

- **"The part that keeps the house keeps the stores."** I wrote that in the plan and then wrote code that gave the group to whichever set of people came first in a sorted list. Two people moved out, had lower numbers than the two who stayed, and took the group and its whole larder with them. My check had three stay and one leave, so the bigger half won, and it looked right. The rule is now what the plan says: the house first.

```lua
for _, c in ipairs(order) do
    for _, hid in ipairs(c.hh) do
        local gid = byHouse[hid]
        if gid ~= nil and not claimed[gid] and (c.gid == nil or older(gid, c.gid)) then c.gid = gid end
    end
end
```

- **A debt "paid" with empty hands, every day, for ever.** A group counted its food (pockets, cupboard, list), found it had enough, and sent somebody to pay. But only what is on the list can be carried far away, and the list was empty. So he walked over with nothing, the debt stayed, and the next day he went again. And because paying is the first thing a group thinks about, it never did anything else. One question asked in two places with two different answers: "do we have it?" and "can we carry it?".

- **Things aimed at you happened only in their heads.** A group that meant to warn you counted you as warned at once, and what you did afterwards counted double, though nobody had said a word to you. Then it "demanded", then it was "refused", all by itself. Now nothing counts until one of them has said it to your face (`Envoy.told`), and a no is only a no when you gave it (`Envoy.refused`).

**The made-up month.** Before the helpers, one long run showed something no single check could: hungry groups walking to equally hungry neighbours, being turned away, and resenting it, over and over. Each step was right. The whole was silly. Now a group that hears "we have none to spare" does not hold it against anybody, remembers it, and stays home that week.

**What to take from it.**
- A check proves the case you thought of. Somebody else thinks of other cases. Do both.
- When a rule is in the plan in one sentence, write that sentence as a check, word for word, before the code.
- Ask the reader for proof. Every one of the eighteen came with "this situation, this line, this is what the player ends up with". That is why none of them was an argument.

**Try it.** In `HN_Group.lua`, in `Group.sync`, change `if n * 2 > (olds[gid] or 0)` to `if n > 0` and run `lua5.1 tests/test_groups.lua`: one of a pair moves in with you, and your group suddenly has the pair's things.

## W1. Roads: reading the game's map without loading it

**What we built.** `HN_Roads.lua`. Far-away people need roads to walk on. The game keeps a list of zones for the whole map from the moment a world starts: roads are zones of type "Nav", towns are "TownZone". We cut the map into squares of 16 tiles and note for each: road, town or water. Then we look for the cheapest way over the squares.

**The idea: a cache.** A cache is a table where you keep an answer so you never have to work it out twice. Reading the zones of a piece of map costs a game call and a loop, so we do it the first time somebody asks and keep the result:

```lua
function Roads.cell(cx, cy)
    local k = cx * 4096 + cy
    local c = cells[k]
    if c ~= nil then return c end        -- asked before: hand back what we kept
    c = { road = {}, town = {}, water = {}, px = {}, py = {} }
    cells[k] = c                         -- keep it BEFORE the read ...
    HN.tryOnce("roads.read", read, c, cx, cy)
    return c
end
```

**Why it works.** The key `cx * 4096 + cy` turns two numbers into one, so the table needs no string made for every lookup (strings cost memory each time; numbers don't). And the cell goes into the table before it is read: if the game call fails, the empty cell stays, and the next ask does not try again and fail again. An empty cell just means "open country here", so people walk straight lines. Nothing breaks.

**The second idea: work in slices.** A long route looks at thousands of squares. Done in one go, the game would stutter. So the search is an object you can come back to: `Roads.plan(...)` starts it, `Roads.work(job, 300)` does 300 squares and says whether it is done. All it needs for that is to keep its lists in the job table and not in local variables.

**What went wrong.** The first version let a route leave the straight line by only 160 tiles. A test with a river and a bridge 200 tiles downstream failed: the person swam. Widened to 320 tiles, and the search was made greedier so the wider strip costs no more work.

**Try it yourself.** In `HN_Roads.lua`, change `Roads.COST.open` from 2.5 to 1. Roads now cost the same as fields, so everybody walks straight lines. Run `lua5.1 tests/test_livingworld.lua` and see which checks notice.

## 285. It worked on the desk (v0.3.30)

**What we did.** Six chats wrote parts of the mod on the same night. One chat joined them all, read them, and then ran them in the game.

**What went wrong.** The groups part passed 300 checks. In the game it did not even load, and nothing of it worked. The message was: `Index 200 out of bounds for length 200`.

**Why.** Every `local` needs a place in a list. The game keeps that list 200 long for each function when debug is on, and it never frees a place again, also not when a loop has ended. Ordinary Lua does free them, so on the desk nobody noticed.

```lua
for _, c in ipairs(order) do   -- 5 places: _, c, and three hidden ones for the loop itself
    local votes = {}           -- 1 more
end                            -- ordinary Lua gives the 6 back here. The game, in debug, does not
```

**The fix.** One function of 218 became three smaller ones. And `tools/locals.sh` now counts them, so the desk knows it too.

**The bigger lesson.** The desk is a drawing of the game. Four things the fighters did perfectly on the desk failed in the game: people who fall there fall on the spot, in the game they stumble back a step or two, so nobody could reach them to help. Each time we made the drawing a bit more like the game first, saw the same mistake there, and only then mended it.

**Try it.** Run `bash tools/locals.sh . 150` in the mod's folder. It shows every function that is getting big. `HN_Runtime.lua` is at the top.

## 285. A small map out of rectangles (v0.3.31)

**What we built.** The base mode's new look: a floor plan of your base that is always there, a main area and a yard, and land you can pull to another size.

**The idea: one scale, one corner.** A map looks hard. It is two numbers. `k` is how many pixels a tile gets, and `x1, y1` is the tile in its top left corner. Then every tile has its place, and every pixel its tile:

```lua
local x = n.ox + math.floor((a[1] - x1) * k)                    -- tile to pixel
return math.floor((x - n.ox) / n.k + n.x1)                      -- pixel to tile
```

The second line is the first one backwards. That is all that is needed to point at the plan and light up the spot in the world.

**Do the slow part once.** Asking the game for the rooms of every house takes a while. They do not move. So the plan is worked out once, kept in a table, and only made again when the base, the floor or the size changes (`n.n == Base.n`). Each frame only draws the list. The mode takes 0.8 thousandths of a second a frame with the map in it.

**What went wrong.** The new words on the screen vanished. I had typed them into the game's file, but that file is *built* from `writing/ui.txt`, and the next build wiped them out. When a file is made by a tool, change what it is made from.

**Try it.** In `HN_BasePlan.lua`, change `Plan.YARD` to `{ 0.4, 0.6, 1 }` and open the base mode.

## 286. Not theirs, only in their arms (v0.3.32)

**What we built.** Stores by kind, a drop box your people sort, beds for the crew, a sick bay, a body dump, a woodlot, the alarm, and work to give people.

**The problem.** Somebody takes a bat out of the drop box to bring it to the weapons store. In our mod whatever is in `rec.inv` is *theirs*: they would swing the bat at the next zombie, or count it as "I have a weapon now" and stop looking for one.

**The idea: a second list.** What they carry for the base is kept apart, with a note where it is to go:

```lua
rec.haul[#rec.haul + 1] = { e = e, s = s }     -- the thing, and the kind of store
```

Nobody who asks about weapons ever sees it. But it has to weigh something, and it has to lie with them when they die. For that the old functions are wrapped, not changed:

```lua
local load = Carry.load
function Carry.load(rec) if rec.haul == nil then return load(rec) end return load(rec) + hauled(rec) end
```

Every place in the mod that asks "how much do you carry?" gets the new answer and never knew anything changed.

**What went wrong.** Three things, all found by the checks at the desk:

- A woodcutter stood before a log for ever. "Is it still the same log?" was asked with `==`, and two tables with the same numbers in them are not the same table. Compare the numbers.
- Planks were counted twice, because the yard lies over the house and both were looked through. Now a square is looked at once.
- The woodcutter left the axe in the woods. It goes back in their arms now, for the tool store.

**Try it.** In `HN_Zone.lua`, set `Zone.JOB` to 0, and see who still does the sorting after you made somebody the storekeeper.

## 287. A day in 24 letters (v0.3.32)

**What we built.** The overview, and a table where you paint when each of your people works, sleeps and has time off.

**The idea: save it as a word.** A day has 24 hours, and each is one of four things. That is a word of 24 letters:

```lua
rec.hours = "sssssssawwwwwwwwwwffffss"
return string.sub(rec.hours, h + 1, h + 1)      -- what is it now?
```

One small string to save, nothing to go through, and you can read it yourself in the log. If all of it is "a" (whatever), nothing is saved at all.

**Where it acts.** In one place. Every goal asks `Goals.mayHook` before it counts. In free hours that says no to work, in work hours it says no to bed (unless they can hardly stand). No goal had to be changed.

**What went wrong.** In the game nobody did anything, and at the desk all was green. The mod keeps count of how many bases there are, so that asking costs nothing. The count was taken before the first base was made, and nobody told it to count again. At the desk the base was always there first. The check now asks once *before*. When something is remembered, find everybody who changes it.

**Try it.** Paint somebody's night as work and their day as sleep, and make them a guard.

## 288. Joining two halves that never met (v0.3.40)

**What we built.** The Trade tab: your people take goods out of the trade stall, walk to another group, swap, and bring home what they got.

**The problem.** One chat had written trade between groups far away, on paper: numbers and lists, no bodies. Another had written the base: real people, real crates. The paper side refused to send anybody from a house you stand in, and that is the only house you would ever send them from.

**The idea: hand over at the edge.** Near you they are bodies with a goal (`trek`): fetch, wait for each other, walk off. The moment the last of them is out of the world that is loaded round you, the same people become an errand on paper:

```lua
for i = 1, #all do if HN.RT.bodies[all[i].id] ~= nil then return end end   -- not all of them yet
local trip = Envoy.start(t.gid, t.k, t.to, all, data, now, { x = rec.x, y = rec.y })
```

Neither half had to learn how the other works. Only the edge between them had to be written.

**What went wrong.** Nearly everything on the way home. The test put them beside the player ("the road cut short"), and passed. A second pair of eyes asked: and who walks them in? Nobody did. While you stayed at home they would have stood 90 tiles off for ever. And their old order to walk away was still in the save, so once home they went off again. A test that skips a part says nothing about that part. It walks all of it now.

**Whose is it?** On the way home they carry their own hammer and your bandages. So everything they had when they left gets a mark (`x.ow = true`). What has no mark when they come back is the base's. Marking the few things you know is easier than following the many you don't.

**Try it.** In `HN_Deal.lua`, set `Deal.THINGS` to 2, and see what a poor trade looks like.

## 289. The frame that was not drawn (v0.3.41)

**What we fixed.** The base screen flickered. Joe saw it. I had looked at a dozen pictures of it and seen nothing, because a picture is one frame.

**The cause.** Twice a second the screen works out its numbers anew. Among the things it threw away was the text at the right. And the drawing said:

```lua
elseif BM.tabCard == nil then BM.tabCard = card(...)      -- make it
else drawCard(BM.tabCard) end                             -- or draw it
```

Make it *or* draw it. In the frame in which it was made it was not drawn. One frame of nothing, twice a second: that is a flicker. The rule: make what is missing, and then draw, always.

There was a second one. When you set a mark, all that was known of your stores was thrown away until the base had been looked through again, so every number fell to nothing for a moment. Now the old numbers stay until the new ones are there.

**The check that finds it.** Draw forty frames with nothing going on, and compare each with the first. If anything comes or goes, it flickers:

```lua
if table.concat(drew, "|") ~= first then bad = true end
```

It went red on eight of nine places before the fix. It runs over every tab now, and over every tab that comes later.

**Also in this build.** Everything says what it is: point at a tab, a kind, a picture, a warning. A bar at the top says what to do with what is in your hand. And a check reads every word the screen asks for and looks whether somebody has written it.

**Try it.** In `HN_BaseMode.lua`, put `BM.tabCard = nil` at the end of `BM.fill` and run the checks.

## 290. Suggest first, do it second (v0.3.42)

**What we built.** One press, and the base screen shows what could go where. Then you say yes, or leave things out.

**The idea: a table that does nothing.** `Setup.look` goes over the house and gives back a list:

```lua
p.marks = { { k = "store", s = "meds", x = 39007, y = 39000, z = 0 }, ... }
```

That is all it does. It marks nothing. The screen draws the list, a click puts `m.no = true` on one of them, and `Setup.take` marks what is left. Because looking and doing are two functions, showing it first costs nothing extra, "no, thanks" is one line (`BM.prop = nil`), and the check can ask "is really nothing marked yet?".

**How it picks.** Every use has a small table of what suits it: `medicine = 12` for the bathroom cabinet, `counter = 1` if there is nothing better. The best cupboard that is still free wins. No list of house plans, so it works in a house nobody ever tried.

**What went wrong.** A check I had made an hour before found it: it reads every word the screen asks for. Two reasons for going out had come from another chat (warm clothes, something for a fire), and nobody had written the words for them.

**Try it.** In `HN_Setup.lua`, give `fridge` in the row for "drop" a 20, and see what the drop box becomes.

## 291. The game keeps two notes, we changed one (v0.3.42)

**What we built.** Nothing new: a fix. A body dragged to the dump could suddenly be "11 tiles behind".

**The idea: the same fact in two places.** The game notes where a body lies twice: `current` and `square`. When it takes a body off the ground it looks at `square`. We only wrote the other one. So each step put the body on a new square's list and never took it off the last. One body, listed on every square it came over.

```lua
sq:addCorpse(dead, true)
dead:setSquare(sq) -- the one the game reads when it takes it away again
dead:setCurrent(sq)
```

**How we found it.** The test measured the greatest distance, and one odd number in five runs was enough to look. A line in the log at that very moment said "last pulled 1 ms ago": so it was never late, it was far away from the start. My first guess (too slow) was wrong, and one number settled it.

**What went wrong.** Our stand-in body for the desk checks had only one note, so the desk could never see it. Now it has both, like the game's.

**Try it.** Take the `setSquare` line out and run the checks: "two bodies are on two squares" fails and says how many squares it found.

## 290. A seat is a number we keep (v0.3.42)

**What we built.** People who are with you get into your car, ride, and get out. Driving themselves comes next (`driving-plan.md`).

**The idea: read what the game does before you use it.** The game has a call that puts anybody in a car seat. It works for one of our bodies, and both studies said so. But reading on in the game's own code showed what happens next: on a hard crash the game hands out wounds to everybody in its seat list, and reads each one's wound sheet. Our bodies are zombie bodies, and a zombie has no wound sheet. The game would break in the middle of its own car update. So we do not use the game's seat list at all. A seat is a number in our own save:

```lua
rec.ride = { seat = seat, car = v:getSqlId() }   -- saved: which seat, which car
Ride.on[id], Ride.cars[id] = true, v             -- this session: the car itself
```

and the body stays in the car with two plain switches the game already has:

```lua
body:setDoRender(false)   -- not drawn (the game draws nobody in a car, you neither)
body:setVehicle(v)        -- the car's: a car does not run over its own people
```

**Why it works.** Nothing in the game knows they are passengers, so nothing in the game can trip over them. What a passenger needs we do ourselves: a crash that hurts you fires an event, and we give them the same sum (`Ride.crash`).

**Nothing every frame.** A body nobody can see does not have to be in the right place sixty times a second. It is moved four times a second, and only when the car has moved:

```lua
if HN.dist2(x, y, body:getX(), body:getY()) > Ride.MOVED * Ride.MOVED then put(body, x, y, v:getZ()) end
```

**What went wrong, and how we found it.** "Sitting in a car, their thinking on foot rests" was red on the desk. The switch for that is a hook, and `HN_Ride` set it. But a file loaded later set the same hook again and threw ours away: the last one to write wins. Now the later one asks the earlier one first:

```lua
local heldBefore = Chase.holdHook
Chase.holdHook = function(body) return (heldBefore ~= nil and heldBefore(body) == true) or ... end
```

Rule for every hook: keep what was there, and call it.

**What the desk could not find.** A second reader, who had not written it, found the worst fault in a minute: the code asked `next(Ride.on)` whether anybody rides. Real Lua has `next`. The game's Lua (Kahlua) does not, and our desk runs real Lua. In the game, nobody was carried along and nobody ever got out; the first run in the game showed exactly that. Now it is one step into `pairs`:

```lua
local function anyone()
    for _ in pairs(Ride.on) do return true end
    return false
end
```

There is a desk check that reads the mod's files for `next(`. It had a list of files, and the new file was not on it. A check with a list only guards what is on the list: put a new file on it the day it is made.

The same reader found that somebody 1.4 tiles from a door stood there for nine seconds: too far to get in (1.3), too near for a walk to begin (1.6). Two numbers from two files that had never met.

**Breaking it on purpose.** 47 small breaks were made in the new code, one at a time (a seat at the wheel allowed, getting out of a rolling car, a body never moved along, in through a wall, and so on). The checks caught all but four the first time, and each of the four got a check of its own.

**Try it.** In `HN_Ride.lua`, set `Ride.SLOW` to 30 and see them jump out of a car that still rolls.

## The land and graves 1. Use the fight you already have

**What we built.** People who live somewhere go out by day and kill the zombies they have seen round their home. One goes if one is enough, more if it takes more, nobody if there are too many.

**The idea: hand it over.** Fighting is the hardest thing in this mod: reach, breath, fear, backing off, the way out. We did not write any of it again. A friend who comes to help you is given a zombie in one line, and now so is somebody on a round:

```lua
st.part = { k = "mates", z = z, seen = now, at = now, cull = true }
```

From there the old code takes over. All that is new is who goes, for which one, and when they stop.

**What to look out for.** While they fight, their goal is paused, so nothing in the goal runs. Whoever counts the kills has to stand outside it: `Cull.step`, once a second.

**Try it.** In `HN_Cull.lua` set `Cull.SPARE = 3`: they go out for far too many.

## The land and graves 2. A job somebody else can finish

**What we built.** Those who were close to somebody bury them: dig a real grave, drag the body there, lay the things beside it, fill it in, and say a few words.

**The idea: write on the job, not on the worker.** Digging, carrying and filling take a while, and something always comes between: a zombie, the night, hunger. So how far it has got is not kept with the person but with the dead:

```lua
e.g      -- the grave dug for them
e.inn    -- they lie in it
e.full   -- it is filled in
```

Each second the same questions are asked from the top: is there a grave? Is the body in it? Is it full? Whoever comes next, tomorrow or after a save, goes on at the right place without knowing who began.

**Try it.** In `HN_Bury.lua` set `Bury.FAR = 7`: the graves come very close to the house.

## The land and graves 3. A stand-in that was too kind

**What happened.** All my checks on burying were green, and a reader proved that a body dragged ten steps would have lain in ten places after a save.

**Why.** A corpse in the game remembers two squares: where it is now, and whose list it is on. Moving it changed only the first. So each step put it on one more list and never took it off the last one:

```lua
dead:setCurrent(sq)
dead:setSquare(sq)   -- this line was missing
```

My stand-in corpse for the desk checks had only ONE square. It was simpler than the real thing exactly where the real thing bites, so it could not fail. Now it has both, and with the line taken out the check fails.

**Keep this one.** When you make a stand-in for something in the game, look up how the game does it first. A stand-in made from what you think happens only checks what you think.

**The body dump on the main branch moves bodies the same way** and needs the same line.

## The land and graves 4. Look first, then look again

**What we built.** They pile the dead zombies up, somebody stands by with water, and only then is the pile lit. The watch puts out what catches beside it.

**The idea: a check gets old.** Whether the place is safe is asked when it is chosen. But carrying bodies there takes hours, and in the meantime you may have parked a car there. So the same question is asked again in the very second before it is lit:

```lua
local sqs, why = Pyre.ready(rec, p)
if sqs == nil then return over("does not light the pile: " .. why, 360) end
```

The same for the watch (still there? still has water?) and for anybody who stands too near. Asking costs little. A fire that should not have been lit costs a house.

**The other half.** Anything that can go on without you needs an end of its own. A fire of theirs goes out when you are too far off to see it, when it has burnt too long, and it is looked after again when you load a save. None of these happen on a good day. They are there for the others.

**Try it.** In `HN_Pyre.lua` set `Pyre.CLEAR = 8`: round most houses they find no place any more, and nothing is burnt.

**What went wrong.** My first version called every natural floor safe. A reader looked at the game's own list of tiles and found that only grass and sand slow a fire. Dirt takes nothing from it, so on a dirt yard the fire would have run to the house. Now the number in the tile's name is asked:

```lua
if n ~= nil then return n < 64 and HN.mod(n, 16) < 8 end -- grass and sand; not dirt, not clay
```

One name can cover things that behave differently. Look at the whole list before you trust the name.

**What only the game could show.** On the desk all was green, but in the game nobody lit the pile, five times over, each time for another reason. Guessing got me nowhere. So I gave the question a name and had everybody answer it out loud:

```lua
if Pyre.petrol(rec) == nil then return "no petrol" end
if not inReach(p) then return "you are too far off" end
```

A test that says only "no" leaves you guessing. One that says WHY is half the repair.

## Prices. What is it worth? (prices)

**What we built.** Every thing has a value of its own now, and that value moves with the world, with who the people are, and with what they have already.

**The idea: price the pile, not the thing.** The easy way is a price for each thing: "an axe is 3". Then you need a second price for buying, a third for a second axe, and somebody always finds two prices that don't match and trades between them for ever. So we never ask "what is an axe worth?". We ask "what is all they have worth, with the axe and without it?"

```lua
local was = listWorth(book, g)      -- what their weapons are worth together
insert(g.v, p.v)                    -- put the axe in
return listWorth(book, g) - was     -- so much more: that is what the axe is worth to them
```

Take the axe out again and you get the same number back, with a minus. There and back is always zero, whatever you trade in between. Nobody has to write a rule against cheating, because there is nothing to cheat.

**Where the numbers come from.** The game knows how hard an axe hits and how long it lasts. We ask it, once for each kind of thing, and keep the answer in a table. That's why things from other mods have a price too. Only a few things are written by hand: no number in the game says that antibiotics save lives.

**What went wrong.** Three times the pile was not counted the same way before and after:

- A tin of beans was worth half to somebody without a can opener. So: sell them the opener, sell them the beans at the full price, buy the opener back, buy the beans back at half. Tins count in full now.
- Planks a group had asked for were bought dear, and once they had enough they were sold back cheap. Now they are worth the same as long as the group needs that many.
- The hungry house got less hungry when one of them bought food. The price before the swap knew that, the price after it didn't.

They were found by asking of each number: is it the same before and after? Since then a made-up trader keeps watch in the checks: he tries fifteen hundred swaps on three people, and we look at who got poorer.

**Somebody else reads it.** Two readers who had not written it found fifteen faults more. The best one: the game lets you pack six tins into a box. The box had a price of its own, so a man with a full larder gave sixteen tins for a box of six. A box has no price now. It is taken apart, and what counts is what is in it. And a mistake in the checks themselves: they used a stand-in for the game's list of skills that knew every name. The real one does not know "FirstAid" (it calls that skill "Doctor"), so first aid books were worth nothing and all was green.

**Try it.** In `HN_Value.lua`, set `["Base.Pencil"] = 5` in the hand-written list (`Value.HAND`), and see what they give you for a pencil. Then offer them ten.

## 292. A number that weighs, not a rule that locks (v0.3.43)

**What we built.** The Work tab: everybody has a number from 1 to 4 for every work, or never.

**The idea: multiply.** Every survivor already gives each thing they could do a score, and does the highest. So the number does not need a new system. It is one factor on a score that was there:

```lua
Zone.RANK = { 1.6, 1.265, 1, 0.79 }
s = s * Zone.RANK[n]
```

Why those numbers? Building scores 24, felling trees 19. For "wood at 1" to win over "building at 2", a step has to be bigger than 24 / 19 = 1.263. So it is 1.265. And 24 x 1.6 is 38: still far under real hunger (60). Nobody starves because of a number.

**Sorting a list.** `table.sort` wants a function that says which of two comes first. For two with the same value it needs a second answer, or lines jump about while you look:

```lua
if p ~= q then return p < q end
return a.name < b.name
```

**What nearly went wrong.** The first idea was to add points. On paper it broke at once: with enough logs in the store, felling trees is worth 1 point ("no hurry"), and plus 11 for the number they would go on for ever. Multiplied, a small wish stays small.

**Try it.** In `HN_Module.lua`, change `medical = "sleep"` to `"work"` in `Module.TYPES` and see where the sick bed goes.

## 286. A job that does a little, and remembers where it got to (spawning)

**What we built.** `HN_Spawn.lua`. A new world now has people in it: 25 by default, alone or in pairs, in real houses all over the map. Later, newcomers walk in from the edge.

**The problem.** Making 25 people means picking 20 houses, reading their rooms, and making each person's trade, traits and name. Done in one go as the world starts, that is a freeze on a weak PC. And it must happen once per world, not every time the save is loaded.

**The idea: keep the progress in the save, and do one piece per pass.** The scheduler calls this once a second. Each call makes one household and writes down how far it has got:

```lua
function Spawn.startStep()
    local s = Spawn.state()            -- a table inside the save
    if s.done then return end          -- one compare, for the rest of the world's life
    ...
    if s.made < s.want and (s.miss or 0) < Spawn.MISSES then
        local n = HN.tryOnce("spawn.household", Spawn.household, s, Places.now())
        if n == nil then s.miss = Spawn.MISSES
        elseif n == 0 then s.miss = (s.miss or 0) + 1
        else s.made, s.miss = s.made + n, 0 end
        return
    end
    s.done = true
end
```

**Why it works.**
- `s` is part of the save, so `s.made` survives a save and a load. Saved after 8 people, the next session carries on to 25 and stops. Nobody is made twice.
- One household per call is small work, so no frame is long.
- Three answers come back from one call: a number over 0 (made that many), 0 (no house found this time, try again), and `nil` (the code itself failed). They are kept apart on purpose. "No house this time" is normal and is counted, so a map with no houses gives up after 120 tries. "It failed" stops at once, so a broken call is not tried every second for ever.

**The house list.** There is no list of towns in the mod. The game keeps every building of the whole map, and of every map mod, in one list from the start (`getBuildings()`). Picking by dice from that list puts more people where there are more houses, with no knowledge of the map at all.

**What went wrong.** In the big desk check only 2 of 25 people were made. The pretend game's dice do not roll: they count up 1, 2, 3. So "pick a house by dice" picked the same house 120 times and gave up. The real game's dice are fine. The lesson: when a test gives a strange number, ask first what the pretend game is doing. That check now has dice of its own.

**Try it.** In `HN_Spawn.lua` set `Spawn.PAIR = 1`. Now every household is a pair. Run `lua5.1 tests/test_spawn.lua` and read which checks complain, and which one proves that three wanted people still come out as two and one, not four.

## 287. Three numbers the game gave us that were not what they looked like

**What happened.** The spawning code passed every desk check. Then two readers who had not written it went through it with the game's own program open beside them. They found three places where the game answered a question, and the answer meant something else.

**1. "How big is the map?"** The game has `getMinX()` and `getMaxX()`. They say -250 to 250 cells, for every map. That is the real map plus 64,000 tiles of made-up wilderness on each side. Newcomers "at the edge of the map" would have been made out there for ever. The real map is cells 0 to 77. So we stopped asking, and measure it ourselves: walk the building list once and keep the smallest and largest place.

```lua
local d = list:get(box.i)
local x, y = d:getX(), d:getY()
if x < box.x0 then box.x0 = x end
if x > box.x1 then box.x1 = x end
```

**2. "Which buildings are in this box?"** `getBuildingsIntersecting(x, y, w, h, list)` takes a width and a height. But to decide which pieces of the map to look in, it reads the size of the whole map where it should read your box. A small box works. A box 1,800 tiles wide comes back with only its north-west corner, and no error. So a wide box is now asked one map cell at a time.

**3. "What day is it?"** `getWorldAgeHours()` starts counting at seven in the morning, not at midnight. "Day times 24, plus 8 hours" is therefore three in the afternoon. For a clock time, ask the clock (`HN.hourOfDay()`), and add the hours still to go.

**Why the desk missed all three.** The desk has a pretend game that we wrote. It answers the way we believed the game answers. A wrong belief gets written into the code and into the pretend game, and the two agree with each other.

**The idea to keep.** When a number comes from the game, check once what it really is: print it in the game, or read how the game works it out (`javap -c`). The World self-test button now prints the map's size both ways, so the next surprise shows on one press.

**Try it.** In the game, open the test window, page World, and press "World self-test". Read the line "the built map" in the console: our box, and the game's own bounds beside it.

## 288. Everybody against everybody: fine for a street, not for a world

**What we found.** With 1,500 people on the desk, an hour of far-away life took four times as long per person as with 100. Something was growing faster than the number of people. Timing each job showed where: far-away people looking for somebody to meet.

**The old code** asked, for each person, about every other person:

```lua
for id, o in pairs(Store.records()) do
    if id > rec.id and free(o) ... then
        local d2 = HN.dist2(rec.x, rec.y, o.x, o.y)
```

For 20 people that is 400 looks an hour. For 1,500 it is 2,250,000. The work goes up with the square of the people.

**The idea: sort first, then look near.** Once an hour everybody is put into a square of the map, 90 tiles wide (90 is how far apart two can be and still meet). Then each person looks only into their own square and the eight round it:

```lua
local k = math.floor(o.x / Far.R) * 65536 + math.floor(o.y / Far.R)
local l = where[k]
if l == nil then l = {} where[k] = l end
l[#l + 1] = id
```

**Why it works.** Anybody within 90 tiles of you is in your square or one beside it. It cannot be otherwise: the squares are 90 wide. So nothing is missed, and nearly everything far away is never looked at. Sorting 1,500 people is 1,500 steps. The work now goes up with the people, not with their square: 1,071 ms an hour became 22.

**Two more of the same kind.** Once a game minute the mod asked the game about every survivor's home. Asking is only useful for a home on loaded ground, so now it asks only about homes near a player. And choosing a house for a new person asked every person "is this yours?": now a list of taken houses is made once per slice.

**What went wrong on the way.** The test's own dice broke. They multiplied by 1,103,515,245, and a Lua number keeps only about 16 digits: the low digits were lost and the dice fell into a short loop, picking the same house for ever. With 100 people nobody noticed; with 1,500 only 306 were made. A smaller multiplier (16,807) keeps every product exact. And the memory first read 700 MB: that was the pretend game keeping every pretend tin it ever handed out, not the mod. The mod itself holds about 14 MB for 1,500 people.

**The idea to keep.** A loop inside a loop over the same list is fine while the list is short. Before a list is allowed to get long, time it at several sizes and see whether the time per item stays the same.

**Try it.** Run `lua5.1 tests/test_scale.lua 100` and then `... 700`. Compare the line that starts with HOURS: the number of thousandths of a millisecond per person should be about the same.

## 289. One story, kept once, told by several people

**What we built.** `HN_Band.lua`. People who start the game together now have a reason: family, friends, workmates, neighbors. They share one story (where they were when it started, whom they lost), and each can tell it.

**The idea: keep a thing once, and point at it.** Three sisters share a story. If each kept her own copy, the copies could drift apart. So the story is written down once, in a table in the save, under a name. Each sister only holds that name:

```lua
t[id] = s                 -- the story, once
for i = 1, #list do
    list[i].band = id     -- each member: just the name of it
end

function Band.of(rec) return rec ~= nil and rec.band ~= nil and all()[rec.band] or nil end
```

**Why it works.** Whoever is asked, `Band.of` hands back the same table. Change it in one place and everybody's story has changed. This is how a save stays small and true: facts live in one spot, and other things carry a pointer to it.

**A hook that stacks.** The mod's trust has one opening for "anything else that adds trust": `Bond.more`. Three modules now want to add to it. Each one keeps the function that was there, and calls it first:

```lua
local more = Bond.more
Bond.more = function(rec, who, now)
    local v = more ~= nil and more(rec, who, now) or 0
    local k = rec.kin ~= nil and rec.kin[who] or nil
    if k ~= nil then v = v + (Band.TRUST[k] or 0) end
    return v
end
```

`local more = Bond.more` remembers the old one before we replace it. That local lives on inside our new function (a closure), so nobody's addition is lost, in whatever order the files load. Family trust then flows into every place that already asks about trust: sharing food, coming along, moving out. We wrote no rule that says "family stays".

**What went wrong.** Lines came out as "my sister Anna. Family." with a small m. The name is filled into a written sentence, and the filled-in part cannot know it stands first. Fixed by making it always start with a capital and writing every line so that it does stand first. And the main test said "nothing says whether band.has is true": it starts its own pretend game, and nothing there had asked for the new file. One `require` line in the runtime, next to the other talk files.

**Try it.** In `HN_Band.lua` swap the numbers for `coworker` and `sibling` in `Band.TRUST`. Run `lua5.1 tests/test_spawn.lua` and read which check says family should trust each other more than workmates.

## 291. A driver made of sums, tried on a car made of sums (v0.3.43)

**What we built.** One of ours drives a real car: in at the wheel, along a way, slower through a corner, stopping short of somebody in the way, standing at the end, out again.

**The idea: keep the thinking apart from the game.** The game will not drive a car for anybody but a player, so the car is pushed along, every frame. What to push is decided in one function that makes no call to the game at all. It gets numbers and gives numbers:

```lua
-- where the car is, where its nose points, how fast it goes, how long since the last frame
local a, side = Drive.think(c, x, y, fx, fy, v, dt)   -- the push along the nose, and to one side
```

Around it sits the little that touches the game: read the car, call `think`, push.

**Why that is worth it.** A function of numbers can be tried on the desk with a car that is nothing but sums: it speeds up by what it is pushed, it turns as hard as its nose is pushed sideways (the rate the real car showed in the first run in the game), and it rolls. Twelve lines:

```lua
q.v = q.v + (a - 0.12 * q.v) * dt
q.w = q.w + (0.058 * side * D.NOSE - q.w) * dt / 0.25
q.h = q.h + q.w * dt
q.x, q.y = q.x + math.cos(q.h) * q.v * dt, q.y + math.sin(q.h) * q.v * dt
```

**What it found before the game ever saw it.** Two faults. The car ran up to 31 km/h when it meant 25, and it stopped *on* the thing in its way instead of short of it. One cause: on the way up to its speed it had "learned" a big push to hold that speed, and carried it along. Now it only learns near the speed it means:

```lua
if math.abs(err) < Drive.NEAR_MS then c.i = c.i + err * Drive.HOLD * dt else c.i = c.i * (1 - 2 * dt) end
```

Then the first run in the game passed at the first try: 0.8 tiles off its line at the worst, 2.9 tiles short of the person, 0.4 tiles from the end.

**What only the game could tell.** That a car can be pushed at all, and how hard; that the game's brake stops a car dead, so slowing is a push against the roll and the brake is only for standing; that the game sets a parked car down up to twelve degrees off the line you ask for. The first experiment drove straight into a shop wall because of that last one. Measure first, then build.

**A limit to know.** Lua will not load a function with more than 200 local names. The big test file's main function hit it with this section; two names that were only needed for a moment went into a `do ... end` block, and a name inside a block is free again after it.

**Try it.** In `HN_Drive.lua`, set `Drive.TURN_SLOW` to 0 and run the desk checks: the car takes the corner at full speed and leaves its line.

## 290. Two things at once in one folder, and an error the game keeps to itself

**What we built.** Nothing new to play. A test run failed, and finding out why taught two things. Then the Month test, read closely, showed a real fault in old code.

**The failed run.** The game said `require("HumanNature/HN_Band") failed`: it could not find the file with the group stories. The file was fine. The clue was one line higher in the log: `loaded v0.3.40`. This branch is 0.3.30. So the game had loaded somebody else's copy of the mod. Two test runs had started in the same seconds, and each copies its own branch into the one shared game folder before it starts the game. The folder ended up half one branch and half the other.

**The idea: a lock.** When two things must not happen together, the first one puts up a sign and the second one looks for it. Making a folder is a good sign, because the computer does "is it there? if not, make it" as one step. Two runs can never both succeed:

```bash
if mkdir "$L" 2>/dev/null; then got=1; break; fi   # I have the turn
trap 'rmdir "$L"' EXIT                              # give it back, whatever happens
```

"Is a game open? No? Then I start one" is two steps, and two runs can both get "no" before either starts. That is what went wrong.

**The fault the Month test showed.** A cupboard far away is filled by asking the game for a loot list by name. Some rooms name a list the game does not have, and the game then throws an error inside itself. Normally a failed call comes back to us as a failure and `HN.tryOnce` switches it off and says so. This one did not: the game wrote the error in its log, handed back nothing, and carried on. The test said PASS with four errors behind it.

```lua
local known = ProceduralDistributions ~= nil and ProceduralDistributions.list or nil
local function weight(p)
    if known ~= nil and known[p.name] == nil then return 0 end   -- the game has no such list
```

**Why it works.** The names are picked by weight. A name with weight 0 is never picked, so the game is never asked for a list it does not have. We look in the game's own table of lists first, which costs one table lookup.

**What went wrong, and how we found it.** PASS was not the whole truth. The run's report also says `errors +8` beside the step. Reading that number, then the game's full log for those seconds, gave the exact line of ours and the exact line of the game's.

**Try it.** In `tests/test_bootstrap1.lua` find "a list the game does not have". Change `Cans = {}` to `Gone = {}` in that check and run `lua5.1 tests/test_bootstrap1.lua`: read what it says was picked.

## 293. A limit that follows your screen (v0.3.44)

**What we built.** The mod's thinking may only take a little of each frame. That little was always 2 ms. Now it follows the frame rate: about 0.75 ms at 244 frames a second, 2 ms at 60.

**The idea: a share, not a number.** At 244 frames a second a whole frame lasts 4.1 ms, so 2 ms is half of it. At 60 it lasts 16.7, and 2 ms is nothing. A share is fair to both:

```lua
local ms = self.frameMs * Class.SHARE        -- 18 in 100 of what the rest of the frame takes
if ms >= most then return most end           -- never more than before
```

**Why nothing falls behind.** A smaller limit alone would let work pile up when there is a lot of it. So the scheduler looks at how long due work has waited. While that is more than 12 ms the limit grows, a little each frame, up to the old 2 ms. While everything gets done it goes back, slowly. So it settles by itself where the work just fits.

**What went wrong.** Two things. The first version tied the limit to how late the work was: the later, the more. That sounds right, but then the limit is only bigger *while* work is late, so work stayed late, and a quarter less of it got done. It has to remember what it learned, which is what growing and easing do. A test that compared the old and the new on the same work showed it. My own first check had passed both. And the clock counts whole milliseconds. The game has a finer one, `GameTime.getServerTime()`, and I had read its code too fast: it only runs on a server, and in your own game it is always 0. The desk could not know that; one line of the first run in the game ("0 ms a second") gave it away. So now a job's average does it. A job of 0.2 ms reads 0 four times and 1 the fifth: wrong each time, right on the whole.

The same comparison showed an old fault: with more people than there is time for, one group of jobs took every frame and others never ran at all. Now whoever had a frame to itself lets the others go first in the next.

**Try it.** In `HN_Sched.lua` set `Class.LATE_MS` to 100000, so the limit never grows, and run the scheduler's self-test (`lua5.1 tests/test_bootstrap1.lua`, or the button in the test window). The step "nothing piles up" fails and says how far behind the work fell.

## 294. Two halves that each work (v0.3.44)

**What we built.** Seven pieces, written apart, put into one build. Each passed all its own tests. Where they met, three readers who had written none of it proved 29 faults.

**The idea: ask who else touches the same thing.** One piece drags the dead to a pile. Another keeps a friend's body for the grave. Neither knew of the other, so the friend went on the pile. The question that finds this is never "does my piece work?" but "who else picks this up, changes this list, or takes this person?" The mend is often one question more:

```lua
elseif not d:isAnimal() and (HN.Pyre == nil or HN.Pyre.takes(d)) then return d, sq end
```

`HN.Pyre == nil or` matters: the piece still works on its own when the other one is not there.

**How we keep it.** Each fault became a short story in `tests/meets`, told in a fresh world. On the build without the mends 31 of the 48 checks fail, so they do look at the right thing.

**Try it.** Take `and (HN.Pyre == nil or HN.Pyre.takes(d))` out of `HN_Zone.lua` and run `lua5.1 tests/test_meets.lua`. See which story breaks.

## 295. The average was fine, the spikes were not (v0.3.44)

**What we built.** A test that counts long frames and says what was behind each one, and two mends for what it found.

**The idea: an average hides what you feel.** Twenty people cost nothing you could measure on average. But ten times a minute one frame took 16 to 46 ms, and once, when somebody began to clear away the dead, 800. You do not see an average. You see the hitch.

**Two mends that always come up.** One big job, done in bites:

```lua
while Pyre.looked < upTo and getTimestampMs() - from < 1 do   -- a millisecond, then the next frame's turn
```

And the same question asked again and again, asked once and remembered:

```lua
local c = G.sq[k]              -- does anybody know this square already?
if c == nil then ... G.sq[k] = c end
```

Twenty people run round one house: each used to ask the game about every square of the yard. Now the first one asks, and the rest know for five seconds.

**What to watch with remembering.** It can be out of date. So it is kept briefly, and only the answers are kept, never the game's own square: the game uses those again for another place, and we would be reading the wrong yard.

**What went wrong.** The second mend did not do what I said it would. I took it for granted that asking the game was the slow part. The next run in the game said otherwise: a search that knew every square already still took 12 ms. The sums themselves are slow in the game's Lua. So now each square also remembers where one can step from it, which saves about a third, measured by running the game's own Lua engine at the desk. The biggest searches can still be felt. Taking them apart over several frames is the real mend, and it is not built.

**Measure first, then mend.** A guess that sounds right costs more than a stopwatch.

**How we know the ways are the same.** The old and the new search were set the same 1500 tasks on made-up ground.

**Try it.** In `HN_Outside.lua` set `Outside.KEEP_MS` to 0 and run `lua5.1 tests/test_bootstrap1.lua`. The check "the next one round the same corner" fails and says how many squares it had to ask about.

## 292. The same car, written down (v0.3.45)

**What we built.** A car can leave your sight with its driver and be the same car when it is seen again. And somebody on a long trip weighs whether to take a car at all.

**The problem.** The game only keeps a car going where the map is loaded. Joe's rule is that no car is made from nothing. So a car that drives off the loaded map is taken out of the world *as it is*, and set down again where it is left.

**The idea: turn a thing into a plain table.** Everything that makes this car this car goes into a table of plain values: numbers, words, true and false. Plain values can be saved with a person, and survive a reload:

```lua
local d = { s = v:getScriptName(), skin = v:getSkinIndex(), keyId = v:getKeyId(), hot = v:isHotwired(), parts = {} }
for i = 0, v:getPartCount() - 1 do
    local p = v:getPartByIndex(i)
    local e = { id = p:getId(), c = p:getCondition() }
    ...
    d.parts[#d.parts + 1] = e
end
```

Setting it down is the same walk the other way: let the game make a car of that kind, then go over every part and make it what was written. A tyre that was off comes off again; a full tank the game gave is emptied to what it was.

**Why a test with a fake car is worth it here.** The desk check makes a worn car with a life behind it, writes it down, sets it down, and writes *that* down again. The two tables must say the same. 21 breaks were made in the code, one at a time (the lock forgotten, the boot doubled, the key changed). One was missed: the made-up new car had an empty boot, so "the boot is emptied first" could not show. A fake has to be as untidy as the real thing.

**Weighing, not ruling.** Whether to drive is one sum, with nothing in it that says yes or no by itself:

```lua
local v = p.far + p.load + p.hurt + p.tired + p.folk + p.flee - p.fuel - p.dead - p.caution
```

The fuel part is the "need and wealth" Joe asked for. With plenty left after the trip it counts nothing. Under a third of a tank it counts more the less is left, a little at a time. Getting away from danger, it counts for little: that is what the last tank was kept for.

**What the game taught this time.** The first drive down a real road ended against a lamp post. One can stand on a lamp's square, so the driver took it for open ground; the game gives every street lamp a post that stops a car. The driver now reads what stands on a square. Found in the game's own code by looking for what makes a thing solid for cars, not for people.

**Try it.** In `HN_Wheels.lua`, set `Wheels.KEEP` to 0.9 and run the desk checks: nobody drives unless the tank is nearly full.

## 296. A test that passed because nobody lived (v0.3.47)

**What we built.** The stress test of a living world, and first of all a mend for what it would have hidden.

**The idea: a full box throws things away.** Each hour every far-away person gets their hour: eat, drink, sleep, trade. These wait in a queue, and the queue held 4000 at most. That was plenty for one kind of work and 1500 people. But every new piece of the mod added its own hourly work, ten by now: 15,000 an hour. What did not fit was thrown away without a word. With 1500 people nobody far away ever ate, slept or moved.

**Why no test saw it.** The check said "most are alive after a day". They were. Nobody dies if nobody gets hungry. A check has to ask for the thing itself:

```lua
H.expect(r.calls / HOURS >= alive * 0.95, "everybody far away lives every hour")
```

**The mend.** Ten kinds of work share one list of who is there, instead of each writing everybody down again. And if there is ever too much, it is counted and said: "falling behind".

**Try it.** In `HN_Sched.lua` set `Class.LAPS_MAX` to 0 and run `lua5.1 tests/test_scale.lua 300 6`. See which check now says that nobody lives.

## 297. What everybody does once an hour (v0.3.47)

**What we built.** Far-away life at a third of the work, so that 300 people keep up at the fastest speed.

**The idea: count how often, then how much.** One look at everybody is nothing. But 300 people who each look at everybody, every hour, is 90,000 looks; 1500 people make it two million. So the first question is not "is this slow?" but "who asks this, and does it grow with the crowd?" Three mends came out of it:

- **Settled is settled.** Somebody at home, dry and fed is as warm as an hour ago. The sums are done when something changed, not every hour.
- **Once for all of them.** Who lives in which house is written down once every ten minutes, not looked up by everybody for every house they think of.
- **A bit now, a bit later.** Seven hundred groups do not all think in the same instant.

**How we looked.** The mod now runs at the desk in the game's own Lua engine. Our plain Lua is several times faster and hid where the time went. The warmth of people nobody sees took more than half of every hour. Nobody would have guessed that.

**What went wrong.** The desk's pretend map searched all its houses one by one, so for a while I was speeding up the pretend map. A stand-in has to be as quick as the real thing, or it is what you end up measuring.

**Try it.** In `HN_Weather.lua` set `Weather.SAME.air` to -1, so nobody ever counts as settled, and run `lua5.1 tests/test_weatherfood.lua`. The check "at home all day, fed" fails and says how many hours were worked out.

## 298. Reading a house backwards (v0.3.48)

**What we built.** A tool that copies a building you made and keeps it as a module you can put up again.

**The idea: turn a table round.** The game has a list that says "a log wall looks like picture 80". To build, we ask by name and get a picture. To copy, we stand in front of a picture and need the name. So once, we walk through the whole list and write a second table the other way round:

```lua
byPic[q.s] = byPic[q.s] or {}
byPic[q.s][#byPic[q.s] + 1] = { thing = t, f = f, x = q.x, y = q.y, z = q.z }
```

Now `byPic["carpentry_02_80"]` answers at once. Without it, every wall of a house would mean a search through two hundred things.

**Why it takes its time.** A big house is thousands of squares. Read in one go, the game would stand still. `Copy.go` reads 250 squares, says "not done yet" and is asked again in the next frame. That is why there is no limit on size: a big one only takes a moment longer.

**What went wrong.** A hundred walls placed at once made a list from anew for every single wall, so twice the walls cost four times the time. Now the new wall is just added to the list.

**Never run what came from outside.** A module can come from a friend. The file is read word by word and only what makes sense is kept. We never let Lua run it, because then a file could do anything.

**Try it.** Copy a small shed, open its file in `Zomboid/mod_storage/humannature/modules` with Notepad and change the line `name = `. In the game press "Look again".

## 299. A name that means something (v0.3.49)

**What we built.** Modules that people make can be built by survivors on their own. The name says how hard it is and what it is for: `t2_guard_spiff_watchtower`.

**The idea: let the machine write the name.** A rule that people have to type gets typed wrong. So nobody types it. You pick a job, the tool looks through the module for the hardest thing in it, and puts the name together:

```lua
return "t" .. I(raw.tier or Name.tier(raw)) .. "_" .. raw.job .. "_" .. maker .. "_" .. title
```

Then it does the opposite as a check: is the name in the file the one we would write ourselves? `raw.id == Name.make(raw)`. If somebody edits the file by hand and it does not fit any more, survivors leave it alone.

**Say why.** `Name.check` does not answer yes or no. It gives back a list of words, one for each thing that is missing, and an empty list means "ready". The screen turns each word into a sentence. A plain "no" would leave you guessing.

**What went wrong.** The first try in the game read a cabin of 3 by 4 as 4 by 4. The street there is gravel, and gravel can be laid by a player too, so the street counted as part of the cabin. Our pretend world had only grass. Now the ground only counts when somebody built it, and the pretend world has some gravel.

**Try it.** Open a module's file, change `tier = 2` to `tier = 1` and press "Look again" in the game. It is still yours to place, but survivors no longer choose it.

## 300. The test that blamed hunger (v0.3.49)

**What happened.** Three survivors were to rebuild a cabin. Four times they stopped at the same spot: walls and stairs up, no door, no upper floor. The first time the clock had run out. The second time they had gone to look for water, the third time to forage. Each time that seemed to explain it, and each time it was not the reason.

**How we found it.** We took the excuses away: no thirst, no foraging. They still stopped, and now they said "no longer needed" about building, with twelve plans left. So the question was: why does nobody want the next one? The next one was the door, and a door wants a frame:

```lua
if e:getType() == ty or instanceof(e, "IsoThumpable") and e:isDoorFrame() and e:isNorth() == (face == "n") then return true end
```

We only had the first of these questions. The game asks three, because a wooden frame says it is one only in its picture. So the frame stood there and nobody saw it.

**Why everything waited.** A plan that can't be done must say so, or those behind it wait for ever. Ours did look whether a door had lost its frame, but it counted its own plan as something in the way, and never came to that answer.

**And then it still stopped.** With the door hung, nobody touched the rest. This time the test had to say, for every plan left, why nobody takes it. The answer was "I wait for number 4", and there was no number 4. An older test had been cut off and had left its plans in the world, and by chance both cabins had the same name inside the mod. One waited for a door of the other. Now a new piece looks whether its name is taken.

**The lesson.** When something fails at the same place twice, it is not bad luck. Look at what is always the same, not at what was different this time.

**Try it.** In `HN_Build.lua` take out everything after `== ty` in that line, run `lua5.1 tests/test_bootstrap1.lua`, and see which checks fail.
